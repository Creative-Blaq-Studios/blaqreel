import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'camera.dart';

/// The matrix that turns a circle about [focus] into [lens]'s sharp zone's
/// ellipse: stretched along the zone and turned to lie as it does. For
/// gradients measured in the lens's own distances.
Float64List lensEllipse(Lens lens, Offset focus) => Float64List.fromList(
  (Matrix4.translationValues(focus.dx, focus.dy, 0)
        ..multiply(Matrix4.rotationZ(lens.angle * math.pi / 180))
        ..multiply(Matrix4.diagonal3Values(math.max(1.0, lens.stretch), 1, 1))
        ..multiply(Matrix4.translationValues(-focus.dx, -focus.dy, 0)))
      .storage,
);

/// Paints a world's snapshot through a [Lens]: the sharp picture, then the
/// same picture blurred at growing strengths, each blended in only where the
/// lens wants that much blur. Wrapped round a scene's world by the stage
/// (`SnapshotWidget`), so the spoken line and everything laid over the
/// world stay sharp.
class LensPainter extends SnapshotPainter {
  /// The lens at this moment; null, or one with no blur, shows the world as
  /// it is.
  Lens? lens;

  /// Where the world's centre is on the stage, in stage units: the stage's
  /// middle moved by the camera's pan. A lens's focus is measured from it.
  Offset center = Offset.zero;

  /// How strong each blur is against the lens's full blur, weakest first.
  /// Close steps (about 1.6 times apart) blend into a smooth fall-off.
  static const levels = [0.18, 0.4, 0.68, 1.0];

  /// The smallest blur worth drawing, in pixels.
  static const _least = 0.7;

  /// How many stops a blend's mask has: more is a smooth fall-off.
  static const _stops = 24;

  /// What was made for the last frame, let go when the next is drawn.
  final _scratch = <ui.Image>[];

  void _release() {
    for (final image in _scratch) {
      image.dispose();
    }
    _scratch.clear();
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset,
    Size size,
    PaintingContextCallback painter,
  ) => painter(context, offset);

  /// [image] blurred by [sigma] pixels and drawn small ([by] times smaller
  /// each way), so a wide blur is worked on a fraction of the pixels; with
  /// [colorFilter], filtered first.
  ui.Image _small(
    ui.Image image,
    Size from,
    int by,
    double sigma, {
    ColorFilter? colorFilter,
  }) {
    final w = (from.width / by).ceil(), h = (from.height / by).ceil();
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      image,
      Offset.zero & from,
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..colorFilter = colorFilter
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: sigma / by,
          sigmaY: sigma / by,
          tileMode: TileMode.clamp,
        ),
    );
    final picture = recorder.endRecording();
    final out = picture.toImageSync(w, h);
    picture.dispose();
    _scratch.add(out);
    return out;
  }

  @override
  void paintSnapshot(
    PaintingContext context,
    Offset offset,
    Size size,
    ui.Image image,
    Size sourceSize,
    double pixelRatio,
  ) {
    _release();
    final canvas = context.canvas;
    final dst = offset & size;
    final src = Offset.zero & sourceSize;
    final sharp = Paint()..filterQuality = FilterQuality.low;
    final lens = this.lens;
    if (lens == null || !lens.active) {
      canvas.drawImageRect(image, src, dst, sharp);
      return;
    }

    final short = math.min(size.width, size.height);
    final focus = offset + center + lens.focus * short;
    final band = lens.band * short;
    final reach = math.max(lens.reach * short, band + 1);
    // The blur wanted at a distance from the focus, across the zone.
    double sigmaAt(double d) {
      final t = ((d - band) / (reach - band)).clamp(0.0, 1.0);
      return lens.blur * math.pow(t, 1.15);
    }

    // The ellipse the distances are measured in.
    final ellipse = lensEllipse(lens, focus);
    ui.Shader mask(double Function(double d) alpha) {
      final colors = <Color>[], stops = <double>[];
      for (var i = 0; i < _stops + 1; i++) {
        final u = i / _stops;
        colors.add(Color.fromRGBO(0, 0, 0, alpha(u * reach).clamp(0.0, 1.0)));
        stops.add(u);
      }
      return ui.Gradient.radial(
        focus,
        reach,
        colors,
        stops,
        TileMode.clamp,
        ellipse,
      );
    }

    // A blur is in stage units, as every filter on the stage is; the picture
    // is in pixels. A wide one is worked small.
    final strengths = [
      for (final k in levels)
        if (lens.blur * k * pixelRatio >= _least) lens.blur * k,
    ];
    void drawBlurred(double sigma, {ColorFilter? colorFilter}) {
      final px = sigma * pixelRatio;
      final by = px >= 22 ? 4 : (px >= 9 ? 2 : 1);
      if (by == 1) {
        canvas.drawImageRect(
          image,
          src,
          dst,
          Paint()
            ..filterQuality = FilterQuality.low
            ..colorFilter = colorFilter
            ..imageFilter = ui.ImageFilter.blur(
              sigmaX: sigma,
              sigmaY: sigma,
              tileMode: TileMode.clamp,
            ),
        );
        return;
      }
      final small = _small(image, sourceSize, by, px, colorFilter: colorFilter);
      canvas.drawImageRect(
        small,
        Rect.fromLTWH(0, 0, small.width.toDouble(), small.height.toDouble()),
        dst,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }

    // Premultiplied blends, one level at a time: what is there is cut back
    // by the level's mask, and the blurred picture added through the same
    // mask, so the world's own edges soften as much as its insides.
    canvas.saveLayer(dst, Paint());
    canvas.drawImageRect(image, src, dst, sharp);
    for (var k = 0; k < strengths.length; k++) {
      final lo = k == 0 ? 0.0 : strengths[k - 1], hi = strengths[k];
      final shader = mask((d) => (sigmaAt(d) - lo) / (hi - lo));
      canvas.drawRect(
        dst,
        Paint()
          ..blendMode = BlendMode.dstOut
          ..shader = shader,
      );
      canvas.saveLayer(dst, Paint()..blendMode = BlendMode.plus);
      drawBlurred(hi);
      canvas.drawRect(
        dst,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = shader,
      );
      canvas.restore();
    }
    if (lens.bloom > 0 && strengths.isNotEmpty) {
      // Only the brightest parts, spread wide, where the picture is soft.
      const gain = 3.2, floor = 0.72;
      canvas.saveLayer(dst, Paint()..blendMode = BlendMode.plus);
      drawBlurred(
        strengths.last * 0.9,
        colorFilter: const ColorFilter.matrix(<double>[
          gain, 0, 0, 0, -floor * gain * 255, //
          0, gain, 0, 0, -floor * gain * 255, //
          0, 0, gain, 0, -floor * gain * 255, //
          0, 0, 0, 1, 0, //
        ]),
      );
      canvas.drawRect(
        dst,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = mask((d) => sigmaAt(d) / lens.blur * lens.bloom),
      );
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant SnapshotPainter oldPainter) => true;
}
