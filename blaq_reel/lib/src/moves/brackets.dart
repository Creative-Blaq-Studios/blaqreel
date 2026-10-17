import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../part_shape.dart';
import '../time.dart';

/// Four corner brackets closing in on [rect], a part being read: from a
/// quarter larger than it to just outside it, a touch past and back, over
/// 0.5 s from [at]; drawn at [shown] strength (a spotlight's fade), opening
/// out a little as they go.
///
/// Thin strokes in [color] with a soft dark edge under them, so a pale
/// accent still reads on a pale screen, kept inside [bounds] (the screen)
/// when given. [t] and [at] are on the same clock.
///
/// With the part's [shape], each bracket is a stretch of the part's own
/// outline round one corner of the box, so a round button is held by arcs
/// of a circle and a squircle card by its squircle; without one, the
/// brackets are square corners rounded to [radius].
void paintBrackets(
  Canvas canvas,
  Rect rect, {
  required Duration t,
  required Duration at,
  required double shown,
  required Color color,
  double radius = 12,
  double stroke = 3,
  Rect? bounds,
  PartShape? shape,
}) {
  if (shown <= 0) return;
  final close = progress(t, at, at + 500.ms, curve: Ease.pop);
  final arrive = progress(t, at, at + 160.ms);
  final alpha = (arrive * shown).clamp(0.0, 1.0);
  if (alpha <= 0) return;
  // Out from the box by a quarter of its size at the start, and a little as
  // the spotlight lets go.
  final away = (1 - close) + (1 - shown) * 0.25;
  final gap = 7 + stroke / 2;
  var box = Rect.fromCenter(
    center: rect.center,
    width: rect.width + 2 * gap + rect.width * 0.25 * away,
    height: rect.height + 2 * gap + rect.height * 0.25 * away,
  );
  if (bounds != null) {
    final inside = bounds.deflate(stroke / 2 + 4);
    box = Rect.fromLTRB(
      math.max(box.left, inside.left),
      math.max(box.top, inside.top),
      math.min(box.right, inside.right),
      math.min(box.bottom, inside.bottom),
    );
    if (box.width <= 0 || box.height <= 0) return;
  }
  final arm = (math.min(box.width, box.height) * 0.28).clamp(10.0, 34.0);
  final path = shape == null
      ? _squareCorners(box, arm, radius * 0.5 + 3)
      : _outlineCorners(
          box,
          arm,
          // The box is the part grown by the gap and the closing-in, so the
          // shape's corners grow with it.
          shape.grown(
            math.max(
              0,
              math.min(box.width - rect.width, box.height - rect.height) / 2,
            ),
          ),
        );
  canvas.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke + 2
      ..strokeCap = StrokeCap.round
      ..color = Color.fromRGBO(0, 0, 0, 0.28 * alpha)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
  );
  canvas.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color.withValues(alpha: color.a * alpha),
  );
}

/// Four square corners of [box], each [arm] long down and along its sides,
/// rounded to [corner] (no more than 45% of the arm).
Path _squareCorners(Rect box, double arm, double corner) {
  final r = math.min(corner, arm * 0.45);
  final path = Path();
  // One corner at a time: down the side, round the corner, along the top.
  for (final (cx, cy, sx, sy) in [
    (box.left, box.top, 1.0, 1.0),
    (box.right, box.top, -1.0, 1.0),
    (box.right, box.bottom, -1.0, -1.0),
    (box.left, box.bottom, 1.0, -1.0),
  ]) {
    path
      ..moveTo(cx, cy + sy * arm)
      ..lineTo(cx, cy + sy * r)
      ..arcToPoint(
        Offset(cx + sx * r, cy),
        radius: Radius.circular(r),
        clockwise: sx * sy > 0,
      )
      ..lineTo(cx + sx * arm, cy);
  }
  return path;
}

/// Four stretches of [shape]'s outline in [box], one round each corner of
/// the box: from where the outline comes closest to the corner, [arm] along
/// each way past the bend. On a small outline they are cut short, to an
/// eighth of it each, so a circle is held by four arcs, not wrapped.
Path _outlineCorners(Rect box, double arm, PartShape shape) {
  final outline = shape.pathIn(box);
  final metrics = outline.computeMetrics().toList();
  if (metrics.isEmpty) return Path();
  final ring = metrics.first;
  final length = ring.length;
  // The bend itself, so the arms start where it ends.
  final bend = switch (shape.kind) {
    PartShapeKind.rect => 0.0,
    PartShapeKind.circle => box.shortestSide / 2,
    PartShapeKind.stadium => box.shortestSide / 2,
    _ => math.min(shape.radius, box.shortestSide / 2),
  };
  final half = math.min(arm + bend * math.pi / 4, length / 16 - 2);
  // The outline a pixel at a time, to find the point nearest each corner.
  final points = [
    for (var d = 0.0; d < length; d += 1) ring.getTangentForOffset(d)!.position,
  ];
  final path = Path();
  for (final corner in [
    box.topLeft,
    box.topRight,
    box.bottomRight,
    box.bottomLeft,
  ]) {
    var at = 0.0, best = double.infinity;
    for (var d = 0; d < points.length; d++) {
      final gap = (points[d] - corner).distanceSquared;
      if (gap < best) {
        best = gap;
        at = d.toDouble();
      }
    }
    final from = at - half, to = at + half;
    if (from < 0) {
      path
        ..addPath(ring.extractPath(length + from, length), Offset.zero)
        ..addPath(ring.extractPath(0, to), Offset.zero);
    } else if (to > length) {
      path
        ..addPath(ring.extractPath(from, length), Offset.zero)
        ..addPath(ring.extractPath(0, to - length), Offset.zero);
    } else {
      path.addPath(ring.extractPath(from, to), Offset.zero);
    }
  }
  return path;
}
