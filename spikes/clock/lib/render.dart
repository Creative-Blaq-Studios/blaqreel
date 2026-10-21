import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/clock.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';

import 'dart:ui' show ViewFocusDirection, ViewFocusState;

import 'package:flutter/scheduler.dart';

import 'cube.dart';
import 'scene.dart';
import 'script.dart';

/// How a run is set, from the environment.
class SpikeConfig {
  /// Where the report, sample frames and clips go. Null: no render.
  final String? out;

  /// Where every frame's raw RGBA is written, for a byte-for-byte compare.
  final String? raw;

  final FrameDrive drive;

  /// Control run: frames on the real vsync clock, nothing held.
  final bool realClock;

  /// Control run: timers real (no zone).
  final bool realTimers;

  final bool cube;
  final bool alpha;

  /// Control layout: the stage under the window-fitting transform.
  final bool transformedStage;

  /// Whether window metrics changes wait until the clock is released.
  final bool holdMetrics;

  /// Whether the field is given focus at 0.4 s.
  final bool focus;

  /// Whether the window is made key before the clock is held.
  final bool preKey;

  /// Whether the clock answers the text input and cursor channels itself.
  final bool isolate;
  final double previewScale;
  final int frames, fps;
  final String ffmpeg;
  final String preset;

  /// Whether frames go to FFmpeg at all (off: the clock and capture alone).
  final bool encode;

  /// Whether sample frames are measured and saved as PNGs.
  final bool samples;

  /// FFmpeg's encoder threads, if limited.
  final int? threads;
  final FrameTransport transport;
  final bool hash;

  SpikeConfig.fromEnv(Map<String, String> env)
    : out = env['CLOCK_OUT'],
      raw = env['CLOCK_RAW'],
      drive = env['CLOCK_DRIVE'] == 'vsync'
          ? FrameDrive.vsync
          : FrameDrive.direct,
      realClock = env['CLOCK_REAL_CLOCK'] == '1',
      realTimers = env['CLOCK_REAL_TIMERS'] == '1',
      cube = env['CLOCK_CUBE'] == '1',
      alpha = env['CLOCK_ALPHA'] == '1',
      transformedStage = env['CLOCK_STAGE'] == 'transformed',
      holdMetrics = env['CLOCK_HOLD_METRICS'] != '0',
      focus = env['CLOCK_FOCUS'] != '0',
      preKey = env['CLOCK_PREKEY'] == '1',
      isolate = env['CLOCK_ISOLATE'] != '0',
      previewScale = double.tryParse(env['CLOCK_PREVIEW_SCALE'] ?? '') ?? 1,
      frames = int.tryParse(env['CLOCK_FRAMES'] ?? '') ?? 90,
      fps = int.tryParse(env['CLOCK_FPS'] ?? '') ?? 30,
      ffmpeg = env['CLOCK_FFMPEG'] ?? '/opt/homebrew/bin/ffmpeg',
      preset = env['CLOCK_PRESET'] ?? 'medium',
      encode = env['CLOCK_ENCODE'] != '0',
      samples = env['CLOCK_SAMPLES'] != '0',
      threads = int.tryParse(env['CLOCK_THREADS'] ?? ''),
      transport = env['CLOCK_TRANSPORT'] == 'fifo'
          ? FrameTransport.fifo
          : FrameTransport.stdin,
      hash = env['CLOCK_HASH'] != '0';

  Map<String, Object?> toJson() => {
    'drive': drive.name,
    'realClock': realClock,
    'realTimers': realTimers,
    'cube': cube,
    'alpha': alpha,
    'transformedStage': transformedStage,
    'holdMetrics': holdMetrics,
    'focus': focus,
    'preKey': preKey,
    'isolate': isolate,
    'window': Platform.environment['CLOCK_WINDOW'],
    'previewScale': previewScale,
    'frames': frames,
    'fps': fps,
    'preset': preset,
    'encode': encode,
    'samples': samples,
    'threads': threads,
    'transport': transport.name,
    'hash': hash,
  };
}

/// Frames whose measurements go in the report, and that are saved as PNGs.
const sampleFrames = [0, 15, 20, 30, 45, 60, 75, 89];

/// Captured at 2×: 1280×720.
const pixelRatio = 2.0;

class SpikeRender {
  SpikeRender(this.config, this.h, {required this.mount});

  final SpikeConfig config;
  final SceneHandles h;
  final VoidCallback mount;

  final _log = StringBuffer();

  void log(String s) {
    final line = '[${DateTime.now().toIso8601String()}] $s';
    _log.writeln(line);
    stdout.writeln(line);
  }

  Duration at(int n) => Duration(microseconds: (n * 1e6 / config.fps).round());

  Future<void> run() async {
    final out = config.out!;
    Directory(out).createSync(recursive: true);
    final fc = FrameClock.instance;
    log('config ${jsonEncode(config.toJson())}');

    if (config.cube) {
      final w = Stopwatch()..start();
      await loadCube();
      log('flutter_scene static resources in ${w.elapsed}');
    }

    log('starting encoders');
    final view = fc.platformDispatcher.implicitView!;
    log(
      'window ${view.physicalSize.width}x${view.physicalSize.height} '
      'at ${view.devicePixelRatio}x',
    );
    if (config.preKey) {
      // Make the window key before the clock is held, and let it settle.
      fc.platformDispatcher.requestViewFocusChange(
        viewId: view.viewId,
        state: ViewFocusState.focused,
        direction: ViewFocusDirection.undefined,
      );
      await FrameClock.realPause(const Duration(milliseconds: 600));
      log('window made key before the hold');
    }
    final held = !config.realClock;
    fc.holdMetrics = config.holdMetrics;
    if (!config.isolate) fc.isolatedChannels.clear();
    if (held) fc.hold();
    mount();

    final w = (stageSize.width * pixelRatio).round();
    final hgt = (stageSize.height * pixelRatio).round();
    final formats = config.alpha
        ? [ClipFormat.proRes4444, ClipFormat.vp9Alpha]
        : [ClipFormat.h264];
    final encoders = [
      if (config.encode)
        for (final f in formats)
          await FrameEncoder.start(
            '$out/${_clipName(f)}',
            width: w,
            height: hgt,
            fps: config.fps,
            format: f,
            ffmpeg: config.ffmpeg,
            preset: config.preset,
            transport: config.transport,
            extraArgs: [
              if (config.threads != null) ...['-threads', '${config.threads}'],
            ],
          ),
    ];

    final rawDir = config.raw;
    if (rawDir != null) Directory(rawDir).createSync(recursive: true);

    final hashes = <String>[];
    final samples = <Map<String, Object?>>[];
    final frameMs = <double>[];
    var redraws = 0;
    var drawMs = 0.0, captureMs = 0.0, checkMs = 0.0, encodeMs = 0.0;
    final total = Stopwatch()..start();

    for (var n = 0; n < config.frames; n++) {
      final t = at(n);
      final one = Stopwatch()..start();
      final v = n < 3;
      if (v) log('frame $n: schedule');
      fc.inApp(() => applySchedule(h, t, focus: config.focus));
      if (v) log('frame $n: step');
      if (held) {
        await fc.step(t, drive: config.drive);
        if (v) log('frame $n: settle');
        redraws += await fc.settle(drive: config.drive);
      } else {
        SchedulerBinding.instance.scheduleFrame();
        await SchedulerBinding.instance.endOfFrame;
      }
      final drawn = one.elapsedMicroseconds;
      if (v) log('frame $n: capture');
      final frame = await captureFrame(
        h.stage,
        pixelRatio: pixelRatio,
        straight: config.alpha,
      );
      final captured = one.elapsedMicroseconds;
      if (v) log('frame $n: captured ${frame.width}x${frame.height}');
      if (config.hash) hashes.add(sha256.convert(frame.rgba).toString());
      if (rawDir != null) {
        File('$rawDir/${n.toString().padLeft(3, '0')}.rgba')
            .writeAsBytesSync(frame.rgba);
      }
      final checked = one.elapsedMicroseconds;
      for (final e in encoders) {
        await e.add(frame.rgba);
      }
      final encoded = one.elapsedMicroseconds;
      drawMs += drawn / 1000;
      captureMs += (captured - drawn) / 1000;
      checkMs += (checked - captured) / 1000;
      encodeMs += (encoded - checked) / 1000;
      if (config.samples && sampleFrames.contains(n)) {
        if (!config.alpha) samples.add(_measure(n, t, frame));
        await _png(frame, '$out/frames/f${n.toString().padLeft(3, '0')}.png');
      }
      frameMs.add(one.elapsedMicroseconds / 1000);
    }
    final viewFocusEvents = fc.heldViewFocusEvents;
    final metricsChanges = fc.metricsChanges;
    final heldEvents = fc.heldEvents;
    final heldChannels = fc.heldChannelMessages;
    if (held) fc.release();
    for (final e in encoders) {
      await e.close();
    }
    total.stop();

    final seconds = config.frames / config.fps;
    final wall = total.elapsedMicroseconds / 1e6;
    final report = {
      'config': config.toJson(),
      'size': [w, hgt],
      'videoSeconds': seconds,
      'wallSeconds': wall,
      'speedVsRealTime': seconds / wall,
      'msPerFrame': {
        'mean': frameMs.reduce((a, b) => a + b) / frameMs.length,
        'max': frameMs.reduce((a, b) => a > b ? a : b),
        'draw': drawMs / config.frames,
        'captureReadback': captureMs / config.frames,
        'hashAndRawDump': checkMs / config.frames,
        'pipeToFfmpeg': encodeMs / config.frames,
      },
      'settleRedraws': redraws,
      'droppedEngineFrames': fc.dropped,
      'ignoredPointerEvents': fc.ignoredPointers,
      'heldViewFocusEvents': viewFocusEvents,
      'metricsChangesWhileHeld': metricsChanges,
      'heldEvents': heldEvents,
      'channelMessagesAnsweredByClock': heldChannels,
      'timersFiredOnClock': FrameClock.timers.fired,
      'timersStillWaiting': FrameClock.timers.waiting,
      'clips': [
        if (config.encode)
          for (final f in formats) _clipName(f),
      ],
      'samples': samples,
      'frameSha256': hashes,
    };
    File('$out/report.json')
        .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(report));
    log(
      'rendered ${config.frames} frames (${seconds}s of video) in '
      '${wall.toStringAsFixed(2)}s: ${(seconds / wall).toStringAsFixed(2)}× '
      'real time; redraws $redraws, dropped ${fc.dropped}',
    );
    File('$out/log.txt').writeAsStringSync('$_log');
  }

  static String _clipName(ClipFormat f) => switch (f) {
    ClipFormat.h264 => 'clip.mp4',
    ClipFormat.proRes4444 => 'clip-alpha-prores4444.mov',
    ClipFormat.vp9Alpha => 'clip-alpha-vp9.webm',
  };

  Future<void> _png(CapturedFrame f, String path) async {
    File(path).parent.createSync(recursive: true);
    final p = await Process.start(config.ffmpeg, [
      '-y', '-loglevel', 'error', //
      '-f', 'rawvideo', '-pix_fmt', 'rgba',
      '-s', '${f.width}x${f.height}',
      '-i', 'pipe:0',
      '-frames:v', '1',
      path,
    ]);
    p.stdout.drain<void>().ignore();
    p.stderr.drain<void>().ignore();
    p.stdin.add(f.rgba);
    await p.stdin.close();
    await p.exitCode;
  }

  /// Where things are at frame [n], three ways: what the constants say
  /// (expected), what the widgets hold (the render tree), and what is in
  /// the pixels.
  Map<String, Object?> _measure(int n, Duration t, CapturedFrame f) {
    final stage = h.stage.currentContext!.findRenderObject()!;
    double leftOf(GlobalKey k) =>
        (k.currentContext!.findRenderObject()! as RenderBox)
            .localToGlobal(Offset.zero, ancestor: stage)
            .dx;

    // The box: red on white, so coverage is how much green is missing.
    final boxRow = ((boxTop + boxSide / 2) * pixelRatio).round();
    final box = _coverage(
      f,
      boxRow,
      0,
      (480 * pixelRatio).round(),
      (r, g, b) => (255 - g) / 255,
    );
    // The implicit animation: R is 0 in both its colours, 244 behind it.
    final growRow = ((growTop + growHeight / 2) * pixelRatio).round();
    final grow = _coverage(
      f,
      growRow,
      0,
      (340 * pixelRatio).round(),
      (r, g, b) => (244 - r) / 244,
    );
    final (_, gG, gB, _) = f.pixel((30 * pixelRatio).round(), growRow);
    final growSize =
        (h.grow.currentContext!.findRenderObject()! as RenderBox).size;
    final scene = h.scene.currentState!;
    final wantColor = Expected.growColor(t);

    return {
      'frame': n,
      't': t.inMicroseconds / 1e6,
      'box': {
        'expectedLeft': Expected.boxLeft(t),
        'controllerValue': scene.slide.value,
        'expectedControllerValue': (t.inMicroseconds / 3e6).clamp(0.0, 1.0),
        'renderTreeLeft': leftOf(h.box),
        'pixelLeft': box.left / pixelRatio,
        'pixelWidth': box.width / pixelRatio,
      },
      'implicit': {
        'expectedWidth': Expected.growWidth(t),
        'renderTreeWidth': growSize.width,
        'pixelWidth': grow.width / pixelRatio,
        'expectedGB': [
          (wantColor.g * 255).round(),
          (wantColor.b * 255).round(),
        ],
        'pixelGB': [gG, gB],
      },
      'text': {
        'expected': Expected.typedAt(t),
        'field': h.text.text,
        'focused': h.focus.hasFocus,
      },
      'list': {
        'expectedOffset': Expected.scrollAt(t),
        'offset': h.list.hasClients ? h.list.offset : null,
      },
      'spin': {'expected': Expected.spinAt(t), 'controller': scene.spin.value},
    };
  }

  /// The run of covered pixels on [row] between [x0] and [x1]: total
  /// coverage (its width) and its left edge, to a fraction of a pixel.
  ({double width, double left}) _coverage(
    CapturedFrame f,
    int row,
    int x0,
    int x1,
    double Function(int r, int g, int b) cover,
  ) {
    var sum = 0.0, moment = 0.0;
    for (var x = x0; x < x1; x++) {
      final (r, g, b, _) = f.pixel(x, row);
      final a = cover(r, g, b).clamp(0.0, 1.0);
      sum += a;
      moment += a * (x + 0.5);
    }
    if (sum == 0) return (width: 0, left: double.nan);
    return (width: sum, left: moment / sum - sum / 2);
  }
}
