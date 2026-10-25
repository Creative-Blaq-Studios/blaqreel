// A callout: a thin dashed line from words over the frame to the part of
// the app they name, a dot at its end. Both ends are found where they are
// drawn as the frame paints (the part may be turned in 3D, the words
// moving), so the line always joins them.
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// One line: from what [from] keys to what [to] keys (or the box [within]
/// it, in its points), drawn [drawn] of the way, in [colour].
class Callout {
  /// A callout.
  const Callout({
    required this.from,
    required this.to,
    required this.drawn,
    required this.colour,
    this.within,
  });

  /// The words.
  final GlobalKey from;

  /// What they name.
  final GlobalKey to;

  /// A box inside [to], in its points (a part still on its screen).
  final Rect? within;

  /// How far it has drawn, 0 to 1.
  final double drawn;

  /// Its colour.
  final Color colour;
}

/// Draws [callouts] over the frame.
class CalloutLines extends LeafRenderObjectWidget {
  /// The lines.
  const CalloutLines(this.callouts, {super.key});

  /// What to draw.
  final List<Callout> callouts;

  @override
  RenderCalloutLines createRenderObject(BuildContext context) =>
      RenderCalloutLines(callouts);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderCalloutLines renderObject,
  ) => renderObject.callouts = callouts;
}

/// The render object of [CalloutLines].
class RenderCalloutLines extends RenderBox {
  /// Draws [callouts].
  RenderCalloutLines(this._callouts);

  List<Callout> _callouts;

  /// What it draws.
  set callouts(List<Callout> v) {
    _callouts = v;
    markNeedsPaint();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  bool hitTestSelf(Offset position) => false;

  /// Where what [key] keys is drawn, in this box's points (its bounding
  /// box, through any 3D turn); [within] a box inside it.
  Rect? _rectOf(GlobalKey key, Rect? within) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return MatrixUtils.transformRect(
      box.getTransformTo(this),
      within ?? Offset.zero & box.size,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    for (final c in _callouts) {
      final a = _rectOf(c.from, null), b = _rectOf(c.to, c.within);
      if (a == null || b == null || c.drawn <= 0) continue;
      // From the words' edge that faces the target, to the target's edge
      // that faces the words.
      final below = b.center.dy > a.bottom;
      final above = b.center.dy < a.top;
      final start = below
          ? a.bottomCenter + const Offset(0, 8)
          : above
          ? a.topCenter - const Offset(0, 8)
          : (b.center.dx > a.center.dx ? a.centerRight : a.centerLeft);
      final end = Offset(
        b.center.dx.clamp(b.left + b.width * 0.2, b.right - b.width * 0.2),
        below ? b.top + 6 : (above ? b.bottom - 6 : b.center.dy),
      );
      final mid = Offset.lerp(start, end, 0.5)!;
      final bend = Offset(
        (end.dy - start.dy) * 0.18,
        -(end.dx - start.dx) * 0.18,
      );
      final path = Path()
        ..moveTo(start.dx + offset.dx, start.dy + offset.dy)
        ..quadraticBezierTo(
          mid.dx + bend.dx + offset.dx,
          mid.dy + bend.dy + offset.dy,
          end.dx + offset.dx,
          end.dy + offset.dy,
        );
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = c.colour;
      for (final m in path.computeMetrics()) {
        final reach = m.length * c.drawn;
        const dash = 8.0, gap = 6.0;
        for (var d = 0.0; d < reach; d += dash + gap) {
          canvas.drawPath(m.extractPath(d, math.min(d + dash, reach)), stroke);
        }
      }
      // The dot at its end, landing as the line arrives.
      final dot = ((c.drawn - 0.85) / 0.15).clamp(0.0, 1.0);
      if (dot > 0) {
        final at = end + offset;
        canvas
          ..drawCircle(at, 6 * dot, Paint()..color = const Color(0xFFFFFFFF))
          ..drawCircle(at, 4 * dot, Paint()..color = c.colour);
      }
    }
  }
}
