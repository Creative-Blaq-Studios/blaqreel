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
import '../doc/backdrop.dart';
import '../doc/film.dart';
import '../doc/film_evaluate.dart';
import '../time.dart';
import '../sound/film_sound.dart';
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
/// - `BLAQ_REEL_SOUND=0`: frames only, no sound laid under them (on by
///   default: the film's music, cues and voice-over, step 5).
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

  /// Grounds swapped for this launch: a scene's name (or `film`) to its
  /// ground.
  final Map<String, Backdrop> grounds;

  /// Whether the film's sound is laid under the frames.
  final bool sound;

  /// A launch's settings.
  const ShotConfig({
    required this.script,
    this.out,
    this.alpha = false,
    this.frames = false,
    this.ffmpeg = 'ffmpeg',
    this.preset = 'medium',
    this.hash = true,
    this.grounds = const {},
    this.sound = true,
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
    const sound = String.fromEnvironment('BLAQ_REEL_SOUND');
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
      grounds: parseGrounds(get(grounds, 'BLAQ_REEL_GROUNDS')),
      sound: get(sound, 'BLAQ_REEL_SOUND') != '0',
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
    final film = FilmDoc.load(config.script)..swapGrounds(config.grounds);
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

  bool get _rendering => widget.config.out != null;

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
        _handle = FilmStageHandle();
      }
    }),
  );

  Size get _stageSize =>
      Size(_film.width / shotPixelRatio, _film.height / shotPixelRatio);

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
            transparent: widget.config.alpha,
            pixelRatio: _rendering ? shotPixelRatio : null,
            onClock: _rendering,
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

  final _log = StringBuffer();

  void _note(String s) {
    _log.writeln('[${DateTime.now().toIso8601String()}] $s');
    app._say(s);
  }

  /// Draws frame [n]: what its scenes' action clips have done by then
  /// reaches their apps, the stage moves to it, and it settles. A scene
  /// first shown on it is found and read first, then acted on again.
  Future<int> _frame(int n) async {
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
        throw StateError(
          'a scene never found its parts: '
          '${[for (final i in app._handle.shown)
            for (final p in film.scenes[i].parts) '${film.scenes[i].name}: ${p.type}'].join(', ')}',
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
  Future<void> _warmUp() async {
    final watch = Stopwatch()..start();
    clock.hold();
    app._mount(true);
    for (var n = 0; n < film.frames; n++) {
      await _frame(n);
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
    // What the warm-up said is forgotten, so the render starts from
    // silence: each scene's seams are told nothing as it mounts again.
    await FrameClock.realPause(const Duration(milliseconds: 300));
    _note('warm-up pass: ${watch.elapsedMilliseconds} ms');
  }

  Future<void> run() async {
    final out = config.out!;
    Directory(out).createSync(recursive: true);
    final name = film.name;
    _note(
      'rendering $name: ${film.width}x${film.height} at ${film.fps} fps, '
      '${film.frames} frames, ${film.scenes.length} '
      'scene${film.scenes.length == 1 ? '' : 's'}'
      '${config.alpha ? ', see-through' : ''}',
    );
    await _warmUp();

    final encoder = await FrameEncoder.start(
      '$out/$name${config.alpha ? '-alpha.mov' : '.mp4'}',
      width: film.width,
      height: film.height,
      fps: film.fps,
      format: config.alpha ? ClipFormat.proRes4444 : ClipFormat.h264,
      ffmpeg: config.ffmpeg,
      preset: config.preset,
    );
    final png = config.frames
        ? await _PngWriter.start(config, film, out)
        : null;

    final hashes = <String>[];
    final checks = <Map<String, Object?>>[];
    var redraws = 0;
    var drawUs = 0, captureUs = 0, hashUs = 0, encodeUs = 0;
    final total = Stopwatch()..start();
    clock.hold();
    app._mount(true);
    for (var n = 0; n < film.frames; n++) {
      final t = film.frameAt(n);
      final one = Stopwatch()..start();
      redraws += await _frame(n);
      final drawn = one.elapsedMicroseconds;
      final frame = await captureFrame(
        app._stageKey,
        pixelRatio: shotPixelRatio,
        straight: config.alpha,
      );
      if (frame.width != film.width || frame.height != film.height) {
        throw StateError(
          'captured ${frame.width}x${frame.height}, not '
          '${film.width}x${film.height}',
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
    await encoder.close();
    await png?.close();
    total.stop();
    // The sound, mixed and laid under the frames just encoded (step 5).
    final sound = config.alpha
        ? null
        : await app._sound?.lay(encoder.path, log: _note);

    final seconds = film.frames / film.fps;
    final wall = total.elapsedMicroseconds / 1e6;
    final per = film.frames * 1000.0;
    final report = {
      'shot': name,
      'script': config.script,
      'clip': encoder.path,
      'size': [film.width, film.height],
      'fps': film.fps,
      'frames': film.frames,
      'scenes': [
        for (var i = 0; i < film.scenes.length; i++)
          {
            'name': film.scenes[i].name,
            'startFrame': film.startFrame(i),
            'frames': film.scenes[i].frames,
          },
      ],
      'joins': [
        for (var j = 0; j < film.joins.length; j++)
          {
            ...film.joins[j].toJson(),
            'frames': film.joinFrames(j),
            'morphs': [for (final m in film.morphsAt(j)) m.name],
          },
      ],
      'grounds': {for (final e in config.grounds.entries) e.key: e.value.words},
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
      'displayChanged': moved,
      ...held,
      'sound': sound,
      'checks': checks,
      'frameSha256': hashes,
    };
    File(
      '$out/$name${config.alpha ? '-alpha' : ''}.report.json',
    ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(report));
    _note(
      'rendered ${film.frames} frames (${seconds}s of video) in '
      '${wall.toStringAsFixed(2)}s: ${(seconds / wall).toStringAsFixed(2)}x '
      'real time',
    );
    File(
      '$out/$name${config.alpha ? '-alpha' : ''}.log.txt',
    ).writeAsStringSync('$_log');
  }

  /// What frame [n] shows: each scene at its own time, how its join moves
  /// it, and where each morph's two spots are; and of each part, where it
  /// is and whether its copy's words are the screen's own.
  Map<String, Object?> _check(int n, Duration t) {
    final s = secondsOf(t);
    final state = evaluateFilm(film, s);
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

/// Every frame as a PNG, through a second FFmpeg.
class _PngWriter {
  _PngWriter(this._p);
  final Process _p;
  Future<void>? _writing;

  static Future<_PngWriter> start(
    ShotConfig config,
    FilmDoc script,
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
