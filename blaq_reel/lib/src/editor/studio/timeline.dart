// The Timeline: a ruler and a playhead you drag, then a row per layer with
// its bar, its keyframe diamonds (drag them in time), its presets (butter
// blocks: drag to move, pull the right edge to stretch) and its app
// actions (striped clips: drag to move, pull either edge to trim). The
// selected layer opens into a row per animated value.
//
// It zooms (⌘-scroll, a pinch, or the − + Fit buttons) and scrolls
// sideways (a sideways scroll, or the bar under the ruler), for longer
// scenes. A drag snaps to other keys, the edges of presets and clips, the
// playhead and whole frames, with a guide where it snapped; hold ⌘ to
// drag freely. Shift-click diamonds, or drag a box over empty lanes, to
// pick several keys; dragging one moves them all.
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../doc/layers.dart';
import 'controller.dart';
import 'ui.dart';

/// The Timeline.
class Timeline extends StatefulWidget {
  /// The Timeline of [ctrl]'s scene.
  const Timeline({super.key, required this.ctrl});

  /// The editor.
  final EditorController ctrl;

  @override
  State<Timeline> createState() => TimelineState();
}

/// Width of the names column.
const double _names = 170;

/// The gap between the names and the lanes.
const double _gap = 8;

/// How near, in points, a drag comes to something before it snaps.
const double _snapPoints = 8;

const double _layerRowH = 28, _layerPad = 5, _groupRowH = 22, _groupPad = 4;

/// One row of the timeline, where it sits in the rows' column.
class _Row {
  _Row(this.layer, this.group, this.top, this.height);
  final DocLayer layer;
  final String? group;
  final double top, height;
}

/// The timeline's state: its zoom and scroll, and the drag under way.
class TimelineState extends State<Timeline> {
  /// The editor.
  EditorController get ctrl => widget.ctrl;

  double _lastScale = 1;

  /// How far in: 1 shows the whole scene.
  double zoom = 1;

  /// The time at the lanes' left edge.
  double t0 = 0;

  double _laneW = 1;

  // What a drag on the timeline is moving, and from where.
  KeyRef? _key;
  double _from = 0;
  double _from2 = 0;
  Map<KeyRef, double>? _group;

  // The box being drawn to pick keys.
  Offset? _boxFrom, _boxTo;
  bool _boxAdd = false;
  int? _boxPointer;
  var _rows = <_Row>[];

  double get _pps => _laneW * zoom / ctrl.scene.duration;

  /// Seconds the lanes show.
  double get visible => ctrl.scene.duration / zoom;

  double _x(double t) => (t - t0) * _pps;

  double _timeAt(double x) =>
      (t0 + x / _pps).clamp(0, ctrl.scene.duration).toDouble();

  bool get _free => HardwareKeyboard.instance.isMetaPressed;

  double get _tolerance => _snapPoints / _pps;

  /// Zooms to [z], keeping the time at [x] (lane points) where it is.
  void zoomTo(double z, {double? x}) {
    final d = ctrl.scene.duration;
    // At most: a frame 28 points wide.
    final most = math.max(1.0, 28 * ctrl.scene.fps * d / _laneW);
    final next = z.clamp(1.0, most).toDouble();
    final at = x ?? _x(ctrl.localT).clamp(0, _laneW).toDouble();
    final t = t0 + at / _pps;
    setState(() {
      zoom = next;
      t0 = _clampT0(t - at / (_laneW * zoom / d));
    });
  }

  double _clampT0(double t) =>
      t.clamp(0, math.max(0, ctrl.scene.duration - visible)).toDouble();

  /// Scrolls the lanes by [dt] seconds.
  void scrollBy(double dt) => setState(() => t0 = _clampT0(t0 + dt));

  @override
  Widget build(BuildContext context) {
    final scene = ctrl.scene;
    return Panel(
      padding: 10,
      child: LayoutBuilder(
        builder: (context, box) {
          _laneW = math.max(1, box.maxWidth - _names - _gap);
          t0 = _clampT0(t0);
          // While playing, the playhead stays in view.
          if (ctrl.playing && zoom > 1) {
            final x = _x(ctrl.localT);
            if (x > _laneW * 0.92 || x < 0) {
              t0 = _clampT0(ctrl.localT - visible * 0.08);
            }
          }
          final x = _x(ctrl.localT);
          _rows = [];
          var y = 0.0;
          for (final l in scene.layers) {
            _rows.add(_Row(l, null, y, _layerRowH));
            y += _layerRowH + _layerPad;
            if (ctrl.selected == l.id) {
              for (final g in {for (final p in l.props) p.group}) {
                if (EditorController.keyTimes(l, g).isEmpty) continue;
                _rows.add(_Row(l, g, y, _groupRowH));
                y += _groupRowH + _groupPad;
              }
            }
          }
          final snapped = ctrl.snappedTo;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Controls(ctrl: ctrl, timeline: this),
              const SizedBox(height: 6),
              Row(
                children: [
                  const SizedBox(
                    width: _names + _gap,
                    child: Text('TIMELINE', style: St.head),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Ruler(
                          ctrl: ctrl,
                          timeAt: _timeAt,
                          t0: t0,
                          pps: _pps,
                          snap: snapped?.t,
                        ),
                        _ScrollBar(timeline: this),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Expanded(
                child: Listener(
                  onPointerSignal: _signal,
                  onPointerPanZoomStart: (_) => _lastScale = 1,
                  onPointerPanZoomUpdate: _pinch,
                  child: Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      SingleChildScrollView(
                        child: Listener(
                          behavior: HitTestBehavior.translucent,
                          onPointerDown: _boxDown,
                          onPointerMove: _boxMove,
                          onPointerUp: _boxUp,
                          onPointerCancel: (_) => _boxEnd(),
                          child: Stack(
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (final r in _rows)
                                    r.group == null
                                        ? _layerRow(r.layer)
                                        : _groupRow(r.layer, r.group!),
                                ],
                              ),
                              if (_boxFrom != null && _boxTo != null)
                                Positioned.fromRect(
                                  rect: Rect.fromPoints(_boxFrom!, _boxTo!),
                                  child: IgnorePointer(
                                    child: Container(
                                      key: const ValueKey('tl-box'),
                                      decoration: BoxDecoration(
                                        color: St.accent.withValues(
                                          alpha: 0.12,
                                        ),
                                        border: Border.all(color: St.accent),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      if (x >= -1 && x <= _laneW + 1)
                        Positioned(
                          left: _names + _gap + x - 1,
                          top: 0,
                          bottom: 0,
                          width: 2,
                          child: const IgnorePointer(
                            child: ColoredBox(color: St.accent),
                          ),
                        ),
                      if (snapped != null &&
                          _x(snapped.t) >= 0 &&
                          _x(snapped.t) <= _laneW)
                        Positioned(
                          left: _names + _gap + _x(snapped.t) - 0.5,
                          top: 0,
                          bottom: 0,
                          width: 1,
                          child: const IgnorePointer(
                            child: ColoredBox(
                              key: ValueKey('tl-snap'),
                              color: St.butter,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // ── Zoom and scroll by hand ──────────────────────────────────────────

  void _signal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    final keys = HardwareKeyboard.instance;
    final zoomIt = keys.isMetaPressed || keys.isControlPressed;
    final sideways =
        keys.isShiftPressed || e.scrollDelta.dx.abs() > e.scrollDelta.dy.abs();
    if (!zoomIt && !sideways) return; // Up and down scrolls the rows.
    GestureBinding.instance.pointerSignalResolver.register(e, (event) {
      final s = event as PointerScrollEvent;
      if (zoomIt) {
        zoomTo(
          zoom * math.exp(-s.scrollDelta.dy * 0.004),
          x: s.localPosition.dx - _names - _gap,
        );
      } else {
        final d = s.scrollDelta.dx != 0 ? s.scrollDelta.dx : s.scrollDelta.dy;
        scrollBy(d / _pps);
      }
    });
  }

  void _pinch(PointerPanZoomUpdateEvent e) {
    final step = e.scale / _lastScale;
    _lastScale = e.scale;
    if ((step - 1).abs() > 1e-4 && step > 0) {
      zoomTo(zoom * step, x: e.localPosition.dx - _names - _gap);
    } else if (e.localPanDelta.dx != 0) {
      scrollBy(-e.localPanDelta.dx / _pps);
    }
  }

  // ── Picking keys with a box ──────────────────────────────────────────

  _Row? _rowAt(double y) {
    for (final r in _rows) {
      if (y >= r.top && y < r.top + r.height) return r;
    }
    return null;
  }

  List<double> _timesOf(_Row r) => EditorController.keyTimes(r.layer, r.group);

  /// Whether something that drags (a diamond, a block, a clip) is at [p].
  bool _itemAt(Offset p) {
    final r = _rowAt(p.dy);
    if (r == null) return false;
    final x = p.dx - _names - _gap;
    if (x < 0) return true;
    for (final t in _timesOf(r)) {
      if ((_x(t) - x).abs() <= 8) return true;
    }
    if (r.group == null) {
      for (final pr in r.layer.presets) {
        if (x >= _x(pr.at) && x <= _x(pr.end)) return true;
      }
      for (final a in r.layer.actions) {
        if (x >= _x(a.at) && x <= _x(a.end)) return true;
      }
    }
    return false;
  }

  void _boxDown(PointerDownEvent e) {
    if (e.buttons != kPrimaryButton || _itemAt(e.localPosition)) return;
    _boxPointer = e.pointer;
    _boxFrom = e.localPosition;
    _boxTo = null;
    _boxAdd = HardwareKeyboard.instance.isShiftPressed;
  }

  void _boxMove(PointerMoveEvent e) {
    if (e.pointer != _boxPointer || _boxFrom == null) return;
    if (_boxTo == null && (e.localPosition - _boxFrom!).distance < 5) return;
    setState(() => _boxTo = e.localPosition);
  }

  void _boxUp(PointerUpEvent e) {
    if (e.pointer != _boxPointer) return;
    final from = _boxFrom, to = _boxTo;
    _boxEnd();
    if (from == null || to == null) return;
    final rect = Rect.fromPoints(from, to);
    final picked = <KeyRef>[];
    for (final r in _rows) {
      final cy = r.top + r.height / 2;
      if (cy < rect.top || cy > rect.bottom) continue;
      for (final t in _timesOf(r)) {
        final cx = _names + _gap + _x(t);
        if (cx >= rect.left && cx <= rect.right) {
          picked.add(KeyRef(r.layer.id, r.group, t));
        }
      }
    }
    ctrl.pickKeys(picked, add: _boxAdd);
  }

  void _boxEnd() {
    if (!mounted) return;
    setState(() {
      _boxFrom = null;
      _boxTo = null;
      _boxPointer = null;
    });
  }

  // ── Rows ─────────────────────────────────────────────────────────────

  Widget _name(DocLayer l, {String? group}) {
    final sel = ctrl.selected == l.id;
    return SizedBox(
      width: _names,
      child: Tap(
        onTap: () => ctrl.select(l.id),
        child: Padding(
          padding: EdgeInsets.only(
            left: group != null ? 26 : (l is PartLayer ? 12 : 0),
          ),
          child: Text(
            group ?? l.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: group != null
                  ? St.fg2
                  : (sel ? St.accent : (l.visible ? St.fg : St.fg3)),
              fontSize: group != null ? 11 : 11.5,
              fontWeight: sel && group == null
                  ? FontWeight.w600
                  : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }

  Widget _laneBox({
    required double height,
    required List<Widget> children,
    ValueChanged<double>? onTapAt,
  }) => Expanded(
    child: SizedBox(
      height: height,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: onTapAt == null ? null : (d) => onTapAt(d.localPosition.dx),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: St.lane,
            border: Border.all(color: St.line),
            borderRadius: BorderRadius.circular(7),
          ),
          child: ClipRect(
            // Inside the lane, with room for a diamond at the scene's ends.
            clipper: _LaneClip(
              left: t0 <= 1e-9,
              right: t0 + visible >= ctrl.scene.duration - 1e-9,
            ),
            child: Stack(clipBehavior: Clip.none, children: children),
          ),
        ),
      ),
    ),
  );

  Widget _layerRow(DocLayer l) {
    final (from, to) = l.span(ctrl.scene.duration);
    final times = EditorController.keyTimes(l);
    final sel = ctrl.selected == l.id;
    final left = _x(from), right = _x(to);
    return Padding(
      padding: const EdgeInsets.only(bottom: _layerPad),
      child: Row(
        children: [
          _name(l),
          const SizedBox(width: _gap),
          _laneBox(
            height: _layerRowH,
            onTapAt: (dx) {
              ctrl.select(l.id);
              ctrl.settle(_timeAt(dx));
            },
            children: [
              Positioned(
                left: left,
                width: (right - left).clamp(2, double.infinity).toDouble(),
                top: 3,
                bottom: 3,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: sel
                          ? St.bar.withValues(alpha: 1)
                          : St.bar.withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(5),
                      border: sel
                          ? Border.all(color: St.accent.withValues(alpha: 0.5))
                          : null,
                    ),
                  ),
                ),
              ),
              for (var i = 0; i < l.presets.length; i++) _presetBlock(l, i),
              for (var i = 0; i < l.actions.length; i++) _actionClip(l, i),
              for (var i = 0; i < times.length; i++)
                _diamond(KeyRef(l.id, null, times[i]), i, _layerRowH),
            ],
          ),
        ],
      ),
    );
  }

  Widget _groupRow(DocLayer l, String group) {
    final times = EditorController.keyTimes(l, group);
    return Padding(
      padding: const EdgeInsets.only(bottom: _groupPad),
      child: Row(
        children: [
          _name(l, group: group),
          const SizedBox(width: _gap),
          _laneBox(
            height: _groupRowH,
            onTapAt: (dx) => ctrl.settle(_timeAt(dx)),
            children: [
              for (var i = 0; i < times.length; i++)
                _diamond(KeyRef(l.id, group, times[i]), i, _groupRowH),
            ],
          ),
        ],
      ),
    );
  }

  bool _picked(KeyRef ref) {
    for (final k in {?ctrl.selectedKey, ...ctrl.selectedKeys}) {
      if (k.layer == ref.layer &&
          (k.t - ref.t).abs() < 0.5 / ctrl.scene.fps &&
          (k.group == null || ref.group == null || k.group == ref.group)) {
        return true;
      }
    }
    return false;
  }

  Widget _diamond(KeyRef ref, int i, double height) {
    const size = 11.0;
    final here = (ref.t - ctrl.localT).abs() < 0.5 / ctrl.scene.fps;
    return Positioned(
      key: ValueKey('key-${ref.layer}-${ref.group ?? 'all'}-$i'),
      left: _x(ref.t) - size * 0.72,
      top: (height - size * 1.45) / 2 - 1,
      child: DragBox(
        cursor: SystemMouseCursors.resizeLeftRight,
        onTap: () {
          if (HardwareKeyboard.instance.isShiftPressed) {
            ctrl.pickKey(ref, add: true);
          } else {
            ctrl.pickKey(ref);
          }
        },
        onStart: () {
          final many = ctrl.selectedKeys.length > 1 && _picked(ref);
          if (!many) ctrl.pickKey(ref);
          _key = ref;
          _from = ref.t;
          _group = many ? {for (final k in ctrl.selectedKeys) k: k.t} : null;
        },
        onDrag: (dx) {
          final k = _key;
          if (k == null) return;
          final group = _group;
          final ignore = {
            for (final r in group?.keys ?? [k]) (r.layer, r.t),
          };
          final s = ctrl.snapTime(
            _from + dx / _pps,
            tolerance: _tolerance,
            ignore: ignore,
            free: _free,
          );
          ctrl.noteSnap(s);
          if (group != null) {
            final moved = ctrl.moveKeysBy(group, s.t - _from);
            final origins = group.values.toList();
            _group = {
              for (var j = 0; j < moved.length; j++) moved[j]: origins[j],
            };
            final i = group.keys.toList().indexWhere(
              (r) => r.layer == k.layer && (r.t - k.t).abs() < 1e-6,
            );
            _key = moved[i < 0 ? 0 : i];
          } else {
            _key = ctrl.moveKey(k, s.t, exact: true);
          }
        },
        onEnd: () {
          _key = null;
          _group = null;
          ctrl.snappedTo = null;
          ctrl.settle();
        },
        child: Diamond(
          look: here ? DiamondLook.here : DiamondLook.animated,
          size: size,
          selected: _picked(ref),
        ),
      ),
    );
  }

  /// [start] (and [end], for a block's other edge) snapped; the start it
  /// gives.
  double _snapSpan(double start, double length, Set<(String, int)> self) {
    final a = ctrl.snapTime(
      start,
      tolerance: _tolerance,
      ignoreClips: self,
      free: _free,
    );
    final b = ctrl.snapTime(
      start + length,
      tolerance: _tolerance,
      ignoreClips: self,
      free: _free,
    );
    if (b.to != null &&
        (a.to == null || (b.t - start - length).abs() < (a.t - start).abs())) {
      ctrl.noteSnap(b);
      return b.t - length;
    }
    ctrl.noteSnap(a);
    return a.t;
  }

  Widget _presetBlock(DocLayer l, int i) {
    final p = l.presets[i];
    final sel = ctrl.selected == l.id && ctrl.selectedPreset == i;
    // Drawn up to the scene's end; a preset may run on past it (it holds).
    final w = ((p.end.clamp(0, ctrl.scene.duration) - p.at) * _pps)
        .clamp(12, double.infinity)
        .toDouble();
    final self = {('p:${l.id}', i)};
    return Positioned(
      key: ValueKey('preset-${l.id}-$i'),
      left: _x(p.at),
      width: w,
      top: 3,
      bottom: 3,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DragBox(
            onTap: () => ctrl.pickPreset(l.id, i),
            onStart: () {
              ctrl.pickPreset(l.id, i);
              _from = p.at;
            },
            onDrag: (dx) => ctrl.movePreset(
              l.id,
              i,
              _snapSpan(_from + dx / _pps, p.length, self),
              exact: true,
            ),
            onEnd: () => ctrl.snappedTo = null,
            child: Container(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(
                color: St.butter,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(
                  color: sel ? const Color(0xFFFFFFFF) : St.butter,
                  width: 1.4,
                ),
              ),
              child: Text(
                p.name,
                maxLines: 1,
                overflow: TextOverflow.clip,
                style: const TextStyle(
                  color: Color(0xFF111111),
                  fontSize: 9.5,
                  fontFamily: St.mono,
                ),
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: 7,
            child: DragBox(
              cursor: SystemMouseCursors.resizeColumn,
              onStart: () {
                ctrl.pickPreset(l.id, i);
                _from = p.length;
              },
              onDrag: (dx) {
                final s = ctrl.snapTime(
                  p.at + _from + dx / _pps,
                  tolerance: _tolerance,
                  ignoreClips: self,
                  free: _free,
                );
                ctrl.noteSnap(s);
                ctrl.trimPreset(l.id, i, s.t - p.at, exact: true);
              },
              onEnd: () => ctrl.snappedTo = null,
              child: const SizedBox.expand(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionClip(DocLayer l, int i) {
    final a = l.actions[i];
    final sel = ctrl.selected == l.id && ctrl.selectedAction == i;
    final w = ((a.end.clamp(0, ctrl.scene.duration) - a.at) * _pps)
        .clamp(10, double.infinity)
        .toDouble();
    final self = {('a:${l.id}', i)};
    return Positioned(
      key: ValueKey('action-${l.id}-$i'),
      left: _x(a.at),
      width: w,
      top: 3,
      bottom: 3,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DragBox(
            onTap: () => ctrl.pickAction(l.id, i),
            onStart: () {
              ctrl.pickAction(l.id, i);
              _from = a.at;
            },
            onDrag: (dx) => ctrl.moveAction(
              l.id,
              i,
              _snapSpan(_from + dx / _pps, a.length, self),
              exact: true,
            ),
            onEnd: () {
              ctrl.snappedTo = null;
              ctrl.actionsSettled();
            },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: CustomPaint(
                painter: const Stripes(St.mint, St.mint2),
                child: Container(
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: sel
                          ? const Color(0xFFFFFFFF)
                          : const Color(0x00000000),
                      width: 1.4,
                    ),
                  ),
                  child: Text(
                    '${a.kind.label} · ${a.length.toStringAsFixed(1)}s',
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    style: const TextStyle(
                      color: Color(0xFF111111),
                      fontSize: 9.5,
                      fontFamily: St.mono,
                    ),
                  ),
                ),
              ),
            ),
          ),
          for (final left in [true, false])
            Positioned(
              left: left ? 0 : null,
              right: left ? null : 0,
              top: 0,
              bottom: 0,
              width: 7,
              child: DragBox(
                cursor: SystemMouseCursors.resizeColumn,
                onStart: () {
                  ctrl.pickAction(l.id, i);
                  _from = left ? a.at : a.length;
                  _from2 = a.at;
                },
                onDrag: (dx) {
                  final edge = left
                      ? _from + dx / _pps
                      : _from2 + _from + dx / _pps;
                  final s = ctrl.snapTime(
                    edge,
                    tolerance: _tolerance,
                    ignoreClips: self,
                    free: _free,
                  );
                  ctrl.noteSnap(s);
                  left
                      ? ctrl.trimAction(l.id, i, at: s.t, exact: true)
                      : ctrl.trimAction(
                          l.id,
                          i,
                          length: s.t - a.at,
                          exact: true,
                        );
                },
                onEnd: () {
                  ctrl.snappedTo = null;
                  ctrl.actionsSettled();
                },
                child: const SizedBox.expand(),
              ),
            ),
        ],
      ),
    );
  }
}

/// A lane's clip: its box, with room either side for a diamond at its ends.
class _LaneClip extends CustomClipper<Rect> {
  const _LaneClip({required this.left, required this.right});

  /// Whether the scene's start, or its end, is in view.
  final bool left, right;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
    left ? -9 : 0,
    -4,
    size.width + (right ? 9 : 0),
    size.height + 4,
  );

  @override
  bool shouldReclip(_LaneClip old) => old.left != left || old.right != right;
}

/// Play, the time and the frame; the timeline's zoom; and what a drag
/// snapped to.
class _Controls extends StatelessWidget {
  const _Controls({required this.ctrl, required this.timeline});
  final EditorController ctrl;
  final TimelineState timeline;

  @override
  Widget build(BuildContext context) {
    final scene = ctrl.scene;
    final frame = (ctrl.localT * scene.fps).round();
    final clip = ctrl.selectedAction == null
        ? null
        : ctrl.layer.actions.elementAtOrNull(ctrl.selectedAction!);
    final picked = {?ctrl.selectedKey, ...ctrl.selectedKeys}.length;
    final snapped = ctrl.snappedTo;
    return Row(
      children: [
        Btn(
          ctrl.playing ? 'Pause' : 'Play',
          key: const ValueKey('play'),
          icon: ctrl.playing ? '❚❚' : '▶',
          primary: true,
          onTap: ctrl.togglePlay,
        ),
        const SizedBox(width: 12),
        Text(
          '${secs(ctrl.localT)} / ${secs(scene.duration)}',
          style: St.num.copyWith(fontSize: 13),
        ),
        const SizedBox(width: 12),
        Text(
          'frame $frame of ${scene.frames}',
          style: St.num.copyWith(color: St.fg3),
        ),
        const SizedBox(width: 16),
        Chip(
          '−',
          key: const ValueKey('tl-zoom-out'),
          enabled: timeline.zoom > 1,
          onTap: () => timeline.zoomTo(timeline.zoom / 1.5),
        ),
        const SizedBox(width: 4),
        SizedBox(
          width: 46,
          child: Text(
            '×${timeline.zoom.toStringAsFixed(timeline.zoom < 10 ? 1 : 0)}',
            key: const ValueKey('tl-zoom-label'),
            textAlign: TextAlign.center,
            style: St.num.copyWith(
              color: timeline.zoom > 1 ? St.accent : St.fg2,
            ),
          ),
        ),
        const SizedBox(width: 4),
        Chip(
          '+',
          key: const ValueKey('tl-zoom-in'),
          onTap: () => timeline.zoomTo(timeline.zoom * 1.5),
        ),
        const SizedBox(width: 6),
        Chip(
          'Fit',
          key: const ValueKey('tl-fit'),
          on: timeline.zoom == 1,
          onTap: () => timeline.zoomTo(1),
        ),
        const Spacer(),
        Flexible(
          flex: 4,
          child: Text(
            snapped != null
                ? 'Snapped to ${snapped.to} · ${secs(snapped.t)} · hold ⌘ to drag freely'
                : clip != null
                ? '${clip.kind.label} clip · ${secs(clip.at)} to ${secs(clip.end)}'
                : picked > 1
                ? '$picked keys picked · drag one to move them all · Delete takes them away'
                : 'Drag to scrub · drag a diamond to move a key (it snaps; ⌘ for free) · shift-click or drag a box to pick several · ⌘-scroll to zoom',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: TextStyle(
              color: snapped != null ? St.butter : St.fg3,
              fontSize: 11,
            ),
          ),
        ),
      ],
    );
  }
}

/// Where the lanes are in the scene: a thumb you drag to scroll.
class _ScrollBar extends StatelessWidget {
  const _ScrollBar({required this.timeline});
  final TimelineState timeline;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final d = timeline.ctrl.scene.duration;
      final w = box.maxWidth;
      final left = timeline.t0 / d * w;
      final width = math.max(24.0, timeline.visible / d * w);
      return SizedBox(
        height: 7,
        child: Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: St.lane,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            if (timeline.zoom > 1)
              Positioned(
                left: left,
                width: width,
                top: 1,
                bottom: 1,
                child: _Thumb(
                  key: const ValueKey('tl-scroll'),
                  timeline: timeline,
                  perPoint: d / w,
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _Thumb extends StatelessWidget {
  const _Thumb({super.key, required this.timeline, required this.perPoint});
  final TimelineState timeline;
  final double perPoint;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onHorizontalDragUpdate: (d) => timeline.scrollBy(d.delta.dx * perPoint),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: St.fg3,
        borderRadius: BorderRadius.circular(3),
      ),
    ),
  );
}

/// Seconds along the top; drag or click it to move the playhead, let go
/// and the frame shown is exact.
class _Ruler extends StatelessWidget {
  const _Ruler({
    required this.ctrl,
    required this.timeAt,
    required this.t0,
    required this.pps,
    this.snap,
  });
  final EditorController ctrl;
  final double Function(double dx) timeAt;
  final double t0, pps;
  final double? snap;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.resizeLeftRight,
    child: GestureDetector(
      key: const ValueKey('ruler'),
      behavior: HitTestBehavior.opaque,
      onTapDown: (d) => ctrl.scrub(timeAt(d.localPosition.dx)),
      onTapUp: (_) => ctrl.settle(),
      onHorizontalDragStart: (d) => ctrl.scrub(timeAt(d.localPosition.dx)),
      onHorizontalDragUpdate: (d) => ctrl.scrub(timeAt(d.localPosition.dx)),
      onHorizontalDragEnd: (_) => ctrl.settle(),
      child: SizedBox(
        height: 22,
        child: CustomPaint(
          painter: _RulerPainter(
            ctrl.scene.duration,
            ctrl.localT,
            t0,
            pps,
            ctrl.scene.fps,
            snap,
          ),
        ),
      ),
    ),
  );
}

class _RulerPainter extends CustomPainter {
  _RulerPainter(this.duration, this.t, this.t0, this.pps, this.fps, this.snap);
  final double duration, t, t0, pps;
  final int fps;
  final double? snap;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Rect.fromLTWH(-8, 0, size.width + 16, size.height));
    // Labels at least 56 points apart; ticks a fifth of that, or every
    // frame once frames are wide enough to see.
    const steps = [0.1, 0.2, 0.5, 1.0, 2.0, 5.0, 10.0, 15.0, 30.0, 60.0];
    final label = steps.firstWhere((s) => s * pps >= 56, orElse: () => 60);
    final frame = 1 / fps;
    final tick = frame * pps >= 6 ? frame : label / 5;
    final first = (t0 / tick).floor() * tick;
    final end = t0 + size.width / pps;
    final paint = Paint();
    for (var s = first; s <= end + 1e-9; s += tick) {
      if (s < -1e-9 || s > duration + 1e-9) continue;
      final x = (s - t0) * pps;
      final major = ((s / label) - (s / label).roundToDouble()).abs() < 1e-6;
      final h = major ? 9.0 : 4.0;
      canvas.drawLine(
        Offset(x, size.height - h),
        Offset(x, size.height),
        paint..color = major ? St.fg3 : St.line,
      );
      if (major) {
        final text = label >= 1 ? '${s.round()}s' : '${s.toStringAsFixed(1)}s';
        final tp = TextPainter(
          text: TextSpan(
            text: text,
            style: const TextStyle(
              color: St.fg2,
              fontSize: 9.5,
              fontFamily: St.mono,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset((x + 3).clamp(0, size.width - tp.width), 0));
      }
    }
    if (snap != null) {
      final x = (snap! - t0) * pps;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()
          ..color = St.butter
          ..strokeWidth = 1,
      );
    }
    // The playhead's head.
    final x = (t - t0) * pps;
    if (x < -8 || x > size.width + 8) return;
    final head = Path()
      ..moveTo(x - 6, 2)
      ..lineTo(x + 6, 2)
      ..lineTo(x + 6, 10)
      ..lineTo(x, 16)
      ..lineTo(x - 6, 10)
      ..close();
    canvas.drawPath(head, Paint()..color = St.accent);
    canvas.drawLine(
      Offset(x, 16),
      Offset(x, size.height),
      Paint()
        ..color = St.accent
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_RulerPainter old) => true;
}
