import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../narration/plan.dart' show formatFigure;
import '../time.dart';
import 'diagram.dart';

/// Rows adding up, beside the phone: copies of the real rows (or chips with
/// their amounts) stack one by one, a rule draws itself under them, and the
/// total under the rule counts up to what they come to, in the figure
/// format a count uses.
///
/// The figure is [to] when given, else the chips' amounts and the figures
/// the copied rows show (the last number in each, with what is written
/// before it: `R420.00`), added up.
class TotalDiagram extends FrameDiagram {
  @override
  final List<DiagramPart> parts;

  /// The rows, in order.
  final List<DiagramSource> rows;

  /// When each row arrives, on the scene's clock.
  final List<Duration> arrivals;

  /// When the figure starts counting, and when it lands.
  final Duration count, counted;

  @override
  final Duration at;

  /// When it starts to leave; it has gone 0.4 s later.
  final Duration leave;

  /// Beside the figure: `Total`.
  final String label;

  /// The figure; null adds up the rows.
  final double? to;

  /// The figure's format, as a count's; null reads it from the rows.
  final String? prefix;

  /// Written after the figure.
  final String suffix;

  /// Places after the point; null reads them from the rows.
  final int? decimals;

  /// What joins the thousands, and what marks the decimals.
  final String group, point;

  /// Where it is drawn and how the phone made room.
  final DiagramRoom room;

  /// Its colours and type.
  final DiagramStyle style;

  /// How large a copy is on the phone, in the frame's units per screen
  /// unit.
  final double phoneScale;

  /// A total.
  const TotalDiagram({
    required this.parts,
    required this.rows,
    required this.arrivals,
    required this.count,
    required this.counted,
    required this.at,
    required this.leave,
    required this.room,
    required this.style,
    this.label = 'Total',
    this.to,
    this.prefix,
    this.suffix = '',
    this.decimals,
    this.group = ',',
    this.point = '.',
    this.phoneScale = 0.4,
  });

  @override
  Duration get until => leave + 400.ms;

  /// The figure [pieces] come to, with the prefix and places to write it
  /// in.
  ({double value, String prefix, int decimals}) sum(List<DiagramPiece> pieces) {
    var value = 0.0;
    String? lead;
    var places = 0;
    for (final p in pieces) {
      final amount = p.item.amount;
      if (amount != null) {
        value += amount;
        if (amount % 1 != 0) places = math.max(places, 2);
        continue;
      }
      final copy = p.copy;
      if (copy == null) continue;
      final f = figureIn(copy.texts, point: point);
      if (f == null) continue;
      value += f.value;
      lead ??= f.prefix;
      places = math.max(places, f.decimals);
    }
    return (
      value: to ?? value,
      prefix: prefix ?? lead ?? '',
      decimals: decimals ?? places,
    );
  }

  @override
  Widget build(Duration t, Size stage, List<List<DiagramCopy>> copies) {
    final a = room.area;
    final pieces = piecesOf(rows, copies, most: 8);
    final n = pieces.length;
    // Rows from one name arrive together, a beat apart.
    final times = <Duration>[];
    for (var s = 0, k = 0; s < rows.length; s++) {
      final many = pieces
          .skip(k)
          .takeWhile((p) => identical(p.item, rows[s].item))
          .length;
      for (var j = 0; j < many; j++) {
        times.add(
          arrivals[s] + (math.min(220, 600 ~/ math.max(1, many)) * j).ms,
        );
      }
      k += many;
    }
    final natural = pieces
        .firstWhere((p) => p.copy != null, orElse: () => pieces.first)
        .natural;
    final gap = stage.shortestSide * 0.022;
    final totalH = math.min(
      a.height * 0.24,
      math.max(style.size * 3.2, natural.height * phoneScale * 1.1),
    );
    // A gutter on the left for the plus signs.
    final gutter = n > 1 ? style.size * 2.2 : 0.0;
    final stackArea = Rect.fromLTRB(
      a.left + gutter,
      a.top,
      a.right,
      a.bottom - totalH - gap * 2,
    );
    final grid = gridIn(
      stackArea,
      n,
      natural,
      // Two columns in a band wider than tall (under the phone in a tall
      // frame), the total across both.
      columns: a.width > a.height * 1.6 && n > 2 ? 2 : 1,
      center: stackArea.center,
      most: phoneScale * 1.35,
      spacing: 0.12,
      // Room between columns for the second column's plus signs.
      columnGap: gutter / stackArea.width,
    );
    // The stack, the rule and the total sit together, centred in the area.
    final height = grid.bounds.height + gap * 2 + totalH;
    final drop = (a.top + (a.height - height) / 2) - grid.bounds.top;
    final slots = [for (final b in grid.boxes) b.shift(Offset(0, drop))];
    final bounds = grid.bounds.shift(Offset(0, drop));
    final width = bounds.width;
    final left = bounds.left;
    final ruleY = bounds.bottom + gap;
    final leaving = 1 - progress(t, leave, until, curve: Curves.easeInCubic);
    final f = sum(pieces);
    // The total's row: as wide as the rows, or as its words need (within
    // the area, the type smaller only if it must be).
    final figureStyle = style
        .display(style.cardInk, scale: totalH * 0.42 / style.size)
        .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final nameStyle = style.text(
      style.cardInk,
      scale: totalH * 0.3 / style.size,
      weight: FontWeight.w700,
    );
    String written(double v) => formatFigure(
      v,
      decimals: f.decimals,
      group: group,
      point: point,
      prefix: f.prefix,
      suffix: suffix,
    );
    final pad = totalH * 0.32;
    final need =
        layoutText(written(f.value), figureStyle).width +
        layoutText(style.cased(label), nameStyle).width +
        pad * 3;
    final fit = math.min(1.0, a.width / need);
    final boxWidth = math.min(a.width, math.max(width, need * fit));
    final boxLeft = (left + width / 2 - boxWidth / 2)
        .clamp(a.left, math.max(a.left, a.right - boxWidth))
        .toDouble();
    final totalBox = Rect.fromLTWH(boxLeft, ruleY + gap, boxWidth, totalH);

    final children = <Widget>[];
    for (var i = 0; i < n; i++) {
      final p = pieces[i];
      final start = times[i];
      final pose = arriving(
        t,
        slots[i],
        from: start,
        to: start + 600.ms,
        copy: p.copy,
        bow: stage.shortestSide * 0.035,
      );
      final amount = p.copy == null && p.item.amount != null
          ? formatFigure(
              p.item.amount!,
              decimals: f.decimals,
              group: group,
              point: point,
              prefix: f.prefix,
              suffix: suffix,
            )
          : null;
      children.add(
        pieceWidget(
          p,
          PiecePose(
            pose.box,
            angle: pose.angle,
            opacity: pose.opacity * leaving,
            lift: pose.lift,
          ),
          style,
          key: ValueKey('row $i'),
          amount: amount,
        ),
      );
    }
    children.add(
      Positioned.fill(
        child: DiagramPaint((canvas, _) {
          // A plus on each row after the first, as it lands.
          for (var i = 1; i < n; i++) {
            final s = progress(t, times[i] + 380.ms, times[i] + 640.ms);
            paintBadge(
              canvas,
              Offset(slots[i].left - gutter / 2, slots[i].center.dy),
              '+',
              style: style,
              size: style.size * 1.7,
              opacity: s * leaving,
              scale: Ease.pop.transform(s),
            );
          }
          // The rule, left to right.
          final r = progress(
            t,
            count - 300.ms,
            count + 60.ms,
            curve: Curves.easeInOutCubic,
          );
          if (r > 0) {
            canvas.drawLine(
              Offset(left, ruleY),
              Offset(left + width * r, ruleY),
              Paint()
                ..strokeWidth = math.max(1.2, stage.shortestSide * 0.004)
                ..strokeCap = StrokeCap.round
                ..color = style.ink.withValues(alpha: 0.75 * leaving),
            );
          }
          // The total: its label, and the figure running up.
          final shown = progress(t, count - 120.ms, count + 200.ms);
          if (shown <= 0) return;
          final landed = progress(t, counted, counted + 500.ms);
          paintCard(
            canvas,
            totalBox,
            radius: math.min(totalBox.height * 0.3, 12),
            fill: style.card,
            style: style,
            opacity: shown * leaving,
            ring: style.mark,
            ringStrength: math.sin(math.pi * landed) * 0.9,
          );
          final value = progress(t, count, counted, curve: Curves.easeOutCubic);
          final counting = t < counted;
          final figure = layoutText(
            written(f.value * value),
            figureStyle.copyWith(
              fontSize: figureStyle.fontSize! * fit,
              fontFeatures: counting ? null : const [],
            ),
            opacity: shown * leaving,
          );
          final name = layoutText(
            style.cased(label),
            nameStyle.copyWith(fontSize: nameStyle.fontSize! * fit),
            opacity: shown * leaving,
            maxWidth: math.max(10, totalBox.width - figure.width - pad * 3),
          );
          name.paint(
            canvas,
            Offset(totalBox.left + pad, totalBox.center.dy - name.height / 2),
          );
          figure.paint(
            canvas,
            Offset(
              totalBox.right - pad - figure.width,
              totalBox.center.dy - figure.height / 2,
            ),
          );
        }, stamp: t),
      ),
    );
    return Stack(children: children);
  }
}
