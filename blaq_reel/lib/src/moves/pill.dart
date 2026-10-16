import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/widgets.dart';

import '../layer.dart';
import '../time.dart';
import 'move.dart';

/// Where a [PillPop] sits against its part.
enum PillPlace {
  /// Over the part, centred on it.
  above,

  /// Under it.
  below,

  /// To its left.
  left,

  /// To its right.
  right,

  /// On it.
  center,
}

/// A pill that pops in beside a part of a screen, `Saved` or `Sent`: it
/// grows past its size and settles (0.6, 1.04, 1) with a soft glow in
/// [accent], an optional tick drawing its stroke in a disc of [accent], and
/// fades at [until].
///
/// It keeps inside the screen: placed above a part too near the top, it
/// sits below it instead.
class PillPop extends ScreenMove {
  @override
  final Pick? where;

  @override
  final Rect? box;

  @override
  final Duration at;

  @override
  final Duration? until;

  /// What it says.
  final String text;

  /// Whether a tick draws itself at its start.
  final bool tick;

  /// Whether it glows as it pops.
  final bool glow;

  /// Where it sits against the part.
  final PillPlace place;

  /// Its fill, and its words' colour.
  final Color fill, ink;

  /// The glow and the tick's disc.
  final Color accent;

  /// The words' face; the size is [size].
  final TextStyle style;

  /// The words' size, in the screen's units.
  final double size;

  /// A pill.
  const PillPop({
    this.where,
    this.box,
    required this.at,
    this.until,
    required this.text,
    this.tick = false,
    this.glow = true,
    this.place = PillPlace.above,
    this.fill = const Color(0xFF17181A),
    this.ink = const Color(0xFFFFFFFF),
    this.accent = const Color(0xFFFFD97A),
    this.style = const TextStyle(fontWeight: FontWeight.w700),
    this.size = 17,
  }) : assert(where != null || box != null);

  @override
  bool get overDim => true;

  /// How big it is at [t]: popping past its size and settling.
  double scaleAt(Duration t) {
    if (t < at) return 0;
    final grow = progress(t, at, at + 220.ms, curve: Curves.easeOut);
    final settle = progress(
      t,
      at + 220.ms,
      at + 380.ms,
      curve: Curves.easeInOut,
    );
    final s = 0.6 + 0.44 * grow - 0.04 * settle;
    final out = until == null ? 0.0 : progress(t, until!, until! + 260.ms);
    return s * (1 - 0.06 * out);
  }

  /// How strongly it shows at [t], 0 to 1.
  double shownAt(Duration t) {
    if (t < at) return 0;
    final inn = progress(t, at, at + 120.ms);
    final out = until == null
        ? 0.0
        : progress(t, until!, until! + 260.ms, curve: Curves.easeIn);
    return inn * (1 - out);
  }

  @override
  void paint(Canvas canvas, Size screen, Duration t, MoveTarget target) {
    final alpha = shownAt(t);
    if (alpha <= 0) return;
    final words = TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(
          fontSize: size,
          color: ink.withValues(alpha: ink.a * alpha),
          height: 1.1,
          letterSpacing: size * 0.01,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final h = size * 2.3;
    final disc = tick ? h - size * 0.7 : 0.0;
    final padL = tick ? (h - disc) / 2 : size * 1.0;
    final padR = size * 1.0;
    final w = padL + (tick ? disc + size * 0.5 : 0) + words.width + padR;

    // Beside the part, kept inside the screen.
    final r = target.rect;
    const gap = 10.0, edge = 12.0;
    final top = screen.height * 0.075;
    var where = place;
    if (where == PillPlace.above && r.top - gap - h < top) {
      where = PillPlace.below;
    }
    if (where == PillPlace.below && r.bottom + gap + h > screen.height - edge) {
      where = PillPlace.above;
    }
    var c = switch (where) {
      PillPlace.above => Offset(r.center.dx, r.top - gap - h / 2),
      PillPlace.below => Offset(r.center.dx, r.bottom + gap + h / 2),
      PillPlace.left => Offset(r.left - gap - w / 2, r.center.dy),
      PillPlace.right => Offset(r.right + gap + w / 2, r.center.dy),
      PillPlace.center => r.center,
    };
    c = Offset(
      c.dx.clamp(
        edge + w / 2,
        math.max(edge + w / 2, screen.width - edge - w / 2),
      ),
      c.dy.clamp(
        top + h / 2,
        math.max(top + h / 2, screen.height - edge - h / 2),
      ),
    );

    final s = scaleAt(t);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(s);
    final pill = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: w, height: h),
      Radius.circular(h / 2),
    );
    if (glow) {
      // Bright as it lands, then a soft halo.
      final burst =
          1 - progress(t, at + 120.ms, at + 700.ms, curve: Curves.easeOut);
      canvas.drawRRect(
        pill.inflate(4 + 6 * burst),
        Paint()
          ..color = accent.withValues(alpha: (0.32 + 0.38 * burst) * alpha)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 9 + 5 * burst),
      );
    }
    // A soft shadow under it.
    canvas.drawRRect(
      pill.shift(const Offset(0, 4)),
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, 0.22 * alpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    canvas.drawRRect(
      pill,
      Paint()..color = fill.withValues(alpha: fill.a * alpha),
    );
    canvas.drawRRect(
      pill.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = ink.withValues(alpha: 0.12 * alpha),
    );

    var x = -w / 2 + padL;
    if (tick) {
      final grow = progress(
        t,
        at + 80.ms,
        at + 300.ms,
        curve: Curves.easeOutBack,
      );
      final dc = Offset(x + disc / 2, 0);
      canvas.drawCircle(
        dc,
        disc / 2 * grow,
        Paint()..color = accent.withValues(alpha: alpha),
      );
      final on = accent.computeLuminance() > 0.45
          ? const Color(0xFF17181A)
          : const Color(0xFFFFFFFF);
      final d = disc;
      final path = Path()
        ..moveTo(dc.dx - d * 0.24, dc.dy + d * 0.02)
        ..lineTo(dc.dx - d * 0.06, dc.dy + d * 0.2)
        ..lineTo(dc.dx + d * 0.26, dc.dy - d * 0.18);
      final drawn = progress(
        t,
        at + 220.ms,
        at + 560.ms,
        curve: Curves.easeInOut,
      );
      if (drawn > 0) {
        final metrics = path.computeMetrics().toList();
        final total = metrics.fold<double>(0, (p, m) => p + m.length);
        var left = total * drawn;
        final part = Path();
        for (final PathMetric m in metrics) {
          if (left <= 0) break;
          part.addPath(m.extractPath(0, math.min(left, m.length)), Offset.zero);
          left -= m.length;
        }
        canvas.drawPath(
          part,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = d * 0.13
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = on.withValues(alpha: alpha),
        );
      }
      x += disc + size * 0.5;
    }
    words.paint(canvas, Offset(x, -words.height / 2));
    canvas.restore();
  }
}
