// A Transform for layers seen through the 3D camera that renders the same
// pixels on every launch.
//
// Why: Impeller draws text under a transform that is more than a
// translation and a scale by sampling its glyph atlas between texels. Each
// glyph is uploaded with a pixel of padding drawn into memory the engine
// never clears (the glyph's bitmap comes from tryAllocPixels, not zeroed),
// so a glyph's anti-aliased edge picks up whatever bytes that memory last
// held. Text under the camera's perspective therefore came out 1 to 3
// levels in 255 different from launch to launch
// (docs/step3/determinism.md). Flat text does not have the problem: its
// glyphs snap to pixels and are read at texel centres, which is why the
// step-1 clock proof repeated.
//
// So the child is drawn flat, pixel-aligned, into a layer of its own, and
// that finished picture is laid on the transform (an ImageFilter.matrix,
// as Transform does when given a filterQuality). The picture is drawn at a
// whole multiple of its points, as large as the transform shows it, so
// text keeps its detail when the camera brings a layer close.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// [child] painted through [transform] the way [Transform] paints it, but
/// drawn flat first and then laid on the transform, so its pixels do not
/// depend on the engine's glyph atlas. Use it for any layer the 3D camera
/// tilts.
///
/// Layout, hit testing and `getTransformTo` see [transform] (about
/// [alignment], as [Transform] has it) exactly.
class FlatTransform extends SingleChildRenderObjectWidget {
  /// The matrix, from the child's points to the parent's.
  final Matrix4 transform;

  /// Where in the child [transform] is applied about; null is its top left.
  final AlignmentGeometry? alignment;

  /// Paints [child] flat, then through [transform].
  const FlatTransform({
    super.key,
    required this.transform,
    this.alignment,
    super.child,
  });

  /// The most a flat picture is drawn larger than its points (×3: a 393 pt
  /// screen at 2 px a point is then 2,358 px across).
  static const maxOversample = 3;

  /// How many times larger than its points the flat picture is drawn: the
  /// most [m] enlarges any part of a [size] child, rounded up, from 1 to
  /// [maxOversample]. A whole number, so the picture's glyphs still snap to
  /// its pixels.
  static int oversample(Matrix4 m, Size size) {
    var most = 0.0;
    for (final p in [
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
      size.center(Offset.zero),
    ]) {
      most = math.max(most, _scaleAt(m, p));
    }
    if (!most.isFinite) return 1;
    // A hair over a whole number still counts as that number, so a layer
    // shown at its own size is not drawn twice as large for a rounding.
    return (most - 1e-3).ceil().clamp(1, maxOversample);
  }

  /// How much [m] enlarges a short step from [p], across or down.
  static double _scaleAt(Matrix4 m, Offset p) {
    const d = 0.5;
    final o = MatrixUtils.transformPoint(m, p);
    final x = MatrixUtils.transformPoint(m, p + const Offset(d, 0));
    final y = MatrixUtils.transformPoint(m, p + const Offset(0, d));
    return math.max((x - o).distance, (y - o).distance) / d;
  }

  @override
  RenderFlatTransform createRenderObject(BuildContext context) =>
      RenderFlatTransform(
        transform: transform,
        alignment: alignment,
        textDirection: Directionality.maybeOf(context),
      );

  @override
  void updateRenderObject(
    BuildContext context,
    RenderFlatTransform renderObject,
  ) {
    renderObject
      ..transform = transform
      ..alignment = alignment
      ..textDirection = Directionality.maybeOf(context);
  }
}

/// The render object of [FlatTransform]: a [RenderTransform] (so layout,
/// hit testing and paint transforms are Flutter's own) that paints its
/// child flat, [FlatTransform.oversample] times its points, and lays that
/// picture on the transform.
class RenderFlatTransform extends RenderTransform {
  /// A flat-then-transformed child.
  RenderFlatTransform({
    required super.transform,
    super.alignment,
    super.textDirection,
  }) : super(filterQuality: FilterQuality.medium);

  final _scale = LayerHandle<TransformLayer>();

  @override
  void dispose() {
    _scale.layer = null;
    super.dispose();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    final effective = Matrix4.identity();
    applyPaintTransform(child, effective);
    final det = effective.determinant();
    if (det == 0 || !det.isFinite) {
      layer = null;
      _scale.layer = null;
      return;
    }
    final k = FlatTransform.oversample(effective, size).toDouble();
    // The picture is drawn k times larger, by a pure scale (so it stays
    // pixel-aligned), and the matrix it is laid on takes the k back out.
    final onto = Matrix4.translationValues(offset.dx, offset.dy, 0)
      ..multiply(effective)
      ..scaleByDouble(1 / k, 1 / k, 1, 1)
      ..translateByDouble(-offset.dx, -offset.dy, 0, 1);
    final filter = ui.ImageFilter.matrix(
      onto.storage,
      filterQuality: FilterQuality.medium,
    );
    final ImageFilterLayer filterLayer;
    if (layer case final ImageFilterLayer l) {
      filterLayer = l..imageFilter = filter;
    } else {
      filterLayer = ImageFilterLayer(imageFilter: filter);
      layer = filterLayer;
    }
    context.pushLayer(filterLayer, (context, offset) {
      _scale.layer = context.pushTransform(
        true,
        offset,
        Matrix4.diagonal3Values(k, k, 1),
        (context, offset) => context.paintChild(child, offset),
        oldLayer: _scale.layer,
      );
    }, offset);
  }
}
