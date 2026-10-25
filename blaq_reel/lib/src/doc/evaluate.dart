// The scene at one moment: a pure function from a document and a time to
// everything the stage draws. The editor's preview and the render both
// draw from it, so they cannot disagree.
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:vector_math/vector_math.dart' as vm;

import 'action.dart';
import 'alone.dart';
import 'become.dart';
import 'camera_moves.dart';
import 'group_moves.dart';
import 'focus.dart';
import 'color.dart';
import 'ease.dart';
import 'ghost.dart';
import 'ease_curve.dart';
import 'figures.dart';
import 'layers.dart';
import 'leave.dart';
import 'part_moves.dart';
import 'preset.dart';
import 'prop.dart';
import 'scene.dart';
import 'words.dart';

/// The camera at a moment: an orbit about the phone, in degrees and world
/// units (1 = 100 pt).
class CameraPose {
  /// Turn about the vertical, and tilt above, in degrees.
  final double yaw, pitch;

  /// From the eye to the point looked at, in world units.
  final double distance;

  /// The vertical field of view, in degrees.
  final double fov;

  /// The point looked at, in world units from the phone's centre.
  final double targetX, targetY;

  /// A pose.
  const CameraPose({
    required this.yaw,
    required this.pitch,
    required this.distance,
    required this.fov,
    required this.targetX,
    required this.targetY,
  });

  @override
  String toString() =>
      'CameraPose(yaw $yaw, pitch $pitch, distance $distance, fov $fov, '
      'target $targetX, $targetY)';
}

/// A layer's look at a moment, presets included: where it is (points),
/// how it is turned (degrees), its size and opacity (factors), a colour
/// wash, a blur and a corner radius (points).
class Pose {
  /// Position, in points (x right, y down, z toward the viewer).
  final double x, y, z;

  /// Turns, in degrees.
  final double rotateX, rotateY, rotateZ;

  /// Size, 1 as drawn.
  final double scale;

  /// How much shows, 0 to 1 (clamped).
  final double opacity;

  /// A colour washed over it; transparent for none.
  final Color tint;

  /// A blur's sigma, in points (never below 0).
  final double blur;

  /// Corner radius, in points; 0 leaves its own corners.
  final double radius;

  /// A pose.
  const Pose({
    this.x = 0,
    this.y = 0,
    this.z = 0,
    this.rotateX = 0,
    this.rotateY = 0,
    this.rotateZ = 0,
    this.scale = 1,
    this.opacity = 1,
    this.tint = const Color(0x00000000),
    this.blur = 0,
    this.radius = 0,
  });

  /// Where it is, in points.
  vm.Vector3 get position => vm.Vector3(x, y, z);

  /// Whether it is turned at all.
  bool get turned => rotateX != 0 || rotateY != 0 || rotateZ != 0;

  /// This pose moved by [dx], [dy], [dz] points and turned [turnZ] degrees
  /// more about z.
  Pose moved(double dx, double dy, double dz, double turnZ) => Pose(
    x: x + dx,
    y: y + dy,
    z: z + dz,
    rotateX: rotateX,
    rotateY: rotateY,
    rotateZ: rotateZ + turnZ,
    scale: scale,
    opacity: opacity,
    tint: tint,
    blur: blur,
    radius: radius,
  );

  /// This pose with its opacity times [k].
  Pose fade(double k) => k == 1
      ? this
      : Pose(
          x: x,
          y: y,
          z: z,
          rotateX: rotateX,
          rotateY: rotateY,
          rotateZ: rotateZ,
          scale: scale,
          opacity: (opacity * k).clamp(0.0, 1.0),
          tint: tint,
          blur: blur,
          radius: radius,
        );
}

/// A detached part at a moment.
class PartState {
  /// The layer's id.
  final String id;

  /// Which part of the scene, in order.
  final int index;

  /// Whether the layer is shown.
  final bool visible;

  /// Whether it is off the glass (from its lift time).
  final bool lifted;

  /// Its look; its position is from its slot, its z above the glass.
  final Pose pose;

  /// What it leaves in its slot while lifted.
  final LeaveBehind leave;

  /// How a Ghost looks.
  final GhostLook ghost;

  /// How dark its shadow on the screen gets.
  final double shadow;

  /// The phone it belongs to.
  final String phone;

  /// Whether a morph has it now: it is carried across a join by a copy the
  /// film draws (from its spot here to its partner's in the next scene),
  /// so the scene draws only what it leaves in its slot.
  final bool carried;

  /// How far it has gone on alone, 0 to 1 (see [AloneClip]): the rest of
  /// its phone has faded by as much.
  final double alone;

  /// How far it has glided from its slot to the middle of its screen, 0 to
  /// 1 (an `alone … place centre`).
  final double centring;

  /// The text whose line holds it (`text "Any language [part-0] instantly"`),
  /// or null.
  final String? heldBy;

  /// How far it is in that line, 0 to 1: 1 while the words show, easing to
  /// 0 as it glides on to its own place once they have gone.
  final double held;

  /// The part it is becoming (`becomes`), or null.
  final String? becoming;

  /// How far it has gone onto that part's place, 0 to 1, eased.
  final double become;

  /// The one part becoming this one, if exactly one is (this part grows
  /// out of it, from its place); null for none or several.
  final String? arrivingFrom;

  /// How far the parts becoming this one have come, 0 to 1 (the furthest).
  final double arriving;

  /// Whether it becomes another (or another becomes it) by turning over.
  final bool flip;

  /// Its place on its phone's carousel ring, from the middle of the screen
  /// (points), and how far onto the ring it has gone; null when on none.
  final ({double x, double y, double z, double weight})? ring;

  /// The label on it, once it has popped on (`label`), with how long ago
  /// it did, in seconds; null for none yet.
  final ({PartLabel label, double age})? label;

  /// Its convergence on a hub (`converge on`): the hub's id, how far it
  /// has come (0 waiting off the frame, 1 settled), and its place among
  /// the [count] parts converging on that hub; null for none.
  final ({String hub, double k, int i, int count})? converging;

  /// Its flow into or out of a layer over the frame (`flows into`, `flows
  /// out of`): the layer's id, how far along (0 its own place, 1 in the
  /// layer), and whether the line is drawing now; null for none.
  final ({String into, double k, bool line})? flowing;

  /// Its copies now (`copies`), far ones first: each one's move from the
  /// part (points), turn about z (degrees), size and how much shows.
  final List<
    ({double x, double y, double z, double turn, double scale, double opacity})
  >
  copies;

  /// A part's state.
  const PartState({
    required this.id,
    required this.index,
    required this.visible,
    required this.lifted,
    required this.pose,
    required this.leave,
    required this.ghost,
    required this.shadow,
    this.phone = 'phone',
    this.carried = false,
    this.alone = 0,
    this.centring = 0,
    this.heldBy,
    this.held = 0,
    this.becoming,
    this.become = 0,
    this.arrivingFrom,
    this.arriving = 0,
    this.flip = false,
    this.ring,
    this.label,
    this.converging,
    this.flowing,
    this.copies = const [],
  });

  /// Whether its own copy is drawn off the glass now.
  bool get up => visible && lifted && !carried;

  /// Whether its slot shows what it leaves.
  bool get leaving => visible && (lifted || carried);
}

/// A phone at a moment.
class PhoneState {
  /// Its layer's id.
  final String id;

  /// Its look.
  final Pose pose;

  /// Whether it is shown.
  final bool visible;

  /// How much of its body shows, 0 to 1: none with `frame none`, fading as
  /// a part goes on alone or the camera goes into its screen.
  final double body;

  /// A phone's state.
  const PhoneState(this.id, this.pose, this.visible, {this.body = 1});
}

/// Words over the frame at a moment.
class TextState {
  /// The layer's id.
  final String id;

  /// The words, size, weight and colour.
  final String text;

  /// The type size, in the frame's points.
  final double size;

  /// The weight, 100 to 900.
  final int weight;

  /// Its face: `headline`, `body` or a font family (TextLayer.font).
  final String font;

  /// The colour.
  final Color color;

  /// Whether it is on screen now.
  final bool visible;

  /// Its look; its position is from the frame's centre.
  final Pose pose;

  /// How its words move as a line.
  final WordsLook words;

  /// The layer's clock now, in seconds: what the words' motion is timed by.
  final double t;

  /// When the words come on, in seconds on that clock.
  final double from;

  /// Whether they are drawn behind the phone, over the ground.
  final bool behind;

  /// The kit's logo drawn instead of words, or null.
  final String? logo;

  /// How the logo arrives, and when.
  final LogoAppear appear;

  /// When the logo arrives, on the layer's clock.
  final double appearAt;

  /// What it draws in place of words, or null (see TextLayer.figure).
  final FigureKind? figure;

  /// How its figure plays: a ring working round an icon, icons lighting,
  /// a clock running, a curve drawing.
  final FigurePlay? working, light, run, draw;

  /// A dashed line from the words to a layer, or null.
  final TargetClip? callout;

  /// A count on the words (`count` on a `text`): the figure in them counts
  /// as it says; null for none.
  final ActionClip? count;

  /// A ribbon straightening into a part, a logo docking into one; null
  /// for none.
  final TargetClip? into, dock;

  /// The layer a logo grows out of, or null.
  final String? appearFrom;

  /// A text's state.
  const TextState({
    required this.id,
    required this.text,
    required this.size,
    required this.weight,
    this.font = 'headline',
    required this.color,
    required this.visible,
    required this.pose,
    this.words = const WordsLook(),
    this.t = 0,
    this.from = 0,
    this.behind = false,
    this.logo,
    this.appear = LogoAppear.none,
    this.appearAt = 0,
    this.figure,
    this.working,
    this.light,
    this.run,
    this.draw,
    this.callout,
    this.count,
    this.into,
    this.dock,
    this.appearFrom,
  });

  /// The names of the kit's icons it draws (empty unless it draws icons).
  List<String> get icons => figure == FigureKind.icon
      ? [
          for (final n in text.split(RegExp(r'\s+')))
            if (n.isNotEmpty) n,
        ]
      : const [];
}

/// An app action at a moment.
class ActionState {
  /// The row it sits on.
  final String layerId;

  /// The clip.
  final ActionClip clip;

  /// How far through it the moment is, 0 to 1.
  final double progress;

  /// Whether the moment falls inside it.
  final bool active;

  /// An action's state.
  const ActionState({
    required this.layerId,
    required this.clip,
    required this.progress,
    required this.active,
  });
}

/// Everything the stage draws at one moment.
class StageState {
  /// The moment, in seconds.
  final double t;

  /// The camera.
  final CameraPose camera;

  /// The first phone's look (its opacity, colour and blur act on its
  /// screen).
  final Pose phone;

  /// Whether the first phone is shown.
  final bool phoneVisible;

  /// How much of the first phone's body shows, 0 to 1.
  final double body;

  /// How far the first phone's screen has become its wireframe, 0 to 1.
  final double wire;

  /// How much of the first phone's screen is wiped in (`wipe in`), 0 to 1,
  /// and from which side; 1 when it has no wipe.
  final ({double amount, bool fromRight}) wiped;

  /// How far the camera is into the first phone's screen, 0 to 1 (see
  /// [ScreenMove]), and how the screen takes the frame once in.
  final double screenIn;

  /// How the screen takes the frame once the camera is in.
  final ScreenFit screenFit;

  /// Where the camera's lens focuses, and how soft what is out of focus
  /// is.
  final FocusState lens;

  /// The part the camera's aim follows, and how firmly (0 to 1); null for
  /// none.
  final ({String part, double weight})? follow;

  /// The part the camera is going into (a match cut), how far (0 to 1) and
  /// how it takes the frame; null when it goes into no part.
  final ({String part, double amount, ScreenFit fit})? intoPart;

  /// Every phone, back to front (the first is [phone]).
  final List<PhoneState> phones;

  /// What the rest of the screen does while parts are lifted, and how far
  /// it has gone, 0 to 1.
  final ScreenFocus focus;

  /// How far [focus] has gone, 0 (none) to 1.
  final double focusAmount;

  /// Every part, in the scene's order.
  final List<PartState> parts;

  /// Every text layer, back to front.
  final List<TextState> texts;

  /// Every action clip, by start time.
  final List<ActionState> actions;

  /// What each of the host's seams has been told by now: for each cue a
  /// typing clip uses, the words its latest started clip has typed (empty
  /// before the first).
  final Map<String, String> cues;

  /// A state.
  const StageState({
    required this.t,
    required this.camera,
    required this.phone,
    required this.phoneVisible,
    this.body = 1,
    this.wire = 0,
    this.wiped = (amount: 1.0, fromRight: false),
    this.screenIn = 0,
    this.screenFit = ScreenFit.fill,
    this.lens = FocusState.none,
    this.intoPart,
    this.follow,
    this.phones = const [],
    required this.focus,
    required this.focusAmount,
    required this.parts,
    required this.texts,
    required this.actions,
    required this.cues,
  });

  /// The part called [id], or null.
  PartState? part(String id) {
    for (final p in parts) {
      if (p.id == id) return p;
    }
    return null;
  }
}

/// How long the rest of the screen takes to dim or blur after the first
/// lift, in seconds.
const double focusIn = 0.4;

/// How long a part held in a line takes to glide on to its own place once
/// the line's words have gone, in seconds.
const heldOut = 0.7;

/// How far a part held in [text]'s line is in it at [t]: 1 while the words
/// show, easing to 0 over [heldOut] after.
double heldAt(TextLayer text, double t) {
  if (!text.visible || t < text.from) return 0;
  if (t < text.to) return 1;
  return 1 -
      DocEase.smooth.curve.transform(((t - text.to) / heldOut).clamp(0.0, 1.0));
}

/// How far alone a part with [clip] is at [t]: 0 with its phone round it,
/// 1 alone (the rest eased out over the clip's length, and back from its
/// `until`).
double aloneAt(AloneClip? clip, double t) {
  if (clip == null) return 0;
  double k(double from) => clip.length <= 0
      ? (t >= from ? 1.0 : 0.0)
      : ((t - from) / clip.length).clamp(0.0, 1.0);
  double ease(double x) => DocEase.smooth.curve.transform(x);
  final go = ease(k(clip.at));
  final until = clip.until;
  return until == null || t < until ? go : go * (1 - ease(k(until)));
}

/// How far into the first phone's screen the camera is at [t] by [moves]
/// (in time order): 0 at its own framing, 1 in; and the fit of the way in
/// that has it.
({double amount, ScreenFit fit, String target}) screenInAt(
  List<ScreenMove> moves,
  double t,
) {
  ScreenMove? last, before;
  // Coming out, the screen leaves the frame as the way in left it.
  var fit = ScreenFit.fill;
  for (final m in moves) {
    if (m.at > t) break;
    before = last;
    last = m;
    if (m.kind == ScreenMoveKind.into) fit = m.fit;
  }
  if (last == null) {
    return (amount: 0, fit: ScreenFit.fill, target: ScreenMove.screen);
  }
  final p = last.ease.curve.transform(
    last.length <= 0 ? 1.0 : ((t - last.at) / last.length).clamp(0.0, 1.0),
  );
  // Going into something else from in the screen leaves the screen as a
  // way out does.
  final fromScreen =
      before != null &&
      before.kind == ScreenMoveKind.into &&
      before.target == ScreenMove.screen;
  if (last.kind == ScreenMoveKind.into &&
      last.target != ScreenMove.screen &&
      fromScreen) {
    return (amount: 1 - p, fit: fit, target: ScreenMove.screen);
  }
  return (
    amount: last.kind == ScreenMoveKind.into ? p : 1 - p,
    fit: fit,
    target: last.target,
  );
}

/// The part [moves] (in time order) have the camera's aim following at
/// [t], and how firmly; null for none.
({String part, double weight})? followAt(List<FollowMove> moves, double t) {
  FollowMove? last;
  for (final m in moves) {
    if (m.at <= t) last = m;
  }
  if (last == null) return null;
  double ease(double x) => DocEase.smooth.curve.transform(x.clamp(0.0, 1.0));
  var w = ease((t - last.at) / FollowMove.settle);
  final until = last.until;
  if (until != null && t >= until) {
    w *= 1 - ease((t - until) / FollowMove.settle);
  }
  return w <= 0 ? null : (part: last.part, weight: w);
}

/// The camera's focus at [t] by [moves] (in time order).
FocusState focusAt(List<FocusMove> moves, double t) {
  FocusMove? before, last;
  for (final m in moves) {
    if (m.at > t) break;
    before = last;
    last = m;
  }
  if (last == null) return FocusState.none;
  final p = last.length <= 0
      ? 1.0
      : last.ease.curve.transform(
          ((t - last.at) / last.length).clamp(0.0, 1.0),
        );
  return FocusState(
    from: before?.on,
    to: last.on,
    blurFrom: before?.on == null ? 0 : before!.blur,
    blurTo: last.on == null ? 0 : last.blur,
    progress: p,
  );
}

/// [layer]'s value of [prop] at [t]: its own keys (or [base], when the
/// caller has it already), then every preset on it combined in (see
/// [PresetMode]).
double valueAt(DocLayer layer, Prop prop, double t, {double? base}) {
  var v = base ?? layer.baseAt(prop, t);
  if (!layer.takesPresets) return v;
  for (final p in layer.presets) {
    final keys = p.keys[prop];
    if (keys == null || keys.isEmpty) continue;
    v = combinePreset(prop, v, p.expand()[prop]!.at(t));
  }
  return v;
}

/// [layer]'s whole look at [t].
Pose poseAt(DocLayer layer, double t) {
  final props = layer.props;
  double v(Prop p) => props.contains(p) ? valueAt(layer, p, t) : p.identity;
  // A part's path is walked once, not once per axis.
  final at = layer is PartLayer ? layer.positionAt(t) : null;
  final blur = v(Prop.blur), radius = v(Prop.radius);
  return Pose(
    x: at == null ? v(Prop.x) : valueAt(layer, Prop.x, t, base: at.x),
    y: at == null ? v(Prop.y) : valueAt(layer, Prop.y, t, base: at.y),
    z: at == null ? v(Prop.z) : valueAt(layer, Prop.z, t, base: at.z),
    rotateX: v(Prop.rotateX),
    rotateY: v(Prop.rotateY),
    rotateZ: v(Prop.rotateZ),
    scale: v(Prop.scale),
    opacity: v(Prop.opacity).clamp(0.0, 1.0),
    tint: props.contains(Prop.tint)
        ? unpackColor(valueAt(layer, Prop.tint, t))
        : const Color(0x00000000),
    blur: blur < 0 ? 0 : blur,
    radius: radius < 0 ? 0 : radius,
  );
}

/// The camera [t] of the way from [a] to [b] (0 is [a], 1 is [b]), each
/// of its values eased evenly between the two.
CameraPose lerpCamera(CameraPose a, CameraPose b, double t) {
  double l(double x, double y) => x + (y - x) * t;
  return CameraPose(
    yaw: l(a.yaw, b.yaw),
    pitch: l(a.pitch, b.pitch),
    distance: l(a.distance, b.distance),
    fov: l(a.fov, b.fov),
    targetX: l(a.targetX, b.targetX),
    targetY: l(a.targetY, b.targetY),
  );
}

/// The camera's keys alone at [t].
CameraPose keyedCameraAt(SceneDoc scene, double t) {
  double v(Prop p) => scene.camera.baseAt(p, t);
  return CameraPose(
    yaw: v(Prop.yaw),
    pitch: v(Prop.pitch),
    distance: v(Prop.distance),
    fov: v(Prop.fov),
    targetX: v(Prop.targetX),
    targetY: v(Prop.targetY),
  );
}

/// The camera at [t]: its keys, a dolly zoom's lens and distance, and,
/// while it goes into the first phone's screen or is in it (`into
/// screen`), the way there.
CameraPose cameraAt(SceneDoc scene, double t) =>
    _cameraWith(scene, t, scene.camera.screen.where((m) => m.at <= t).length);

/// The camera's keys and dolly zoom at [t].
CameraPose _keyedAndDolly(SceneDoc scene, double t) {
  var keyed = keyedCameraAt(scene, t);
  // A dolly zoom: from where the keys had the camera as it started, the
  // lens changes and the distance with it, so the frame keeps its size at
  // what the camera looks at. It holds once done.
  DollyMove? dolly;
  for (final d in scene.camera.dolly) {
    if (d.at <= t) dolly = d;
  }
  if (dolly != null) {
    final start = keyedCameraAt(scene, dolly.at);
    final e = dolly.ease.curve.transform(
      dolly.length <= 0 ? 1.0 : ((t - dolly.at) / dolly.length).clamp(0.0, 1.0),
    );
    final fov = start.fov + (dolly.fov - start.fov) * e;
    double half(double deg) => math.tan(deg * math.pi / 360);
    keyed = CameraPose(
      yaw: keyed.yaw,
      pitch: keyed.pitch,
      distance: start.distance * half(start.fov) / half(fov),
      fov: fov,
      targetX: keyed.targetX,
      targetY: keyed.targetY,
    );
  }
  return keyed;
}

/// The camera at [t] with the first [count] of its moves into and out of
/// screens and phones: each starts from wherever the ones before it left
/// the camera, so a run of them is one flight. Into a part, the stage
/// turns the camera (only it knows where the part is).
CameraPose _cameraWith(SceneDoc scene, double t, int count) {
  final keyed = _keyedAndDolly(scene, t);
  if (count == 0) return keyed;
  final m = scene.camera.screen[count - 1];
  final e = m.ease.curve.transform(
    m.length <= 0 ? 1.0 : ((t - m.at) / m.length).clamp(0.0, 1.0),
  );
  final from = _cameraWith(scene, m.at, count - 1);
  if (m.kind == ScreenMoveKind.out) {
    return e >= 1 ? keyed : lerpCamera(from, keyed, e);
  }
  final facing = _facing(scene, m, t, from);
  if (facing == null) return e >= 1 ? keyed : lerpCamera(from, keyed, e);
  return e >= 1 ? facing : lerpCamera(from, facing, e);
}

/// The camera looking straight at what [m] goes into at [t] (the lead
/// phone's screen, or a phone whole), turning the short way from [from];
/// null for a part, or a phone the scene does not have.
CameraPose? _facing(SceneDoc scene, ScreenMove m, double t, CameraPose from) {
  final whole = m.target != ScreenMove.screen;
  final phone = whole ? scene.phoneAnywhere(m.target) : scene.leadPhone;
  if (phone == null) return null;
  final pose = poseAt(phone, t);
  final f = screenFacing(
    x: pose.x,
    y: pose.y,
    z: pose.z,
    rotateX: pose.rotateX,
    rotateY: pose.rotateY,
    // A phone whole: its body, with room round it.
    scale: pose.scale * (whole ? 1.16 : 1),
    fov: from.fov,
    aspect: scene.width / scene.height,
    fit: whole ? ScreenFit.fit : m.fit,
  );
  var yaw = f.yaw;
  while (yaw - from.yaw > 180) {
    yaw -= 360;
  }
  while (yaw - from.yaw < -180) {
    yaw += 360;
  }
  return CameraPose(
    yaw: yaw,
    pitch: f.pitch,
    distance: f.distance,
    fov: from.fov,
    targetX: f.targetX,
    targetY: f.targetY,
  );
}

/// [scene] at [t] seconds: the camera's pose, every layer's look, what each
/// part leaves, how far the screen's focus has gone, where every action
/// clip is, and what each of the host's seams has been told. The parts
/// named in [carried] are being carried across a join by a morph (see
/// evaluateFilm): their slots show what they leave, and their own copies
/// are not drawn.
StageState evaluate(
  SceneDoc scene,
  double t, {
  Set<String> carried = const {},
}) {
  // How far alone each phone's parts are: everything else of the phone
  // fades by the most of them.
  final alone = <String, double>{};
  for (final p in scene.parts) {
    final a = p.visible ? aloneAt(p.alone, t) : 0.0;
    if (a > (alone[p.phone] ?? 0)) alone[p.phone] = a;
  }
  double rest(String phone) => 1 - (alone[phone] ?? 0);

  // The lines that hold parts: the first text naming each.
  final holders = <String, TextLayer>{};
  for (final x in scene.texts) {
    for (final id in heldParts(x.text)) {
      holders.putIfAbsent(id, () => x);
    }
  }

  // Parts becoming others: how far each has gone, and who arrives where.
  double becomeAt(BecomeClip c) => DocEase.cinematic.curve.transform(
    c.length <= 0
        ? (t >= c.at ? 1.0 : 0.0)
        : ((t - c.at) / c.length).clamp(0.0, 1.0),
  );
  final sources = <String, List<PartLayer>>{};
  // (A part of another phone can become one of these: a hand-off.)
  for (final p in [...scene.parts, ...scene.elsewhere]) {
    final b = p.becomes;
    if (b != null && p.visible) sources.putIfAbsent(b.into, () => []).add(p);
  }

  // Each phone's parts in order, for the moves that take them together.
  final ofPhone = <String, List<String>>{};
  for (final p in scene.parts) {
    ofPhone.putIfAbsent(p.phone, () => []).add(p.id);
  }
  final groupsOf = {for (final ph in scene.phones) ph.id: ph.groups};
  double ease(double x) => DocEase.smooth.curve.transform(x.clamp(0.0, 1.0));
  double spring(double x) => DocEase.spring.curve.transform(x.clamp(0.0, 1.0));

  // The parts converging on each hub, on every phone, in the order of their
  // ids: each takes its own place in the ring round it, the same place in
  // each phone's view of the scene.
  final converging = <String, List<String>>{};
  for (final p in [...scene.parts, ...scene.elsewhere]) {
    final c = p.converge;
    if (c != null && p.visible) {
      converging.putIfAbsent(c.target, () => []).add(p.id);
    }
  }
  for (final ids in converging.values) {
    ids.sort(_compareIds);
  }

  // How much of each phone shows by its own opacity keys.
  double phoneShows(String id) {
    for (final ph in scene.phones) {
      if (ph.id == id) return poseAt(ph, t).opacity.clamp(0.0, 1.0);
    }
    return 1;
  }

  final parts = <PartState>[];
  for (var i = 0; i < scene.parts.length; i++) {
    final p = scene.parts[i];
    final groups = groupsOf[p.phone] ?? const <GroupMove>[];
    final a = p.visible ? aloneAt(p.alone, t) : 0.0;
    final holder = holders[p.id];
    final from = sources[p.id] ?? const <PartLayer>[];
    final first = from.isEmpty
        ? null
        : from.map((s) => s.becomes!.at).reduce((x, y) => x < y ? x : y);
    // Held in a line, it is off the glass from when the words come on;
    // becoming another, from when it starts; become, from when the first
    // part starts to become it.
    var lifts = holder == null || holder.from >= p.liftsAt
        ? p.liftsAt
        : holder.from;
    if (p.becomes != null && p.becomes!.at < lifts) lifts = p.becomes!.at;
    if (first != null && first < lifts) lifts = first;
    // Moved with its phone's other parts, it is off the glass from then.
    for (final g in groups) {
      if (g.at < lifts) lifts = g.at;
    }
    var pose = poseAt(p, t);
    // Stepping in: off the frame's edge until its time, then into its slot.
    if (p.stepIn case final st?) {
      final o = st.offsetAt(t);
      pose = pose.moved(o.x, o.y, o.z, 0);
    }
    if (groups.isNotEmpty) {
      final mates = ofPhone[p.phone]!;
      final k = mates.indexOf(p.id);
      for (final g in groups) {
        final o = g.offsetAt(k, mates.length, t, ease, spring);
        pose = pose.moved(o.x, o.y, o.z, o.turn).fade(o.opacity);
      }
    }
    final become = p.becomes == null ? 0.0 : becomeAt(p.becomes!);
    final arriving = from.isEmpty
        ? 0.0
        : from.map((s) => becomeAt(s.becomes!)).reduce((x, y) => x > y ? x : y);
    // Becoming another, it fades through the middle of the way, as the part
    // it becomes comes in; that part shows nothing before.
    var fade = 1.0;
    // A flip shows one side, then the other, edge on between.
    final flipping =
        p.becomes?.style == BecomeStyle.flip ||
        from.any((s) => s.becomes!.style == BecomeStyle.flip);
    if (p.becomes != null) {
      fade *= p.becomes!.style == BecomeStyle.flip
          ? (become < 0.5 ? 1 : 0)
          : 1 - ((become - 0.35) / 0.4).clamp(0.0, 1.0);
    }
    if (from.isNotEmpty) {
      fade *= flipping
          ? (arriving >= 0.5 ? 1 : 0)
          : ((arriving - 0.3) / 0.4).clamp(0.0, 1.0);
    }
    parts.add(
      PartState(
        id: p.id,
        index: i,
        visible: p.visible,
        lifted: t >= lifts,
        // A part alone keeps all of itself; the others go with the rest.
        // Every part fades with its phone's own opacity (a phone fading in
        // brings its lifted parts in with it).
        pose: pose.fade(
          (rest(p.phone) + a).clamp(0.0, 1.0) * fade * phoneShows(p.phone),
        ),
        leave: p.leaves,
        ghost: p.ghost,
        shadow: p.shadow,
        phone: p.phone,
        carried: carried.contains(p.id),
        alone: a,
        centring: p.alone?.centre == true ? a : 0,
        heldBy: holder?.id,
        held: holder == null ? 0 : heldAt(holder, t),
        becoming: p.becomes?.into,
        become: become,
        arrivingFrom: from.length == 1 ? from.single.id : null,
        arriving: arriving,
        flip: flipping,
        ring: () {
          final mates = ofPhone[p.phone] ?? const <String>[];
          for (final g in groups) {
            final r = carouselAt(g, mates.indexOf(p.id), mates.length, t, ease);
            if (r != null) return r;
          }
          return null;
        }(),
        copies: p.copies == null || !p.visible || t < p.copies!.at
            ? const []
            : p.copies!.copiesAt(t, spring),
        label: p.label == null || t < p.label!.at
            ? null
            : (label: p.label!, age: t - p.label!.at),
        converging: switch (p.converge) {
          null => null,
          final c => (
            hub: c.target,
            k: c.movedAt(t),
            i: converging[c.target]?.indexOf(p.id) ?? 0,
            count: converging[c.target]?.length ?? 1,
          ),
        },
        flowing: () {
          // Into a layer once its time has come (it shrinks into it);
          // before, out of one (it grows out of it to its place).
          final into = p.flowsInto, out = p.flowsOut;
          if (into != null && t >= into.at) {
            return (
              into: into.target,
              k: into.movedAt(t),
              line: t <= into.at + into.length,
            );
          }
          if (out != null) {
            return (
              into: out.target,
              k: 1 - out.movedAt(t),
              line: t >= out.at && t <= out.at + out.length,
            );
          }
          return null;
        }(),
      ),
    );
  }

  // The camera into the first phone's screen: its body goes over the
  // second half of the way in (it has left the frame by then, or, fitted,
  // the screen stands on its own).
  final camIn = screenInAt(scene.camera.screen, t);
  final onScreen = camIn.target == ScreenMove.screen;
  final into = (amount: onScreen ? camIn.amount : 0.0, fit: camIn.fit);
  final inBody =
      1 -
      DocEase.smooth.curve.transform(
        ((into.amount - 0.5) / 0.5).clamp(0.0, 1.0),
      );
  // A part going alone: the body leaves in the first 45% of the way, so
  // the screen fades over the ground, not over the black glass.
  // Words that push the phones down to make room while they show.
  var pushed = 0.0;
  for (final x in scene.texts) {
    if (x.push == 0 || !x.visible || t < x.from) continue;
    var k = DocEase.smooth.curve.transform(
      ((t - x.from) / 0.5).clamp(0.0, 1.0),
    );
    if (x.to.isFinite && t > x.to) {
      k *=
          1 -
          DocEase.smooth.curve.transform(((t - x.to) / 0.5).clamp(0.0, 1.0));
    }
    pushed += x.push * k;
  }
  Pose phonePose(PhoneLayer p) {
    final pose = poseAt(p, t).fade(rest(p.id));
    return pushed == 0 ? pose : pose.moved(0, pushed, 0, 0);
  }

  double body(PhoneLayer p) =>
      (p.framed ? 1.0 : 0.0) *
      (1 - ((alone[p.id] ?? 0) / 0.45).clamp(0.0, 1.0)) *
      (p.id == scene.leadPhone.id ? inBody : 1);

  // The rest of the first phone's screen dims or blurs as its own parts
  // lift.
  var focus = 0.0;
  if (scene.phone.focus != ScreenFocus.unchanged) {
    for (final p in scene.parts) {
      if (p.phone != scene.phone.id) continue;
      if (!p.visible || t < p.liftsAt) continue;
      final f = DocEase.smooth.curve.transform(
        ((t - p.liftsAt) / focusIn).clamp(0.0, 1.0),
      );
      if (f > focus) focus = f;
    }
  }

  final clips = <(DocLayer, ActionClip)>[
    for (final l in scene.layers)
      for (final a in l.actions) (l, a),
  ]..sort((a, b) => a.$2.at.compareTo(b.$2.at));
  final cues = <String, String>{};
  for (final (_, a) in clips) {
    if (a.kind != ActionKind.type) continue;
    cues.putIfAbsent(a.cue, () => '');
    if (t >= a.at) cues[a.cue] = a.typedAt(t);
  }

  return StageState(
    t: t,
    camera: cameraAt(scene, t),
    phone: phonePose(scene.phone),
    phoneVisible: scene.phone.visible,
    body: body(scene.phone),
    wire: scene.phone.wireframe?.amountAt(t) ?? 0,
    wiped: switch (scene.phone.wipeIn) {
      null => (amount: 1.0, fromRight: false),
      final w => (
        amount: DocEase.smooth.curve.transform(
          w.length <= 0
              ? (t >= w.at ? 1.0 : 0.0)
              : ((t - w.at) / w.length).clamp(0.0, 1.0),
        ),
        fromRight: w.fromRight,
      ),
    },
    // Only the lead phone's screen is the one the camera goes into.
    screenIn: scene.phone.id == scene.leadPhone.id ? into.amount : 0,
    screenFit: into.fit,
    lens: focusAt(scene.camera.focus, t),
    follow: followAt(scene.camera.follow, t),
    intoPart: onScreen || camIn.amount == 0
        ? null
        : (part: camIn.target, amount: camIn.amount, fit: camIn.fit),
    phones: [
      for (final p in scene.phones)
        PhoneState(p.id, phonePose(p), p.visible, body: body(p)),
    ],
    focus: scene.phone.focus,
    focusAmount: focus,
    parts: parts,
    texts: [
      for (final x in scene.texts)
        TextState(
          id: x.id,
          text: x.text,
          size: x.size,
          weight: x.weight,
          font: x.font,
          color: x.color,
          visible: x.visible && t >= x.from && t < x.to,
          pose: poseAt(x, t),
          words: x.words,
          t: t,
          from: x.from,
          behind: x.behind,
          logo: x.logo,
          appear: x.appear,
          appearAt: x.appearAt ?? x.from,
          figure: x.figure,
          working: x.working,
          light: x.light,
          run: x.run,
          draw: x.draw,
          callout: x.callout,
          count: x.actions.where((a) => a.kind == ActionKind.count).firstOrNull,
          into: x.into,
          dock: x.dock,
          appearFrom: x.appearFrom,
        ),
    ],
    actions: [
      for (final (l, a) in clips)
        ActionState(
          layerId: l.id,
          clip: a,
          progress: a.progress(t),
          active: a.activeAt(t),
        ),
    ],
    cues: cues,
  );
}

/// [a] before [b] as ids are numbered: `part-2` before `part-10`, others
/// by their letters.
int _compareIds(String a, String b) {
  final n = RegExp(r'^(.*?)(\d+)$');
  final x = n.firstMatch(a), y = n.firstMatch(b);
  if (x != null && y != null && x[1] == y[1]) {
    return int.parse(x[2]!).compareTo(int.parse(y[2]!));
  }
  return a.compareTo(b);
}
