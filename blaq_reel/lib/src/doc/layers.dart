// A scene's layers: the camera, the phone with the app's screen live on it,
// the parts of that screen detached by a Pick, and words set over the
// frame. Each carries its own keyframes by property, the presets dropped on
// it, and the app actions on its row.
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
import 'figures.dart';
import 'ghost.dart';
import 'leave.dart';
import 'part_moves.dart';
import 'path.dart';
import 'preset.dart';
import 'prop.dart';
import 'touch.dart';
import 'track.dart';
import 'words.dart';

/// What a layer is.
enum LayerKind {
  /// The one camera.
  camera,

  /// The phone, with the app's screen live on its glass.
  phone,

  /// A part of the screen, detached.
  part,

  /// Words over the frame.
  text,
}

/// One layer of a scene.
abstract class DocLayer {
  /// Names it within the scene, and across saves.
  final String id;

  /// What the editor calls it.
  String name;

  /// Whether it is drawn (in the preview and the render).
  bool visible;

  /// Its keyframes, by property.
  final Map<Prop, PropTrack> tracks;

  /// The presets dropped on it.
  final List<PresetUse> presets;

  /// The app actions on its row.
  final List<ActionClip> actions;

  /// A layer.
  DocLayer({
    required this.id,
    required this.name,
    this.visible = true,
    Map<Prop, PropTrack>? tracks,
    List<PresetUse>? presets,
    List<ActionClip>? actions,
  }) : tracks = tracks ?? {},
       presets = presets ?? [],
       actions = actions ?? [];

  /// What it is.
  LayerKind get kind;

  /// What it can animate, in the inspector's order.
  List<Prop> get props;

  /// Whether presets can be dropped on it.
  bool get takesPresets => true;

  /// The track for [prop], made empty if it has none yet.
  PropTrack track(Prop prop) => tracks.putIfAbsent(prop, () => PropTrack(prop));

  /// Whether [prop] has any keys (for a part's position, any path keys).
  bool animates(Prop prop) => tracks[prop]?.isEmpty == false;

  /// The layer's own value of [prop] at [t], before presets.
  double baseAt(Prop prop, double t) => tracks[prop]?.at(t) ?? prop.identity;

  /// When its bar starts and ends on the timeline, in a scene of
  /// [duration] seconds.
  (double, double) span(double duration) => (0, duration);

  /// Every time a key of its own sits at, in order, once each.
  List<double> keyTimes() {
    final times = <double>{
      for (final tr in tracks.values)
        for (final k in tr.keys) k.t,
    };
    return times.toList()..sort();
  }
}

/// The camera: an orbit about the phone.
class CameraLayer extends DocLayer {
  /// The camera.
  CameraLayer({
    super.tracks,
    List<ScreenMove>? screen,
    List<FocusMove>? focus,
    List<DollyMove>? dolly,
    List<FollowMove>? follow,
  }) : screen = screen ?? [],
       focus = focus ?? [],
       dolly = dolly ?? [],
       follow = follow ?? [],
       super(id: 'camera', name: 'Camera');

  /// Its dolly zooms, in time order.
  final List<DollyMove> dolly;

  /// The parts its aim follows, in time order.
  final List<FollowMove> follow;

  /// Where it focuses, in time order: each line racks the focus to a layer
  /// (or off), softening what is nearer or further.
  final List<FocusMove> focus;

  /// Its moves into the first phone's screen and back out, in time order:
  /// while in, the screen is the frame and the keys wait.
  final List<ScreenMove> screen;

  @override
  LayerKind get kind => LayerKind.camera;

  @override
  List<Prop> get props => Prop.camera;

  @override
  bool get takesPresets => false;
}

/// The phone, and the app's screen live on its glass.
class PhoneLayer extends DocLayer {
  /// The kit's screen it shows.
  String screen;

  /// What the rest of the screen does while parts are lifted.
  ScreenFocus focus;

  /// How a press shows on its screen: the mark a `tap`, a `touch` or a
  /// seam's press draws.
  TouchStyle touches;

  /// The mark's colour; null is ink.
  Color? touchColour;

  /// A label the pointer carries (`touches cursor label "You"`), so every
  /// press reads as the viewer's own; null for none.
  String? touchLabel;

  /// Whether its body is drawn: false shows the screen alone, with no
  /// phone round it (`frame none`).
  bool framed;

  /// Its parts moving together (fanned, dealt in, exploded), in time
  /// order.
  final List<GroupMove> groups;

  /// Its screen wiped in from one side, or null.
  WipeIn? wipeIn;

  /// Its screen turning into its wireframe, or null.
  WireClip? wireframe;

  /// A phone, called [id]: a scene's first phone is `phone`, the ones after
  /// it `phone-1`, `phone-2` and so on, unless named otherwise.
  PhoneLayer({
    required this.screen,
    super.id = 'phone',
    String? name,
    this.focus = ScreenFocus.unchanged,
    this.touches = TouchStyle.press,
    this.touchColour,
    this.touchLabel,
    this.framed = true,
    List<GroupMove>? groups,
    this.wipeIn,
    this.wireframe,
    super.visible,
    super.tracks,
    super.presets,
    super.actions,
  }) : groups = groups ?? [],
       super(name: name ?? screen);

  @override
  LayerKind get kind => LayerKind.phone;

  // Corners are the phone's own; the colour, blur and opacity act on the
  // screen it shows.
  @override
  List<Prop> get props => const [
    Prop.x,
    Prop.y,
    Prop.z,
    Prop.rotateX,
    Prop.rotateY,
    Prop.rotateZ,
    Prop.scale,
    Prop.opacity,
    Prop.tint,
    Prop.blur,
  ];
}

/// A part of the screen detached: found by its widget type's name, lifted
/// off the glass from [lift] seconds along a path, leaving [leave] behind.
class PartLayer extends DocLayer {
  /// The widget's type, as the screen builds it: what the Pick finds.
  String type;

  /// Which match of [type], counting from 0.
  int index;

  /// What kind of widget it is (it picks the default [leave]); null until
  /// the editor has looked.
  PartKind? partKind;

  /// When it leaves the glass, in seconds.
  double lift;

  /// What it leaves in its slot; null takes the default for its kind.
  LeaveBehind? leave;

  /// How a Ghost looks.
  final GhostLook ghost;

  /// How dark its shadow on the screen gets, 0 for none.
  double shadow;

  /// Its course: x, y from its slot and z above the glass, in points.
  final List<PathKey> path;

  /// The phone whose screen it is detached from (its layer's id).
  String phone;

  /// The name it morphs by: across a join, a part in the next scene with
  /// the same name is this part's partner, and the part flies and resizes
  /// from its spot here to the partner's spot there (decision Q8). Null for
  /// none.
  String? morph;

  /// When it goes on alone: everything else of its phone fades, and maybe
  /// comes back. Null for never.
  AloneClip? alone;

  /// When it becomes another part of the scene: it flies onto that part's
  /// place and takes its size as the two crossfade. Null for never.
  BecomeClip? becomes;

  /// When it copies itself into a wall of copies. Null for never.
  CopiesClip? copies;

  /// When it steps in over its screen from off the frame's edge. Null for
  /// never.
  StepIn? stepIn;

  /// A small label naming it, from when it pops on. Null for none.
  PartLabel? label;

  /// When it converges on a hub (another part), settling in a ring round
  /// it. Null for never.
  TargetClip? converge;

  /// When it flows into a layer over the frame (the mark), along a dashed
  /// line, shrinking into it. Null for never.
  TargetClip? flowsInto;

  /// When it flows out of a layer over the frame to its own place. Null
  /// for never.
  TargetClip? flowsOut;

  /// A part.
  PartLayer({
    required super.id,
    required this.type,
    String? name,
    this.phone = 'phone',
    this.morph,
    this.alone,
    this.becomes,
    this.copies,
    this.stepIn,
    this.label,
    this.converge,
    this.flowsInto,
    this.flowsOut,
    this.index = 0,
    this.partKind,
    this.lift = 0,
    this.leave,
    GhostLook? ghost,
    this.shadow = 0.18,
    List<PathKey>? path,
    super.visible,
    super.tracks,
    super.presets,
    super.actions,
  }) : ghost = ghost ?? GhostLook(),
       path = path ?? [],
       super(name: name ?? type);

  @override
  LayerKind get kind => LayerKind.part;

  @override
  List<Prop> get props => Prop.layer;

  /// What it leaves: its own choice, else its kind's default (for a part
  /// that [moves], one that never leaves the original), else Ghost.
  LeaveBehind get leaves =>
      leave ??
      (moves ? partKind?.leavesMoving : partKind?.leaves) ??
      LeaveBehind.ghost;

  /// Whether its path takes it off its slot: a key with x, y or z not 0.
  bool get moves => path.any((k) => k.at.x != 0 || k.at.y != 0 || k.at.z != 0);

  /// When it leaves the glass: its [lift], or sooner if it goes on
  /// [alone] before then (alone, it has to be off the glass); stepping in,
  /// from the start (it waits off the frame).
  double get liftsAt {
    if (stepIn != null || converge != null || flowsOut != null) return 0;
    return alone == null ? lift : (alone!.at < lift ? alone!.at : lift);
  }

  @override
  (double, double) span(double duration) => (liftsAt, duration);

  @override
  bool animates(Prop prop) =>
      Prop.position.contains(prop) ? path.isNotEmpty : super.animates(prop);

  ShotPath? _route;
  String _routeOf = '';

  /// The path through [path]'s keys as they are now (rebuilt when a key
  /// has changed); null with no keys.
  ShotPath? get route {
    if (path.isEmpty) return null;
    final sig = path.map((k) => '${k.toJson()}').join('|');
    if (sig != _routeOf || _route == null) {
      _route = ShotPath([for (final k in path) k]);
      _routeOf = sig;
    }
    return _route;
  }

  /// Where the path has it at [t], in points.
  vm.Vector3 positionAt(double t) => route?.at(t) ?? vm.Vector3.zero();

  @override
  double baseAt(Prop prop, double t) => switch (prop) {
    Prop.x => positionAt(t).x,
    Prop.y => positionAt(t).y,
    Prop.z => positionAt(t).z,
    _ => super.baseAt(prop, t),
  };

  /// The path key within [tolerance] of [t], or null.
  PathKey? pathKeyAt(double t, {double tolerance = 1e-6}) {
    PathKey? best;
    var gap = double.infinity;
    for (final k in path) {
      final d = (k.t - t).abs();
      if (d <= tolerance && d < gap) {
        best = k;
        gap = d;
      }
    }
    return best;
  }

  /// Sets one axis of the position at [t]: the path key there moves, or a
  /// key is made where the path has the part now, with that axis changed.
  PathKey setPosition(
    Prop axis,
    double t,
    double value, {
    double tolerance = 1e-6,
  }) {
    var k = pathKeyAt(t, tolerance: tolerance);
    if (k == null) {
      k = PathKey(t, positionAt(t));
      path
        ..add(k)
        ..sort((a, b) => a.t.compareTo(b.t));
    }
    switch (axis) {
      case Prop.x:
        k.at = vm.Vector3(value, k.at.y, k.at.z);
      case Prop.y:
        k.at = vm.Vector3(k.at.x, value, k.at.z);
      case Prop.z:
        k.at = vm.Vector3(k.at.x, k.at.y, value);
      default:
        throw ArgumentError.value(axis, 'axis', 'not a position');
    }
    return k;
  }

  @override
  List<double> keyTimes() =>
      ({...super.keyTimes(), for (final k in path) k.t}.toList()..sort());
}

/// Words over the frame, placed from the frame's centre.
class TextLayer extends DocLayer {
  /// The words.
  String text;

  /// The type size, in the frame's points (the frame is 540 wide).
  double size;

  /// The weight, 100 to 900.
  int weight;

  /// Its face: [headline] or [body], the kit's faces for those
  /// (`ReelKit.type`), or a font family by name.
  String font;

  /// The kit's face for headlines: titles and words over the frame, unless
  /// a layer names another.
  static const headline = 'headline';

  /// The kit's face for body copy.
  static const body = 'body';

  /// The colour.
  Color color;

  /// When it is on screen, in seconds.
  double from, to;

  /// How the words move as a line: how they arrive, their accent, swaps
  /// and emphasis.
  WordsLook words;

  /// Whether they are drawn behind the phone and its parts, over the
  /// ground (`behind`): a huge soft word the component stands in front of.
  bool behind;

  /// How far the scene's phones move down (up, negative) to make room
  /// while the words show, in points; 0 for not at all.
  double push;

  /// The kit's logo it draws instead of words (`logo <name>`: one of
  /// `ReelKit.logos`), [size] points tall in [color]; null for words.
  String? logo;

  /// How the logo arrives, and when (null: when it comes on).
  LogoAppear appear;

  /// When the logo arrives, or null for when it comes on.
  double? appearAt;

  /// What it draws in place of words (the kit's icons, a clock, a curve),
  /// or null for words (or a [logo]). Its [text] holds the icons' names
  /// (`mic users`) or the curve's labels (`Spend|Say it|Done`).
  FigureKind? figure;

  /// A ring turning round an icon (`working`), or null.
  FigurePlay? working;

  /// Icons lighting in the accent one after another (`light`), or null.
  FigurePlay? light;

  /// A clock running (`run`), or null.
  FigurePlay? run;

  /// A curve drawing itself (`draw`), or null.
  FigurePlay? draw;

  /// A dashed line from the words to a layer they name (`callout`), or
  /// null.
  TargetClip? callout;

  /// A ribbon straightening into a part (`into`), or null.
  TargetClip? into;

  /// A logo docking into a part (`dock into`), or null.
  TargetClip? dock;

  /// The layer a logo grows out of (`appear from text-0`), or null.
  String? appearFrom;

  /// A text layer.
  TextLayer({
    required super.id,
    required this.text,
    String? name,
    this.size = 44,
    this.weight = 800,
    this.font = headline,
    this.color = const Color(0xFF111114),
    this.from = 0,
    this.to = double.infinity,
    this.words = const WordsLook(),
    this.behind = false,
    this.push = 0,
    this.logo,
    this.appear = LogoAppear.none,
    this.appearAt,
    this.figure,
    this.working,
    this.light,
    this.run,
    this.draw,
    this.callout,
    this.into,
    this.dock,
    this.appearFrom,
    super.visible,
    super.tracks,
    super.presets,
    super.actions,
  }) : super(name: name ?? '“$text”');

  /// The names of the kit's icons it draws, in order (empty unless it
  /// draws icons).
  List<String> get icons => figure == FigureKind.icon
      ? [
          for (final n in text.split(RegExp(r'\s+')))
            if (n.isNotEmpty) n,
        ]
      : const [];

  @override
  LayerKind get kind => LayerKind.text;

  @override
  List<Prop> get props => const [
    Prop.x,
    Prop.y,
    Prop.z,
    Prop.rotateX,
    Prop.rotateY,
    Prop.rotateZ,
    Prop.scale,
    Prop.opacity,
    Prop.tint,
    Prop.blur,
  ];

  @override
  (double, double) span(double duration) =>
      (from, to.isFinite ? to.clamp(from, duration) : duration);
}

/// The keys [tracks] hold, written as a scene file writes them: one object
/// per time and ease, holding every property keyed then,
/// `{"t": 1.2, "scale": 1.1, "opacity": 1, "ease": "spring"}`.
List<Map<String, Object?>> writeKeys(Map<Prop, PropTrack> tracks) {
  final groups = <(double, DocEase), Map<String, Object?>>{};
  for (final p in Prop.values) {
    final tr = tracks[p];
    if (tr == null) continue;
    for (final k in tr.keys) {
      final g = groups.putIfAbsent((k.t, k.ease), () => {'t': jsonNum(k.t)});
      g[p.key] = p.isColor ? colorHex(unpackColor(k.value)) : jsonNum(k.value);
    }
  }
  final out = groups.entries.toList()
    ..sort((a, b) => a.key.$1.compareTo(b.key.$1));
  return [
    for (final e in out) {...e.value, 'ease': e.key.$2.key},
  ];
}

/// Reads [writeKeys]'s objects into tracks, for the properties in
/// [allowed]. With [fill] (the first shot format's camera keys), a key
/// sets every allowed property, a missing one to its [Prop.identity] (16
/// for a camera's distance, 35 for its fov). Keys with no ease take
/// [ease].
Map<Prop, PropTrack> readKeys(
  List<Object?>? json,
  List<Prop> allowed, {
  bool fill = false,
  DocEase ease = DocEase.smooth,
}) {
  final tracks = <Prop, PropTrack>{};
  for (final raw in json ?? const <Object?>[]) {
    final j = (raw! as Map).cast<String, Object?>();
    final t = (j['t']! as num).toDouble();
    final e = DocEase.parse(j['ease'] as String?, ease);
    for (final p in allowed) {
      final v = j[p.key];
      if (v == null && !fill) continue;
      final value = switch (v) {
        null => p.identity,
        final String s => packColor(parseColorHex(s)),
        final num n => n.toDouble(),
        _ => throw FormatException('${p.key} at $t is not a number'),
      };
      tracks
          .putIfAbsent(p, () => PropTrack(p))
          .keys
          .add(DocKey(t, value, ease: e));
    }
  }
  for (final tr in tracks.values) {
    tr.sort();
  }
  return tracks;
}

/// [v] as a scene file writes it: a whole number without its `.0`, else
/// rounded to a millionth.
num jsonNum(double v) {
  final r = (v * 1e6).round() / 1e6;
  return r == r.roundToDouble() ? r.round() : r;
}
