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

/// [child] laid out and run as ever, but not painted at all while [skip] is
/// set: unlike [PaintHidden], nothing under it paints, so a child that does
/// its work when painted (flutter_scene renders a scene then) does none.
class PaintSkipped extends SingleChildRenderObjectWidget {
  /// Skips painting [child] while [skip] is true.
  const PaintSkipped({super.key, required this.skip, super.child});

  /// Whether [child] goes unpainted.
  final bool skip;

  @override
  RenderPaintSkipped createRenderObject(BuildContext context) =>
      RenderPaintSkipped(skip);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderPaintSkipped renderObject,
  ) => renderObject.skip = skip;
}

/// The render object of [PaintSkipped].
class RenderPaintSkipped extends RenderProxyBox {
  /// Skips painting its child while [skip] is true.
  RenderPaintSkipped(this._skip);

  bool _skip;

  /// Whether the child goes unpainted.
  bool get skip => _skip;
  set skip(bool v) {
    if (v == _skip) return;
    _skip = v;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_skip) super.paint(context, offset);
  }
}
