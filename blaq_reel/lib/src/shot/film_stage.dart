// A film on the stage: the film's ground at the back, then each scene
// showing now (one, or two through a join) as a layer of its own, moved
// and faded as its join says, then the morphs flying across the join,
// then the film's titles on top. Each scene draws through ShotStage, one
// per phone, back to front, each on its own 3D stage and its own clock;
// everything comes from evaluateFilm and evaluate, so the editor's preview
// and the render agree.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../doc/evaluate.dart';
import '../doc/film.dart';
import '../doc/film_evaluate.dart';
import '../doc/leave.dart';
import '../doc/scene.dart';
import '../export/job.dart' show SceneFraming;
import '../reel.dart';
import '../spec.dart';
import '../stage3d/flat_transform.dart';
import '../stage3d/phone_model.dart';
import '../stage3d/stage.dart';
import '../stage3d/view_space.dart';
import '../sound/caption_view.dart';
import '../sound/captions.dart';
import '../time.dart';
import 'overlap.dart';
import 'shot_stage.dart';

/// The 3D stages a film's phones are drawn on: one for each phone of each
/// scene, made the first time it is asked for and kept, so a scene mounted
/// again (each replay, and the render after its warm-up) draws on a stage
/// whose GPU state has settled. A new flutter_scene Scene's first frames
/// differ from launch to launch, so stages are never made mid-render once
/// the warm-up has made them.
class Stage3DPool {
  /// Stages for phones of [spec].
  Stage3DPool(this.spec);

  /// The phone every stage holds.
  final PhoneSpec spec;

  final _stages = <String, Stage3DScene>{};

  /// The stage for [key] (a mount and a phone).
  Stage3DScene of(String key) =>
      _stages.putIfAbsent(key, () => Stage3DScene.build(spec: spec));

  /// Lets go of every stage whose key starts with [prefix].
  void release(String prefix) =>
      _stages.removeWhere((k, _) => k.startsWith(prefix));

  /// How many stages are held.
  int get length => _stages.length;
}

/// One scene of a film as the editor and a render see it: its phones'
/// stages taken together, so a part, a phone or words are found on
/// whichever phone's stage draws them.
class SceneStageHandle extends ShotStageHandle {
  /// The handle of [scene], one [ShotStageHandle] per phone.
  SceneStageHandle(this.scene);

  /// The scene.
  SceneDoc scene;

  /// Each phone's stage, by the phone's id.
  final phones = <String, ShotStageHandle>{};

  /// The stage of phone [id], made when first asked for.
  ShotStageHandle phone(String id) =>
      phones.putIfAbsent(id, () => ShotStageHandle()..found.addListener(_ring));

  void _ring() => found.ring();

  /// Part [i] of the scene: its phone's stage and its place among that
  /// phone's parts.
  (ShotStageHandle, int)? _part(int i) {
    if (i < 0 || i >= scene.parts.length) return null;
    final p = scene.parts[i];
    final on = scene.partsOf(p.phone);
    return (phone(p.phone), on.indexOf(p));
  }

  ShotStageHandle _of(String id) {
    for (final p in scene.parts) {
      if (p.id == id) return phone(p.phone);
    }
    if (scene.phoneCalled(id) != null) return phone(id);
    // Words are drawn by the front phone's stage.
    return phone(scene.phones.last.id);
  }

  ShotStageHandle get _first => phone(scene.phone.id);

  @override
  bool get ready => scene.phones.every((p) => phones[p.id]?.ready ?? false);

  @override
  List<String> waitingFor() => [
    for (final p in scene.phones)
      if (phones[p.id] case final h?)
        ...h.waitingFor()
      else
        'phone ${p.id} was never drawn',
  ];

  @override
  List<String> giveUp() => [
    for (final p in scene.phones) ...?phones[p.id]?.giveUp(),
  ];

  @override
  (String, String)? texts(int i) {
    final at = _part(i);
    return at?.$1.texts(at.$2);
  }

  @override
  Rect? slot(int i) {
    final at = _part(i);
    return at?.$1.slot(at.$2);
  }

  @override
  Rect? ghost(int i) {
    final at = _part(i);
    return at?.$1.ghost(at.$2);
  }

  @override
  PartKind? kindOf(int i) {
    final at = _part(i);
    return at?.$1.kindOf(at.$2);
  }

  @override
  bool leftOut(int i) {
    final at = _part(i);
    return at?.$1.leftOut(at.$2) ?? false;
  }

  @override
  List<Offset>? outline(String id) => _of(id).outline(id);

  @override
  Offset? projectPart(int i, vm.Vector3 p) {
    final at = _part(i);
    return at?.$1.projectPart(at.$2, p);
  }

  @override
  List<Offset>? slotOutline(int i) {
    final at = _part(i);
    return at?.$1.slotOutline(at.$2);
  }

  @override
  Size? get size => _first.size;

  @override
  ViewSpace? get view => _first.view;

  @override
  LayerSpace? space(String id) => _of(id).space(id);

  @override
  List<DetachCandidate> candidatesAt(Offset point) {
    // The front phone first: it is drawn over the ones behind it.
    for (final p in scene.phones.reversed) {
      if (!p.visible) continue;
      final found = phone(p.id).candidatesAt(point);
      if (found.isNotEmpty) {
        return [for (final c in found) c.on(p.id)];
      }
    }
    return const [];
  }

  @override
  List<Offset>? screenOutline(Rect rect, {String? phoneId}) =>
      phone(phoneId ?? scene.phone.id).screenOutline(rect);

  @override
  List<Offset>? quad(String id) => _of(id).quad(id);

  @override
  ({Widget copy, Size box, Size slot, Pose pose})? morphCopy(String id) =>
      _of(id).morphCopy(id);
}

/// A handle that is always whichever scene handle [of] gives now (the
/// editor's viewport points at the scene being edited, which is mounted
/// afresh by every replay).
class LiveSceneHandle extends ShotStageHandle {
  /// A handle reading [of] each time it is asked.
  LiveSceneHandle(this.of);

  /// The handle to ask now; null while nothing is mounted.
  final ShotStageHandle? Function() of;

  @override
  bool get ready => of()?.ready ?? false;

  @override
  List<String> waitingFor() => of()?.waitingFor() ?? const [];

  @override
  List<String> giveUp() => of()?.giveUp() ?? const [];

  @override
  (String, String)? texts(int i) => of()?.texts(i);

  @override
  Rect? slot(int i) => of()?.slot(i);

  @override
  Rect? ghost(int i) => of()?.ghost(i);

  @override
  PartKind? kindOf(int i) => of()?.kindOf(i);

  @override
  bool leftOut(int i) => of()?.leftOut(i) ?? false;

  @override
  List<Offset>? outline(String id) => of()?.outline(id);

  @override
  Offset? projectPart(int i, vm.Vector3 p) => of()?.projectPart(i, p);

  @override
  List<Offset>? slotOutline(int i) => of()?.slotOutline(i);

  @override
  Size? get size => of()?.size;

  @override
  ViewSpace? get view => of()?.view;

  @override
  LayerSpace? space(String id) => of()?.space(id);

  @override
  List<DetachCandidate> candidatesAt(Offset point) =>
      of()?.candidatesAt(point) ?? const [];

  @override
  List<Offset>? screenOutline(Rect rect, {String? phoneId}) =>
      of()?.screenOutline(rect, phoneId: phoneId);

  @override
  List<Offset>? quad(String id) => of()?.quad(id);

  @override
  ({Widget copy, Size box, Size slot, Pose pose})? morphCopy(String id) =>
      of()?.morphCopy(id);
}

/// What a [FilmStage] tells whoever drives it: each shown scene's handle,
/// whether every shown scene is ready, and the app actions to act out.
class FilmStageHandle {
  _FilmStageState? _state;

  /// The handle of scene [i] while it shows; null when it does not.
  SceneStageHandle? scene(int i) => _state?._handles[i];

  /// The scenes showing now.
  List<int> get shown => _state?._shownNow ?? const [];

  /// Whether every scene showing has found its parts and read their
  /// grounds.
  bool get ready => _state?._ready ?? false;

  /// Whether a scene began to show since this was last asked (it is then
  /// asked again until every scene is ready).
  bool takeMounted() {
    final s = _state;
    if (s == null || !s._mountedNew) return false;
    s._mountedNew = false;
    return true;
  }

  /// Acts out the film at [t] (film seconds): each showing scene's actions
  /// at its own time reach its app (words into the host's seams, taps,
  /// scrolls). Called before the stage is moved to [t], as a render does.
  void act(double t) => _state?._act(t);

  /// Words over the frame that run onto a phone's screen now, a line each:
  /// a scene's words over its own phones, a film's titles over any.
  List<String> wordsOverScreens() => _state?._wordsOverScreens() ?? const [];

  /// Draws again (after a scene became ready, say).
  void refresh() => _state?._refreshNow();

  /// Where what moves is drawn now, by name: the corners of every showing
  /// phone's screen and of every part, in the stage's points. Two moments'
  /// marks say how far things moved between them (a motion blur spaces its
  /// drawings by it).
  Map<String, List<Offset>> motionMarks() => _state?._motionMarks() ?? const {};
}

/// The film [film] at [time] (film seconds), drawn as the render draws
/// it. See the file's head for what is drawn, back to front.
class FilmStage extends StatefulWidget {
  /// A film on the stage.
  const FilmStage({
    super.key,
    required this.host,
    required this.kit,
    required this.film,
    required this.pool,
    required this.time,
    this.edits,
    this.handle,
    this.transparent = false,
    this.pixelRatio,
    this.onClock = false,
    this.drawPhones = true,
    this.frozen = false,
    this.viewCamera,
    this.onion,
    this.focus,
    this.only,
    this.frameSize,
    this.solo,
    this.layers,
    this.framing = const {},
    this.fovScale = 1,
    this.captions,
  });

  /// The frame's size in the stage's points, when not the film's own: an
  /// export in another shape.
  final Size? frameSize;

  /// Only this scene, on its own clock (film time less its start), as a
  /// clip of it: no join moves it, nothing morphs, no other scene shows.
  /// The film's ground and titles still show, at the film's time.
  final int? solo;

  /// The layers of the frame drawn (an export's layer apart); null draws
  /// every one.
  final Set<ExportLayer>? layers;

  /// Each scene's framing in this frame (a shape's nudges), by the
  /// scene's place in the film.
  final Map<int, SceneFraming> framing;

  /// The camera's field of view widened by this (see [ShotStage.fovScale]).
  final double fovScale;

  /// Whether layer [l] is drawn.
  bool shows(ExportLayer l) => layers == null || layers!.contains(l);

  /// The voice-over's captions, on the film's clock (step 5); none when
  /// null.
  final CaptionTrack? captions;

  /// How the app's screens are drawn.
  final ReelHost host;

  /// The app's screens, phone and status bar.
  final ReelKit kit;

  /// The film.
  final FilmDoc film;

  /// The 3D stages its phones are drawn on.
  final Stage3DPool pool;

  /// The moment drawn, on the film's clock.
  final ValueListenable<Duration> time;

  /// Told when the film has been edited in place.
  final Listenable? edits;

  /// Told what shows, and asked for the shown scenes' handles.
  final FilmStageHandle? handle;

  /// No grounds at all: a see-through render.
  final bool transparent;

  /// The 3D layers' pixels per logical pixel (pinned for a render).
  final double? pixelRatio;

  /// Whether the 3D layers run on the frame clock.
  final bool onClock;

  /// Whether the phones' 3D bodies are rendered: false on a render's
  /// warm-up pass, which needs the app's screens and not the phones' pixels.
  final bool drawPhones;

  /// Holds the apps' own animations still.
  final bool frozen;

  /// The editor's view camera, for scene [focus] only.
  final ValueListenable<CameraPose?>? viewCamera;

  /// The part to draw an onion skin of, in scene [focus].
  final String? onion;

  /// The scene the editor works in: the one its view camera and onion skin
  /// are for.
  final int? focus;

  /// When given, only these scenes are mounted (the editor replaying a
  /// moment mounts only the scenes showing then).
  final Set<int>? only;

  /// The frame's size in the stage's points.
  Size get frame =>
      frameSize ??
      Size(film.width / shotPixelRatio, film.height / shotPixelRatio);

  @override
  State<FilmStage> createState() => _FilmStageState();
}

class _Mounted {
  _Mounted(this.handle, this.time, this.generation);
  final SceneStageHandle handle;
  final ValueNotifier<Duration> time;
  final int generation;
  final actors = <String, ShotActor>{};

  /// Keys the scene's layer, so a join wrapping it in a move or a fade
  /// moves it there rather than mounting the scene again.
  final layerKey = GlobalKey();
}

class _FilmStageState extends State<FilmStage> {
  late FilmState _now = filmStateAt(
    widget.film,
    secondsOf(widget.time.value),
    solo: widget.solo,
  );
  final _mounted = <int, _Mounted>{};
  final _titleKeys = <String, GlobalKey>{};
  // Counted across every film stage, so no two mounts share a 3D stage.
  static int _generation = 0;
  bool _mountedNew = false;

  Map<int, SceneStageHandle> get _handles => {
    for (final e in _mounted.entries) e.key: e.value.handle,
  };

  List<int> get _shownNow => [for (final s in _shows) s.index];

  Map<String, List<Offset>> _motionMarks() {
    final out = <String, List<Offset>>{};
    for (final i in _shownNow) {
      final h = _handles[i];
      if (h == null) continue;
      final scene = widget.film.scenes[i];
      for (final p in scene.phones) {
        final stage = h.phone(p.id);
        final screen = stage.screenOnFrame();
        if (screen != null) out['$i/${p.id}'] = screen;
        for (final part in scene.partsOf(p.id)) {
          final q = stage.outline(part.id);
          if (q != null) out['$i/${part.id}'] = q;
        }
      }
    }
    return out;
  }

  List<SceneShow> get _shows => [
    for (final s in _now.scenes)
      if (widget.only == null || widget.only!.contains(s.index)) s,
  ];

  bool get _ready =>
      _shows.every((s) => _mounted[s.index]?.handle.ready ?? false);

  @override
  void initState() {
    super.initState();
    widget.time.addListener(_refresh);
    widget.edits?.addListener(_refresh);
    widget.handle?._state = this;
    _sync();
  }

  @override
  void didUpdateWidget(FilmStage old) {
    super.didUpdateWidget(old);
    if (old.time != widget.time) {
      old.time.removeListener(_refresh);
      widget.time.addListener(_refresh);
    }
    if (old.edits != widget.edits) {
      old.edits?.removeListener(_refresh);
      widget.edits?.addListener(_refresh);
    }
    if (old.handle != widget.handle) widget.handle?._state = this;
    _now = filmStateAt(
      widget.film,
      secondsOf(widget.time.value),
      solo: widget.solo,
    );
    _sync();
  }

  @override
  void dispose() {
    widget.time.removeListener(_refresh);
    widget.edits?.removeListener(_refresh);
    if (widget.handle?._state == this) widget.handle?._state = null;
    for (final m in _mounted.values) {
      m.time.dispose();
    }
    super.dispose();
  }

  void _refresh() {
    if (!mounted) return;
    _now = filmStateAt(
      widget.film,
      secondsOf(widget.time.value),
      solo: widget.solo,
    );
    _sync();
    setState(() {});
  }

  void _refreshNow() {
    if (mounted) setState(() {});
  }

  /// The scenes showing now are mounted (each its own clock and handle),
  /// and the rest let go; each mounted scene's clock is set to its own
  /// time now.
  void _sync() {
    final shows = _shows;
    final want = {for (final s in shows) s.index};
    for (final i in _mounted.keys.toList()) {
      if (!want.contains(i) ||
          _mounted[i]!.handle.scene != widget.film.scenes[i]) {
        final m = _mounted.remove(i)!;
        m.time.dispose();
      }
    }
    for (final s in shows) {
      final m = _mounted[s.index] ??= () {
        _mountedNew = true;
        final m = _Mounted(
          SceneStageHandle(widget.film.scenes[s.index]),
          ValueNotifier(s.local.s),
          _generation++,
        );
        return m;
      }();
      m.handle.scene = widget.film.scenes[s.index];
      // Through a join the scene moves on by frames of its own clock.
      final t = s.local.s;
      if (m.time.value != t) m.time.value = t;
    }
  }

  List<String> _wordsOverScreens() {
    final out = <String>[];
    String said(String id, String text) {
      final one = text.replaceAll('\n', ' ');
      return '“${one.length > 40 ? '${one.substring(0, 39)}…' : one}” ($id)';
    }

    final screens = <List<Offset>>[];
    for (final s in _shows) {
      final m = _mounted[s.index];
      if (m == null) continue;
      final scene = widget.film.scenes[s.index];
      final mine = [
        for (final p in scene.phones) ?m.handle.phones[p.id]?.screenOnFrame(),
      ];
      screens.addAll(mine);
      final front = m.handle.phones[scene.phones.last.id];
      if (front == null) continue;
      for (final w in front.wordsOnFrame()) {
        if (mine.any((q) => wordsCover(q, w.lines))) {
          out.add(
            '${said(w.id, w.text)} in "${scene.name}" runs over the '
            'phone\'s screen',
          );
        }
      }
    }
    for (final w in wordsOnFrame(_now.titles, _titleKeys)) {
      if (screens.any((q) => wordsCover(q, w.lines))) {
        out.add('title ${said(w.id, w.text)} runs over a phone\'s screen');
      }
    }
    return out;
  }

  void _act(double t) {
    final state = filmStateAt(widget.film, t, solo: widget.solo);
    final only = widget.only;
    for (final s in state.scenes) {
      if (only != null && !only.contains(s.index)) continue;
      final m = _mounted[s.index];
      if (m == null) continue;
      final scene = widget.film.scenes[s.index];
      for (var k = 0; k < scene.phones.length; k++) {
        final p = scene.phones[k];
        final view = scene.view(p, words: k == scene.phones.length - 1);
        final actor = m.actors.putIfAbsent(p.id, () {
          final a = ShotActor(widget.host, m.handle.phone(p.id));
          // A scene starts with its seams told nothing.
          a.reset(_cuesOf(view));
          return a;
        });
        actor.act(evaluate(view, s.local, carried: s.carried));
      }
    }
  }

  static Set<String> _cuesOf(SceneDoc s) => {
    for (final l in s.layers)
      for (final a in l.actions)
        if (a.kind.key == 'type') a.cue,
  };

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => _build(
      c.hasBoundedWidth && c.hasBoundedHeight ? c.biggest : widget.frame,
    ),
  );

  /// The stage in a [box] (the frame, or wider in the editor's room around
  /// it): the frame at its centre, as ShotStage has it.
  Widget _build(Size box) {
    final film = widget.film;
    final frame = widget.frame;
    final children = <Widget>[
      if (!widget.transparent &&
          widget.shows(ExportLayer.ground) &&
          !_now.ground.isNone)
        Positioned.fill(
          child: BackdropView(
            _now.ground,
            seconds: secondsOf(widget.time.value),
          ),
        ),
    ];
    // Titles set behind: over the ground, under every scene.
    final titles = widget.shows(ExportLayer.text)
        ? _now.titles
        : const <TextState>[];
    for (final t in titles) {
      if (!t.visible || !t.behind) continue;
      children.add(
        TextOnFrame(
          key: ValueKey(t.id),
          state: t,
          centre: box.center(Offset.zero),
          width: frame.width - 48,
          textKey: _titleKeys.putIfAbsent(t.id, GlobalKey.new),
          type: widget.kit.type,
          accent: widget.kit.palette?.accent,
          onAccent: widget.kit.palette?.onAccent,
          logos: widget.kit.logos,
          icons: widget.kit.icons,
          logoSizes: widget.kit.logoSizes,
        ),
      );
    }
    for (final s in _shows) {
      final m = _mounted[s.index];
      if (m == null) continue;
      final layer = _sceneLayer(film.scenes[s.index], s, m, frame, box);
      final o = s.opening;
      children.add(
        Positioned.fill(
          key: ValueKey('scene-${m.generation}'),
          // An iris or a wipe: this scene seen through a shape opening out
          // of the scene before.
          child: o == null
              ? layer
              : _OpeningLayer(
                  accent: widget.kit.palette?.accent ?? const Color(0xFFFF6B00),
                  opening: o,
                  from: _mounted[o.from]?.handle,
                  fromShow: _now.show(o.from),
                  fromFraming: widget.framing[o.from],
                  frame: frame,
                  box: box,
                  ratio: widget.pixelRatio ?? shotPixelRatio,
                  child: layer,
                ),
        ),
      );
    }
    for (final mo
        in widget.shows(ExportLayer.app) ? _now.morphs : const <MorphShow>[]) {
      children.add(
        Positioned.fill(
          key: ValueKey('morph-${mo.pair.join}-${mo.pair.name}'),
          child: IgnorePointer(
            child: _MorphLayer(
              morph: mo,
              from: _mounted[mo.pair.join]?.handle,
              to: _mounted[mo.pair.join + 1]?.handle,
              fromShow: _now.show(mo.pair.join),
              toShow: _now.show(mo.pair.join + 1),
              fromFraming: widget.framing[mo.pair.join],
              toFraming: widget.framing[mo.pair.join + 1],
              ratio: widget.pixelRatio ?? shotPixelRatio,
              frame: frame,
              box: box,
            ),
          ),
        ),
      );
    }
    for (final t in titles) {
      if (!t.visible || t.behind) continue;
      children.add(
        TextOnFrame(
          key: ValueKey(t.id),
          state: t,
          centre: box.center(Offset.zero),
          width: frame.width - 48,
          textKey: _titleKeys.putIfAbsent(t.id, GlobalKey.new),
          type: widget.kit.type,
          accent: widget.kit.palette?.accent,
          onAccent: widget.kit.palette?.onAccent,
          logos: widget.kit.logos,
          icons: widget.kit.icons,
          logoSizes: widget.kit.logoSizes,
        ),
      );
    }
    // ── Sound (step 5): the caption being said, over everything.
    final caption = widget.captions?.at(secondsOf(widget.time.value));
    // Captions are words over the frame: an export's text layer.
    if (caption != null && widget.shows(ExportLayer.text)) {
      children.add(
        CaptionOnFrame(
          key: const ValueKey('caption'),
          now: caption,
          frame: frame,
          box: box,
          type: widget.kit.type,
        ),
      );
    }
    return ClipRect(
      child: SizedBox.fromSize(
        size: box,
        child: Stack(clipBehavior: Clip.hardEdge, children: children),
      ),
    );
  }

  Widget _sceneLayer(
    SceneDoc scene,
    SceneShow s,
    _Mounted m,
    Size frame,
    Size box,
  ) {
    final focus = widget.focus == null || widget.focus == s.index;
    final f = widget.framing[s.index];
    final framed = f != null && !f.isNone;
    // A shape's framing is the camera's, not a picture's: the phones'
    // stages sit in a box moved by the nudge (on whole pixels), grown so
    // nothing at its edges is lost, and the camera zooms by its size. So
    // nothing is drawn twice or resampled, and the 3D and the app's
    // screens stay as sharp as ever; words over the frame move with the
    // scene and keep their size.
    final r = widget.pixelRatio ?? shotPixelRatio;
    final place = framed ? framingBox(f, box, r) : null;
    final views = <Widget>[];
    for (var k = 0; k < scene.phones.length; k++) {
      final p = scene.phones[k];
      final top = k == scene.phones.length - 1;
      final view = scene.view(p, words: top);
      views.add(
        Positioned.fromRect(
          key: ValueKey('${p.id}:${p.screen}'),
          rect: place ?? Offset.zero & box,
          child: ShotStage(
            host: widget.host,
            kit: widget.kit,
            scene: view,
            stage: widget.pool.of('${s.index}/${p.id}'),
            time: m.time,
            edits: widget.edits,
            handle: m.handle.phone(p.id),
            siblings: m.handle.phones,
            transparent: widget.transparent,
            pixelRatio: widget.pixelRatio,
            onClock: widget.onClock,
            drawPhone: widget.drawPhones,
            frozen: widget.frozen,
            viewCamera: focus ? widget.viewCamera : null,
            onion: focus ? widget.onion : null,
            carried: s.carried,
            // Framed, the scene's ground stays put under the picture.
            ground: k == 0 && !framed,
            layers: widget.layers,
            frameSize: widget.frameSize,
            fovScale: place == null
                ? widget.fovScale
                : widget.fovScale * place.height / box.height / f!.scale,
            // A crossfade's shared camera, and a zoom-through's enlargement,
            // both drawn by the camera (see SceneShow.camera, ShotStage.zoom).
            camera: s.camera,
            zoom: s.scale,
          ),
        ),
      );
    }
    Widget layer = Stack(
      key: m.layerKey,
      clipBehavior: Clip.none,
      children: views,
    );
    if (framed) {
      // The scene's ground fills the frame behind the moved stages.
      final ground = scene.ground;
      layer = Stack(
        children: [
          if (!widget.transparent &&
              widget.shows(ExportLayer.ground) &&
              ground != null &&
              !ground.isNone)
            Positioned.fill(
              child: BackdropView(ground, seconds: secondsOf(s.local.s)),
            ),
          Positioned.fill(child: layer),
        ],
      );
    }
    // A push moves the scene's picture; a zoom-through's enlargement is the
    // camera's (ShotStage.zoom), never a scale of the picture: a picture
    // laid on a scale is drawn oversampled, and the live layers nested in
    // it came out clipped (the phone's screen black) in a render.
    if (s.dx != 0 || s.dy != 0 || s.turn != 0) {
      final m = Matrix4.translationValues(
        // Whole pixels of the render (two to a point), so what the scene
        // draws lands on the pixel grid it has when still.
        onPixels(s.dx * frame.width),
        onPixels(s.dy * frame.height),
        0,
      );
      // Turned about the box's middle (rings: riding in, tilted).
      if (s.turn != 0) {
        m
          ..translateByDouble(box.width / 2, box.height / 2, 0, 1)
          ..rotateZ(s.turn * math.pi / 180)
          ..translateByDouble(-box.width / 2, -box.height / 2, 0, 1);
      }
      // Laid on the move as a finished picture, as every tilted layer is,
      // so the join's pixels are the same on every launch.
      layer = FlatTransform(transform: m, child: layer);
    }
    // A whip smears it along the way it moves.
    if (s.smear != Offset.zero) {
      layer = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(
          sigmaX: s.smear.dx,
          sigmaY: s.smear.dy,
          tileMode: TileMode.clamp,
        ),
        child: layer,
      );
    }
    // A blur join softens the scene's whole picture, the camera's zoom
    // doing the rest.
    if (s.blur > 0) {
      layer = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(
          sigmaX: s.blur,
          sigmaY: s.blur,
          tileMode: TileMode.clamp,
        ),
        child: layer,
      );
    }
    return fadeScene(s.opacity, layer);
  }
}

/// [child] at [opacity], still painted when it shows nothing: a scene
/// that fades in from nothing (a zoom-through's next scene) must paint its
/// first frames so its parts can be found and their grounds read, which
/// an [Opacity] of 0 never lets it do.
Widget fadeScene(double opacity, Widget child) {
  if (opacity >= 1) return child;
  if ((opacity * 255).round() > 0) {
    return Opacity(opacity: opacity, child: child);
  }
  return ColorFiltered(
    colorFilter: const ColorFilter.matrix([
      1, 0, 0, 0, 0, //
      0, 1, 0, 0, 0,
      0, 0, 1, 0, 0,
      0, 0, 0, 0, 0,
    ]),
    child: child,
  );
}

/// [p] moved as a scene shown by [s] and framed by [f] is moved, in the
/// stage's points (a [box] with the frame at its centre). A zoom-through's
/// enlargement is drawn by the scene's camera, so it is in [p] already.
Offset _shown(
  Offset p,
  SceneShow? s,
  Size frame,
  Size box, [
  SceneFraming? f,
  double ratio = shotPixelRatio,
]) {
  if (f != null && !f.isNone) {
    // A stage's points are its box's: the box is moved by the framing.
    p += framingBox(f, box, ratio).topLeft;
  }
  if (s == null) return p;
  return p +
      Offset(onPixels(s.dx * frame.width), onPixels(s.dy * frame.height));
}

/// Where a scene's phones' stages sit in a [box] under framing [f] (at
/// [ratio] pixels a point): moved by the nudge, on whole pixels, and grown
/// by as much either side, so the frame is still covered to its edges and
/// the camera's centre is the frame's centre moved.
Rect framingBox(SceneFraming f, Size box, double ratio) {
  final dx = onPixels(f.dx, ratio), dy = onPixels(f.dy, ratio);
  return Rect.fromLTWH(
    dx - dx.abs(),
    dy - dy.abs(),
    box.width + 2 * dx.abs(),
    box.height + 2 * dy.abs(),
  );
}

/// [film] at [t] as a [FilmStage] draws it: the film's moment, or with
/// [solo] that scene alone at its own time (film time less its start,
/// running on past its end), on the film's ground and under its titles.
FilmState filmStateAt(FilmDoc film, double t, {int? solo}) {
  final base = evaluateFilm(film, t);
  if (solo == null) return base;
  final n = (t * film.fps).round();
  final local = math.max(0, n - film.startFrame(solo)) / film.fps;
  return FilmState(
    t: base.t,
    frame: n,
    scenes: [SceneShow(index: solo, local: local)],
    ground: base.ground,
    titles: base.titles,
    morphs: const [],
  );
}

/// [v] points, to the nearest whole pixel of a render ([ratio] pixels to
/// a point; [shotPixelRatio] unless an export's frame says otherwise).
double onPixels(double v, [double ratio = shotPixelRatio]) =>
    (v * ratio).round() / ratio;

/// The matrix that lays a [size] box (origin top-left) on [quad] (its four
/// corners, clockwise from the top-left): a homography, so a box shown in
/// perspective maps exactly onto its corners.
Matrix4 boxOntoQuad(Size size, List<Offset> quad) {
  final [p0, p1, p2, p3] = quad;
  final dx1 = p1.dx - p2.dx, dx2 = p3.dx - p2.dx;
  final dx3 = p0.dx - p1.dx + p2.dx - p3.dx;
  final dy1 = p1.dy - p2.dy, dy2 = p3.dy - p2.dy;
  final dy3 = p0.dy - p1.dy + p2.dy - p3.dy;
  double a, b, c, d, e, f, g, h;
  final den = dx1 * dy2 - dx2 * dy1;
  if ((dx3.abs() < 1e-9 && dy3.abs() < 1e-9) || den.abs() < 1e-12) {
    a = p1.dx - p0.dx;
    b = p3.dx - p0.dx;
    d = p1.dy - p0.dy;
    e = p3.dy - p0.dy;
    g = 0;
    h = 0;
  } else {
    g = (dx3 * dy2 - dx2 * dy3) / den;
    h = (dx1 * dy3 - dx3 * dy1) / den;
    a = p1.dx - p0.dx + g * p1.dx;
    b = p3.dx - p0.dx + h * p3.dx;
    d = p1.dy - p0.dy + g * p1.dy;
    e = p3.dy - p0.dy + h * p3.dy;
  }
  c = p0.dx;
  f = p0.dy;
  // The unit square onto the quad, after the box onto the unit square.
  final m = Matrix4(
    a,
    d,
    0,
    g, //
    b,
    e,
    0,
    h,
    0,
    0,
    1,
    0,
    c,
    f,
    0,
    1,
  );
  return m..scaleByDouble(1 / size.width, 1 / size.height, 1, 1);
}

/// A morph in flight: the part's copy laid on the corners between its
/// spot in the scene before and its partner's spot in the scene after.
class _MorphLayer extends StatefulWidget {
  const _MorphLayer({
    required this.morph,
    required this.from,
    required this.to,
    required this.fromShow,
    required this.toShow,
    required this.frame,
    required this.box,
    this.fromFraming,
    this.toFraming,
    this.ratio = shotPixelRatio,
  });

  final double ratio;

  final MorphShow morph;
  final SceneStageHandle? from, to;
  final SceneShow? fromShow, toShow;
  final SceneFraming? fromFraming, toFraming;
  final Size frame, box;

  @override
  State<_MorphLayer> createState() => _MorphLayerState();
}

class _MorphLayerState extends State<_MorphLayer> {
  final _listening = <Listenable>{};

  void _ring() {
    if (mounted) setState(() {});
  }

  void _listen() {
    final want = {?widget.from?.found, ?widget.to?.found};
    for (final l in _listening.difference(want)) {
      l.removeListener(_ring);
    }
    for (final l in want.difference(_listening)) {
      l.addListener(_ring);
    }
    _listening
      ..clear()
      ..addAll(want);
  }

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(_MorphLayer old) {
    super.didUpdateWidget(old);
    _listen();
  }

  @override
  void dispose() {
    for (final l in _listening) {
      l.removeListener(_ring);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    // Read during layout, after both scenes have moved to this frame.
    builder: (context, _) {
      final m = widget.morph;
      final a = widget.from, b = widget.to;
      final qa = a?.quad(m.pair.from.id), qb = b?.quad(m.pair.to.id);
      final ca = a?.morphCopy(m.pair.from.id), cb = b?.morphCopy(m.pair.to.id);
      List<Offset>? moved(List<Offset>? q, SceneShow? s, SceneFraming? f) =>
          q == null
          ? null
          : [
              for (final p in q)
                _shown(p, s, widget.frame, widget.box, f, widget.ratio),
            ];
      final fa = moved(qa, widget.fromShow, widget.fromFraming),
          fb = moved(qb, widget.toShow, widget.toFraming);
      final from = fa ?? fb, to = fb ?? fa;
      if (from == null || to == null) return const SizedBox.shrink();
      final p = m.progress;
      final quad = [
        for (var k = 0; k < 4; k++) Offset.lerp(from[k], to[k], p)!,
      ];
      Widget copyOf(
        ({Widget copy, Size box, Size slot, Pose pose}) c, {
        double opacity = 1,
      }) {
        Widget w = SizedBox.fromSize(
          size: c.box,
          child: applyLooks(c.copy, c.pose, clipTo: c.slot),
        );
        if (opacity < 1) w = Opacity(opacity: opacity, child: w);
        return Positioned(
          left: 0,
          top: 0,
          child: FlatTransform(transform: boxOntoQuad(c.slot, quad), child: w),
        );
      }

      return Stack(
        clipBehavior: Clip.none,
        children: [
          // The partner's look underneath, the part's own fading off it:
          // the same widget in both, so only a change between them shows.
          if (cb != null) copyOf(cb),
          if (ca != null && cb != null && p < 1)
            copyOf(ca, opacity: math.max(0, 1 - p)),
          if (ca != null && cb == null) copyOf(ca),
        ],
      );
    },
  );
}

/// A scene opening out of the one before ([opening]): drawn through a
/// shape that grows from a part of that scene (as [from] draws it now) or
/// from the frame's middle, past the frame's edges.
class _OpeningLayer extends StatelessWidget {
  const _OpeningLayer({
    required this.accent,
    required this.opening,
    required this.from,
    required this.fromShow,
    required this.fromFraming,
    required this.frame,
    required this.box,
    required this.ratio,
    required this.child,
  });

  final SceneOpening opening;

  /// The kit's accent: a pour's colour when it names none, a ring's.
  final Color accent;
  final SceneStageHandle? from;
  final SceneShow? fromShow;
  final SceneFraming? fromFraming;
  final Size frame, box;
  final double ratio;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    // Read during layout, after the scene before has moved to this frame.
    builder: (context, _) {
      final id = opening.part;
      final q = id == null ? null : from?.quad(id);
      Rect? part;
      if (q != null) {
        final pts = [
          for (final p in q)
            _shown(p, fromShow, frame, box, fromFraming, ratio),
        ];
        part = Rect.fromPoints(pts[0], pts[2]);
        for (final p in pts) {
          part = part!.expandToInclude(
            Rect.fromCenter(center: p, width: 0, height: 0),
          );
        }
      }
      if (opening.kind == JoinKind.pour) {
        final pour = pourShape(opening, box);
        final colours = opening.colours.isEmpty
            ? [
                accent,
                Color.lerp(accent, const Color(0xFFFFFFFF), 0.35)!,
                Color.lerp(accent, const Color(0xFF000000), 0.25)!,
              ]
            : [for (final c in opening.colours) Color(c)];
        return Stack(
          children: [
            Positioned.fill(
              child: ClipPath(
                clipper: _OpeningClipper(pour.behind),
                child: child,
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _PourPainter(pour, colours)),
              ),
            ),
          ],
        );
      }
      if (opening.kind == JoinKind.rings) {
        return Stack(
          children: [
            Positioned.fill(child: child),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _RingsPainter(opening, box, accent),
                ),
              ),
            ),
          ],
        );
      }
      return ClipPath(
        clipper: _OpeningClipper(openingPath(opening, part, box)),
        child: child,
      );
    },
  );
}

class _OpeningClipper extends CustomClipper<Path> {
  _OpeningClipper(this.path);
  final Path path;
  @override
  Path getClip(Size size) => path;
  @override
  bool shouldReclip(_OpeningClipper old) => old.path != path;
}

/// The shape a scene opening out of the one before is seen through, in a
/// [box] of the stage's points: for an iris, the [part]'s own rounded box
/// growing until it is past the box's edges; for a wipe, its shape growing
/// from the part's middle (or the box's) until it covers the box.
Path openingPath(SceneOpening o, Rect? part, Size box) {
  final e = o.progress.clamp(0.0, 1.0);
  final whole = Offset.zero & box;
  final centre = part?.center ?? whole.center;
  // How far the box's farthest corner is from where it opens.
  var reach = 0.0;
  for (final c in [
    whole.topLeft,
    whole.topRight,
    whole.bottomLeft,
    whole.bottomRight,
  ]) {
    reach = math.max(reach, (c - centre).distance);
  }
  if (o.kind == JoinKind.iris) {
    final from = part ?? Rect.fromCenter(center: centre, width: 2, height: 2);
    final radius = math.min(18.0, from.shortestSide / 2);
    // Grown about its own middle, keeping its shape, until it (corners and
    // all) is past the box's edges.
    var most = 1.0;
    for (final c in [whole.topLeft, whole.bottomRight]) {
      final d = c - centre;
      most = math.max(most, 2 * d.dx.abs() / math.max(1, from.width));
      most = math.max(most, 2 * d.dy.abs() / math.max(1, from.height));
    }
    final k = 1 + (most * 1.2 - 1) * e;
    final r = Rect.fromCenter(
      center: centre,
      width: from.width * k,
      height: from.height * k,
    );
    return Path()
      ..addRRect(RRect.fromRectAndRadius(r, Radius.circular(radius * k)));
  }
  switch (o.shape) {
    case WipeShape.circle:
      return Path()
        ..addOval(Rect.fromCircle(center: centre, radius: reach * e));
    case WipeShape.diamond:
      final h = reach * math.sqrt2 * e;
      return Path()
        ..moveTo(centre.dx, centre.dy - h)
        ..lineTo(centre.dx + h, centre.dy)
        ..lineTo(centre.dx, centre.dy + h)
        ..lineTo(centre.dx - h, centre.dy)
        ..close();
    case WipeShape.star:
      // A four-pointed sparkle, its sides curving in, turning a quarter as
      // it grows; its waist must pass the corners too.
      final h = reach / 0.47 * e;
      final c = 0.18 * h;
      final turn = math.pi / 4 * e;
      Offset at(double x, double y) =>
          centre +
          Offset(
            x * math.cos(turn) - y * math.sin(turn),
            x * math.sin(turn) + y * math.cos(turn),
          );
      final tips = [at(0, -h), at(h, 0), at(0, h), at(-h, 0)];
      final ins = [at(c, -c), at(c, c), at(-c, c), at(-c, -c)];
      final path = Path()..moveTo(tips[0].dx, tips[0].dy);
      for (var k = 0; k < 4; k++) {
        final next = tips[(k + 1) % 4];
        path.quadraticBezierTo(ins[k].dx, ins[k].dy, next.dx, next.dy);
      }
      return path..close();
  }
}

/// A pour [o.progress] of the way across [box]: the band of colour (its
/// leading and trailing edges rolling), what lies behind it (the next
/// scene), and the line its colours run along (leading edge first).
({Path behind, Path band, Offset lead, Offset trail}) pourShape(
  SceneOpening o,
  Size box,
) {
  final e = o.progress.clamp(0.0, 1.0);
  final across = o.way.dx != 0;
  final along = across ? box.width : box.height;
  final side = across ? box.height : box.width;
  // Along the way it flows: its leading edge from the side it enters to
  // past the far one; the band 1.3 of the frame deep, so it covers the
  // whole frame half way.
  final lead = 2.3 * along * e;
  final trail = lead - 1.3 * along;
  double leadAt(double v) =>
      lead + 0.05 * along * math.sin(v / side * math.pi * 2.6 + e * 5);
  double trailAt(double v) =>
      trail + 0.05 * along * math.sin(v / side * math.pi * 2.2 - e * 4 + 1);
  Offset at(double u, double v) {
    final forward = (across ? o.way.dx : o.way.dy) > 0;
    final x = forward ? u : along - u;
    return across ? Offset(x, v) : Offset(v, x);
  }

  const n = 40;
  final behind = Path(), band = Path();
  final start = at(-along, 0);
  behind.moveTo(start.dx, start.dy);
  for (var k = 0; k <= n; k++) {
    final v = side * k / n;
    final p = at(trailAt(v), v);
    behind.lineTo(p.dx, p.dy);
  }
  final end = at(-along, side);
  behind
    ..lineTo(end.dx, end.dy)
    ..close();
  for (var k = 0; k <= n; k++) {
    final v = side * k / n;
    final p = at(leadAt(v), v);
    k == 0 ? band.moveTo(p.dx, p.dy) : band.lineTo(p.dx, p.dy);
  }
  for (var k = n; k >= 0; k--) {
    final v = side * k / n;
    final p = at(trailAt(v), v);
    band.lineTo(p.dx, p.dy);
  }
  band.close();
  return (
    behind: behind,
    band: band,
    lead: at(lead, side / 2),
    trail: at(trail, side / 2),
  );
}

/// The pour's band: its colours from its leading edge to its trailing one,
/// a soft gloss along its leading third, a shade at its edges.
class _PourPainter extends CustomPainter {
  _PourPainter(this.pour, this.colours);

  final ({Path behind, Path band, Offset lead, Offset trail}) pour;
  final List<Color> colours;

  @override
  void paint(Canvas canvas, Size size) {
    final cs = colours.length == 1 ? [colours.first, colours.first] : colours;
    canvas
      ..drawPath(
        pour.band.shift(Offset.zero),
        Paint()
          ..color = const Color(0x40000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
      )
      ..drawPath(
        pour.band,
        Paint()
          ..shader = ui.Gradient.linear(pour.lead, pour.trail, cs, [
            for (var i = 0; i < cs.length; i++) i / (cs.length - 1),
          ]),
      )
      ..save()
      ..clipPath(pour.band)
      ..drawPath(
        pour.band,
        Paint()
          ..shader = ui.Gradient.linear(
            pour.lead,
            Offset.lerp(pour.lead, pour.trail, 0.4)!,
            const [Color(0x00FFFFFF), Color(0x55FFFFFF), Color(0x00FFFFFF)],
            const [0, 0.35, 1],
          ),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_PourPainter old) => true;
}

/// Rings sliding across [box] the way [o] goes, [o.progress] of the way:
/// three thin circles of [colour] at their own sizes and paces.
class _RingsPainter extends CustomPainter {
  _RingsPainter(this.o, this.box, this.colour);

  final SceneOpening o;
  final Size box;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final e = o.progress.clamp(0.0, 1.0);
    final h = box.height;
    final dir = Offset(o.way.dx, o.way.dy);
    final shows = math.sin(math.pi * e);
    for (final (r, pace, lag) in const [
      (0.55, 1.0, 0.0),
      (0.38, 1.25, 0.08),
      (0.78, 0.85, -0.05),
    ]) {
      // From beyond the side the next scene comes from, across and out.
      final k = ((e - lag) * pace).clamp(0.0, 1.0);
      final travel = -1.4 + 2.8 * k;
      final c =
          box.center(Offset.zero) +
          Offset(dir.dx * box.width, dir.dy * h) * travel * 0.6;
      canvas.drawCircle(
        c,
        h * r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.5, box.width / 300)
          ..color = colour.withValues(alpha: 0.85 * shows),
      );
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => true;
}
