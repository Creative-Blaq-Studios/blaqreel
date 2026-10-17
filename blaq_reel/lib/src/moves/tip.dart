import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../layer.dart';
import '../time.dart';
import 'move.dart';

/// Which side of its control a [TipPop] sits on.
enum TipPlace {
  /// Above it, or below when there is no room above.
  auto,

  /// Above it.
  above,

  /// Below it.
  below,
}

/// A tooltip that names a control: a rounded bubble with a small arrow
/// pointing at the part, `Save` or `Add a spend`. It rises from its arrow's
/// tip with a soft overshoot, and fades at [until].
///
/// It keeps inside the screen (the arrow still points at the part), and
/// prefers the side above the control, so a fingertip arriving from below
/// does not cover it.
class TipPop extends ScreenMove {
  @override
  final Pick? where;

  @override
  final Rect? box;

  @override
  final Duration at;

  @override
  final Duration? until;

  /// What it says; long words wrap to two rows.
  final String text;

  /// Which side of the part it sits on.
  final TipPlace place;

  /// The bubble's colour, and its words'.
  final Color fill, ink;

  /// The words' face; the size is [size].
  final TextStyle style;

  /// The words' size, in the screen's units.
  final double size;

  /// A tip.
  const TipPop({
    this.where,
    this.box,
    required this.at,
    this.until,
    required this.text,
    this.place = TipPlace.auto,
    this.fill = const Color(0xFF17181A),
    this.ink = const Color(0xFFFFFFFF),
    this.style = const TextStyle(fontWeight: FontWeight.w700),
    this.size = 21,
  }) : assert(where != null || box != null);

  @override
  bool get overDim => true;

  /// How big it is at [t]: rising from the arrow's tip, a touch past its size
  /// and settling.
  double scaleAt(Duration t) {
    if (t < at) return 0;
    final grow = progress(t, at, at + 260.ms, curve: Curves.easeOutBack);
    final out = until == null ? 0.0 : progress(t, until!, until! + 220.ms);
    return (0.8 + 0.2 * grow) * (1 - 0.05 * out);
  }

  /// How strongly it shows at [t], 0 to 1.
  double shownAt(Duration t) {
    if (t < at) return 0;
    final inn = progress(t, at, at + 150.ms);
    final out = until == null
        ? 0.0
        : progress(t, until!, until! + 220.ms, curve: Curves.easeIn);
    return inn * (1 - out);
  }

  @override
  void paint(Canvas canvas, Size screen, Duration t, MoveTarget target) {
    final alpha = shownAt(t);
    if (alpha <= 0) return;
    const edge = 12.0, gap = 7.0;
    TextPainter set(Color color) => TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(
          fontSize: size,
          color: color,
          height: 1.15,
          letterSpacing: size * 0.005,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: screen.width * 0.7);
    final words = set(ink);
    final w = words.width + size * 1.7;
    final h = math.max(size * 2.3, words.height + size * 1.1);
    final arrowW = size * 1.0, arrowH = size * 0.55;

    // The side with room: the top is kept clear of the status bar.
    final r = target.rect;
    final top = screen.height * 0.075;
    final fitsAbove = r.top - gap - arrowH - h >= top;
    final fitsBelow = r.bottom + gap + arrowH + h <= screen.height - edge;
    final above = switch (place) {
      TipPlace.above => true,
      TipPlace.below => false,
      TipPlace.auto => fitsAbove || !fitsBelow,
    };
    final tipX = r.center.dx
        .clamp(edge + arrowW, screen.width - edge - arrowW)
        .toDouble();
    final tipY = above ? r.top - gap : r.bottom + gap;
    final cx = tipX
        .clamp(
          edge + w / 2,
          math.max(edge + w / 2, screen.width - edge - w / 2),
        )
        .toDouble();
    final cy0 = above ? tipY - arrowH - h / 2 : tipY + arrowH + h / 2;
    final cy = cy0
        .clamp(top + h / 2, math.max(top + h / 2, screen.height - edge - h / 2))
        .toDouble();
    final body = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, cy), width: w, height: h),
      Radius.circular(math.min(h * 0.36, size * 0.95)),
    );
    // The arrow's base sits on the bubble's near edge, its tip on the part.
    final ax = tipX
        .clamp(
          body.left + body.tlRadiusX + arrowW / 2,
          math.max(
            body.left + body.tlRadiusX + arrowW / 2,
            body.right - body.trRadiusX - arrowW / 2,
          ),
        )
        .toDouble();
    final baseY = above ? body.bottom : body.top;
    final arrow = Path()
      ..moveTo(ax - arrowW / 2, baseY + (above ? -1 : 1))
      ..lineTo(tipX, above ? baseY + arrowH : baseY - arrowH)
      ..lineTo(ax + arrowW / 2, baseY + (above ? -1 : 1))
      ..close();
    final bubble = Path.combine(
      PathOperation.union,
      Path()..addRRect(body),
      arrow,
    );

    canvas.save();
    // It grows from where it points.
    canvas.translate(tipX, above ? baseY + arrowH : baseY - arrowH);
    canvas.scale(scaleAt(t));
    canvas.translate(-tipX, -(above ? baseY + arrowH : baseY - arrowH));
    canvas.drawPath(
      bubble.shift(const Offset(0, 4)),
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, 0.26 * alpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    canvas.drawPath(
      bubble,
      Paint()..color = fill.withValues(alpha: fill.a * alpha),
    );
    canvas.drawPath(
      bubble,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = ink.withValues(alpha: 0.14 * alpha),
    );
    final shown = set(ink.withValues(alpha: ink.a * alpha));
    shown.paint(canvas, Offset(cx - shown.width / 2, cy - shown.height / 2));
    canvas.restore();
  }
}
