// One camera for both renderers: flutter_scene draws the 3D phone through
// it, and the same view x projection, followed by the viewport mapping, is
// the Matrix4 a live Flutter layer is painted through.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;
import 'package:vector_math/vector_math_64.dart' as vm64;

import 'geometry.dart' show mul;

/// An orbiting stage camera: it looks at [target] from [distance] away,
/// turned [yaw] about the vertical and tilted [pitch] above it.
///
/// Yaw 0, pitch 0 is straight in front of the phone (the camera on the -z
/// side, looking along +z, the engine's default placement).
class StageCamera {
  /// A camera.
  const StageCamera({
    this.yaw = 0,
    this.pitch = 0,
    this.distance = 16,
    this.fovY = 35 * math.pi / 180,
    this.targetX = 0,
    this.targetY = 0,
    this.targetZ = 0,
  });

  /// Turn about the vertical axis through [target], in radians. Positive
  /// swings the camera to the phone's right.
  final double yaw;

  /// Tilt above the target, in radians.
  final double pitch;

  /// From the eye to the target, in world units (1 = 100 pt).
  final double distance;

  /// The vertical field of view, in radians.
  final double fovY;

  /// The point looked at.
  final double targetX, targetY, targetZ;

  /// The point looked at.
  vm.Vector3 get target => vm.Vector3(targetX, targetY, targetZ);

  /// Where the eye is.
  vm.Vector3 get eye =>
      target +
      vm.Vector3(
            math.sin(yaw) * math.cos(pitch),
            math.sin(pitch),
            -math.cos(yaw) * math.cos(pitch),
          ) *
          distance;

  /// The flutter_scene camera the 3D layer renders with.
  PerspectiveCamera get sceneCamera => PerspectiveCamera(
    fovRadiansY: fovY,
    position: eye,
    target: target,
    fovNear: 0.5,
    fovFar: 200,
  );

  /// World to clip space for a view of [viewport] logical pixels: the very
  /// function flutter_scene renders and picks through
  /// (`Camera.getViewTransform`), so the two cannot disagree in x and y.
  vm.Matrix4 viewProjection(ui.Size viewport) =>
      sceneCamera.getViewTransform(viewport);

  /// Clip space to the view's logical pixels (origin top-left, y down), in
  /// homogeneous form: Flutter divides by w when it paints.
  static vm.Matrix4 clipToViewport(ui.Size viewport) {
    final w = viewport.width, h = viewport.height;
    // x_px * w_c = (x_c + w_c) * W/2 ;  y_px * w_c = (w_c - y_c) * H/2.
    // The z row is left zero: the layer is flat and Flutter's z is unused.
    return vm.Matrix4(
      w / 2,
      0,
      0,
      0, // column 0
      0,
      -h / 2,
      0,
      0, // column 1
      0,
      0,
      0,
      0, // column 2
      w / 2,
      h / 2,
      0,
      1, // column 3
    );
  }

  /// The Matrix4 to paint a live layer through so it lands where the 3D
  /// renderer draws [layerToWorld]'s plane: the layer's own logical points
  /// (origin top-left, y down) to the view's logical pixels.
  ///
  /// Use it as `Transform(transform: ...)` on a widget whose top-left sits at
  /// the scene view's top-left.
  ///
  /// The homography is scaled so that w is 1 at [centre] (the layer's own
  /// point; its origin if not given). That changes nothing about where any
  /// point lands (x and y are divided by w), but the engine sizes blurs,
  /// shadows and glyph rasters from the matrix's scale *before* that divide:
  /// left at w ≈ the camera's distance, every `BoxShadow`, `ImageFiltered`
  /// and `MaskFilter` blur in the layer came out about that many times too
  /// wide, and text was rasterised that much too large.
  vm64.Matrix4 layerTransform(
    ui.Size viewport,
    vm.Matrix4 layerToWorld, {
    ui.Offset centre = ui.Offset.zero,
  }) {
    final m = mul([
      clipToViewport(viewport),
      viewProjection(viewport),
      layerToWorld,
    ]);
    // The layer is a plane at local z = 0, so its z column never matters;
    // zero it too, leaving a pure homography (no depth for Flutter to clip).
    final s = m.storage;
    final w = s[3] * centre.dx + s[7] * centre.dy + s[15];
    final k = w.abs() > 1e-9 ? 1 / w : 1.0;
    return vm64.Matrix4.fromList([
      s[0] * k, s[1] * k, 0, s[3] * k, //
      s[4] * k, s[5] * k, 0, s[7] * k, //
      0, 0, 1, 0, //
      s[12] * k, s[13] * k, 0, s[15] * k,
    ]);
  }

  /// Where flutter_scene projects [world] in a view of [viewport] logical
  /// pixels, or null behind the camera.
  ui.Offset? project(vm.Vector3 world, ui.Size viewport) =>
      sceneCamera.worldToScreen(world, viewport);

  /// Whether the front of [layerToWorld]'s plane (its -z side, the glass's
  /// front) faces the eye. A layer seen from behind should not be painted:
  /// Flutter would draw it mirrored on the phone's back.
  bool facesEye(vm.Matrix4 layerToWorld) {
    final origin = layerToWorld.transformed3(vm.Vector3.zero());
    // A layer's local -z maps to the phone's -z: out of the glass, toward a
    // viewer in front of it.
    final normal = layerToWorld.transformed3(vm.Vector3(0, 0, -1)) - origin;
    return normal.dot(eye - origin) > 0;
  }

  /// This camera with some values changed.
  StageCamera copyWith({
    double? yaw,
    double? pitch,
    double? distance,
    double? fovY,
  }) => StageCamera(
    yaw: yaw ?? this.yaw,
    pitch: pitch ?? this.pitch,
    distance: distance ?? this.distance,
    fovY: fovY ?? this.fovY,
    targetX: targetX,
    targetY: targetY,
    targetZ: targetZ,
  );
}
