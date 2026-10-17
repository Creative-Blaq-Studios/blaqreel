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

  /// How many times smaller each way the soft part is worked.
  static const _soft = 4;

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
    final strengths = lens == null
        ? const <double>[]
        : [
            for (final k in levels)
              if (lens.blur * k * pixelRatio >= _least) lens.blur * k,
          ];
    if (lens == null || strengths.isEmpty) {
      canvas.drawImageRect(image, src, dst, sharp);
      return;
    }

    final short = math.min(size.width, size.height);
    final band = lens.band * short;
    final reach = math.max(lens.reach * short, band + 1);
    // The blur wanted at a distance from the focus, across the zone.
    double sigmaAt(double d) {
      final t = ((d - band) / (reach - band)).clamp(0.0, 1.0);
      return lens.blur * math.pow(t, 1.15);
    }

    // A mask in the lens's ellipse about [at], its alpha from the distance.
    ui.Shader mask(Offset at, double Function(double d) alpha) {
      final colors = <Color>[], stops = <double>[];
      for (var i = 0; i < _stops + 1; i++) {
        final u = i / _stops;
        colors.add(Color.fromRGBO(0, 0, 0, alpha(u * reach).clamp(0.0, 1.0)));
        stops.add(u);
      }
      return ui.Gradient.radial(
        at,
        reach,
        colors,
        stops,
        TileMode.clamp,
        lensEllipse(lens, at),
      );
    }

    // How much of each level is wanted: level k blends in over level k - 1.
    double over(int k, double d) {
      final lo = k == 0 ? 0.0 : strengths[k - 1], hi = strengths[k];
      return (sigmaAt(d) - lo) / (hi - lo);
    }

    // The soft part of the picture, in a picture of its own at a fraction of
    // the size: every blurred level, each blended over the one before, and
    // the bloom. A blur hides the detail a smaller picture drops, so it is
    // worked on a sixteenth of the pixels, the sharp part alone at full size.
    final w = (sourceSize.width / _soft).ceil();
    final h = (sourceSize.height / _soft).ceil();
    final local = Offset.zero & size;
    final here = center + lens.focus * short;
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder)..scale(w / size.width, h / size.height);
    // A blur is in stage units, as every filter on the stage is; the picture
    // is in pixels.
    void blurred(double sigma, {ColorFilter? colorFilter}) {
      final px = sigma * pixelRatio;
      if (px < 12) {
        c.drawImageRect(
          image,
          src,
          local,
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
      final small = _small(
        image,
        sourceSize,
        _soft,
        px,
        colorFilter: colorFilter,
      );
      c.drawImageRect(
        small,
        Rect.fromLTWH(0, 0, small.width.toDouble(), small.height.toDouble()),
        local,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }

    for (var k = 0; k < strengths.length; k++) {
      final shader = mask(here, (d) => over(k, d));
      if (k > 0) {
        c.drawRect(
          local,
          Paint()
            ..blendMode = BlendMode.dstOut
            ..shader = shader,
        );
      }
      c.saveLayer(local, Paint()..blendMode = BlendMode.plus);
      blurred(strengths[k]);
      c.drawRect(
        local,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = shader,
      );
      c.restore();
    }
    if (lens.bloom > 0) {
      // Only the brightest parts, spread wide, where the picture is soft.
      const gain = 3.2, floor = 0.72;
      c.saveLayer(local, Paint()..blendMode = BlendMode.plus);
      blurred(
        strengths.last * 0.9,
        colorFilter: const ColorFilter.matrix(<double>[
          gain, 0, 0, 0, -floor * gain * 255, //
          0, gain, 0, 0, -floor * gain * 255, //
          0, 0, gain, 0, -floor * gain * 255, //
          0, 0, 0, 1, 0, //
        ]),
      );
      c.drawRect(
        local,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = mask(here, (d) => sigmaAt(d) / lens.blur * lens.bloom),
      );
      c.restore();
    }
    final picture = recorder.endRecording();
    final soft = picture.toImageSync(w, h);
    picture.dispose();
    _scratch.add(soft);

    // The sharp picture, as much of it as the lens leaves, and the soft part
    // added: premultiplied, so the world's own edges soften as much as its
    // insides.
    canvas.saveLayer(dst, Paint());
    canvas.drawImageRect(image, src, dst, sharp);
    canvas.drawRect(
      dst,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = mask(
          offset + center + lens.focus * short,
          (d) => 1 - over(0, d),
        ),
    );
    canvas.drawImageRect(
      soft,
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      dst,
      Paint()
        ..blendMode = BlendMode.plus
        ..filterQuality = FilterQuality.low,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant SnapshotPainter oldPainter) => true;
}
