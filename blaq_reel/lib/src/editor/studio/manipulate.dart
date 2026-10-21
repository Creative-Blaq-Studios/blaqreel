// Direct manipulation on the viewport, as geometry and edits, with no
// widgets: the 3-axis handle on the selected layer, the marks on a part's
// path (its keys and their bend handles), and the drags that turn pointer
// moves into keyframe edits through the EditorController. The viewport
// draws and hit-tests what is here; the tests drive the drags directly.
import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:vector_math/vector_math.dart' as vm;

import '../../doc/layers.dart';
import '../../doc/path.dart';
import '../../doc/prop.dart';
import '../../stage3d/view_space.dart';
import 'controller.dart';

/// A piece of the 3-axis handle.
enum GizmoPart {
  /// The red arrow: along x.
  moveX,

  /// The green arrow: along y (it points up the screen, the way y falls).
  moveY,

  /// The blue arrow: along z, toward the viewer.
  moveZ,

  /// The red ring: turning about x.
  turnX,

  /// The green ring: turning about y.
  turnY,

  /// The blue ring: turning about z.
  turnZ,

  /// The corner square: size.
  scale;

  /// Which axis it works along or about (0 x, 1 y, 2 z); -1 for size.
  int get axis => switch (this) {
    moveX || turnX => 0,
    moveY || turnY => 1,
    moveZ || turnZ => 2,
    scale => -1,
  };

  /// Whether it is an arrow.
  bool get moves => this == moveX || this == moveY || this == moveZ;

  /// Whether it is a ring.
  bool get turns => this == turnX || this == turnY || this == turnZ;
}

/// The 3-axis handle on a layer, as the camera sees it: in true
/// perspective, centred on the layer's drawn position, the same size on
/// screen wherever the layer is.
class Gizmo {
  /// The handle for a layer at [position] (its drawn position, points) in
  /// [space], seen through [view]. [size] is its arrows' length on the
  /// view, in points.
  Gizmo(this.view, this.space, this.position, {this.size = 80});

  /// The camera over the view.
  final ViewSpace view;

  /// The layer's space.
  final LayerSpace space;

  /// Where the layer is drawn, in its points.
  final vm.Vector3 position;

  /// How long the arrows are on the view, in its points.
  final double size;

  /// The direction of each arrow in the layer's own points: x right, y up
  /// the screen (its value falls), z toward the viewer.
  static final directions = [
    vm.Vector3(1, 0, 0),
    vm.Vector3(0, -1, 0),
    vm.Vector3(0, 0, 1),
  ];

  /// The handle's centre, in world units.
  late final vm.Vector3 centre = space.world(position);

  /// Its centre on the view.
  late final Offset? centreOnView = view.project(centre);

  /// Its arrows' length, in world units.
  late final double length = size * view.unitsPerPoint(centre);

  /// Arrow [k]'s unit world direction.
  vm.Vector3 arrow(int k) => space.worldDelta(directions[k]).normalized();

  /// Where arrow [k]'s tip lands on the view.
  Offset? tip(int k) => view.project(centre + arrow(k) * length);

  /// How long arrow [k] looks on the view, in its points (short when it
  /// points at the camera).
  double seenLength(int k) {
    final a = centreOnView, b = tip(k);
    return a == null || b == null ? 0 : (b - a).distance;
  }

  /// The ring for turning about axis [k], on the view: [n] points round a
  /// circle in the plane across that axis.
  List<Offset> ring(int k, {int n = 72}) {
    final axis = space.turnAxes[k];
    final (u, v) = _basis(axis);
    final r = length * 0.72;
    final out = <Offset>[];
    for (var i = 0; i <= n; i++) {
      final a = 2 * math.pi * i / n;
      final p = view.project(centre + (u * math.cos(a) + v * math.sin(a)) * r);
      if (p != null) out.add(p);
    }
    return out;
  }

  /// For each of [ring]'s points, whether it is on the near half (the half
  /// toward the eye), so the far half can be drawn fainter.
  List<bool> ringNear(int k, {int n = 72}) {
    final axis = space.turnAxes[k];
    final (u, v) = _basis(axis);
    final toEye = view.eye - centre;
    return [
      for (var i = 0; i <= n; i++)
        (u * math.cos(2 * math.pi * i / n) + v * math.sin(2 * math.pi * i / n))
                .dot(toEye) >=
            0,
    ];
  }

  /// The size square, on the view: between the x and y arrows.
  Offset? get scaleCorner =>
      view.project(centre + (arrow(0) + arrow(1)) * (length * 0.42));

  /// Which piece of the handle is at [p] on the view, if any: the square,
  /// then the arrows, then (unless [rings] is false) the rings.
  GizmoPart? hit(Offset p, {double slop = 7, bool rings = true}) {
    final c = centreOnView;
    if (c == null) return null;
    final sq = scaleCorner;
    if (sq != null &&
        (p.dx - sq.dx).abs() <= slop &&
        (p.dy - sq.dy).abs() <= slop) {
      return GizmoPart.scale;
    }
    // Arrows, nearest first; an arrow seen end on is a dot at the centre.
    GizmoPart? best;
    var gap = slop;
    for (var k = 0; k < 3; k++) {
      final t = tip(k);
      if (t == null) continue;
      final d = seenLength(k) < 10
          ? (p - c).distance - 4
          : _toSegment(p, c + (t - c) * 0.18, t);
      if (d < gap) {
        gap = d;
        best = GizmoPart.values[k];
      }
    }
    if (best != null || !rings) return best;
    gap = slop - 1;
    for (var k = 0; k < 3; k++) {
      final r = ring(k, n: 48);
      for (var i = 0; i + 1 < r.length; i++) {
        final d = _toSegment(p, r[i], r[i + 1]);
        if (d < gap) {
          gap = d;
          best = GizmoPart.values[3 + k];
        }
      }
    }
    return best;
  }

  static (vm.Vector3, vm.Vector3) _basis(vm.Vector3 n) {
    final a = n.x.abs() < 0.9 ? vm.Vector3(1, 0, 0) : vm.Vector3(0, 1, 0);
    final u = n.cross(a).normalized();
    final v = n.cross(u).normalized();
    return (u, v);
  }
}

/// How far [p] is from the segment [a]–[b].
double _toSegment(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
  if (len2 < 1e-9) return (p - a).distance;
  final u = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len2).clamp(0.0, 1.0);
  return (p - (a + ab * u)).distance;
}

/// One bend handle on a part's path: key [key]'s handle out of it ([out])
/// or into it, [vector] from the key (in points). A *ghost* handle is not
/// in the document yet: it sits a third of the way to the neighbouring
/// key, where a handle leaves the path as it is, and dragging it makes it
/// real.
class BendMark {
  /// A handle.
  const BendMark(this.key, this.out, this.vector, {this.ghost = false});

  /// Which key, by its place in the path.
  final int key;

  /// The handle out of the key (else the one into it).
  final bool out;

  /// From the key, in points.
  final vm.Vector3 vector;

  /// Whether it is only offered, not yet in the document.
  final bool ghost;
}

/// The handles on [part]'s path: out of every key but the last, into
/// every key but the first.
List<BendMark> bendMarks(PartLayer part) {
  final keys = part.path;
  final out = <BendMark>[];
  if (keys.length < 2) return out;
  for (var i = 0; i < keys.length; i++) {
    final k = keys[i];
    final has = k.handle != null || k.inHandle != null || k.outHandle != null;
    if (i > 0) {
      final v = has && (k.handle != null || k.inHandle != null)
          ? k.arriving
          : null;
      out.add(
        v != null
            ? BendMark(i, false, v)
            : BendMark(i, false, (keys[i - 1].at - k.at) / 3, ghost: true),
      );
    }
    if (i + 1 < keys.length) {
      final v = has && (k.handle != null || k.outHandle != null)
          ? k.leaving
          : null;
      out.add(
        v != null
            ? BendMark(i, true, v)
            : BendMark(i, true, (keys[i + 1].at - k.at) / 3, ghost: true),
      );
    }
  }
  return out;
}

/// A drag in progress on the viewport. Every drag is one undo step.
abstract class ViewDrag {
  /// A drag that edits through [ctrl].
  ViewDrag(this.ctrl) {
    ctrl.beginEdit();
  }

  /// The editor.
  final EditorController ctrl;

  /// The pointer has moved to [p] (the view's points); [alt] while Alt is
  /// held.
  void update(Offset p, {bool alt = false});

  /// The pointer is up.
  void end() => ctrl.endEdit();
}

/// A position value kept to whole points, as a hand would set it.
vm.Vector3 _whole(vm.Vector3 p) =>
    vm.Vector3(p.x.roundToDouble(), p.y.roundToDouble(), p.z.roundToDouble());

/// Dragging an arrow: the layer moves along that one axis, keyed at the
/// playhead. The pointer is followed exactly (the nearest point on the
/// axis to the ray under it), or, with the axis seen end on, by how far it
/// goes up or down the view.
class MoveAlong extends ViewDrag {
  /// Moving [layer] along [gizmo]'s arrow [axis], the pointer down at [p0].
  MoveAlong(super.ctrl, this.layer, this.gizmo, this.axis, Offset p0)
    : _p0 = p0,
      _start = ctrl.positionOf(layer) {
    _dir = gizmo.space.worldDelta(Gizmo.directions[axis]);
    _s0 = gizmo.seenLength(axis) < 10
        ? null
        : gizmo.view.alongLine(p0, gizmo.centre, _dir);
  }

  /// The layer moved.
  final DocLayer layer;

  /// The handle as it was when the drag began.
  final Gizmo gizmo;

  /// Which arrow.
  final int axis;
  final Offset _p0;
  final vm.Vector3 _start;
  late final vm.Vector3 _dir;
  late final double? _s0;

  @override
  void update(Offset p, {bool alt = false}) {
    double? along;
    final s0 = _s0;
    if (s0 != null) {
      final s = gizmo.view.alongLine(p, gizmo.centre, _dir);
      if (s != null) along = s - s0;
    }
    // End on: up the view is toward the viewer.
    along ??=
        -(p - _p0).dy * gizmo.view.unitsPerPoint(gizmo.centre) / _dir.length;
    ctrl.placeAt(layer, _whole(_start + Gizmo.directions[axis] * along));
  }
}

/// Dragging something in the plane through it that faces the camera:
/// [onMove] is given how far it has moved, in the layer's points.
class MoveFacing extends ViewDrag {
  /// A drag of the point [through] (world units) in [space], seen through
  /// [view], the pointer down at [p0].
  MoveFacing(
    super.ctrl,
    this.view,
    this.space,
    vm.Vector3 through,
    Offset p0,
    this.onMove,
  ) : _through = through,
      _w0 = view.facing(p0, through);

  /// The camera.
  final ViewSpace view;

  /// The space the move is measured in.
  final LayerSpace space;

  /// Told the move so far, in the layer's points.
  final void Function(vm.Vector3 delta, bool alt) onMove;
  final vm.Vector3 _through;
  final vm.Vector3? _w0;

  @override
  void update(Offset p, {bool alt = false}) {
    final w0 = _w0;
    final w = view.facing(p, _through);
    if (w0 == null || w == null) return;
    onMove(space.localDelta(w - w0), alt);
  }

  /// Dragging the layer itself at the playhead: the key there moves, or
  /// one is made.
  static MoveFacing layer(
    EditorController ctrl,
    DocLayer layer,
    Gizmo gizmo,
    Offset p0,
  ) {
    final start = ctrl.positionOf(layer);
    return MoveFacing(
      ctrl,
      gizmo.view,
      gizmo.space,
      gizmo.centre,
      p0,
      (d, _) => ctrl.placeAt(layer, _whole(start + d)),
    );
  }

  /// Dragging key [key] of [part]'s path: it moves in 3D, its time stays.
  static MoveFacing key(
    EditorController ctrl,
    PartLayer part,
    PathKey key,
    ViewSpace view,
    LayerSpace space,
    Offset p0,
  ) {
    final start = key.at.clone();
    return MoveFacing(
      ctrl,
      view,
      space,
      space.world(start),
      p0,
      (d, _) => ctrl.movePathKey(part, key, _whole(start + d)),
    );
  }

  /// Dragging bend handle [mark] of [part]'s path.
  static MoveFacing bend(
    EditorController ctrl,
    PartLayer part,
    BendMark mark,
    ViewSpace view,
    LayerSpace space,
    Offset p0,
  ) {
    final at = part.path[mark.key].at;
    final start = mark.vector.clone();
    return MoveFacing(
      ctrl,
      view,
      space,
      space.world(at + start),
      p0,
      (d, alt) => ctrl.bend(
        part,
        mark.key,
        out: mark.out,
        handle: _whole(start + d),
        split: alt,
      ),
    );
  }
}

/// Dragging a ring: the layer turns about that axis, keyed at the
/// playhead, by the angle the pointer sweeps round the handle's centre.
class TurnAbout extends ViewDrag {
  /// Turning [layer] with [gizmo]'s ring [axis], the pointer down at [p0].
  TurnAbout(super.ctrl, this.layer, this.gizmo, this.axis, Offset p0)
    : _start = layer.baseAt(
        const [Prop.rotateX, Prop.rotateY, Prop.rotateZ][axis],
        ctrl.t,
      ) {
    final n = gizmo.space.turnAxes[axis];
    final toEye = (gizmo.view.eye - gizmo.centre).normalized();
    _facing = n.dot(toEye);
    _last = _angle(p0);
  }

  /// The layer turned.
  final DocLayer layer;

  /// The handle as it was when the drag began.
  final Gizmo gizmo;

  /// Which ring.
  final int axis;
  final double _start;
  late final double _facing;
  late double _last;
  double _swept = 0;

  /// The pointer's angle round the centre: in the ring's own plane when it
  /// is seen open enough, else on the view.
  double? _angleInPlane(Offset p) {
    final n = gizmo.space.turnAxes[axis];
    final w = gizmo.view.onPlane(p, gizmo.centre, n);
    if (w == null) return null;
    final (u, v) = Gizmo._basis(n);
    final d = w - gizmo.centre;
    return math.atan2(d.dot(v), d.dot(u));
  }

  double _angle(Offset p) {
    if (_facing.abs() > 0.2) {
      final a = _angleInPlane(p);
      if (a != null) return a;
    }
    final c = gizmo.centreOnView ?? p;
    // On the view y runs down, so a growing angle is clockwise as seen;
    // about an axis toward the eye that is the negative way round.
    final a = math.atan2(p.dy - c.dy, p.dx - c.dx);
    return _facing >= 0 ? -a : a;
  }

  @override
  void update(Offset p, {bool alt = false}) {
    final a = _angle(p);
    var d = a - _last;
    while (d > math.pi) {
      d -= 2 * math.pi;
    }
    while (d < -math.pi) {
      d += 2 * math.pi;
    }
    _swept += d;
    _last = a;
    final degrees = _swept * 180 / math.pi * gizmo.space.turnSigns[axis];
    ctrl.turnTo(layer, axis, (_start + degrees).roundToDouble());
  }
}

/// Dragging the corner square: the layer's size, keyed at the playhead,
/// by how much nearer or further from the centre the pointer is.
class ScaleBy extends ViewDrag {
  /// Sizing [layer] with [gizmo]'s square, the pointer down at [p0].
  ScaleBy(super.ctrl, this.layer, this.gizmo, Offset p0)
    : _start = layer.baseAt(Prop.scale, ctrl.t),
      _r0 = math.max(((gizmo.centreOnView ?? p0) - p0).distance, 4);

  /// The layer sized.
  final DocLayer layer;

  /// The handle as it was when the drag began.
  final Gizmo gizmo;
  final double _start, _r0;

  @override
  void update(Offset p, {bool alt = false}) {
    final r = ((gizmo.centreOnView ?? p) - p).distance;
    final s = (_start * r / _r0 * 100).roundToDouble() / 100;
    ctrl.scaleTo(layer, s);
  }
}

/// Dragging empty space: the view camera orbits (never the shot's).
class OrbitView extends ViewDrag {
  /// An orbit, the pointer down at [p0].
  OrbitView(super.ctrl, Offset p0) : _last = p0;
  Offset _last;

  /// Degrees per point of drag.
  static const speed = 0.35;

  @override
  void update(Offset p, {bool alt = false}) {
    final d = p - _last;
    _last = p;
    ctrl.orbitView(-d.dx * speed, d.dy * speed);
  }
}
