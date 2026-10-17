/// Small helpers for the props that looks paint flat in the frame: glowing
/// strokes, shapes and text, with the blurs painted directly (a widget test
/// draws a `BoxShadow` solid).
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

const _white = Color(0xFFFFFFFF);

/// [a] a fraction [t] of the way to [b].
Color mixed(Color a, Color b, double t) => Color.lerp(a, b, t)!;

/// [c] lighter by [t], toward white.
Color lighter(Color c, double t) => mixed(c, _white, t);

/// [c] darker by [t], toward black.
Color darker(Color c, double t) => mixed(c, const Color(0xFF000000), t);

/// Eases [t] (clamped to 0 to 1) in and out.
double smooth(double t) {
  final x = t.clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

/// [path] stroked as a lit tube: a soft halo, the colour, and a hot core.
void neon(
  Canvas canvas,
  Path path,
  Color color, {
  double width = 1.2,
  double halo = 5,
  double glow = 0.5,
  double alpha = 1,
}) {
  if (alpha <= 0) return;
  final stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  if (glow > 0 && halo > 0) {
    canvas.drawPath(
      path,
      stroke
        ..strokeWidth = width * 3
        ..color = color.withValues(alpha: glow * alpha)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, halo),
    );
    stroke.maskFilter = null;
  }
  canvas.drawPath(
    path,
    stroke
      ..strokeWidth = width
      ..color = color.withValues(alpha: alpha),
  );
  canvas.drawPath(
    path,
    stroke
      ..strokeWidth = width * 0.4
      ..color = lighter(color, 0.65).withValues(alpha: alpha * 0.85),
  );
}

/// A soft disc of light: a radial fade from [color] at the middle.
void bloom(
  Canvas canvas,
  Offset at,
  double radius,
  Color color, {
  double alpha = 1,
}) {
  if (alpha <= 0 || radius <= 0) return;
  canvas.drawCircle(
    at,
    radius,
    Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: color.a * alpha),
          color.withValues(alpha: color.a * alpha * 0.35),
          color.withValues(alpha: 0),
        ],
        stops: const [0, 0.45, 1],
      ).createShader(Rect.fromCircle(center: at, radius: radius)),
  );
}

/// [text] set at [size] in [color] from [family], its middle at [at].
void write(
  Canvas canvas,
  String text,
  Offset at,
  double size,
  Color color, {
  String? family,
  FontWeight weight = FontWeight.w800,
  double tracking = 0,
}) {
  final p = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: family,
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: 1,
        letterSpacing: size * tracking,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  p.paint(canvas, at - Offset(p.width / 2, p.height / 2));
}

/// The point on an ellipse of [rx] by [ry] about [c], turned [tilt] radians,
/// at [angle] radians round it.
Offset onEllipse(Offset c, double rx, double ry, double tilt, double angle) {
  final x = rx * math.cos(angle), y = ry * math.sin(angle);
  return c +
      Offset(
        x * math.cos(tilt) - y * math.sin(tilt),
        x * math.sin(tilt) + y * math.cos(tilt),
      );
}

/// The arc of an ellipse from [from] to [to] radians, as a path.
Path ellipseArc(
  Offset c,
  double rx,
  double ry,
  double tilt,
  double from,
  double to,
) {
  final path = Path();
  const step = math.pi / 48;
  final n = math.max(2, ((to - from).abs() / step).ceil());
  for (var i = 0; i <= n; i++) {
    final p = onEllipse(c, rx, ry, tilt, from + (to - from) * i / n);
    if (i == 0) {
      path.moveTo(p.dx, p.dy);
    } else {
      path.lineTo(p.dx, p.dy);
    }
  }
  return path;
}

/// A deterministic number from 0 to 1 for [seed]: scattered things that
/// stay where they were from frame to frame.
double scatter(int seed) {
  var x = (seed * 374761393 + 668265263) & 0x7fffffff;
  x = ((x ^ (x >> 13)) * 1274126177) & 0x7fffffff;
  return ((x ^ (x >> 16)) & 0xffff) / 0xffff;
}
