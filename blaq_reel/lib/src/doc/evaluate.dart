// The scene at one moment: a pure function from a document and a time to
// everything the stage draws. The editor's preview and the render both
// draw from it, so they cannot disagree.
import 'dart:ui' show Color;

import 'package:vector_math/vector_math.dart' as vm;

import 'action.dart';
import 'color.dart';
import 'ease.dart';
import 'ghost.dart';
import 'ease_curve.dart';
import 'layers.dart';
import 'leave.dart';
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

  /// A phone's state.
  const PhoneState(this.id, this.pose, this.visible);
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
  });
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

/// The camera at [t].
CameraPose cameraAt(SceneDoc scene, double t) {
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
  final parts = <PartState>[];
  for (var i = 0; i < scene.parts.length; i++) {
    final p = scene.parts[i];
    parts.add(
      PartState(
        id: p.id,
        index: i,
        visible: p.visible,
        lifted: t >= p.lift,
        pose: poseAt(p, t),
        leave: p.leaves,
        ghost: p.ghost,
        shadow: p.shadow,
        phone: p.phone,
        carried: carried.contains(p.id),
      ),
    );
  }

  // The rest of the first phone's screen dims or blurs as its own parts
  // lift.
  var focus = 0.0;
  if (scene.phone.focus != ScreenFocus.unchanged) {
    for (final p in scene.parts) {
      if (p.phone != scene.phone.id) continue;
      if (!p.visible || t < p.lift) continue;
      final f = DocEase.smooth.curve.transform(
        ((t - p.lift) / focusIn).clamp(0.0, 1.0),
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
    phone: poseAt(scene.phone, t),
    phoneVisible: scene.phone.visible,
    phones: [
      for (final p in scene.phones) PhoneState(p.id, poseAt(p, t), p.visible),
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
