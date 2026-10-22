// The background a lifted part with none of its own rises on: the colour
// it sat on, in the corners of the card that holds it, painted behind the
// part so nothing the part draws is cut, and as far as the part draws
// (an avatar a row paints left of its box included).
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../part_shape.dart';

/// A lifted copy on a background of its own, when [of] gives one: the
/// colour its part sat on, in [PartShape]'s outline, over everything the
/// copy draws. With none, the copy as it is.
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
          _Backed(shape: shape, colour: colour, child: child),
      child: child,
    );
  }
}

class _Backed extends SingleChildRenderObjectWidget {
  const _Backed({required this.shape, required this.colour, super.child});

  final PartShape shape;
  final Color colour;

  @override
  RenderLiftBacking createRenderObject(BuildContext context) =>
      RenderLiftBacking(shape: shape, colour: colour);

  @override
  void updateRenderObject(BuildContext context, RenderLiftBacking r) => r
    ..shape = shape
    ..colour = colour;
}

/// Paints a [PartShape] in a colour behind its child, over the box the
/// child and everything under it paint in: its own size, grown to take in
/// a descendant laid out past it (by at most [reach] a side).
class RenderLiftBacking extends RenderProxyBox {
  /// A backing of [shape] in [colour].
  RenderLiftBacking({required PartShape shape, required Color colour})
    : _shape = shape, // ignore: prefer_initializing_formals
      _colour = colour; // ignore: prefer_initializing_formals

  /// How far past its own box a backing grows to cover what is drawn
  /// there, at most: a row's avatar, not a shadow or an overlay.
  static const double reach = 48;

  /// The outline filled.
  PartShape get shape => _shape;
  PartShape _shape;
  set shape(PartShape v) {
    if (v == _shape) return;
    _shape = v;
    markNeedsPaint();
  }

  /// The colour it is filled with.
  Color get colour => _colour;
  Color _colour;
  set colour(Color v) {
    if (v == _colour) return;
    _colour = v;
    markNeedsPaint();
  }

  /// The box the child's subtree draws in, in this box's points: the
  /// union of every laid-out box under it, kept within [reach] of its own.
  Rect paintedBounds() {
    final own = Offset.zero & size;
    var out = own;
    void visit(RenderObject r) {
      if (r is RenderBox && r.hasSize && !r.size.isEmpty) {
        out = out.expandToInclude(
          MatrixUtils.transformRect(
            r.getTransformTo(this),
            Offset.zero & r.size,
          ),
        );
      }
      r.visitChildren(visit);
    }

    final child = this.child;
    if (child != null) visit(child);
    return Rect.fromLTRB(
      out.left.clamp(own.left - reach, own.left),
      out.top.clamp(own.top - reach, own.top),
      out.right.clamp(own.right, own.right + reach),
      out.bottom.clamp(own.bottom, own.bottom + reach),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    context.canvas.drawPath(
      shape.pathIn(paintedBounds().shift(offset)),
      Paint()..color = colour,
    );
    super.paint(context, offset);
  }
}
