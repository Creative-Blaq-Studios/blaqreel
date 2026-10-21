// A shot in its own window: shown live (and hot-reloadable) by default, or
// rendered on BlaqReel's frame clock to a clip and quit. The app is built
// together with the app whose screens it shows, as the editor is.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../clock/frame_capture.dart';
import '../clock/frame_clock.dart';
import '../clock/frame_encoder.dart';
import '../editor/editor_app.dart' show reelAppFolder;
import '../fonts.dart';
import '../reel.dart';
import '../spec.dart';
import '../stage3d/phone_model.dart';
import '../stage3d/stage.dart';
import 'shot_script.dart';
import 'shot_stage.dart';

/// How a launch of the shot window is set: from dart-defines, or from the
/// environment (a built app launched by a script), the define first.
///
/// - `BLAQ_REEL_RENDER=<folder>`: render to that folder and quit. Without
///   it the shot plays live, looping.
/// - `BLAQ_REEL_ALPHA=1`: a see-through clip (ProRes 4444, no ground).
/// - `BLAQ_REEL_FRAMES=1`: every frame as a PNG too, in `<folder>/frames`.
/// - `BLAQ_REEL_SHOT=<json>`: the shot to play, against the app's folder.
/// - `BLAQ_REEL_FFMPEG=<path>`: FFmpeg (default: Homebrew's, then `ffmpeg`).
/// - `BLAQ_REEL_PRESET=<x264 preset>`: `medium` by default.
/// - `BLAQ_REEL_HASH=0`: no SHA-256 of each frame (for timing the render
///   alone); on by default, so two renders can be compared.
class ShotConfig {
  /// The shot's JSON.
  final String script;

  /// Where a render goes; null plays the shot live.
  final String? out;

  /// A see-through render.
  final bool alpha;

  /// Every frame as a PNG as well.
  final bool frames;

  /// FFmpeg.
  final String ffmpeg;

  /// libx264's preset.
  final String preset;

  /// Whether each frame's SHA-256 goes in the report.
  final bool hash;

  /// A launch's settings.
  const ShotConfig({
    required this.script,
    this.out,
    this.alpha = false,
    this.frames = false,
    this.ffmpeg = 'ffmpeg',
    this.preset = 'medium',
    this.hash = true,
  });

  /// Reads the defines and the environment; [script] when neither names a
  /// shot.
  factory ShotConfig.read(String script) {
    final env = Platform.environment;
    String? get(String define, String key) {
      if (define.isNotEmpty) return define;
      final v = env[key];
      return v == null || v.isEmpty ? null : v;
    }

    const render = String.fromEnvironment('BLAQ_REEL_RENDER');
    const alpha = String.fromEnvironment('BLAQ_REEL_ALPHA');
    const frames = String.fromEnvironment('BLAQ_REEL_FRAMES');
    const shot = String.fromEnvironment('BLAQ_REEL_SHOT');
    const ffmpeg = String.fromEnvironment('BLAQ_REEL_FFMPEG');
    const preset = String.fromEnvironment('BLAQ_REEL_PRESET');
    const hash = String.fromEnvironment('BLAQ_REEL_HASH');
    const brew = '/opt/homebrew/bin/ffmpeg';
    return ShotConfig(
      script: get(shot, 'BLAQ_REEL_SHOT') ?? script,
      out: get(render, 'BLAQ_REEL_RENDER'),
      alpha: get(alpha, 'BLAQ_REEL_ALPHA') == '1',
      frames: get(frames, 'BLAQ_REEL_FRAMES') == '1',
      ffmpeg:
          get(ffmpeg, 'BLAQ_REEL_FFMPEG') ??
          (File(brew).existsSync() ? brew : 'ffmpeg'),
      preset: get(preset, 'BLAQ_REEL_PRESET') ?? 'medium',
      hash: get(hash, 'BLAQ_REEL_HASH') != '0',
    );
  }
}

/// Opens the shot [script] (a JSON file, against the app's folder) in a
/// window: the app's `app_reels/shot_main.dart` is only
///
/// ```dart
/// void main() => blaqReelShot(host: host, kit: kit, script: 'app_reels/shots/say_it.json');
/// ```
///
/// Run it with `flutter run -d macos -t app_reels/shot_main.dart` to see the
/// shot play (hot reload reaches the screen), or add
/// `--dart-define=BLAQ_REEL_RENDER=<folder>` (or launch the built app with
/// that environment variable) to render it on the frame clock and quit. See
/// [ShotConfig] for the rest.
void blaqReelShot({
  required ReelHost host,
  required ReelKit kit,
  required String script,
  String? root,
}) {
  FrameClock.run(() {
    final dir = reelAppFolder(root);
    if (dir != null) Directory.current = dir;
    final config = ShotConfig.read(script);
    runApp(
      ShotApp(
        host: host,
        kit: kit,
        script: ShotScript.load(config.script),
        config: config,
      ),
    );
  });
}

/// The shot's window.
class ShotApp extends StatefulWidget {
  /// How the app's screens are drawn.
  final ReelHost host;

  /// The app's screens and phone.
  final ReelKit kit;

  /// The shot.
  final ShotScript script;

  /// This launch's settings.
  final ShotConfig config;

  /// The window.
  const ShotApp({
    super.key,
    required this.host,
    required this.kit,
    required this.script,
    required this.config,
  });

  @override
  State<ShotApp> createState() => _ShotAppState();
}

/// Captured at 2×: the stage is laid out at half the frame's pixels.
const double shotPixelRatio = 2;

class _ShotAppState extends State<ShotApp> with SingleTickerProviderStateMixin {
  final _stageKey = GlobalKey();
  final _time = ValueNotifier<Duration>(Duration.zero);
  var _handle = ShotStageHandle();
  Stage3DScene? _stage;
  int _generation = 0;
  bool _shown = false;
  String? _status;
  Ticker? _ticker;

  bool get _rendering => widget.config.out != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => FrameClock.offClock(_start),
    );
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _time.dispose();
    super.dispose();
  }

  void _say(String s) {
    stdout.writeln('[${DateTime.now().toIso8601String()}] blaq_reel shot: $s');
  }

  Future<void> _start() async {
    try {
      await loadBundledFonts();
      await widget.host.prepare?.call();
      final stage = await Stage3DScene.create(
        spec: PhoneSpec(
          screen: widget.kit.device.size,
          bezel: widget.kit.device.bezel,
        ),
      );
      if (!_rendering) {
        FrameClock.instance.inApp(() {
          setState(() {
            _stage = stage;
            _shown = true;
          });
          _ticker = createTicker((elapsed) {
            final d = widget.script.duration;
            final s = (elapsed.inMicroseconds / 1e6) % (d + 1);
            _time.value = secondsToDuration(s.clamp(0, d));
          })..start();
        });
        return;
      }
      _stage = stage;
      await _ShotRender(this).run();
      exit(0);
    } on Object catch (e, st) {
      _say('failed: $e\n$st');
      final out = widget.config.out;
      if (out != null) {
        File('$out/error.txt')
          ..createSync(recursive: true)
          ..writeAsStringSync('$e\n$st');
        exit(1);
      }
      if (mounted) setState(() => _status = '$e');
    }
  }

  void _mount(bool shown) => FrameClock.instance.inApp(
    () => setState(() {
      _shown = shown;
      if (shown) {
        _generation++;
        _handle = ShotStageHandle();
      }
    }),
  );

  Size get _stageSize => widget.script.stageSize(shotPixelRatio);

  Widget _shot() => SizedBox.fromSize(
    size: _stageSize,
    child: _shown && _stage != null
        ? ShotStage(
            key: ValueKey(_generation),
            host: widget.host,
            kit: widget.kit,
            script: widget.script,
            stage: _stage!,
            time: _time,
            handle: _handle,
            transparent: widget.config.alpha,
            pixelRatio: _rendering ? shotPixelRatio : null,
            onClock: _rendering,
          )
        : null,
  );

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFFF5F5F5);
    if (!_rendering) {
      // Live: fitted to the window. Not a render, so the transform above
      // the stage does not matter.
      return Directionality(
        textDirection: TextDirection.ltr,
        child: ColoredBox(
          color: const Color(0xFF0A0A0A),
          child: _status != null
              ? Center(
                  child: Text(
                    _status!,
                    style: const TextStyle(color: Color(0xFFEF4444)),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.all(16),
                  child: FittedBox(
                    child: MediaQuery(
                      data: const MediaQueryData(
                        devicePixelRatio: shotPixelRatio,
                      ).copyWith(size: _stageSize),
                      child: _shot(),
                    ),
                  ),
                ),
        ),
      );
    }
    // A render: the stage sits at the view's origin, untransformed, with a
    // media of its own, so nothing in its pixels depends on the window; a
    // panel covers it (the capture reads the stage's own layer).
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            top: 0,
            child: MediaQuery(
              data: MediaQueryData(
                size: _stageSize,
                devicePixelRatio: shotPixelRatio,
              ),
              child: RepaintBoundary(key: _stageKey, child: _shot()),
            ),
          ),
          const Positioned.fill(
            child: ColoredBox(
              color: Color(0xFF0A0A0A),
              child: Center(
                child: Text(
                  'Rendering on the frame clock …',
                  style: TextStyle(color: ink, fontSize: 16),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Renders the shot on the frame clock: a warm-up pass, then every frame
/// stepped at its own time, settled, captured, hashed and encoded.
class _ShotRender {
  /// A render of [app]'s shot.
  _ShotRender(this.app);

  final _ShotAppState app;

  ShotScript get script => app.widget.script;
  ShotConfig get config => app.widget.config;
  FrameClock get clock => FrameClock.instance;

  final _log = StringBuffer();

  void _note(String s) {
    _log.writeln('[${DateTime.now().toIso8601String()}] $s');
    app._say(s);
  }

  void Function(String)? get _cue {
    final typing = script.typing;
    return typing == null ? null : app.widget.host.cues[typing.cue];
  }

  String? _said;

  /// Moves the shot to [t]: what has been said by then goes into the app's
  /// seam, then the stage's time, both in the app's zone.
  void _act(Duration t) {
    final typing = script.typing;
    final cue = _cue;
    clock.inApp(() {
      if (typing != null && cue != null) {
        final said = typing.at(t.inMicroseconds / 1e6);
        if (said != _said) {
          _said = said;
          cue(said);
        }
      }
      app._time.value = t;
    });
  }

  /// Steps to [t] and lets it settle.
  Future<int> _frame(Duration t) async {
    _act(t);
    await clock.step(t);
    return clock.settle();
  }

  /// Draws frame 0 until the shot has found its parts and read their
  /// grounds, then twice more so their copies are laid out.
  Future<int> _ready() async {
    var redraws = 0;
    final watch = Stopwatch()..start();
    while (!app._handle.ready) {
      if (watch.elapsed > const Duration(seconds: 20)) {
        throw StateError(
          'the shot never found its parts: '
          '${[for (final p in script.parts) p.name].join(', ')}',
        );
      }
      await FrameClock.realPause(const Duration(milliseconds: 4));
      await clock.redraw();
      redraws += 1 + await clock.settle();
    }
    for (var k = 0; k < 2; k++) {
      await clock.redraw();
      redraws += 1 + await clock.settle();
    }
    return redraws;
  }

  /// Plays the shot once on the clock without capturing, giving every
  /// frame a moment of real time: work the app does off the main isolate
  /// (flutter_svg parses its icons in one outside debug builds), which the
  /// clock cannot wait for, lands in the caches here, so in the render it
  /// is already there on the frame that asks for it.
  Future<void> _warmUp() async {
    final watch = Stopwatch()..start();
    clock.hold();
    app._mount(true);
    await _frame(Duration.zero);
    await _ready();
    for (var n = 1; n < script.frames; n++) {
      await _frame(script.frameAt(n));
      await FrameClock.realPause(const Duration(milliseconds: 12));
      await clock.redraw();
      await clock.settle();
    }
    await FrameClock.realPause(const Duration(milliseconds: 400));
    await clock.redraw();
    await clock.settle();
    app._mount(false);
    await clock.redraw();
    clock.release();
    // What the warm-up said is forgotten, so the render starts from silence.
    clock.inApp(() => _cue?.call(''));
    _said = null;
    await FrameClock.realPause(const Duration(milliseconds: 300));
    _note('warm-up pass: ${watch.elapsedMilliseconds} ms');
  }

  Future<void> run() async {
    final out = config.out!;
    Directory(out).createSync(recursive: true);
    final name = script.name;
    _note(
      'rendering $name: ${script.width}x${script.height} at ${script.fps} fps, '
      '${script.frames} frames${config.alpha ? ', see-through' : ''}',
    );
    await _warmUp();

    final encoder = await FrameEncoder.start(
      '$out/$name${config.alpha ? '-alpha.mov' : '.mp4'}',
      width: script.width,
      height: script.height,
      fps: script.fps,
      format: config.alpha ? ClipFormat.proRes4444 : ClipFormat.h264,
      ffmpeg: config.ffmpeg,
      preset: config.preset,
    );
    final png = config.frames ? await _PngWriter.start(config, script, out) : null;

    final hashes = <String>[];
    final checks = <Map<String, Object?>>[];
    var redraws = 0;
    var drawUs = 0, captureUs = 0, hashUs = 0, encodeUs = 0;
    final total = Stopwatch()..start();
    clock.hold();
    app._mount(true);
    for (var n = 0; n < script.frames; n++) {
      final t = script.frameAt(n);
      final one = Stopwatch()..start();
      redraws += await _frame(t);
      if (n == 0) redraws += await _ready();
      final drawn = one.elapsedMicroseconds;
      final frame = await captureFrame(
        app._stageKey,
        pixelRatio: shotPixelRatio,
        straight: config.alpha,
      );
      if (frame.width != script.width || frame.height != script.height) {
        throw StateError(
          'captured ${frame.width}x${frame.height}, not '
          '${script.width}x${script.height}',
        );
      }
      final captured = one.elapsedMicroseconds;
      if (config.hash) hashes.add(sha256.convert(frame.rgba).toString());
      final hashed = one.elapsedMicroseconds;
      await encoder.add(frame.rgba);
      await png?.add(frame.rgba);
      final encoded = one.elapsedMicroseconds;
      drawUs += drawn;
      captureUs += captured - drawn;
      hashUs += hashed - captured;
      encodeUs += encoded - hashed;
      checks.add(_check(n, t));
    }
    final held = {
      'droppedEngineFrames': clock.dropped,
      'ignoredPointerEvents': clock.ignoredPointers,
      'heldEvents': clock.heldEvents,
      'channelMessagesAnsweredByClock': clock.heldChannelMessages,
      'timersFiredOnClock': FrameClock.timers.fired,
      'timersStillWaiting': FrameClock.timers.waiting,
    };
    clock.release();
    await encoder.close();
    await png?.close();
    total.stop();

    final seconds = script.frames / script.fps;
    final wall = total.elapsedMicroseconds / 1e6;
    final per = script.frames * 1000.0;
    final report = {
      'shot': name,
      'script': config.script,
      'clip': encoder.path,
      'size': [script.width, script.height],
      'fps': script.fps,
      'frames': script.frames,
      'seeThrough': config.alpha,
      'videoSeconds': seconds,
      'wallSeconds': wall,
      'speedVsRealTime': seconds / wall,
      'msPerFrame': {
        'drawAndSettle': drawUs / per,
        'captureReadback': captureUs / per,
        'sha256': hashUs / per,
        'toFfmpeg': encodeUs / per,
      },
      'settleRedraws': redraws,
      ...held,
      'checks': checks,
      'frameSha256': hashes,
    };
    File('$out/$name${config.alpha ? '-alpha' : ''}.report.json')
        .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(report));
    _note(
      'rendered ${script.frames} frames (${seconds}s of video) in '
      '${wall.toStringAsFixed(2)}s: ${(seconds / wall).toStringAsFixed(2)}x '
      'real time',
    );
    File('$out/$name${config.alpha ? '-alpha' : ''}.log.txt')
        .writeAsStringSync('$_log');
  }

  /// What the frame at [t] shows of each part: where it is, and whether its
  /// copy's words are the screen's own.
  Map<String, Object?> _check(int n, Duration t) {
    final s = t.inMicroseconds / 1e6;
    final out = <String, Object?>{'frame': n, 't': s};
    for (var i = 0; i < script.parts.length; i++) {
      final p = script.parts[i].path.at(s);
      final texts = app._handle.texts(i);
      out['part$i'] = {
        'at': [p.x, p.y, p.z],
        'slot': switch (app._handle.slot(i)) {
          final r? => [r.left, r.top, r.width, r.height],
          null => null,
        },
        'ghost': switch (app._handle.ghost(i)) {
          final r? => [r.left, r.top, r.width, r.height],
          null => null,
        },
        'copyText': texts?.$1,
        'screenText': texts?.$2,
        'same': texts == null ? null : texts.$1 == texts.$2,
      };
    }
    return out;
  }
}

/// Every frame as a PNG, through a second FFmpeg.
class _PngWriter {
  _PngWriter(this._p);
  final Process _p;
  Future<void>? _writing;

  static Future<_PngWriter> start(
    ShotConfig config,
    ShotScript script,
    String out,
  ) async {
    Directory('$out/frames').createSync(recursive: true);
    final p = await Process.start(config.ffmpeg, [
      '-y', '-loglevel', 'error', //
      '-f', 'rawvideo',
      '-pix_fmt', 'rgba',
      '-s', '${script.width}x${script.height}',
      '-framerate', '${script.fps}',
      '-i', 'pipe:0',
      '-start_number', '0',
      '$out/frames/f%03d.png',
    ]);
    p.stdout.drain<void>().ignore();
    p.stderr.drain<void>().ignore();
    return _PngWriter(p);
  }

  Future<void> add(List<int> rgba) async {
    await _writing;
    _p.stdin.add(rgba);
    _writing = _p.stdin.flush();
  }

  Future<void> close() async {
    await _writing;
    await _p.stdin.close();
    await _p.exitCode;
  }
}
