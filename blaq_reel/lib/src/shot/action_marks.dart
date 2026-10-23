// What a scene's pointing actions draw on the phone's screen: a focus ring,
// brackets or a spotlight; a figure counting in the widget's own type; a
// badge; a pill; a tip; a highlighter stroke; a scan line; a check; a
// pulse. Each is drawn in the screen's points, under the camera (so it
// turns and moves with the phone), and each is a pure function of its
// clip's time, so a still and a render agree.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import '../doc/action.dart';
import '../doc/words.dart' show easeOutBack, easeOutCubic, smoothStep;

/// How far into and out of its clip a mark is: [into] rises over the
/// first [rise] seconds, [out] falls over the last [fall].
({double into, double out}) markEnvelope(
  double age,
  double length, {
  double rise = 0.35,
  double fall = 0.3,
}) => (
  into: easeOutCubic((age / rise).clamp(0.0, 1.0)),
  out: 1 - smoothStep(((age - (length - fall)) / fall).clamp(0.0, 1.0)),
);

/// The colours marks are drawn in: the kit's accent, what reads on it,
/// and the ink for tips.
class MarkColours {
  /// Colours.
  const MarkColours({
    this.accent = const Color(0xFFFF6B00),
    this.onAccent = const Color(0xFFFFFFFF),
    this.ink = const Color(0xFF17181A),
  });

  /// The accent.
  final Color accent;

  /// What reads on the accent.
  final Color onAccent;

  /// Dark ink (a tip's plate).
  final Color ink;
}

/// What one mark needs to draw: the clip, how far into it the moment is,
/// the widget's box on the screen (in screen points), and for words, the
/// paragraph they are set in.
class MarkTarget {
  /// A target.
  const MarkTarget({
    required this.clip,
    required this.age,
    required this.rect,
    this.radius = 12,
    this.paragraph,
    this.toScreen,
    this.plate,
  });

  /// The clip.
  final ActionClip clip;

  /// Seconds since the clip started.
  final double age;

  /// The widget's box, in screen points.
  final Rect rect;

  /// The widget's corner radius, for rings and plates.
  final double radius;

  /// For a count or a mark: the paragraph the figure or the words are in.
  final RenderParagraph? paragraph;

  /// That paragraph's points to the screen's.
  final Matrix4? toScreen;

  /// For a count: the colour behind the figure.
  final Color? plate;
}

/// [accent] made to read on [behind]: the same hue, deepened (or, on a
/// dark ground, lifted) until it stands out from it by [ratio]: a pale
/// yellow accent marks a white screen in a deep amber.
Color readableOn(Color accent, Color behind, {double ratio = 2.6}) {
  double contrast(Color a, Color b) {
    final la = a.computeLuminance(), lb = b.computeLuminance();
    return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
  }

  if (contrast(accent, behind) >= ratio) return accent;
  final dark = behind.computeLuminance() > 0.4;
  final hsl = HSLColor.fromColor(accent);
  for (var l = hsl.lightness; dark ? l > 0.05 : l < 0.95;) {
    l += dark ? -0.04 : 0.04;
    final c = hsl
        .withLightness(l.clamp(0.0, 1.0))
        .withSaturation(math.min(1, hsl.saturation * (dark ? 1.08 : 1)))
        .toColor();
    if (contrast(c, behind) >= ratio) return c;
  }
  return dark ? const Color(0xFF17181A) : const Color(0xFFFFFFFF);
}

/// Paints the marks of [targets] over a screen of [size].
class ActionMarksPainter extends CustomPainter {
  /// Marks.
  ActionMarksPainter(this.targets, this.colours);

  /// What to draw.
  final List<MarkTarget> targets;

  /// In what colours.
  final MarkColours colours;

  @override
  void paint(Canvas canvas, Size size) {
    // Dimming marks first, so a ring over one widget never dims another's
    // pill.
    for (final t in targets) {
      if (t.clip.kind == ActionKind.point) _focus(canvas, size, t);
    }
    for (final t in targets) {
      switch (t.clip.kind) {
        case ActionKind.count:
          _count(canvas, t);
        case ActionKind.badge:
          _badge(canvas, t);
        case ActionKind.pill:
          _pill(canvas, size, t);
        case ActionKind.tip:
          _tip(canvas, size, t);
        case ActionKind.mark:
          _mark(canvas, t);
        case ActionKind.scan:
          _scan(canvas, t);
        case ActionKind.check:
          _check(canvas, t);
        case ActionKind.pulse:
          _pulse(canvas, t);
        case ActionKind.orbit:
          // Behind the widget, then in front of it: the half behind is cut
          // where the widget is.
          final shape = RRect.fromRectAndRadius(
            t.rect,
            Radius.circular(t.radius),
          );
          canvas
            ..save()
            ..clipPath(
              Path.combine(
                PathOperation.difference,
                Path()..addRect(Offset.zero & size),
                Path()..addRRect(shape),
              ),
            );
          paintOrbit(
            canvas,
            t.rect,
            t.radius,
            t.age,
            t.clip.length,
            _accentOn(t),
            OrbitHalf.back,
          );
          canvas.restore();
          paintOrbit(
            canvas,
            t.rect,
            t.radius,
            t.age,
            t.clip.length,
            _accentOn(t),
            OrbitHalf.front,
          );
        // Drawn by the stage on a layer of its own: it spills past the
        // screen.
        case ActionKind.burst || ActionKind.clip:
          break;
        case ActionKind.point ||
            ActionKind.type ||
            ActionKind.tap ||
            ActionKind.touch ||
            ActionKind.scroll ||
            ActionKind.drag:
          break;
      }
    }
  }

  // ── Focus ─────────────────────────────────────────────────────────────

  /// The accent as it reads on what is behind [t].
  Color _accentOn(MarkTarget t) =>
      readableOn(colours.accent, t.plate ?? const Color(0xFFFFFFFF));

  void _focus(Canvas canvas, Size size, MarkTarget t) {
    final env = markEnvelope(t.age, t.clip.length, rise: 0.45, fall: 0.35);
    final k = env.into * env.out;
    if (k <= 0) return;
    final style = t.clip.style.isEmpty ? 'ring' : t.clip.style;
    final hole = RRect.fromRectAndRadius(
      t.rect.inflate(6),
      Radius.circular(t.radius + 6),
    );
    final dim = style == 'spot' ? 0.62 : 0.34;
    final shade = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      Path()..addRRect(hole),
    );
    canvas.drawPath(
      shade,
      Paint()
        ..color = Color.fromRGBO(8, 9, 12, dim * k)
        ..maskFilter = style == 'spot'
            ? const MaskFilter.blur(BlurStyle.normal, 6)
            : null,
    );
    if (style == 'spot') return;
    final accent = _accentOn(t);
    if (style == 'brackets') {
      // Four corners slide in from further out and settle on the widget.
      final grow = 1 + 0.25 * (1 - env.into);
      final r = Rect.fromCenter(
        center: t.rect.center,
        width: (t.rect.width + 16) * grow,
        height: (t.rect.height + 16) * grow,
      );
      final arm = math.min(22.0, r.shortestSide * 0.3);
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round
        ..color = accent.withValues(alpha: k);
      for (final (c, dx, dy) in [
        (r.topLeft, 1.0, 1.0),
        (r.topRight, -1.0, 1.0),
        (r.bottomLeft, 1.0, -1.0),
        (r.bottomRight, -1.0, -1.0),
      ]) {
        canvas.drawPath(
          Path()
            ..moveTo(c.dx + dx * arm, c.dy)
            ..lineTo(c.dx, c.dy)
            ..lineTo(c.dx, c.dy + dy * arm),
          p,
        );
      }
      return;
    }
    // A ring that closes in from a little wider.
    final ring = hole.inflate(10 * (1 - env.into));
    canvas
      ..drawRRect(
        ring,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..color = accent.withValues(alpha: 0.18 * k)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      )
      ..drawRRect(
        ring,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = accent.withValues(alpha: k),
      );
  }

  // ── Count ─────────────────────────────────────────────────────────────

  void _count(Canvas canvas, MarkTarget t) {
    final para = t.paragraph, m = t.toScreen;
    if (para == null || m == null || t.age < 0) return;
    final c = t.clip;
    final own = para.text.toPlainText();
    final fmt = NumberLook.of(c.format.isEmpty ? own : c.format);
    final from = c.from ?? 0, to = c.to ?? 0;
    final p = c.length <= 0 ? 1.0 : (t.age / c.length).clamp(0.0, 1.0);
    final value = from + (to - from) * easeOutCubic(p);
    final words = fmt.write(value);
    final style = para.text.style ?? const TextStyle();
    final painter = TextPainter(
      text: TextSpan(
        text: words,
        style: style.copyWith(
          fontFeatures: [
            ...?style.fontFeatures,
            const FontFeature.tabularFigures(),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final box = Offset.zero & para.size;
    final right = switch (para.textAlign) {
      TextAlign.right || TextAlign.end => true,
      _ => false,
    };
    final centre = para.textAlign == TextAlign.center;
    final x = right
        ? box.width - painter.width
        : centre
        ? (box.width - painter.width) / 2
        : 0.0;
    canvas
      ..save()
      ..transform(m.storage)
      // The app's own figure is covered by the colour behind it, wide
      // enough for the longer of the two.
      ..drawRect(
        Rect.fromLTWH(
          math.min(0, x) - 2,
          -1,
          math.max(box.width, painter.width) + 4,
          box.height + 2,
        ),
        Paint()..color = t.plate ?? const Color(0xFFFFFFFF),
      );
    painter.paint(canvas, Offset(x, (box.height - painter.height) / 2));
    canvas.restore();
    painter.dispose();
  }

  // ── Badge ─────────────────────────────────────────────────────────────

  void _badge(Canvas canvas, MarkTarget t) {
    final env = markEnvelope(t.age, t.clip.length + 10);
    if (t.age < 0) return;
    final c = t.clip;
    final from = c.from ?? 1, to = c.to ?? 1;
    final p = c.length <= 0 ? 1.0 : (t.age / c.length).clamp(0.0, 1.0);
    final n = (from + (to - from) * easeOutCubic(p)).round();
    final label = n >= 100 ? '99+' : '$n';
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: colours.onAccent,
          fontSize: 12,
          fontWeight: FontWeight.w800,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final pop = easeOutBack((t.age / 0.35).clamp(0.0, 1.0), 2.2);
    final h = 22.0, w = math.max(h, painter.width + 12);
    final centre = t.rect.topRight + const Offset(-4, 4);
    canvas
      ..save()
      ..translate(centre.dx, centre.dy)
      ..scale(pop * env.out);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: w, height: h),
        Radius.circular(h / 2),
      ),
      Paint()..color = colours.accent,
    );
    painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
    canvas.restore();
    painter.dispose();
  }

  // ── Pill and tip ──────────────────────────────────────────────────────

  /// Where a plate of [size] sits beside [rect] at [place], [gap] away,
  /// kept inside the screen.
  static Offset _beside(
    Rect rect,
    Size size,
    String place,
    double gap,
    Size screen,
  ) {
    final c = switch (place) {
      'below' => Offset(rect.center.dx, rect.bottom + gap + size.height / 2),
      'left' => Offset(rect.left - gap - size.width / 2, rect.center.dy),
      'right' => Offset(rect.right + gap + size.width / 2, rect.center.dy),
      _ => Offset(rect.center.dx, rect.top - gap - size.height / 2),
    };
    return Offset(
      c.dx.clamp(size.width / 2 + 8, screen.width - size.width / 2 - 8),
      c.dy.clamp(size.height / 2 + 8, screen.height - size.height / 2 - 8),
    );
  }

  void _pill(Canvas canvas, Size screen, MarkTarget t) {
    if (t.age < 0) return;
    final env = markEnvelope(t.age, t.clip.length, fall: 0.25);
    final painter = TextPainter(
      text: TextSpan(
        text: t.clip.text,
        style: TextStyle(
          color: colours.onAccent,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final size = Size(painter.width + 28, painter.height + 14);
    final at = _beside(t.rect, size, t.clip.style, 12, screen);
    final pop = easeOutBack((t.age / 0.42).clamp(0.0, 1.0), 1.8);
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(0.6 + 0.4 * pop);
    final plate = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset.zero,
        width: size.width,
        height: size.height,
      ),
      Radius.circular(size.height / 2),
    );
    final a = env.into.clamp(0.0, 1.0) * env.out;
    canvas
      ..drawRRect(
        plate.shift(const Offset(0, 6)),
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, 0.18 * a)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      )
      ..saveLayer(
        plate.outerRect.inflate(2),
        Paint()..color = Color.fromRGBO(0, 0, 0, a),
      )
      ..drawRRect(plate, Paint()..color = colours.accent);
    painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
    canvas
      ..restore()
      ..restore();
    painter.dispose();
  }

  void _tip(Canvas canvas, Size screen, MarkTarget t) {
    if (t.age < 0) return;
    final env = markEnvelope(t.age, t.clip.length, rise: 0.25, fall: 0.25);
    final a = env.into * env.out;
    final painter = TextPainter(
      text: TextSpan(
        text: t.clip.text,
        style: const TextStyle(
          color: Color(0xFFFFFFFF),
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 220);
    final size = Size(painter.width + 20, painter.height + 12);
    final place = t.clip.style.isEmpty ? 'above' : t.clip.style;
    final at =
        _beside(t.rect, size, place, 12, screen) +
        Offset(0, (place == 'below' ? -1 : 1) * 6 * (1 - env.into));
    final plate = RRect.fromRectAndRadius(
      Rect.fromCenter(center: at, width: size.width, height: size.height),
      const Radius.circular(7),
    );
    // The arrow points at the widget from the plate's near edge.
    final arrow = Path();
    switch (place) {
      case 'below':
        arrow
          ..moveTo(at.dx - 6, plate.top)
          ..lineTo(at.dx, plate.top - 6)
          ..lineTo(at.dx + 6, plate.top);
      case 'left':
        arrow
          ..moveTo(plate.right, at.dy - 6)
          ..lineTo(plate.right + 6, at.dy)
          ..lineTo(plate.right, at.dy + 6);
      case 'right':
        arrow
          ..moveTo(plate.left, at.dy - 6)
          ..lineTo(plate.left - 6, at.dy)
          ..lineTo(plate.left, at.dy + 6);
      default:
        arrow
          ..moveTo(at.dx - 6, plate.bottom)
          ..lineTo(at.dx, plate.bottom + 6)
          ..lineTo(at.dx + 6, plate.bottom);
    }
    arrow.close();
    final ink = Paint()..color = colours.ink.withValues(alpha: 0.94 * a);
    canvas
      ..drawRRect(plate, ink)
      ..drawPath(arrow, ink)
      ..saveLayer(plate.outerRect, Paint()..color = Color.fromRGBO(0, 0, 0, a));
    painter.paint(canvas, Offset(plate.left + 10, plate.top + 6));
    canvas.restore();
    painter.dispose();
  }

  // ── Mark (a highlighter) ──────────────────────────────────────────────

  void _mark(Canvas canvas, MarkTarget t) {
    final para = t.paragraph, m = t.toScreen;
    if (para == null || m == null || t.age < 0) return;
    final own = para.text.toPlainText();
    final i = own.toLowerCase().indexOf(t.clip.text.toLowerCase());
    if (i < 0) return;
    final boxes = para.getBoxesForSelection(
      TextSelection(baseOffset: i, extentOffset: i + t.clip.text.length),
    );
    if (boxes.isEmpty) return;
    final env = markEnvelope(t.age, t.clip.length + 10);
    // The stroke runs left to right over the first 60% of the clip, a line
    // after the one above it.
    final lines = <Rect>[];
    for (final b in boxes) {
      final r = b.toRect();
      final j = lines.indexWhere((l) => (l.top - r.top).abs() < 1);
      if (j < 0) {
        lines.add(r);
      } else {
        lines[j] = lines[j].expandToInclude(r);
      }
    }
    final total = lines.fold(0.0, (a, r) => a + r.width);
    var reach =
        total * smoothStep((t.age / (t.clip.length * 0.6)).clamp(0.0, 1.0));
    final light = colours.accent.computeLuminance() > 0.3;
    final paint = Paint()
      ..color = colours.accent.withValues(alpha: (light ? 0.9 : 0.3) * env.out)
      ..blendMode = light ? BlendMode.multiply : BlendMode.srcOver;
    canvas
      ..save()
      ..transform(m.storage);
    for (final r in lines) {
      if (reach <= 0) break;
      final w = math.min(reach, r.width + 4);
      reach -= r.width;
      final band = Rect.fromLTWH(
        r.left - 2,
        r.top + r.height * 0.3,
        w,
        r.height * 0.62,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(band, Radius.circular(r.height * 0.12)),
        paint,
      );
    }
    canvas.restore();
  }

  // ── Scan ──────────────────────────────────────────────────────────────

  void _scan(Canvas canvas, MarkTarget t) {
    if (t.age < 0) return;
    final p = smoothStep((t.age / t.clip.length).clamp(0.0, 1.0));
    final fade =
        1 - smoothStep(((t.age - t.clip.length) / 0.3).clamp(0.0, 1.0));
    if (fade <= 0) return;
    final r = t.rect;
    final y = r.top + r.height * p;
    final accent = _accentOn(t);
    canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(r, Radius.circular(t.radius)));
    // What it has read is washed faintly in the accent.
    canvas
      ..drawRect(
        Rect.fromLTRB(r.left, r.top, r.right, y),
        Paint()..color = accent.withValues(alpha: 0.07 * fade),
      )
      ..drawRect(
        Rect.fromLTRB(r.left, y - 26, r.right, y),
        Paint()
          ..shader = ui.Gradient.linear(Offset(0, y - 26), Offset(0, y), [
            accent.withValues(alpha: 0),
            accent.withValues(alpha: 0.28 * fade),
          ]),
      )
      ..drawLine(
        Offset(r.left, y),
        Offset(r.right, y),
        Paint()
          ..strokeWidth = 6
          ..color = accent.withValues(alpha: 0.35 * fade)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      )
      ..drawLine(
        Offset(r.left, y),
        Offset(r.right, y),
        Paint()
          ..strokeWidth = 2
          ..color = accent.withValues(alpha: fade),
      )
      ..restore();
  }

  // ── Check ─────────────────────────────────────────────────────────────

  void _check(Canvas canvas, MarkTarget t) {
    if (t.age < 0) return;
    final len = t.clip.length <= 0 ? 0.8 : t.clip.length;
    double part(double a, double b) =>
        smoothStep(((t.age / len - a) / (b - a)).clamp(0.0, 1.0));
    final out = 1 - smoothStep(((t.age - len) / 0.35).clamp(0.0, 1.0));
    if (out <= 0) return;
    // On a small widget, over it; on a wide one, at its right end.
    final r = t.rect;
    final small = r.width < 90;
    final centre = small ? r.center : Offset(r.right - 22, r.center.dy);
    const radius = 15.0;
    final accent = _accentOn(t);
    final tickColour = accent.computeLuminance() > 0.45
        ? const Color(0xFF17181A)
        : const Color(0xFFFFFFFF);
    final ring = Path()
      ..addOval(Rect.fromCircle(center: centre, radius: radius));
    final drawn = part(0, 0.4);
    final fill = part(0.35, 0.5);
    canvas.drawCircle(
      centre,
      radius,
      Paint()..color = accent.withValues(alpha: fill * out),
    );
    for (final metric in ring.computeMetrics()) {
      canvas.drawPath(
        metric.extractPath(0, metric.length * drawn),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = accent.withValues(alpha: out),
      );
    }
    final tick = Path()
      ..moveTo(centre.dx - 6.5, centre.dy + 0.5)
      ..lineTo(centre.dx - 1.5, centre.dy + 5.5)
      ..lineTo(centre.dx + 7, centre.dy - 5);
    final drawTick = part(0.45, 0.75);
    for (final metric in tick.computeMetrics()) {
      canvas.drawPath(
        metric.extractPath(0, metric.length * drawTick),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = tickColour.withValues(alpha: out),
      );
    }
  }

  // ── Pulse ─────────────────────────────────────────────────────────────

  void _pulse(Canvas canvas, MarkTarget t) {
    if (t.age < 0 || t.age > t.clip.length + 1.4) return;
    const period = 1.4;
    final accent = _accentOn(t);
    for (var k = 0; k < 3; k++) {
      final start = k * period / 3;
      final local = t.age - start;
      if (local < 0) continue;
      final phase = (local % period) / period;
      // No new ring starts once the clip is over.
      if (t.age - phase * period > t.clip.length) continue;
      final e = easeOutCubic(phase);
      // The widget's own outline, spreading out from its edge: circles from
      // a round icon, rounded boxes from a button.
      final grow = 4 + 30 * e;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          t.rect.inflate(grow),
          Radius.circular(t.radius + grow),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5 * (1 - e) + 0.5
          ..color = accent.withValues(alpha: 0.7 * (1 - e)),
      );
    }
  }

  @override
  bool shouldRepaint(ActionMarksPainter old) => true;
}

/// Which half of an orbit's ring: the far one, behind what it rings, or
/// the near one, in front.
enum OrbitHalf {
  /// The far half.
  back,

  /// The near half, and the lit edge left behind.
  front,
}

/// How far an orbit's ring reaches past what it rings, at most, in its
/// points: room for it round a layer.
double orbitReach(Rect rect) => math.max(36, rect.width * 0.16) + 24;

/// One [half] of an orbit round [rect] (corners [radius]) [age] seconds
/// into a clip of [length]: a streak of light circling once on a tilted
/// ellipse, like a ring round a planet, a faint trace of the ring while it
/// runs, and, as it ends, the edge of [rect] lit and fading. [glow] is the
/// colour of the light round its white core: give it one that reads on
/// what is behind (see [readableOn]), or a light ground swallows it.
void paintOrbit(
  Canvas canvas,
  Rect rect,
  double radius,
  double age,
  double length,
  Color glow,
  OrbitHalf half,
) {
  if (age < 0 || age > length + 1) return;
  final p = length <= 0 ? 1.0 : (age / length).clamp(0.0, 1.0);
  final e = smoothStep(p);
  final c = rect.center;
  final rx = rect.width / 2 + math.max(22, rect.width * 0.14);
  final ry = rx * 0.3;
  const tilt = -12 * math.pi / 180;
  final ct = math.cos(tilt), st = math.sin(tilt);
  Offset at(double a) {
    final x = rx * math.cos(a), y = ry * math.sin(a);
    return c + Offset(x * ct - y * st, x * st + y * ct);
  }

  bool mine(double a) => (math.sin(a) >= 0) == (half == OrbitHalf.front);
  // In over the first tenth, out over the last.
  final envelope = math.min(
    (p / 0.1).clamp(0.0, 1.0),
    ((1 - p) / 0.12).clamp(0.0, 1.0),
  );
  if (age <= length && envelope > 0) {
    // The ring's faint trace.
    final trace = Path();
    var open = false;
    for (var k = 0; k <= 96; k++) {
      final a = k / 96 * 2 * math.pi;
      if (!mine(a)) {
        open = false;
        continue;
      }
      final q = at(a);
      if (open) {
        trace.lineTo(q.dx, q.dy);
      } else {
        trace.moveTo(q.dx, q.dy);
        open = true;
      }
    }
    canvas.drawPath(
      trace,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = glow.withValues(alpha: 0.3 * envelope),
    );
    // The streak: a head going once round from the left, a tail of a third
    // of the ring fading behind it.
    final head = math.pi + 2 * math.pi * e;
    final tail = 2.1 * math.min(1.0, p * 4);
    const n = 48;
    for (var k = 0; k < n; k++) {
      final a0 = head - tail * (1 - k / n),
          a1 = head - tail * (1 - (k + 1) / n);
      final mid = (a0 + a1) / 2;
      if (!mine(mid)) continue;
      final w = (k + 1) / n;
      final from = at(a0), to = at(a1);
      canvas
        ..drawLine(
          from,
          to,
          Paint()
            ..strokeWidth = 3 + 9 * w
            ..strokeCap = StrokeCap.round
            ..color = glow.withValues(alpha: 0.85 * math.pow(w, 1.3) * envelope)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
        )
        ..drawLine(
          from,
          to,
          Paint()
            ..strokeWidth = 0.8 + 2 * w
            ..strokeCap = StrokeCap.round
            ..color = Color.fromRGBO(
              255,
              255,
              255,
              0.95 * math.pow(w, 1.4) * envelope,
            ),
        );
    }
  }
  // The edge left lit: rising as the streak finishes, fading after.
  if (half == OrbitHalf.front) {
    final lit = age <= length
        ? ((p - 0.82) / 0.18).clamp(0.0, 1.0)
        : 1 - ((age - length) / 1).clamp(0.0, 1.0);
    if (lit > 0) {
      final edge = RRect.fromRectAndRadius(rect, Radius.circular(radius));
      canvas
        ..drawRRect(
          edge,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6
            ..color = glow.withValues(alpha: 0.45 * lit)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
        )
        ..drawRRect(
          edge,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = Color.fromRGBO(255, 255, 255, 0.85 * lit),
        );
    }
  }
}

/// How a figure is written: its prefix, grouping, decimals and suffix, read
/// from a pattern (`R#,##0.00`, `#%`) or from the figure as the app shows
/// it (`R1,028.50`).
class NumberLook {
  /// A look.
  const NumberLook({
    this.prefix = '',
    this.suffix = '',
    this.decimals = 0,
    this.grouping = false,
    this.decimal = '.',
    this.group = ',',
  });

  /// Before the digits.
  final String prefix;

  /// After them.
  final String suffix;

  /// How many digits after the point.
  final int decimals;

  /// Whether thousands are grouped.
  final bool grouping;

  /// The point and the grouping mark.
  final String decimal, group;

  /// [pattern] read: the run of digits, `#`, grouping marks and the point
  /// is the number; what is before and after it is the prefix and suffix.
  static NumberLook of(String pattern) {
    final m = RegExp(r'[#0-9](?:[#0-9,.  ]*[#0-9])?').firstMatch(pattern);
    if (m == null) return NumberLook(prefix: pattern);
    final digits = m.group(0)!;
    // The last of `.` and `,` with digits after it is the point, when there
    // are not three digits after it (that is grouping).
    var decimal = '.', group = ',', decimals = 0;
    final lastDot = digits.lastIndexOf('.'),
        lastComma = digits.lastIndexOf(',');
    final lastMark = math.max(lastDot, lastComma);
    if (lastMark >= 0) {
      final after = digits.length - lastMark - 1;
      final mark = digits[lastMark];
      final other = mark == '.' ? ',' : '.';
      final isPoint = after != 3 || digits.contains(other);
      if (isPoint) {
        decimal = mark;
        group = other;
        decimals = after;
      } else {
        group = mark;
        decimal = other;
      }
    }
    final grouping = digits
        .substring(
          0,
          decimals > 0 ? digits.lastIndexOf(decimal) : digits.length,
        )
        .contains(RegExp('[,.  ]'));
    if (digits.contains(' ') && grouping) group = ' ';
    return NumberLook(
      prefix: pattern.substring(0, m.start),
      suffix: pattern.substring(m.end),
      decimals: decimals,
      grouping: grouping,
      decimal: decimal,
      group: group,
    );
  }

  /// [v] written this way.
  String write(double v) {
    final neg = v < 0;
    final fixed = v.abs().toStringAsFixed(decimals);
    final parts = fixed.split('.');
    var whole = parts[0];
    if (grouping) {
      final b = StringBuffer();
      for (var i = 0; i < whole.length; i++) {
        if (i > 0 && (whole.length - i) % 3 == 0) b.write(group);
        b.write(whole[i]);
      }
      whole = b.toString();
    }
    final frac = decimals > 0 ? '$decimal${parts[1]}' : '';
    return '${neg ? '-' : ''}$prefix$whole$frac$suffix';
  }
}

/// A celebration at [origin] [age] seconds into a clip of [length]: pieces
/// of colour (from [colours]) thrown up and out, falling under gravity,
/// turning as they go, and fading over the last part of the clip. The
/// pieces are the same for the same [seed].
class BurstPainter extends CustomPainter {
  /// A burst.
  BurstPainter(
    this.origin,
    this.age,
    this.length,
    this.colours, {
    this.seed = 1,
  });

  /// Where it bursts from.
  final Offset origin;

  /// Seconds since it began, and how long it lasts.
  final double age, length;

  /// Its colours.
  final List<Color> colours;

  /// Which pieces.
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    if (age < 0 || age > length || colours.isEmpty) return;
    var state = (seed * 2654435761 + 1) % 2147483648;
    double next() {
      state = (state * 1103515245 + 12345) % 2147483648;
      return state / 2147483648;
    }

    const gravity = 1500.0, drag = 1.6;
    final fade = 1 - ((age - length * 0.65) / (length * 0.35)).clamp(0.0, 1.0);
    // Away from the start, as drag slows it: (1 - e^{-k t}) / k.
    final carried = (1 - math.exp(-drag * age)) / drag;
    for (var i = 0; i < 72; i++) {
      final angle = -math.pi / 2 + (next() - 0.5) * math.pi * 0.95;
      final speed = 520 + next() * 900;
      final w = 9 + next() * 12, h = w * (0.4 + next() * 0.5);
      final spin = (next() - 0.5) * 18;
      final colour =
          colours[(next() * colours.length).floor() % colours.length];
      final round = next() < 0.3;
      final delay = next() * 0.08;
      final t = age - delay;
      if (t <= 0) continue;
      final pos =
          origin +
          Offset(
            math.cos(angle) * speed * carried,
            math.sin(angle) * speed * carried + 0.5 * gravity * t * t * 0.55,
          );
      canvas
        ..save()
        ..translate(pos.dx, pos.dy)
        ..rotate(spin * t);
      final paint = Paint()..color = colour.withValues(alpha: fade);
      if (round) {
        canvas.drawCircle(Offset.zero, w * 0.45, paint);
      } else {
        // A strip turning over: narrow as it shows its edge.
        final face = math.cos(spin * t * 1.3).abs();
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: w,
              height: h * face + 0.6,
            ),
            const Radius.circular(1.2),
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(BurstPainter old) => true;
}
