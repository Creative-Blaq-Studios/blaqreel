import 'dart:math' as math;
import 'dart:ui';

import 'package:blaq_reel/stage3d.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;
import 'package:vector_math/vector_math_64.dart' as vm64;

void main() {
  // The phone's glass, as the shot places its screen layer.
  final phone = vm.Matrix4.identity();
  final screenToPhone = vm.Matrix4.identity()
    ..setTranslationRaw(-393 / 2 * 0.01, 852 / 2 * 0.01, -0.2 * 0.01)
    ..scaleByVector3(vm.Vector3(0.01, -0.01, 0.01));
  final layer = mul([phone, screenToPhone]);
  const viewport = Size(540, 960);
  final corners = [
    Offset.zero,
    const Offset(393, 0),
    const Offset(0, 852),
    const Offset(393, 852),
    const Offset(196, 140),
  ];

  Offset paint(vm64.Matrix4 m, Offset p) {
    final v = m.transform(vm64.Vector4(p.dx, p.dy, 0, 1));
    return Offset(v.x / v.w, v.y / v.w);
  }

  test(
    'given a layer on the glass, when its homography is scaled to w = 1 at '
    'its centre, then every point still lands where flutter_scene draws it',
    () {
      for (final (yaw, pitch, distance) in [
        (-40.0, 24.0, 30.0),
        (-22.0, 8.0, 22.5),
        (35.0, -15.0, 16.0),
      ]) {
        final camera = StageCamera(
          yaw: yaw * math.pi / 180,
          pitch: pitch * math.pi / 180,
          distance: distance,
          targetX: 0.15,
          targetY: 0.9,
        );
        final plain = camera.layerTransform(viewport, layer);
        final scaled = camera.layerTransform(
          viewport,
          layer,
          centre: const Offset(196.5, 426),
        );
        // w is 1 at the centre, so the engine reads the true local scale.
        final c = scaled.transform(vm64.Vector4(196.5, 426, 0, 1));
        expect(c.w, closeTo(1, 1e-9));
        for (final p in corners) {
          final world = layer.transformed3(vm.Vector3(p.dx, p.dy, 0));
          final drawn = camera.project(world, viewport)!;
          expect((paint(scaled, p) - drawn).distance, lessThan(0.01));
          expect((paint(scaled, p) - paint(plain, p)).distance, lessThan(1e-6));
        }
      }
    },
  );
}
