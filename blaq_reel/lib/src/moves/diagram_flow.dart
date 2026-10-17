import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../time.dart';
import 'diagram.dart';

/// Steps joined by arrows, beside the phone: each node a copy of a part,
/// a whole screen as a thumbnail, or a chip, its caption under it. The
/// path arrives faint; each node lights as it is said (a ring in the
/// accent, a small pop, its caption in full ink), the arrow into it
/// drawing itself first.
///
/// The nodes run in a row where the room is wider than tall, else in a
/// column, unless [direction] says.
class FlowDiagram extends FrameDiagram {
  @override
  final List<DiagramPart> parts;

  /// The nodes, in order.
  final List<DiagramSource> nodes;

  /// When each node lights, on the scene's clock.
  final List<Duration> lights;

  @override
  final Duration at;

  /// When it starts to leave; it has gone 0.4 s later.
  final Duration leave;

  /// `auto`, `row` or `column`.
  final String direction;

  /// Where it is drawn and how the phone made room.
  final DiagramRoom room;

  /// Its colours and type.
  final DiagramStyle style;

  /// How large a copy is on the phone, in the frame's units per screen
  /// unit.
  final double phoneScale;

  /// A flow.
  const FlowDiagram({
    required this.parts,
    required this.nodes,
    required this.lights,
    required this.at,
    required this.leave,
    required this.room,
    required this.style,
    this.direction = 'auto',
    this.phoneScale = 0.4,
  });

  @override
  Duration get until => leave + 400.ms;

  /// Whether the nodes run in a row.
  bool get row =>
      direction == 'row' ||
      (direction != 'column' && room.area.width >= room.area.height * 1.15);

  @override
  Widget build(Duration t, Size stage, List<List<DiagramCopy>> copies) {
    final a = room.area;
    final pieces = piecesOf(nodes, copies, every: false);
    final n = pieces.length;
    final leaving = 1 - progress(t, leave, until, curve: Curves.easeInCubic);
    final along = row ? a.width : a.height;
    final arrow = math.min(along * 0.1, stage.shortestSide * 0.09);
    final each = (along - arrow * (n - 1)) / n;
    final caption = style.size * 1.5;
    final pad = style.size * 0.5;

    // Each node's cell, and its tile within it (the caption under it).
    final cells = [
      for (var i = 0; i < n; i++)
        row
            ? Rect.fromLTWH(a.left + i * (each + arrow), a.top, each, a.height)
            : Rect.fromLTWH(a.left, a.top + i * (each + arrow), a.width, each),
    ];
    final tiles = <Rect>[];
    final most = phoneScale * 1.4;
    for (var i = 0; i < n; i++) {
      final p = pieces[i];
      final cell = cells[i];
      final hasCaption = p.item.label != null && p.copy != null;
      final room = Rect.fromLTRB(
        cell.left + pad,
        cell.top + pad,
        cell.right - pad,
        cell.bottom - pad - (hasCaption ? caption : 0),
      );
      if (p.copy == null) {
        // A chip: as wide as its words need, within the cell.
        final h = math.min(room.height, style.size * 3.4);
        final words = layoutText(
          style.cased(p.item.spoken ?? ''),
          style.text(style.cardInk, scale: h * 0.36 / style.size),
        );
        final w = math.min(room.width, words.width + h * 1.1);
        tiles.add(Rect.fromCenter(center: room.center, width: w, height: h));
      } else {
        tiles.add(fitIn(room, p.natural, most: most));
      }
    }
    // Keep the tiles on one line across the row (or one axis down the
    // column), so the arrows run straight.
    final line = row
        ? tiles.map((r) => r.center.dy).reduce(math.min)
        : a.center.dx;
    for (var i = 0; i < n; i++) {
      final r = tiles[i];
      tiles[i] = row
          ? r.shift(Offset(0, line - r.center.dy))
          : r.shift(Offset(line - r.center.dx, 0));
    }

    final children = <Widget>[];
    for (var i = 0; i < n; i++) {
      final p = pieces[i];
      final arrive = at + (70 * i).ms;
      final shown = Ease.out.transform(progress(t, arrive, arrive + 320.ms));
      final lit = progress(t, lights[i], lights[i] + 340.ms, curve: Ease.out);
      final bump = math.sin(math.pi * lit) * 0.06;
      final box = scaled(
        tiles[i].shift(Offset(0, 5 * (1 - shown))),
        (0.94 + 0.06 * shown) * (1 + bump),
      );
      children.add(
        pieceWidget(
          p,
          PiecePose(
            box,
            opacity: shown * (0.55 + 0.45 * lit) * leaving,
            lift: 0.3 + 0.7 * lit,
          ),
          style,
          key: ValueKey('node $i'),
          ring: style.mark,
          ringStrength: lit,
          dim: 1 - lit,
        ),
      );
    }
    children.add(
      Positioned.fill(
        child: DiagramPaint((canvas, _) {
          for (var i = 0; i < n; i++) {
            final shown = progress(t, at + (70 * i).ms, at + (70 * i + 320).ms);
            final lit = progress(t, lights[i], lights[i] + 340.ms);
            // The caption under a copy.
            final p = pieces[i];
            if (p.item.label != null && p.copy != null) {
              final words = layoutText(
                style.cased(p.item.label!),
                style.text(
                  style.ink,
                  scale: 1.05,
                  weight: lit > 0.5 ? FontWeight.w800 : FontWeight.w600,
                ),
                opacity: shown * (0.5 + 0.5 * lit) * leaving,
                maxWidth: cells[i].width - pad,
                center: true,
              );
              words.paint(
                canvas,
                Offset(
                  tiles[i].center.dx - words.width / 2,
                  tiles[i].bottom + pad * 0.9,
                ),
              );
            }
            if (i == 0) continue;
            // The arrow into it: faint as the path arrives, then drawn in
            // the accent just before it lights.
            final prev = tiles[i - 1], next = tiles[i];
            final g = pad * 0.9;
            final s = row
                ? Offset(prev.right + g, line)
                : Offset(
                    line,
                    prev.bottom +
                        g +
                        (pieces[i - 1].item.label != null &&
                                pieces[i - 1].copy != null
                            ? caption
                            : 0),
                  );
            final e = row
                ? Offset(next.left - g, line)
                : Offset(line, next.top - g);
            if ((e - s).distance < 4) continue;
            final w = math.max(1.3, stage.shortestSide * 0.0042);
            paintArrow(
              canvas,
              s,
              e,
              p: 1,
              color: style.ink,
              width: w,
              opacity: 0.18 * shown * leaving,
            );
            final draw = progress(
              t,
              lights[i] - 320.ms,
              lights[i] + 20.ms,
              curve: Curves.easeInOutCubic,
            );
            paintArrow(
              canvas,
              s,
              e,
              p: draw,
              color: style.mark,
              width: w * 1.15,
              opacity: leaving,
            );
          }
        }, stamp: t),
      ),
    );
    return Stack(children: children);
  }
}
