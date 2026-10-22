// The background a lifted part with none of its own rises on: the colour
// it sat on, in the corners of the card that holds it, painted behind the
// part so nothing the part draws is cut.
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../part_shape.dart';

/// A lifted copy on a background of its own, when [of] gives one: the
/// colour its part sat on, in [PartShape]'s outline. With none, the copy
/// as it is.
class LiftBacking extends StatelessWidget {
  /// [child] on the backing [of] gives, read at each build.
  const LiftBacking({super.key, required this.of, required this.child});

  /// The colour the part sat on and the outline to fill, or null for none.
  final (ValueListenable<Color>, PartShape)? Function() of;

  /// The lifted copy.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final backing = of();
    if (backing == null) return child;
    final (ground, shape) = backing;
    // The backing is painted behind the row, not clipped around it: a row
    // runs to the edges of its slot, so clipping it to its card's corners
    // cut the first and last letters of its top and bottom lines.
    return ValueListenableBuilder<Color>(
      valueListenable: ground,
      builder: (_, colour, child) =>
          CustomPaint(painter: _ShapePainter(shape, colour), child: child),
      child: child,
    );
  }
}

/// Fills a [PartShape] fitted to the painted box.
class _ShapePainter extends CustomPainter {
  _ShapePainter(this.shape, this.colour);

  final PartShape shape;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    shape.pathIn(Offset.zero & size),
    Paint()..color = colour,
  );

  @override
  bool shouldRepaint(_ShapePainter old) =>
      old.shape != shape || old.colour != colour;
}
