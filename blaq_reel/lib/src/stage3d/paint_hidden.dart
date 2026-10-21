// A child laid out, run and painted as ever, but under a clip to nothing:
// how an export draws one layer of the frame alone. The layers left out
// still paint (their repaint boundaries are read back, as the shot's
// screen is for the ground under a lifted part), so everything the drawn
// layer depends on happens exactly as in the full frame.
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// [child], painted where nothing shows.
class PaintHidden extends SingleChildRenderObjectWidget {
  /// Hides [child]'s pixels and nothing else.
  const PaintHidden({super.key, super.child});

  @override
  RenderPaintHidden createRenderObject(BuildContext context) =>
      RenderPaintHidden();
}

/// The render object of [PaintHidden].
class RenderPaintHidden extends RenderProxyBox {
  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    layer = context.pushClipRect(
      true,
      offset,
      Rect.zero,
      super.paint,
      oldLayer: layer as ClipRectLayer?,
    );
  }
}
