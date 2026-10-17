import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../layer.dart';
import '../narration/plan.dart' show formatFigure;
import '../time.dart';
import 'move.dart';

/// A figure on a screen counting up to its value: a patch in the colour
/// behind it covers the real figure, and the number runs over it from
/// [from] to [to], easing out, from [at] to [end].
///
/// The number is set in the real figure's own type when the stage finds its
/// text under the part (the face, weight, colour and size the app set it
/// in), else in [style] at a size matched to the box. It is written by
/// [formatFigure]: [decimals] places, thousands joined by [group], between
/// [prefix] and [suffix]. No currency is assumed.
class CountUp extends ScreenMove {
  @override
  final Pick? where;

  @override
  final Rect? box;

  @override
  final Duration at;

  /// When it reaches [to].
  final Duration end;

  /// When the patch goes, showing the real figure again; null keeps it.
  @override
  final Duration? until;

  /// Where it counts from and to.
  final double from, to;

  /// Places after the point.
  final int decimals;

  /// What joins the thousands, and what marks the decimals.
  final String group, point;

  /// Written before and after the figure: `R`, `$`, ` kg`.
  final String prefix, suffix;

  /// The patch's colour, over what was read under the part.
  final Color? background;

  /// The figure's colour, over the real figure's.
  final Color? color;

  /// The face when no text is found under the part.
  final TextStyle style;

  /// A count.
  const CountUp({
    this.where,
    this.box,
    required this.at,
    required this.end,
    this.until,
    this.from = 0,
    required this.to,
    this.decimals = 2,
    this.group = ',',
    this.point = '.',
    this.prefix = '',
    this.suffix = '',
    this.background,
    this.color,
    this.style = const TextStyle(fontWeight: FontWeight.w700),
  }) : assert(where != null || box != null);

  @override
  bool get overDim => false;

  @override
  bool get readsScreen => true;

  /// The figure as written at [t].
  String textAt(Duration t) {
    final p = progress(t, at, end, curve: Curves.easeOutCubic);
    return formatFigure(
      from + (to - from) * p,
      decimals: decimals,
      group: group,
      point: point,
      prefix: prefix,
      suffix: suffix,
    );
  }

  @override
  void paint(Canvas canvas, Size screen, Duration t, MoveTarget target) {
    if (t < at) return;
    final gone = until == null
        ? 0.0
        : progress(t, until!, until! + 250.ms, curve: Curves.easeInOut);
    final alpha = progress(t, at, at + 120.ms) * (1 - gone);
    if (alpha <= 0) return;
    final rect = target.rect;
    final text = target.textRect;
    // Over the real figure: its text's line, as wide as the box or the text
    // (a box drawn a little loose never covers the label above it).
    final patch =
        (text == null
                ? rect
                : Rect.fromLTRB(
                    math.min(text.left, rect.left),
                    text.top,
                    math.max(text.right, rect.right),
                    text.bottom,
                  ))
            .inflate(2);
    final ground = background ?? target.ground ?? const Color(0xFFFFFFFF);
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        patch,
        Radius.circular(math.min(8, patch.height / 4)),
      ),
      Paint()..color = ground.withValues(alpha: ground.a * alpha),
    );

    final counting = t < end;
    final light = ground.computeLuminance() > 0.45;
    final found = target.style;
    var face =
        (found ??
                style.copyWith(
                  fontSize: rect.height * 0.72,
                  color: light
                      ? const Color(0xFF17181A)
                      : const Color(0xFFFFFFFF),
                ))
            .copyWith(
              // Figures of one width while they run, so the number holds
              // still; the real figure's own once it lands.
              fontFeatures: counting
                  ? const [FontFeature.tabularFigures()]
                  : found?.fontFeatures,
            );
    if (color != null) face = face.copyWith(color: color);
    face = face.copyWith(color: face.color?.withValues(alpha: alpha));
    final painter = TextPainter(
      text: TextSpan(text: textAt(t), style: face),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    // Shrunk to fit the patch if it runs wider.
    final room = patch.width - 4;
    final scale = painter.width > room ? room / painter.width : 1.0;
    final w = painter.width * scale, h = painter.height * scale;
    final left = text == null
        ? rect.left + 2
        : switch (target.align) {
            TextAlign.right || TextAlign.end => text.right - w,
            TextAlign.center => text.center.dx - w / 2,
            _ => text.left,
          };
    final top = text == null ? rect.center.dy - h / 2 : text.top;
    canvas.save();
    canvas.clipRect(patch);
    canvas.translate(
      left.clamp(patch.left, math.max(patch.left, patch.right - w)),
      top,
    );
    canvas.scale(scale);
    painter.paint(canvas, Offset.zero);
    canvas.restore();
  }
}
