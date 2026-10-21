// The Viewport: the stage, live, with the 9:16 frame marked (what renders)
// and the room either side of it dimmed; the selected layer outlined, and,
// for a part, its path from the start box on the glass through its keys.
//
// Direct manipulation (a 3-axis handle, dragging keys and bending the
// path, onion skin) comes next. It plugs in as a ViewportOverlay: an
// overlay is drawn over the stage in the stage's own points and is given
// the ViewportScope, which knows where every layer is drawn and can
// project a part's path point; the edits go through EditorController.
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../../doc/evaluate.dart';
import '../../doc/layers.dart';
import '../../shot/shot_stage.dart';
import 'controller.dart';
import 'ui.dart';

/// What an overlay on the viewport can reach: the editor, the stage's
/// handle (where each layer is drawn, a part's path projected), the
/// stage's size and the frame's rectangle, all in the stage's points.
class ViewportScope {
  /// A scope.
  const ViewportScope({
    required this.ctrl,
    required this.handle,
    required this.stageSize,
    required this.frame,
  });

  /// The editor: read the scene and the selection, make edits.
  final EditorController ctrl;

  /// The stage: [ShotStageHandle.outline], [ShotStageHandle.projectPart],
  /// [ShotStageHandle.slotOutline].
  final ShotStageHandle handle;

  /// The stage's size, in its points.
  final Size stageSize;

  /// The 9:16 frame inside it.
  final Rect frame;

  /// Where part [i]'s path takes it at [t] (its pose's position, presets
  /// in), in the stage's points.
  Offset? partAt(int i, double t) {
    final part = ctrl.scene.parts[i];
    final p = poseAt(part, t);
    return handle.projectPart(i, vm.Vector3(p.x, p.y, p.z));
  }
}

/// Something drawn (and perhaps dragged) over the stage. The editor
/// shows [SelectionOverlay] and [PathOverlay]; the 3-axis handle and the
/// path's bend handles are the next overlays.
typedef ViewportOverlay =
    Widget Function(BuildContext context, ViewportScope scope);

/// The Viewport.
class StageViewport extends StatelessWidget {
  /// The viewport over [stage], a [ShotStage] laid out [stageSize].
  const StageViewport({
    super.key,
    required this.ctrl,
    required this.stage,
    required this.handle,
    required this.frame,
    this.overlays = const [selectionOverlay, pathOverlay],
    this.busy,
  });

  /// The editor.
  final EditorController ctrl;

  /// The stage, built by the window.
  final Widget stage;

  /// The stage's handle.
  final ShotStageHandle handle;

  /// The frame's size in the stage's points.
  final Size frame;

  /// What is drawn over the stage, bottom to top.
  final List<ViewportOverlay> overlays;

  /// Shown over the stage while the app replays to a moment.
  final String? busy;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: St.view,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: St.line),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: LayoutBuilder(
        builder: (context, box) {
          // The stage is as tall as the frame (the camera's field of view
          // is vertical, so a wider stage only shows more at the sides)
          // and as wide as the viewport's shape allows.
          final h = frame.height;
          final pad = 18.0;
          final aspect = (box.maxWidth - pad * 2) / (box.maxHeight - pad * 2);
          // Whole points either side of the frame, so the frame sits on
          // the same pixel grid as a render's.
          final side = ctrl.room
              ? ((maxOf(frame.width, h * aspect) - frame.width) / 2)
                    .floorToDouble()
              : 0.0;
          final w = frame.width + side * 2;
          final size = Size(w, h);
          final rect = Rect.fromCenter(
            center: size.center(Offset.zero),
            width: frame.width,
            height: frame.height,
          );
          final scope = ViewportScope(
            ctrl: ctrl,
            handle: handle,
            stageSize: size,
            frame: rect,
          );
          return Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: EdgeInsets.all(pad),
                  child: FittedBox(
                    child: SizedBox.fromSize(
                      size: size,
                      child: Stack(
                        children: [
                          // The stage's own media, as a render gives it: its
                          // size, and the render's pixel ratio whatever the
                          // window's display.
                          Positioned.fill(
                            child: MediaQuery(
                              data: MediaQuery.of(context).copyWith(
                                size: size,
                                devicePixelRatio: shotPixelRatio,
                              ),
                              child: stage,
                            ),
                          ),
                          Positioned.fill(
                            child: IgnorePointer(
                              child: CustomPaint(painter: _FramePainter(rect)),
                            ),
                          ),
                          Positioned.fill(child: _PickLayer(scope: scope)),
                          for (final o in overlays)
                            Positioned.fill(child: o(context, scope)),
                          if (busy != null)
                            Positioned(
                              left: rect.left + 12,
                              top: 12,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xCC111113),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  busy!,
                                  style: const TextStyle(
                                    color: St.fg,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 10,
                top: 10,
                child: Chip(
                  'Room around the frame',
                  key: const ValueKey('room'),
                  on: ctrl.room,
                  onTap: ctrl.toggleRoom,
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

/// The frame guide: the room outside the 9:16 frame dimmed, a hairline
/// round it and its size.
class _FramePainter extends CustomPainter {
  _FramePainter(this.frame);
  final Rect frame;

  @override
  void paint(Canvas canvas, Size size) {
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRect(frame);
    canvas.drawPath(outside, Paint()..color = const Color(0x8C08080A));
    canvas.drawRect(
      frame,
      Paint()
        ..color = const Color(0x66FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    final tp = TextPainter(
      text: const TextSpan(
        text: '9:16 · 1080 × 1920',
        style: TextStyle(
          color: Color(0xAAFFFFFF),
          fontSize: 11,
          fontFamily: St.mono,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(frame.left + 8, frame.bottom - tp.height - 8));
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.frame != frame;
}

/// Clicking on the stage selects the layer drawn there (front first).
class _PickLayer extends StatelessWidget {
  const _PickLayer({required this.scope});
  final ViewportScope scope;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onTapUp: (d) {
      final scene = scope.ctrl.scene;
      final order = [
        ...scene.texts.reversed,
        ...scene.parts.reversed,
        scene.phone,
      ];
      for (final l in order) {
        if (!l.visible) continue;
        if (l is PartLayer && scope.ctrl.t < l.lift) continue;
        final o = scope.handle.outline(l.id);
        if (o != null && _inside(o, d.localPosition)) {
          scope.ctrl.select(l.id);
          return;
        }
      }
    },
  );

  static bool _inside(List<Offset> poly, Offset p) {
    var inside = false;
    for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      final a = poly[i], b = poly[j];
      if ((a.dy > p.dy) != (b.dy > p.dy) &&
          p.dx < (b.dx - a.dx) * (p.dy - a.dy) / (b.dy - a.dy) + a.dx) {
        inside = !inside;
      }
    }
    return inside;
  }
}

/// The selected layer outlined in the accent.
Widget selectionOverlay(BuildContext context, ViewportScope scope) =>
    IgnorePointer(child: CustomPaint(painter: _OutlinePainter(scope)));

class _OutlinePainter extends CustomPainter {
  _OutlinePainter(this.scope)
    : super(
        repaint: Listenable.merge([
          scope.ctrl,
          scope.ctrl.time,
          scope.ctrl.edits,
        ]),
      );
  final ViewportScope scope;

  @override
  void paint(Canvas canvas, Size size) {
    final o = scope.handle.outline(scope.ctrl.selected);
    if (o == null) return;
    final path = Path()..addPolygon(o, true);
    canvas.drawPath(
      path,
      Paint()
        ..color = St.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    for (final c in o) {
      canvas.drawRect(
        Rect.fromCenter(center: c, width: 6, height: 6),
        Paint()..color = St.accent,
      );
    }
  }

  @override
  bool shouldRepaint(_OutlinePainter old) => true;
}

/// The selected part's path: the dashed box on the glass it starts from,
/// the line it travels (its pose's position, presets in), a diamond at
/// each of its keys and a dot where it is now. A simple polyline for now;
/// bending it by its handles comes with the next overlays.
Widget pathOverlay(BuildContext context, ViewportScope scope) =>
    IgnorePointer(child: CustomPaint(painter: _PathPainter(scope)));

class _PathPainter extends CustomPainter {
  _PathPainter(this.scope)
    : super(
        repaint: Listenable.merge([
          scope.ctrl,
          scope.ctrl.time,
          scope.ctrl.edits,
        ]),
      );
  final ViewportScope scope;

  @override
  void paint(Canvas canvas, Size size) {
    final scene = scope.ctrl.scene;
    final i = scene.parts.indexWhere((p) => p.id == scope.ctrl.selected);
    if (i < 0) return;
    final part = scene.parts[i];
    final route = part.route;
    if (route == null) return;
    // The start ghost: where it sat on the glass.
    final slot = scope.handle.slotOutline(i);
    if (slot != null) _dashed(canvas, slot);
    // The line, sampled every frame's worth of time from lift to the end.
    final start = part.lift < route.start ? part.lift : route.start;
    final end = route.end > start ? route.end : scene.duration;
    final steps = ((end - start) * scene.fps).ceil().clamp(2, 600);
    final line = <Offset>[];
    for (var k = 0; k <= steps; k++) {
      final p = scope.partAt(i, start + (end - start) * k / steps);
      if (p != null) line.add(p);
    }
    if (line.length > 1) {
      canvas.drawPoints(
        ui.PointMode.polygon,
        line,
        Paint()
          ..color = St.accent
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
      // A dot each tenth of a second: bunched is slow, spread is fast.
      for (var k = 0; k <= steps; k += (scene.fps / 10).round().clamp(1, 30)) {
        canvas.drawCircle(
          line[k.clamp(0, line.length - 1)],
          1.8,
          Paint()..color = const Color(0xCCFFFFFF),
        );
      }
    }
    for (final k in part.path) {
      final p = scope.partAt(i, k.t);
      if (p == null) continue;
      final d = Path()
        ..moveTo(p.dx, p.dy - 7)
        ..lineTo(p.dx + 7, p.dy)
        ..lineTo(p.dx, p.dy + 7)
        ..lineTo(p.dx - 7, p.dy)
        ..close();
      canvas.drawPath(d, Paint()..color = St.accent);
      canvas.drawPath(
        d,
        Paint()
          ..color = const Color(0xFF111111)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }
    final now = scope.partAt(i, scope.ctrl.t);
    if (now != null) {
      canvas.drawCircle(now, 5, Paint()..color = const Color(0xFFFFFFFF));
      canvas.drawCircle(now, 3, Paint()..color = St.accent);
    }
  }

  void _dashed(Canvas canvas, List<Offset> poly) {
    final paint = Paint()
      ..color = const Color(0xCCFF6B00)
      ..strokeWidth = 1.5;
    for (var i = 0; i < poly.length; i++) {
      final a = poly[i], b = poly[(i + 1) % poly.length];
      final len = (b - a).distance;
      final dir = (b - a) / len;
      for (var s = 0.0; s < len; s += 10) {
        canvas.drawLine(
          a + dir * s,
          a + dir * (s + 5 > len ? len : s + 5),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_PathPainter old) => true;
}
