// The Viewport: the stage, live, with the 9:16 frame marked (what renders)
// and the room either side of it dimmed; the selected layer outlined, and,
// for a part, its path from the start ghost on the glass through a diamond
// at each key, with a dot every tenth of a second and a bend handle either
// side of each key. On the selected layer sits the 3-axis handle: arrows
// to move along x, y and z, rings to turn, a square to size.
//
// Everything is drawn over the stage in the stage's own points through
// the camera the stage is drawn with (ViewSpace), and every drag edits the
// document through the EditorController (manipulate.dart), so the
// inspector, the timeline and the saved file follow, and undo takes it
// back. Dragging empty space orbits a view camera of the editor's own; the
// shot's camera is keyed on the Camera layer.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../../doc/evaluate.dart';
import '../../doc/layers.dart';
import '../../notes/notes_controller.dart';
import '../../shot/shot_stage.dart';
import '../../stage3d/view_space.dart';
import 'controller.dart';
import 'manipulate.dart';
import 'notes_panel.dart';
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

  /// The camera the stage is drawn through now, over the stage.
  ViewSpace? get view => handle.view;

  /// The selected layer, when the handle can move it: a part off the glass
  /// at the playhead, or the phone.
  DocLayer? get movable {
    // A settings row (the notes, a join, the ground) moves nothing.
    if (EditorController.isSetting(ctrl.selected)) return null;
    final l = ctrl.layer;
    if (!l.visible) return null;
    if (l is PartLayer) return ctrl.t >= l.liftsAt ? l : null;
    return l is PhoneLayer ? l : null;
  }

  /// The 3-axis handle on the selected layer, as the camera sees it now.
  Gizmo? get gizmo {
    final l = movable;
    final v = view;
    if (l == null || v == null) return null;
    final space = handle.space(l.id);
    if (space == null) return null;
    final p = poseAt(l, ctrl.t);
    return Gizmo(v, space, vm.Vector3(p.x, p.y, p.z));
  }
}

/// Something drawn (and perhaps dragged) over the stage. The editor
/// shows [SelectionOverlay] and [PathOverlay]; the 3-axis handle and the
/// path's bend handles are the next overlays.
typedef ViewportOverlay =
    Widget Function(BuildContext context, ViewportScope scope);

/// The Viewport.
class StageViewport extends StatefulWidget {
  /// The viewport over [stage], a [ShotStage] laid out [stageSize].
  const StageViewport({
    super.key,
    required this.ctrl,
    required this.stage,
    required this.handle,
    required this.frame,
    this.overlays = const [selectionOverlay, pathOverlay, handleOverlay],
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
  State<StageViewport> createState() => _StageViewportState();
}

class _StageViewportState extends State<StageViewport> {
  EditorController get ctrl => widget.ctrl;

  // A pinch or a two-finger scroll on a trackpad, and a hand drag.
  double _pinchFrom = 1;
  double _pinchLast = 1;
  int? _panPointer;
  Rect _stageRect = Rect.zero;
  Offset _middle = Offset.zero;

  /// [local] from the middle the stage is centred on when fitted (what
  /// the zoom's pan is measured from).
  Offset _fromMiddle(Offset local) => local - _middle;

  void _signal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (event) {
      final s = event as PointerScrollEvent;
      if (HardwareKeyboard.instance.isAltPressed) {
        // The view camera nearer or further (step 2's wheel).
        ctrl.zoomView(math.exp(s.scrollDelta.dy * 0.002));
        return;
      }
      ctrl.zoomViewport(
        ctrl.zoom * math.exp(-s.scrollDelta.dy * 0.0025),
        at: _fromMiddle(s.localPosition),
      );
    });
  }

  void _pinchStart(PointerPanZoomStartEvent e) {
    _pinchFrom = ctrl.zoom;
    _pinchLast = 1;
  }

  void _pinch(PointerPanZoomUpdateEvent e) {
    if ((e.scale - _pinchLast).abs() > 1e-4) {
      _pinchLast = e.scale;
      ctrl.zoomViewport(_pinchFrom * e.scale, at: _fromMiddle(e.localPosition));
    }
    if (e.localPanDelta != Offset.zero) ctrl.panViewport(e.localPanDelta);
  }

  void _down(PointerDownEvent e) {
    // A middle-button drag pans; so does a drag on the room outside the
    // stage, once zoomed.
    final outside = !_stageRect.contains(e.localPosition);
    if (e.buttons == kMiddleMouseButton ||
        (e.buttons == kPrimaryButton && outside && ctrl.zoom > 1)) {
      _panPointer = e.pointer;
    }
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer == _panPointer) ctrl.panViewport(e.localDelta);
  }

  void _up(PointerEvent e) {
    if (e.pointer == _panPointer) _panPointer = null;
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: St.view,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: St.line),
    ),
    child: ClipRRect(
      key: const ValueKey('viewport'),
      borderRadius: BorderRadius.circular(12),
      child: LayoutBuilder(
        builder: (context, box) {
          final frame = widget.frame;
          // The stage is as tall as the frame (the camera's field of view
          // is vertical, so a wider stage only shows more at the sides)
          // and as wide as the viewport's shape allows.
          final h = frame.height;
          const pad = 18.0;
          // Room for the tools along the top (two rows when narrow) and,
          // when the frame leaves no room beside it, the zoom buttons.
          final narrow = box.maxWidth < 760;
          final tools = narrow ? 76.0 : 44.0;
          final foot = narrow ? 40.0 : 8.0;
          final availW = box.maxWidth - pad * 2;
          final availH = box.maxHeight - tools - foot;
          final aspect = availW / availH;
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
          // Fit: the whole stage in the room between the tools and the
          // zoom buttons; zoomed, that times the zoom, moved by the pan.
          final fit = math.min(availW / size.width, availH / size.height);
          final scale = fit * ctrl.zoom;
          final middle = Offset(box.maxWidth / 2, tools + availH / 2);
          _middle = middle;
          final centre = middle + ctrl.pan;
          _stageRect = Rect.fromCenter(
            center: centre,
            width: size.width * scale,
            height: size.height * scale,
          );
          final scope = ViewportScope(
            ctrl: ctrl,
            handle: widget.handle,
            stageSize: size,
            frame: rect,
          );
          return Listener(
            behavior: HitTestBehavior.translucent,
            onPointerSignal: _signal,
            onPointerPanZoomStart: _pinchStart,
            onPointerPanZoomUpdate: _pinch,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned.fromRect(
                  rect: _stageRect,
                  child: FittedBox(
                    fit: BoxFit.fill,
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
                              child: widget.stage,
                            ),
                          ),
                          Positioned.fill(
                            child: IgnorePointer(
                              child: CustomPaint(
                                painter: _FramePainter(
                                  rect,
                                  viewing: ctrl.view.value != null,
                                ),
                              ),
                            ),
                          ),
                          for (final o in widget.overlays)
                            Positioned.fill(child: o(context, scope)),
                        ],
                      ),
                    ),
                  ),
                ),
                if (widget.busy != null)
                  Positioned(
                    left: 14,
                    top: tools + 6,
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
                        widget.busy!,
                        style: const TextStyle(color: St.fg, fontSize: 12),
                      ),
                    ),
                  ),
                Positioned(
                  right: 10,
                  top: 8,
                  left: 10,
                  child: _Tools(ctrl: ctrl),
                ),
                Positioned(
                  left: 10,
                  bottom: 8,
                  child: _ZoomBar(ctrl: ctrl, scale: scale, fit: fit),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

/// Zoom out, how far, zoom in, and Fit.
class _ZoomBar extends StatelessWidget {
  const _ZoomBar({required this.ctrl, required this.scale, required this.fit});
  final EditorController ctrl;
  final double scale, fit;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Chip(
        '−',
        key: const ValueKey('zoom-out'),
        enabled: ctrl.zoom > 1,
        onTap: () => ctrl.zoomViewport(ctrl.zoom / 1.25),
      ),
      const SizedBox(width: 4),
      Container(
        key: const ValueKey('zoom-label'),
        width: 54,
        alignment: Alignment.center,
        child: Text(
          '${(scale * 100).round()}%',
          style: St.num.copyWith(color: ctrl.zoom > 1 ? St.accent : St.fg2),
        ),
      ),
      const SizedBox(width: 4),
      Chip(
        '+',
        key: const ValueKey('zoom-in'),
        enabled: ctrl.zoom < 8,
        onTap: () => ctrl.zoomViewport(ctrl.zoom * 1.25),
      ),
      const SizedBox(width: 6),
      Chip(
        'Fit',
        key: const ValueKey('zoom-fit'),
        on: ctrl.zoom == 1,
        onTap: ctrl.fitViewport,
      ),
      const SizedBox(width: 8),
      Text(
        ctrl.zoom > 1
            ? 'Scroll or pinch to zoom · two fingers or the middle button to move'
            : 'Scroll or pinch to zoom',
        style: const TextStyle(color: St.fg3, fontSize: 10.5),
      ),
    ],
  );
}

/// The frame guide: the room outside the 9:16 frame dimmed, a hairline
/// round it and its size.
class _FramePainter extends CustomPainter {
  _FramePainter(this.frame, {required this.viewing});
  final Rect frame;
  final bool viewing;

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
      text: TextSpan(
        text: viewing ? 'View camera · not what renders' : '9:16 · 1080 × 1920',
        style: TextStyle(
          color: viewing ? St.accent : const Color(0xAAFFFFFF),
          fontSize: 11,
          fontFamily: St.mono,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(frame.left + 8, frame.bottom - tp.height - 8));
  }

  @override
  bool shouldRepaint(_FramePainter old) =>
      old.frame != frame || old.viewing != viewing;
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

/// The viewport's tools: the onion skin, detaching a widget, where the
/// view camera looks from, and the room around the frame.
class _Tools extends StatelessWidget {
  const _Tools({required this.ctrl});
  final EditorController ctrl;

  @override
  Widget build(BuildContext context) {
    final viewing = ctrl.view.value != null;
    return Wrap(
      alignment: WrapAlignment.end,
      spacing: 6,
      runSpacing: 6,
      children: [
        Chip(
          'Detach a widget',
          key: const ValueKey('detach'),
          on: ctrl.detaching,
          onTap: ctrl.toggleDetach,
        ),
        Chip(
          'Onion skin',
          key: const ValueKey('onion'),
          on: ctrl.onion,
          onTap: ctrl.toggleOnion,
        ),
        const SizedBox(width: 6),
        Chip(
          'Shot camera',
          key: const ValueKey('view-shot'),
          on: !viewing,
          onTap: ctrl.backToShot,
        ),
        for (final (key, label) in const [
          ('front', 'Front'),
          ('side', 'Side'),
          ('top', 'Top'),
        ])
          Chip(
            label,
            key: ValueKey('view-$key'),
            onTap: () => ctrl.viewFrom(key),
          ),
        if (viewing)
          Chip(
            'Key the camera here',
            key: const ValueKey('view-key'),
            onTap: ctrl.keyShotToView,
          ),
        const SizedBox(width: 6),
        // Notes (step 7): pin one on a layer, box a region, mark a moment,
        // or put one on the layer selected (in Layers, the timeline or the
        // Script pane).
        NoteTools(notes: NotesController.of(ctrl), compact: true),
        if (ctrl.film.scenes[ctrl.sceneIndex].layer(ctrl.selected) != null &&
            ctrl.layer is! CameraLayer)
          Chip(
            'Note on ${ctrl.layer.name}',
            key: const ValueKey('note-on-selected'),
            onTap: () => NotesController.of(ctrl).placePin(ctrl.selected),
          ),
        const SizedBox(width: 6),
        Chip(
          'Room around the frame',
          key: const ValueKey('room'),
          on: ctrl.room,
          onTap: ctrl.toggleRoom,
        ),
      ],
    );
  }
}

const _xColor = Color(0xFFFF4D4D);
const _yColor = Color(0xFF4ADE80);
const _zColor = Color(0xFF4D8DFF);
const _axisColors = [_xColor, _yColor, _zColor];

/// The selected part's path: the dashed ghost on the glass it starts from,
/// the line it travels (its pose's position, presets in) with a dot every
/// tenth of a second (bunched is slow, spread is fast), a diamond at each
/// key, a bend handle either side of each key (hollow where the path has
/// none yet), and a dot where it is now.
Widget pathOverlay(BuildContext context, ViewportScope scope) =>
    IgnorePointer(child: CustomPaint(painter: _PathPainter(scope)));

class _PathPainter extends CustomPainter {
  _PathPainter(this.scope)
    : super(
        repaint: Listenable.merge([
          scope.ctrl,
          scope.ctrl.time,
          scope.ctrl.edits,
          scope.ctrl.view,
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
    final view = scope.view;
    final space = scope.handle.space(part.id);
    if (route == null || view == null || space == null) return;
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
      final every = (scene.fps / 10).round().clamp(1, 30);
      for (var k = 0; k < line.length; k += every) {
        canvas.drawCircle(
          line[k],
          1.9,
          Paint()..color = const Color(0xE6FFFFFF),
        );
      }
    }
    // Bend handles, under the diamonds.
    for (final m in bendMarks(part)) {
      final key = view.project(space.world(part.path[m.key].at));
      final tip = view.project(space.world(part.path[m.key].at + m.vector));
      if (key == null || tip == null) continue;
      final line = Paint()
        ..color = m.ghost ? const Color(0x66FFFFFF) : const Color(0xCCFFFFFF)
        ..strokeWidth = 1;
      if (!m.ghost) canvas.drawLine(key, tip, line);
      canvas.drawCircle(tip, 4.2, Paint()..color = const Color(0xFF111111));
      canvas.drawCircle(
        tip,
        3.4,
        m.ghost
            ? (Paint()
                ..color = const Color(0x99FFFFFF)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.2)
            : (Paint()..color = const Color(0xFFFFFFFF)),
      );
    }
    final picked = scope.ctrl.selectedKey;
    for (final k in part.path) {
      final p = view.project(space.world(k.at));
      if (p == null) continue;
      final on =
          picked != null &&
          picked.layer == part.id &&
          (picked.t - k.t).abs() < 0.5 / scene.fps;
      final r = on ? 8.5 : 7.0;
      final d = Path()
        ..moveTo(p.dx, p.dy - r)
        ..lineTo(p.dx + r, p.dy)
        ..lineTo(p.dx, p.dy + r)
        ..lineTo(p.dx - r, p.dy)
        ..close();
      canvas.drawPath(d, Paint()..color = on ? St.butter : St.accent);
      canvas.drawPath(
        d,
        Paint()
          ..color = const Color(0xFF111111)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }
    final now = scope.partAt(i, scope.ctrl.t);
    if (now != null && scope.ctrl.t >= part.liftsAt) {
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
      if (len < 1e-6) continue;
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

/// The 3-axis handle on the selected layer, and every pointer on the
/// stage: a press on the handle, a bend handle, a key's diamond or the
/// selected part drags it; a click on a layer selects it; a drag on empty
/// space orbits the view camera, and the wheel moves it nearer or further.
/// While detaching, a click on the screen offers the app's widgets there.
Widget handleOverlay(BuildContext context, ViewportScope scope) =>
    _Handles(key: const ValueKey('handles'), scope: scope);

class _Handles extends StatefulWidget {
  const _Handles({super.key, required this.scope});
  final ViewportScope scope;

  @override
  State<_Handles> createState() => _HandlesState();
}

/// What a press landed on.
sealed class _Hit {
  const _Hit();
}

class _GizmoHit extends _Hit {
  const _GizmoHit(this.part);
  final GizmoPart part;
}

class _BendHit extends _Hit {
  const _BendHit(this.mark);
  final BendMark mark;
}

class _KeyHit extends _Hit {
  const _KeyHit(this.index);
  final int index;
}

class _BodyHit extends _Hit {
  const _BodyHit();
}

class _LayerHit extends _Hit {
  const _LayerHit(this.id);
  final String id;
}

class _EmptyHit extends _Hit {
  const _EmptyHit();
}

class _HandlesState extends State<_Handles> {
  ViewportScope get scope => widget.scope;
  EditorController get ctrl => scope.ctrl;

  _Hit? _down;
  Offset? _downAt;
  ViewDrag? _drag;
  int? _pointer;
  _Hit? _hover;
  Offset? _hoverAt;
  List<DetachCandidate>? _offer;
  Offset? _offerAt;
  DetachCandidate? _offerHover;

  /// What is under [p], in the order a press takes it.
  _Hit _hitAt(Offset p) {
    // The handle's square and arrows first, then the path's bend handles
    // and keys (small marks, so they win over the rings drawn round
    // them), then the rings, then what is drawn.
    final g = scope.gizmo;
    if (g != null && !ctrl.detaching) {
      final part = g.hit(p, rings: false);
      if (part != null) return _GizmoHit(part);
    }
    final l = ctrl.layer;
    final view = scope.view;
    if (l is PartLayer && view != null && !ctrl.detaching) {
      final space = scope.handle.space(l.id);
      if (space != null) {
        BendMark? best;
        var gap = 7.0;
        for (final m in bendMarks(l)) {
          final tip = view.project(space.world(l.path[m.key].at + m.vector));
          if (tip == null) continue;
          final d = (tip - p).distance;
          if (d < gap) {
            gap = d;
            best = m;
          }
        }
        if (best != null) return _BendHit(best);
        int? key;
        gap = 9;
        for (var i = 0; i < l.path.length; i++) {
          final at = view.project(space.world(l.path[i].at));
          if (at == null) continue;
          final d = (at - p).distance;
          if (d < gap) {
            gap = d;
            key = i;
          }
        }
        if (key != null) return _KeyHit(key);
      }
    }
    if (g != null && !ctrl.detaching) {
      final ring = g.hit(p);
      if (ring != null) return _GizmoHit(ring);
    }
    final scene = ctrl.scene;
    final order = [
      ...scene.texts.reversed,
      ...scene.parts.reversed,
      scene.phone,
    ];
    for (final layer in order) {
      if (!layer.visible) continue;
      if (layer is PartLayer && ctrl.t < layer.liftsAt) continue;
      final o = scope.handle.outline(layer.id);
      if (o != null && _inside(o, p)) {
        if (layer.id == ctrl.selected && layer is PartLayer && g != null) {
          return const _BodyHit();
        }
        return _LayerHit(layer.id);
      }
    }
    return const _EmptyHit();
  }

  void _start(_Hit hit, Offset p) {
    final g = scope.gizmo;
    final l = ctrl.layer;
    final view = scope.view;
    switch (hit) {
      case _GizmoHit(:final part) when g != null:
        _drag = part.moves
            ? MoveAlong(ctrl, l, g, part.axis, p)
            : part.turns
            ? TurnAbout(ctrl, l, g, part.axis, p)
            : ScaleBy(ctrl, l, g, p);
      case _BendHit(:final mark) when l is PartLayer && view != null:
        final space = scope.handle.space(l.id);
        if (space != null) {
          _drag = MoveFacing.bend(ctrl, l, mark, view, space, p);
        }
      case _KeyHit(:final index) when l is PartLayer && view != null:
        final space = scope.handle.space(l.id);
        if (space != null) {
          _drag = MoveFacing.key(ctrl, l, l.path[index], view, space, p);
        }
      case _BodyHit() when g != null:
        _drag = MoveFacing.layer(ctrl, l, g, p);
      case _LayerHit() || _EmptyHit():
        _drag = OrbitView(ctrl, p);
      default:
        break;
    }
  }

  void _down_(PointerDownEvent e) {
    if (e.buttons != kPrimaryButton || _pointer != null) return;
    if (_offer != null) {
      setState(() => _offer = null);
      return;
    }
    _pointer = e.pointer;
    _downAt = e.localPosition;
    _down = _hitAt(e.localPosition);
    // The handle's own pieces take the drag at once; elsewhere a drag
    // starts once the pointer has moved, and a press that stays is a click.
    if (_down is _GizmoHit || _down is _BendHit) _start(_down!, _downAt!);
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    if (_drag == null &&
        _down != null &&
        (e.localPosition - _downAt!).distance > 3) {
      _start(_down!, _downAt!);
    }
    _drag?.update(e.localPosition, alt: HardwareKeyboard.instance.isAltPressed);
  }

  void _up(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    final drag = _drag;
    final hit = _down;
    _pointer = null;
    _drag = null;
    _down = null;
    if (drag != null) {
      drag.end();
      return;
    }
    final p = e.localPosition;
    if (ctrl.detaching) {
      final offer = scope.handle.candidatesAt(p);
      setState(() {
        _offer = offer;
        _offerAt = p;
        _offerHover = offer.isEmpty ? null : offer.first;
      });
      return;
    }
    switch (hit) {
      case _KeyHit(:final index):
        final l = ctrl.layer;
        if (l is PartLayer) {
          ctrl.pickKey(KeyRef(l.id, 'Position', l.path[index].t));
          ctrl.settle();
        }
      case _LayerHit(:final id):
        ctrl.select(id);
      default:
        break;
    }
  }

  void _cancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _drag?.end();
    _drag = null;
    _down = null;
    _pointer = null;
  }

  void _hoverMove(PointerHoverEvent e) {
    final h = ctrl.detaching ? null : _hitAt(e.localPosition);
    setState(() {
      _hover = h;
      _hoverAt = e.localPosition;
    });
  }

  MouseCursor get _cursor => switch (_hover) {
    _GizmoHit() || _BendHit() || _KeyHit() => SystemMouseCursors.grab,
    _BodyHit() => SystemMouseCursors.move,
    _LayerHit() => SystemMouseCursors.click,
    _ when ctrl.detaching => SystemMouseCursors.precise,
    _ => SystemMouseCursors.basic,
  };

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: MouseRegion(
          cursor: _cursor,
          onHover: _hoverMove,
          onExit: (_) => setState(() => _hover = null),
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down_,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _cancel,
            child: CustomPaint(
              painter: _HandlesPainter(
                scope,
                hover: _hover,
                detaching: ctrl.detaching,
                detachAt: _offer == null ? _hoverAt : null,
                offered: _offerHover,
              ),
            ),
          ),
        ),
      ),
      if (_offer != null && _offerAt != null) _offerMenu(),
    ],
  );

  Widget _offerMenu() {
    final offer = _offer!;
    final at = _offerAt!;
    final stage = scope.stageSize;
    return Positioned(
      left: math.min(at.dx + 8, stage.width - 236),
      top: math.min(at.dy + 8, stage.height - 40.0 - offer.length * 30),
      child: Container(
        width: 228,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: const Color(0xF2141416),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: St.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 2, 4, 6),
              child: Text(
                offer.isEmpty ? 'No app widget here' : 'DETACH',
                style: St.head,
              ),
            ),
            for (final c in offer)
              MouseRegion(
                onEnter: (_) => setState(() => _offerHover = c),
                child: Tap(
                  key: ValueKey('detach-${c.type}-${c.index}'),
                  onTap: () {
                    setState(() => _offer = null);
                    ctrl.detach(
                      c.type,
                      index: c.index,
                      kind: c.kind,
                      phone: c.phone,
                    );
                  },
                  child: Container(
                    height: 28,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    alignment: Alignment.centerLeft,
                    decoration: BoxDecoration(
                      color: _offerHover == c ? St.raise : null,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${c.type}${c.index > 0 ? ' #${c.index}' : ''} · ${c.kind.label}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: St.body,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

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

class _HandlesPainter extends CustomPainter {
  _HandlesPainter(
    this.scope, {
    required this.hover,
    required this.detaching,
    required this.detachAt,
    required this.offered,
  }) : super(
         repaint: Listenable.merge([
           scope.ctrl,
           scope.ctrl.time,
           scope.ctrl.edits,
           scope.ctrl.view,
         ]),
       );
  final ViewportScope scope;
  final _Hit? hover;
  final bool detaching;
  final Offset? detachAt;
  final DetachCandidate? offered;

  @override
  void paint(Canvas canvas, Size size) {
    if (detaching) {
      _detachHint(canvas);
      return;
    }
    final g = scope.gizmo;
    if (g == null) return;
    final c = g.centreOnView;
    if (c == null) return;
    final lit = hover is _GizmoHit ? (hover! as _GizmoHit).part : null;
    // Rings, the far half fainter.
    for (var k = 0; k < 3; k++) {
      final ring = g.ring(k);
      final near = g.ringNear(k);
      final on = lit == GizmoPart.values[3 + k];
      for (var i = 0; i + 1 < ring.length && i + 1 < near.length; i++) {
        canvas.drawLine(
          ring[i],
          ring[i + 1],
          Paint()
            ..color = _axisColors[k].withValues(
              alpha: on ? 1 : (near[i] ? 0.85 : 0.28),
            )
            ..strokeWidth = on ? 3 : 1.6
            ..strokeCap = StrokeCap.round,
        );
      }
    }
    // Arrows, furthest first.
    final toEye = g.view.eye - g.centre;
    final order = [0, 1, 2]
      ..sort((a, b) => g.arrow(a).dot(toEye).compareTo(g.arrow(b).dot(toEye)));
    for (final k in order) {
      _arrow(canvas, g, k, on: lit == GizmoPart.values[k]);
    }
    // The size square.
    final sq = g.scaleCorner;
    if (sq != null) {
      final r = Rect.fromCenter(center: sq, width: 11, height: 11);
      canvas.drawRect(
        r,
        Paint()
          ..color = lit == GizmoPart.scale
              ? St.butter
              : const Color(0xFFF5F5F5),
      );
      canvas.drawRect(
        r,
        Paint()
          ..color = const Color(0xFF111111)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
    canvas.drawCircle(c, 4.5, Paint()..color = const Color(0xFF111111));
    canvas.drawCircle(c, 3, Paint()..color = const Color(0xFFFFFFFF));
  }

  void _arrow(Canvas canvas, Gizmo g, int k, {required bool on}) {
    final c = g.centreOnView!;
    final tip = g.tip(k);
    final color = _axisColors[k];
    if (tip == null) return;
    final len = (tip - c).distance;
    final label = const ['X', 'Y', 'Z'][k];
    if (len < 10) {
      // Seen end on: a ring round the centre, toward or away.
      final toward = g.arrow(k).dot(g.view.eye - g.centre) > 0;
      canvas.drawCircle(
        c,
        9,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = on ? 3 : 2,
      );
      if (toward) canvas.drawCircle(c, 3, Paint()..color = color);
      _label(canvas, c + const Offset(10, -18), label, color);
      return;
    }
    final dir = (tip - c) / len;
    final side = Offset(-dir.dy, dir.dx);
    final w = on ? 3.6 : 2.4;
    canvas.drawLine(
      c + dir * 7,
      tip - dir * 9,
      Paint()
        ..color = color
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round,
    );
    final head = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(
        (tip - dir * 13 + side * 5.5).dx,
        (tip - dir * 13 + side * 5.5).dy,
      )
      ..lineTo(
        (tip - dir * 13 - side * 5.5).dx,
        (tip - dir * 13 - side * 5.5).dy,
      )
      ..close();
    canvas.drawPath(head, Paint()..color = on ? St.butter : color);
    _label(canvas, tip + dir * 10 - const Offset(4, 7), label, color);
  }

  void _label(Canvas canvas, Offset at, String text, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          fontFamily: St.mono,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at);
  }

  void _detachHint(Canvas canvas) {
    DetachCandidate? c = offered;
    if (c == null && detachAt != null) {
      final under = scope.handle.candidatesAt(detachAt!);
      c = under.isEmpty ? null : under.first;
    }
    if (c == null) return;
    final o = scope.handle.screenOutline(c.slot, phoneId: c.phone);
    if (o == null) return;
    final path = Path()..addPolygon(o, true);
    canvas.drawPath(path, Paint()..color = const Color(0x33FF6B00));
    canvas.drawPath(
      path,
      Paint()
        ..color = St.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_HandlesPainter old) => true;
}
