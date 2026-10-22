// Notes on the canvas: each note pinned to a layer shows as a numbered
// badge on the layer's corner, a region note as its box (solid near its
// moment, faint otherwise), a moment note as a badge along the frame's top
// while the playhead is near it. With Pin on layer picked, the layer under
// the pointer lights and a click pins a note to it; with Box a region, a
// drag draws the box. After Claude changes the scene, the layers it
// touched glow for a moment. The overlay also tells the notes what the
// stage shows (a layer's box, the app's widgets under a box), for Claude.
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../doc/film.dart';
import '../doc/layers.dart';
import '../editor/studio/notes_panel.dart';
import '../editor/studio/ui.dart';
import '../editor/studio/viewport.dart';
import '../shot/shot_stage.dart';
import 'notes_controller.dart';

/// The notes' overlay on the viewport (see the file's head).
Widget notesOverlay(BuildContext context, ViewportScope scope) =>
    _NotesLayer(key: const ValueKey('notes-overlay'), scope: scope);

/// What the stage shows, for the notes.
class StageSight implements NoteSight {
  /// The sight of [scope].
  StageSight(this.scope);

  /// The viewport's scope.
  final ViewportScope scope;

  @override
  Rect get frame => scope.frame;

  @override
  double get pixelRatio => scope.ctrl.film.width / scope.frame.width;

  @override
  Rect? layerBox(String id) => _bounds(scope.handle.outline(id));

  @override
  List<DetachCandidate> widgetsIn(Rect box) {
    final r = box.intersect(scope.frame);
    if (r.isEmpty) return const [];
    final step = math.max(6.0, math.sqrt(r.width * r.height / 400));
    final seen = <String, (DetachCandidate, Rect)>{};
    for (var y = r.top + step / 2; y < r.bottom; y += step) {
      for (var x = r.left + step / 2; x < r.right; x += step) {
        for (final c in scope.handle.candidatesAt(Offset(x, y))) {
          final k = '${c.phone}/${c.type}/${c.index}';
          if (seen.containsKey(k)) continue;
          final b = _bounds(
            scope.handle.screenOutline(c.slot, phoneId: c.phone),
          );
          if (b == null) continue;
          seen[k] = (c, b);
        }
      }
    }
    // Only what lies mostly inside the box: not the lists and pages the box
    // sits in. Of the widgets drawn in one same box (a row, its ink, its
    // material), only the one the app names: not Flutter's own, nor a
    // private one when a public one is there, the outermost of those.
    final groups = <String, List<(DetachCandidate, Rect)>>{};
    for (final (c, b) in seen.values) {
      if (_share(b, r) < 0.6) continue;
      final k =
          '${c.phone}/${(b.left / 3).round()}/${(b.top / 3).round()}/'
          '${(b.width / 3).round()}/${(b.height / 3).round()}';
      groups.putIfAbsent(k, () => []).add((c, b));
    }
    int rank(DetachCandidate c) =>
        _framework.contains(c.type) ? 0 : (c.type.startsWith('_') ? 1 : 2);
    final inside = <(DetachCandidate, Rect)>[];
    for (final g in groups.values) {
      final best = g.map((e) => rank(e.$1)).reduce(math.max);
      if (best == 0) continue;
      inside.add(g.lastWhere((e) => rank(e.$1) == best));
    }
    inside.sort((a, b) {
      final dy = a.$2.top.compareTo(b.$2.top);
      return dy != 0 ? dy : a.$2.left.compareTo(b.$2.left);
    });
    return [for (final (c, _) in inside) c];
  }

  /// Flutter's own widgets, which wrap the app's: never what a note means.
  static const _framework = {
    'InkWell',
    'InkResponse',
    '_InkResponseStateWidget',
    'Material',
    'AnimatedBuilder',
    'AnimatedContainer',
    'Gap',
    'SizedBox',
    'Padding',
    'Container',
    'GestureDetector',
    'DecoratedBox',
    'ClipRRect',
    'ClipPath',
    'Center',
    'Align',
    'Row',
    'Column',
    'Stack',
    'Expanded',
    'Flexible',
    'Semantics',
    'MouseRegion',
    'Listener',
    'Opacity',
    'Transform',
    'DefaultTextStyle',
    'Text',
    'RichText',
    'Builder',
    'LayoutBuilder',
    'ListenableBuilder',
    'ValueListenableBuilder',
    'Scrollable',
    'ListView',
    'SingleChildScrollView',
    'CustomPaint',
    'Positioned',
    'IgnorePointer',
    'AbsorbPointer',
    'FittedBox',
    'ConstrainedBox',
    'SafeArea',
    'Wrap',
    'Ink',
    'Card',
    'ColoredBox',
    'PhysicalModel',
    'PhysicalShape',
    '_HitTestableAtOrigin',
  };

  static double _share(Rect b, Rect r) {
    final i = b.intersect(r);
    if (i.isEmpty || b.isEmpty) return 0;
    return (i.width * i.height) / (b.width * b.height);
  }
}

Rect? _bounds(List<Offset>? poly) {
  if (poly == null || poly.isEmpty) return null;
  var l = poly.first.dx, t = poly.first.dy, r = l, b = t;
  for (final p in poly) {
    l = math.min(l, p.dx);
    t = math.min(t, p.dy);
    r = math.max(r, p.dx);
    b = math.max(b, p.dy);
  }
  return Rect.fromLTRB(l, t, r, b);
}

class _NotesLayer extends StatefulWidget {
  const _NotesLayer({super.key, required this.scope});
  final ViewportScope scope;

  @override
  State<_NotesLayer> createState() => _NotesLayerState();
}

class _NotesLayerState extends State<_NotesLayer>
    with SingleTickerProviderStateMixin {
  ViewportScope get scope => widget.scope;
  NotesController get notes => NotesController.of(scope.ctrl);

  late final Ticker _glow = createTicker((_) {
    final f = notes.flash.value;
    if (f == null || f.since.elapsedMilliseconds > NoteFlash.seconds * 1000) {
      _glow.stop();
      notes.flash.value = null;
    }
    setState(() {});
  });

  Offset? _from, _to;
  String? _hover;

  @override
  void initState() {
    super.initState();
    notes.flash.addListener(_flashed);
  }

  @override
  void didUpdateWidget(_NotesLayer old) {
    super.didUpdateWidget(old);
    if (old.scope.ctrl != scope.ctrl) {
      NotesController.of(old.scope.ctrl).flash.removeListener(_flashed);
      notes.flash.addListener(_flashed);
    }
  }

  @override
  void dispose() {
    notes.flash.removeListener(_flashed);
    _glow.dispose();
    super.dispose();
  }

  void _flashed() {
    if (notes.flash.value != null && !_glow.isActive) _glow.start();
  }

  /// The layer under [p], front first: words, then parts, then phones.
  String? _layerAt(Offset p) {
    final scene = scope.ctrl.scene;
    final order = <DocLayer>[
      ...scene.texts.reversed,
      ...scene.parts.reversed,
      ...scene.phones.reversed,
    ];
    for (final l in order) {
      if (!l.visible) continue;
      final o = scope.handle.outline(l.id);
      if (o != null && _inside(o, p)) return l.id;
    }
    return null;
  }

  void _down(PointerDownEvent e) {
    if (e.buttons != kPrimaryButton) return;
    if (notes.tool == NoteTool.box) {
      setState(() {
        _from = e.localPosition;
        _to = e.localPosition;
      });
    }
  }

  void _move(PointerMoveEvent e) {
    if (_from != null) setState(() => _to = e.localPosition);
  }

  void _up(PointerUpEvent e) {
    final tool = notes.tool;
    if (tool == NoteTool.pin) {
      final id = _layerAt(e.localPosition);
      if (id != null) notes.placePin(id);
      return;
    }
    if (tool == NoteTool.box && _from != null) {
      final r = Rect.fromPoints(_from!, e.localPosition).intersect(scope.frame);
      setState(() {
        _from = null;
        _to = null;
      });
      if (r.width < 6 || r.height < 6) return;
      final k = scope.ctrl.film.width / scope.frame.width;
      notes.placeBox([
        (r.left - scope.frame.left) * k,
        (r.top - scope.frame.top) * k,
        r.width * k,
        r.height * k,
      ]);
    }
  }

  @override
  Widget build(BuildContext context) {
    notes.sight = StageSight(scope);
    return ListenableBuilder(
      listenable: Listenable.merge([
        notes,
        scope.ctrl,
        scope.ctrl.time,
        scope.ctrl.edits,
      ]),
      builder: (context, _) {
        final tool = notes.tool;
        final drawing = tool == NoteTool.pin || tool == NoteTool.box;
        final pins = _pins();
        return Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _NotesPainter(
                    scope,
                    notes,
                    hover: drawing && tool == NoteTool.pin ? _hover : null,
                    drawing: _from == null || _to == null
                        ? null
                        : Rect.fromPoints(_from!, _to!),
                  ),
                ),
              ),
            ),
            if (drawing)
              Positioned.fill(
                child: MouseRegion(
                  cursor: SystemMouseCursors.precise,
                  onHover: (e) {
                    final h = tool == NoteTool.pin
                        ? _layerAt(e.localPosition)
                        : null;
                    if (h != _hover) setState(() => _hover = h);
                  },
                  onExit: (_) => setState(() => _hover = null),
                  child: Listener(
                    key: const ValueKey('notes-draw'),
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: _down,
                    onPointerMove: _move,
                    onPointerUp: _up,
                  ),
                ),
              ),
            ...pins,
          ],
        );
      },
    );
  }

  /// A badge for each note on the canvas now, which opens it.
  List<Widget> _pins() {
    final ctrl = scope.ctrl;
    final film = ctrl.film;
    final out = <Widget>[];
    void add(int scene, int i, NotePin n, Offset at) {
      final ref = NoteRef(scene, n.id);
      final picked = notes.picked == ref;
      out.add(
        Positioned(
          left: at.dx - 12,
          top: at.dy - 12,
          child: Tap(
            key: ValueKey('note-badge-$scene-${n.id}'),
            onTap: () => notes.pick(ref),
            child: Container(
              decoration: picked
                  ? BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: St.accent, width: 2),
                    )
                  : null,
              padding: const EdgeInsets.all(1),
              child: NoteBadge(
                noteNumber(scene, i),
                open: n.status == NoteStatus.open,
                busy: notes.jobs.containsKey(ref),
                size: 22,
              ),
            ),
          ),
        ),
      );
    }

    final s = ctrl.sceneIndex;
    final t = ctrl.localT;
    final list = film.scenes[s].notes;
    var moments = 0;
    for (var i = 0; i < list.length; i++) {
      final n = list[i];
      final a = n.anchor;
      if (a == null) continue;
      switch (a.kind) {
        case AnchorKind.layer:
          final b = _bounds(scope.handle.outline(a.layer!));
          if (b != null) add(s, i, n, b.topRight);
        case AnchorKind.region:
          final r = _regionRect(a.box!);
          add(s, i, n, r.topLeft);
        case AnchorKind.moment:
          if ((a.at! - t).abs() <= 0.5 || notes.picked == NoteRef(s, n.id)) {
            add(
              s,
              i,
              n,
              scope.frame.topLeft + Offset(22 + 30.0 * moments++, 22),
            );
          }
      }
    }
    return out;
  }

  Rect _regionRect(List<double> b) {
    final k = scope.frame.width / scope.ctrl.film.width;
    return Rect.fromLTWH(
      scope.frame.left + b[0] * k,
      scope.frame.top + b[1] * k,
      b[2] * k,
      b[3] * k,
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

class _NotesPainter extends CustomPainter {
  _NotesPainter(this.scope, this.notes, {this.hover, this.drawing});
  final ViewportScope scope;
  final NotesController notes;
  final String? hover;
  final Rect? drawing;

  @override
  void paint(Canvas canvas, Size size) {
    final ctrl = scope.ctrl;
    final s = ctrl.sceneIndex;
    final t = ctrl.localT;
    final k = scope.frame.width / ctrl.film.width;
    for (final n in ctrl.film.scenes[s].notes) {
      final a = n.anchor;
      if (a == null || a.kind != AnchorKind.region) continue;
      final b = a.box!;
      final r = Rect.fromLTWH(
        scope.frame.left + b[0] * k,
        scope.frame.top + b[1] * k,
        b[2] * k,
        b[3] * k,
      );
      final near = (a.at! - t).abs() <= 0.5 || notes.picked == NoteRef(s, n.id);
      final open = n.status == NoteStatus.open;
      final c = open ? St.butter : St.fg3;
      canvas.drawRect(
        r,
        Paint()..color = c.withValues(alpha: near ? 0.16 : 0.05),
      );
      _dashed(
        canvas,
        r,
        Paint()
          ..color = c.withValues(alpha: near ? 1 : 0.35)
          ..strokeWidth = near ? 2 : 1.2,
      );
    }
    // The note being written: its box, or its layer, until it is sent.
    final draft = notes.draft;
    if (draft != null && draft.scene == s) {
      final a = draft.anchor;
      if (a.kind == AnchorKind.region) {
        final b = a.box!;
        final r = Rect.fromLTWH(
          scope.frame.left + b[0] * k,
          scope.frame.top + b[1] * k,
          b[2] * k,
          b[3] * k,
        );
        canvas.drawRect(r, Paint()..color = const Color(0x33FFD97A));
        _dashed(
          canvas,
          r,
          Paint()
            ..color = St.accent
            ..strokeWidth = 2.5,
        );
      } else if (a.kind == AnchorKind.layer) {
        final o = scope.handle.outline(a.layer!);
        if (o != null) {
          canvas.drawPath(
            Path()..addPolygon(o, true),
            Paint()
              ..color = St.accent
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.5,
          );
        }
      }
    }
    final h = hover;
    if (h != null) {
      final o = scope.handle.outline(h);
      if (o != null) {
        final path = Path()..addPolygon(o, true);
        canvas
          ..drawPath(path, Paint()..color = const Color(0x33FFD97A))
          ..drawPath(
            path,
            Paint()
              ..color = St.butter
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          );
      }
    }
    final d = drawing;
    if (d != null) {
      canvas.drawRect(d, Paint()..color = const Color(0x26FFD97A));
      _dashed(
        canvas,
        d,
        Paint()
          ..color = St.butter
          ..strokeWidth = 2,
      );
    }
    // The layers a change just touched, glowing and fading.
    final f = notes.flash.value;
    if (f != null && (f.scene == s || f.scene < 0)) {
      final p = (f.since.elapsedMilliseconds / 1000 / NoteFlash.seconds).clamp(
        0.0,
        1.0,
      );
      final alpha = (1 - p) * (0.6 + 0.4 * math.cos(p * math.pi * 6).abs());
      for (final id in f.layers) {
        final o = scope.handle.outline(id);
        if (o == null) continue;
        final path = Path()..addPolygon(o, true);
        canvas
          ..drawPath(
            path,
            Paint()
              ..color = St.butter.withValues(alpha: alpha * 0.5)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 10
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
          )
          ..drawPath(
            path,
            Paint()
              ..color = St.butter.withValues(alpha: alpha)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.5,
          );
      }
    }
  }

  static void _dashed(Canvas canvas, Rect r, Paint paint) {
    final pts = [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft];
    for (var i = 0; i < 4; i++) {
      final a = pts[i], b = pts[(i + 1) % 4];
      final len = (b - a).distance;
      if (len < 1e-6) continue;
      final dir = (b - a) / len;
      for (var s = 0.0; s < len; s += 9) {
        canvas.drawLine(a + dir * s, a + dir * math.min(s + 5, len), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_NotesPainter old) => true;
}
