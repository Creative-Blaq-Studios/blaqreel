// A callout: a thin dashed line from words over the frame to the part of
// the app they name, a dot at its end. Both ends are found where they are
// drawn as the frame paints (the part may be turned in 3D, the words
// moving), so the line always joins them.
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// One line: from what [from] keys (or the box [fromWithin] it) to what
/// [to] keys (or the box [within] it), each in its own points, drawn
/// [drawn] of the way, in [colour].
class Callout {
  /// A callout.
  const Callout({
    required this.from,
    required this.to,
    required this.drawn,
    required this.colour,
    this.within,
    this.fromWithin,
  });

  /// The words.
  final GlobalKey from;

  /// A box inside [from], in its points (a part's copy, which is laid out
  /// in a box taller than the part).
  final Rect? fromWithin;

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
      final a = _rectOf(c.from, c.fromWithin), b = _rectOf(c.to, c.within);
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

/// A ribbon over the frame: a thick band of [colour] weaving across it on
/// the layer's clock [t], [thickness] points thick; going [into] a part
/// ([to], or the box [within] it), it straightens and narrows onto it,
/// [into] of the way, lies on it, and fades into it, [gone] of the way.
class Ribbon {
  /// A ribbon.
  const Ribbon({
    required this.t,
    required this.thickness,
    required this.colour,
    this.to,
    this.within,
    this.into = 0,
    this.gone = 0,
    this.opacity = 1,
  });

  /// The layer's clock, in seconds.
  final double t;

  /// How thick it is, in points.
  final double thickness;

  /// Its colour.
  final Color colour;

  /// The part it goes into.
  final GlobalKey? to;

  /// A box inside [to], in its points (a part still on its screen).
  final Rect? within;

  /// How far it has gone into the part, 0 to 1.
  final double into;

  /// Once on the part, how far it has faded into it, 0 to 1.
  final double gone;

  /// How much of it shows.
  final double opacity;
}

/// Draws [ribbons] over the frame.
class RibbonLines extends LeafRenderObjectWidget {
  /// The ribbons.
  const RibbonLines(this.ribbons, {super.key});

  /// What to draw.
  final List<Ribbon> ribbons;

  @override
  RenderRibbonLines createRenderObject(BuildContext context) =>
      RenderRibbonLines(ribbons);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderRibbonLines renderObject,
  ) => renderObject.ribbons = ribbons;
}

/// The render object of [RibbonLines].
class RenderRibbonLines extends RenderBox {
  /// Draws [ribbons].
  RenderRibbonLines(this._ribbons);

  List<Ribbon> _ribbons;

  /// What it draws.
  set ribbons(List<Ribbon> v) {
    _ribbons = v;
    markNeedsPaint();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  bool hitTestSelf(Offset position) => false;

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    final w = size.width, h = size.height;
    for (final r in _ribbons) {
      final shows = r.opacity * (1 - r.gone);
      if (shows <= 0) continue;
      Rect? target;
      final box = r.to?.currentContext?.findRenderObject();
      if (box is RenderBox && box.attached && box.hasSize) {
        target = MatrixUtils.transformRect(
          box.getTransformTo(this),
          r.within ?? Offset.zero & box.size,
        );
      }
      final k = target == null ? 0.0 : r.into;
      // Its ends: past the frame's edges, closing onto the part's.
      final left = -0.1 * w + ((target?.left ?? 0) + 0.1 * w) * k;
      final right = 1.1 * w + ((target?.right ?? w) - 1.1 * w) * k;
      final mid = h * 0.5 + ((target?.center.dy ?? h * 0.5) - h * 0.5) * k;
      final amp = h * 0.11 * (1 - k);
      // It narrows ahead of its way there, so it is the part's own height
      // as it lies on it.
      final narrow = (k * 1.5).clamp(0.0, 1.0);
      final thick =
          r.thickness +
          ((target?.height ?? r.thickness) - r.thickness) * narrow;
      final path = Path();
      for (var i = 0; i <= 64; i++) {
        final x = left + (right - left) * i / 64;
        final u = i / 64;
        final y =
            mid +
            amp * math.sin(u * math.pi * 2.2 + r.t * 1.3) +
            amp * 0.4 * math.sin(u * math.pi * 5 - r.t * 0.9);
        i == 0
            ? path.moveTo(x + offset.dx, y + offset.dy)
            : path.lineTo(x + offset.dx, y + offset.dy);
      }
      final light = Color.lerp(r.colour, const Color(0xFFFFFFFF), 0.45)!;
      canvas
        ..drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = thick
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..shader = LinearGradient(
              colors: [
                r.colour.withValues(alpha: shows),
                light.withValues(alpha: shows),
                r.colour.withValues(alpha: shows),
              ],
            ).createShader(Rect.fromLTRB(left, 0, right, h).shift(offset)),
        )
        // A soft highlight along its upper edge: a ribbon, not a pipe.
        ..drawPath(
          path.shift(Offset(0, -thick * 0.22)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = thick * 0.18
            ..strokeCap = StrokeCap.round
            ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.35 * shows),
        );
    }
  }
}
