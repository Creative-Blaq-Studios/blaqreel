// A shot in its own window: shown live (and hot-reloadable) by default, or
// rendered on BlaqReel's frame clock to a clip and quit. The app is built
// together with the app whose screens it shows, as the editor is.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../clock/frame_capture.dart';
import '../clock/frame_clock.dart';
import '../clock/frame_encoder.dart';
import '../editor/editor_app.dart' show reelAppFolder;
import '../ffmpeg_path.dart';
import '../fonts.dart';
import '../reel.dart';
import '../spec.dart';
import '../stage3d/phone_model.dart';
import '../stage3d/stage.dart';
import '../doc/backdrop.dart';
import '../doc/film.dart';
import '../export/job.dart';
import '../export/plan.dart';
import '../export/stills.dart';
import '../time.dart';
import '../sound/film_sound.dart';
import 'contact_sheet.dart';
import 'film_stage.dart';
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
/// - `BLAQ_REEL_GROUNDS=<scene>=<ground>;…`: grounds swapped for this
///   render, written as after `ground` in a script (`#FFD97A #FFF3D1`,
///   `none`, `image "media/wash.png"`); `film=<ground>` puts one ground
///   under the whole film.
/// - `BLAQ_REEL_JOB=<job.json>`: render one file of the film's export (an
///   [ExportJob]: its frame, its frames, its layers, its codec) in place
///   of the film's own MP4.
/// - `BLAQ_REEL_PLAN=<plan.json>`: write the jobs the film's export makes
///   there and quit (for `blaq_reel export`); `BLAQ_REEL_EXPORT_OUT`
///   names the folder they write to.
/// - `BLAQ_REEL_FRAMES=<n,n,…>`: only those frames as PNGs (by their place
///   in what is written).
/// - `BLAQ_REEL_SOUND=0`: frames only, no sound laid under them (on by
///   default: the film's music, cues and voice-over, step 5).
/// - `BLAQ_REEL_STILLS=<pick>`: stills in place of a clip (for `blaq_reel
///   stills`): the moments a [StillsPick] names (`auto:4`, `at:1s,2.5s`,
///   `every:1s`), each scene replayed from the frame it mounts on, as PNGs
///   in `<folder>`, with `contact.png` and `stills.json`.
/// - `BLAQ_REEL_WARMUP=0`: no warm-up pass before the frames.
class ShotConfig {
  /// The shot's JSON.
  final String script;

  /// Where a render goes; null plays the shot live.
  final String? out;

  /// A see-through render.
  final bool alpha;

  /// Every frame as a PNG as well.
  final bool frames;

  /// Only these frames as PNGs (with [frames]); null is every one.
  final Set<int>? pngFrames;

  /// The export job to render, in place of the film's own MP4.
  final ExportJob? job;

  /// Where to write the export's plan (then quit).
  final String? plan;

  /// The folder the plan's files go to; null is
  /// `app_reels/out/export/<film>`.
  final String? exportOut;

  /// FFmpeg.
  final String ffmpeg;

  /// libx264's preset.
  final String preset;

  /// Whether each frame's SHA-256 goes in the report.
  final bool hash;

  /// Grounds swapped for this launch: a scene's name (or `film`) to its
  /// ground.
  final Map<String, Backdrop> grounds;

  /// Whether the film's sound is laid under the frames.
  final bool sound;

  /// Stills to draw in place of a clip; null renders the clip.
  final StillsPick? stills;

  /// Whether the frames are played through once before they are drawn.
  final bool warmUp;

  /// A launch's settings.
  const ShotConfig({
    required this.script,
    this.out,
    this.alpha = false,
    this.frames = false,
    this.pngFrames,
    this.job,
    this.plan,
    this.exportOut,
    this.ffmpeg = 'ffmpeg',
    this.preset = 'medium',
    this.hash = true,
    this.grounds = const {},
    this.sound = true,
    this.stills,
    this.warmUp = true,
  });

  /// Reads `BLAQ_REEL_GROUNDS`' form: `<scene>=<ground>` pairs between
  /// semicolons.
  static Map<String, Backdrop> parseGrounds(String? s) => {
    for (final pair in (s ?? '').split(';'))
      if (pair.contains('='))
        pair.substring(0, pair.indexOf('=')).trim(): Backdrop.parseWords(
          pair.substring(pair.indexOf('=') + 1),
        ),
  };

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
    const grounds = String.fromEnvironment('BLAQ_REEL_GROUNDS');
    const job = String.fromEnvironment('BLAQ_REEL_JOB');
    const plan = String.fromEnvironment('BLAQ_REEL_PLAN');
    const exportOut = String.fromEnvironment('BLAQ_REEL_EXPORT_OUT');
    const sound = String.fromEnvironment('BLAQ_REEL_SOUND');
    const stills = String.fromEnvironment('BLAQ_REEL_STILLS');
    const warmUp = String.fromEnvironment('BLAQ_REEL_WARMUP');
    final stillsWords = get(stills, 'BLAQ_REEL_STILLS');
    final framesWord = get(frames, 'BLAQ_REEL_FRAMES');
    final pngs = framesWord == null || framesWord == '1' || framesWord == '0'
        ? null
        : {
            for (final w in framesWord.split(','))
              if (int.tryParse(w.trim()) != null) int.parse(w.trim()),
          };
    final jobPath = get(job, 'BLAQ_REEL_JOB');
    return ShotConfig(
      script: get(shot, 'BLAQ_REEL_SHOT') ?? script,
      out: get(render, 'BLAQ_REEL_RENDER'),
      alpha: get(alpha, 'BLAQ_REEL_ALPHA') == '1',
      frames: framesWord == '1' || pngs != null,
      pngFrames: pngs,
      job: jobPath == null
          ? null
          : ExportJob.fromJson(
              (jsonDecode(File(jobPath).readAsStringSync()) as Map)
                  .cast<String, Object?>(),
            ),
      plan: get(plan, 'BLAQ_REEL_PLAN'),
      exportOut: get(exportOut, 'BLAQ_REEL_EXPORT_OUT'),
      ffmpeg: get(ffmpeg, 'BLAQ_REEL_FFMPEG') ?? reelFfmpeg(),
      preset: get(preset, 'BLAQ_REEL_PRESET') ?? 'medium',
      hash: get(hash, 'BLAQ_REEL_HASH') != '0',
      grounds: parseGrounds(get(grounds, 'BLAQ_REEL_GROUNDS')),
      sound: get(sound, 'BLAQ_REEL_SOUND') != '0',
      stills: stillsWords == null ? null : StillsPick.fromWords(stillsWords),
      warmUp: get(warmUp, 'BLAQ_REEL_WARMUP') != '0',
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
    var film = FilmDoc.load(config.script)..swapGrounds(config.grounds);
    final plan = config.plan;
    if (plan != null) {
      final jobs = planExport(
        film,
        out: config.exportOut ?? exportFolder(Directory.current.path, film),
      );
      File(plan)
        ..createSync(recursive: true)
        ..writeAsStringSync(
          const JsonEncoder.withIndent(
            '  ',
          ).convert([for (final j in jobs) j.toJson()]),
        );
      exit(0);
    }
    final job = config.job;
    if (job != null && job.fps != film.fps) {
      film = film.copy()
        ..fps = job.fps
        ..tidy();
    }
    runApp(ShotApp(host: host, kit: kit, film: film, config: config));
  });
}

/// The shot's window: a film (a lone scene is a film of one), played live
/// or rendered.
class ShotApp extends StatefulWidget {
  /// How the app's screens are drawn.
  final ReelHost host;

  /// The app's screens and phone.
  final ReelKit kit;

  /// The film.
  final FilmDoc film;

  /// This launch's settings.
  final ShotConfig config;

  /// The window.
  const ShotApp({
    super.key,
    required this.host,
    required this.kit,
    required this.film,
    required this.config,
  });

  @override
  State<ShotApp> createState() => _ShotAppState();
}

class _ShotAppState extends State<ShotApp> with SingleTickerProviderStateMixin {
  final _stageKey = GlobalKey();
  final _time = ValueNotifier<Duration>(Duration.zero);
  var _handle = FilmStageHandle();
  Stage3DPool? _pool;
  int _generation = 0;
  bool _shown = false;
  String? _status;
  Ticker? _ticker;
  FilmSound? _sound;

  bool get _rendering => widget.config.out != null || _job != null;

  ExportJob? get _job => widget.config.job;

  /// Pixels to a point: the job's frame's, else the film's two.
  double get _ratio => _job?.fit.ratio ?? shotPixelRatio;

  FilmDoc get _film => widget.film;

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
      if (_rendering) _say('started: the first frame is up');
      await loadBundledFonts();
      await widget.host.prepare?.call();
      final spec = PhoneSpec(
        screen: widget.kit.device.size,
        bezel: widget.kit.device.bezel,
      );
      // Every voice line voiced (or read from where it was kept) before a
      // frame is drawn, so its captions are there from the first.
      if (widget.config.sound) {
        _sound = await FilmSound.prepare(
          _film,
          root: Directory.current.path,
          ffmpeg: widget.config.ffmpeg,
          log: _say,
        );
      }
      // Brings flutter_scene's shaders up; each phone gets its own stage.
      await Stage3DScene.create(spec: spec);
      if (_rendering) _say('the 3D stage is up');
      final pool = Stage3DPool(spec);
      if (!_rendering) {
        FrameClock.instance.inApp(() {
          setState(() {
            _pool = pool;
            _shown = true;
          });
          var last = 0.0;
          _ticker = createTicker((elapsed) {
            final d = _film.duration;
            final s = (elapsed.inMicroseconds / 1e6) % (d + 1);
            final t = s.clamp(0, d).toDouble();
            if (t < last) _mount(true);
            last = t;
            _handle.act(t);
            _time.value = t.s;
          })..start();
        });
        return;
      }
      _pool = pool;
      final render = _ShotRender(this);
      await (widget.config.stills == null ? render.run() : render.stills());
      exit(0);
    } on Object catch (e, st) {
      _say('failed: $e\n$st');
      final job = _job;
      final out = job == null ? widget.config.out : File(job.file).parent.path;
      if (out != null) {
        File(job == null ? '$out/error.txt' : '${_stem(job.file)}.error.txt')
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
        _handle = FilmStageHandle();
      }
    }),
  );

  Size get _stageSize {
    final fit = _job?.fit;
    if (fit != null) return Size(fit.pointsWidth, fit.pointsHeight);
    return Size(_film.width / shotPixelRatio, _film.height / shotPixelRatio);
  }

  Widget _shot() => SizedBox.fromSize(
    size: _stageSize,
    child: _shown && _pool != null
        ? FilmStage(
            key: ValueKey(_generation),
            host: widget.host,
            kit: widget.kit,
            film: _film,
            pool: _pool!,
            time: _time,
            handle: _handle,
            transparent: widget.config.alpha || _job?.kind == OutputKind.alpha,
            pixelRatio: _rendering ? _ratio : null,
            onClock: _rendering,
            frameSize: _job == null ? null : _stageSize,
            solo: _job?.scene,
            layers: _job?.layers,
            framing: _job?.framing ?? const {},
            fovScale: _job?.fit.fovScale ?? 1,
            captions: _sound?.captions,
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
              data: MediaQueryData(size: _stageSize, devicePixelRatio: _ratio),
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

/// Renders the film on the frame clock: a warm-up pass, then every frame
/// stepped at its own time, settled, captured, hashed and encoded. A scene
/// is mounted on the frame it starts on (through a join, beside the one it
/// takes over from), found and read before that frame is captured, and let
/// go once it has ended.
class _ShotRender {
  /// A render of [app]'s film.
  _ShotRender(this.app);

  final _ShotAppState app;

  FilmDoc get film => app._film;
  ShotConfig get config => app.widget.config;
  FrameClock get clock => FrameClock.instance;
  ExportJob? get job => config.job;

  /// The film's frames drawn: all of them, or the job's.
  int get from => job?.from ?? 0;
  int get to => job?.to ?? film.frames;

  /// Whether frames are read with straight alpha (see-through).
  bool get straight => config.alpha || (job?.seeThrough ?? false);

  final _log = StringBuffer();
  bool _drawn = false;

  void _note(String s) {
    _log.writeln('[${DateTime.now().toIso8601String()}] $s');
    app._say(s);
  }

  /// Draws frame [n]: what its scenes' action clips have done by then
  /// reaches their apps, the stage moves to it, and it settles. A scene
  /// first shown on it is found and read first, then acted on again.
  Future<int> _frame(int n) async {
    if (!_drawn) {
      _drawn = true;
      _note('first frame drawn');
    }
    final t = film.frameAt(n);
    clock.inApp(() {
      app._handle.act(secondsOf(t));
      app._time.value = t;
    });
    await clock.step(t);
    var redraws = await clock.settle();
    if (app._handle.takeMounted()) {
      redraws += await _ready();
      clock.inApp(() {
        app._handle.act(secondsOf(t));
        app._handle.refresh();
      });
      await clock.redraw();
      redraws += 1 + await clock.settle();
    }
    return redraws;
  }

  /// Draws the frame again until every scene showing has found its parts
  /// and read their grounds, then twice more so their copies are laid out.
  Future<int> _ready() async {
    var redraws = 0;
    final watch = Stopwatch()..start();
    while (!app._handle.ready) {
      if (watch.elapsed > const Duration(seconds: 20)) {
        // Only what is still missing: the part that matched nothing, not
        // every part of the scenes showing.
        final missing = [
          for (final i in app._handle.shown)
            for (final w
                in app._handle.scene(i)?.waitingFor() ?? const <String>[])
              '${film.scenes[i].name}: $w',
        ];
        throw StateError(
          'a scene never found its parts in 20 s: '
          '${missing.isEmpty ? 'the stage never said it was ready' : missing.join('; ')}',
        );
      }
      await FrameClock.realPause(const Duration(milliseconds: 4));
      await clock.redraw();
      redraws += 1 + await clock.settle();
    }
    for (var k = 0; k < 2; k++) {
      clock.inApp(app._handle.refresh);
      await clock.redraw();
      redraws += 1 + await clock.settle();
    }
    return redraws;
  }

  /// Plays the film once on the clock without capturing, giving every
  /// frame a moment of real time: work the app does off the main isolate
  /// (flutter_svg parses its icons in one outside debug builds), which the
  /// clock cannot wait for, lands in the caches here, so in the render it
  /// is already there on the frame that asks for it.
  Future<void> _warmUp([int? first, int? end]) async {
    final watch = Stopwatch()..start();
    final a = first ?? from, b = end ?? to;
    if (!config.warmUp) {
      _note('no warm-up pass');
      return;
    }
    clock.hold();
    app._mount(true);
    var told = 0;
    for (var n = a; n < b; n++) {
      await _frame(n);
      await FrameClock.realPause(const Duration(milliseconds: 12));
      await clock.redraw();
      await clock.settle();
      // Progress for whoever watches the launch (not `frame n of N`,
      // which is the render's own).
      if (watch.elapsedMilliseconds - told > 2000) {
        told = watch.elapsedMilliseconds;
        _note('warming up: ${n - a + 1}/${b - a}');
      }
    }
    await FrameClock.realPause(const Duration(milliseconds: 400));
    await clock.redraw();
    await clock.settle();
    app._mount(false);
    await clock.redraw();
    clock.release();
    // What the warm-up said is forgotten, so the render starts from
    // silence: each scene's seams are told nothing as it mounts again.
    await FrameClock.realPause(const Duration(milliseconds: 300));
    _note('warm-up pass: ${watch.elapsedMilliseconds} ms');
  }

  Future<void> run() async {
    final j = job;
    final name = film.name;
    final String file;
    if (j != null) {
      file = j.file;
    } else {
      final out = config.out!;
      file = '$out/$name${config.alpha ? '-alpha.mov' : '.mp4'}';
    }
    final stem = _stem(file);
    Directory(File(file).parent.path).createSync(recursive: true);
    final width = j?.fit.width ?? film.width;
    final height = j?.fit.height ?? film.height;
    final head = j?.head ?? 0;
    final total = head + to - from;
    _note(
      'rendering ${j == null ? name : '${j.id} (${j.label})'}: '
      '${width}x$height at ${film.fps} fps, $total frames, '
      '${film.scenes.length} scene${film.scenes.length == 1 ? '' : 's'}'
      '${straight ? ', see-through' : ''}',
    );
    await _warmUp();

    final encoder = await FrameEncoder.start(
      file,
      width: width,
      height: height,
      fps: film.fps,
      format:
          j?.codec ?? (config.alpha ? ClipFormat.proRes4444 : ClipFormat.h264),
      ffmpeg: config.ffmpeg,
      preset: j?.preset ?? config.preset,
      crf: j?.crf ?? 18,
    );
    final png = config.frames
        ? await _PngWriter.start(config, width, height, film.fps, stem)
        : null;

    final hashes = <String>[];
    final checks = <Map<String, Object?>>[];
    var redraws = 0;
    var drawUs = 0, captureUs = 0, hashUs = 0, encodeUs = 0;
    var written = 0;
    final watch = Stopwatch()..start();
    var told = 0;
    Future<void> write(Uint8List rgba, String hash) async {
      if (config.hash) hashes.add(hash);
      await encoder.add(rgba);
      if (png != null &&
          (config.pngFrames == null || config.pngFrames!.contains(written))) {
        await png.add(rgba, written);
      }
      written++;
      if (watch.elapsedMilliseconds - told > 1000 || written == total) {
        told = watch.elapsedMilliseconds;
        _note('frame $written of $total');
      }
    }

    final clockWatch = Stopwatch()..start();
    clock.hold();
    app._mount(true);
    for (var n = from; n < to; n++) {
      final t = film.frameAt(n);
      final one = Stopwatch()..start();
      redraws += await _frame(n);
      final drawn = one.elapsedMicroseconds;
      final frame = await captureFrame(
        app._stageKey,
        pixelRatio: app._ratio,
        straight: straight,
      );
      if (frame.width != width || frame.height != height) {
        throw StateError(
          'captured ${frame.width}x${frame.height}, not ${width}x$height',
        );
      }
      final captured = one.elapsedMicroseconds;
      final hash = config.hash ? sha256.convert(frame.rgba).toString() : '';
      final hashed = one.elapsedMicroseconds;
      // A clip's head handle: its first frame, held.
      final times = n == from ? 1 + head : 1;
      for (var k = 0; k < times; k++) {
        await write(frame.rgba, hash);
      }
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
    // The window's display changing mid-render (it was moved, or the
    // displays were rearranged) changes how gradients and soft edges come
    // out: frames from then on may not match another launch's.
    final moved = [
      for (final e in clock.heldEvents)
        if (e.contains('metrics')) e,
    ];
    if (moved.isNotEmpty) {
      _note(
        'warning: the window\'s display changed during the render '
        '(${moved.first}); frames after it may not match another launch',
      );
    }
    clock.release();
    _note('closing the clip');
    await encoder.close();
    await png?.close();
    clockWatch.stop();
    // The sound, mixed and laid under the frames just encoded (step 5):
    // under the film's MP4 in every shape. An export's scene clips,
    // see-through films and layers are frames alone.
    final sound = straight || (j != null && j.kind != OutputKind.film)
        ? null
        : await app._sound?.lay(encoder.path, log: _note);

    final seconds = total / film.fps;
    final wall = clockWatch.elapsedMicroseconds / 1e6;
    final per = (to - from) * 1000.0;
    final report = {
      'shot': name,
      'script': config.script,
      'clip': encoder.path,
      if (j != null) 'job': j.toJson(),
      'size': [width, height],
      'fps': film.fps,
      'frames': total,
      'scenes': [
        for (var i = 0; i < film.scenes.length; i++)
          {
            'name': film.scenes[i].name,
            'startFrame': film.startFrame(i),
            'frames': film.scenes[i].frames,
          },
      ],
      'joins': [
        for (var k = 0; k < film.joins.length; k++)
          {
            ...film.joins[k].toJson(),
            'frames': film.joinFrames(k),
            'morphs': [for (final m in film.morphsAt(k)) m.name],
          },
      ],
      'grounds': {for (final e in config.grounds.entries) e.key: e.value.words},
      'seeThrough': straight,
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
      'displayChanged': moved,
      ...held,
      'sound': sound,
      'checks': checks,
      'frameSha256': hashes,
    };
    File(
      '$stem.report.json',
    ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(report));
    _note(
      'rendered $total frames (${seconds}s of video) in '
      '${wall.toStringAsFixed(2)}s: ${(seconds / wall).toStringAsFixed(2)}x '
      'real time',
    );
    File('$stem.log.txt').writeAsStringSync('$_log');
  }

  /// Stills in place of a clip (`BLAQ_REEL_STILLS`): the moments asked
  /// for, each scene replayed from the frame it mounts on (so a still is
  /// the frame a full render draws there), only as many frames drawn as
  /// that takes, the stills captured as PNGs into the render folder, with
  /// a contact sheet of them all and `stills.json`.
  Future<void> stills() async {
    final out = config.out!;
    Directory(out).createSync(recursive: true);
    final spans = [
      for (var i = 0; i < film.scenes.length; i++)
        SceneSpan(film.scenes[i].name, film.startFrame(i), film.endFrame(i)),
    ];
    final picked = stillsOf(config.stills!, spans, film.fps);
    final runs = stillRuns([for (final s in picked) s.frame], spans);
    final drawing = runs.fold(0, (a, r) => a + r.frames);
    _note(
      'stills of ${film.name}: ${picked.length} moments, drawing $drawing '
      'of ${film.frames} frames in ${runs.length} '
      'run${runs.length == 1 ? '' : 's'}',
    );
    final watch = Stopwatch()..start();
    final byFrame = {for (final s in picked) s.frame: s};
    final rgba = <int, Uint8List>{};
    final hashes = <int, String>{};
    var done = 0, drawn = 0, told = 0;
    for (final run in runs) {
      await _warmUp(run.from, run.to);
      clock.hold();
      app._mount(true);
      final want = run.capture.toSet();
      for (var n = run.from; n < run.to; n++) {
        await _frame(n);
        drawn++;
        if (want.contains(n)) {
          final frame = await captureFrame(
            app._stageKey,
            pixelRatio: app._ratio,
            straight: straight,
          );
          rgba[n] = frame.rgba;
          hashes[n] = sha256.convert(frame.rgba).toString();
          done++;
        }
        if (watch.elapsedMilliseconds - told > 1000 || n == run.to - 1) {
          told = watch.elapsedMilliseconds;
          _note('frame $drawn of $drawing ($done of ${picked.length} stills)');
        }
      }
      app._mount(false);
      await clock.redraw();
      clock.release();
      await FrameClock.realPause(const Duration(milliseconds: 300));
    }
    final width = film.width, height = film.height;
    final files = <String>[];
    for (final s in picked) {
      final file = '$out/${s.fileName}';
      await _writePng(config.ffmpeg, rgba[s.frame]!, width, height, file);
      files.add(file);
    }
    final layout = ContactSheetLayout(
      picked.length,
      frameWidth: width,
      frameHeight: height,
    );
    final sheet = await drawContactSheet(
      layout: layout,
      stills: [for (final s in picked) rgba[s.frame]!],
      labels: [for (final s in picked) s.label],
      frameWidth: width,
      frameHeight: height,
      title:
          '${film.name} · ${film.scenes.length} scene'
          '${film.scenes.length == 1 ? '' : 's'} · '
          '${film.duration.toStringAsFixed(2)}s · ${picked.length} stills',
    );
    final contact = '$out/contact.png';
    File(contact).writeAsBytesSync(sheet);
    final seconds = watch.elapsedMicroseconds / 1e6;
    File('$out/stills.json').writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'film': film.name,
        'script': config.script,
        'size': [width, height],
        'fps': film.fps,
        'filmFrames': film.frames,
        'pick': config.stills!.words,
        'contactSheet': contact,
        'framesDrawn': drawing,
        'runs': [
          for (final r in runs) {'from': r.from, 'capture': r.capture},
        ],
        'wallSeconds': seconds,
        'stills': [
          for (final s in picked)
            {
              'frame': s.frame,
              'seconds': s.seconds,
              'scenes': s.scenes,
              'file': '$out/${s.fileName}',
              'sha256': hashes[s.frame],
            },
        ],
        'heldEvents': clock.heldEvents,
      }),
    );
    _note(
      'drew ${picked.length} stills ($drawing frames) in '
      '${seconds.toStringAsFixed(1)}s; contact sheet $contact',
    );
    File('$out/stills.log.txt').writeAsStringSync('$_log');
    if (byFrame.isEmpty) throw StateError('no stills to draw');
  }

  /// What frame [n] shows: each scene at its own time, how its join moves
  /// it, and where each morph's two spots are; and of each part, where it
  /// is and whether its copy's words are the screen's own.
  Map<String, Object?> _check(int n, Duration t) {
    final s = secondsOf(t);
    final state = filmStateAt(film, s, solo: job?.scene);
    List<List<double>>? quad(List<Offset>? q) => q == null
        ? null
        : [
            for (final p in q) [p.dx, p.dy],
          ];
    return {
      'frame': n,
      't': s,
      if (state.join != null) 'join': state.join,
      if (state.join != null) 'progress': state.progress,
      'scenes': [
        for (final sh in state.scenes)
          {
            'scene': film.scenes[sh.index].name,
            'local': sh.local,
            if (!sh.still) ...{
              'opacity': sh.opacity,
              'dx': sh.dx,
              'dy': sh.dy,
              'scale': sh.scale,
            },
            if (sh.carried.isNotEmpty) 'carried': sh.carried.toList(),
            'parts': {
              for (var i = 0; i < film.scenes[sh.index].parts.length; i++)
                film.scenes[sh.index].parts[i].id: () {
                  final h = app._handle.scene(sh.index);
                  final part = film.scenes[sh.index].parts[i];
                  final texts = h?.texts(i);
                  return {
                    'quad': quad(h?.quad(part.id)),
                    'same': texts == null ? null : texts.$1 == texts.$2,
                  };
                }(),
            },
          },
      ],
      if (state.morphs.isNotEmpty)
        'morphs': [
          for (final m in state.morphs)
            {
              'name': m.pair.name,
              'progress': m.progress,
              'from': quad(
                app._handle.scene(m.pair.join)?.quad(m.pair.from.id),
              ),
              'to': quad(
                app._handle.scene(m.pair.join + 1)?.quad(m.pair.to.id),
              ),
            },
        ],
    };
  }
}

/// The file [path] names, without its extension.
String _stem(String path) {
  final slash = path.lastIndexOf('/');
  final dot = path.lastIndexOf('.');
  return dot > slash ? path.substring(0, dot) : path;
}

/// [rgba] (straight or opaque) as a PNG at [file], through FFmpeg.
Future<void> _writePng(
  String ffmpeg,
  Uint8List rgba,
  int width,
  int height,
  String file,
) async {
  final p = await Process.start(ffmpeg, [
    '-y', '-loglevel', 'error', //
    '-f', 'rawvideo',
    '-pix_fmt', 'rgba',
    '-s', '${width}x$height',
    '-i', 'pipe:0',
    '-frames:v', '1',
    file,
  ]);
  p.stdout.drain<void>().ignore();
  p.stderr.drain<void>().ignore();
  p.stdin.add(rgba);
  await p.stdin.close();
  if (await p.exitCode != 0) throw StateError('FFmpeg could not write $file');
}

/// Frames as PNGs, in `<stem>.frames/f<n>.png` (by their place in the
/// clip), straight from the captured bytes.
class _PngWriter {
  _PngWriter(this._dir, this._ffmpeg, this._size);
  final String _dir, _ffmpeg, _size;

  static Future<_PngWriter> start(
    ShotConfig config,
    int width,
    int height,
    int fps,
    String stem,
  ) async {
    final dir = '$stem.frames';
    Directory(dir).createSync(recursive: true);
    return _PngWriter(dir, config.ffmpeg, '${width}x$height');
  }

  Future<void> add(Uint8List rgba, int n) async {
    final name = 'f${'$n'.padLeft(4, '0')}.png';
    final p = await Process.start(_ffmpeg, [
      '-y', '-loglevel', 'error', //
      '-f', 'rawvideo',
      '-pix_fmt', 'rgba',
      '-s', _size,
      '-i', 'pipe:0',
      '-frames:v', '1',
      '$_dir/$name',
    ]);
    p.stdout.drain<void>().ignore();
    p.stderr.drain<void>().ignore();
    p.stdin.add(rgba);
    await p.stdin.close();
    await p.exitCode;
  }

  Future<void> close() async {}
}
