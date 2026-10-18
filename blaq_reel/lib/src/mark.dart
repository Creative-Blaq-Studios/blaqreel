import 'package:flutter/widgets.dart';

/// A piece of a frame the studio can point at by name: the intro's logo
/// (`open.logo`), its lines (`open.lines`), the end card's logo, line and
/// address (`end.logo`, `end.line`, `end.url`), the spoken line (`words`).
///
/// It draws nothing of its own. When the studio asks for a frame, the
/// renderer finds every mark that is [shown] and writes where it landed
/// beside the picture ([marksIn]), so the editor can outline it over the
/// real frame, and a drag on it can change the setting that placed it.
class ReelMark extends StatelessWidget {
  /// A mark round [child].
  const ReelMark({
    super.key,
    required this.id,
    required this.child,
    this.shown = true,
  });

  /// What it is, as the spec names the setting that places it.
  final String id;

  /// Whether it is on screen at this moment: words before they arrive or
  /// after they leave, or a logo still faded out, are not reported.
  final bool shown;

  /// What is drawn.
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Every [ReelMark] shown under [root] (not in an offstage scene or one
/// faded out), with where it is drawn as
/// fractions of [root]'s box: `{"id", "rect": [left, top, width, height]}`,
/// through every transform between them (the camera's, a tilt). A mark
/// whose box is not laid out, or falls wholly outside, is left out.
List<Map<String, Object?>> marksIn(BuildContext root) {
  final rootBox = root.findRenderObject();
  if (rootBox is! RenderBox || !rootBox.hasSize) return const [];
  final size = rootBox.size;
  final out = <Map<String, Object?>>[];
  double r4(double v) => (v * 10000).roundToDouble() / 10000;
  void visit(Element e) {
    final w = e.widget;
    // A scene not showing is offstage; one fading out is see-through.
    if (w is Offstage && w.offstage) return;
    if (w is Opacity && w.opacity < 0.05) return;
    if (w is Visibility && !w.visible) return;
    if (w is ReelMark && w.shown) {
      final box = e.findRenderObject();
      if (box is RenderBox && box.attached && box.hasSize) {
        final rect = MatrixUtils.transformRect(
          box.getTransformTo(rootBox),
          Offset.zero & box.size,
        );
        final seen = rect.intersect(Offset.zero & size);
        if (!seen.isEmpty && rect.width > 0 && rect.height > 0) {
          out.add({
            'id': w.id,
            'rect': [
              r4(rect.left / size.width),
              r4(rect.top / size.height),
              r4(rect.width / size.width),
              r4(rect.height / size.height),
            ],
          });
        }
      }
    }
    e.visitChildren(visit);
  }

  root.visitChildElements(visit);
  return out;
}
