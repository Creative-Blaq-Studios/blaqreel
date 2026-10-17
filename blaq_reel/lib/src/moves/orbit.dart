import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../layer.dart';
import '../time.dart';
import 'spoken.dart';

/// Chips that settle on an ellipse around a hub — the phone, a part of its
/// screen, or a point on it — joined to it by thin lines with a highlight
/// running along each, slowly orbiting, then folding back into it.
///
/// Drawn by [OrbitView] in the phone's own box (its screen's units), so it
/// moves with the phone and the camera; the chips may sit well outside it.
class Orbit {
  /// The chips: what each says, and an optional icon (see [OrbitIcon]).
  final List<({String text, String? icon})> items;

  /// The lines from the hub to the chips: `dashed`, `solid` or `none`.
  final String lines;

  /// When the first chip comes out.
  final Duration at;

  /// When they fold back.
  final Duration until;

  /// The part of the screen it circles; null for [point] or the phone.
  final Pick? around;

  /// The point it circles, in fractions of the screen; null for [around]
  /// or the phone.
  final Offset? point;

  /// The chips' text size, in the screen's units.
  final double size;

  /// Around the phone, how far out the chips sit to either side, as a
  /// fraction of the phone's width from its centre: wide frames have room
  /// for more than tall ones.
  final double reach;

  /// The icons' and highlights' colour.
  final Color accent;

  /// The chips' text colour.
  final Color ink;

  /// The lines' colour: one that reads on the ground.
  final Color wire;

  /// The chips' own colour.
  final Color chip;

  /// The chips' type (its size and colour are set here).
  final TextStyle style;

  Rect? _found;

  /// An orbit.
  Orbit({
    required this.items,
    required this.at,
    required this.until,
    this.lines = 'dashed',
    this.around,
    this.point,
    this.size = 24,
    this.reach = 0.9,
    this.accent = const Color(0xFF6D5DFC),
    this.ink = const Color(0xFF17181A),
    this.wire = const Color(0xFF17181A),
    this.chip = const Color(0xFFFFFFFF),
    this.style = const TextStyle(),
  });

  /// The box of the part it circles, in the screen's units, once found.
  Rect? get found => _found;

  /// Whether anything of it shows at [t].
  bool showsAt(Duration t) =>
      t >= at && t <= until + 120.ms * items.length + 500.ms;
}

/// Draws an [Orbit] at [t] in a box the size of [screen]'s device: finds
/// the part it circles in [screen] (once, when it has been laid out).
class OrbitView extends StatelessWidget {
  /// The orbit.
  final Orbit orbit;

  /// The moment, on the scene's clock.
  final Duration t;

  /// The screen widget the part is in, as the kit gives it.
  final Widget screen;

  /// The device's screen size.
  final Size device;

  /// A view.
  const OrbitView({
    super.key,
    required this.orbit,
    required this.t,
    required this.screen,
    required this.device,
  });

  @override
  Widget build(BuildContext context) {
    if (!orbit.showsAt(t)) return const SizedBox.shrink();
    final pick = orbit.around;
    if (pick != null && orbit._found == null) {
      orbit._found = findPart(screen, pick, device);
    }
    return CustomPaint(
      painter: OrbitPainter(orbit, t, hub: hubOf(orbit, device)),
    );
  }

  /// Where [orbit]'s hub is in a [device]-sized screen: the part (once
  /// found), a small circle at the point, or the whole phone.
  static Rect? hubOf(Orbit orbit, Size device) {
    if (orbit.around != null) return orbit._found;
    final p = orbit.point;
    if (p != null) {
      return Rect.fromCircle(
        center: Offset(p.dx * device.width, p.dy * device.height),
        radius: 9,
      );
    }
    // The phone, its body's bezel included.
    return (Offset.zero & device).inflate(Device.iphone.bezel);
  }
}

/// The box of the part [pick] finds in [screen] (the widget the kit gives),
/// in the screen's own units, once it has been laid out; null until then.
Rect? findPart(Widget screen, Pick pick, Size device) {
  Element? root;
  void seek(Element e) {
    if (root != null) return;
    if (identical(e.widget, screen)) {
      root = e;
      return;
    }
    e.visitChildren(seek);
  }

  final top = WidgetsBinding.instance.rootElement;
  if (top == null) return null;
  seek(top);
  final from = root;
  if (from == null) return null;
  // The nth match; with [Pick.inner], the nth innermost match holding it.
  final inner = pick.inner;
  final List<Element> matches;
  if (inner == null) {
    matches = _inOrder(from, pick);
  } else {
    matches = [];
    bool holds(Element e) {
      var found = false;
      void look(Element c) {
        if (found) return;
        if (inner.test(c.widget)) {
          found = true;
          return;
        }
        c.visitChildren(look);
      }

      e.visitChildren(look);
      return found;
    }

    bool visit(Element e) {
      var child = false;
      e.visitChildren((c) {
        if (visit(c)) child = true;
      });
      if (!child && pick.test(e.widget) && holds(e)) {
        matches.add(e);
        return true;
      }
      return child;
    }

    from.visitChildren(visit);
  }
  if (matches.length <= pick.index) return null;
  final part = matches[pick.index];
  final box = part.findRenderObject();
  if (box is! RenderBox || !box.hasSize || !box.attached) return null;
  // The screen's own box: the screen widget's, or the nearest around it
  // the device's size (never past it, where the camera's transforms are).
  RenderBox? screenBox;
  RenderObject? o = from.findRenderObject();
  while (o != null) {
    if (o is RenderBox &&
        o.hasSize &&
        (o.size.width - device.width).abs() < 0.5 &&
        (o.size.height - device.height).abs() < 0.5) {
      screenBox = o;
      break;
    }
    o = o.parent;
  }
  if (screenBox == null) return null;
  return MatrixUtils.transformRect(
    box.getTransformTo(screenBox),
    Offset.zero & box.size,
  );
}

List<Element> _inOrder(Element root, Pick pick) {
  final out = <Element>[];
  void visit(Element e) {
    if (pick.test(e.widget)) out.add(e);
    e.visitChildren(visit);
  }

  root.visitChildren(visit);
  return out;
}

/// Paints an [Orbit] at a moment, around [hub] (null: nothing yet).
class OrbitPainter extends CustomPainter {
  /// The orbit.
  final Orbit orbit;

  /// The moment.
  final Duration t;

  /// The hub, in the box's units.
  final Rect? hub;

  /// A painter.
  const OrbitPainter(this.orbit, this.t, {required this.hub});

  @override
  void paint(Canvas canvas, Size size) {
    final h = hub;
    if (h == null || orbit.items.isEmpty) return;
    final o = orbit;
    final n = o.items.length;
    final phone = o.around == null && o.point == null;
    final c = h.center;
    // The ellipse: around the phone, wide and flat, the chips kept to its
    // sides; around a part or a point, a ring a little larger than it.
    final rx = phone ? size.width * o.reach : h.width / 2 + o.size * 4.4;
    final ry = phone ? size.height * 0.34 : h.height / 2 + o.size * 3.2;
    final spin = 0.12 * secondsOf(t - o.at) * (phone ? 1 : 1.5);
    double base(int i) {
      if (!phone) return -math.pi / 2 + 2 * math.pi * i / n + 0.35;
      // Alternate sides, spread over ±35° of each.
      final side = i.isEven ? 0.0 : math.pi;
      final k = i ~/ 2, m = ((n - (i.isEven ? 0 : 1)) / 2).ceil();
      final spread = m <= 1 ? 0.0 : (k / (m - 1) - 0.5) * 1.2;
      return side + (i.isEven ? spread : -spread);
    }

    if (o.point != null) _hubDot(canvas, c);

    for (var i = 0; i < n; i++) {
      final from = o.at + 140.ms * i;
      final out = progress(t, from, from + 650.ms, curve: Ease.out);
      final back = progress(
        t,
        o.until + 90.ms * (n - 1 - i),
        o.until + 90.ms * (n - 1 - i) + 420.ms,
        curve: Ease.inOut,
      );
      final reach = out * (1 - back);
      if (reach <= 0.001) continue;
      final a = base(i) + spin;
      final dir = Offset(math.cos(a), math.sin(a));
      // Out from the hub's edge to its place on the ring, and back.
      final ring = c + Offset(dir.dx * rx, dir.dy * ry);
      final rim = _edge(h, c, ring, phone);
      final at = Offset.lerp(rim, ring, reach)!;
      final alpha = (progress(t, from, from + 260.ms) * (1 - back)).clamp(
        0.0,
        1.0,
      );
      // Nearer (lower) chips a touch larger, as on a tilted ring.
      final depth = phone ? 1.0 : 0.94 + 0.06 * math.sin(a);
      final pop = 0.7 + 0.3 * progress(t, from, from + 520.ms, curve: Ease.pop);
      final item = o.items[i];
      final chip = _chipRect(item, at, depth * pop);
      if (o.lines != 'none') {
        final start = _edge(h, c, chip.center, phone);
        final end = _edge(chip, chip.center, start, false);
        _line(canvas, start, end, alpha, i);
      }
      _chip(canvas, item, chip, alpha, depth * pop);
    }
  }

  /// Where the ray from [centre] toward [toward] leaves [box] (rounded to
  /// its outline, near enough), plus a little gap.
  static Offset _edge(Rect box, Offset centre, Offset toward, bool phone) {
    final d = toward - centre;
    if (d.distance < 1e-6) return centre;
    final hw = box.width / 2, hh = box.height / 2;
    final k = math.min(
      d.dx.abs() < 1e-6 ? double.infinity : hw / d.dx.abs(),
      d.dy.abs() < 1e-6 ? double.infinity : hh / d.dy.abs(),
    );
    final gap = phone ? 6.0 : 4.0;
    return centre + d * k + d / d.distance * gap;
  }

  void _line(Canvas canvas, Offset a, Offset b, double alpha, int i) {
    final o = orbit;
    final len = (b - a).distance;
    if (len < 2) return;
    final u = (b - a) / len;
    final stroke = o.size * 0.09;
    final paint = Paint()
      ..color = o.wire.withValues(alpha: 0.42 * alpha)
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    if (o.lines == 'solid') {
      canvas.drawLine(a, b, paint);
    } else {
      final dash = o.size * 0.28, gap = o.size * 0.22;
      // The dashes drift outward, so the line reads as flowing.
      var s = -((secondsOf(t) * o.size * 0.9) % (dash + gap));
      while (s < len) {
        final p = math.max(0.0, s), q = math.min(len, s + dash);
        if (q > p) canvas.drawLine(a + u * p, a + u * q, paint);
        s += dash + gap;
      }
    }
    // A highlight running out along it.
    final period = 1.5;
    final phase = ((secondsOf(t - o.at) + i * 0.37) % period) / period;
    final at = a + u * (len * Ease.inOut.transform(phase));
    final fade = math.sin(math.pi * phase);
    canvas
      ..drawCircle(
        at,
        stroke * 3.2,
        Paint()
          ..color = o.accent.withValues(alpha: 0.35 * alpha * fade)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * 2.5),
      )
      ..drawCircle(
        at,
        stroke * 1.25,
        Paint()..color = o.accent.withValues(alpha: alpha * fade),
      );
  }

  void _hubDot(Canvas canvas, Offset c) {
    final o = orbit;
    final shown =
        progress(t, o.at - 100.ms, o.at + 200.ms) *
        (1 - progress(t, o.until + 300.ms, o.until + 700.ms));
    if (shown <= 0) return;
    final pulse = 1 + 0.15 * math.sin(secondsOf(t) * 4);
    canvas
      ..drawCircle(
        c,
        o.size * 0.6 * pulse,
        Paint()..color = o.accent.withValues(alpha: 0.18 * shown),
      )
      ..drawCircle(
        c,
        o.size * 0.26,
        Paint()..color = o.accent.withValues(alpha: shown),
      )
      ..drawCircle(
        c,
        o.size * 0.26,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = o.size * 0.08
          ..color = o.chip.withValues(alpha: shown),
      );
  }

  TextPainter _label(String text, double alpha) => TextPainter(
    text: TextSpan(
      text: text,
      style: orbit.style.copyWith(
        fontSize: orbit.size,
        color: orbit.ink.withValues(alpha: alpha),
        height: 1,
      ),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();

  Rect _chipRect(({String text, String? icon}) item, Offset at, double k) {
    final s = orbit.size;
    final label = _label(item.text, 1);
    final icon = item.icon == null ? 0.0 : s * 1.3 + s * 0.4;
    final w = (label.width + icon + s * 1.5) * k, h = s * 2.1 * k;
    return Rect.fromCenter(center: at, width: w, height: h);
  }

  void _chip(
    Canvas canvas,
    ({String text, String? icon}) item,
    Rect r,
    double alpha,
    double k,
  ) {
    final s = orbit.size * k;
    final shape = RRect.fromRectAndRadius(r, Radius.circular(r.height / 2));
    for (final (dy, blur, a) in const [(0.35, 0.9, 0.16), (0.08, 0.2, 0.1)]) {
      canvas.drawRRect(
        shape.shift(Offset(0, s * dy)),
        Paint()
          ..color = const Color(0xFF17181A).withValues(alpha: a * alpha)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * blur),
      );
    }
    canvas
      ..drawRRect(shape, Paint()..color = orbit.chip.withValues(alpha: alpha))
      ..drawRRect(
        shape.deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = orbit.ink.withValues(alpha: 0.08 * alpha),
      );
    var x = r.left + s * 0.75;
    final icon = item.icon;
    if (icon != null) {
      final d = s * 1.3;
      final ic = Offset(r.left + s * 0.4 + d / 2, r.center.dy);
      canvas.drawCircle(
        ic,
        d / 2,
        Paint()..color = orbit.accent.withValues(alpha: 0.16 * alpha),
      );
      OrbitIcon.paint(
        canvas,
        icon,
        Rect.fromCenter(center: ic, width: d * 0.62, height: d * 0.62),
        readableOn(
          orbit.accent,
          orbit.chip,
          contrast: 3,
        ).withValues(alpha: alpha),
      );
      x = r.left + s * 0.4 + d + s * 0.4;
    }
    canvas
      ..save()
      ..translate(x, r.center.dy)
      ..scale(k);
    final label = _label(item.text, alpha);
    label.paint(canvas, Offset(0, -label.height / 2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(OrbitPainter old) =>
      old.t != t || old.hub != hub || old.orbit != orbit;
}

/// The small icons an orbit's chips carry, drawn in thin strokes on a
/// 24-unit grid: `dot`, `card`, `coin`, `bank`, `cloud`, `shield`,
/// `wallet`, `chart`, `lock`, `bell`. Any other name draws a dot.
abstract final class OrbitIcon {
  /// Paints [name] filling [box] in [color].
  static void paint(Canvas canvas, String name, Rect box, Color color) {
    final k = box.width / 24;
    canvas
      ..save()
      ..translate(box.left, box.top)
      ..scale(k);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    final fill = Paint()..color = color;
    switch (name) {
      case 'card':
        canvas
          ..drawRRect(
            RRect.fromLTRBR(3, 6, 21, 18, const Radius.circular(2.5)),
            stroke,
          )
          ..drawLine(const Offset(3, 10.5), const Offset(21, 10.5), stroke)
          ..drawLine(const Offset(7, 14.5), const Offset(10, 14.5), stroke);
      case 'coin':
        canvas
          ..drawCircle(const Offset(12, 12), 8.5, stroke)
          ..drawCircle(const Offset(12, 12), 4.5, stroke);
      case 'bank':
        canvas
          ..drawPath(
            Path()
              ..moveTo(3, 9.5)
              ..lineTo(12, 4)
              ..lineTo(21, 9.5)
              ..close(),
            stroke,
          )
          ..drawLine(const Offset(4, 19.5), const Offset(20, 19.5), stroke);
        for (final x in const [6.5, 10.5, 13.5, 17.5]) {
          canvas.drawLine(Offset(x, 12.5), Offset(x, 16.5), stroke);
        }
      case 'cloud':
        canvas.drawPath(
          Path()
            ..moveTo(7, 18)
            ..arcToPoint(
              const Offset(7.6, 11.6),
              radius: const Radius.circular(3.3),
            )
            ..arcToPoint(
              const Offset(16.2, 10.4),
              radius: const Radius.circular(4.8),
            )
            ..arcToPoint(
              const Offset(17, 18),
              radius: const Radius.circular(3.8),
            )
            ..close(),
          stroke,
        );
      case 'shield':
        canvas
          ..drawPath(
            Path()
              ..moveTo(12, 3)
              ..lineTo(19.5, 6)
              ..lineTo(19.5, 11)
              ..quadraticBezierTo(19.5, 18, 12, 21)
              ..quadraticBezierTo(4.5, 18, 4.5, 11)
              ..lineTo(4.5, 6)
              ..close(),
            stroke,
          )
          ..drawPath(
            Path()
              ..moveTo(8.8, 12)
              ..lineTo(11.2, 14.4)
              ..lineTo(15.4, 9.8),
            stroke,
          );
      case 'wallet':
        canvas
          ..drawRRect(
            RRect.fromLTRBR(3, 7, 21, 19, const Radius.circular(2.5)),
            stroke,
          )
          ..drawPath(
            Path()
              ..moveTo(5, 7)
              ..lineTo(16, 4)
              ..lineTo(17, 7),
            stroke,
          )
          ..drawCircle(const Offset(16.5, 13), 1.3, fill);
      case 'chart':
        canvas
          ..drawLine(const Offset(4, 20), const Offset(20, 20), stroke)
          ..drawLine(const Offset(7, 17), const Offset(7, 12), stroke)
          ..drawLine(const Offset(12, 17), const Offset(12, 8), stroke)
          ..drawLine(const Offset(17, 17), const Offset(17, 5), stroke);
      case 'lock':
        canvas
          ..drawRRect(
            RRect.fromLTRBR(5, 11, 19, 20, const Radius.circular(2.5)),
            stroke,
          )
          ..drawPath(
            Path()
              ..moveTo(8, 11)
              ..lineTo(8, 8)
              ..arcToPoint(
                const Offset(16, 8),
                radius: const Radius.circular(4),
              )
              ..lineTo(16, 11),
            stroke,
          );
      case 'bell':
        canvas
          ..drawPath(
            Path()
              ..moveTo(6, 16.5)
              ..lineTo(6, 11)
              ..arcToPoint(
                const Offset(18, 11),
                radius: const Radius.circular(6),
              )
              ..lineTo(18, 16.5)
              ..lineTo(19.5, 18)
              ..lineTo(4.5, 18)
              ..close(),
            stroke,
          )
          ..drawLine(
            const Offset(10.5, 20.5),
            const Offset(13.5, 20.5),
            stroke,
          );
      default:
        canvas.drawCircle(const Offset(12, 12), 4.5, fill);
    }
    canvas.restore();
  }
}
