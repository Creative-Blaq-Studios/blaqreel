import 'dart:math' as math;
import 'dart:ui';

import 'package:blaq_reel/stage3d.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// The cameras the tests look through: the step-1 shot's two keys, one
/// from below on the other side, and one straight in front.
final cameras = [
  for (final (yaw, pitch, distance) in [
    (-40.0, 24.0, 30.0),
    (-22.0, 8.0, 22.5),
    (35.0, -15.0, 16.0),
    (0.0, 0.0, 16.0),
  ])
    StageCamera(
      yaw: yaw * math.pi / 180,
      pitch: pitch * math.pi / 180,
      distance: distance,
      targetX: 0.15,
      targetY: 0.9,
    ),
];

const viewport = Size(540, 960);
const spec = PhoneSpec();
const slot = Rect.fromLTWH(18, 120, 357, 98);

/// The phone turned and moved a little, so nothing lines up by luck.
final phone = vm.Matrix4.translationValues(0.3, -0.2, 0.4)
  ..rotateY(0.3)
  ..rotateX(-0.15);

/// Where the stage draws a part's centre with its path at [p]: its slot
/// moved by p's x and y, p's z off the glass (PhoneModel.rectToWorld).
vm.Vector3 stagePlaces(vm.Matrix4 phone, vm.Vector3 p) {
  const u = stageUnitsPerPoint;
  final lift = 0.2 + p.z;
  final screenToPhone = vm.Matrix4.identity()
    ..setTranslationRaw(
      -spec.screen.width / 2 * u,
      spec.screen.height / 2 * u,
      -lift * u,
    )
    ..scaleByVector3(vm.Vector3(u, -u, u));
  final rect = vm.Matrix4.translationValues(slot.left + p.x, slot.top + p.y, 0);
  final m = phone.clone()
    ..multiply(screenToPhone)
    ..multiply(rect);
  return m.transformed3(vm.Vector3(slot.width / 2, slot.height / 2, 0));
}

double distanceToRay(ViewRay r, vm.Vector3 w) {
  final v = w - r.origin;
  return (v - r.direction * v.dot(r.direction)).length;
}

void main() {
  group('ViewSpace', () {
    test('given a world point, when it is projected, then it lands where '
        'flutter_scene draws it', () {
      for (final camera in cameras) {
        final view = ViewSpace(camera, viewport);
        for (final w in [
          vm.Vector3(0, 0, 0),
          vm.Vector3(1.9, 4.2, 0),
          vm.Vector3(-1.5, -3, -1.2),
        ]) {
          final mine = view.project(w)!;
          final theirs = camera.project(w, viewport)!;
          expect((mine - theirs).distance, lessThan(1e-3));
        }
      }
    });

    test('given a point on the view, when its ray is cast, then the ray '
        'passes through the world point drawn there', () {
      for (final camera in cameras) {
        final view = ViewSpace(camera, viewport);
        for (final w in [vm.Vector3(0.2, 1, -0.5), vm.Vector3(-1.9, -4, 0.3)]) {
          final r = view.ray(view.project(w)!);
          expect(distanceToRay(r, w), lessThan(2e-3));
          // It runs away from the eye.
          expect(r.direction.dot(view.forward), greaterThan(0));
        }
      }
    });

    test('given a point drawn on the view, when it is met with the plane '
        'that faces the camera through it, then the same point comes back', () {
      for (final camera in cameras) {
        final view = ViewSpace(camera, viewport);
        final w = vm.Vector3(0.4, 1.3, -1.7);
        final back = view.facing(view.project(w)!, w)!;
        expect((back - w).length, lessThan(2e-3));
      }
    });

    test('given a point along a line, when the pointer is over it, then '
        'alongLine says how far along the line it is', () {
      for (final camera in cameras) {
        final view = ViewSpace(camera, viewport);
        final o = vm.Vector3(0.1, 0.5, -0.3);
        for (final d in [vm.Vector3(0.01, 0, 0), vm.Vector3(0, -0.01, 0)]) {
          final s = view.alongLine(view.project(o + d * 80)!, o, d)!;
          expect(s, closeTo(80, 0.2));
        }
      }
    });

    test('given a line seen end on, when the pointer is over it, then '
        'alongLine has no answer', () {
      final camera = cameras.last;
      final view = ViewSpace(camera, viewport);
      final o = camera.target;
      expect(view.alongLine(view.project(o)!, o, view.forward), isNull);
    });

    test('given a handle sized by unitsPerPoint, when it is projected, then '
        'it is that many points long on the view', () {
      for (final camera in cameras) {
        final view = ViewSpace(camera, viewport);
        final w = vm.Vector3(0.2, 0.8, -0.6);
        final across = view.forward.cross(vm.Vector3(0, 1, 0)).normalized();
        final a = view.project(w)!;
        final b = view.project(w + across * (80 * view.unitsPerPoint(w)))!;
        expect((b - a).distance, closeTo(80, 1.5));
      }
    });
  });

  group('LayerSpace', () {
    test('given a part on a turned phone, when a path point goes to world '
        'and back, then it lands where the stage draws it and returns', () {
      final space = LayerSpace.part(phone: phone, spec: spec, slot: slot);
      for (final p in [
        vm.Vector3.zero(),
        vm.Vector3(-40, -110, 170),
        vm.Vector3(30, -200, 230),
      ]) {
        final w = space.world(p);
        expect((w - stagePlaces(phone, p)).length, lessThan(1e-5));
        expect((space.local(w) - p).length, lessThan(5e-3));
      }
    });

    test('given a part on the glass, when its z grows, then it comes toward '
        'a camera in front of the phone', () {
      final space = LayerSpace.part(
        phone: vm.Matrix4.identity(),
        spec: spec,
        slot: slot,
      );
      final eye = cameras.last.eye;
      final near = (space.world(vm.Vector3(0, 0, 100)) - eye).length;
      final far = (space.world(vm.Vector3.zero()) - eye).length;
      expect(near, lessThan(far));
      // And y down the screen is down the world.
      expect(space.worldDelta(vm.Vector3(0, 1, 0)).y, lessThan(0));
    });

    test('given a part turned the way the stage turns it, when the turn is '
        'measured about its axis, then turnSigns gives its sign', () {
      final space = LayerSpace.part(phone: phone, spec: spec, slot: slot);
      // The stage's frame for turns: the rect's own axes on the glass.
      final g = phone.getRotation();
      final frame = g.clone()..multiply(vm.Matrix3(1, 0, 0, 0, -1, 0, 0, 0, 1));
      for (var k = 0; k < 3; k++) {
        const a = 0.4;
        final turn = switch (k) {
          0 => vm.Matrix3.rotationX(a),
          1 => vm.Matrix3.rotationY(a),
          _ => vm.Matrix3.rotationZ(a),
        };
        final e = vm.Vector3.zero()..[(k + 1) % 3] = 1;
        final before = frame.transformed(e);
        final after = frame.transformed(turn.transformed(e));
        final n = space.turnAxes[k];
        final measured = math.atan2(
          before.cross(after).dot(n),
          before.dot(after),
        );
        expect(measured, closeTo(a * space.turnSigns[k], 1e-4));
      }
    });

    test('given the phone, when its position goes to world, then x is right, '
        'y down and z toward the camera, in world units', () {
      final space = LayerSpace.phone();
      final w = space.world(vm.Vector3(100, 50, 20));
      expect(w.x, closeTo(1, 1e-6));
      expect(w.y, closeTo(-0.5, 1e-6));
      expect(w.z, closeTo(-0.2, 1e-6));
      // The stage turns it by -y and -z about the world's axes.
      expect(space.turnSigns, [1, -1, -1]);
    });
  });
}
