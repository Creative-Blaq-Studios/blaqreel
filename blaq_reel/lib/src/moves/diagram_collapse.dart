import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../time.dart';
import 'diagram.dart';

/// Many becoming few, beside the phone: copies of the real rows lift out
/// of the screen and fan into a stack, then gather into one point and come
/// apart again as fewer (the target rows from the app, or chips), a count
/// in the accent running down as they merge and [label] landing under them:
/// "8 payments → 3 transfers".
///
/// A copy whose screen is not showing (the rows a later screen holds)
/// comes out of the merge rather than out of the phone.
class CollapseDiagram extends FrameDiagram {
  @override
  final List<DiagramPart> parts;

  /// What it starts from, and what it merges into.
  final List<DiagramSource> from, to;

  @override
  final Duration at;

  /// When the stack gathers.
  final Duration merge;

  /// When it starts to leave; it has gone 0.4 s later.
  final Duration leave;

  /// Under the merged rows; null says how many became how many.
  final String? label;

  /// Where it is drawn and how the phone made room.
  final DiagramRoom room;

  /// Its colours and type.
  final DiagramStyle style;

  /// How large a copy is on the phone, in the frame's units per screen
  /// unit: copies are drawn about as large.
  final double phoneScale;

  /// A collapse.
  const CollapseDiagram({
    required this.parts,
    required this.from,
    required this.to,
    required this.at,
    required this.merge,
    required this.leave,
    required this.room,
    required this.style,
    this.label,
    this.phoneScale = 0.4,
  });

  @override
  Duration get until => leave + 400.ms;

  @override
  Widget build(Duration t, Size stage, List<List<DiagramCopy>> copies) {
    final a = room.area;
    final many = piecesOf(from, copies);
    final row = many.firstWhere(
      (p) => p.copy != null,
      orElse: () => many.first,
    );
    final few = piecesOf(to, copies, chip: row.natural, most: 8);
    final n = many.length, m = few.length;
    final words = label ?? '$n → $m';
    final labelH = style.size * 2.6;
    final gap = stage.shortestSide * 0.025;
    final stackArea = Rect.fromLTRB(
      a.left,
      a.top,
      a.right,
      a.bottom - labelH - gap,
    );
    int columns(int k) => a.width > a.height * 1.2 && k > 3
        ? (a.width > a.height * 2.6 ? 3 : 2)
        : 1;
    final most = phoneScale * 1.35;
    final fan = gridIn(
      stackArea,
      n,
      row.natural,
      columns: columns(n),
      center: stackArea.center,
      most: most,
      spacing: 0.14,
    );
    final target = gridIn(
      stackArea,
      m,
      few.first.natural,
      columns: columns(m),
      center: stackArea.center,
      most: math.min(most, fan.scale * 1.25),
      spacing: 0.18,
    );
    // The merged rows and the label sit together, centred in the area.
    final lift = (stackArea.bottom - target.bounds.bottom) / 2;
    final slots = [for (final b in target.boxes) b.shift(Offset(0, lift))];
    final point = fan.bounds.center;
    final leaving = 1 - progress(t, leave, until, curve: Curves.easeInCubic);

    final children = <Widget>[];
    // The merge's flash, under everything.
    children.add(
      Positioned.fill(
        child: DiagramPaint(
          (canvas, _) => _flash(canvas, t, point, a),
          stamp: t,
        ),
      ),
    );
    for (var i = 0; i < n; i++) {
      final p = many[i];
      final slot = fan.boxes[i];
      final start = at + (45 * i).ms;
      final angle = (i.isEven ? -1 : 1) * (0.012 + 0.008 * (i % 3));
      var pose = arriving(
        t,
        slot,
        from: start,
        to: start + 700.ms,
        copy: p.copy,
        angle: angle,
        bow: stage.shortestSide * 0.04,
      );
      // Gathering: from the outside in, toward the point, shrinking and
      // fading as they meet.
      final mid = (n - 1) / 2;
      final g = merge + (30 * (mid - (i - mid).abs())).round().ms;
      final q = progress(t, g, g + 520.ms, curve: Curves.easeInCubic);
      if (q > 0) {
        final c = Offset.lerp(pose.box.center, point, q)!;
        final s = 1 - 0.45 * q;
        pose = PiecePose(
          Rect.fromCenter(
            center: c,
            width: pose.box.width * s,
            height: pose.box.height * s,
          ),
          angle: pose.angle * (1 - q),
          opacity: pose.opacity * (1 - ((q - 0.55) / 0.45).clamp(0.0, 1.0)),
          lift: 1 - q * 0.5,
        );
      } else if (t > start + 700.ms) {
        // A breath while it waits.
        final w = secondsOf(t - start) * 1.6 + i;
        pose = PiecePose(
          pose.box.shift(Offset(0, math.sin(w) * 0.6)),
          angle: pose.angle,
          opacity: pose.opacity,
          lift: pose.lift,
        );
      }
      if (pose.opacity * leaving <= 0.001 && t > merge) continue;
      children.add(
        pieceWidget(p, _faded(pose, leaving), style, key: ValueKey('from $i')),
      );
    }
    for (var j = 0; j < m; j++) {
      final p = few[j];
      final slot = slots[j];
      final b = merge + (420 + 80 * j).ms;
      if (t < b) continue;
      final q = progress(t, b, b + 520.ms, curve: Ease.pop);
      final r = progress(t, b, b + 520.ms, curve: Curves.easeOutCubic);
      final c = Offset.lerp(point, slot.center, r)!;
      final s = 0.5 + 0.5 * q;
      children.add(
        pieceWidget(
          p,
          _faded(
            PiecePose(
              Rect.fromCenter(
                center: c,
                width: slot.width * s,
                height: slot.height * s,
              ),
              opacity: progress(t, b, b + 160.ms),
              lift: r,
            ),
            leaving,
          ),
          style,
          key: ValueKey('to $j'),
        ),
      );
    }
    // The count and the label.
    children.add(
      Positioned.fill(
        child: DiagramPaint((canvas, _) {
          final arrived = progress(t, at + 650.ms, at + 950.ms);
          final run = progress(t, merge, merge + 560.ms);
          final shown = (n - (n - m) * run).round();
          final corner = Offset.lerp(
            fan.bounds.topRight,
            Rect.fromLTRB(
              slots.first.left,
              slots.first.top,
              slots.last.right,
              slots.last.bottom,
            ).topRight,
            Curves.easeInOutCubic.transform(run),
          )!;
          paintBadge(
            canvas,
            corner + Offset(-style.size * 0.4, style.size * 0.4),
            '$shown',
            style: style,
            size: style.size * 2.3,
            opacity: arrived * leaving,
            scale:
                Ease.pop.transform(arrived) *
                (1 + 0.14 * math.sin(math.pi * run)),
          );
          final l = progress(t, merge + 760.ms, merge + 1100.ms);
          if (l > 0) {
            final below = slots.last.bottom + gap + labelH / 2;
            paintLabel(
              canvas,
              Offset(
                a.center.dx,
                math.min(below, a.bottom - labelH / 2) +
                    6 * (1 - Ease.out.transform(l)),
              ),
              words,
              style: style,
              opacity: Ease.out.transform(l) * leaving,
              maxWidth: a.width,
            );
          }
        }, stamp: t),
      ),
    );
    return Stack(children: children);
  }

  /// A ring of the accent going out from [c] as the rows merge.
  void _flash(Canvas canvas, Duration t, Offset c, Rect a) {
    final p = progress(t, merge + 380.ms, merge + 900.ms, curve: Ease.out);
    if (p <= 0 || p >= 1) return;
    final r = a.shortestSide * (0.08 + 0.4 * p);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2 * (1 - p) + 0.4
        ..color = style.mark.withValues(alpha: 0.7 * (1 - p)),
    );
    canvas.drawCircle(
      c,
      r * 0.7,
      Paint()
        ..color = style.accent.withValues(alpha: 0.3 * (1 - p))
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.3),
    );
  }
}

PiecePose _faded(PiecePose p, double f) =>
    PiecePose(p.box, angle: p.angle, opacity: p.opacity * f, lift: p.lift);
