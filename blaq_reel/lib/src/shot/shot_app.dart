// A shot in its own window: shown live (and hot-reloadable) by default, or
// rendered on BlaqReel's frame clock to a clip and quit. The app is built
// together with the app whose screens it shows, as the editor is.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:typed_data';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../clock/frame_capture.dart';
import '../media.dart' show ReelImage;
import '../clock/frame_clock.dart';
import '../clock/frame_encoder.dart';
import '../clock/gpu_blend.dart';
import '../clock/native_encoder.dart';
import '../clock/segmented_writer.dart';
import '../clock/frame_hash.dart';
import '../editor/editor_app.dart' show reelAppFolder;
import '../ground.dart';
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
import '../export/still_keys.dart';
import '../export/launch.dart' show RenderLock, appLineMark;
import '../export/stills.dart';
import '../export/warm.dart';
import '../time.dart';
import '../sound/captions.dart';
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
/// - `BLAQ_REEL_SERVE=<state file>`: stay up as a warm app (`blaq_reel
///   stills` starts one): listen on 127.0.0.1, say where in that file, and
///   take stills jobs one at a time, each with its own settings (these
///   variables), under the render lock it names, until idle for
///   `BLAQ_REEL_SERVE_IDLE` seconds (600), the file goes, or a job fails.
/// - `BLAQ_REEL_STILLS_KEEP=1`: with `BLAQ_REEL_STILLS`, keep each still
///   of the last sheet in `<folder>` whose key (what its pixels are made
///   from: `still_keys.dart`) is unchanged, and draw only the rest
///   (`blaq_reel stills --changed`).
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

  /// Whether this render is the quick draft (`BLAQ_REEL_DRAFT=1`, what
  /// `render --draft` sets): [draftJob]'s half size, 15 fps, no blur.
  final bool draft;

  /// Whether that pass is the first way (`BLAQ_REEL_WARMUP=full`): the
  /// phones rendered on every frame, and 12 ms of real time a frame in place
  /// of one pause at its end.
  final bool fullWarmUp;

  /// Whether stills unchanged since the last sheet are kept, not drawn.
  final bool keepStills;

  /// Whether the film's own MP4 is drawn in segments kept between renders
  /// (`BLAQ_REEL_SEGMENTS=0` turns it off): a render after a one-scene
  /// change draws that scene and joins the rest as it was.
  final bool segments;

  /// Stills to draw before the clip, in the same launch
  /// (`BLAQ_REEL_STILLS_FIRST`, what `render --stills` sets): the sheet
  /// is ready a few seconds in, while the film renders on, and no second
  /// launch, warm-up or draft is needed for the board. Null for none.
  final StillsPick? stillsFirst;

  /// Where [stillsFirst]'s stills go (`BLAQ_REEL_STILLS_OUT`).
  final String? stillsOut;

  /// Which encoder writes an H.264 film (`BLAQ_REEL_ENCODER`): FFmpeg's
  /// libx264 by default (as fast once motion blur is on the GPU, and files
  /// under half the size); the Mac's own when asked. See-through formats
  /// always go to FFmpeg.
  final ClipEncoder encoder;

  /// The Mac encoder's bit rate in bits a second (`BLAQ_REEL_BITRATE`, in
  /// Mb/s); null picks one from the frame size.
  final int? bitrate;

  /// How motion blur's drawings are averaged (`BLAQ_REEL_BLUR_BLEND`).
  final BlurBlend blurBlend;

  /// Every this many frames of a blurred render, the GPU's average is
  /// checked against the CPU's on the same drawings (`BLAQ_REEL_BLUR_CHECK`;
  /// 0, the default, checks none).
  final int blurCheck;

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
    this.fullWarmUp = false,
    this.draft = false,
    this.keepStills = false,
    this.stillsFirst,
    this.stillsOut,
    this.segments = true,
    this.encoder = ClipEncoder.ffmpeg,
    this.bitrate,
    this.blurBlend = BlurBlend.gpu,
    this.blurCheck = 0,
  });

  /// This launch's settings with [job] to render in place of the film's
  /// own MP4 (the draft's).
  ShotConfig withJob(ExportJob job) => ShotConfig(
    script: script,
    out: out,
    alpha: alpha,
    frames: frames,
    pngFrames: pngFrames,
    job: job,
    plan: plan,
    exportOut: exportOut,
    ffmpeg: ffmpeg,
    preset: preset,
    hash: hash,
    grounds: grounds,
    sound: sound,
    stills: stills,
    warmUp: warmUp,
    keepStills: keepStills,
    stillsFirst: stillsFirst,
    stillsOut: stillsOut,
    segments: segments,
    encoder: encoder,
    bitrate: bitrate,
    blurBlend: blurBlend,
    blurCheck: blurCheck,
    fullWarmUp: fullWarmUp,
    draft: draft,
  );

  /// Reads `BLAQ_REEL_GROUNDS`' form: `<scene>=<ground>` pairs between
  /// semicolons.
  static Map<String, Backdrop> parseGrounds(String? s) => {
    for (final pair in (s ?? '').split(';'))
      if (pair.contains('='))
        pair.substring(0, pair.indexOf('=')).trim(): Backdrop.parseWords(
          pair.substring(pair.indexOf('=') + 1),
        ),
  };

  /// Reads the defines and the environment ([env], else the launch's own);
  /// [script] when neither names a shot.
  factory ShotConfig.read(String script, {Map<String, String>? env}) {
    final vars = env ?? Platform.environment;
    String? get(String define, String key) {
      if (define.isNotEmpty) return define;
      final v = vars[key];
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
    const keep = String.fromEnvironment('BLAQ_REEL_STILLS_KEEP');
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
      fullWarmUp: get(warmUp, 'BLAQ_REEL_WARMUP') == 'full',
      draft: vars['BLAQ_REEL_DRAFT'] == '1',
      keepStills: get(keep, 'BLAQ_REEL_STILLS_KEEP') == '1',
      stillsFirst: switch (vars['BLAQ_REEL_STILLS_FIRST']) {
        final w? when w.isNotEmpty => StillsPick.fromWords(w),
        _ => null,
      },
      stillsOut: vars['BLAQ_REEL_STILLS_OUT'],
      segments: vars['BLAQ_REEL_SEGMENTS'] != '0',
      encoder:
          ClipEncoder.parse(vars['BLAQ_REEL_ENCODER']) ?? ClipEncoder.ffmpeg,
      bitrate: switch (double.tryParse(vars['BLAQ_REEL_BITRATE'] ?? '')) {
        final mbps? when mbps > 0 => (mbps * 1e6).round(),
        _ => null,
      },
      blurBlend: BlurBlend.parse(vars['BLAQ_REEL_BLUR_BLEND']) ?? BlurBlend.gpu,
      blurCheck: int.tryParse(vars['BLAQ_REEL_BLUR_CHECK'] ?? '') ?? 0,
    );
  }
}

/// Sends the framework's errors to the render's log at once, each kind
/// once: its own printer is throttled on a timer the held frame clock
/// never runs, so a screen that drew as an error (a debug build's red
/// box) left no line saying why.
void _reportErrorsAtOnce() {
  final said = <String>{};
  FlutterError.onError = (details) {
    final what = details.exceptionAsString();
    if (!said.add(what) || said.length > 20) return;
    stdout.writeln(
      '[${DateTime.now().toIso8601String()}] ${appLineMark}error: $what'
      '${details.context == null ? '' : ' (${details.context})'}\n'
      '${details.stack ?? ''}',
    );
  };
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
  launchStamps.mark('main');
  FrameClock.run(() {
    final dir = reelAppFolder(root);
    if (dir != null) Directory.current = dir;
    var config = ShotConfig.read(script);
    if (config.out != null || config.job != null) _reportErrorsAtOnce();
    var film = FilmDoc.load(config.script)..swapGrounds(config.grounds);
    final draftOut = config.out;
    if (config.draft && config.job == null && draftOut != null) {
      config = config.withJob(draftJob(film, out: draftOut));
    }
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

/// When each stage of this launch was reached, for the timings a render's
/// report and `stills.json` carry.
final launchStamps = LaunchStamps();

/// Moments of a launch by name, and how long stretches of it took: what a
/// render or a stills run reports under `timings`, so the time a command
/// takes can be put down to its stages.
class LaunchStamps {
  final _at = <String, DateTime>{};
  final _spent = <String, int>{};

  /// Marks [name] as reached now (the first time only).
  void mark(String name) => _at.putIfAbsent(name, DateTime.now);

  /// Adds [d] to the stretch [name].
  void add(String name, Duration d) =>
      _spent[name] = (_spent[name] ?? 0) + d.inMicroseconds;

  /// Runs [body], adding the time it takes to [name].
  Future<T> time<T>(String name, Future<T> Function() body) async {
    final w = Stopwatch()..start();
    try {
      return await body();
    } finally {
      add(name, w.elapsed);
    }
  }

  /// Starts a warm app's next job: its stretches from none, its moments
  /// from now.
  void startJob() {
    _spent.clear();
    _at.removeWhere((k, _) => k != 'main');
  }

  /// The moments (wall-clock, ISO) and the stretches (milliseconds).
  Map<String, Object?> toJson() => {
    'at': {for (final e in _at.entries) e.key: e.value.toIso8601String()},
    'ms': {
      for (final e in _spent.entries)
        e.key: double.parse((e.value / 1000).toStringAsFixed(1)),
    },
  };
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

  /// Whether the stage shown is the warm-up pass's: its phones not rendered.
  bool _warming = false;
  String? _status;
  Ticker? _ticker;
  FilmSound? _sound;

  /// The film and the launch's settings: the widget's, or a warm app's
  /// current job's.
  late FilmDoc _film = widget.film;
  late ShotConfig _config = widget.config;

  bool get _rendering => _config.out != null || _job != null;

  ExportJob? get _job => _config.job;

  /// Pixels to a point: the job's frame's, else the film's two.
  double get _ratio => _job?.fit.ratio ?? shotPixelRatio;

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
    final line = '[${DateTime.now().toIso8601String()}] blaq_reel shot: $s';
    stdout.writeln(line);
    _serveLog?.writeln(line);
    final out = _jobOut;
    if (out != null && !_jobGone) {
      try {
        out.writeln(line);
      } on Object {
        _jobGone = true;
      }
    }
  }

  /// A warm app's log, its job's socket (which hears every line [_say]
  /// prints), and whether the command that sent the job has gone.
  IOSink? _serveLog;
  Socket? _jobOut;
  bool _jobGone = false;

  Future<void> _start() async {
    try {
      launchStamps.mark('firstFrame');
      if (_rendering) _say('started: the first frame is up');
      await launchStamps.time('fonts', loadBundledFonts);
      // The moving grounds' shaders (silk, mesh) and the grain.
      await launchStamps.time('groundShaders', GroundShaders.load);
      await launchStamps.time(
        'hostPrepare',
        () async => widget.host.prepare?.call(),
      );
      final spec = PhoneSpec(
        screen: widget.kit.device.size,
        bezel: widget.kit.device.bezel,
      );
      // A warm app's jobs each bring a film of their own.
      final serve = Platform.environment['BLAQ_REEL_SERVE'] ?? '';
      // Every voice line voiced (or read from where it was kept) before a
      // frame is drawn, so its captions are there from the first.
      if (_config.sound && serve.isEmpty) {
        _sound = await launchStamps.time(
          'soundPrepare',
          () => FilmSound.prepare(
            _film,
            root: Directory.current.path,
            ffmpeg: _config.ffmpeg,
            log: _say,
          ),
        );
      }
      // Brings flutter_scene's shaders up; each phone gets its own stage.
      await launchStamps.time('stage3d', () => Stage3DScene.create(spec: spec));
      launchStamps.mark('ready');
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
      if (serve.isNotEmpty) {
        await _serve(serve);
        return;
      }
      final render = _ShotRender(this);
      if (_config.stills != null) {
        await render.stills();
      } else {
        // `render --stills`: the sheet first, then the film.
        if (_config.stillsFirst case final pick?) {
          await render.stills(
            pick: pick,
            out: _config.stillsOut ?? '${_config.out}/stills',
          );
        }
        await render.run();
      }
      exit(0);
    } on Object catch (e, st) {
      _say('failed: $e\n$st');
      final job = _job;
      final out = job == null ? _config.out : File(job.file).parent.path;
      if (out != null) {
        File(job == null ? '$out/error.txt' : '${_stem(job.file)}.error.txt')
          ..createSync(recursive: true)
          ..writeAsStringSync('$e\n$st');
        exit(1);
      }
      if (mounted) setState(() => _status = '$e');
    }
  }

  /// Stays up as a warm app: listens on 127.0.0.1, writes where to
  /// [statePath], and takes stills jobs one at a time until it has been
  /// idle too long, its state file goes (another build's app took its
  /// place, or someone removed it), or a job fails.
  Future<void> _serve(String statePath) async {
    final idle = Duration(
      seconds:
          int.tryParse(Platform.environment['BLAQ_REEL_SERVE_IDLE'] ?? '') ??
          600,
    );
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final me = WarmState(
      pid: pid,
      port: server.port,
      token: WarmState.newToken(),
      build: ownBuildIdentity(),
      protocol: warmProtocol,
    );
    _serveLog = File('$statePath.log').openWrite();
    me.write(statePath);
    _say(
      'warm: listening on ${server.port} (pid $pid); quits after '
      '${idle.inSeconds} s idle',
    );
    var last = DateTime.now();
    var busy = false;
    Never quit(String why) {
      _say('warm: quitting ($why)');
      if (WarmState.read(statePath)?.pid == pid) {
        try {
          File(statePath).deleteSync();
        } on FileSystemException {
          // Gone already.
        }
      }
      exit(0);
    }

    Timer.periodic(const Duration(seconds: 2), (_) {
      if (busy) return;
      if (WarmState.read(statePath)?.pid != pid) {
        quit('its state file is gone');
      }
      if (DateTime.now().difference(last) > idle) quit('idle');
    });
    await for (final socket in server) {
      busy = true;
      var ok = true;
      try {
        ok = await _serveJob(socket, me.token);
      } finally {
        busy = false;
        last = DateTime.now();
      }
      if (!ok) quit('a job failed');
    }
  }

  /// One warm job from [socket]: its settings, its lock, its stills.
  /// False when it failed (the app then quits, so the next starts clean).
  Future<bool> _serveJob(Socket socket, String token) async {
    final first = Completer<String?>();
    socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (l) {
            if (!first.isCompleted) first.complete(l);
          },
          onDone: () {
            _jobGone = true;
            if (!first.isCompleted) first.complete(null);
          },
          onError: (Object _) {
            _jobGone = true;
            if (!first.isCompleted) first.complete(null);
          },
          cancelOnError: true,
        );
    final line = await first.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () => null,
    );
    Map<String, Object?>? ask;
    try {
      ask = line == null ? null : jsonDecode(line) as Map<String, Object?>;
    } on FormatException {
      ask = null;
    }
    if (ask == null || ask['token'] != token) {
      socket.destroy();
      return true;
    }
    _jobGone = false;
    _jobOut = socket;
    var code = 1;
    RenderLock? lock;
    var held = false;
    try {
      final lockPath = ask['lock'] as String?;
      if (lockPath != null) {
        lock = RenderLock(lockPath);
        await lock.take(waiting: _say);
      }
      held = true;
      _say(warmLockTaken);
      launchStamps
        ..startJob()
        ..mark('firstFrame');
      final env = (ask['env']! as Map).cast<String, String>();
      final config = ShotConfig.read(widget.config.script, env: env);
      if (config.stills == null || config.out == null) {
        throw StateError('a warm app takes stills only');
      }
      final film = FilmDoc.load(config.script)..swapGrounds(config.grounds);
      FrameClock.instance.inApp(
        () => setState(() {
          _film = film;
          _config = config;
        }),
      );
      _sound = config.sound
          ? await launchStamps.time(
              'soundPrepare',
              () => FilmSound.prepare(
                film,
                root: Directory.current.path,
                ffmpeg: config.ffmpeg,
                log: _say,
              ),
            )
          : null;
      await _ShotRender(this).stills();
      code = 0;
    } on Object catch (e, st) {
      _say('failed: $e\n$st');
      final out = _config.out;
      if (out != null) {
        File('$out/error.txt')
          ..createSync(recursive: true)
          ..writeAsStringSync('$e\n$st');
      }
    } finally {
      lock?.release();
      if (held && lock != null) _say(warmLockLetGo);
      _jobOut = null;
    }
    try {
      socket.writeln(jsonEncode({'exit': code}));
      await socket.flush();
      await socket.close();
    } on Object {
      // The command went away; it reads the job's files, if any.
    }
    socket.destroy();
    return code == 0;
  }

  void _mount(bool shown, {bool warming = false}) => FrameClock.instance.inApp(
    () => setState(() {
      _shown = shown;
      _warming = shown && warming;
      if (shown) {
        _generation++;
        _handle = FilmStageHandle();
      }
    }),
  );

  /// What a still's pixels are made from beyond the script (see
  /// [stillKey]): this build, the grounds swapped for this launch, the
  /// frame's alpha and ratio, and the voice-over's captions.
  Map<String, Object?> _stillLaunch() => {
    'build': ownBuildIdentity(),
    'grounds': {for (final e in _config.grounds.entries) e.key: e.value.words},
    'alpha': _config.alpha,
    'ratio': _ratio,
    'captions': [
      for (final p in _sound?.captions.phrases ?? const <CaptionPhrase>[])
        [
          p.from,
          p.to,
          for (final w in p.words) [w.word, w.start, w.end],
        ],
    ],
  };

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
            transparent: _config.alpha || _job?.kind == OutputKind.alpha,
            pixelRatio: _rendering ? _ratio : null,
            onClock: _rendering,
            drawPhones: !_warming,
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
  ShotConfig get config => app._config;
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
  ///
  /// [sub] draws it that many frames from its own moment (one of a motion
  /// blur's drawings).
  Future<int> _frame(int n, [double sub = 0]) async {
    if (app._jobGone) {
      throw StateError('the command that asked for these stills went away');
    }
    if (!_drawn) {
      _drawn = true;
      _note('first frame drawn');
    }
    // (Never before the film starts: the clock only runs forward, and the
    // first frame's earliest drawings would fall before 0 s.)
    var t =
        film.frameAt(n) +
        Duration(microseconds: (sub * 1e6 / film.fps).round());
    if (t < Duration.zero) t = Duration.zero;
    clock.inApp(() {
      app._handle.act(secondsOf(t));
      app._time.value = t;
    });
    await clock.step(t);
    var redraws = await clock.settle();
    // Pictures first shown on this frame (a device clip's frames) are
    // decoded before it is captured, so none is caught still blank.
    while (ReelImage.hasPending) {
      await ReelImage.decodePending();
      await clock.redraw();
      redraws += 1 + await clock.settle();
    }
    // A scene just mounted, or a part due at its lift on this frame that is
    // not found and read yet: found first, then acted on again.
    if (app._handle.takeMounted() || !app._handle.ready) {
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

  /// Frame [n]'s drawings across [blur]'s open shutter, in time order, and
  /// the time each stands for. At least the shutter's own number of
  /// drawings, evenly; where things move fast, closer together, so nothing
  /// moves more than a few pixels from one drawing to the next (64 at
  /// most): a fast fall smears, and does not step.
  ///
  /// When [still] says the first drawing is the same as the frame before's
  /// last, nothing is moving: that drawing is the frame. When [slow] says
  /// the first two drawings look the same, and the phones and parts moved
  /// under [slowest] pixels across the whole shutter, nothing moves fast
  /// enough to smear (a drifting ground, a slow camera): the first drawing
  /// is the frame (the second weighs nothing). A smear under a pixel or two
  /// cannot be seen, and those frames were most of a blurred render.
  Future<({List<T> drawings, List<double> weights, int redraws})> _shutter<T>(
    int n,
    MotionBlur blur,
    Future<T> Function() capture, {
    Future<bool> Function(T first)? still,
    Future<bool> Function(T a, T b)? slow,
  }) async {
    const slowest = 2.0;
    const most = 64, apart = 3.0;
    final open = blur.shutter.clamp(0.0, 360.0) / 360;
    final a = -open / 2, b = open / 2;
    final widest = (b - a) / math.max(1, blur.samples - 1);
    final narrowest = (b - a) / (most - 1);
    final times = <double>[];
    final drawings = <T>[];
    var redraws = 0;
    var o = a;
    redraws += await _frame(n, o);
    drawings.add(await capture());
    times.add(o);
    if (still != null && await still(drawings.first)) {
      return (drawings: drawings, weights: const [1.0], redraws: redraws);
    }
    var before = app._handle.motionMarks();
    var step = widest;
    while (o < b - 1e-9 && drawings.length < most) {
      o = math.min(b, o + step);
      redraws += await _frame(n, o);
      drawings.add(await capture());
      final marks = app._handle.motionMarks();
      // How far, in pixels, anything moved since the last drawing.
      var moved = 0.0;
      for (final e in marks.entries) {
        final was = before[e.key];
        if (was == null || was.length != e.value.length) continue;
        for (var k = 0; k < was.length; k++) {
          moved = math.max(moved, (e.value[k] - was[k]).distance);
        }
      }
      moved *= app._ratio;
      final taken = o - times.last;
      times.add(o);
      before = marks;
      if (drawings.length == 2 &&
          slow != null &&
          taken > 0 &&
          moved * (b - a) / taken < slowest &&
          await slow(drawings[0], drawings[1])) {
        return (
          drawings: drawings,
          weights: const [1.0, 0.0],
          redraws: redraws,
        );
      }
      step = moved <= 0 || taken <= 0
          ? widest
          : (apart * taken / moved).clamp(narrowest, widest);
    }
    // Each drawing stands for half the time to its neighbours.
    final weights = [
      for (var k = 0; k < times.length; k++)
        ((k + 1 < times.length ? times[k + 1] : times[k]) -
                (k > 0 ? times[k - 1] : times[k])) /
            2,
    ];
    if (weights.every((w) => w <= 0)) weights.fillRange(0, weights.length, 1);
    return (drawings: drawings, weights: weights, redraws: redraws);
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

  /// Plays the film once on the clock without capturing, then waits a
  /// moment of real time: work the app does off the main isolate
  /// (flutter_svg parses its icons in one outside debug builds), which the
  /// clock cannot wait for, is started by the pass and lands in the caches
  /// during it and the wait, so in the render it is already there on the
  /// frame that asks for it. The first way paused 12 ms on every frame
  /// ([ShotConfig.fullWarmUp]); one wait at the end leaves the same frames
  /// (checked on a film with SVG icons, with the Mac idle and overloaded)
  /// in about a third of the time.
  ///
  /// The phones' 3D bodies are not rendered on the pass: what it is for
  /// happens in the app's screens, and rendering the phones was nearly all
  /// of its time on a machine with no GPU (Khumio's draft on Linux: 115 s
  /// to 7 s, every frame after the same to the byte).
  Future<void> _warmUp([int? first, int? end]) async {
    final watch = Stopwatch()..start();
    final a = first ?? from, b = end ?? to;
    if (!config.warmUp) {
      _note('no warm-up pass');
      return;
    }
    clock.hold();
    final quick = !config.fullWarmUp;
    app._mount(true, warming: quick);
    var told = 0;
    for (var n = a; n < b; n++) {
      await _frame(n);
      if (!quick) {
        await FrameClock.realPause(const Duration(milliseconds: 12));
        await clock.redraw();
        await clock.settle();
      }
      // Progress for whoever watches the launch (not `frame n of N`,
      // which is the render's own).
      if (watch.elapsedMilliseconds - told > 2000) {
        told = watch.elapsedMilliseconds;
        _note('warming up: ${n - a + 1}/${b - a}');
      }
    }
    await FrameClock.realPause(Duration(milliseconds: quick ? 1500 : 400));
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
    // The film's own MP4 goes in segments kept between renders: each the
    // frames between one scene's start or end and the next, under the key
    // a still there would have (what draws it) with the render's own
    // settings. Exports, drafts, see-through films and the Mac's encoder
    // draw every frame as before.
    final spans = [
      for (var i = 0; i < film.scenes.length; i++)
        SceneSpan(film.scenes[i].name, film.startFrame(i), film.endFrame(i)),
    ];
    final segs =
        config.segments &&
            j == null &&
            !straight &&
            !config.frames &&
            config.encoder == ClipEncoder.ffmpeg
        ? [
            for (final r in segmentRanges(
              [for (final s in spans) s.start],
              [for (final s in spans) s.end],
              from,
              to,
            ))
              (
                from: r.from,
                to: r.to,
                key: sha256Of(
                  '${stillKey(film, r.from, launch: app._stillLaunch())}|'
                  '${r.from}-${r.to}|${config.preset}|crf18|'
                  '${film.export.motionBlur?.shutter}/'
                  '${film.export.motionBlur?.samples}|${config.blurBlend.name}',
                ),
              ),
          ]
        : null;
    final segDir = '${File(file).parent.path}/segments';
    bool keptAlready(String key) =>
        File('$segDir/$key.mp4').existsSync() &&
        File('$segDir/$key.json').existsSync();
    final dirty = segs?.where((s) => !keptAlready(s.key)).toList();
    if (segs != null && dirty!.length < segs.length) {
      _note(
        'segments: ${segs.length - dirty.length} of ${segs.length} kept '
        'from the last render, ${dirty.length} to draw',
      );
      // Warm the whole film, as a whole render does, so what is drawn
      // starts from the same state: warming only the frames drawn left the
      // app's own state (what its screens had been through) elsewhere, and
      // the first frames of a redrawn join came out unlike a whole
      // render's (14 of 1,800 on a 60 s Khumio film). About 8 s more.
      if (dirty.isNotEmpty) {
        await launchStamps.time('warmUp', _warmUp);
      }
    } else {
      await launchStamps.time('warmUp', _warmUp);
    }

    final format =
        j?.codec ?? (config.alpha ? ClipFormat.proRes4444 : ClipFormat.h264);
    // An H.264 film goes to the Mac's own encoder, in this process; the
    // see-through formats, or a Mac whose encoder will not load, to FFmpeg.
    ClipWriter? native;
    if (format == ClipFormat.h264 && config.encoder == ClipEncoder.native) {
      if (await loadNativeClip(log: _note)) {
        native = NativeClipEncoder.open(
          file,
          width: width,
          height: height,
          fps: film.fps,
          bitrate: config.bitrate,
        );
      } else {
        _note('the Mac encoder is not here ($nativeClipProblem): FFmpeg');
      }
    }
    Future<ClipWriter> ffmpegTo(String path) async => FfmpegClipWriter(
      await FrameEncoder.start(
        path,
        width: width,
        height: height,
        fps: film.fps,
        format: format,
        ffmpeg: config.ffmpeg,
        preset: j?.preset ?? config.preset,
        crf: j?.crf ?? 18,
      ),
    );
    final segmented = segs == null
        ? null
        : SegmentedClipWriter(
            file,
            dir: segDir,
            open: ffmpegTo,
            ffmpeg: config.ffmpeg,
          );
    final ClipWriter encoder =
        segmented ??
        native ??
        FfmpegClipWriter(
          await FrameEncoder.start(
            file,
            width: width,
            height: height,
            fps: film.fps,
            format: format,
            ffmpeg: config.ffmpeg,
            preset: j?.preset ?? config.preset,
            crf: j?.crf ?? 18,
          ),
        );
    _note('encoding with ${encoder.kind}');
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

    // Real motion blur: each frame drawn across its open shutter, in time
    // order, and averaged. A draft has none.
    final blur = j?.quality == ExportQuality.draft
        ? null
        : film.export.motionBlur;
    // The drawings are averaged on the GPU and read back once, unless the
    // shader will not load or the CPU's average is asked for.
    final gpu = blur != null && config.blurBlend == BlurBlend.gpu
        ? await GpuShutter.load()
        : null;
    if (blur != null) {
      _note(
        'motion blur: at least ${blur.samples} drawings a frame, more where '
        'things move fast, shutter ${blur.shutter}°, averaged on the '
        '${gpu == null ? 'CPU' : 'GPU'}',
      );
    }
    var mostDrawings = 1, allDrawings = 0, stillFrames = 0;
    // The last drawing of the frame before, kept to see whether anything
    // moved since (an opaque film only: a see-through one draws every
    // frame in full).
    ui.Image? last;
    // The GPU's average against the CPU's, on the frames checked.
    var checked = 0, checkMost = 0, checkPixels = 0;
    final clockWatch = Stopwatch()..start();
    clock.hold();
    app._mount(true);
    // Segments: the one frame n is in, whether frames were skipped before
    // it (kept segments), and where the drawn one's hashes and checks start.
    var seg = 0, skipped = false, segHashes = 0, segChecks = 0;
    for (var n = from; n < to; n++) {
      if (segs != null && segmented != null) {
        while (n >= segs[seg].to) {
          seg++;
        }
        final s = segs[seg];
        if (n == s.from) {
          final kept = segmented.kept(s.key);
          if (kept != null) {
            await segmented.reuse(s.key);
            hashes.addAll((kept['hashes'] as List? ?? const []).cast<String>());
            checks.addAll(
              (kept['checks'] as List? ?? const [])
                  .cast<Map<String, Object?>>(),
            );
            written += s.to - s.from;
            _note('frame $written of $total');
            skipped = true;
            n = s.to - 1;
            continue;
          }
          await segmented.begin(s.key);
          segHashes = hashes.length;
          segChecks = checks.length;
          if (skipped) {
            // After kept frames, the scenes start again from where they
            // mount, as a still's run does, so the frames match a whole
            // render's: the stage taken down, the clock let go and held
            // again from zero, the stage put back. Held on, the clock kept
            // the last drawn frame's time: a scene that began before it (a
            // join running across the kept frames' edge) was replayed
            // backwards ("before the last frame"), and what a scene set
            // going as it mounted (a seam's typing) ran from that stale
            // time, so a part due on it was looked for too soon.
            last?.dispose();
            last = null;
            app._mount(false);
            await clock.redraw();
            clock.release();
            await FrameClock.realPause(const Duration(milliseconds: 300));
            clock.hold();
            app._mount(true);
            for (var k = replayFrom(n, spans); k < n; k++) {
              redraws += await _frame(k);
            }
            skipped = false;
          }
        }
      }
      final t = film.frameAt(n);
      final one = Stopwatch()..start();
      Future<CapturedFrame> capture() => captureFrame(
        app._stageKey,
        pixelRatio: app._ratio,
        straight: straight,
      );
      final CapturedFrame frame;
      if (blur == null) {
        redraws += await _frame(n);
        frame = await capture();
      } else if (gpu != null) {
        final before = last;
        final shot = await _shutter(
          n,
          blur,
          () => captureImage(app._stageKey, pixelRatio: app._ratio),
          still: before == null || straight || config.blurCheck > 0
              ? null
              : (ui.Image first) => looksSame(before, first),
          slow: straight || config.blurCheck > 0
              ? null
              : (ui.Image a, ui.Image b) => looksSame(a, b, tolerance: 8),
        );
        redraws += shot.redraws;
        mostDrawings = math.max(mostDrawings, shot.drawings.length);
        allDrawings += shot.drawings.length;
        // The one drawing that weighs anything, for a still or slow frame.
        final only = shot.weights.where((w) => w > 0).length == 1
            ? shot.drawings[shot.weights.indexWhere((w) => w > 0)]
            : null;
        if (only != null) stillFrames++;
        before?.dispose();
        last = shot.drawings.last.clone();
        try {
          if (only != null) {
            frame = await readImage(only, straight: straight);
          } else {
            final mean = await gpu.blend(shot.drawings, shot.weights);
            try {
              frame = await readImage(mean, straight: straight);
            } finally {
              mean.dispose();
            }
          }
          if (config.blurCheck > 0 && (n - from) % config.blurCheck == 0) {
            final cpu = averageFrames([
              for (final d in shot.drawings)
                await readImage(d, straight: straight),
            ], shot.weights);
            final d = frameDifference(frame, cpu);
            checked++;
            checkMost = math.max(checkMost, d.most);
            checkPixels += d.pixels;
          }
        } finally {
          for (final d in shot.drawings) {
            d.dispose();
          }
        }
      } else {
        final shot = await _shutter(n, blur, capture);
        redraws += shot.redraws;
        mostDrawings = math.max(mostDrawings, shot.drawings.length);
        allDrawings += shot.drawings.length;
        frame = averageFrames(shot.drawings, shot.weights);
      }
      final drawn = one.elapsedMicroseconds;
      if (frame.width != width || frame.height != height) {
        throw StateError(
          'captured ${frame.width}x${frame.height}, not ${width}x$height',
        );
      }
      final captured = one.elapsedMicroseconds;
      final hash = config.hash ? frameSha256(frame.rgba) : '';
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
      if (segs != null && n == segs[seg].to - 1) {
        segmented?.note(hashes.sublist(segHashes), checks.sublist(segChecks));
      }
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
    last?.dispose();
    clock.release();
    if (blur != null) {
      _note(
        'motion blur: at most $mostDrawings drawings in a frame, '
        '${(allDrawings / math.max(1, to - from)).toStringAsFixed(1)} on '
        'average; $stillFrames frames still or slow, drawn once',
      );
      if (checked > 0) {
        _note(
          'blur check: $checked frames, GPU against CPU at most $checkMost '
          'apart, ${(checkPixels / checked).round()} pixels a frame differ',
        );
      }
    }
    launchStamps.add('frames', clockWatch.elapsed);
    _note('closing the clip');
    await launchStamps.time('encoderClose', () async {
      await encoder.close();
      await png?.close();
    });
    clockWatch.stop();
    // The sound, mixed and laid under the frames just encoded (step 5):
    // under the film's MP4 in every shape. An export's scene clips,
    // see-through films and layers are frames alone.
    final sound = straight || (j != null && j.kind != OutputKind.film)
        ? null
        : await launchStamps.time(
            'soundMix',
            () async => app._sound?.lay(encoder.path, log: _note),
          );
    launchStamps.mark('done');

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
      'encoder': encoder.kind,
      if (encoder.stats.isNotEmpty) 'encoderStats': encoder.stats,
      if (blur != null)
        'motionBlur': {
          'blend': gpu == null ? 'cpu' : 'gpu',
          'mostDrawings': mostDrawings,
          'meanDrawings': allDrawings / math.max(1, to - from),
          'stillFrames': stillFrames,
          if (checked > 0)
            'check': {
              'frames': checked,
              'mostApart': checkMost,
              'pixelsDifferingPerFrame': checkPixels / checked,
            },
        },
      'displayChanged': moved,
      ...held,
      'sound': sound,
      'timings': launchStamps.toJson(),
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
  ///
  /// [pick] and [out], when given, stand in for the launch's own: the
  /// stills `render --stills` draws before the film.
  Future<void> stills({StillsPick? pick, String? out}) async {
    out ??= config.out!;
    final asked = pick ?? config.stills!;
    Directory(out).createSync(recursive: true);
    final spans = [
      for (var i = 0; i < film.scenes.length; i++)
        SceneSpan(film.scenes[i].name, film.startFrame(i), film.endFrame(i)),
    ];
    final picked = stillsOf(asked, spans, film.fps);
    if (picked.isEmpty) throw StateError('no stills to draw');
    final stamps = launchStamps;
    // The stills are the size the stage is drawn at: the film's own, or a
    // draft's half of it when `render --draft --stills` draws them first.
    var width = (film.width * app._ratio / shotPixelRatio).round(),
        height = (film.height * app._ratio / shotPixelRatio).round();
    final launch = app._stillLaunch();
    final keys = {
      for (final s in picked) s.frame: stillKey(film, s.frame, launch: launch),
    };
    final rgba = <int, Uint8List>{};
    final hashes = <int, String>{};
    // Words over the frame that run onto a phone's screen, by still.
    final over = <int, List<String>>{};
    // `stills --changed`: a still whose key is last sheet's is kept as it
    // was drawn (read back and checked against its hash), not drawn again.
    final kept = <int>{};
    if (config.keepStills) {
      await stamps.time('keep', () async {
        final before = _lastStills('$out/stills.json');
        await Future.wait([
          for (final s in picked)
            if (before[keys[s.frame]] case final last?)
              () async {
                final bytes = await _readPng(
                  config.ffmpeg,
                  last.file,
                  width,
                  height,
                );
                if (bytes == null || frameSha256(bytes) != last.sha) return;
                final file = '$out/${s.fileName}';
                if (last.file != file) File(last.file).copySync(file);
                rgba[s.frame] = bytes;
                hashes[s.frame] = last.sha;
                over[s.frame] = last.words;
                kept.add(s.frame);
              }(),
        ]);
      });
    }
    final runs = stillRuns([
      for (final s in picked)
        if (!kept.contains(s.frame)) s.frame,
    ], spans);
    final drawing = runs.fold(0, (a, r) => a + r.frames);
    final toDraw = picked.length - kept.length;
    _note(
      'stills of ${film.name}: ${picked.length} moments'
      '${kept.isEmpty ? '' : ' (${kept.length} unchanged since the last sheet, kept)'}, '
      'drawing $drawing of ${film.frames} frames in ${runs.length} '
      'run${runs.length == 1 ? '' : 's'}',
    );
    final watch = Stopwatch()..start();
    final pending = <Future<void>>[];
    var done = 0, drawn = 0, told = 0;
    // What the platform told the app while the stills were drawn, and the
    // stills drawn while the window's display changed (twice over): those
    // may not match a render, so they get no key and are never kept.
    final held = <String>[];
    final unsure = <int>{};
    for (final run in runs) {
      for (var attempt = 1; ; attempt++) {
        final moved = await _stillsRun(
          run,
          onFrame: () {
            drawn++;
            if (watch.elapsedMilliseconds - told > 1000) {
              told = watch.elapsedMilliseconds;
              _note('frame $drawn of $drawing ($done of $toDraw stills)');
            }
          },
          onStill: (n, frame) {
            final bytes = frame.rgba;
            (width, height) = (frame.width, frame.height);
            rgba[n] = bytes;
            hashes[n] = frameSha256(bytes);
            over[n] = app._handle.wordsOverScreens();
            final file =
                '$out/${picked.firstWhere((s) => s.frame == n).fileName}';
            // Its PNG is made while the next frames draw.
            pending.add(
              stamps.time(
                'pngEach',
                () => _writePng(
                  config.ffmpeg,
                  bytes,
                  frame.width,
                  frame.height,
                  file,
                ),
              ),
            );
            if (attempt == 1) done++;
          },
        );
        held.addAll(clock.heldEvents);
        if (moved == null) break;
        if (attempt == 2) {
          unsure.addAll(run.capture);
          _note(
            'warning: the window\'s display changed while frames '
            '${run.from}-${run.to - 1} were drawn, twice ($moved); their '
            'stills may not match a render',
          );
          break;
        }
        // Frames from then on may not match another launch's: the run is
        // drawn again, on the display as it is now.
        _note(
          'the window\'s display changed while frames ${run.from}-'
          '${run.to - 1} were drawn ($moved); drawing them again',
        );
        await Future.wait(pending);
      }
      await FrameClock.realPause(const Duration(milliseconds: 300));
    }
    _note('frame $drawn of $drawing ($done of $toDraw stills)');
    final pngWatch = Stopwatch()..start();
    await Future.wait(pending);
    stamps.add('png', pngWatch.elapsed);
    // Last time's stills that are not this time's go.
    final files = {for (final s in picked) '$out/${s.fileName}'};
    for (final f in Directory(out).listSync().whereType<File>()) {
      if (RegExp(r'/f\d{4,}-[\d.]+s\.png$').hasMatch(f.path) &&
          !files.contains(f.path)) {
        f.deleteSync();
      }
    }
    final sheetWatch = Stopwatch()..start();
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
    stamps.add('contactSheet', sheetWatch.elapsed);
    // Stills drawn before a film leave `done` to the film: the app's quit
    // is timed from it.
    if (pick == null) stamps.mark('done');
    final seconds = watch.elapsedMicroseconds / 1e6;
    File('$out/stills.json').writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'film': film.name,
        'script': config.script,
        'size': [width, height],
        'fps': film.fps,
        'filmFrames': film.frames,
        'pick': asked.words,
        'contactSheet': contact,
        'framesDrawn': drawing,
        'kept': kept.length,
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
              'key': unsure.contains(s.frame) ? null : keys[s.frame],
              'kept': kept.contains(s.frame),
              if (over[s.frame] case final w? when w.isNotEmpty)
                'wordsOverScreen': w,
              if (unsure.contains(s.frame)) 'displayChanged': true,
            },
        ],
        'displayChanged': unsure.isNotEmpty,
        'heldEvents': held,
        'timings': stamps.toJson(),
      }),
    );
    _note(
      'drew $toDraw of ${picked.length} stills ($drawing frames) in '
      '${seconds.toStringAsFixed(1)}s; contact sheet $contact',
    );
    File('$out/stills.log.txt').writeAsStringSync('$_log');
  }

  /// `BLAQ_REEL_METRICS_AT=<frame>`: the window's metrics are said to
  /// change on that frame, once (to test the stills' redraw).
  static final _metricsAt = int.tryParse(
    Platform.environment['BLAQ_REEL_METRICS_AT'] ?? '',
  );
  static bool _metricsDone = false;

  /// Draws [run] once: its warm-up, then its frames from the scene's
  /// mount, [onFrame] after each and [onStill] with each still's pixels.
  /// Returns the first change of the window's display the clock held back
  /// meanwhile (the frames after it may not match a render), or null.
  Future<String?> _stillsRun(
    StillRun run, {
    required void Function() onFrame,
    required void Function(int frame, CapturedFrame captured) onStill,
  }) async {
    final stamps = launchStamps;
    await stamps.time('warmUp', () => _warmUp(run.from, run.to));
    clock.hold();
    app._mount(true);
    final want = run.capture.toSet();
    try {
      for (var n = run.from; n < run.to; n++) {
        await stamps.time('draw', () => _frame(n));
        if (n == _metricsAt && !_metricsDone) {
          // A test of what follows: the engine's own call, as when the
          // window's display changes.
          _metricsDone = true;
          clock.handleMetricsChanged();
        }
        onFrame();
        if (want.contains(n)) {
          final w = Stopwatch()..start();
          final frame = await captureFrame(
            app._stageKey,
            pixelRatio: app._ratio,
            straight: straight,
          );
          onStill(n, frame);
          stamps.add('capture', w.elapsed);
        }
      }
      for (final e in clock.heldEvents) {
        if (e.contains('metrics')) return e;
      }
      return null;
    } finally {
      app._mount(false);
      await clock.redraw();
      clock.release();
    }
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
                    // Matched to a widget on its screen yet.
                    'found': h?.kindOf(i) != null,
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

/// The last sheet's stills (`stills.json`) by key: their files, hashes and
/// the words that ran over a screen. None when there is no sheet, or one
/// written before keys.
Map<String, ({String file, String sha, List<String> words})> _lastStills(
  String path,
) {
  final f = File(path);
  if (!f.existsSync()) return const {};
  try {
    final j = jsonDecode(f.readAsStringSync()) as Map<String, Object?>;
    return {
      for (final s
          in (j['stills'] as List? ?? const []).cast<Map<String, Object?>>())
        if (s['key'] is String && s['sha256'] is String && s['file'] is String)
          s['key']! as String: (
            file: s['file']! as String,
            sha: s['sha256']! as String,
            words: [
              for (final w in s['wordsOverScreen'] as List? ?? const []) '$w',
            ],
          ),
    };
  } on Object {
    return const {};
  }
}

/// The PNG at [file] read back as RGBA through FFmpeg; null when it is not
/// there or not [width] × [height].
Future<Uint8List?> _readPng(
  String ffmpeg,
  String file,
  int width,
  int height,
) async {
  if (!File(file).existsSync()) return null;
  final p = await Process.start(ffmpeg, [
    '-loglevel', 'error', //
    '-i', file,
    '-f', 'rawvideo',
    '-pix_fmt', 'rgba',
    'pipe:1',
  ]);
  p.stderr.drain<void>().ignore();
  final b = BytesBuilder(copy: false);
  await p.stdout.forEach(b.add);
  if (await p.exitCode != 0) return null;
  final bytes = b.takeBytes();
  return bytes.length == width * height * 4 ? bytes : null;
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
  final why = p.stderr.transform(const SystemEncoding().decoder).join();
  p.stdin.add(rgba);
  await p.stdin.close();
  if (await p.exitCode != 0) {
    throw StateError(
      'FFmpeg could not write $file (${width}x$height, '
      '${rgba.length} bytes): ${(await why).trim()}',
    );
  }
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
