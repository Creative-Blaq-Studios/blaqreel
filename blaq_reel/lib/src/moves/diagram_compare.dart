import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../time.dart';
import 'diagram.dart';

/// Before and after, beside the phone: two states of a part or a screen
/// (copies from two screens of the kit, usually), named by [labels].
///
/// - `side`: the before arrives (out of the phone when its screen is
///   showing) under its label; at [swap] an arrow draws itself and the
///   after pops in beside it (below it, where the room is taller than
///   wide), its label on the accent.
/// - `wipe`: one frame; at [swap] a divider sweeps across it, the after
///   revealed behind it, and the label turns from the first word to the
///   second.
class CompareDiagram extends FrameDiagram {
  @override
  final List<DiagramPart> parts;

  /// The two states.
  final DiagramSource before, after;

  /// The words over them: `Before`, `After`.
  final List<String> labels;

  @override
  final Duration at;

  /// When the after comes.
  final Duration swap;

  /// When it starts to leave; it has gone 0.4 s later.
  final Duration leave;

  /// `side` or `wipe`.
  final String mode;

  /// Where it is drawn and how the phone made room.
  final DiagramRoom room;

  /// Its colours and type.
  final DiagramStyle style;

  /// How large a copy is on the phone, in the frame's units per screen
  /// unit.
  final double phoneScale;

  /// A compare.
  const CompareDiagram({
    required this.parts,
    required this.before,
    required this.after,
    required this.at,
    required this.swap,
    required this.leave,
    required this.room,
    required this.style,
    this.labels = const ['Before', 'After'],
    this.mode = 'side',
    this.phoneScale = 0.4,
  });

  @override
  Duration get until => leave + 400.ms;

  @override
  Widget build(Duration t, Size stage, List<List<DiagramCopy>> copies) {
    final a = room.area;
    final one = piecesOf([before], copies, every: false).first;
    final two = piecesOf(
      [after],
      copies,
      every: false,
      chip: one.natural,
    ).first;
    final leaving = 1 - progress(t, leave, until, curve: Curves.easeInCubic);
    final labelH = style.size * 2.5;
    final gap = stage.shortestSide * 0.025;
    final most = phoneScale * 1.6;
    return mode == 'wipe'
        ? _wipe(t, a, one, two, labelH, gap, most, leaving)
        : _side(t, stage, a, one, two, labelH, gap, most, leaving);
  }

  Widget _side(
    Duration t,
    Size stage,
    Rect a,
    DiagramPiece one,
    DiagramPiece two,
    double labelH,
    double gap,
    double most,
    double leaving,
  ) {
    final row = a.width >= a.height * 0.9;
    final arrow = stage.shortestSide * 0.075;
    final panes = row
        ? [
            Rect.fromLTWH(a.left, a.top, (a.width - arrow) / 2, a.height),
            Rect.fromLTWH(
              a.right - (a.width - arrow) / 2,
              a.top,
              (a.width - arrow) / 2,
              a.height,
            ),
          ]
        : [
            Rect.fromLTWH(a.left, a.top, a.width, (a.height - arrow) / 2),
            Rect.fromLTWH(
              a.left,
              a.bottom - (a.height - arrow) / 2,
              a.width,
              (a.height - arrow) / 2,
            ),
          ];
    // One scale for both, so a change in size reads as one.
    Rect room(Rect pane) =>
        Rect.fromLTRB(pane.left, pane.top + labelH, pane.right, pane.bottom);
    final k = math.min(
      most,
      math.min(
        _scale(room(panes[0]), one.natural),
        _scale(room(panes[1]), two.natural),
      ),
    );
    Rect boxIn(Rect pane, Size natural) {
      final r = room(pane);
      // Pressed together toward the arrow, so the pair reads as a pair.
      final w = natural.width * k, h = natural.height * k;
      return Rect.fromCenter(center: r.center, width: w, height: h);
    }

    var b1 = boxIn(panes[0], one.natural), b2 = boxIn(panes[1], two.natural);
    if (row) {
      final tall = math.max(b1.height, b2.height);
      final top = a.top + (a.height - tall - labelH) / 2 + labelH;
      b1 = Rect.fromLTWH(b1.left, top, b1.width, b1.height);
      b2 = Rect.fromLTWH(b2.left, top, b2.width, b2.height);
    } else {
      final total = b1.height + b2.height + arrow + labelH * 2;
      final top = a.top + (a.height - total) / 2;
      b1 = Rect.fromLTWH(b1.left, top + labelH, b1.width, b1.height);
      b2 = Rect.fromLTWH(
        b2.left,
        b1.bottom + arrow + labelH,
        b2.width,
        b2.height,
      );
    }
    final first = arriving(
      t,
      b1,
      from: at,
      to: at + 650.ms,
      copy: one.copy,
      bow: stage.shortestSide * 0.04,
    );
    final second = arriving(
      t,
      b2,
      from: swap,
      to: swap + 520.ms,
      copy: two.copy,
      bow: stage.shortestSide * 0.04,
    );
    PiecePose fade(PiecePose p) => PiecePose(
      p.box,
      angle: p.angle,
      opacity: p.opacity * leaving,
      lift: p.lift,
    );
    return Stack(
      children: [
        pieceWidget(one, fade(first), style, key: const ValueKey('before')),
        pieceWidget(two, fade(second), style, key: const ValueKey('after')),
        Positioned.fill(
          child: DiagramPaint((canvas, _) {
            final l1 = progress(t, at + 250.ms, at + 600.ms);
            final l2 = progress(t, swap + 200.ms, swap + 520.ms);
            final small = 0.95;
            _label(canvas, b1, labels[0], labelH, l1 * leaving, small, false);
            _label(canvas, b2, labels[1], labelH, l2 * leaving, small, true);
            final s = row
                ? Offset(b1.right + gap * 0.6, b1.center.dy)
                : Offset(b1.center.dx, b1.bottom + gap * 0.6);
            final e = row
                ? Offset(b2.left - gap * 0.6, b2.center.dy)
                : Offset(b2.center.dx, b2.top - labelH - gap * 0.2);
            paintArrow(
              canvas,
              s,
              e,
              p: progress(
                t,
                swap - 300.ms,
                swap + 60.ms,
                curve: Curves.easeInOutCubic,
              ),
              color: style.mark,
              width: math.max(1.4, stage.shortestSide * 0.0048),
              opacity: leaving,
            );
          }, stamp: t),
        ),
      ],
    );
  }

  Widget _wipe(
    Duration t,
    Rect a,
    DiagramPiece one,
    DiagramPiece two,
    double labelH,
    double gap,
    double most,
    double leaving,
  ) {
    final framed = fitIn(
      Rect.fromLTRB(a.left, a.top + labelH, a.right, a.bottom),
      one.natural,
      most: most,
    );
    final first = arriving(
      t,
      framed,
      from: at,
      to: at + 650.ms,
      copy: one.copy,
    );
    final sweep = progress(
      t,
      swap,
      swap + 900.ms,
      curve: Curves.easeInOutCubic,
    );
    final pose = PiecePose(
      first.box,
      angle: first.angle,
      opacity: first.opacity * leaving,
      lift: first.lift,
    );
    final settled = t >= at + 650.ms;
    return Stack(
      children: [
        pieceWidget(one, pose, style, key: const ValueKey('before')),
        if (settled && sweep > 0)
          Positioned.fill(
            child: ClipRect(
              clipper: _Reveal(
                Rect.fromLTRB(
                  framed.left - 14,
                  framed.top - 14,
                  framed.left + framed.width * sweep,
                  framed.bottom + 14,
                ),
              ),
              child: Stack(
                children: [
                  pieceWidget(
                    two,
                    PiecePose(framed, opacity: leaving),
                    style,
                    key: const ValueKey('after'),
                  ),
                ],
              ),
            ),
          ),
        Positioned.fill(
          child: DiagramPaint((canvas, _) {
            final l1 = progress(t, at + 250.ms, at + 600.ms);
            final turn = progress(t, swap + 300.ms, swap + 650.ms);
            _label(
              canvas,
              framed,
              labels[0],
              labelH,
              l1 * (1 - turn) * leaving,
              0.95,
              false,
            );
            _label(
              canvas,
              framed,
              labels[1],
              labelH,
              turn * leaving,
              0.95,
              true,
            );
            if (sweep <= 0 || sweep >= 1) return;
            // The divider and its handle.
            final x = framed.left + framed.width * sweep;
            final fade = math.sin(math.pi * sweep).clamp(0.0, 1.0);
            canvas.drawLine(
              Offset(x, framed.top - 4),
              Offset(x, framed.bottom + 4),
              Paint()
                ..strokeWidth = 2
                ..color = style.mark.withValues(alpha: leaving),
            );
            final o = math.min(1.0, fade * 3) * leaving;
            final c = Offset(x, framed.center.dy);
            final r = style.size * 1.1;
            canvas.drawCircle(
              c,
              r,
              Paint()..color = style.accent.withValues(alpha: o),
            );
            // Two chevrons, out to either side.
            final chevron = Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = math.max(1.2, r * 0.16)
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round
              ..color = style.onAccent.withValues(alpha: o);
            for (final side in const [-1.0, 1.0]) {
              final tip = c + Offset(side * r * 0.55, 0);
              canvas.drawPath(
                Path()
                  ..moveTo(tip.dx - side * r * 0.3, tip.dy - r * 0.32)
                  ..lineTo(tip.dx, tip.dy)
                  ..lineTo(tip.dx - side * r * 0.3, tip.dy + r * 0.32),
                chevron,
              );
            }
          }, stamp: t),
        ),
      ],
    );
  }

  /// [text] over [box]: plain on the ground, or on the accent for the
  /// after.
  void _label(
    Canvas canvas,
    Rect box,
    String text,
    double labelH,
    double opacity,
    double scale,
    bool accented,
  ) {
    if (opacity <= 0) return;
    final c = Offset(box.center.dx, box.top - labelH / 2);
    if (accented) {
      paintLabel(
        canvas,
        c + Offset(0, 4 * (1 - opacity)),
        text,
        style: style,
        opacity: opacity,
        scale: scale * 0.9,
        accented: true,
      );
      return;
    }
    final words = layoutText(
      style.cased(text),
      style.text(style.ink, scale: scale * 1.02, weight: FontWeight.w700),
      opacity: opacity * 0.85,
    );
    words.paint(
      canvas,
      c - Offset(words.width / 2, words.height / 2 - 4 * (1 - opacity)),
    );
  }

  static double _scale(Rect room, Size natural) =>
      math.min(room.width / natural.width, room.height / natural.height);
}

class _Reveal extends CustomClipper<Rect> {
  final Rect rect;

  const _Reveal(this.rect);

  @override
  Rect getClip(Size size) => rect;

  @override
  bool shouldReclip(_Reveal old) => old.rect != rect;
}
