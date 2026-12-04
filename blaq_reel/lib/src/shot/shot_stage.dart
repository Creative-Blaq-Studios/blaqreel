// One scene on the 3D stage: the app's real screen live on the 3D phone's
// glass, the parts the scene detaches as live copies in front of it, each
// leaving its look in its slot and a soft shadow on the screen, words over
// the frame, all moved by the scene's camera. Everything it draws comes
// from evaluate(scene, t), so the editor's preview and the render agree.
import 'dart:async' show unawaited;
import 'dart:io' show File;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:clock/clock.dart' show Clock;
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/material.dart'
    show
        ButtonStyleButton,
        Card,
        IconButton,
        Ink,
        InkResponse,
        InkWell,
        Material,
        MaterialType,
        Scaffold,
        Theme;
import 'package:flutter/widgets.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../clips/clip.dart' show ClipManifest, clipDir, clipFramesName;
import '../clips/screen_clip.dart';
import '../clock/frame_clock.dart';
import '../doc/action.dart';
import '../doc/alone.dart' show ScreenFit;
import '../doc/backdrop.dart';
import '../doc/figures.dart' show FigureKind;
import '../doc/become.dart' show BecomeStyle;
import '../doc/evaluate.dart';
import '../doc/focus.dart' show FocusState;
import '../doc/export.dart' show ExportLayer;
import '../doc/layers.dart';
import '../doc/leave.dart';
import '../doc/part_moves.dart' show StepIn, convergePlace, convergeScale;
import '../doc/path.dart' show radians;
import '../doc/scene.dart';
import '../doc/touch.dart';
import '../doc/words.dart'
    show
        LogoAppear,
        WordEmphasis,
        countedWords,
        easeOutBack,
        easeOutCubic,
        heldParts,
        smoothStep,
        stretchWords;
import '../editor/screen_mount.dart';
import '../reel_type.dart';
import '../status_bar.dart';
import '../layer.dart';
import '../part_shape.dart';
import '../reel.dart';
import '../spec.dart';
import '../stage3d/flat_transform.dart';
import '../stage3d/paint_hidden.dart';
import '../stage3d/geometry.dart' show mul, squirclePath, stageUnitsPerPoint;
import '../stage3d/phone_model.dart';
import '../stage3d/stage.dart';
import '../stage3d/stage_camera.dart';
import '../stage3d/view_space.dart';
import '../ground.dart';
import '../time.dart';
import '../words/kinetic_text.dart';
import 'backing.dart';
import 'press.dart';
import 'action_marks.dart';
import 'callout_view.dart';
import 'cursor.dart';
import 'figures_view.dart';
import 'touch_mark.dart';
import '../steady_ink.dart';

/// A shot is laid out at half its frame's pixels and captured at 2×.
const double shotPixelRatio = 2;

/// The camera [pose] describes.
StageCamera stageCameraOf(CameraPose pose) => StageCamera(
  yaw: radians(pose.yaw),
  pitch: radians(pose.pitch),
  distance: pose.distance,
  fovY: radians(pose.fov),
  targetX: pose.targetX,
  targetY: pose.targetY,
);

/// What a [ShotStage] tells whoever drives it: whether every part has been
/// found and its ground read (draw no frame of the shot before), what each
/// part's copy shows against the screen (for a check), and where each layer
/// is drawn (for the editor's overlays).
class ShotStageHandle {
  /// Whether every part is found, copied and its slot's colour known.
  bool get ready => _ready;
  bool _ready = false;

  /// For part [i]: the words its live copy shows and the words the part
  /// shows in the screen itself, as laid out in the last frame.
  (String copy, String screen)? texts(int i) => _state?._texts(i);

  /// For part [i]: where it sits on the screen, in screen points.
  Rect? slot(int i) => _state?._slotOf(i);

  /// For part [i]: where its ghost's copy is drawn, in the same screen
  /// points: the slot, if the ghost sits in it.
  Rect? ghost(int i) => _state?._ghostRect(i);

  /// For part [i]: the kind of widget it looked like when it was found.
  PartKind? kindOf(int i) => _state?._found[i]?.kind;

  /// Whether part [i] was left out by [giveUp]: no widget matched it, and
  /// the render's log has said so by name.
  bool leftOut(int i) => _state?._leftOut(i) ?? false;

  /// What the stage still waits for before it is [ready], a line each: a
  /// part no widget on its screen matches (with what the screen does
  /// draw that is like it), or one whose ground was never read.
  List<String> waitingFor() =>
      _state?._waitingFor() ?? const ['its stage was never drawn'];

  /// Stops waiting for the parts that are due and match no widget on the
  /// screen: they are left out (never drawn), and the stage is [ready]
  /// without them. Returns what [waitingFor] said of each, a line each;
  /// none when no part was waited for. A part the screen draws later is
  /// still found then.
  List<String> giveUp() => _state?._giveUp() ?? const [];

  /// Part [id]'s own placement now (its path and look, in world units) with
  /// its slot's size and corners; null when this stage has no such part
  /// found.
  (vm.Matrix4, ({Size slot, double radius}))? ownPlace(String id) =>
      _state?._localPlace(id);

  /// The four corners of layer [id] (`phone` for the screen, a part's or a
  /// text's id) as drawn now, in the stage's own points, clockwise from its
  /// top-left; null when it is not drawn.
  List<Offset>? outline(String id) => _state?._outline(id);

  /// Where part [i] sits in the stage's points with its path at [p] (its
  /// slot's centre moved by p's x and y, p's z above the glass), through the
  /// camera as it is now.
  Offset? projectPart(int i, vm.Vector3 p) => _state?._projectPart(i, p);

  /// The corners of part [i]'s slot on the glass, in the stage's points:
  /// where its path starts.
  List<Offset>? slotOutline(int i) => _state?._slotOutline(i);

  /// The stage's size, in points.
  Size? get size => _state?.context.size;

  /// Where layer [id] was drawn in this stage's points as the last frame
  /// laid it out, if this stage draws it: what a part on another phone
  /// flows into (every phone's stage sits in the same box).
  Rect? frameRectHere(String id) => _state?._frameRectHere(id);

  /// The key of words or a logo [id] this stage draws, for a line drawn to
  /// it from another phone's stage; null when it draws none.
  GlobalKey? textKey(String id) => _state?._textKeys[id];

  /// Where part [id]'s slot-sized box is drawn now, at its pose (whether
  /// or not the scene draws it: a morph carrying it draws it here), as its
  /// four corners in the stage's points, clockwise from its top-left. Null
  /// before the part is found.
  List<Offset>? quad(String id) => _state?._quad(id);

  /// A live copy of part [id] for a morph to draw: the copy, the size of
  /// the box it is laid out in (its slot's width, its top its slot's top),
  /// the slot's own size, and the part's look now. Null before it is found.
  ({Widget copy, Size box, Size slot, Pose pose})? morphCopy(String id) =>
      _state?._morphCopy(id);

  /// Rings when the stage found its parts or read their grounds (a morph
  /// drawn from it may draw again).
  final found = StageSignal();

  /// The camera the stage is drawn through now (the view camera, when the
  /// editor has one), over the stage's size: for turning points on the
  /// stage into 3D and back.
  ViewSpace? get view => _state?._view();

  /// Layer [id]'s own space (a part's or the phone's): its position values
  /// to world units and back, and the axes it turns about. Null for the
  /// camera and words, and for a part not found yet.
  LayerSpace? space(String id) => _state?._space(id);

  /// The app's own widgets under [point] (the stage's points) on the
  /// screen, the innermost first: what can be detached there.
  List<DetachCandidate> candidatesAt(Offset point) =>
      _state?._candidatesAt(point) ?? const [];

  /// Where the phone's screen is drawn now, as its four corners in the
  /// window's points; null when the phone is hidden or not drawn.
  List<Offset>? screenOnFrame() => _state?._screenOnFrame();

  /// The words drawn over the frame now, each with the quad of every line
  /// of them in the window's points (words faded out are left out).
  List<({String id, String text, List<List<Offset>> lines})> wordsOnFrame() =>
      _state?._wordsOnFrame() ?? const [];

  /// The corners of [rect] (screen points) on the glass, in the stage's
  /// points ([phoneId] says which phone's, on a stage of several).
  List<Offset>? screenOutline(Rect rect, {String? phoneId}) =>
      _state?._corners(_state!._screenLayerKey, rect);

  _ShotStageState? _state;
}

/// Rings when something a stage draws from has changed.
class StageSignal extends ChangeNotifier {
  /// Rings.
  void ring() => notifyListeners();
}

/// A widget on the screen that can be detached as a part: its type's
/// name, which match of that name it is, where it sits (screen points),
/// what kind of widget it looks like, and which phone's screen it is on.
class DetachCandidate {
  /// A candidate.
  const DetachCandidate(
    this.type,
    this.index,
    this.slot,
    this.kind, {
    this.phone = 'phone',
  });

  /// The same widget, on phone [id]'s screen.
  DetachCandidate on(String id) =>
      DetachCandidate(type, index, slot, kind, phone: id);

  /// The phone whose screen it is on.
  final String phone;

  /// The widget's type, as the screen builds it.
  final String type;

  /// Which match of [type] it is, counting from 0 in tree order.
  final int index;

  /// Where it sits, in screen points.
  final Rect slot;

  /// What kind of widget it looks like.
  final PartKind kind;
}

/// The scene [scene] on [stage], drawn at [time].
///
/// The screen is the kit's [ReelKit.screens] entry the scene's phone names,
/// mounted live through the host as the editor mounts it ([ScreenMount]),
/// and painted on the phone's glass through the camera. Each part is found
/// in that screen as drawn, then copied live (the copy rebuilds from the
/// screen's own widget every frame, so it shows what the app holds: words
/// as they are heard, a figure as it changes) and moved as [evaluate] says.
///
/// The stage fills its box; the scene's frame is its centre, [frame] in
/// size, and words are placed from the frame's centre. A box wider than the
/// frame shows the same picture with more at its sides (the camera's field
/// of view is vertical).
class ShotStage extends StatefulWidget {
  /// A shot.
  const ShotStage({
    super.key,
    required this.host,
    required this.kit,
    required this.scene,
    required this.stage,
    required this.time,
    this.edits,
    this.handle,
    this.transparent = false,
    this.pixelRatio,
    this.onClock = false,
    this.drawPhone = true,
    this.frozen = false,
    this.viewCamera,
    this.onion,
    this.carried = const {},
    this.ground = true,
    this.layers,
    this.frameSize,
    this.fovScale = 1,
    this.camera,
    this.zoom = 1,
    this.siblings,
  });

  /// The stages of the scene's other phones, by phone id: where a part of
  /// one of them is, for a part of this phone becoming it (a hand-off).
  final Map<String, ShotStageHandle>? siblings;

  /// A camera to draw through in place of the scene's own, for a join that
  /// carries the camera from one scene's framing to the next (a
  /// crossfade); the editor's [viewCamera] still comes first.
  final CameraPose? camera;

  /// The whole picture enlarged by this about the frame's centre (a
  /// zoom-through): done by narrowing the camera's field of view, and
  /// moving and sizing the words with it, so nothing is resampled.
  final double zoom;

  /// The layers of the frame drawn (an export's layer apart); null draws
  /// every one. The rest still run and paint, unseen.
  final Set<ExportLayer>? layers;

  /// The frame's size in the stage's points, when not the scene's own (an
  /// export in another shape).
  final Size? frameSize;

  /// The camera's field of view widened by this (its tangent): a frame
  /// taller than the film's, so the 3D keeps the film's size.
  final double fovScale;

  /// How the app's screens are drawn.
  final ReelHost host;

  /// The app's screens, phone and status bar.
  final ReelKit kit;

  /// The scene.
  final SceneDoc scene;

  /// The 3D scene: the phone, its light and floor.
  final Stage3DScene stage;

  /// The moment drawn.
  final ValueListenable<Duration> time;

  /// Told when [scene] has been edited in place, to draw it again.
  final Listenable? edits;

  /// Told when the shot is ready, and asked for checks and outlines.
  final ShotStageHandle? handle;

  /// No ground behind the phone: a see-through render.
  final bool transparent;

  /// The 3D layer's pixels per logical pixel (pinned for a render).
  final double? pixelRatio;

  /// Whether the 3D layer runs on the frame clock (a render): its ticks then
  /// read [FrameClock.now] and advance the scene by the clock's own deltas.
  final bool onClock;

  /// Whether the phone's 3D body is rendered (see [Stage3D.drawScene]):
  /// false on a render's warm-up pass.
  final bool drawPhone;

  /// Holds the app's own animations still (its tickers muted): the editor
  /// does this while a moment is shown, so it stays the exact frame.
  final bool frozen;

  /// A camera to draw through in place of the shot's (the editor's view
  /// camera); null, or holding null, draws through the shot's. Never set
  /// for a render.
  final ValueListenable<CameraPose?>? viewCamera;

  /// The part (by id) to draw faint copies of along its path: the
  /// editor's onion skin. Never set for a render.
  final String? onion;

  /// The parts a morph is carrying across a join now: their slots show
  /// what they leave, and their own copies are not drawn (the film draws
  /// them, flying).
  final Set<String> carried;

  /// Whether the stage draws the scene's ground (the first phone of a
  /// scene does; those in front of it, and a scene with none of its own,
  /// stand on what is behind them).
  final bool ground;

  /// The frame's size in the stage's points.
  Size get frame =>
      frameSize ??
      Size(scene.width / shotPixelRatio, scene.height / shotPixelRatio);

  /// Whether layer [l] is drawn.
  bool shows(ExportLayer l) => layers == null || layers!.contains(l);

  @override
  State<ShotStage> createState() => _ShotStageState();
}

class _Found {
  _Found(this.sig, this.element, this.slot, this.card, this.ghost, this.kind);

  /// Which pick found it: re-found when the part's pick changes.
  final String sig;

  /// The part in the screen.
  Element element;

  /// Where it sits, in screen points.
  Rect slot;

  /// Its live copies: the one that lifts, and the ghost's.
  final Widget card, ghost;
  final _Built cardBuilt = _Built(), ghostBuilt = _Built();

  /// What it looks like.
  final PartKind kind;

  /// The outline it draws itself (a card's), in its own box; null when it
  /// draws no background of its own (a row in a list, bare words).
  PartShape? own;

  /// The outline of the nearest widget round it that draws one and holds
  /// it (the card a row sits in), and where that sits in screen points.
  (PartShape, Rect)? holder;

  /// A third live copy, for the onion skin (made when first wanted).
  Widget? onion;

  /// A live copy for a morph to fly (made when first wanted).
  Widget? morph;

  /// Live copies for the part's copies (made as they are wanted).
  final copies = <Widget>[];

  /// The colour it sat on: the patch a lift leaves.
  final ground = ValueNotifier<Color>(const Color(0x00000000));

  /// Whether [ground] has been read (or given).
  bool groundKnown = false;

  /// Keys on what is drawn for it, to find its outline.
  final cardKey = GlobalKey();
}

/// The element a live copy last built, for checks.
class _Built {
  Element? element;
}

class _ShotStageState extends State<ShotStage> {
  final _screenKey = GlobalKey();
  final _screenLayerKey = GlobalKey();
  final _textKeys = <String, GlobalKey>{};
  late final Device _device = widget.kit.device;
  // A screen the kit has not staged (a new project's starter, say) shows
  // what to do instead of failing.
  late final ReelScreen _screen =
      widget.kit.screens[widget.scene.screen] ??
      ReelScreen(
        _MissingScreen(widget.scene.screen),
        label: widget.scene.screen,
      );
  late final PhoneSpec _spec = PhoneSpec(
    screen: _device.size,
    bezel: _device.bezel,
  );
  late final ui.Path _clip = _spec.screenPath();
  // Built once: the host's wrap holds the app's scopes, which must not be
  // made again every frame. Keyed globally, so a change in what is wrapped
  // round it (the phone fading out to nothing and back, a soft focus, a
  // wireframe) moves the app's screen rather than making it again: made
  // again, it would lose its state, and a field that takes the focus as it
  // opens would ask the platform again.
  final _mountKey = GlobalKey(debugLabel: 'screen mount');
  late final Widget _mount = KeyedSubtree(
    key: _mountKey,
    child: ScreenMount(
      host: widget.host,
      screen: _screen,
      device: _device,
      boundary: _screenKey,
      statusBar: widget.kit.statusBar ?? const ReelStatusBar(),
    ),
  );
  late StageState _now = evaluate(
    widget.scene,
    secondsOf(widget.time.value),
    carried: widget.carried,
  );
  late final ValueNotifier<StageCamera> _camera = ValueNotifier(_cameraNow());

  StageCamera _cameraNow() {
    var pose = widget.viewCamera?.value ?? widget.camera ?? _now.camera;
    // Going into a part (a match cut): from the keys to facing it.
    final into = _now.intoPart;
    if (into != null && widget.viewCamera == null && widget.camera == null) {
      final facing = _facingPart(into.part, pose, into.fit);
      if (facing != null) {
        pose = into.amount >= 1
            ? facing
            : lerpCamera(pose, facing, into.amount);
      }
    }
    // Following a part: the aim eases onto the part's middle (where it
    // meets the glass's plane, along the way the camera looks).
    final follow = _now.follow;
    if (follow != null && widget.viewCamera == null && widget.camera == null) {
      final own = _ownPlace(follow.part, _now);
      if (own != null) {
        final (m, f) = own;
        final mid = m.transformed3(
          vm.Vector3(f.slot.width / 2, f.slot.height / 2, 0),
        );
        final look = stageCameraOf(pose);
        final back = (look.eye - look.target).normalized();
        final aim = back.z.abs() < 1e-6 ? mid : mid + back * (-mid.z / back.z);
        final w = follow.weight;
        pose = CameraPose(
          yaw: pose.yaw,
          pitch: pose.pitch,
          distance: pose.distance,
          fov: pose.fov,
          targetX: pose.targetX + (aim.x - pose.targetX) * w,
          targetY: pose.targetY + (aim.y - pose.targetY) * w,
        );
      }
    }
    final c = stageCameraOf(pose);
    final k = widget.fovScale / widget.zoom;
    if (k == 1) return c;
    return c.copyWith(fovY: 2 * math.atan(math.tan(c.fovY / 2) * k));
  }

  final _found = <int, _Found>{};

  /// Parts given up on ([ShotStageHandle.giveUp]), by index, with the
  /// signature they had then: a part changed since is looked for again.
  final _givenUp = <int, String>{};
  final _placements = <String, vm.Matrix4 Function()>{};

  /// The stage's box, as last laid out: where a held part's line is.
  Size _viewport = Size.zero;

  /// Each device clip's frames and their rate, by name, once read (null:
  /// not recorded, said once).
  final _deviceClips = <String, ({String dir, int fps})?>{};

  /// Device clip [name]'s frames, kept by `clip record` or `clip import` in
  /// `app_reels/out/clips/<name>/`; null, said once, when it has none.
  ({String dir, int fps})? _deviceClip(String name) =>
      _deviceClips.putIfAbsent(name, () {
        final dir = clipDir('app_reels/out', name);
        final m = ClipManifest.read(dir);
        if (m == null || m.frames == 0) {
          debugPrintSynchronously(
            'blaq_reel: the device clip "$name" has not been recorded: '
            'record it (`dart run blaq_reel clip record $name`) or import '
            'it (`dart run blaq_reel clip import <video>`) first.',
          );
          return null;
        }
        return (dir: '$dir/${clipFramesName(m.key)}', fps: m.fps);
      });

  /// Touches the app's seams made on this screen: where, in screen points,
  /// and when on the scene's clock (set on the frame that follows).
  final _seamMarks = <({Offset at, double? start})>[];
  bool _looking = false;
  bool _reading = false;

  static final _clockClock = Clock(
    () => DateTime.fromMicrosecondsSinceEpoch(
      FrameClock.instance.now.inMicroseconds,
      isUtc: true,
    ),
  );

  @override
  void initState() {
    super.initState();
    widget.time.addListener(_refresh);
    widget.edits?.addListener(_refresh);
    widget.viewCamera?.addListener(_refresh);
    widget.handle?._state = this;
    widget.stage.owner = this;
    ReelTouches.addListener(_seamTouched);
    _placePhone();
    _lookSoon();
  }

  @override
  void didUpdateWidget(ShotStage old) {
    super.didUpdateWidget(old);
    if (old.time != widget.time) {
      old.time.removeListener(_refresh);
      widget.time.addListener(_refresh);
    }
    if (old.edits != widget.edits) {
      old.edits?.removeListener(_refresh);
      widget.edits?.addListener(_refresh);
    }
    if (old.viewCamera != widget.viewCamera) {
      old.viewCamera?.removeListener(_refresh);
      widget.viewCamera?.addListener(_refresh);
    }
    if (old.handle != widget.handle) widget.handle?._state = this;
    _refresh();
  }

  @override
  void dispose() {
    widget.time.removeListener(_refresh);
    widget.edits?.removeListener(_refresh);
    widget.viewCamera?.removeListener(_refresh);
    if (widget.handle?._state == this) widget.handle?._state = null;
    ReelTouches.removeListener(_seamTouched);
    _camera.dispose();
    // The stage may be another's already (a scene mounted afresh on it).
    if (widget.stage.owner == this) {
      widget.stage.owner = null;
      widget.stage.phone.node
        ..localTransform = vm.Matrix4.identity()
        ..visible = true;
    }
    super.dispose();
  }

  /// The scene at the time given, evaluated again: after the time moved or
  /// the scene was edited.
  void _refresh() {
    if (!mounted) return;
    _now = evaluate(
      widget.scene,
      secondsOf(widget.time.value),
      carried: widget.carried,
    );
    // The phone first: a camera going into a part looks at where the part
    // is on it.
    _placePhone();
    _camera.value = _cameraNow();
    _ageSeamMarks();
    setState(() {});
    _lookSoon();
  }

  /// A seam touched [ReelTouches.last]: the match on this screen (of all
  /// the copies on stage) gets a mark, timed from the frame that follows.
  void _seamTouched() {
    final root = _screenKey.currentContext;
    final screen = _screenBox;
    if (root is! Element || screen == null) return;
    for (final e in ReelTouches.last) {
      if (!e.mounted) continue;
      var mine = false;
      e.visitAncestorElements((a) => !(mine = identical(a, root)));
      final box = e.findRenderObject();
      if (!mine || box is! RenderBox) continue;
      final at = ScreenPresses.centreIn(screen, box);
      if (at == null) continue;
      _seamMarks.add((at: at, start: null));
      return;
    }
  }

  /// Times new seam marks from now, and lets go of those done or not yet
  /// made (the scene played again from before them).
  void _ageSeamMarks() {
    final t = _now.t;
    final style = widget.scene.phone.touches;
    for (var i = 0; i < _seamMarks.length; i++) {
      final m = _seamMarks[i];
      if (m.start == null) _seamMarks[i] = (at: m.at, start: t);
    }
    _seamMarks.removeWhere(
      (m) => t < m.start! || t - m.start! >= touchMarkLength(style, _seamHeld),
    );
  }

  /// How long a seam's press is held: a tap's.
  static const _seamHeld = 0.12;

  /// The touch marks to draw now, in screen points: one for each tap and
  /// touch under way, and each seam's.
  List<(Offset, TouchMarkFrame)> _marks() {
    final s = _now;
    final style = widget.scene.phone.touches;
    final screen = _screenBox;
    if (style == TouchStyle.none || screen == null) return const [];
    final out = <(Offset, TouchMarkFrame)>[];
    for (final a in s.actions) {
      final kind = a.clip.kind;
      if (kind != ActionKind.tap &&
          kind != ActionKind.touch &&
          kind != ActionKind.drag) {
        continue;
      }
      final f = touchMarkAt(style, s.t - a.clip.at, a.clip.length);
      if (f == null) continue;
      final box = _targetElement(a.layerId, a.clip.target)?.findRenderObject();
      final at = box is RenderBox ? ScreenPresses.centreIn(screen, box) : null;
      if (at != null) out.add((at, f));
    }
    for (final m in _seamMarks) {
      final start = m.start;
      if (start == null) continue;
      final f = touchMarkAt(style, s.t - start, _seamHeld);
      if (f != null) out.add((m.at, f));
    }
    return out;
  }

  /// What the pointing actions under way draw now (a focus, a count, a
  /// pill …), each with its widget's box in the screen's points.
  List<MarkTarget> _pointMarks() {
    final s = _now;
    final screen = _screenBox;
    if (screen == null) return const [];
    final out = <MarkTarget>[];
    final partIds = {for (final p in widget.scene.parts) p.id};
    for (final a in s.actions) {
      final c = a.clip;
      if (!_pointing.contains(c.kind)) continue;
      // An orbit on a part rings the part itself, wherever it has gone:
      // drawn with its layer, not on the screen.
      if (c.kind == ActionKind.orbit && partIds.contains(a.layerId)) continue;
      final age = s.t - c.at;
      // A mark is drawn through its clip and a short fall after it.
      if (age < 0 || age > c.length + 1.5) continue;
      final byWords = c.kind == ActionKind.mark || c.kind == ActionKind.select;
      if (c.kind == ActionKind.redact) {
        final bars = _redactBars(a.layerId, c, screen);
        if (bars.isNotEmpty) {
          out.add(
            MarkTarget(
              clip: c,
              age: age,
              rect: bars.reduce((x, y) => x.expandToInclude(y)),
              bars: bars,
              plate: _redactPlate,
            ),
          );
        }
        continue;
      }
      // A widget found once is kept while its words change under the mark
      // (a field whose placeholder gives way to what is heard).
      if (age < 0.02) _markedOnce.remove(c);
      var e = _targetElement(a.layerId, byWords ? '' : c.target);
      if (e != null && c.target.isNotEmpty && !byWords) {
        _markedOnce[c] = e;
      } else if (e == null && _markedOnce[c]?.mounted == true) {
        e = _markedOnce[c];
      }
      Element? words;
      if (byWords) {
        final root = _screenKey.currentContext;
        final within =
            (c.target.isEmpty ? null : _targetElement(a.layerId, c.target)) ??
            (root is Element ? root : null);
        words = within == null
            ? null
            : _ShotStageState._find(within, Pick.text(c.text, contains: true));
      }
      // A check, a pulse or a pill named by a button's words is about the
      // button: the words climb to what can be pressed round them.
      final element =
          words ??
          (c.kind == ActionKind.check ||
                  c.kind == ActionKind.pulse ||
                  c.kind == ActionKind.pill ||
                  c.kind == ActionKind.hover ||
                  c.kind == ActionKind.glow
              ? _pressableAround(e)
              : e);
      final box = element?.findRenderObject();
      if (element == null ||
          box is! RenderBox ||
          !box.attached ||
          !box.hasSize) {
        continue;
      }
      final rect = MatrixUtils.transformRect(
        box.getTransformTo(screen),
        Offset.zero & box.size,
      );
      _scrollIntoView(c, age, element, rect, screen.size);
      RenderParagraph? paragraph;
      if (c.kind == ActionKind.count || byWords) {
        paragraph = _paragraphIn(box, digits: c.kind == ActionKind.count);
      }
      final shape = outlineAround(element);
      out.add(
        MarkTarget(
          clip: c,
          age: age,
          rect: rect,
          radius: math.min(shape?.radius ?? 12, rect.shortestSide / 2),
          paragraph: paragraph,
          toScreen: paragraph?.getTransformTo(screen),
          // What the mark is drawn on: behind a count's figure; the widget's
          // own colour under a check (a check on a button sits on it).
          plate: switch (c.kind) {
            ActionKind.count =>
              c.colour != null ? Color(c.colour!) : _colourBehind(element),
            ActionKind.check => _colourOf(element) ?? _colourBehind(element),
            _ => _colourBehind(element),
          },
        ),
      );
    }
    return out;
  }

  /// A mark on a widget that is off the screen, or behind the status bar
  /// or a bottom bar (the latest row of a long list, below the fold), would
  /// land on the phone's edge: the list it is in scrolls it to the
  /// screen's middle as the mark begins, over 0.45 s on the film's clock,
  /// and the mark rides with it. Once a clip, from its start, so every
  /// replay scrolls the same.
  void _scrollIntoView(
    ActionClip c,
    double age,
    Element element,
    Rect rect,
    Size screen,
  ) {
    if (age < 0.02) _scrolledFor.remove(c);
    if (age > 0.3 || _scrolledFor.contains(c)) return;
    if (!markOutOfView(rect, screen)) return;
    if (Scrollable.maybeOf(element) == null) return;
    _scrolledFor.add(c);
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!element.mounted) return;
      unawaited(
        Scrollable.ensureVisible(
          element,
          alignment: 0.5,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeInOut,
        ),
      );
    });
  }

  static const _pointing = {
    ActionKind.point,
    ActionKind.count,
    ActionKind.badge,
    ActionKind.pill,
    ActionKind.tip,
    ActionKind.mark,
    ActionKind.scan,
    ActionKind.check,
    ActionKind.pulse,
    ActionKind.orbit,
    ActionKind.burst,
    ActionKind.select,
    ActionKind.redact,
    ActionKind.wave,
    ActionKind.timer,
    ActionKind.hover,
    ActionKind.glow,
  };

  /// The callouts drawn now: from each line's words to the layer it names
  /// (a part, wherever it is drawn; a phone's screen; other words).
  List<Callout> _callouts(StageState s) {
    final out = <Callout>[];
    final ground = widget.scene.ground?.colours;
    final colour = readableOn(
      widget.kit.palette?.accent ?? const Color(0xFFFF6B00),
      ground == null || ground.isEmpty
          ? const Color(0xFFEDEFF3)
          : Color.lerp(ground.first, ground.last, 0.5)!,
    );
    for (final t in s.texts) {
      final c = t.callout;
      if (c == null || !t.visible || s.t < c.at) continue;
      final from = _textKeys[t.id];
      if (from == null) continue;
      GlobalKey? to;
      Rect? within;
      final i = widget.scene.parts.indexWhere((p) => p.id == c.target);
      if (i >= 0) {
        final f = _found[i];
        if (f == null || i >= s.parts.length) continue;
        // Off the glass, the part's own copy; on it, its place on the
        // screen.
        if (s.parts[i].up) {
          to = f.cardKey;
          within = Offset.zero & f.slot.size;
        } else {
          to = _screenLayerKey;
          within = f.slot;
        }
      } else if (c.target == widget.scene.phone.id) {
        to = _screenLayerKey;
      } else {
        to = _textKeys[c.target];
      }
      if (to == null) continue;
      out.add(
        Callout(
          from: from,
          to: to,
          within: within,
          drawn: c.drawnAt(s.t),
          colour: colour,
        ),
      );
    }
    // A part flowing into the mark (or out of it) runs along a dashed line
    // to it while it goes.
    for (var i = 0; i < s.parts.length && i < widget.scene.parts.length; i++) {
      final fl = s.parts[i].flowing;
      final f = _found[i];
      final mark = fl == null ? null : _textKeyOf(fl.into);
      if (fl == null || !fl.line || f == null || mark == null) continue;
      out.add(
        Callout(
          from: f.cardKey,
          fromWithin: Offset.zero & f.slot.size,
          to: mark,
          drawn: 1,
          colour: colour,
        ),
      );
    }
    return out;
  }

  /// The ribbons drawn now: each a ribbon layer's, going into its part.
  List<Ribbon> _ribbons(StageState s) {
    final out = <Ribbon>[];
    for (final t in s.texts) {
      if (t.figure != FigureKind.ribbon || !t.visible) continue;
      GlobalKey? to;
      Rect? within;
      final into = t.into;
      if (into != null) {
        final i = widget.scene.parts.indexWhere((p) => p.id == into.target);
        final f = i < 0 ? null : _found[i];
        if (f != null && i < s.parts.length) {
          if (s.parts[i].up) {
            to = f.cardKey;
            within = Offset.zero & f.slot.size;
          } else {
            to = _screenLayerKey;
            within = f.slot;
          }
        }
      }
      out.add(
        Ribbon(
          t: t.t,
          thickness: t.size * 0.6,
          colour: t.words.accent.isNotEmpty
              ? Color(t.words.accent.first)
              : widget.kit.palette?.accent ?? const Color(0xFFFF6B00),
          to: to,
          within: within,
          into: into == null ? 0 : into.movedAt(t.t),
          gone: into == null || to == null ? 0 : into.goneAt(t.t),
          opacity: t.pose.opacity,
        ),
      );
    }
    return out;
  }

  /// Where the words a select runs over start and end on the screen, in
  /// its points (the middle of their first line's left edge and of their
  /// last line's right edge); null when they are not on it.
  (Offset, Offset)? _wordsEnds(String layerId, ActionClip c, RenderBox screen) {
    final root = _screenKey.currentContext;
    if (root is! Element) return null;
    final within =
        (c.target.isEmpty ? null : _targetElement(layerId, c.target)) ?? root;
    final e = _ShotStageState._find(within, Pick.text(c.text, contains: true));
    final box = e?.findRenderObject();
    if (box is! RenderBox || !box.attached) return null;
    final para = _paragraphIn(box);
    if (para == null) return null;
    final lines = ActionMarksPainter.wordLines(para, c.text);
    if (lines.isEmpty) return null;
    final m = para.getTransformTo(screen);
    return (
      MatrixUtils.transformPoint(m, lines.first.centerLeft),
      MatrixUtils.transformPoint(m, lines.last.centerRight),
    );
  }

  /// Where layer [id] (words, a logo, a part, the phone) was drawn in the
  /// stage's points as the last frame laid it out: what a flow, a dock and
  /// a logo growing out of a shape go to and come from. Words are drawn by
  /// the top phone's stage alone, so one not drawn here is looked for in
  /// the other phones' stages. Null when no stage draws it.
  Rect? _frameRectOf(String id) {
    final here = _frameRectHere(id);
    if (here != null) return here;
    for (final h in widget.siblings?.values ?? const <ShotStageHandle>[]) {
      if (h._state == this) continue;
      final r = h.frameRectHere(id);
      if (r != null) return r;
    }
    return null;
  }

  /// The key of words or a logo [id], drawn by this stage or another
  /// phone's.
  GlobalKey? _textKeyOf(String id) {
    final here = _textKeys[id];
    if (here != null) return here;
    for (final h in widget.siblings?.values ?? const <ShotStageHandle>[]) {
      final k = h.textKey(id);
      if (k != null) return k;
    }
    return null;
  }

  /// [_frameRectOf] for this stage alone.
  Rect? _frameRectHere(String id) {
    final me = context.findRenderObject();
    if (me is! RenderBox || !me.attached) return null;
    Rect? of(GlobalKey? key, [Rect? within]) {
      final box = key?.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) return null;
      return MatrixUtils.transformRect(
        box.getTransformTo(me),
        within ?? Offset.zero & box.size,
      );
    }

    final text = of(_textKeys[id]);
    if (text != null) return text;
    if (id == widget.scene.phone.id) return of(_screenLayerKey);
    final i = widget.scene.parts.indexWhere((p) => p.id == id);
    if (i < 0 || i >= _now.parts.length) return null;
    final f = _found[i];
    if (f == null) return null;
    // A part's copy is laid out in a box taller than the part, its top the
    // part's top: the part is the box's top, its own size.
    return _now.parts[i].up
        ? of(f.cardKey, Offset.zero & f.slot.size)
        : of(_screenLayerKey, f.slot);
  }

  /// A wireframe's ground: a deep blueprint blue.
  static const _blueprint = Color(0xFF0B1020);

  /// The screen's own shapes now, in its points, for a wireframe: each box
  /// it paints (cards, buttons, chips, pictures) with its corners, and each
  /// line of its words.
  List<(Rect, double)> _wireShapes() {
    final screen = _screenBox;
    final root = _screenKey.currentContext?.findRenderObject();
    if (screen == null || root == null) return const [];
    final out = <(Rect, double)>[];
    final whole = Offset.zero & screen.size;
    void add(RenderBox b, Rect r, double radius) {
      if (!b.attached || !b.hasSize) return;
      final at = MatrixUtils.transformRect(b.getTransformTo(screen), r);
      if (at.width < 4 || at.height < 3) return;
      if (at.width * at.height > whole.width * whole.height * 0.9) return;
      if (!whole.overlaps(at)) return;
      out.add((at, radius));
    }

    void visit(RenderObject r) {
      if (out.length > 320) return;
      if (r is RenderParagraph && r.hasSize) {
        final text = r.text.toPlainText();
        final rows = <double, Rect>{};
        for (final b in r.getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: text.length),
        )) {
          final x = b.toRect();
          rows.update(
            x.top.roundToDouble(),
            x.expandToInclude,
            ifAbsent: () => x,
          );
        }
        for (final row in rows.values) {
          add(r, row.deflate(1), 2);
        }
        return;
      }
      if (r is RenderDecoratedBox && r.hasSize) {
        final d = r.decoration;
        final radius = d is BoxDecoration
            ? (d.borderRadius?.resolve(TextDirection.ltr).topLeft.x ??
                  (d.shape == BoxShape.circle ? r.size.shortestSide / 2 : 0))
            : 14.0;
        add(r, Offset.zero & r.size, radius);
      } else if ((r is RenderPhysicalShape ||
              r is RenderPhysicalModel ||
              r is RenderImage) &&
          (r as RenderBox).hasSize) {
        add(r, Offset.zero & r.size, 12);
      }
      r.visitChildren(visit);
    }

    visit(root);
    return out;
  }

  /// The widget each mark found while it could, by its clip.
  final _markedOnce = <ActionClip, Element>{};

  /// The pointing actions whose widget has been scrolled into view.
  final _scrolledFor = <ActionClip>{};

  /// The words each redact has barred so far, as the paragraphs that held
  /// them: the app changes them under the bars, so a paragraph stays
  /// barred once it held the words (a scene is replayed from its start, so
  /// a still finds the same).
  final _redacted = <ActionClip, List<RenderParagraph>>{};

  /// What the redacted words sat on, read with their bars.
  Color? _redactPlate;

  /// The bars of [c] now, in screen points: over the words wherever a
  /// paragraph still holds them, else over the whole of what the
  /// paragraph says now; top to bottom.
  List<Rect> _redactBars(String layerId, ActionClip c, RenderBox screen) {
    if (_now.t < c.at) {
      _redacted.remove(c);
      return const [];
    }
    final root = _screenKey.currentContext;
    if (root is! Element) return const [];
    final within =
        (c.target.isEmpty ? null : _targetElement(layerId, c.target)) ?? root;
    final held = _redacted.putIfAbsent(c, () => []);
    final words = c.text.toLowerCase();
    void visit(Element e) {
      final r = e.renderObject;
      if (r is RenderParagraph &&
          r.attached &&
          r.text.toPlainText().toLowerCase().contains(words) &&
          !held.contains(r)) {
        held.add(r);
        _redactPlate ??= _colourBehind(e);
      }
      e.visitChildElements(visit);
    }

    if (words.isNotEmpty) visit(within);
    held.removeWhere((r) => !r.attached || !r.hasSize);
    final out = <Rect>[];
    for (final r in held) {
      var lines = ActionMarksPainter.wordLines(r, c.text);
      if (lines.isEmpty) {
        final all = r.text.toPlainText();
        lines = [
          for (final b in r.getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: all.length),
          ))
            b.toRect(),
        ];
      }
      final m = r.getTransformTo(screen);
      for (final l in lines) {
        out.add(MatrixUtils.transformRect(m, l));
      }
    }
    out.sort((a, b) => a.top.compareTo(b.top));
    return out;
  }

  /// The first paragraph in [box] (with digits in it, for a count).
  static RenderParagraph? _paragraphIn(RenderBox box, {bool digits = false}) {
    RenderParagraph? found;
    void visit(RenderObject r) {
      if (found != null) return;
      if (r is RenderParagraph &&
          (!digits || r.text.toPlainText().contains(RegExp('[0-9]')))) {
        found = r;
        return;
      }
      r.visitChildren(visit);
    }

    visit(box);
    return found;
  }

  /// What can be pressed round [e] (a button, a chip, a tile), when [e] is
  /// only its words; else [e].
  static Element? _pressableAround(Element? e) {
    if (e == null) return null;
    final w = e.widget;
    if (w is! Text && w is! RichText) return e;
    Element? found;
    var depth = 0;
    e.visitAncestorElements((a) {
      final hit = switch (a.widget) {
        InkWell(:final onTap) || InkResponse(:final onTap) => onTap != null,
        GestureDetector(:final onTap) => onTap != null,
        ButtonStyleButton() || IconButton() => true,
        _ => false,
      };
      if (hit) {
        found = a;
        return false;
      }
      return ++depth < 10;
    });
    return found ?? e;
  }

  /// The colour [e] paints itself in, when it fills a box of its own (a
  /// button, a chip): the first coloured box in it.
  static Color? _colourOf(Element e) {
    Color? found;
    void visit(Element x) {
      if (found != null) return;
      final c = switch (x.widget) {
        ColoredBox(:final color) => color,
        Container(:final color?) => color,
        Container(decoration: BoxDecoration(:final color?)) => color,
        DecoratedBox(decoration: BoxDecoration(:final color?)) => color,
        Material(:final color?, :final type)
            when type != MaterialType.transparency =>
          color,
        Ink(decoration: BoxDecoration(:final color?)) => color,
        _ => null,
      };
      if (c != null && c.a > 0.95) {
        found = c;
        return;
      }
      x.visitChildElements(visit);
    }

    visit(e);
    return found;
  }

  /// The colour the app draws behind [e]: the nearest coloured box, card,
  /// surface or page above it.
  static Color _colourBehind(Element e) {
    Color? found;
    e.visitAncestorElements((a) {
      final w = a.widget;
      final c = switch (w) {
        ColoredBox(:final color) => color,
        Container(:final color?) => color,
        Container(decoration: BoxDecoration(:final color?)) => color,
        DecoratedBox(decoration: BoxDecoration(:final color?)) => color,
        Material(:final color?, :final type)
            when type != MaterialType.transparency =>
          color,
        Card(:final color?) => color,
        Scaffold(:final backgroundColor?) => backgroundColor,
        _ => null,
      };
      if (c != null && c.a > 0.95) {
        found = c;
        return false;
      }
      return true;
    });
    return found ?? Theme.of(e).scaffoldBackgroundColor;
  }

  /// The pointer's stops: the scene's taps, touches, drags and typing that
  /// name a widget, in time order, where each widget is now.
  List<CursorStop> _cursorStops() {
    final screen = _screenBox;
    if (screen == null) return const [];
    final out = <CursorStop>[];
    for (final a in _now.actions) {
      final c = a.clip;
      final kind = c.kind;
      final points =
          kind == ActionKind.tap ||
          kind == ActionKind.touch ||
          kind == ActionKind.drag ||
          kind == ActionKind.hover ||
          kind == ActionKind.select ||
          (kind == ActionKind.type && c.target.isNotEmpty);
      if (!points) continue;
      if (kind == ActionKind.select) {
        // From the start of the words to their end, as a selection is
        // dragged.
        final ends = _wordsEnds(a.layerId, c, screen);
        if (ends != null) {
          out.add(
            CursorStop(c, ends.$1, CursorShape.text, travel: ends.$2 - ends.$1),
          );
        }
        continue;
      }
      final e = _targetElement(a.layerId, c.target);
      final box = e?.findRenderObject();
      if (box is! RenderBox) continue;
      final at = ScreenPresses.centreIn(screen, box);
      if (at == null) continue;
      out.add(CursorStop(c, at, cursorShapeOver(e)));
    }
    out.sort((x, y) => x.clip.at.compareTo(y.clip.at));
    return out;
  }

  /// Moves, turns and sizes the 3D phone as the scene has it now.
  void _placePhone() {
    final pose = _now.phone;
    final node = widget.stage.phone.node..visible = _now.phoneVisible;
    if (pose.x == 0 &&
        pose.y == 0 &&
        pose.z == 0 &&
        !pose.turned &&
        pose.scale == 1) {
      node.localTransform = vm.Matrix4.identity();
      return;
    }
    const u = stageUnitsPerPoint;
    // Points to world units: x right, y down the screen (world y is up),
    // z toward the viewer (the camera sits on world -z).
    node.localTransform = mul([
      vm.Matrix4.translationValues(pose.x * u, -pose.y * u, -pose.z * u),
      vm.Matrix4.rotationZ(-radians(pose.rotateZ)),
      vm.Matrix4.rotationY(-radians(pose.rotateY)),
      vm.Matrix4.rotationX(radians(pose.rotateX)),
      vm.Matrix4.diagonal3Values(pose.scale, pose.scale, pose.scale),
    ]);
  }

  void _lookSoon() {
    if (_looking) return;
    _looking = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _looking = false;
      _look();
    });
  }

  // ── Finding the parts ────────────────────────────────────────────────

  static String _sig(PartLayer p) => '${p.type}#${p.index}';

  void _look() {
    if (!mounted) return;
    final root = _screenKey.currentContext;
    if (root is! Element) {
      _lookSoon();
      return;
    }
    var changed = false;
    final parts = widget.scene.parts;
    _found.removeWhere((i, f) => i >= parts.length || f.sig != _sig(parts[i]));
    for (var i = 0; i < parts.length; i++) {
      final f = _found[i];
      final pick = Pick.typeName(parts[i].type).nth(parts[i].index);
      final e = f != null && f.element.mounted ? f.element : _find(root, pick);
      if (e == null) continue;
      final rect = _rectIn(root, e);
      if (rect == null) continue;
      if (f == null) {
        final found = _Found(
          _sig(parts[i]),
          e,
          rect,
          _copy(e, rect, i, ghost: false),
          _copy(e, rect, i, ghost: true),
          _kindOf(e, rect, _device.size),
        );
        final given = parts[i].ghost.patch;
        if (given != null) {
          found
            ..ground.value = given
            ..groundKnown = true;
        }
        _shapeOf(found, root);
        _found[i] = found;
        changed = true;
      } else if (f.element != e || f.slot != rect) {
        f
          ..element = e
          ..slot = rect;
        _shapeOf(f, root);
        changed = true;
      }
    }
    if (changed) {
      setState(() {});
      widget.handle?.found.ring();
    }
    // A part is due at its lift: one the app builds later (a row as
    // speech is heard, a chart once an answer comes) is looked for every
    // frame until then, and only a part due and missing holds the stage.
    final due = [
      for (var i = 0; i < parts.length; i++)
        if (_due(parts[i])) i,
    ];
    final all = due.every(
      (i) => _found.containsKey(i) || _givenUp[i] == _sig(parts[i]),
    );
    // A hidden phone's screen is never painted, so there is nothing to
    // read: what its parts leave is never seen either.
    if (!widget.scene.phone.visible) {
      for (final f in _found.values) {
        f.groundKnown = true;
      }
    }
    if (all && _found.values.any((f) => !f.groundKnown)) {
      _readGrounds(root);
    }
    widget.handle?._ready = all && _found.values.every((f) => f.groundKnown);
    if (_found.length < parts.length) _lookSoon();
  }

  /// Whether part [p] must be found by now: from its lift on.
  bool _due(PartLayer p) => p.liftsAt <= _now.t + 1e-6;

  /// See [ShotStageHandle.waitingFor].
  List<String> _waitingFor() {
    final parts = widget.scene.parts;
    final screen = widget.scene.phone.screen;
    final root = _screenKey.currentContext;
    // What the screen draws, by type name, counted, for a part no widget
    // matches: the count of its own type, or the names like it.
    final drawn = <String, int>{};
    if (root is Element) {
      void visit(Element e) {
        final name = e.widget.runtimeType.toString();
        drawn[name] = (drawn[name] ?? 0) + 1;
        e.debugVisitOnstageChildren(visit);
      }

      root.debugVisitOnstageChildren(visit);
    }
    String hint(PartLayer p) {
      var count = 0;
      for (final MapEntry(:key, :value) in drawn.entries) {
        if (isTypeNamed(key, p.type)) count += value;
      }
      if (count > 0) {
        return ' (it draws $count ${p.type}, so #${p.index + 1} is past the '
            'last)';
      }
      final want = p.type.toLowerCase().replaceAll('_', '');
      // A name that holds the other, or is a slip of the keys from it.
      bool alike(String n) {
        final have = n.toLowerCase().replaceAll('_', '');
        if (have.length < 4) return false;
        if (have.contains(want) || want.contains(have)) return true;
        return _editDistance(have, want) <= math.max(2, want.length ~/ 6);
      }

      final like = [
        for (final n in drawn.keys)
          if (alike(n)) n,
      ]..sort((a, b) => drawn[b]!.compareTo(drawn[a]!));
      return like.isEmpty
          ? ' (no widget of that type is drawn there)'
          : ' (it draws ${like.take(4).join(', ')})';
    }

    String lift(PartLayer p) =>
        p.liftsAt > 0 ? ' at its lift (${_seconds(p.liftsAt)})' : '';
    return [
      for (var i = 0; i < parts.length; i++)
        if (_found[i] == null && _givenUp[i] == _sig(parts[i]))
          ...const <String>[]
        else if (_found[i] == null && _due(parts[i]))
          'part ${parts[i].type}'
              '${parts[i].index > 0 ? ' #${parts[i].index + 1}' : ''} '
              'matches no widget on the screen “$screen”${lift(parts[i])}'
              '${hint(parts[i])}'
        else if (_found[i]?.groundKnown == false)
          'part ${parts[i].type}: found, but the colour under it was never '
              'read',
    ];
  }

  /// See [ShotStageHandle.leftOut].
  bool _leftOut(int i) {
    final parts = widget.scene.parts;
    return i < parts.length &&
        _found[i] == null &&
        _givenUp[i] == _sig(parts[i]);
  }

  /// See [ShotStageHandle.giveUp].
  List<String> _giveUp() {
    final parts = widget.scene.parts;
    final lines = <String>[];
    final waiting = _waitingFor();
    for (var i = 0, k = 0; i < parts.length; i++) {
      final missing = _found[i] == null && _due(parts[i]);
      final shown = _found[i] == null && _givenUp[i] == _sig(parts[i]);
      if (shown) continue;
      if (missing) {
        _givenUp[i] = _sig(parts[i]);
        lines.add(waiting[k]);
      }
      if (missing || _found[i]?.groundKnown == false) k++;
    }
    if (lines.isNotEmpty) _look();
    return lines;
  }

  static String _seconds(double s) =>
      '${s.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}s';

  /// How many letters must change to make [a] into [b] (Levenshtein).
  static int _editDistance(String a, String b) {
    if ((a.length - b.length).abs() > 3) return 99;
    var row = List<int>.generate(b.length + 1, (j) => j);
    for (var i = 1; i <= a.length; i++) {
      final next = List<int>.filled(b.length + 1, i);
      for (var j = 1; j <= b.length; j++) {
        next[j] = math.min(
          math.min(next[j - 1] + 1, row[j] + 1),
          row[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1),
        );
      }
      row = next;
    }
    return row[b.length];
  }

  /// Reads [f]'s own outline, and the outline of what holds it when it
  /// has none: what its ghost, its patch, its shadow and its lifted
  /// background are drawn in.
  static void _shapeOf(_Found f, Element root) {
    f.own = PartShape.of(f.element);
    f.holder = f.own == null ? _holderOf(root, f.element, f.slot) : null;
  }

  /// The outline of the nearest widget round [e] (below [root]) that draws
  /// one and holds all of [slot], with its box in screen points.
  static (PartShape, Rect)? _holderOf(Element root, Element e, Rect slot) {
    (PartShape, Rect)? found;
    e.visitAncestorElements((a) {
      if (a == root) return false;
      final ro = a is RenderObjectElement ? a.renderObject : null;
      if (ro is RenderBox && ro.hasSize && ro.attached) {
        final shape = PartShape.drawnBy(ro);
        final box = shape == null ? null : _rectIn(root, a);
        if (box != null &&
            box.inflate(1).contains(slot.topLeft) &&
            box.inflate(1).contains(slot.bottomRight - const Offset(1, 1))) {
          found = (shape!, box);
          return false;
        }
      }
      return true;
    });
    return found;
  }

  /// The first element [pick] names among what the screen shows (a route
  /// the app has covered is passed over), with [Pick.inner] inside it if
  /// it names one, and [Pick.index] counting matches.
  static Element? _find(Element root, Pick pick) {
    var seen = 0;
    Element? match;
    bool holds(Element e, Pick inner) {
      var found = false;
      void look(Element c) {
        if (found) return;
        if (inner.test(c.widget)) {
          found = true;
          return;
        }
        c.debugVisitOnstageChildren(look);
      }

      e.debugVisitOnstageChildren(look);
      return found;
    }

    void visit(Element e) {
      if (match != null) return;
      if (pick.test(e.widget) &&
          (pick.inner == null || holds(e, pick.inner!)) &&
          seen++ == pick.index) {
        match = e;
        return;
      }
      e.debugVisitOnstageChildren(visit);
    }

    root.debugVisitOnstageChildren(visit);
    return match;
  }

  /// What kind of widget [e] looks like, from what it draws: a field if it
  /// holds an editable text, a photo if a picture fills most of it, a
  /// button if it is short and takes taps, words if it draws nothing but
  /// words, a row if it is a short band across the screen, else a card.
  static PartKind _kindOf(Element e, Rect slot, Size screen) {
    var editable = false, image = 0.0, paragraphs = 0, boxes = 0;
    void visit(RenderObject r) {
      if (r is RenderEditable) editable = true;
      if (r is RenderImage && r.hasSize) {
        image = math.max(image, r.size.width * r.size.height);
      }
      if (r is RenderParagraph) paragraphs++;
      if (r is RenderDecoratedBox ||
          r is RenderPhysicalShape ||
          r is RenderClipPath) {
        boxes++;
      }
      r.visitChildren(visit);
    }

    final ro = e.findRenderObject();
    if (ro != null) visit(ro);
    var taps = false;
    void look(Element c) {
      if (taps) return;
      final name = c.widget.runtimeType.toString();
      if (c.widget is GestureDetector ||
          name.contains('Button') ||
          name == 'InkWell') {
        taps = true;
        return;
      }
      c.visitChildElements(look);
    }

    look(e);
    final area = slot.width * slot.height;
    if (editable) return PartKind.field;
    if (area > 0 && image > area * 0.5) return PartKind.photo;
    if (taps && slot.height <= 64) return PartKind.button;
    if (boxes == 0 && paragraphs > 0) return PartKind.text;
    if (slot.height <= 88 && slot.width >= screen.width * 0.7) {
      return PartKind.row;
    }
    return PartKind.card;
  }

  /// [e]'s box in the screen's own points.
  static Rect? _rectIn(Element root, Element e) {
    final rootBox = root.findRenderObject();
    final box = e.findRenderObject();
    if (rootBox is! RenderBox || box is! RenderBox) return null;
    if (!rootBox.hasSize || !box.hasSize || !box.attached) return null;
    return MatrixUtils.transformRect(
      box.getTransformTo(rootBox),
      Offset.zero & box.size,
    );
  }

  /// Reads the colour the screen shows just left of each part (its ground),
  /// from one capture of the screen: the patch a lift leaves. Done before
  /// the shot's first frame is drawn (the driver waits for
  /// [ShotStageHandle.ready]).
  Future<void> _readGrounds(Element root) async {
    if (_reading) return;
    _reading = true;
    try {
      final boundary = root.findRenderObject();
      if (boundary is! RenderRepaintBoundary) return;
      final image = await boundary.toImage();
      final ByteData? bytes;
      try {
        bytes = await image.toByteData();
      } finally {
        image.dispose();
      }
      if (bytes == null || !mounted) return;
      final data = bytes;
      final w = boundary.size.width.round();
      final h = boundary.size.height.round();
      Color at(double px, double py) {
        final x = px.round().clamp(0, w - 1), y = py.round().clamp(0, h - 1);
        final o = (y * w + x) * 4;
        return Color.fromARGB(
          255,
          data.getUint8(o),
          data.getUint8(o + 1),
          data.getUint8(o + 2),
        );
      }

      for (final f in _found.values) {
        if (f.groundKnown) continue;
        final r = f.slot;
        // A part that draws its own background (a card) sat on what is
        // just outside it. One that draws none (a row in a list) sat on
        // what shows through it: read inside its edges, where its padding
        // is, and take the colour most of them agree on.
        f
          ..ground.value = f.own != null
              ? at(r.left - 4, r.center.dy)
              : _most([
                  at(r.left + 2, r.center.dy),
                  at(r.left + 2, r.top + 3),
                  at(r.right - 3, r.top + 3),
                  at(r.left + 2, r.bottom - 3),
                  at(r.right - 3, r.bottom - 3),
                ])
          ..groundKnown = true;
      }
      setState(() {});
      _lookSoon();
    } finally {
      _reading = false;
    }
  }

  /// The colour that shows up most in [cs] (the first, on a tie).
  static Color _most(List<Color> cs) {
    var best = cs.first, most = 0;
    for (final c in cs) {
      final n = cs.where((d) => d == c).length;
      if (n > most) {
        best = c;
        most = n;
      }
    }
    return best;
  }

  /// The outline part [f]'s lifted copy, its shadow and its look are drawn
  /// in: its own, or (for a part with no background of its own) continuous
  /// corners like the card that holds it, else the kit's [ReelKit.liftRadius].
  PartShape _liftShape(_Found f) {
    if (f.own case final own?) return own;
    final h = f.holder?.$1;
    final r = switch (h?.kind) {
      PartShapeKind.superellipse || PartShapeKind.rounded => h!.radius,
      _ => widget.kit.liftRadius,
    };
    return PartShape.superellipse(math.min(r, f.slot.shortestSide / 2));
  }

  /// The patch a part leaves, in the box its look is drawn in (the slot
  /// grown by a point on every side, its origin a point above and left of
  /// the slot's): the part's own outline grown by that point, or, for a part
  /// with no outline of its own, its slot inside the outline of what holds
  /// it (so a row's patch keeps its card's corners).
  Path _patchPath(_Found f) {
    final o = f.slot.topLeft - const Offset(1, 1);
    final slot = (Offset.zero & f.slot.size).shift(const Offset(1, 1));
    if (f.own case final own?) return own.pathIn(slot, grow: 1);
    final box = Path()..addRect(slot.inflate(1));
    final h = f.holder;
    if (h == null) return box;
    return Path.combine(
      PathOperation.intersect,
      box,
      h.$1.pathIn(h.$2.shift(-o)),
    );
  }

  /// The box a part's copy is laid out in: as wide as the part, and tall
  /// enough for it to grow (a sentence running onto another line) without
  /// the box changing. The copy sits at its top, at its own height.
  static Size _box(Rect slot) =>
      Size(slot.width, math.max(slot.height * 1.8, slot.height + 72));

  /// A live copy of the part [e] at [slot], laid out in its [_box]. The
  /// ghost's copy is faded, softened and greyed over a patch of the colour
  /// the part sat on (grown by a point, so the part's own anti-aliased edge
  /// is covered), and its box is a point larger all round to hold that.
  Widget _copy(
    Element e,
    Rect slot,
    int i, {
    required bool ghost,
    bool onion = false,
  }) {
    Widget copy = _LiveCopy(
      source: () => _found[i]?.element ?? e,
      first: e.widget,
      time: widget.time,
      onBuilt: (el) {
        final f = _found[i];
        if (f == null || onion) return;
        (ghost ? f.ghostBuilt : f.cardBuilt).element = el;
      },
    );
    if (!ghost) {
      // A part with no background of its own (a row of a list) lifts on
      // one: the colour it sat on, in its card's corners, so it reads as a
      // piece of the app and not as words floating over it.
      copy = LiftBacking(
        of: () {
          final f = _found[i];
          return f == null || f.own != null ? null : (f.ground, _liftShape(f));
        },
        child: copy,
      );
    }
    if (ghost) {
      final g = widget.scene.parts[i].ghost;
      copy = Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: -1,
            top: -1,
            right: -1,
            bottom: -1,
            child: _Ground(of: () => _found[i]?.ground),
          ),
          Opacity(
            opacity: g.opacity,
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(
                sigmaX: g.blur,
                sigmaY: g.blur,
                tileMode: TileMode.decal,
              ),
              child: ColorFiltered(
                colorFilter: ColorFilter.matrix(_saturation(g.saturation)),
                child: copy,
              ),
            ),
          ),
        ],
      );
    }
    final box = _box(slot);
    return SizedBox(
      width: box.width + (ghost ? 2 : 0),
      height: box.height + (ghost ? 2 : 0),
      child: MediaQuery(
        data: _device.media,
        child: steadyWrap(
          widget.host,
          Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: EdgeInsets.all(ghost ? 1 : 0),
              // Its own height, as on the screen: a card that fills the
              // height it is given (AppCard does) would otherwise grow to
              // the whole box.
              child: SizedBox(
                width: slot.width,
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minHeight: 0,
                  maxHeight: double.infinity,
                  child: copy,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// A colour matrix keeping [s] of the colour (Rec. 709 luma).
  static List<double> _saturation(double s) {
    const r = 0.2126, g = 0.7152, b = 0.0722;
    final i = 1 - s;
    return [
      r * i + s, g * i, b * i, 0, 0, //
      r * i, g * i + s, b * i, 0, 0,
      r * i, g * i, b * i + s, 0, 0,
      0, 0, 0, 1, 0,
    ];
  }

  Rect? _slotOf(int i) => _found[i]?.slot;

  (String, String)? _texts(int i) {
    final f = _found[i];
    final built = f?.cardBuilt.element;
    if (f == null || built == null || !built.mounted || !f.element.mounted) {
      return null;
    }
    return (_textOf(built), _textOf(f.element));
  }

  /// The ghost copy's box in the screen's points, through the paint
  /// transforms both share (the camera's, which cancels out).
  Rect? _ghostRect(int i) {
    final built = _found[i]?.ghostBuilt.element;
    final screen = _screenKey.currentContext?.findRenderObject();
    final box = built != null && built.mounted
        ? built.findRenderObject()
        : null;
    if (box is! RenderBox || screen is! RenderBox) return null;
    if (!box.hasSize || !screen.hasSize || !box.attached) return null;
    final toScreen = Matrix4.tryInvert(screen.getTransformTo(null));
    if (toScreen == null) return null;
    return MatrixUtils.transformRect(
      toScreen..multiply(box.getTransformTo(null)),
      Offset.zero & box.size,
    );
  }

  static String _textOf(Element e) {
    final out = StringBuffer();
    void visit(RenderObject r) {
      if (r is RenderParagraph) out.write(r.text.toPlainText());
      r.visitChildren(visit);
    }

    final r = e.findRenderObject();
    if (r != null) visit(r);
    return '$out';
  }

  // ── Where things are drawn, for the editor ───────────────────────────

  List<Offset>? _corners(GlobalKey key, [Rect? within]) {
    final box = key.currentContext?.findRenderObject();
    final me = context.findRenderObject();
    if (box is! RenderBox || me is! RenderBox || !box.attached) return null;
    if (!box.hasSize || !me.hasSize) return null;
    final m = box.getTransformTo(me);
    final r = within ?? Offset.zero & box.size;
    return [
      for (final p in [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft])
        MatrixUtils.transformPoint(m, p),
    ];
  }

  List<Offset>? _screenOnFrame() {
    final s = _now;
    if (!s.phoneVisible || s.phone.opacity < 0.05) return null;
    final box = _screenLayerKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final m = box.getTransformTo(null);
    final r = Offset.zero & box.size;
    return [
      for (final p in [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft])
        MatrixUtils.transformPoint(m, p),
    ];
  }

  List<({String id, String text, List<List<Offset>> lines})> _wordsOnFrame() =>
      wordsOnFrame(_now.texts, _textKeys);

  List<Offset>? _outline(String id) {
    if (id == widget.scene.phone.id) return _corners(_screenLayerKey);
    final textKey = _textKeys[id];
    if (textKey != null) return _corners(textKey);
    final i = widget.scene.parts.indexWhere((p) => p.id == id);
    final f = _found[i];
    if (i < 0 || f == null) return null;
    final s = _now.parts[i];
    if (!s.lifted) return _slotOutline(i);
    return _corners(f.cardKey, Offset.zero & f.slot.size);
  }

  List<Offset>? _quad(String id) {
    // Words: the sparkle they hold (a glyph a wipe grows from), else the
    // whole of them.
    final words = _textKeys[id]?.currentContext?.findRenderObject();
    final stage = context.findRenderObject();
    if (words is RenderBox &&
        words.attached &&
        words.hasSize &&
        stage is RenderBox) {
      final r =
          (words is RenderKineticText ? words.glyphRect(wipeGlyph) : null) ??
          Offset.zero & words.size;
      final m = words.getTransformTo(stage);
      return [
        for (final p in [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft])
          MatrixUtils.transformPoint(m, p),
      ];
    }
    final i = widget.scene.parts.indexWhere((p) => p.id == id);
    final f = i < 0 ? null : _found[i];
    final me = context.findRenderObject();
    if (f == null ||
        me is! RenderBox ||
        !me.hasSize ||
        i >= _now.parts.length) {
      return null;
    }
    final m = _placeAt(f, _poseOf(f, _now.parts[i]))();
    final camera = _camera.value;
    final r = Offset.zero & f.slot.size;
    final out = <Offset>[];
    for (final p in [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft]) {
      final at = camera.project(
        m.transformed3(vm.Vector3(p.dx, p.dy, 0)),
        me.size,
      );
      if (at == null) return null;
      out.add(at);
    }
    return out;
  }

  ({Widget copy, Size box, Size slot, Pose pose})? _morphCopy(String id) {
    final i = widget.scene.parts.indexWhere((p) => p.id == id);
    final f = i < 0 ? null : _found[i];
    if (f == null || i >= _now.parts.length) return null;
    final copy = f.morph ??= _copy(
      f.element,
      f.slot,
      i,
      ghost: false,
      onion: true,
    );
    return (
      copy: copy,
      box: _box(f.slot),
      slot: f.slot.size,
      pose: _now.parts[i].pose,
    );
  }

  /// Where a part's box goes for [pose]: its slot moved by the pose's x and
  /// y, lifted by its z, turned and sized about its own centre.
  /// The lens now: its focal plane's depth from the eye (world units) and
  /// how soft out of focus is; null when nothing is soft.
  ({double depth, double blur})? _lensNow(StageState s) {
    final lens = s.lens;
    if (!lens.any || _viewport.isEmpty) return null;
    final from = _depthOf(lens.from, s), to = _depthOf(lens.to, s);
    final depth = from == null
        ? to
        : to == null
        ? from
        : from + (to - from) * lens.progress;
    if (depth == null) return null;
    return (depth: depth, blur: lens.blur);
  }

  /// How far in front of the eye [world] is, along the way it looks.
  double _along(vm.Vector3 world) {
    final c = _camera.value;
    return (world - c.eye).dot((c.target - c.eye).normalized());
  }

  /// Where the middle of the phone's screen is, in world units.
  vm.Vector3 get _screenMiddle =>
      widget.stage.phone.screenToWorld().transformed3(
        vm.Vector3(_device.size.width / 2, _device.size.height / 2, 0),
      );

  /// Where the middle of part [i] is now, in world units.
  vm.Vector3 _partMiddle(int i, _Found f, StageState s) => _placeAt(
    f,
    _poseOf(f, s.parts[i]),
  )().transformed3(vm.Vector3(f.slot.width / 2, f.slot.height / 2, 0));

  /// How far in front of the eye words over the frame are: on the plane
  /// the camera looks at, moved toward it by their z.
  double _wordsDepth(TextState t) =>
      _camera.value.distance - t.pose.z * stageUnitsPerPoint;

  /// How far in front of the eye the layer [id] is; null for none.
  double? _depthOf(String? id, StageState s) {
    if (id == null) return null;
    if (id == widget.scene.phone.id) return _along(_screenMiddle);
    final parts = widget.scene.parts;
    for (var i = 0; i < parts.length; i++) {
      final f = _found[i];
      if (parts[i].id == id && f != null && i < s.parts.length) {
        return _along(_partMiddle(i, f, s));
      }
    }
    for (final t in s.texts) {
      if (t.id == id) return _wordsDepth(t);
    }
    return null;
  }

  /// How soft [depth] is under [lens]: a blur's sigma in the frame's points.
  static double _defocus(({double depth, double blur})? lens, double depth) =>
      lens == null ? 0 : FocusState.sigmaAt(depth - lens.depth, lens.blur);

  /// [sigma] frame points in the own points of a layer of [scale] at
  /// [world]: what its blur is set to, before the camera lays it out.
  double _inLayer(double sigma, vm.Vector3 world, double scale) {
    if (sigma <= 0) return 0;
    final perPoint = ViewSpace(_camera.value, _viewport).unitsPerPoint(world);
    return sigma * perPoint / (stageUnitsPerPoint * scale);
  }

  /// [child] out of focus by [sigma] of its own points (passed through, as
  /// drawn, when sharp: the same widget either way).
  static Widget _soft(double sigma, Widget child) => ImageFiltered(
    enabled: sigma > 0,
    imageFilter: ui.ImageFilter.blur(
      sigmaX: sigma,
      sigmaY: sigma,
      tileMode: TileMode.decal,
    ),
    child: child,
  );

  /// A layer [size] points across placed by [placement], wider than the
  /// stage itself (a shadow with room round it, a burst): drawn flat at a
  /// third of its size and laid on the camera three times larger, so the
  /// flat picture fits the stage (the engine culls what falls past it) and
  /// is still drawn at full detail (FlatTransform draws it up to three
  /// times its points).
  static StageLayer _wideLayer({
    required String id,
    required Size size,
    required vm.Matrix4 Function() placement,
    required Widget child,
  }) {
    const k = 3.0;
    return StageLayer(
      id: id,
      size: size / k,
      placement: () => mul([placement(), vm.Matrix4.diagonal3Values(k, k, 1)]),
      child: OverflowBox(
        alignment: Alignment.topLeft,
        minWidth: size.width,
        maxWidth: size.width,
        minHeight: size.height,
        maxHeight: size.height,
        child: Transform.scale(
          scale: 1 / k,
          alignment: Alignment.topLeft,
          child: SizedBox.fromSize(size: size, child: child),
        ),
      ),
    );
  }

  /// How much room a part takes in a line of [size]-point words: its slot's
  /// shape, [heldHeight] times the words' size tall.
  static Size _heldSize(_Found f, double size) {
    final h = size * heldHeight;
    return Size(h * f.slot.width / math.max(1, f.slot.height), h);
  }

  /// A held part's height, in the line's type sizes.
  static const heldHeight = 1.9;

  /// The room each part held in [t]'s line takes, by id.
  Map<String, Size> _heldIn(TextState t) {
    final out = <String, Size>{};
    final ids = heldParts(t.text);
    if (ids.isEmpty) return out;
    final parts = widget.scene.parts;
    for (var i = 0; i < parts.length; i++) {
      final f = _found[i];
      if (f != null && ids.contains(parts[i].id)) {
        out[parts[i].id] = _heldSize(f, t.size);
      }
    }
    return out;
  }

  /// Where part [id] sits in [t]'s line now, in the stage's box, and how
  /// far its turn in the line's reveal has come; laid out exactly as
  /// [TextOnFrame] lays the line out.
  ({Rect rect, double progress})? _heldSlot(TextState t, String id) {
    final r = RenderKineticText()
      ..configure(
        raw: t.text,
        style: TextOnFrame.styleOf(widget.kit.type, t),
        look: t.words,
        accent: const [],
        onAccent: const Color(0xFFFFFFFF),
        t: t.t,
        from: t.from,
        textAlign: TextAlign.center,
        held: _heldIn(t),
      );
    final slot = r.heldSlot(id, widget.frame.width - 48);
    r.dispose();
    if (slot == null) return null;
    final zoom = widget.zoom, p = t.pose;
    final centre =
        _viewport.center(Offset.zero) + Offset(p.x * zoom, p.y * zoom);
    final k = p.scale * zoom;
    return (
      rect: Rect.fromLTWH(
        centre.dx + slot.rect.left * k,
        centre.dy + slot.rect.top * k,
        slot.rect.width * k,
        slot.rect.height * k,
      ),
      progress: slot.progress,
    );
  }

  /// The placement that lays part [f] flat in the frame over [rect] (the
  /// stage's points), on the plane facing the camera through where [own]
  /// has it: drawn there, it is the same size and shape as the line's room
  /// for it, whatever the camera does.
  vm.Matrix4 _onFrame(_Found f, Rect rect, vm.Matrix4 own) {
    final view = ViewSpace(_camera.value, _viewport);
    final through = own.transformed3(
      vm.Vector3(f.slot.width / 2, f.slot.height / 2, 0),
    );
    vm.Vector3 at(Offset q) =>
        view.facing(q, through) ?? view.ray(q).at(_camera.value.distance);
    final k = rect.width / f.slot.width;
    final o = at(rect.topLeft);
    final x = at(rect.topLeft + Offset(k, 0)) - o;
    final y = at(rect.topLeft + Offset(0, k)) - o;
    final z = view.forward * x.length;
    return vm.Matrix4.columns(
      vm.Vector4(x.x, x.y, x.z, 0),
      vm.Vector4(y.x, y.y, y.z, 0),
      vm.Vector4(z.x, z.y, z.z, 0),
      vm.Vector4(o.x, o.y, o.z, 1),
    );
  }

  /// The camera looking straight at part [id] from as close as makes it
  /// [fit] the frame, with [keyed]'s field of view; null before the part is
  /// found.
  CameraPose? _facingPart(String id, CameraPose keyed, ScreenFit fit) {
    final own = _ownPlace(id, _now);
    if (own == null) return null;
    final (m, f) = own;
    final o = m.transformed3(vm.Vector3.zero());
    final centre = m.transformed3(
      vm.Vector3(f.slot.width / 2, f.slot.height / 2, 0),
    );
    final w = (m.transformed3(vm.Vector3(f.slot.width, 0, 0)) - o).length;
    final h = (m.transformed3(vm.Vector3(0, f.slot.height, 0)) - o).length;
    // A layer's front faces its -z.
    final n = (m.transformed3(vm.Vector3(0, 0, -1)) - o).normalized();
    final k = 2 * math.tan(radians(keyed.fov) / 2);
    final aspect = widget.frame.width / widget.frame.height;
    final d = fit == ScreenFit.fill
        ? math.min(w / (k * aspect), h / k)
        : math.max(w / (k * aspect), h / k);
    // The camera aims at a point on the glass's plane (z 0): the one on the
    // line from the part's middle toward the eye, the distance made up.
    final s = n.z.abs() < 1e-6 ? 0.0 : -centre.z / n.z;
    final aim = centre + n * s;
    var yaw = math.atan2(n.x, -n.z) * 180 / math.pi;
    while (yaw - keyed.yaw > 180) {
      yaw -= 360;
    }
    while (yaw - keyed.yaw < -180) {
      yaw += 360;
    }
    return CameraPose(
      yaw: yaw,
      pitch: math.asin(n.y.clamp(-1.0, 1.0)) * 180 / math.pi,
      distance: d - s,
      fov: keyed.fov,
      targetX: aim.x,
      targetY: aim.y,
    );
  }

  /// Part [id]'s own placement now (its path and look, not a morph's or a
  /// line's), with what was found of it; null before it is found.
  ///
  /// A part of another phone of the scene is asked of that phone's stage
  /// ([ShotStage.siblings]): they all stand in one world, under one camera.
  (vm.Matrix4, ({Size slot, double radius}))? _ownPlace(
    String id,
    StageState s,
  ) {
    final here = _localPlace(id, s);
    if (here != null) return here;
    for (final h in widget.siblings?.values ?? const <ShotStageHandle>[]) {
      if (identical(h, widget.handle)) continue;
      final there = h.ownPlace(id);
      if (there != null) return there;
    }
    return null;
  }

  (vm.Matrix4, ({Size slot, double radius}))? _localPlace(
    String id, [
    StageState? state,
  ]) {
    final s = state ?? _now;
    final parts = widget.scene.parts;
    for (var j = 0; j < parts.length; j++) {
      final f = _found[j];
      if (parts[j].id != id || f == null || j >= s.parts.length) continue;
      return (
        _placeAt(f, _poseOf(f, s.parts[j]))(),
        (slot: f.slot.size, radius: _liftShape(f).radius),
      );
    }
    return null;
  }

  /// [place] (the placement of part [to]) laid out for part [from]: its
  /// middle on [to]'s middle, sized evenly to [to]'s width (never
  /// stretched: the shape round it changes, see [_morphClip]).
  static vm.Matrix4 _onto(vm.Matrix4 place, Size from, Size to) {
    final k = to.width / math.max(1, from.width);
    return mul([
      place,
      vm.Matrix4.translationValues(to.width / 2, to.height / 2, 0),
      vm.Matrix4.diagonal3Values(k, k, 1),
      vm.Matrix4.translationValues(-from.width / 2, -from.height / 2, 0),
    ]);
  }

  /// [place] turned [degrees] about the vertical through the middle of a
  /// part of [size]: a flip.
  static vm.Matrix4 _turnedAbout(vm.Matrix4 place, Size size, double degrees) =>
      degrees == 0
      ? place
      : mul([
          place,
          vm.Matrix4.translationValues(size.width / 2, size.height / 2, 0),
          vm.Matrix4.rotationY(radians(degrees)),
          vm.Matrix4.translationValues(-size.width / 2, -size.height / 2, 0),
        ]);

  /// The rounded shape part [f] is seen through while it becomes [other]
  /// ([leaving]) or grows out of it, [k] of the way: one box changing from
  /// the first part's size and corners to the second's, in [f]'s own
  /// points, so the two read as one thing changing shape.
  static RRect _morphClip(
    ({Size slot, double radius}) f,
    ({Size slot, double radius}) other,
    double k, {
    required bool leaving,
  }) {
    final a = leaving ? f : other, b = leaving ? other : f;
    // [f]'s points per point of the box: [f] is drawn at the other's width
    // at the far end of the way.
    final scale = leaving
        ? b.slot.width / math.max(1, a.slot.width)
        : a.slot.width / math.max(1, b.slot.width);
    final fromSize = leaving ? a.slot : a.slot / scale;
    final toSize = leaving ? b.slot / scale : b.slot;
    final ra = a.radius, rb = b.radius;
    final fromR = leaving ? ra : ra / scale, toR = leaving ? rb / scale : rb;
    final size = Size.lerp(fromSize, toSize, k)!;
    return RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: f.slot.center(Offset.zero),
        width: size.width,
        height: size.height,
      ),
      Radius.circular(fromR + (toR - fromR) * k),
    );
  }

  /// [a] to [b] by [k], entry by entry.
  static vm.Matrix4 _between(vm.Matrix4 a, vm.Matrix4 b, double k) {
    if (k <= 0) return a;
    if (k >= 1) return b;
    final out = vm.Matrix4.zero();
    for (var i = 0; i < 16; i++) {
      out.storage[i] = a.storage[i] + (b.storage[i] - a.storage[i]) * k;
    }
    return out;
  }

  /// [ps]'s pose with the glide toward the middle of its screen that
  /// going on alone gives it (`alone … place centre`).
  Pose _poseOf(_Found f, PartState ps) {
    final p = ps.pose;
    final ring = ps.ring;
    if (ps.centring == 0 && ring == null) return p;
    final toMiddle = _device.size.center(Offset.zero) - f.slot.center;
    var d = toMiddle * ps.centring;
    var dz = 0.0;
    // On a carousel's ring: round the middle of the screen.
    if (ring != null) {
      d += (toMiddle + Offset(ring.x, ring.y)) * ring.weight;
      dz = ring.z * ring.weight;
    }
    return Pose(
      x: p.x + d.dx,
      y: p.y + d.dy,
      z: p.z + dz,
      rotateX: p.rotateX,
      rotateY: p.rotateY,
      rotateZ: p.rotateZ,
      scale: p.scale,
      opacity: p.opacity,
      tint: p.tint,
      blur: p.blur,
      radius: p.radius,
    );
  }

  /// The screen's outline now: the phone's rounded glass, its corners
  /// squaring off as the camera goes into a screen that will fill the
  /// frame, so no ground shows at the frame's corners once in.
  ui.Path _screenClip(StageState s) {
    final w = s.wiped;
    if (w.amount >= 1) return _cornersNow(s);
    // Wiping in: only the side the edge has crossed.
    final size = _device.size;
    final shown = w.fromRight
        ? Rect.fromLTRB(size.width * (1 - w.amount), 0, size.width, size.height)
        : Rect.fromLTRB(0, 0, size.width * w.amount, size.height);
    return Path.combine(
      PathOperation.intersect,
      _cornersNow(s),
      Path()..addRect(shown),
    );
  }

  /// The screen's rounded outline now (see [_screenClip]).
  ui.Path _cornersNow(StageState s) {
    if (s.screenIn <= 0 || s.screenFit != ScreenFit.fill) return _clip;
    final k = 1 - s.screenIn;
    if (k <= 0) return Path()..addRect(Offset.zero & _device.size);
    return squirclePath(
      _spec.screen.width,
      _spec.screen.height,
      _spec.cornerExtent * k,
      _spec.cornerExponent,
    );
  }

  vm.Matrix4 Function() _placeAt(_Found f, Pose pose) {
    final phone = widget.stage.phone;
    final box = _box(f.slot);
    return () {
      final rect = Rect.fromLTWH(
        f.slot.left + pose.x,
        f.slot.top + pose.y,
        box.width,
        box.height,
      );
      final base = phone.rectToWorld(rect, lift: 0.2 + pose.z);
      if (!pose.turned && pose.scale == 1) return base;
      final c = f.slot.size.center(Offset.zero);
      return mul([
        base,
        vm.Matrix4.translationValues(c.dx, c.dy, 0),
        vm.Matrix4.rotationZ(radians(pose.rotateZ)),
        vm.Matrix4.rotationY(radians(pose.rotateY)),
        vm.Matrix4.rotationX(radians(pose.rotateX)),
        vm.Matrix4.diagonal3Values(pose.scale, pose.scale, pose.scale),
        vm.Matrix4.translationValues(-c.dx, -c.dy, 0),
      ]);
    };
  }

  List<Offset>? _slotOutline(int i) {
    final f = _found[i];
    if (f == null) return null;
    return _corners(_screenLayerKey, f.slot);
  }

  Offset? _projectPart(int i, vm.Vector3 p) {
    final f = _found[i];
    final me = context.findRenderObject();
    if (f == null || me is! RenderBox || !me.hasSize) return null;
    final slot = f.slot;
    final rect = Rect.fromLTWH(
      slot.left + p.x,
      slot.top + p.y,
      slot.width,
      slot.height,
    );
    final placement = widget.stage.phone.rectToWorld(rect, lift: 0.2 + p.z);
    final world = placement.transformed3(
      vm.Vector3(slot.width / 2, slot.height / 2, 0),
    );
    return _camera.value.project(world, me.size);
  }

  ViewSpace? _view() {
    final me = context.findRenderObject();
    if (me is! RenderBox || !me.hasSize) return null;
    return ViewSpace(_camera.value, me.size);
  }

  LayerSpace? _space(String id) {
    if (id == widget.scene.phone.id) return LayerSpace.phone();
    final i = widget.scene.parts.indexWhere((p) => p.id == id);
    final f = _found[i];
    if (i < 0 || f == null) return null;
    return LayerSpace.part(
      phone: widget.stage.phone.node.globalTransform,
      spec: widget.stage.phone.spec,
      slot: f.slot,
    );
  }

  List<DetachCandidate> _candidatesAt(Offset point) {
    final screenBox = _screenLayerKey.currentContext?.findRenderObject();
    final me = context.findRenderObject();
    final root = _screenKey.currentContext;
    if (screenBox is! RenderBox || me is! RenderBox || root is! Element) {
      return const [];
    }
    final inverse = Matrix4.tryInvert(screenBox.getTransformTo(me));
    if (inverse == null) return const [];
    final at = MatrixUtils.transformPoint(inverse, point);
    final size = _device.size;
    if (!(Offset.zero & size).contains(at)) return const [];
    final tracked = WidgetInspectorService.instance.isWidgetCreationTracked();
    final seen = <String, int>{};
    final out = <DetachCandidate>[];
    void visit(Element e) {
      final w = e.widget;
      if (w is StatelessWidget || w is StatefulWidget) {
        final name = w.runtimeType.toString();
        final index = seen[name] ?? 0;
        seen[name] = index + 1;
        if (_appMade(e, tracked)) {
          final r = _rectIn(root, e);
          if (r != null &&
              r.contains(at) &&
              r.width >= 12 &&
              r.height >= 12 &&
              r.width * r.height < size.width * size.height * 0.6) {
            out.add(DetachCandidate(name, index, r, _kindOf(e, r, size)));
          }
        }
      }
      e.debugVisitOnstageChildren(visit);
    }

    root.debugVisitOnstageChildren(visit);
    // Found outermost first; offered innermost first, one per place.
    final offered = <DetachCandidate>[];
    for (final c in out.reversed) {
      if (offered.any((o) => o.type == c.type && o.slot == c.slot)) continue;
      offered.add(c);
    }
    return offered.take(8).toList();
  }

  /// Whether [e]'s widget is one of the app's own: its build is in the
  /// app's code (the widget it builds was made outside Flutter's own
  /// package), when the build tracks where widgets are made; else any
  /// widget but Flutter's common ones.
  static bool _appMade(Element e, bool tracked) {
    final name = e.widget.runtimeType.toString();
    if (!tracked) {
      return !_flutterWidgets.contains(name) &&
          !name.startsWith('Animated') &&
          !name.startsWith('Default') &&
          !name.endsWith('Builder') &&
          !name.endsWith('Scope');
    }
    Element? child;
    e.visitChildElements((c) => child ??= c);
    final c = child;
    return c != null && debugIsLocalCreationLocation(c.widget);
  }

  static const _flutterWidgets = {
    'Container',
    'Text',
    'GestureDetector',
    'Icon',
    'Image',
    'Semantics',
    'Focus',
    'FocusScope',
    'Actions',
    'Shortcuts',
    'MouseRegion',
    'SingleChildScrollView',
    'ListView',
    'GridView',
    'CustomScrollView',
    'Scrollable',
    'SafeArea',
    'Visibility',
    'Hero',
    'Navigator',
    'Overlay',
    'Title',
    'MediaQuery',
    'Directionality',
    'TickerMode',
    'RepaintBoundary',
    'Material',
    'InkWell',
    'Ink',
    'Scaffold',
    'Card',
    'ListTile',
  };

  /// Faint copies of part [i] along its path, every fifth of a second from
  /// its first key to its last (none beside where it is now).
  List<StageLayer> _onionLayers(
    _Found f,
    int i,
    PartLayer part,
    Size box,
    vm.Matrix4 Function(Pose) placeAt,
  ) {
    final route = part.route;
    if (route == null || route.keys.length < 2) return const [];
    final copy = f.onion ??= _copy(
      f.element,
      f.slot,
      i,
      ghost: false,
      onion: true,
    );
    final now = secondsOf(widget.time.value);
    final start = math.max(route.start, part.lift);
    final out = <StageLayer>[];
    for (var t = start; t <= route.end + 1e-9; t += 0.2) {
      if ((t - now).abs() < 0.1) continue;
      final pose = poseAt(part, t);
      out.add(
        StageLayer(
          id: 'onion-$i-${(t * 1000).round()}',
          size: box,
          placement: () => placeAt(pose),
          child: IgnorePointer(
            child: Opacity(
              opacity: 0.2,
              child: TickerMode(enabled: false, child: copy),
            ),
          ),
        ),
      );
    }
    return out;
  }

  // ── Drawing ──────────────────────────────────────────────────────────

  Widget _leaveFor(_Found f, PartState s, int i) {
    final radius = _liftShape(f).radius;
    Widget patch(CustomPainter Function(Color) painter) =>
        ValueListenableBuilder<Color>(
          valueListenable: f.ground,
          builder: (_, c, _) => CustomPaint(painter: painter(c)),
        );
    final size = Size(f.slot.width + 2, f.slot.height + 2);
    final Widget? look = switch (s.leave) {
      LeaveBehind.original => null,
      LeaveBehind.ghost => f.ghost,
      LeaveBehind.gap => SizedBox.fromSize(
        size: size,
        child: _Ground(of: () => f.ground),
      ),
      LeaveBehind.softWell => SizedBox.fromSize(
        size: size,
        child: patch((c) => _WellPainter(c, radius)),
      ),
      LeaveBehind.skeleton => SizedBox.fromSize(
        size: size,
        child: patch((c) => _SkeletonPainter(c, radius)),
      ),
    };
    // The ghost's copy stays built whatever is shown, so switching back to
    // a Ghost finds it live. Whatever it leaves keeps the part's shape: a
    // rounded card's patch has its corners, a row's its card's.
    return Positioned(
      left: f.slot.left - 1,
      top: f.slot.top - 1,
      child: Visibility(
        visible: s.leaving && look != null,
        maintainState: true,
        maintainAnimation: true,
        maintainSize: true,
        child: ClipPath(
          clipper: _PathClipper(_patchPath(f)),
          child: s.leave == LeaveBehind.ghost
              ? f.ghost
              : Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ?look,
                    Offstage(child: f.ghost),
                  ],
                ),
        ),
      ),
    );
  }

  /// [child] with [pose]'s opacity, colour, blur and corners, each only
  /// when it changes something (so an untouched layer draws exactly as the
  /// app does).
  static Widget _looks(Widget child, Pose pose, {Size? clipTo}) {
    var w = child;
    if (pose.radius > 0 && clipTo != null) {
      w = ClipRSuperellipse(
        borderRadius: BorderRadius.circular(pose.radius),
        child: w,
      );
    }
    if (pose.tint.a > 0) {
      w = ColorFiltered(
        colorFilter: ColorFilter.mode(pose.tint, BlendMode.srcATop),
        child: w,
      );
    }
    if (pose.blur > 0) {
      w = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(
          sigmaX: pose.blur,
          sigmaY: pose.blur,
          tileMode: TileMode.decal,
        ),
        child: w,
      );
    }
    if (pose.opacity < 1) w = Opacity(opacity: pose.opacity, child: w);
    return w;
  }

  @override
  Widget build(BuildContext context) {
    final s = _now;
    final phone = widget.stage.phone;
    final parts = widget.scene.parts;
    final ground = widget.scene.ground;
    // The lens: each layer soft by how far it is from the focal plane.
    final lens = _lensNow(s);
    final screenSoft = lens == null
        ? 0.0
        : _defocus(lens, _along(_screenMiddle));

    Widget screen = _mount;
    if (widget.frozen) screen = TickerMode(enabled: false, child: screen);
    final screenChildren = <Widget>[screen];
    // Device clips: recordings of the real app over its screen, under the
    // marks, masked to the screen's corners with it.
    final now = Duration(microseconds: (s.t * 1e6).round());
    for (final a in widget.scene.phone.actions) {
      if (a.kind != ActionKind.clip) continue;
      if (s.t < a.at || s.t > a.at + a.length) continue;
      final frames = _deviceClip(a.text);
      if (frames == null) continue;
      final drawn = ScreenClip(
        frames: frames.dir,
        fps: frames.fps.toDouble(),
        at: Duration(microseconds: (a.at * 1e6).round()),
        until: Duration(microseconds: ((a.at + a.length) * 1e6).round()),
        from: a.from ?? 0,
        speed: a.by > 0 ? a.by : 1,
        fit: a.style == 'frame' ? BoxFit.contain : BoxFit.cover,
      ).drawn(now);
      if (drawn != null) screenChildren.add(drawn);
    }
    final layers = <StageLayer>[];
    // Parts behind the phone's screen (the far side of a carousel).
    final behind = <StageLayer>[];
    _placements.clear();
    for (var i = 0; i < parts.length; i++) {
      final f = _found[i];
      if (f == null || i >= s.parts.length) continue;
      final ps = s.parts[i];
      final up = ps.up;
      final pose = _poseOf(f, ps);
      final box = _box(f.slot);
      screenChildren.add(_leaveFor(f, ps, i));
      // Alone, its shadow is its own, not the screen's: it stays as the
      // screen goes, a wide soft shade close under it, as if the part stood
      // a little over the glass however high it is.
      if (up && ps.alone > 0 && ps.shadow > 0) {
        const room = 160.0;
        layers.add(
          _wideLayer(
            id: 'part-$i-shadow',
            size: _device.size + const Offset(2 * room, 2 * room),
            placement: () => mul([
              phone.screenToWorld(),
              vm.Matrix4.translationValues(-room, -room, 0),
            ]),
            child: CustomPaint(
              painter: _ShadowPainter(
                slot: f.slot.shift(const Offset(room, room)),
                at: vm.Vector3(pose.x, pose.y, pose.z.clamp(30.0, 64.0)),
                light: widget.stage.keyLight,
                darkness: ps.shadow * 1.2 * ps.alone * pose.opacity,
                shape: _liftShape(f),
                spread: 2.4,
              ),
            ),
          ),
        );
      }
      if (up && ps.shadow > 0) {
        screenChildren.add(
          Positioned.fill(
            child: CustomPaint(
              painter: _ShadowPainter(
                slot: f.slot,
                at: pose.position,
                light: widget.stage.keyLight,
                darkness: ps.shadow * pose.opacity,
                shape: _liftShape(f),
              ),
            ),
          ),
        );
      }
      // Turned and sized about the part's own centre, in its points (x
      // right, y down, z into the screen).
      vm.Matrix4 placeAt(Pose pose) => _placeAt(f, pose)();

      // Held in a line, it lies in the words' room for it, coming in with
      // the line's reveal, and glides on to its own place once they go.
      final holder = ps.heldBy == null || ps.held <= 0
          ? null
          : s.texts.where((x) => x.id == ps.heldBy).firstOrNull;
      final slot = holder == null ? null : _heldSlot(holder, parts[i].id);
      var look = pose;
      // Into the mark, it goes as it arrives.
      if (ps.flowing case final fl? when fl.k > 0.8) {
        look = look.fade(1 - smoothStep((fl.k - 0.8) / 0.2));
      }
      // Becoming another, or growing out of one: the shape it is seen
      // through changes from one part's box to the other's.
      final me = (slot: f.slot.size, radius: _liftShape(f).radius);
      final leavingFor = ps.becoming == null || ps.become <= 0 || ps.flip
          ? null
          : _ownPlace(ps.becoming!, s)?.$2;
      final grownFrom = ps.arrivingFrom == null || ps.arriving >= 1 || ps.flip
          ? null
          : _ownPlace(ps.arrivingFrom!, s)?.$2;
      final morphClip = leavingFor != null
          ? _morphClip(me, leavingFor, ps.become, leaving: true)
          : grownFrom != null
          ? _morphClip(me, grownFrom, ps.arriving, leaving: false)
          : null;
      vm.Matrix4 place() {
        var own = placeAt(pose);
        if (ps.flip) {
          // A flip: the first turns over where it is; the other is on its
          // back, laid on its place, and stays there.
          if (ps.becoming != null) {
            own = _turnedAbout(own, me.slot, 90 * math.min(1, ps.become / 0.5));
          }
          final back = ps.arrivingFrom == null
              ? null
              : _ownPlace(ps.arrivingFrom!, s);
          if (back != null && ps.arriving > 0) {
            own = _turnedAbout(
              _onto(back.$1, me.slot, back.$2.slot),
              me.slot,
              -90 * (1 - ((ps.arriving - 0.5) / 0.5).clamp(0.0, 1.0)),
            );
          }
        } else {
          // Becoming another part: onto its place, at its size.
          final into = ps.becoming == null || ps.become <= 0
              ? null
              : _ownPlace(ps.becoming!, s);
          if (into != null) {
            own = _between(
              own,
              _onto(into.$1, me.slot, into.$2.slot),
              ps.become,
            );
          }
          // Become from one part: growing out of that part's place.
          final out = ps.arrivingFrom == null || ps.arriving >= 1
              ? null
              : _ownPlace(ps.arrivingFrom!, s);
          if (out != null) {
            own = _between(
              _onto(out.$1, me.slot, out.$2.slot),
              own,
              ps.arriving,
            );
          }
        }
        // Converging on a hub: from off the frame beyond the hub, into its
        // place in a ring round it, smaller.
        final cv = ps.converging;
        final hub = cv == null ? null : _ownPlace(cv.hub, s);
        if (cv != null && hub != null) {
          final (hm, hf) = hub;
          final ring = convergePlace(
            cv.i,
            cv.count,
            math.max(hf.slot.width, hf.slot.height),
            math.max(me.slot.width, me.slot.height),
          );
          final mid = hf.slot.center(Offset.zero);
          final dir = Offset(ring.x, ring.y);
          final unit = dir / math.max(1, dir.distance);
          vm.Matrix4 at(Offset c) => mul([
            hm,
            vm.Matrix4.translationValues(c.dx, c.dy, 30),
            vm.Matrix4.diagonal3Values(convergeScale, convergeScale, 1),
            vm.Matrix4.translationValues(
              -me.slot.width / 2,
              -me.slot.height / 2,
              0,
            ),
          ]);
          own = _between(
            at(mid + dir + unit * StepIn.away),
            at(mid + dir),
            cv.k,
          );
        }
        // Flowing into the mark (or out of it): onto its place in the
        // frame, shrinking into it.
        final fl = ps.flowing;
        final into = fl == null ? null : _frameRectOf(fl.into);
        if (fl != null && into != null && fl.k > 0) {
          final w = me.slot.width * 0.12;
          own = _between(
            own,
            _onFrame(
              f,
              Rect.fromCenter(
                center: into.center,
                width: w,
                height: w * me.slot.height / math.max(1, me.slot.width),
              ),
              own,
            ),
            fl.k,
          );
        }
        if (slot == null) return own;
        final rise = (1 - slot.progress) * 0.35 * slot.rect.height;
        return _between(
          own,
          _onFrame(f, slot.rect.shift(Offset(0, rise)), own),
          ps.held,
        );
      }

      if (slot != null && slot.progress < 1) {
        look = Pose(
          x: pose.x,
          y: pose.y,
          z: pose.z,
          rotateX: pose.rotateX,
          rotateY: pose.rotateY,
          rotateZ: pose.rotateZ,
          scale: pose.scale,
          opacity: pose.opacity * slot.progress,
          tint: pose.tint,
          blur: pose.blur + (1 - slot.progress) * 6,
          radius: pose.radius,
        );
      }
      if (up && widget.onion == parts[i].id) {
        layers.addAll(_onionLayers(f, i, parts[i], box, placeAt));
      }

      // A light ringing the part: its far half just behind it, its near half
      // just in front, both laid on the part's own place.
      final orbits = [
        for (final a in parts[i].actions)
          if (a.kind == ActionKind.orbit &&
              s.t >= a.at &&
              s.t <= a.at + a.length + 1)
            a,
      ];
      StageLayer? orbitLayer(OrbitHalf half) {
        if (!up || orbits.isEmpty) return null;
        final card = Offset.zero & f.slot.size;
        final reach = orbitReach(card);
        final room = card.inflate(reach);
        final radius = _liftShape(f).radius;
        // The light in the accent, deep enough to read on the ground.
        final ground = widget.scene.ground?.colours;
        final glow = readableOn(
          widget.kit.palette?.accent ?? const Color(0xFFFF6B00),
          ground == null || ground.isEmpty
              ? const Color(0xFFEDEFF3)
              : Color.lerp(ground.first, ground.last, 0.5)!,
        );
        return StageLayer(
          id: 'part-$i-orbit-${half.name}',
          size: room.size,
          placement: () => mul([
            place(),
            vm.Matrix4.translationValues(
              -reach,
              -reach,
              half == OrbitHalf.back ? 18 : -18,
            ),
          ]),
          child: Opacity(
            opacity: look.opacity.clamp(0.0, 1.0),
            child: CustomPaint(
              painter: _OrbitPainter(
                card.shift(Offset(reach, reach)),
                radius,
                [for (final a in orbits) (s.t - a.at, a.length)],
                glow,
                half,
              ),
            ),
          ),
        );
      }

      // Its copies, behind it: each a live copy of its own, scattered.
      for (var k = 0; k < ps.copies.length; k++) {
        final c = ps.copies[k];
        if (c.opacity <= 0) continue;
        while (f.copies.length <= k) {
          f.copies.add(_copy(f.element, f.slot, i, ghost: false, onion: true));
        }
        final at = pose.moved(c.x, c.y, c.z, c.turn);
        final scaled = Pose(
          x: at.x,
          y: at.y,
          z: at.z,
          rotateX: at.rotateX,
          rotateY: at.rotateY,
          rotateZ: at.rotateZ,
          scale: at.scale * c.scale,
          opacity: c.opacity,
          tint: at.tint,
          blur: at.blur,
          radius: at.radius,
        );
        layers.add(
          StageLayer(
            id: 'part-$i-copy-$k',
            size: box,
            placement: () => placeAt(scaled),
            child: _looks(f.copies[k], scaled, clipTo: f.slot.size),
          ),
        );
      }
      final back = orbitLayer(OrbitHalf.back);
      if (back != null) layers.add(back);

      Widget card = KeyedSubtree(key: f.cardKey, child: f.card);
      if (widget.frozen) card = TickerMode(enabled: false, child: card);
      _placements[parts[i].id] = place;
      // A part on the far side of a carousel's ring passes under the screen.
      (ps.ring != null && ps.ring!.z * ps.ring!.weight < -1 ? behind : layers)
          .add(
            StageLayer(
              id: 'part-$i',
              size: box,
              placement: place,
              child: Visibility(
                visible: up,
                maintainState: true,
                maintainAnimation: true,
                child: _soft(
                  lens == null
                      ? 0
                      : _inLayer(
                          _defocus(lens, _along(_partMiddle(i, f, s))),
                          _partMiddle(i, f, s),
                          look.scale,
                        ),
                  morphClip == null
                      ? _looks(card, look, clipTo: f.slot.size)
                      : ClipRRect(
                          clipper: _RRectClipper(morphClip),
                          child: _looks(card, look, clipTo: f.slot.size),
                        ),
                ),
              ),
            ),
          );
      final front = orbitLayer(OrbitHalf.front);
      if (front != null) layers.add(front);
      // Carried by the pointer (a hand-off as drag): a hand on it, open as
      // it comes, closed while it carries, open again as it lets go.
      final carry = parts[i].becomes;
      if (up &&
          carry != null &&
          carry.style == BecomeStyle.drag &&
          s.t >= carry.at - 0.4 &&
          s.t <= carry.at + carry.length + 0.4) {
        const room = 40.0;
        final grab = s.t >= carry.at && s.t <= carry.at + carry.length;
        final shows = s.t < carry.at
            ? smoothStep((s.t - (carry.at - 0.4)) / 0.3)
            : s.t > carry.at + carry.length
            ? 1 - smoothStep((s.t - carry.at - carry.length) / 0.3)
            : 1.0;
        layers.add(
          StageLayer(
            id: 'part-$i-hand',
            size: const Size(2 * room, 2 * room),
            placement: () => mul([
              place(),
              vm.Matrix4.translationValues(
                f.slot.width / 2 - room,
                f.slot.height / 2 - room,
                -10,
              ),
            ]),
            child: CustomPaint(
              painter: _HandPainter(
                grab ? CursorShape.grab : CursorShape.open,
                shows,
              ),
            ),
          ),
        );
      }
      // A label on it, laid on its own place a touch toward the eye, so it
      // moves with the part.
      final label = ps.label;
      if (up && label != null) {
        const room = 140.0;
        layers.add(
          _wideLayer(
            id: 'part-$i-label',
            size: f.slot.size + const Offset(2 * room, 2 * room),
            placement: () =>
                mul([place(), vm.Matrix4.translationValues(-room, -room, -6)]),
            child: Opacity(
              opacity: look.opacity.clamp(0.0, 1.0),
              child: CustomPaint(
                painter: PartLabelPainter(
                  (Offset.zero & f.slot.size).shift(const Offset(room, room)),
                  label.label.text,
                  label.label.place,
                  label.age,
                  ink: widget.kit.palette?.ink ?? const Color(0xFF17181A),
                ),
              ),
            ),
          ),
        );
      }
    }
    // Where a finger touches, over the app's screen and under the camera.
    final marks = _marks();
    if (marks.isNotEmpty) {
      screenChildren.add(
        Positioned.fill(
          key: const ValueKey('touch-marks'),
          child: IgnorePointer(
            child: CustomPaint(
              painter: TouchMarkPainter(
                marks,
                widget.scene.phone.touchColour ?? touchInk,
              ),
            ),
          ),
        ),
      );
    }
    // What the pointing actions draw, and the pointer.
    final points = _pointMarks();
    final palette = widget.kit.palette;
    if (points.isNotEmpty) {
      screenChildren.add(
        Positioned.fill(
          key: const ValueKey('point-marks'),
          child: IgnorePointer(
            child: CustomPaint(
              painter: ActionMarksPainter(
                points,
                MarkColours(
                  accent: palette?.accent ?? const Color(0xFFFF6B00),
                  onAccent: palette?.onAccent ?? const Color(0xFFFFFFFF),
                  ink: widget.kit.palette?.ink ?? const Color(0xFF17181A),
                ),
              ),
            ),
          ),
        ),
      );
    }
    // A celebration: on a layer of its own over the screen's plane, so it
    // spills past the phone.
    for (final b in points) {
      if (b.clip.kind != ActionKind.burst) continue;
      const room = 520.0;
      final colours = [
        palette?.accent ?? const Color(0xFFFF6B00),
        palette?.ink ?? const Color(0xFF17181A),
        const Color(0xFFFFFFFF),
        HSLColor.fromColor(palette?.accent ?? const Color(0xFFFF6B00))
            .withHue(
              (HSLColor.fromColor(
                        palette?.accent ?? const Color(0xFFFF6B00),
                      ).hue +
                      150) %
                  360,
            )
            .toColor(),
      ];
      layers.add(
        _wideLayer(
          id: 'burst-${b.clip.at}',
          size: _device.size + const Offset(2 * room, 2 * room),
          placement: () => mul([
            phone.screenToWorld(lift: 3),
            vm.Matrix4.translationValues(-room, -room, 0),
          ]),
          child: CustomPaint(
            painter: BurstPainter(
              b.rect.center + const Offset(room, room),
              b.age,
              b.clip.length,
              colours,
              seed: (b.clip.at * 1000).round(),
            ),
          ),
        ),
      );
    }
    if (widget.scene.phone.touches == TouchStyle.cursor) {
      final screenSize = _screenBox?.size;
      final pointer = screenSize == null
          ? null
          : cursorAt(_cursorStops(), s.t, screenSize, dragOffset);
      if (pointer != null) {
        screenChildren.add(
          Positioned.fill(
            key: const ValueKey('cursor'),
            child: IgnorePointer(
              child: CustomPaint(
                painter: _CursorPainter(
                  pointer,
                  label: widget.scene.phone.touchLabel,
                  labelColour: readableOn(
                    palette?.accent ?? const Color(0xFFFF6B00),
                    const Color(0xFFFFFFFF),
                  ),
                ),
              ),
            ),
          ),
        );
      }
    }
    // What the rest of the screen does while parts are lifted covers what
    // they leave too: a patch read off the screen as it was must dim (or
    // blur) with the screen round it, or it shows as a bright box.
    Widget surface = Stack(clipBehavior: Clip.none, children: screenChildren);
    if (s.focusAmount > 0) {
      surface = switch (s.focus) {
        ScreenFocus.blur => ImageFiltered(
          imageFilter: ui.ImageFilter.blur(
            sigmaX: 6 * s.focusAmount,
            sigmaY: 6 * s.focusAmount,
            tileMode: TileMode.clamp,
          ),
          child: surface,
        ),
        ScreenFocus.dim => Stack(
          children: [
            surface,
            Positioned.fill(
              child: ColoredBox(
                color: Color.fromRGBO(10, 12, 18, 0.38 * s.focusAmount),
              ),
            ),
          ],
        ),
        ScreenFocus.unchanged => surface,
      };
    }
    // The screen turning into its wireframe: it fades onto a dark
    // blueprint, and its own shapes are drawn over it in glowing lines.
    if (s.wire > 0) {
      surface = Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(color: _blueprint.withValues(alpha: s.wire)),
          ),
          Opacity(opacity: (1 - s.wire).clamp(0.0, 1.0), child: surface),
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: WirePainter(
                  _wireShapes(),
                  s.wire,
                  readableOn(
                    widget.kit.palette?.accent ?? const Color(0xFFFF6B00),
                    _blueprint,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }
    final clip = _screenClip(s);
    if (s.phoneVisible) {
      layers.insert(
        0,
        StageLayer(
          id: 'screen',
          size: _device.size,
          placement: phone.screenToWorld,
          clip: clip,
          // Faded right out (a part alone), it still paints where nothing
          // shows, so the colour under a part can be read off it.
          child: KeyedSubtree(
            key: _screenLayerKey,
            child: _soft(
              _inLayer(screenSoft, _screenMiddle, 1),
              s.phone.opacity > 0
                  ? _looks(surface, s.phone)
                  : PaintHidden(child: surface),
            ),
          ),
        ),
      );
    } else {
      // Hidden, the screen still runs (the app keeps its state), unseen.
      layers.insert(
        0,
        StageLayer(
          id: 'screen',
          size: _device.size,
          placement: phone.screenToWorld,
          clip: _clip,
          child: Offstage(child: Stack(children: screenChildren)),
        ),
      );
    }
    layers.insertAll(0, behind);
    // A wipe's lit edge, over the line between the two screens.
    final wipe = s.wiped;
    if (s.phoneVisible && wipe.amount > 0 && wipe.amount < 1) {
      final x =
          _device.size.width * (wipe.fromRight ? 1 - wipe.amount : wipe.amount);
      layers.add(
        StageLayer(
          id: 'wipe-edge',
          size: _device.size,
          placement: () => phone.screenToWorld(lift: 1),
          child: CustomPaint(painter: _WipeEdge(x)),
        ),
      );
    }
    // With no body round it, the screen stands on a soft shadow of its own.
    // (Gone once the screen fills the frame.)
    final bare =
        (1 - s.body) *
        s.phone.opacity *
        (s.screenFit == ScreenFit.fill ? 1 - s.screenIn : 1);
    if (s.phoneVisible && bare > 0) {
      const room = 120.0;
      layers.insert(
        0,
        _wideLayer(
          id: 'screen-shadow',
          size: _device.size + const Offset(2 * room, 2 * room),
          placement: () => mul([
            phone.screenToWorld(lift: 0),
            vm.Matrix4.translationValues(-room, -room, 0),
          ]),
          child: CustomPaint(
            painter: _BareScreenShadow(
              clip.shift(const Offset(room, room)),
              bare,
            ),
          ),
        ),
      );
    }

    final showWords = widget.shows(ExportLayer.text);
    Widget words(TextState t, Offset centre) => TextOnFrame(
      key: ValueKey(t.id),
      state: t,
      centre: centre,
      width: widget.frame.width - 48,
      textKey: _textKeys.putIfAbsent(t.id, GlobalKey.new),
      type: widget.kit.type,
      zoom: widget.zoom,
      accent: widget.kit.palette?.accent,
      onAccent: widget.kit.palette?.onAccent,
      logos: widget.kit.logos,
      logoSizes: widget.kit.logoSizes,
      icons: widget.kit.icons,
      fromRect: t.appearFrom == null ? null : _frameRectOf(t.appearFrom!),
      dockRect: t.dock == null ? null : _frameRectOf(t.dock!.target),
      held: _heldIn(t),
      defocus: _defocus(lens, _wordsDepth(t)),
    );
    final Widget? groundView =
        widget.transparent ||
            !widget.ground ||
            !widget.shows(ExportLayer.ground) ||
            ground == null ||
            ground.isNone
        ? null
        : BackdropView(ground, seconds: s.t);
    // Words set behind stand over the ground, under the phone. (Built the
    // same way whenever the scene has any, so the stage's own layers keep
    // their places as the words come and go.)
    final Widget? backdrop = !showWords || !s.texts.any((t) => t.behind)
        ? groundView
        : LayoutBuilder(
            builder: (context, c) => Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.hardEdge,
              children: [
                ?groundView,
                for (final t in s.texts)
                  if (t.visible && t.behind)
                    words(t, c.biggest.center(Offset.zero)),
              ],
            ),
          );
    final stage = Stage3D(
      stage: widget.stage,
      camera: _camera,
      layers: layers,
      pixelRatio: widget.pixelRatio,
      clock: widget.onClock ? _clockClock : null,
      onTick: widget.onClock ? (_, dt) => widget.stage.scene.update(dt) : null,
      hideScene: !widget.shows(ExportLayer.phone),
      // A phone fading (its opacity, a `rise in`) fades its body with its
      // screen: a solid body round a faint screen reads as a black slab.
      sceneOpacity: s.phoneVisible ? s.body * s.phone.opacity : 1,
      sceneBlur: screenSoft,
      // The 3D scene holds the phone alone: hidden, there is nothing to
      // render, and a frame-sized view of nothing still costs the GPU a
      // whole frame (three hidden phones made a scene three times slower).
      drawScene: widget.drawPhone && s.phoneVisible,
      hideLive: !widget.shows(ExportLayer.app),
      background: backdrop,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        // Read by a held part's placement, as the stage lays out below.
        _viewport = size;
        if (s.texts.isEmpty || !showWords) return stage;
        final callouts = _callouts(s);
        final ribbons = _ribbons(s);
        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.hardEdge,
          children: [
            stage,
            // Ribbons weave behind the words.
            if (ribbons.isNotEmpty)
              Positioned.fill(
                child: IgnorePointer(child: RibbonLines(ribbons)),
              ),
            for (final t in s.texts)
              if (t.visible && !t.behind) words(t, size.center(Offset.zero)),
            if (callouts.isNotEmpty)
              Positioned.fill(
                child: IgnorePointer(child: CalloutLines(callouts)),
              ),
          ],
        );
      },
    );
  }
}

/// What a scene or a film stands on: a flat colour, a gradient top to
/// bottom, or a picture (a path from the app's folder) filling the frame.
class BackdropView extends StatelessWidget {
  /// [ground], drawn to fill its box, at [seconds] on its clock (a moving
  /// ground's time).
  const BackdropView(this.ground, {super.key, this.seconds = 0});

  /// The ground.
  final Backdrop ground;

  /// Its clock, in seconds: the film's for a film's ground, the scene's for
  /// a scene's.
  final double seconds;

  @override
  Widget build(BuildContext context) {
    final c = ground.colours;
    final image = ground.image;
    final move = ground.move;
    if (move != null && c.isNotEmpty && image == null) {
      return CustomPaint(
        painter: MovingGroundPainter(ground, move, seconds),
        child: const SizedBox.expand(),
      );
    }
    Widget? colour;
    if (c.isNotEmpty) {
      colour = DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: c.length == 1 ? [c[0], c[0]] : c,
          ),
        ),
      );
    }
    if (image == null) return colour ?? const SizedBox.expand();
    return Stack(
      fit: StackFit.expand,
      children: [
        ?colour,
        Image.file(
          File(image),
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => const SizedBox.expand(),
        ),
      ],
    );
  }
}

/// Paints a moving ground at a moment: its gradient, then its pattern
/// (ground.dart's painter, the one the JSON reels' grounds use), a pulse on
/// the beat, and grain. Everything is a function of [seconds].
class MovingGroundPainter extends CustomPainter {
  /// [ground] moving by [move] at [seconds].
  MovingGroundPainter(this.ground, this.move, this.seconds);

  /// The ground: its gradient.
  final Backdrop ground;

  /// How it moves.
  final GroundMove move;

  /// The moment.
  final double seconds;

  @override
  void paint(Canvas canvas, Size size) {
    final c = ground.colours;
    final top = c.first, bottom = c.length > 1 ? c[1] : c.first;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, [
          top,
          bottom,
        ]),
    );
    final mid = Color.lerp(top, bottom, 0.5)!;
    final light = mid.computeLuminance() > 0.35;
    // What moves: the colours given, else ones drawn from the gradient (a
    // lighter and a deeper shade of it, and its middle), so a ground of two
    // colours still moves in its own tones.
    final moving = move.colours.isNotEmpty
        ? move.colours
        : [
            Color.lerp(top, const Color(0xFFFFFFFF), light ? 0.6 : 0.25)!,
            Color.lerp(bottom, light ? const Color(0xFF000000) : top, 0.25)!,
            mid,
          ];
    final motion = GroundMotion(
      pattern: move.pattern,
      colours: moving,
      speed: move.speed,
      seed: move.seed,
      bpm: move.beat,
      light: light,
      grain: move.grain,
      // A bloom's one change, on the ground's own clock (not its speed's).
      change: switch (move.at) {
        null => 0,
        final at => smoothStep(
          ((seconds - at) / (move.length ?? 0.9)).clamp(0.0, 1.0),
        ),
      },
    );
    paintGround(canvas, size, seconds * move.speed, motion, top, bottom);
    final bpm = move.beat;
    if (bpm != null && bpm > 0) {
      final pulse = math.pow(
        math.max(0, math.cos(2 * math.pi * seconds * bpm / 60)),
        8,
      );
      canvas.drawRect(
        rect,
        Paint()..color = moving.first.withValues(alpha: 0.12 * pulse),
      );
    }
    // A still dither always, against banding; film grain when asked for.
    paintGrain(canvas, size, 0, 0.012);
    if (move.grain > 0) {
      paintGrain(canvas, size, seconds + 1, move.grain * 0.06);
    }
  }

  @override
  bool shouldRepaint(MovingGroundPainter old) =>
      old.seconds != seconds || old.ground != ground || old.move != move;
}

/// Words over the frame, placed from its centre, turned and sized about
/// their own centre, with a touch of perspective for depth.
class TextOnFrame extends StatelessWidget {
  /// Words placed by [state] from [centre], [width] wide at most, keyed
  /// [textKey] (to find where they are drawn).
  const TextOnFrame({
    super.key,
    required this.state,
    required this.centre,
    required this.width,
    required this.textKey,
    this.type,
    this.zoom = 1,
    this.accent,
    this.onAccent,
    this.held = const {},
    this.defocus = 0,
    this.logos = const {},
    this.logoSizes = const {},
    this.icons = const {},
    this.fromRect,
    this.dockRect,
  });

  /// For a logo that grows out of another layer (`appear from`): where
  /// that layer is drawn, in the same points as [centre]; null for none.
  final Rect? fromRect;

  /// For a logo docking into a part (`dock into`): where that part is
  /// drawn, in the same points as [centre]; null for none.
  final Rect? dockRect;

  /// The kit's icons, by name: what an `icon` draws.
  final Map<String, Widget Function(Color color)> icons;

  /// The kit's logos, by name, and their boxes: what a `logo` draws.
  final Map<String, Widget Function(Duration t, Color color)> logos;

  /// The logos' boxes, by name.
  final Map<String, Size> logoSizes;

  /// The room each part the line holds takes in it, by id.
  final Map<String, Size> held;

  /// How out of focus the lens has them: a blur's sigma in the frame's
  /// points.
  final double defocus;

  /// The style [state]'s words are set in, in the app's [type].
  static TextStyle styleOf(ReelType? type, TextState state) =>
      (type ?? ReelType.bundled)
          .face(state.font)
          .style(size: state.size, weight: state.weight, color: state.color);

  /// The kit's accent, for words in {braces} that set none of their own.
  final Color? accent;

  /// [accent] as the words draw it: deepened (or lifted) until it reads
  /// where they sit, judged from their own ink (dark words are set on a
  /// light ground), as a mark's is. A pale brand accent (a butter yellow)
  /// on a light studio ground was unreadable at full strength. Words that
  /// name their own `accent` keep it as written, and so does a box behind
  /// accent words (`emphasis box`): it is the brand's colour as a fill, and
  /// the words on it take the page's colour.
  Color get readableAccent {
    final kit = accent ?? const Color(0xFFFF6B00);
    if (state.words.emphasis == WordEmphasis.box) return kit;
    return readableOn(
      kit,
      state.color.computeLuminance() < 0.4
          ? const Color(0xFFF2F2F4)
          : const Color(0xFF17181A),
    );
  }

  /// The colour accent words take on a box (the page's).
  final Color? onAccent;

  /// How much the whole picture is enlarged about [centre] (a
  /// zoom-through): the words are moved out and sized by as much.
  final double zoom;

  /// The words now.
  final TextState state;

  /// The app's type, whose faces the words are set in (BlaqReel's bundled
  /// one when null).
  final ReelType? type;

  /// The frame's centre, in the box's points.
  final Offset centre;

  /// How wide the words may run.
  final double width;

  /// Keys the drawn words.
  final GlobalKey textKey;

  /// The kit's logo [name], [TextState.size] points tall in the words'
  /// colour, arriving as [TextState.appear] says.
  Widget _logo(String name) {
    final make = logos[name];
    final box = logoSizes[name] ?? const Size(1, 1);
    if (make == null) return const SizedBox.shrink();
    final h = state.size;
    final w = h * box.width / math.max(1e-6, box.height);
    final t = Duration(microseconds: (state.t * 1e6).round());
    Widget mark(Color c) => SizedBox(
      width: w,
      height: h,
      child: FittedBox(
        child: SizedBox.fromSize(size: box, child: make(t, c)),
      ),
    );
    final appear = state.appear;
    final length = appear.length;
    final p = length <= 0
        ? 1.0
        : ((state.t - state.appearAt) / length).clamp(0.0, 1.0);
    final glow = accent ?? const Color(0xFFFF6B00);
    switch (appear) {
      case LogoAppear.none || LogoAppear.from:
        // Growing out of another layer is a move of the whole logo (see
        // build).
        return mark(state.color);
      case LogoAppear.bloom:
        // A soft light opens behind it, flares and settles; the mark comes
        // in as it does.
        final open = easeOutCubic(p);
        final flare = math.sin(math.pi * math.min(1.0, p * 1.4));
        return Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Positioned(
              left: w / 2 - h * 2,
              top: h / 2 - h * 2,
              width: h * 4,
              height: h * 4,
              child: CustomPaint(
                painter: _Bloom(glow, open, 0.25 + 0.6 * flare),
              ),
            ),
            Opacity(
              opacity: (p / 0.45).clamp(0.0, 1.0),
              child: Transform.scale(
                scale: 0.9 + 0.1 * open,
                child: mark(state.color),
              ),
            ),
          ],
        );
      case LogoAppear.echo:
        // Copies of it spread outward behind it and fade, like ripples.
        return Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            for (var k = 3; k >= 1; k--)
              () {
                final q = (p * 1.3 - k * 0.1).clamp(0.0, 1.0);
                return Opacity(
                  opacity: 0.4 * (1 - q) * (q > 0 ? 1 : 0),
                  child: Transform.scale(
                    scale: 1 + 0.9 * easeOutCubic(q) * k / 3,
                    child: mark(glow),
                  ),
                );
              }(),
            Transform.scale(
              scale: 0.85 + 0.15 * easeOutBack(math.min(1.0, p * 1.6), 1.2),
              child: Opacity(
                opacity: (p / 0.25).clamp(0.0, 1.0),
                child: mark(state.color),
              ),
            ),
          ],
        );
      case LogoAppear.pieces:
        // Its quarters fly in from the frame's edges, far too big, and
        // close together into the mark.
        final e = easeOutCubic(p);
        return SizedBox(
          width: w,
          height: h,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (final (dx, dy) in const [(-1, -1), (1, -1), (-1, 1), (1, 1)])
                Positioned.fill(
                  child: Transform(
                    alignment: Alignment(dx * 0.5, dy * 0.5),
                    transform: Matrix4.identity()
                      ..translateByDouble(
                        dx * (1 - e) * 520,
                        dy * (1 - e) * 820,
                        0,
                        1,
                      )
                      ..scaleByDouble(
                        1 + 2.4 * (1 - e),
                        1 + 2.4 * (1 - e),
                        1,
                        1,
                      ),
                    child: ClipRect(
                      clipper: _Quarter(dx, dy),
                      child: mark(state.color),
                    ),
                  ),
                ),
            ],
          ),
        );
    }
  }

  /// [logo] moved as growing out of [fromRect] or docking into [dockRect]
  /// has it now: from (or to) that rect's middle, at its height.
  Widget _moved(Widget logo) {
    final box = logoSizes[state.logo] ?? const Size(1, 1);
    final h = state.size, w = h * box.width / math.max(1e-6, box.height);
    final own = Offset(
      centre.dx + state.pose.x * zoom,
      centre.dy + state.pose.y * zoom,
    );
    double k = 1, opacity = 1;
    Rect? other;
    final from = fromRect;
    final dock = state.dock;
    if (state.appear == LogoAppear.from && from != null) {
      k = smoothStep(
        ((state.t - state.appearAt) / LogoAppear.from.length).clamp(0.0, 1.0),
      );
      other = from;
      opacity = (k / 0.35).clamp(0.0, 1.0);
      k = 1 - k;
    } else if (dock != null && dockRect != null) {
      k = dock.movedAt(state.t);
      other = dockRect;
      opacity = 1 - smoothStep(((k - 0.82) / 0.18).clamp(0.0, 1.0));
    } else {
      return logo;
    }
    if (other == null || k <= 0) return logo;
    // At the other's middle, its height (or its width, if that is less).
    final s = math.min(other.height / h, other.width / math.max(1, w));
    final scale = 1 + (s - 1) * k;
    final d = (other.center - own) * k;
    return Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: Transform(
        alignment: Alignment.center,
        transform: Matrix4.translationValues(d.dx, d.dy, 0)
          ..scaleByDouble(scale, scale, 1, 1),
        child: logo,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = state.pose;
    final m = Matrix4.identity()
      ..setEntry(3, 2, 0.0012)
      ..translateByDouble(0, 0, -p.z, 1)
      ..rotateZ(radians(p.rotateZ))
      ..rotateY(radians(p.rotateY))
      ..rotateX(radians(p.rotateX))
      ..scaleByDouble(p.scale * zoom, p.scale * zoom, p.scale, 1);
    final logo = state.logo;
    final Widget text;
    if (state.figure != null) {
      text = KeyedSubtree(
        key: textKey,
        child: FigureOnFrame(
          state: state,
          accent: state.words.accent.isNotEmpty
              ? Color(state.words.accent.first)
              : readableAccent,
          style: styleOf(type, state),
          width: width,
          icons: icons,
        ),
      );
    } else if (logo != null) {
      text = KeyedSubtree(key: textKey, child: _moved(_logo(logo)));
    } else {
      // A stretch writes its letter more times as it goes; a count on the
      // words writes its figure as it counts, in figures of one width so
      // the line holds still.
      final stretched = stretchWords(
        state.text,
        state.words,
        state.from,
        state.t,
      );
      final count = state.count;
      var style = styleOf(type, state);
      if (count != null) {
        style = style.copyWith(
          fontFeatures: [
            ...?style.fontFeatures,
            const FontFeature.tabularFigures(),
          ],
        );
      }
      String counted(String raw) => count == null || raw.isEmpty
          ? raw
          : countedWords(raw, count, state.t);
      text = KineticText(
        key: textKey,
        raw: counted(stretched.now),
        next: counted(stretched.next),
        toNext: stretched.toNext,
        look: state.words,
        t: state.t,
        from: state.from,
        accent: [readableAccent],
        onAccent: onAccent ?? const Color(0xFFFFFFFF),
        style: style,
        held: held,
      );
    }
    return Positioned(
      left: centre.dx + p.x * zoom - width / 2,
      top: centre.dy + p.y * zoom,
      width: width,
      child: FractionalTranslation(
        translation: const Offset(0, -0.5),
        child: IgnorePointer(
          child: FlatTransform(
            alignment: Alignment.center,
            transform: m,
            child: _ShotStageState._looks(
              Center(child: text),
              defocus <= 0
                  ? p
                  : Pose(
                      x: p.x,
                      y: p.y,
                      z: p.z,
                      rotateX: p.rotateX,
                      rotateY: p.rotateY,
                      rotateZ: p.rotateZ,
                      scale: p.scale,
                      opacity: p.opacity,
                      tint: p.tint,
                      blur: p.blur + defocus / math.max(0.05, p.scale * zoom),
                      radius: p.radius,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The words of [texts] drawn now (by [TextOnFrame]s keyed in [keys]),
/// each with the quad of every line of them in the window's points; words
/// hidden or faded out are left out.
List<({String id, String text, List<List<Offset>> lines})> wordsOnFrame(
  List<TextState> texts,
  Map<String, GlobalKey> keys,
) {
  final out = <({String id, String text, List<List<Offset>> lines})>[];
  for (final t in texts) {
    if (!t.visible || t.pose.opacity < 0.05) continue;
    final box = keys[t.id]?.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) continue;
    final m = box.getTransformTo(null);
    List<Offset> quad(Rect r) => [
      for (final p in [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft])
        MatrixUtils.transformPoint(m, p),
    ];
    final List<List<Offset>> lines;
    if (box is RenderKineticText) {
      lines = [for (final r in box.lineBoxes()) quad(r)];
    } else if (box is RenderParagraph) {
      final text = box.text.toPlainText();
      // The boxes come a run at a time: one box a line, round them all.
      final rows = <double, Rect>{};
      for (final b in box.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: text.length),
      )) {
        if (b.right <= b.left || b.bottom <= b.top) continue;
        final r = b.toRect();
        rows.update(
          b.top.roundToDouble(),
          r.expandToInclude,
          ifAbsent: () => r,
        );
      }
      lines = [for (final r in rows.values) quad(r)];
    } else {
      continue;
    }
    if (lines.isNotEmpty) out.add((id: t.id, text: t.text, lines: lines));
  }
  return out;
}

/// The patch under a ghost: the colour its part sat on, once read.
class _Ground extends StatelessWidget {
  const _Ground({required this.of});

  final ValueNotifier<Color>? Function() of;

  @override
  Widget build(BuildContext context) {
    final ground = of();
    if (ground == null) return const SizedBox.shrink();
    return ValueListenableBuilder<Color>(
      valueListenable: ground,
      builder: (_, color, _) => ColoredBox(color: color),
    );
  }
}

/// An empty slot pressed into the screen: the ground, with a soft shadow
/// inside its top edge and a faint light along its foot.
class _WellPainter extends CustomPainter {
  _WellPainter(this.ground, this.radius);

  final Color ground;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = ground);
    final well = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(radius),
    ).getOuterPath((Offset.zero & size).deflate(3));
    canvas.save();
    canvas.clipPath(well);
    canvas.drawColor(
      Color.lerp(ground, const Color(0xFF000000), 0.035)!,
      BlendMode.srcOver,
    );
    final ring = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect((Offset.zero & size).inflate(24))
      ..addPath(well.shift(const Offset(0, 3)), Offset.zero);
    canvas.drawPath(
      ring,
      Paint()
        ..color = const Color(0x2A101420)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WellPainter old) =>
      old.ground != ground || old.radius != radius;
}

/// Grey placeholder shapes over the ground, like the app's loading state:
/// a tile and a few bars, laid out from the slot's own shape.
class _SkeletonPainter extends CustomPainter {
  _SkeletonPainter(this.ground, this.radius);

  final Color ground;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = ground);
    final card = (Offset.zero & size).deflate(1);
    final shade = Color.lerp(ground, const Color(0xFF8A8F9C), 0.22)!;
    final bar = Color.lerp(ground, const Color(0xFF8A8F9C), 0.38)!;
    canvas.drawPath(
      RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(radius),
      ).getOuterPath(card),
      Paint()..color = shade,
    );
    final pad = math.min(18.0, size.shortestSide * 0.16);
    final lines = (size.height / 34).floor().clamp(1, 4);
    final h = math.min(12.0, (size.height - pad * 2) / (lines * 2));
    final paint = Paint()..color = bar;
    for (var i = 0; i < lines; i++) {
      final w =
          (size.width - pad * 2) *
          (i == lines - 1 && lines > 1 ? 0.55 : 0.85 - 0.12 * i);
      final y = pad + i * h * 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(pad, y, w, h),
          Radius.circular(h / 2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_SkeletonPainter old) =>
      old.ground != ground || old.radius != radius;
}

/// A part's shadow on the screen: the part's outline cast along the key
/// light onto the glass from its height, softer and lighter the higher it
/// is. In screen points.
class _ShadowPainter extends CustomPainter {
  _ShadowPainter({
    required this.slot,
    required this.at,
    required this.light,
    required this.darkness,
    required this.shape,
    this.spread = 1,
  });

  final Rect slot;

  /// How much softer than a part over the glass: a part alone stands on a
  /// wide, soft shade.
  final double spread;
  final vm.Vector3 at;
  final vm.Vector3 light;
  final double darkness;
  final PartShape shape;

  @override
  void paint(Canvas canvas, Size size) {
    final h = at.z;
    if (h <= 0.5) return;
    // The light travels +z into the glass; world y is up, screen y down.
    final k = h / light.z;
    final dx = at.x + light.x * k, dy = at.y - light.y * k;
    final grow = h * 0.04;
    final rect = slot.shift(Offset(dx, dy)).inflate(grow);
    final rise = (h / 40).clamp(0.0, 1.0);
    final alpha = darkness * rise * (1 - 0.45 * (h / 320).clamp(0.0, 1.0));
    final sigma = (4 + h * 0.07) * spread;
    canvas.drawPath(
      shape.grown(grow).pathIn(rect),
      Paint()
        ..color = Color.fromRGBO(16, 20, 32, alpha)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
    );
  }

  @override
  bool shouldRepaint(_ShadowPainter old) =>
      old.slot != slot ||
      old.at != at ||
      old.darkness != darkness ||
      old.shape != shape ||
      old.spread != spread;
}

/// One half of the orbits ringing a part: each given by its age and its
/// clip's length.
class _OrbitPainter extends CustomPainter {
  _OrbitPainter(this.card, this.radius, this.clips, this.glow, this.half);

  final Rect card;
  final double radius;
  final List<(double, double)> clips;
  final Color glow;
  final OrbitHalf half;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (age, length) in clips) {
      paintOrbit(canvas, card, radius, age, length, glow, half);
    }
  }

  @override
  bool shouldRepaint(_OrbitPainter old) => true;
}

/// The lit edge of a screen wiping in, at [x] across it.
class _WipeEdge extends CustomPainter {
  _WipeEdge(this.x);

  final double x;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Rect.fromLTWH(x - 1.5, 0, 3, size.height);
    // A soft shade either side so the white edge reads on a light screen.
    canvas
      ..drawRect(
        line.inflate(4),
        Paint()
          ..color = const Color(0x38000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
      )
      ..drawRect(line, Paint()..color = const Color(0xF2FFFFFF));
  }

  @override
  bool shouldRepaint(_WipeEdge old) => old.x != x;
}

/// A soft bloom of light [open] of the way open, at [strength].
class _Bloom extends CustomPainter {
  _Bloom(this.colour, this.open, this.strength);

  final Color colour;
  final double open, strength;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 * (0.2 + 0.8 * open);
    if (r <= 0) return;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          c,
          r,
          [
            Color.lerp(
              colour,
              const Color(0xFFFFFFFF),
              0.5,
            )!.withValues(alpha: strength),
            colour.withValues(alpha: strength * 0.35),
            colour.withValues(alpha: 0),
          ],
          [0, 0.45, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(_Bloom old) =>
      old.open != open || old.strength != strength || old.colour != colour;
}

/// One quarter of a box: left or right ([dx] -1 or 1), top or bottom.
class _Quarter extends CustomClipper<Rect> {
  _Quarter(this.dx, this.dy);

  final int dx, dy;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(
    dx < 0 ? 0 : size.width / 2,
    dy < 0 ? 0 : size.height / 2,
    size.width / 2,
    size.height / 2,
  );

  @override
  bool shouldReclip(_Quarter old) => old.dx != dx || old.dy != dy;
}

/// The soft shadow a screen with no phone round it stands on: a wide, faint
/// shade under the whole screen and a closer, darker one at its foot.
class _BareScreenShadow extends CustomPainter {
  _BareScreenShadow(this.outline, this.amount);

  final Path outline;
  final double amount;

  @override
  void paint(Canvas canvas, Size size) {
    void shade(Offset by, double sigma, double alpha) => canvas.drawPath(
      outline.shift(by),
      Paint()
        ..color = Color.fromRGBO(16, 20, 32, alpha * amount)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
    );
    shade(const Offset(0, 36), 44, 0.22);
    shade(const Offset(0, 10), 12, 0.16);
  }

  @override
  bool shouldRepaint(_BareScreenShadow old) =>
      old.outline != outline || old.amount != amount;
}

/// Clips to a rounded box given in the clipped box's own points.
class _RRectClipper extends CustomClipper<RRect> {
  _RRectClipper(this.rrect);

  final RRect rrect;

  @override
  RRect getClip(Size size) => rrect;

  @override
  bool shouldReclip(_RRectClipper old) => old.rrect != rrect;
}

/// Clips to a path given in the clipped box's own points.
class _PathClipper extends CustomClipper<Path> {
  _PathClipper(this.path);

  final Path path;

  @override
  Path getClip(Size size) => path;

  @override
  bool shouldReclip(_PathClipper old) => old.path != path;
}

/// A copy of [source]'s widget as the screen has it now: rebuilt whenever
/// [time] moves, and read during layout (a [LayoutBuilder]), after every
/// build of the frame, so it never shows the screen's widget from a frame
/// before. [first] once the screen no longer has it.
class _LiveCopy extends StatefulWidget {
  const _LiveCopy({
    required this.source,
    required this.first,
    required this.time,
    required this.onBuilt,
  });

  /// The part's element now: the stage finds it again when the screen
  /// under it is mounted afresh (a seam that keys its scope), so a copy
  /// made before then follows the new one, not the first it saw.
  final Element Function() source;
  final Widget first;
  final Listenable time;
  final ValueChanged<Element> onBuilt;

  @override
  State<_LiveCopy> createState() => _LiveCopyState();
}

class _LiveCopyState extends State<_LiveCopy> {
  /// The last widget the part was: drawn while its element is gone for a
  /// moment (between a remount and the stage finding it again).
  late Widget _last = widget.first;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.time,
    builder: (_, _) => LayoutBuilder(
      builder: (context, _) {
        widget.onBuilt(context as Element);
        final source = widget.source();
        if (source.mounted) _last = source.widget;
        return _last;
      },
    ),
  );
}

/// Makes the app do what a scene's action clips say, moment by moment: the
/// words typed by now go into the host's seams, a tap presses and lets go
/// of its widget, a scroll moves the app's list. The editor's preview and
/// the render both act through one of these, so they act alike.
class ShotActor {
  /// An actor for [host]'s seams, finding widgets through [handle]'s stage.
  ShotActor(this.host, this.handle);

  /// The host whose seams are fed.
  final ReelHost host;

  /// The stage the widgets are found on.
  final ShotStageHandle handle;

  final _said = <String, String>{};
  final _pressed = <ActionClip, bool>{};
  final _presses = ScreenPresses();
  final _scrollFrom = <ActionClip, double>{};

  /// Acts out [state]: what each seam has been told, then each tap and
  /// scroll.
  void act(StageState state) {
    for (final e in state.cues.entries) {
      if (_said[e.key] == e.value) continue;
      _said[e.key] = e.value;
      host.cues[e.key]?.call(e.value);
    }
    for (final a in state.actions) {
      switch (a.clip.kind) {
        case ActionKind.drag:
          _drag(a);
        case ActionKind.type ||
            ActionKind.touch ||
            ActionKind.point ||
            ActionKind.count ||
            ActionKind.badge ||
            ActionKind.pill ||
            ActionKind.tip ||
            ActionKind.mark ||
            ActionKind.scan ||
            ActionKind.check ||
            ActionKind.pulse ||
            ActionKind.orbit ||
            ActionKind.burst ||
            ActionKind.clip ||
            ActionKind.select ||
            ActionKind.redact ||
            ActionKind.wave ||
            ActionKind.timer ||
            ActionKind.hover ||
            ActionKind.glow:
          break;
        case ActionKind.tap:
          _tap(a);
        case ActionKind.scroll:
          _scroll(a);
      }
    }
  }

  /// Forgets everything said and pressed, telling each seam it has heard
  /// nothing: before the scene is played again from its start.
  void reset([Iterable<String> cues = const []]) {
    for (final cue in {..._said.keys, ...cues}) {
      host.cues[cue]?.call('');
    }
    _said.clear();
    _presses.cancelAll();
    _pressed.clear();
    _scrollFrom.clear();
  }

  /// A tap goes down on its widget as its clip starts and comes up as it
  /// ends, pressed straight into the screen (see [ScreenPresses]).
  void _tap(ActionState a) {
    final down = _pressed[a.clip];
    if (a.progress > 0 && a.progress < 1 && down == null) {
      final state = handle._state;
      final screen = state?._screenBox;
      final target = state?._targetElement(a.layerId, a.clip.target);
      final box = target?.findRenderObject();
      if (screen == null || box is! RenderBox) return;
      if (_presses.down(a.clip, screen, box) == null) return;
      _pressed[a.clip] = true;
    } else if (a.progress >= 1 && down == true) {
      _pressed[a.clip] = false;
      _presses.up(a.clip);
    }
  }

  /// A drag goes down on its widget as its clip starts, holds a moment (a
  /// drag that waits for a long press needs it), moves over the middle of
  /// the clip on an ease, and lets go as it ends.
  void _drag(ActionState a) {
    final down = _pressed[a.clip];
    if (a.progress > 0 && a.progress < 1 && down == null) {
      final state = handle._state;
      final screen = state?._screenBox;
      final target = state?._targetElement(a.layerId, a.clip.target);
      final box = target?.findRenderObject();
      if (screen == null || box is! RenderBox) return;
      if (_presses.down(a.clip, screen, box) == null) return;
      _pressed[a.clip] = true;
    }
    if (_pressed[a.clip] != true) return;
    _presses.moveTo(a.clip, dragOffset(a.clip, a.progress));
    if (a.progress >= 1) {
      _pressed[a.clip] = false;
      _presses.up(a.clip);
    }
  }

  void _scroll(ActionState a) {
    if (a.progress <= 0) return;
    final scroll = handle._state?._scrollable(a.layerId, a.clip.target);
    if (scroll == null) return;
    final from = _scrollFrom.putIfAbsent(a.clip, () => scroll.position.pixels);
    final to = from + a.clip.by * Ease.inOut.transform(a.progress);
    scroll.position.jumpTo(
      to.clamp(
        scroll.position.minScrollExtent,
        scroll.position.maxScrollExtent,
      ),
    );
  }
}

extension on _ShotStageState {
  /// The element an action names: [target]'s words (or type name) inside
  /// layer [layerId]'s part, or the whole screen; the part itself with no
  /// target.
  Element? _targetElement(String layerId, String target) {
    final root = _screenKey.currentContext;
    if (root is! Element) return null;
    final i = widget.scene.parts.indexWhere((p) => p.id == layerId);
    final within = i >= 0 ? _found[i]?.element ?? root : root;
    if (target.isEmpty) return within == root ? null : within;
    // Words exactly first: a keypad's "1" is its key, not "R100".
    return _ShotStageState._find(within, Pick.text(target)) ??
        _ShotStageState._find(within, Pick.text(target, contains: true)) ??
        _ShotStageState._find(within, Pick.typeName(target));
  }

  /// The box the app's screen is drawn in: what a press is hit-tested
  /// against.
  RenderBox? get _screenBox {
    final box = _screenKey.currentContext?.findRenderObject();
    return box is RenderBox && box.hasSize ? box : null;
  }

  ScrollableState? _scrollable(String layerId, String target) {
    final root = _screenKey.currentContext;
    if (root is! Element) return null;
    final within = _targetElement(layerId, target) ?? root;
    ScrollableState? found;
    void visit(Element e) {
      if (found != null) return;
      if (e is StatefulElement && e.state is ScrollableState) {
        found = e.state as ScrollableState;
        return;
      }
      e.visitChildElements(visit);
    }

    visit(within);
    return found;
  }
}

/// [child] with [pose]'s opacity, colour, blur and corners, each only when
/// it changes something (so an untouched layer draws exactly as the app
/// does).
Widget applyLooks(Widget child, Pose pose, {Size? clipTo}) =>
    _ShotStageState._looks(child, pose, clipTo: clipTo);

/// What the phone shows for a screen the kit has not staged.
class _MissingScreen extends StatelessWidget {
  const _MissingScreen(this.id);

  final String id;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFFF4F5F7),
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          'No screen “$id” in the kit.\n\nStage it in app_reels/kit.dart:\n'
          "'$id': ReelScreen(YourScreen(), label: '…')",
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
          style: const TextStyle(
            color: Color(0xFF3A3D44),
            fontSize: 18,
            height: 1.4,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    ),
  );
}

/// Where a drag clip has its widget at [progress] (0 to 1), from where it
/// was pressed: still for the first fifth (the press), moving on a smooth
/// ease to the middle of the last tenth, then still until it is let go.
Offset dragOffset(ActionClip clip, double progress) {
  final k = ((progress - 0.2) / 0.7).clamp(0.0, 1.0);
  final e = k * k * k * (k * (k * 6 - 15) + 10);
  return Offset(clip.right * e, clip.by * e);
}

class _CursorPainter extends CustomPainter {
  _CursorPainter(this.pointer, {this.label, required this.labelColour});

  final ({Offset at, CursorShape shape, double press, double opacity}) pointer;

  /// The label it carries, or null.
  final String? label;

  /// The label's colour.
  final Color labelColour;

  @override
  void paint(Canvas canvas, Size size) => paintCursor(
    canvas,
    pointer.at,
    pointer.shape,
    pointer.press,
    pointer.opacity,
    label: label,
    labelColour: labelColour,
  );

  @override
  bool shouldRepaint(_CursorPainter old) =>
      old.pointer != pointer ||
      old.label != label ||
      old.labelColour != labelColour;
}

/// The outline [e] draws, or the one of the widget just round it that
/// is its size (a button's tap area draws none; the Material holding it
/// draws its pill).
PartShape? outlineAround(Element e) {
  final own = PartShape.of(e);
  if (own != null) return own;
  final box = e.findRenderObject();
  if (box is! RenderBox || !box.hasSize) return null;
  PartShape? found;
  var depth = 0;
  e.visitAncestorElements((a) {
    final ro = a.findRenderObject();
    if (ro is! RenderBox || !ro.hasSize) return ++depth < 16;
    // Larger than the widget by more than a little: not its outline.
    if (ro.size.width > box.size.width + 6 ||
        ro.size.height > box.size.height + 6) {
      return false;
    }
    found = PartShape.of(a);
    return found == null && ++depth < 16;
  });
  return found;
}

/// The pointer's hand on a part it carries: [shape] (open or closed), at
/// [shows] of its strength, in the middle of the box.
class _HandPainter extends CustomPainter {
  _HandPainter(this.shape, this.shows);

  final CursorShape shape;
  final double shows;

  @override
  void paint(Canvas canvas, Size size) => paintCursor(
    canvas,
    size.center(Offset.zero),
    shape,
    0,
    shows,
    scale: 1.4,
  );

  @override
  bool shouldRepaint(_HandPainter old) =>
      old.shape != shape || old.shows != shows;
}

/// The glyph in a line of words that a wipe from those words grows out of:
/// a four-pointed sparkle, the wipe's own star.
const wipeGlyph = '✦';

/// Whether a mark's widget at [rect] (in the screen's points) is out of
/// view on a screen of [screen]: above the status bar's 60 points, below
/// the bottom 100 (a tab bar, the home indicator), or off the screen.
/// Such a widget is scrolled to the middle as its mark starts.
bool markOutOfView(Rect rect, Size screen) =>
    rect.top < 60 || rect.bottom > screen.height - 100;
