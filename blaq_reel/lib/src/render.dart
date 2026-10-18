import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'audio.dart';
import 'encoder.dart';
import 'fonts.dart';
import 'ground.dart';
import 'narration/model.dart';
import 'narration/outputs.dart';
import 'reel.dart';
import 'mark.dart';
import 'media.dart';
import 'scene.dart';
import 'stage.dart';
import 'time.dart';

/// Renders a [Reel] inside a widget test: frame by frame on a fixed clock,
/// each frame captured from the stage and handed to FFmpeg, or saved alone
/// as a still.
///
/// ```dart
/// testWidgets('promo', (tester) async {
///   final r = ReelRenderer(tester, promo, host: host);
///   await r.mount();
///   await r.video('app_reels/out/promo.mp4');
/// });
/// ```
class ReelRenderer {
  /// The test's tester.
  final WidgetTester tester;

  /// The reel: the one it was made with, or the last [swap]ped in.
  Reel get reel => _reel;
  Reel _reel;

  /// How the app's screens are drawn.
  final ReelHost host;

  /// Frames per second, overriding the reel's.
  final int fps;

  /// The FFmpeg binary.
  final String ffmpeg;

  /// Where the built-in sounds are kept once synthesized.
  final String sfxDir;

  /// The master level, in LUFS, this render is normalized to whatever the
  /// reel's soundtrack says (`--loudness`). Null leaves it to the
  /// soundtrack, then to [defaultLoudness].
  final double? loudness;

  /// The master level, in LUFS, for a reel whose soundtrack does not say
  /// (`loudness` in reel.yaml).
  final double defaultLoudness;

  final _time = ValueNotifier<Duration>(Duration.zero);
  final _boundary = GlobalKey();
  Duration _last = const Duration(microseconds: -1);

  /// What each cue's seam was last fed, so it is fed only on a change.
  final _heard = <String, String>{};

  /// A renderer.
  ReelRenderer(
    this.tester,
    Reel reel, {
    required this.host,
    int? fps,
    this.ffmpeg = 'ffmpeg',
    this.sfxDir = 'app_reels/sound',
    this.loudness,
    this.defaultLoudness = standardLoudness,
  }) : _reel = reel,
       fps = fps ?? reel.fps;

  /// The clock frames are drawn on.
  ReelClock get clock => ReelClock(fps);

  ReelStageState get _stage =>
      tester.state<ReelStageState>(find.byType(ReelStage));

  /// The stage, for checks that look at what is on it.
  ReelStageState get stage => _stage;

  /// When each real press ([Tap.press]) found nothing to press, on the
  /// reel's clock, so far: a tap that did not land.
  final missedPresses = <Duration>[];

  /// Takes the stage down and lets the app's pending timers run out — the
  /// work a pressed button is waiting on, say — so the test ends clean.
  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 1));
  }

  /// The stage, [shown] or not. Keyed by the reel, so a reel swapped in
  /// builds its own.
  Widget _stageOf(double shown) => RepaintBoundary(
    key: _boundary,
    child: Opacity(
      opacity: shown,
      child: ReelStage(
        key: ObjectKey(_reel),
        reel: _reel,
        host: host,
        time: _time,
      ),
    ),
  );

  /// Draws [next] in place of the reel, in the same format, without
  /// mounting afresh: the host stays ready (its fonts, its caches), so only
  /// the reel's own widgets are built. The studio's live frames swap in each
  /// edit of the spec this way.
  Future<void> swap(Reel next) async {
    _reel = next;
    _last = const Duration(microseconds: -1);
    _heard.clear();
    debugDisableShadows = false;
    try {
      await tester.pumpWidget(_stageOf(1));
      _stage.prime();
      for (var i = 0; i < 30 && !_stage.ready; i++) {
        await tester.pump();
      }
      if (!_stage.ready) {
        throw StateError(
          'These lifts matched nothing in their screens: '
          '${_stage.missing.join(', ')}',
        );
      }
      await host.settle?.call(tester);
    } finally {
      debugDisableShadows = true;
    }
  }

  /// Sizes the test view to the format, loads the faces BlaqReel bundles
  /// (once per process), pumps the stage, lets the host get ready, and waits
  /// until every lifted widget has been found.
  Future<void> mount() async {
    await tester.runAsync(loadBundledFonts);
    await tester.runAsync<void>(GroundShaders.load);
    tester.view.physicalSize = reel.format.pixels;
    tester.view.devicePixelRatio = reel.format.pixelRatio;
    addTearDown(tester.view.reset);

    // Shadows on from the first frame too: a ShapeDecoration keeps the
    // shadow paint it made the first time it painted, so one first painted
    // with shadows off (a phone's shadow, a card's) stays a solid block in
    // every frame after.
    debugDisableShadows = false;
    try {
      // Laid out but not painted until the host has loaded its fonts: a
      // screen that waits out of sight (one the camera flies to) would
      // otherwise be painted first in the test's plain font, whose wide
      // glyphs overflow a row that fits in the app's own.
      await tester.pumpWidget(_stageOf(0));
      await host.ready?.call(tester);
      await tester.pumpWidget(_stageOf(1));
      _stage.prime();

      for (var i = 0; i < 30 && !_stage.ready; i++) {
        await tester.pump();
      }
      if (!_stage.ready) {
        throw StateError(
          'These lifts matched nothing in their screens: '
          '${_stage.missing.join(', ')}',
        );
      }
      await host.settle?.call(tester);
    } finally {
      debugDisableShadows = true;
    }
  }

  /// Moves the stage to [t] and draws it. Any real press due since the last
  /// frame is made first.
  Future<void> seek(Duration t, {Duration? step}) async {
    final presses = _stage.pressesBetween(
      _last,
      t,
      onMiss: (at) {
        missedPresses.add(at);
        debugPrint(
          'blaq_reel: ${reel.name}: the press at '
          '${secondsOf(reel.played(at)).toStringAsFixed(1)} s found nothing '
          'to press',
        );
      },
    );
    for (final press in presses) {
      await tester.tapAt(press.at);
    }
    // What the app has heard by now goes into its own seams, before the
    // frame is drawn, so it answers on this frame as it would on a phone.
    for (final MapEntry(:key, :value) in _stage.heardAt(t).entries) {
      if (_heard[key] == value) continue;
      _heard[key] = value;
      host.cues[key]?.call(value);
    }
    _last = t;
    _time.value = t;
    // flutter_test draws every shadow solid, for stable goldens. A reel wants
    // them soft, so they are on while this frame paints, and off again before
    // the test's end-of-test check sees the flag.
    debugDisableShadows = false;
    try {
      // The app's own clock moves a frame at a time too, so anything
      // animating inside a screen keeps pace with the reel.
      await tester.pump(step ?? clock.frame);
      // A picture used for the first time decodes on the real clock, then
      // the frame is drawn again with it.
      if (ReelImage.hasPending) {
        await tester.runAsync(ReelImage.decodePending);
        await tester.pump(Duration.zero);
      }
    } finally {
      debugDisableShadows = true;
    }
  }

  /// The frame as drawn, at [scale] of the format's size.
  Future<ui.Image> capture({double scale = 1}) async {
    final boundary =
        _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await tester.runAsync(
      () => boundary.toImage(pixelRatio: reel.format.pixelRatio * scale),
    );
    return image!;
  }

  /// Saves the frame at [t] in the video (at the reel's pace) as a PNG at
  /// [path], at [scale] of the format's size: the studio asks for half, to
  /// show the frame at the playhead quickly.
  ///
  /// With [marks], where each marked piece of the frame landed (the logos,
  /// the lines: see [ReelMark]) is written beside it, `<name>.marks.json`.
  Future<void> still(
    Duration t,
    String path, {
    double scale = 1,
    bool marks = false,
  }) async {
    _stage.renderScale = 1;
    await seek(reel.atVideo(t));
    // A still jumps straight to its moment: a part lifted there is copied
    // on that one frame, and the copy's own entrances (rows easing in) start
    // there. In the video they have played since the lift began; here the
    // app's clock runs on a second (the reel's own does not move) so they
    // have too.
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    await save(path, scale: scale);
    if (marks) {
      final found = marksIn(_boundary.currentContext!);
      File(
        path.replaceFirst(RegExp(r'\.png$'), '.marks.json'),
      ).writeAsStringSync(jsonEncode({'marks': found}));
    }
  }

  /// Saves the frame as it was last drawn, at [scale] of the format's size,
  /// as a PNG at [path].
  Future<void> save(String path, {double scale = 1}) async {
    final image = await capture(scale: scale);
    await tester.runAsync(() async {
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final file = File(path);
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  /// Renders the whole reel to an H.264 MP4 at [path], with its soundtrack
  /// unless [audio] is off.
  ///
  /// Frames are piped to FFmpeg as raw RGBA. With motion blur, the reel is
  /// drawn that many times faster and FFmpeg blends each run of frames into
  /// one. A little grain is added so dark gradients do not band.
  ///
  /// With [fourK] the frame is drawn at twice its size each way (3840×2160
  /// for wide, 2160×3840 for vertical): the screens are painted again at
  /// that size, not enlarged, so type and edges are sharper. It takes
  /// longer (the frames hold four times the pixels; the encode uses FFmpeg's
  /// `medium` preset, which at that size is three times quicker than `slow`
  /// for a file about 2% larger) and the file is about four times larger.
  ///
  /// When the reel has [Reel.captions], they are written beside the video as
  /// `.srt` and `.vtt` ([writeCaptions]).
  Future<void> video(String path, {bool audio = true, bool fourK = false}) =>
      _encode(
        path,
        scale: fourK ? fourKScale : 1,
        crf: 15,
        preset: fourK ? 'medium' : 'slow',
        audio: audio,
        captions: true,
      );

  /// A quick render for the studio: full size, a fast encode, a little
  /// larger than a final. With [half], half size: a quarter of the pixels,
  /// for the quickest look, but soft.
  ///
  /// With [scene], only that scene (by name), without sound: a look at the
  /// opening or the end on its own. With [from] or [to] (in the video, at
  /// its pace), only that stretch, without sound: the studio's look at the
  /// line being edited. With [captions], the reel's captions are written
  /// beside it, as for [video] (for a quick final, not a preview).
  Future<void> preview(
    String path, {
    String? scene,
    Duration? from,
    Duration? to,
    bool half = false,
    bool captions = false,
  }) {
    final scale = half ? 0.5 : 1.0;
    final crf = half ? 24 : 22;
    if (from != null || to != null) {
      final end = reel.playedLength;
      final a = from == null || from < Duration.zero ? Duration.zero : from;
      final b = to == null || to > end ? end : to;
      if (b <= a) throw ArgumentError.value(to, 'to', 'not after $a');
      return _encode(
        path,
        scale: scale,
        crf: crf,
        preset: 'veryfast',
        audio: false,
        from: a,
        to: b,
        // A working look: soft is fine, quick matters.
        blurred: !half,
      );
    }
    if (scene == null) {
      return _encode(
        path,
        scale: scale,
        crf: crf,
        preset: 'veryfast',
        audio: true,
        captions: captions,
      );
    }
    final span = reel.timeline.firstWhere(
      (s) => s.scene.name == scene,
      orElse: () =>
          throw ArgumentError.value(scene, 'scene', 'not in the reel'),
    );
    return _encode(
      path,
      scale: scale,
      crf: crf,
      preset: 'veryfast',
      audio: false,
      from: reel.played(span.start),
      to: reel.played(span.end),
    );
  }

  /// A draft: half size, no motion blur, and the quickest encode the machine
  /// has (the Mac's video hardware when FFmpeg can use it, else libx264 at
  /// `ultrafast`), with the soundtrack unless [audio] is off. For finding
  /// faults before the final render, not for keeping; set the frame rate
  /// with [fps] (the draft command makes it 15).
  Future<void> draft(String path, {bool audio = true}) async {
    final size = videoSize(reel.format.pixels, 0.5);
    final encoder = await tester.runAsync(
      () =>
          _draftEncoder(width: size.width.round(), height: size.height.round()),
    );
    debugPrint('blaq_reel: ${reel.name} draft with ${encoder!.codec}');
    return _encode(
      path,
      scale: 0.5,
      crf: 28,
      preset: 'ultrafast',
      audio: audio,
      encoder: encoder,
      blurred: false,
    );
  }

  /// [draftEncoder] for what this machine's FFmpeg has, and can run.
  Future<VideoEncoder> _draftEncoder({
    required int width,
    required int height,
  }) async {
    final list = await Process.run(ffmpeg, ['-hide_banner', '-encoders']);
    final encoders = '${list.stdout}';
    var works = hasVideoEncoder(encoders, 'h264_videotoolbox');
    if (works) {
      // Listed is not usable: a machine without the hardware lists it too.
      final trial = await Process.run(ffmpeg, [
        '-loglevel', 'error', //
        '-f', 'lavfi',
        '-i', 'color=c=black:s=${width}x$height:d=0.2:r=$fps',
        '-pix_fmt', 'yuv420p',
        '-c:v', 'h264_videotoolbox',
        '-f', 'null', '-',
      ]);
      works = trial.exitCode == 0;
    }
    return draftEncoder(
      encoders,
      width: width,
      height: height,
      fps: fps,
      hardwareWorks: works,
    );
  }

  Future<void> _encode(
    String path, {
    required double scale,
    required int crf,
    required String preset,
    required bool audio,
    bool captions = false,
    Duration from = Duration.zero,
    Duration? to,
    VideoEncoder? encoder,
    bool blurred = true,
  }) async {
    final blur = !blurred || reel.motionBlur < 1 ? 1 : reel.motionBlur;
    _stage.renderScale = scale;
    final size = videoSize(reel.format.pixels, scale);
    final w = size.width.round(), h = size.height.round();
    // At a pace, each frame moves the reel's clock that much further.
    final step = Duration(microseconds: (1e6 / (fps * blur)).round());
    // A stretch of it, from [from] to [to] in the video.
    final first = clock.frames(from) * blur;
    final frames = clock.frames(to ?? reel.playedLength) * blur - first;
    File(path).parent.createSync(recursive: true);
    final silent = audio ? '$path.silent.mp4' : path;

    final errors = StringBuffer();
    final filters = [
      if (blur > 1) 'tmix=frames=$blur,framestep=$blur',
      'scale=out_color_matrix=bt709:out_range=tv',
      'format=yuv420p',
      // A little noise always, against banding, and more when the ground
      // asks for film grain: drawn in the frame when the grain shader is
      // loaded (so stills match), else added here.
      if (!GroundShaders.ready)
        'noise=alls=${(2 + (reel.backdrop.motion?.grain ?? 0) * 10).round()}:allf=t',
    ].join(',');
    // A final is always libx264; only a draft brings its own encoder.
    final codec =
        encoder?.args ??
        [
          '-c:v', 'libx264', //
          '-preset', preset,
          '-crf', '$crf',
          '-profile:v', 'high',
        ];
    final process = (await tester.runAsync(() async {
      final p = await Process.start(ffmpeg, [
        '-y',
        '-loglevel', 'error', //
        '-f', 'rawvideo',
        '-pix_fmt', 'rgba',
        '-s', '${w}x$h',
        '-framerate', '${fps * blur}',
        '-i', 'pipe:0',
        '-vf', filters,
        '-r', '$fps',
        ...codec,
        '-colorspace', 'bt709',
        '-color_primaries', 'bt709',
        '-color_trc', 'bt709',
        '-color_range', 'tv',
        '-movflags', '+faststart',
        silent,
      ]);
      p.stdout.drain<void>().ignore();
      p.stderr.transform(utf8.decoder).listen(errors.write);
      return p;
    }))!;

    final watch = Stopwatch()..start();
    for (var n = 0; n < frames; n++) {
      // The app's clock moves as far as the reel's does this frame.
      final at = reel.atVideo(step * (first + n));
      await seek(at, step: reel.atVideo(step * (first + n + 1)) - at);
      final image = await capture(scale: w / reel.format.pixels.width);
      await tester.runAsync(() async {
        final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        image.dispose();
        process.stdin.add(Uint8List.sublistView(rgba!));
        await process.stdin.flush();
      });
      if (n % (fps * blur * 2) == 0) {
        debugPrint(
          'blaq_reel: ${reel.name} frame $n/$frames  ${watch.elapsed}',
        );
      }
    }

    final code = await tester.runAsync(() async {
      await process.stdin.close();
      return process.exitCode;
    });
    if (code != 0) {
      throw ProcessException(ffmpeg, const [], '$errors', code ?? -1);
    }

    if (audio) {
      await tester.runAsync(() => _mix(silent, path));
    }
    if (captions) {
      for (final file in writeCaptions(
        path,
        reel.captions,
        length: reel.playedLength,
      )) {
        debugPrint('blaq_reel: ${reel.name} captions → ${file.path}');
      }
    }
    debugPrint('blaq_reel: ${reel.name} → $path in ${watch.elapsed}');
  }

  /// Runs FFmpeg with [args] and gives up on it after [timeout]: the audio
  /// passes take seconds, and one that never finishes should be an error,
  /// not a render that hangs.
  Future<ProcessResult> _audioPass(
    List<String> args, {
    Duration timeout = const Duration(minutes: 3),
  }) async {
    final p = await Process.start(ffmpeg, args);
    unawaited(p.stdin.close().catchError((Object _) {}));
    unawaited(p.stdout.drain<void>());
    final log = p.stderr.transform(utf8.decoder).join();
    var timedOut = false;
    final code = await p.exitCode.timeout(
      timeout,
      onTimeout: () {
        timedOut = true;
        p.kill(ProcessSignal.sigkill);
        return -1;
      },
    );
    final text = await log;
    return ProcessResult(
      p.pid,
      code,
      '',
      timedOut
          ? 'ffmpeg did not finish in ${timeout.inSeconds} s\n$text'
          : text,
    );
  }

  /// Lays the soundtrack under [silent], writing [out].
  Future<void> _mix(String silent, String out) async {
    var soundtrack = reel.soundtrack;
    final music = soundtrack.music;
    final length = reel.playedLength;
    if (music != null && music.path == Music.pad) {
      final seconds = secondsOf(length).ceil();
      final pad = '$sfxDir/pad-${seconds}s.m4a';
      if (!File(pad).existsSync()) Sfx.pad(pad, length, ffmpeg);
      soundtrack = soundtrack.copyWith(
        music: Music(
          pad,
          gain: music.gain,
          fadeIn: music.fadeIn,
          fadeOut: music.fadeOut,
        ),
      );
    }
    // Lines and cues at their moments in the video; music as it is.
    // (`speech` is already on the video's clock.)
    if (reel.pace != 1) {
      soundtrack = soundtrack.copyWith(
        voice: [
          for (final v in soundtrack.voice)
            VoiceLine(reel.played(v.at), v.path, v.text, gain: v.gain),
        ],
      );
    }
    // This render's level beats the soundtrack's, which beats reel.yaml's.
    soundtrack = soundtrack.copyWith(
      loudness: loudness ?? soundtrack.loudness ?? defaultLoudness,
    );
    final cues = [for (final c in reel.cues) c.copyAt(reel.played(c.at))];
    String resolve(String s) => Sfx.resolve(s, sfxDir, ffmpeg);

    // Two passes: the first hears the mix, the second scales it onto the
    // level in one steady step, so it lands where it was asked to and the
    // ducking is left as it was made. If the first cannot be read, the
    // second does the work alone.
    final listen = measureArgs(
      video: silent,
      length: length,
      soundtrack: soundtrack,
      cues: cues,
      resolve: resolve,
    );
    LoudnessStats? measured;
    if (listen != null) {
      final r = await _audioPass(listen);
      if (r.exitCode == 0) measured = LoudnessStats.parse('${r.stderr}');
    }
    final args = mixArgs(
      video: silent,
      out: out,
      length: length,
      soundtrack: soundtrack,
      cues: cues,
      resolve: resolve,
      measured: measured,
    );
    if (args == null) {
      File(silent).renameSync(out);
      return;
    }
    final r = await _audioPass(args);
    if (r.exitCode != 0) {
      throw ProcessException(ffmpeg, args, '${r.stderr}', r.exitCode);
    }
    File(silent).deleteSync();
  }
}

/// How much larger than the format's own size a 4K render is drawn: twice,
/// each way. 1920×1080 becomes 3840×2160, 1080×1920 becomes 2160×3840.
const double fourKScale = 2;

/// The size of the video for a frame of [pixels] drawn at [scale]: rounded
/// to even numbers, which H.264 in 4:2:0 needs.
Size videoSize(Size pixels, double scale) => Size(
  (pixels.width * scale / 2).round() * 2.0,
  (pixels.height * scale / 2).round() * 2.0,
);

/// The captions that show in a video of [length], in order: those that
/// begin before it ends, cut to its end, with the ones left empty by that
/// (or that never had any length) dropped. Times are on the video's clock,
/// so nothing is moved for the reel's pace.
List<CaptionCue> captionsWithin(List<CaptionCue> cues, Duration length) {
  final inside = <CaptionCue>[];
  for (final c in cues) {
    final start = c.start < Duration.zero ? Duration.zero : c.start;
    final end = c.end > length ? length : c.end;
    if (end > start && c.text.trim().isNotEmpty) {
      inside.add(CaptionCue(start, end, c.text));
    }
  }
  inside.sort((a, b) => a.start.compareTo(b.start));
  return inside;
}

/// Writes [cues] beside the video at [video], with the same name and the
/// extensions `.srt` and `.vtt` (`out/promo-wide.mp4` gets
/// `out/promo-wide.srt` and `out/promo-wide.vtt`). With [length], cues past
/// the end of the video are cut ([captionsWithin]). Returns the files
/// written: none when there are no cues, and an existing caption file is
/// then left alone.
List<File> writeCaptions(
  String video,
  List<CaptionCue> cues, {
  Duration? length,
}) {
  final shown = length == null ? cues : captionsWithin(cues, length);
  if (shown.isEmpty) return const [];
  final stem = video.replaceFirst(RegExp(r'\.[^./\\]+$'), '');
  final srt = File('$stem.srt')..writeAsStringSync(captionsSrt(shown));
  final vtt = File('$stem.vtt')..writeAsStringSync(captionsVtt(shown));
  return [srt, vtt];
}

/// [reel]'s timeline as JSON-ready data, for the studio and for editors:
/// scenes, words, cues and voice-over, all on the video's clock (the reel's,
/// at its pace).
Map<String, Object?> describeReel(Reel reel, {int? fps}) {
  double sec(Duration d) => secondsOf(reel.played(d));
  return {
    'name': reel.name,
    'pace': reel.pace,
    'format': reel.format.name,
    'width': reel.format.pixels.width,
    'height': reel.format.pixels.height,
    'fps': fps ?? reel.fps,
    'length': sec(reel.length),
    'scenes': [
      for (final SceneSpan span in reel.timeline)
        {
          'name': span.scene.name,
          'start': sec(span.start),
          'end': sec(span.end),
          'enter': span.enter?.kind.name,
          'words': [
            for (final w in span.scene.words)
              {
                'text': w.plain,
                'at': sec(span.start + w.at),
                'until': w.until == null ? null : sec(span.start + w.until!),
              },
          ],
        },
    ],
    'cues': [
      for (final c in reel.cues) {'at': sec(c.at), 'sound': c.sound},
    ],
    'voice': [
      for (final v in reel.soundtrack.voice) {'at': sec(v.at), 'text': v.text},
    ],
  };
}
