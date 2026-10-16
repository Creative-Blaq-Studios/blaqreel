import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../time.dart';

/// Four corner brackets closing in on [rect], a part being read: from a
/// quarter larger than it to just outside it, a touch past and back, over
/// 0.5 s from [at]; drawn at [shown] strength (a spotlight's fade), opening
/// out a little as they go.
///
/// Thin strokes in [color] with a soft dark edge under them, so a pale
/// accent still reads on a pale screen, kept inside [bounds] (the screen)
/// when given. [t] and [at] are on the same clock.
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
  final r = math.min(radius * 0.5 + 3, arm * 0.45);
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
