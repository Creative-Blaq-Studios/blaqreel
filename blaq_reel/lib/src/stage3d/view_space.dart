// Screen points and 3D, both ways, under one camera: what the editor's
// handles need to turn a drag on the viewport into a move in the scene.
//
// [ViewSpace] is the camera over a view of some size: where a world point
// lands on it (the same projection flutter_scene renders and the live
// layers are painted through), and the ray back out through a point on it,
// met with a line or a plane. [LayerSpace] is a layer's own space: its
// position values (points: x right, y down, z toward the viewer) to world
// units and back, and the axes its turns are made about.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:vector_math/vector_math.dart' as vm;

import 'geometry.dart' show stageUnitsPerPoint;
import 'phone_model.dart' show PhoneSpec;
import 'stage_camera.dart';

/// A ray out of the camera: from [origin] along the unit [direction].
class ViewRay {
  /// A ray.
  const ViewRay(this.origin, this.direction);

  /// Where it starts (on the near plane).
  final vm.Vector3 origin;

  /// Which way it goes, unit length.
  final vm.Vector3 direction;

  /// The point [s] world units along it.
  vm.Vector3 at(double s) => origin + direction * s;
}

/// [camera] over a view of [viewport] logical points.
class ViewSpace {
  /// The camera over a view.
  ViewSpace(this.camera, this.viewport);

  /// The camera.
  final StageCamera camera;

  /// The view's size, in its points.
  final ui.Size viewport;

  late final vm.Matrix4 _vp = camera.viewProjection(viewport);
  late final vm.Matrix4 _inverse = vm.Matrix4.inverted(_vp);

  /// Where the eye is.
  vm.Vector3 get eye => camera.eye;

  /// Which way the camera looks, unit length.
  vm.Vector3 get forward => (camera.target - camera.eye).normalized();

  /// Where [world] lands on the view, in its points (origin top-left, y
  /// down), or null at or behind the eye. The very projection the 3D layer
  /// draws with, so a mark here sits on what is drawn there.
  ui.Offset? project(vm.Vector3 world) {
    final c = _vp.transform(vm.Vector4(world.x, world.y, world.z, 1));
    if (c.w <= 1e-9) return null;
    return ui.Offset(
      (c.x / c.w + 1) / 2 * viewport.width,
      (1 - c.y / c.w) / 2 * viewport.height,
    );
  }

  /// How many world units one of the view's points spans at [world]'s
  /// depth: a handle drawn this many units per point keeps its size on
  /// screen wherever it is.
  double unitsPerPoint(vm.Vector3 world) {
    final depth = math.max((world - eye).dot(forward), 1e-3);
    return 2 * depth * math.tan(camera.fovY / 2) / viewport.height;
  }

  /// The ray from the eye through [point] on the view.
  ViewRay ray(ui.Offset point) {
    final x = point.dx / viewport.width * 2 - 1;
    final y = 1 - point.dy / viewport.height * 2;
    vm.Vector3 unproject(double z) {
      final v = _inverse.transform(vm.Vector4(x, y, z, 1));
      return vm.Vector3(v.x / v.w, v.y / v.w, v.z / v.w);
    }

    final near = unproject(0);
    final far = unproject(0.5);
    return ViewRay(near, (far - near).normalized());
  }

  /// Where the ray through [point] meets the plane through [through] with
  /// [normal]; null when it runs along the plane or meets it behind.
  vm.Vector3? onPlane(ui.Offset point, vm.Vector3 through, vm.Vector3 normal) {
    final r = ray(point);
    final n = normal.normalized();
    final d = r.direction.dot(n);
    if (d.abs() < 1e-6) return null;
    final s = (through - r.origin).dot(n) / d;
    if (s < 0) return null;
    return r.at(s);
  }

  /// Where the ray through [point] meets the plane through [through] that
  /// faces the camera: a drag with no axis chosen moves in this plane.
  vm.Vector3? facing(ui.Offset point, vm.Vector3 through) =>
      onPlane(point, through, forward);

  /// How far along the line from [origin] along [direction] (in units of
  /// [direction]'s own length) the point nearest the ray through [point]
  /// lies; null when the line runs nearly along the ray (seen end on, it
  /// has no nearest point to speak of).
  double? alongLine(ui.Offset point, vm.Vector3 origin, vm.Vector3 direction) {
    final len = direction.length;
    if (len < 1e-12) return null;
    final d = direction / len;
    final r = ray(point);
    final b = d.dot(r.direction);
    final denom = 1 - b * b;
    if (denom < 1e-4) return null;
    final w0 = origin - r.origin;
    final s = (b * r.direction.dot(w0) - d.dot(w0)) / denom;
    return s / len;
  }
}

/// A layer's own space: its position values to world units and back, and
/// the axes its rotation values turn it about.
///
/// Position values are points: x right, y down the screen, z toward the
/// viewer (for a part, its height above the glass). The map is affine:
/// `world = origin + axes · p`.
class LayerSpace {
  /// A space.
  LayerSpace({
    required this.origin,
    required this.axes,
    required vm.Matrix3 turnFrame,
    List<double> turnSense = const [1, 1, 1],
  }) : _inverse = vm.Matrix3.copy(axes)..invert() {
    for (var k = 0; k < 3; k++) {
      final n = turnFrame.getColumn(k);
      turnAxes.add(n.normalized());
      // Which way a positive value turns, as seen about the axis in world
      // space: through the frame (which may be mirrored) and the value's
      // own sign.
      final a = turnFrame.getColumn((k + 1) % 3);
      final b = turnFrame.transformed(
        _turn(k, 1e-3).transformed(_unit((k + 1) % 3)),
      );
      turnSigns.add(a.cross(b).dot(n).sign * turnSense[k]);
    }
  }

  /// A part [slot] (screen points) on a phone placed by [phone] (its node's
  /// global transform), as the stage places it: the slot's centre moved by
  /// x and y, lifted z points off the glass. It turns about its own axes on
  /// the glass (x right, y down, z into the screen).
  factory LayerSpace.part({
    required vm.Matrix4 phone,
    required PhoneSpec spec,
    required ui.Rect slot,
  }) {
    const u = stageUnitsPerPoint;
    final c = slot.center;
    final o = phone.transformed3(
      vm.Vector3(
        (c.dx - spec.screen.width / 2) * u,
        (spec.screen.height / 2 - c.dy) * u,
        -0.2 * u,
      ),
    );
    final g = phone.getRotation();
    final axes = g.clone()..multiply(_diag(u, -u, -u));
    final turns = g.clone()..multiply(_diag(1, -1, 1));
    return LayerSpace(origin: o, axes: axes, turnFrame: turns);
  }

  /// The phone itself: its position moves its node (x right, y up and z
  /// toward the camera in world units), its turns are about the world's
  /// axes (y and z the other way round, as the stage turns it).
  factory LayerSpace.phone() {
    const u = stageUnitsPerPoint;
    return LayerSpace(
      origin: vm.Vector3.zero(),
      axes: _diag(u, -u, -u),
      turnFrame: vm.Matrix3.identity(),
      turnSense: const [1, -1, -1],
    );
  }

  /// The world point of position zero.
  final vm.Vector3 origin;

  /// Position values to world units: its columns are the world vectors of
  /// one point along x, y and z.
  final vm.Matrix3 axes;
  final vm.Matrix3 _inverse;

  /// The unit world axis each rotation value (x, y, z) turns about.
  final turnAxes = <vm.Vector3>[];

  /// For each rotation value, +1 when a positive value turns it the right-
  /// handed way about [turnAxes]' axis, else -1.
  final turnSigns = <double>[];

  /// The world point of position [p].
  vm.Vector3 world(vm.Vector3 p) => origin + axes.transformed(p);

  /// The position at world point [w].
  vm.Vector3 local(vm.Vector3 w) => _inverse.transformed(w - origin);

  /// A world offset as a change of position.
  vm.Vector3 localDelta(vm.Vector3 worldDelta) =>
      _inverse.transformed(worldDelta);

  /// The world vector of a change of position [p].
  vm.Vector3 worldDelta(vm.Vector3 p) => axes.transformed(p);

  static vm.Vector3 _unit(int k) =>
      vm.Vector3(k == 0 ? 1 : 0, k == 1 ? 1 : 0, k == 2 ? 1 : 0);

  static vm.Matrix3 _diag(double a, double b, double c) =>
      vm.Matrix3(a, 0, 0, 0, b, 0, 0, 0, c);

  static vm.Matrix3 _turn(int k, double a) => switch (k) {
    0 => vm.Matrix3.rotationX(a),
    1 => vm.Matrix3.rotationY(a),
    _ => vm.Matrix3.rotationZ(a),
  };
}
