// The editor's window: Layers on the left, the Viewport in the middle, the
// Inspector on the right and the Timeline along the foot, over one scene
// file. The app's screen runs live in the viewport. While the playhead is
// dragged the stage follows at once; when it is let go (or play stops, or
// an action clip changes) the app is replayed on the frame clock from the
// scene's start to that frame, as the render plays it, so the frame shown
// is the frame that renders.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../clock/frame_clock.dart';
import '../../doc/film.dart';
import '../../doc/film_evaluate.dart';
import '../../doc/scene.dart';
import '../../doc/scene_script.dart';
import '../../fonts.dart';
import '../../notes/notes_controller.dart';
import '../../notes/notes_overlay.dart';
import '../../reel.dart';
import '../../script/starter.dart';
import '../../shot/film_stage.dart';
import '../../shot/shot_app.dart';
import '../../shot/shot_stage.dart';
import '../../spec.dart';
import '../../stage3d/phone_model.dart';
import '../../stage3d/stage.dart';
import '../../time.dart';
import '../editor_app.dart' show reelAppFolder;
import '../../export/job.dart' show FrameFit;
import '../../export/launch.dart';
import '../../export/plan.dart';
import 'controller.dart';
import 'export_panel.dart';
import 'export_tour.dart';
import 'film_panels.dart';
import 'film_tour.dart';
import 'notes_tour.dart';
import 'inspector.dart';
import 'layers_panel.dart';
import 'rebuild_tour.dart';
import 'script_pane.dart';
import 'script_tour.dart';
import 'sound_edit.dart';
import 'sound_tour.dart';
import 'timeline.dart';
import 'tour_driver.dart';
import 'ui.dart';
import 'viewport.dart';

/// Opens the editor on a film (against the app's folder): the one
/// `BLAQ_REEL_SHOT` names (a define, or the environment, as `blaq_reel
/// edit` launches it), else [shot], else the newest `.reel` in
/// `app_reels/shots/` ([editorShot]). The app's `app_reels/editor_main.dart`
/// holds only
///
/// ```dart
/// void main() => blaqReelStudio(host: host, kit: kit);
/// ```
///
/// and runs with `dart run blaq_reel edit app_reels/shots/promo.reel`, or
/// `flutter run -d macos -t ../editor_main.dart
/// --dart-define=BLAQ_REEL_SHOT=app_reels/shots/promo.reel` from
/// `app_reels/editor/`.
///
/// The same build renders: launched with `BLAQ_REEL_RENDER=<folder>` in
/// its environment (the Render button does this, with `BLAQ_REEL_SHOT`
/// naming the scene), it renders the scene on the frame clock in that
/// launch and quits, as `blaqReelShot` does. `BLAQ_REEL_JOB` (one file of
/// an export, as the Export dialog and `blaq_reel export` launch it) and
/// `BLAQ_REEL_PLAN` do the same.
///
/// `BLAQ_REEL_TOUR=<folder>` (a define, or the environment) opens a copy
/// of the scene, walks through the editor with real pointer events
/// (scrub, select, move a key, change its value and ease, drop a preset,
/// save, read back), writes a picture of the window at each step and a
/// `tour.json` of what it found to that folder, and quits.
void blaqReelStudio({
  required ReelHost host,
  required ReelKit kit,
  String? shot,
  String? root,
}) {
  const render = String.fromEnvironment('BLAQ_REEL_RENDER');
  if (render.isNotEmpty ||
      [
        'BLAQ_REEL_RENDER',
        'BLAQ_REEL_JOB',
        'BLAQ_REEL_PLAN',
      ].any((k) => (Platform.environment[k] ?? '').isNotEmpty)) {
    blaqReelShot(
      host: host,
      kit: kit,
      script: shot ?? starterShotPath,
      root: root,
    );
    return;
  }
  FrameClock.run(() {
    final dir = reelAppFolder(root);
    if (dir != null) Directory.current = dir;
    final opened = editorShot(shot);
    const defined = String.fromEnvironment('BLAQ_REEL_TOUR');
    final env = Platform.environment['BLAQ_REEL_TOUR'] ?? '';
    var tour = defined.isNotEmpty ? defined : (env.isNotEmpty ? env : null);
    var path = opened;
    // The script is the project: a .reel not made yet is imported from the
    // JSON scene beside it.
    String? imported;
    if (SceneDoc.isScript(opened) && !File(opened).existsSync()) {
      final json = '${opened.substring(0, opened.length - 5)}.json';
      if (File(json).existsSync()) {
        importSceneJson(json, opened);
        imported =
            'Imported ${File(json).uri.pathSegments.last} into '
            '${File(opened).uri.pathSegments.last}';
      }
    }
    // Nor a JSON one: the scene starts as the starter, the kit's first
    // screen on the phone, so a new project opens on something to work on.
    if (SceneDoc.isScript(opened) && !File(opened).existsSync()) {
      imported = writeStarter(opened, kit);
    }
    const scriptDefined = String.fromEnvironment('BLAQ_REEL_SCRIPT_TOUR');
    final scriptEnv = Platform.environment['BLAQ_REEL_SCRIPT_TOUR'] ?? '';
    final scriptTour = scriptDefined.isNotEmpty
        ? scriptDefined
        : (scriptEnv.isNotEmpty ? scriptEnv : null);
    String copyName(String dir, String tag) {
      final name = File(opened).uri.pathSegments.last;
      final dot = name.lastIndexOf('.');
      return '$dir/${name.substring(0, dot)}-$tag${name.substring(dot)}';
    }

    const filmDefined = String.fromEnvironment('BLAQ_REEL_FILM_TOUR');
    final filmEnv = Platform.environment['BLAQ_REEL_FILM_TOUR'] ?? '';
    final filmTour = filmDefined.isNotEmpty
        ? filmDefined
        : (filmEnv.isNotEmpty ? filmEnv : null);
    const exportDefined = String.fromEnvironment('BLAQ_REEL_EXPORT_TOUR');
    final exportEnv = Platform.environment['BLAQ_REEL_EXPORT_TOUR'] ?? '';
    final exportTour = exportDefined.isNotEmpty
        ? exportDefined
        : (exportEnv.isNotEmpty ? exportEnv : null);
    const notesDefined = String.fromEnvironment('BLAQ_REEL_NOTES_TOUR');
    final notesEnv = Platform.environment['BLAQ_REEL_NOTES_TOUR'] ?? '';
    final notesTour = notesDefined.isNotEmpty
        ? notesDefined
        : (notesEnv.isNotEmpty ? notesEnv : null);
    const soundDefined = String.fromEnvironment('BLAQ_REEL_SOUND_TOUR');
    final soundEnv = Platform.environment['BLAQ_REEL_SOUND_TOUR'] ?? '';
    final soundTour = soundDefined.isNotEmpty
        ? soundDefined
        : (soundEnv.isNotEmpty ? soundEnv : null);
    const rebuildDefined = String.fromEnvironment('BLAQ_REEL_REBUILD');
    final rebuildEnv = Platform.environment['BLAQ_REEL_REBUILD'] ?? '';
    final rebuild = rebuildDefined.isNotEmpty
        ? rebuildDefined
        : (rebuildEnv.isNotEmpty ? rebuildEnv : null);
    if (notesTour != null) {
      // The notes tour works on a copy of the shot, beside its pictures.
      Directory(notesTour).createSync(recursive: true);
      path = copyName(notesTour, 'notes');
      File(opened).copySync(path);
      tour = notesTour;
    } else if (soundTour != null) {
      // The sound tour puts sound on the shot itself (step 5).
      Directory(soundTour).createSync(recursive: true);
      tour = soundTour;
    } else if (filmTour != null) {
      // The film tour builds a film from a seed of one scene, beside its
      // pictures; the shot named is only read, to compare with.
      Directory(filmTour).createSync(recursive: true);
      path = FilmTour.file;
      File(path)
        ..createSync(recursive: true)
        ..writeAsStringSync(FilmTour.seed);
      tour = filmTour;
    } else if (rebuild != null) {
      // The rebuild starts from an empty scene like the shot, beside its
      // pictures; the shot itself is only read.
      Directory(rebuild).createSync(recursive: true);
      path = copyName(rebuild, 'rebuilt');
      emptyLike(SceneDoc.load(opened)).save(path);
      tour = rebuild;
    } else if (exportTour != null) {
      // The export tour edits a copy, and exports beside its pictures.
      Directory(exportTour).createSync(recursive: true);
      path = copyName(exportTour, 'tour');
      File(opened).copySync(path);
      tour = exportTour;
    } else if (scriptTour != null) {
      // The script tour edits a copy too.
      Directory(scriptTour).createSync(recursive: true);
      path = copyName(scriptTour, 'tour');
      File(opened).copySync(path);
      tour = scriptTour;
    } else if (tour != null) {
      // The tour edits a copy, never the scene itself.
      Directory(tour).createSync(recursive: true);
      path = copyName(tour, 'tour');
      File(opened).copySync(path);
    }
    runApp(
      StudioApp(
        host: host,
        kit: kit,
        ctrl: EditorController(path: path, film: FilmDoc.load(path))
          ..status = imported ?? '',
        tourDir: tour,
        rebuild: rebuild != null,
        scriptTour: scriptTour != null,
        filmTour: filmTour != null,
        exportTour: exportTour != null,
        notesTour: notesTour != null,
        soundTour: soundTour != null,
        target: filmTour != null ? opened : null,
      ),
    );
  });
}

/// Where a new project's starter film is, against the app's folder.
const starterShotPath = 'app_reels/shots/first.reel';

/// The film the editor opens: the one `BLAQ_REEL_SHOT` names (a define, or
/// the environment), else [given], else the `.reel` in [shots] changed
/// last, else [starterShotPath] (written as the starter when it is not
/// there). Paths are against the app's folder, or absolute.
String editorShot(String? given, {String shots = 'app_reels/shots'}) {
  const defined = String.fromEnvironment('BLAQ_REEL_SHOT');
  final env = Platform.environment['BLAQ_REEL_SHOT'] ?? '';
  if (defined.isNotEmpty) return defined;
  if (env.isNotEmpty) return env;
  if (given != null && given.isNotEmpty) return given;
  final dir = Directory(shots);
  final films = dir.existsSync()
      ? [
          for (final f in dir.listSync().whereType<File>())
            if (f.path.endsWith('.reel')) f,
        ]
      : <File>[];
  if (films.isEmpty) return starterShotPath;
  films.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
  return '$shots/${films.first.uri.pathSegments.last}';
}

/// Writes the starter scene ([starterScript]) to [path], which is not
/// there yet: named after the file, showing [kit]'s first screen (`home`
/// when the kit has none staged; the stage then says so). Returns what to
/// tell the person.
String writeStarter(String path, ReelKit kit) {
  final file = File(path);
  final name = file.uri.pathSegments.last;
  final first = kit.screens.entries.firstOrNull;
  final screen = first?.key ?? 'home';
  file
    ..createSync(recursive: true)
    ..writeAsStringSync(
      starterScript(
        name: name.substring(0, name.lastIndexOf('.')),
        screen: screen,
        label: first?.value.label,
      ),
    );
  return first == null
      ? 'Made $name. Stage a screen as “home” in app_reels/kit.dart to see it.'
      : 'Made $name: ${first.value.label} on the phone.';
}

R _rootZone<R>(R Function() body) => Zone.root.run(body);

/// The editor's window.
class StudioApp extends StatefulWidget {
  /// The window, editing [ctrl]'s scene.
  const StudioApp({
    super.key,
    required this.host,
    required this.kit,
    required this.ctrl,
    this.tourDir,
    this.rebuild = false,
    this.scriptTour = false,
    this.filmTour = false,
    this.exportTour = false,
    this.notesTour = false,
    this.soundTour = false,
    this.target,
  });

  /// Whether the tour is step 6's walk through the export ([ExportTour]).
  final bool exportTour;

  /// How the app's screens are drawn.
  final ReelHost host;

  /// The app's screens and phone.
  final ReelKit kit;

  /// The editor's state.
  final EditorController ctrl;

  /// Where a tour writes its pictures; null for none.
  final String? tourDir;

  /// Whether the tour is the rebuild by hand ([RebuildTour]).
  final bool rebuild;

  /// Whether the tour is step 3's walk through the script ([ScriptTour]).
  final bool scriptTour;

  /// Whether the tour is step 4's film built by hand ([FilmTour]).
  final bool filmTour;

  /// Whether the tour is step 7's notes, answered by Claude ([NotesTour]).
  final bool notesTour;

  /// Whether the tour is step 5's sound on the shot ([SoundTour]).
  final bool soundTour;

  /// The film the film tour aims to rebuild, to compare with.
  final String? target;

  @override
  State<StudioApp> createState() => StudioAppState();
}

/// The window's state: also what the tour drives.
class StudioAppState extends State<StudioApp>
    with SingleTickerProviderStateMixin {
  /// The editor's state.
  EditorController get ctrl => widget.ctrl;

  /// The whole window, for pictures of it.
  final shotKey = GlobalKey();

  /// The stage alone.
  final stageKey = GlobalKey();
  final _focus = FocusNode();
  final _stageTime = ValueNotifier<Duration>(Duration.zero);
  Stage3DPool? _pool;
  FilmStageHandle _film = FilmStageHandle();
  late final ShotStageHandle _handle = LiveSceneHandle(
    () => _film.scene(ctrl.sceneIndex),
  );
  Set<int>? _only;
  int _generation = 0;
  bool _frozen = true;
  bool _replaying = false;
  double? _pending;
  String? _busy = 'Starting …';
  String? _error;
  Ticker? _ticker;
  double _playFrom = 0;
  AppLaunch? _render;

  /// Whether the app is being replayed to a moment (or one is waiting).
  bool get replaying => _replaying || _pending != null;

  /// Whether a render is running in its own launch.
  bool get rendering => _render != null;

  /// The stage's handle for the scene being edited: where its layers are
  /// drawn, and its camera.
  ShotStageHandle get stageHandle => _handle;

  /// The film stage's handle: every scene showing.
  FilmStageHandle get filmHandle => _film;

  /// How long the last exact replay took, in milliseconds.
  int lastReplayMs = 0;

  /// How many frames the last exact replay stepped.
  int lastReplayFrames = 0;

  /// A picture of the stage to take on the last frame of the next replay,
  /// before the app is held still (for the tour's checks).
  String? captureOnReplay;

  /// What the middle of the window shows: the canvas, the canvas and the
  /// script side by side, or the script.
  PaneMode mode = PaneMode.split;

  /// Shows [m] in the middle of the window.
  void setMode(PaneMode m) => setState(() => mode = m);

  /// The Script pane, for a scripted run.
  final scriptKey = GlobalKey<ScriptPaneState>();

  /// The Timeline, for a scripted run.
  final timelineKey = GlobalKey<TimelineState>();

  /// The film's lanes, for a scripted run.
  final filmTimelineKey = GlobalKey<FilmTimelineState>();

  Timer? _watch;

  /// The notes, and Claude's work on them.
  late final NotesController notes = NotesController(ctrl)
    ..offClock = _rootZone
    ..inApp = FrameClock.instance.inApp
    ..beforeAsk = (() => scriptKey.currentState?.flush())
    ..reveal = (line) => WidgetsBinding.instance.addPostFrameCallback(
      (_) => scriptKey.currentState?.reveal(line),
    );

  @override
  void initState() {
    super.initState();
    NotesController.attach(ctrl, notes);
    ctrl.onSettle = (t) => unawaited(_settle(t));
    ctrl.onPlay = _play;
    ctrl.onReloaded = _reloaded;
    ctrl.openExport = () => setState(() => exportOpen = true);
    ctrl.time.addListener(_follow);
    ctrl.addListener(_noteKinds);
    ctrl.addListener(_followFilm);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => FrameClock.offClock(_start),
    );
    // The file is the project: a change on disk (by hand, or Claude) is
    // read again.
    _watch = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_replaying && widget.tourDir == null) ctrl.checkFile();
    });
  }

  @override
  void dispose() {
    _watch?.cancel();
    notes.dispose();
    _ticker?.dispose();
    _focus.dispose();
    ctrl.time.removeListener(_follow);
    super.dispose();
  }

  Future<void> _start() async {
    try {
      await loadBundledFonts();
      await widget.host.prepare?.call();
      final spec = PhoneSpec(
        screen: widget.kit.device.size,
        bezel: widget.kit.device.bezel,
      );
      // Brings flutter_scene's shaders up; each phone of each scene gets a
      // stage of its own from the pool.
      await Stage3DScene.create(spec: spec);
      FrameClock.instance.inApp(
        () => setState(() => _pool = Stage3DPool(spec)),
      );
      await _settle(0);
      if (widget.tourDir != null) {
        await FrameClock.offClock<void>(
          () => widget.exportTour
              ? ExportTour(this).run()
              : widget.notesTour
              ? NotesTour(this).run()
              : widget.soundTour
              ? SoundTour(this).run()
              : widget.filmTour
              ? FilmTour(this).run()
              : widget.rebuild
              ? RebuildTour(this).run()
              : widget.scriptTour
              ? ScriptTour(this).run()
              : StudioTour(this).run(),
        );
      }
    } on Object catch (e, st) {
      debugPrint('blaq_reel editor: $e\n$st');
      FrameClock.instance.inApp(() => setState(() => _error = '$e'));
    }
  }

  /// The playhead moved by hand or by play: the stage follows at once, and
  /// the app hears what the scene's actions have done by then.
  void _follow() {
    if (_replaying) return;
    final ft = ctrl.filmT;
    _film.act(ft);
    _stageTime.value = ft.s;
  }

  /// The scene being edited changed (its playhead may be where it was on
  /// its own clock, a new place on the film's): the stage follows.
  void _followFilm() {
    if (_replaying) return;
    if ((secondsOf(_stageTime.value) - ctrl.filmT).abs() > 1e-6) _follow();
  }

  /// Once a part is found, its kind is noted (it picks the default look a
  /// lift leaves).
  void _noteKinds() {
    for (var i = 0; i < ctrl.scene.parts.length; i++) {
      final k = _handle.kindOf(i);
      if (k != null && ctrl.scene.parts[i].partKind == null) {
        ctrl.noteKind(i, k);
      }
    }
  }

  /// Shows the playhead exactly: the stage mounted afresh and the apps
  /// replayed on the frame clock from the start of the earliest scene
  /// showing then (through a join, both scenes play), each frame stepped at
  /// its own time with the scenes' actions applied, as a render does. Then
  /// the apps' own animations are held still on that frame.
  Future<void> _settle(double t) async {
    if (_pool == null) return;
    if (_replaying) {
      _pending = t;
      return;
    }
    if (ctrl.playing) {
      _ticker?.stop();
      ctrl.playing = false;
    }
    _replaying = true;
    final watch = Stopwatch()..start();
    final clock = FrameClock.instance;
    final film = ctrl.film;
    final ft = ctrl.filmT;
    final n = (ft * film.fps)
        .round()
        .clamp(0, math.max(0, film.frames - 1))
        .toInt();
    final shown = {for (final s in evaluateFilm(film, ft).scenes) s.index};
    final from = shown.isEmpty
        ? 0
        : shown.map(film.startFrame).reduce(math.min);
    try {
      await FrameClock.offClock(() async {
        clock.hold();
        clock.inApp(() {
          setState(() {
            _generation++;
            _film = FilmStageHandle();
            _only = shown;
            _frozen = false;
            _busy = null;
          });
        });
        for (var k = from; k <= n; k++) {
          final tk = film.frameAt(k);
          clock.inApp(() {
            _film.act(secondsOf(tk));
            _stageTime.value = tk;
          });
          // The clock starts from 0 at each hold; the apps only see time go
          // by from when their scene starts.
          await clock.step(film.frameAt(k - from));
          await clock.settle();
          if (_film.takeMounted()) {
            await _ready(clock, _film);
            clock.inApp(() {
              _film.act(secondsOf(tk));
              _film.refresh();
            });
            await clock.redraw();
            await clock.settle();
          }
        }
        final grab = captureOnReplay;
        if (grab != null) {
          captureOnReplay = null;
          await _grabStage(grab);
        }
        clock.inApp(() => setState(() => _frozen = true));
        await clock.redraw();
        await clock.settle();
        clock.release();
        // The next real frame carries on from the clock's last, so nothing
        // the app animates jumps when it runs again.
        SchedulerBinding.instance.resetEpoch();
      });
    } on Object catch (e, st) {
      if (clock.held) clock.release();
      debugPrint('blaq_reel editor: replay failed: $e\n$st');
    } finally {
      _replaying = false;
      lastReplayMs = watch.elapsedMilliseconds;
      lastReplayFrames = n - from + 1;
      if (ctrl.status.isEmpty || ctrl.status.startsWith('Exact')) {
        ctrl.status =
            'Exact frame $n: replayed ${n - from + 1} frames in '
            '$lastReplayMs ms';
      }
      if (mounted) setState(() {});
      _noteKinds();
      final again = _pending;
      _pending = null;
      if (again != null) await _settle(again);
    }
  }

  Future<void> _grabStage(String path) async {
    final boundary = stageKey.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary) return;
    final image = await boundary.toImage(pixelRatio: shotPixelRatio);
    final png = await image.toByteData(format: ImageByteFormat.png);
    image.dispose();
    File(path).writeAsBytesSync(png!.buffer.asUint8List());
  }

  /// Draws the frame again until every scene showing has found its parts
  /// and read their grounds, then twice more so their copies are laid out.
  static Future<void> _ready(FrameClock clock, FilmStageHandle film) async {
    final watch = Stopwatch()..start();
    while (!film.ready && watch.elapsed < const Duration(seconds: 20)) {
      await FrameClock.realPause(const Duration(milliseconds: 4));
      await clock.redraw();
      await clock.settle();
    }
    for (var k = 0; k < 2; k++) {
      clock.inApp(film.refresh);
      await clock.redraw();
      await clock.settle();
    }
  }

  void _play(bool play) {
    if (play == ctrl.playing) return;
    if (play) {
      final film = ctrl.film;
      if (ctrl.filmT >= film.duration - 1.5 / film.fps) ctrl.scrubFilm(0);
      ctrl.playing = true;
      _frozen = false;
      _only = null;
      // Play runs on the film's clock, through the joins into the scenes
      // after.
      _playFrom = ctrl.filmT;
      _ticker ??= createTicker((elapsed) {
        final film = ctrl.film;
        final t = _playFrom + elapsed.inMicroseconds / 1e6;
        if (t >= film.duration - 1 / film.fps) {
          ctrl.scrubFilm(film.duration);
          _play(false);
          return;
        }
        ctrl.scrubFilm(t);
      });
      _ticker!.start();
      // The sound plays with the picture, from the same moment (step 5).
      soundEditorOf(ctrl).play(_playFrom);
      setState(() {});
      ctrl.refresh();
    } else {
      _ticker?.stop();
      soundEditorOf(ctrl).stop();
      if (!ctrl.playing) return;
      ctrl.playing = false;
      ctrl.scrub(ctrl.localT);
      setState(() {});
      unawaited(_settle(ctrl.localT));
    }
  }

  void _reloaded() {
    setState(() => _generation++);
    unawaited(_settle(ctrl.localT));
  }

  /// Saves the scene, then renders it in a launch of its own: this same
  /// app, started with `BLAQ_REEL_RENDER`, renders on the frame clock and
  /// quits. The launch takes the machine's render lock (as `blaq_reel
  /// render` does) and is watched: one that draws no first frame, or stops
  /// making progress, is killed rather than left running.
  Future<void> render() async {
    if (_render != null) return;
    scriptKey.currentState?.flush();
    if (!ctrl.script.ok) {
      final e = ctrl.script.errors.first;
      _say(
        'Fix the script first: ${ctrl.script.where(e.span.start)} '
        '${e.message}',
      );
      return;
    }
    if (ctrl.dirty) ctrl.save();
    final root = Directory.current.path;
    final name = ctrl.film.name;
    final out = '$root/app_reels/out/render/$name';
    final launch = AppLaunch(
      app: Platform.resolvedExecutable,
      environment: {
        for (final k in const [
          'BLAQ_REEL_FRAMES',
          'BLAQ_REEL_FFMPEG',
          'BLAQ_REEL_PRESET',
        ])
          if (Platform.environment[k] != null) k: Platform.environment[k]!,
        'BLAQ_REEL_ROOT': root,
        'BLAQ_REEL_RENDER': out,
        'BLAQ_REEL_SHOT': File(ctrl.path).absolute.path,
      },
      log: (m) => _say('Render: $m'),
      diagnose: (n) => '$out/launch.txt.hang-$n.txt',
      onLine: (line) {
        final i = line.indexOf(appLineMark);
        if (i >= 0) _say(line.substring(i + appLineMark.length));
      },
    );
    _render = launch;
    await FrameClock.offClock(() async {
      try {
        _say('Rendering $name in its own launch …');
        final r = await RenderLock.around(
          RenderLock.machineDefault(),
          launch.run,
          waiting: _say,
        );
        File('$out/launch.txt')
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(r.output);
        _say(
          r.ok
              ? 'Rendered: $out/$name.mp4'
              : 'The render failed (${r.problem}): see $out/launch.txt'
                    '${File('$out/error.txt').existsSync() ? ' and error.txt' : ''}',
        );
      } on Object catch (e) {
        _say('Could not start the render: $e');
      } finally {
        _render = null;
      }
    });
  }

  void _say(String s) {
    FrameClock.instance.inApp(() {
      ctrl.status = s;
      ctrl.refresh();
    });
  }

  KeyEventResult _key(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    // Typing into a field is the field's.
    if (FocusManager.instance.primaryFocus != _focus) {
      return KeyEventResult.ignored;
    }
    final meta = HardwareKeyboard.instance.isMetaPressed;
    final frame = 1 / ctrl.film.fps;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.space:
        ctrl.togglePlay();
      case LogicalKeyboardKey.keyZ when meta:
        HardwareKeyboard.instance.isShiftPressed ? ctrl.redo() : ctrl.undo();
      case LogicalKeyboardKey.escape
          when notes.tool != NoteTool.none || notes.draft != null:
        notes.cancelDraft();
      case LogicalKeyboardKey.escape when ctrl.detaching:
        ctrl.toggleDetach();
      case LogicalKeyboardKey.keyS when meta:
        scriptKey.currentState?.flush();
        ctrl.save();
      case LogicalKeyboardKey.keyR when meta:
        ctrl.reload();
      case LogicalKeyboardKey.arrowRight:
        ctrl.settle(ctrl.localT + frame);
      case LogicalKeyboardKey.arrowLeft:
        ctrl.settle(ctrl.localT - frame);
      case LogicalKeyboardKey.delete || LogicalKeyboardKey.backspace:
        ctrl.deleteSelectedKey();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// Whether the Export dialog is open.
  bool exportOpen = false;

  /// The Export dialog, while open.
  final exportKey = GlobalKey<ExportDialogState>();

  /// The frame the viewport shows the film in: its own, or the shape it
  /// is seen in (step 6).
  FrameFit get fit => fitOf(ctrl.film, ctrl.previewFormat);

  /// The stage's frame, in its points.
  Size get frame {
    final f = fit;
    return Size(f.pointsWidth, f.pointsHeight);
  }

  /// Saves the film for an export; false (and says why) when the script
  /// has an error.
  bool saveForExport() {
    scriptKey.currentState?.flush();
    if (!ctrl.script.ok) {
      final e = ctrl.script.errors.first;
      _say(
        'Fix the script first: ${ctrl.script.where(e.span.start)} '
        '${e.message}',
      );
      return false;
    }
    if (ctrl.dirty) ctrl.save();
    return true;
  }

  @override
  Widget build(BuildContext context) => WidgetsApp(
    color: St.accent,
    debugShowCheckedModeBanner: false,
    title: 'BlaqReel',
    builder: (context, _) => DefaultTextStyle(
      style: St.body,
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _key,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTapDown: (_) {
            if (FocusManager.instance.primaryFocus != _focus) {
              _focus.requestFocus();
            }
          },
          child: RepaintBoundary(
            key: shotKey,
            child: ColoredBox(
              color: St.bg,
              child: Stack(
                children: [
                  Positioned.fill(child: _body()),
                  if (exportOpen)
                    Positioned.fill(
                      child: ExportDialog(
                        key: exportKey,
                        ctrl: ctrl,
                        beforeRun: saveForExport,
                        onClose: () => setState(() => exportOpen = false),
                        // A tour exports beside its pictures.
                        out: widget.tourDir == null
                            ? null
                            : '${widget.tourDir}/export',
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _body() {
    if (_error != null) {
      return Center(
        child: Text(_error!, style: const TextStyle(color: St.bad)),
      );
    }
    final pool = _pool;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TopBar(app: this),
            const SizedBox(height: 8),
            SceneStrip(ctrl: ctrl, kit: widget.kit),
            const SizedBox(height: 8),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 250,
                    child: LayersPanel(ctrl: ctrl, kit: widget.kit),
                  ),
                  const SizedBox(width: 10),
                  _viewportSlot(
                    pool == null
                        ? const Panel(
                            child: Center(
                              child: Text(
                                'Loading the stage …',
                                style: St.body,
                              ),
                            ),
                          )
                        : StageViewport(
                            ctrl: ctrl,
                            handle: _handle,
                            overlays: const [
                              selectionOverlay,
                              pathOverlay,
                              handleOverlay,
                              notesOverlay,
                            ],
                            frame: frame,
                            busy: _busy,
                            stage: RepaintBoundary(
                              key: stageKey,
                              child: FilmStage(
                                key: ValueKey(_generation),
                                host: widget.host,
                                kit: widget.kit,
                                film: ctrl.film,
                                pool: pool,
                                time: _stageTime,
                                edits: ctrl.edits,
                                handle: _film,
                                focus: ctrl.sceneIndex,
                                only: _only,
                                frozen: _frozen && !ctrl.playing,
                                // The render's own raster, so the preview is
                                // the frame that renders.
                                pixelRatio: shotPixelRatio,
                                // Its 3D layer steps on the frame clock too
                                // (still between replays, as nothing in the
                                // scene moves on its own).
                                onClock: true,
                                // The editor's own view camera and onion
                                // skin; a render has neither.
                                viewCamera: ctrl.view,
                                onion: ctrl.onion ? ctrl.selected : null,
                                // Seen in another shape: its frame and its
                                // nudges, as the export draws it.
                                frameSize: ctrl.preview == null ? null : frame,
                                framing: ctrl.preview == null
                                    ? const {}
                                    : framingOf(
                                        ctrl.film,
                                        ctrl.previewFormat,
                                        fit,
                                      ),
                                fovScale: fit.fovScale,
                                // The voice-over's captions (step 5).
                                captions: soundEditorOf(ctrl).captions,
                              ),
                            ),
                          ),
                  ),
                  if (mode != PaneMode.canvas) ...[
                    if (mode == PaneMode.split) const SizedBox(width: 10),
                    Expanded(
                      flex: 6,
                      child: ScriptPane(key: scriptKey, ctrl: ctrl),
                    ),
                  ],
                  const SizedBox(width: 10),
                  SizedBox(width: 340, child: Inspector(ctrl: ctrl)),
                ],
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              // The Sound lanes (Music, Cues, Voice) take 57 of it.
              height: 186,
              child: FilmTimeline(key: filmTimelineKey, ctrl: ctrl),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 236,
              child: Timeline(key: timelineKey, ctrl: ctrl),
            ),
          ],
        ),
      ),
    );
  }

  /// The viewport's place: most of the middle, half of it beside the
  /// script, or kept (unseen, still running) while the script fills it.
  Widget _viewportSlot(Widget viewport) => switch (mode) {
    PaneMode.canvas => Expanded(child: viewport),
    PaneMode.split => Expanded(flex: 5, child: viewport),
    PaneMode.script => Offstage(child: SizedBox(width: 560, child: viewport)),
  };
}

/// What the middle of the window shows.
enum PaneMode {
  /// The canvas alone.
  canvas('Canvas'),

  /// The canvas and the script side by side.
  split('Split'),

  /// The script alone.
  script('Script');

  const PaneMode(this.label);

  /// How the toggle names it.
  final String label;
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.app});
  final StudioAppState app;

  @override
  Widget build(BuildContext context) {
    final ctrl = app.ctrl;
    final file = File(ctrl.path).uri.pathSegments.last;
    return SizedBox(
      height: 36,
      child: Row(
        children: [
          const SizedBox(width: 4),
          const Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Blaq',
                  style: TextStyle(
                    color: St.fg,
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
                TextSpan(
                  text: 'Reel',
                  style: TextStyle(
                    color: St.accent,
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: St.panel,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: St.accent),
            ),
            child: Text(
              ctrl.film.isFilm
                  ? '${ctrl.film.name} · ${ctrl.film.width}×${ctrl.film.height} · ${ctrl.film.fps} fps · ${secs(ctrl.film.duration)} · ${ctrl.film.scenes.length} scenes'
                  : '${ctrl.scene.name} · ${ctrl.scene.width}×${ctrl.scene.height} · ${ctrl.scene.fps} fps · ${secs(ctrl.scene.duration)}',
              style: St.num,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '$file${ctrl.dirty ? ' · edited' : ''}',
            style: const TextStyle(
              color: St.fg3,
              fontSize: 11.5,
              fontFamily: St.mono,
            ),
          ),
          const SizedBox(width: 14),
          for (final m in PaneMode.values) ...[
            Chip(
              m.label,
              key: ValueKey('mode-${m.name}'),
              on: app.mode == m,
              onTap: () => app.setMode(m),
            ),
            const SizedBox(width: 4),
          ],
          const Spacer(),
          Flexible(
            flex: 3,
            child: Text(
              ctrl.status,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: const TextStyle(color: St.fg2, fontSize: 11.5),
            ),
          ),
          const SizedBox(width: 12),
          Btn(
            'Undo',
            key: const ValueKey('undo'),
            onTap: ctrl.canUndo ? ctrl.undo : null,
          ),
          const SizedBox(width: 6),
          Btn(
            'Redo',
            key: const ValueKey('redo'),
            onTap: ctrl.canRedo ? ctrl.redo : null,
          ),
          const SizedBox(width: 12),
          Btn('Read again', key: const ValueKey('reload'), onTap: ctrl.reload),
          const SizedBox(width: 6),
          Btn(
            'Save',
            key: const ValueKey('save'),
            onTap: () {
              app.scriptKey.currentState?.flush();
              ctrl.save();
            },
          ),
          const SizedBox(width: 6),
          Btn(
            'Export',
            key: const ValueKey('export'),
            icon: '⇪',
            onTap: ctrl.openExport,
          ),
          const SizedBox(width: 6),
          Btn(
            'Render',
            key: const ValueKey('render'),
            icon: '●',
            primary: true,
            onTap: app._render == null ? () => unawaited(app.render()) : null,
          ),
        ],
      ),
    );
  }
}

/// A walk through the editor with real pointer events, writing a picture
/// of the window at each step: what `BLAQ_REEL_TOUR` runs.
class StudioTour extends TourDriver {
  /// A tour of [app].
  StudioTour(super.app);

  /// Runs the tour, then quits.
  Future<void> run() async {
    try {
      await frames(20);
      final view = WidgetsBinding.instance.platformDispatcher.implicitView!;
      log['window'] = {
        'logical': [
          view.physicalSize.width / view.devicePixelRatio,
          view.physicalSize.height / view.devicePixelRatio,
        ],
        'pixelRatio': view.devicePixelRatio,
      };
      await shot('01-open');

      // Scrub: drag the ruler from 0.5 s to 2.4 s and let go.
      final ruler = await box(const ValueKey('ruler'));
      final x0 = ruler.left + ruler.width * 0.5 / ctrl.scene.duration;
      final x1 = ruler.left + ruler.width * 2.4 / ctrl.scene.duration;
      await drag(Offset(x0, ruler.center.dy), Offset(x1, ruler.center.dy));
      await idle();
      log['scrubbedTo'] = ctrl.t;
      log['replay'] = {'frames': app.lastReplayFrames, 'ms': app.lastReplayMs};
      await shot('02-scrubbed');

      // Select the transcript from the Layers panel.
      final part = ctrl.scene.parts.first;
      await click((await box(ValueKey('layer-${part.id}'))).center);
      await idle();
      log['selected'] = ctrl.selected;
      await shot('03-selected');

      // Move its middle path key in time: 2.8 s to 3.2 s, on its row.
      final times = EditorController.keyTimes(part);
      final i = times.indexWhere((t) => (t - 2.8).abs() < 1e-6);
      final key = await box(ValueKey('key-${part.id}-all-$i'));
      final lane = ruler.width / ctrl.scene.duration;
      await drag(key.center, key.center + Offset(0.4 * lane, 0));
      await idle();
      log['keyMovedTo'] = part.path[1].t;
      await shot('04-key-moved');

      // Change its value at the playhead (now on the key): drag X right.
      final xField = await box(ValueKey('v-${part.id}-x'));
      final before = part.path[1].at.x;
      await drag(xField.center, xField.center + const Offset(70, 0));
      await idle();
      log['keyX'] = [before, part.path[1].at.x];
      await shot('05-value');

      // Its ease: Spring.
      await click((await box(const ValueKey('ease-spring'))).center);
      await idle();
      log['keyEase'] = part.path[1].ease?.key;
      await shot('06-ease');

      // A preset: Lift off at 4.4 s, seen at 4.9 s.
      ctrl.settle(4.4);
      await idle();
      await click((await box(const ValueKey('preset-Lift off'))).center);
      await idle();
      ctrl.settle(4.9);
      await idle();
      log['presets'] = [
        for (final p in part.presets) '${p.name} at ${p.at} for ${p.length}',
      ];
      await shot('07-preset');

      // Save, read back, and compare.
      final stageBefore = await stagePixels();
      await click((await box(const ValueKey('save'))).center);
      await idle();
      final saved = File(ctrl.path).readAsStringSync();
      await click((await box(const ValueKey('reload'))).center);
      await idle();
      await frames(4);
      final stageAfter = await stagePixels();
      log['savedEqualsReloaded'] =
          ctrl.scene.encode() ==
          (SceneDoc.isScript(ctrl.path)
              ? SceneDoc.fromScript(saved).encode()
              : saved);
      log['stageSameAfterReload'] = _same(stageBefore, stageAfter);
      log['reloadedKey'] = {
        't': ctrl.scene.parts.first.path[1].t,
        'x': ctrl.scene.parts.first.path[1].at.x,
        'ease': ctrl.scene.parts.first.path[1].ease?.key,
        'presets': ctrl.scene.parts.first.presets.length,
      };
      await shot('08-reloaded');

      // What it leaves, and the rest of the screen.
      await click((await box(const ValueKey('leave-softWell'))).center);
      await idle();
      ctrl.select(ctrl.scene.phone.id);
      await idle();
      await click((await box(const ValueKey('focus-blur'))).center);
      ctrl.settle(2.4);
      await idle();
      await shot('09-leave-and-focus');

      // Words over the frame, with Rise in.
      ctrl.settle(1.0);
      await idle();
      await click((await box(const ValueKey('add-text'))).center);
      ctrl.settle(1.3);
      await idle();
      await shot('10-words');
      ctrl.save();

      // Render the saved scene in its own launch, if asked.
      final renderToo =
          const String.fromEnvironment('BLAQ_REEL_TOUR_RENDER') == '1' ||
          Platform.environment['BLAQ_REEL_TOUR_RENDER'] == '1';
      if (renderToo) {
        // The stage at a few exact frames, to set beside the render's.
        for (final n in const [36, 72, 96, 132]) {
          app.captureOnReplay = '$dir/held-f${'$n'.padLeft(3, '0')}.png';
          ctrl.settle(n / ctrl.scene.fps);
          await idle();
          await frames(3);
          final boundary =
              app.stageKey.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: shotPixelRatio);
          final png = await image.toByteData(format: ImageByteFormat.png);
          image.dispose();
          File(
            '$dir/stage-f${'$n'.padLeft(3, '0')}.png',
          ).writeAsBytesSync(png!.buffer.asUint8List());
        }
        final watch = Stopwatch()..start();
        await click((await box(const ValueKey('render'))).center);
        await frames(3);
        await shot('11-rendering');
        while (app.rendering && watch.elapsed < const Duration(minutes: 8)) {
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
        await frames(3);
        log['render'] = {
          'status': ctrl.status,
          'seconds': watch.elapsedMilliseconds / 1000,
        };
        await shot('12-rendered');
      }
      log['ok'] = true;
    } on Object catch (e, st) {
      log['error'] = '$e\n$st';
    }
    File(
      '$dir/tour.json',
    ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(log));
    debugPrint('blaq_reel editor: tour done: ${jsonEncode(log)}');
    exit(log['ok'] == true ? 0 : 1);
  }

  static Map<String, Object?> _same(List<int>? a, List<int>? b) {
    if (a == null || b == null || a.length != b.length) {
      return {'comparable': false};
    }
    var differ = 0, most = 0;
    for (var i = 0; i < a.length; i++) {
      final d = (a[i] - b[i]).abs();
      if (d > 16) differ++;
      if (d > most) most = d;
    }
    return {'bytes': a.length, 'differBy16': differ, 'mostDiff': most};
  }
}
