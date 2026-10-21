// The Timeline: a ruler and a playhead you drag, then a row per layer with
// its bar, its keyframe diamonds (drag them in time), its presets (butter
// blocks: drag to move, pull the right edge to stretch) and its app
// actions (striped clips: drag to move, pull either edge to trim). The
// selected layer opens into a row per animated value.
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
  State<Timeline> createState() => _TimelineState();
}

/// Width of the names column.
const double _names = 170;

/// The gap between the names and the lanes.
const double _gap = 8;

class _TimelineState extends State<Timeline> {
  EditorController get ctrl => widget.ctrl;

  // What a drag on the timeline is moving, and from where.
  KeyRef? _key;
  double _from = 0;

  double _pps(double laneWidth) => laneWidth / ctrl.scene.duration;

  double _timeAt(double x, double laneWidth) =>
      (x / laneWidth * ctrl.scene.duration)
          .clamp(0, ctrl.scene.duration)
          .toDouble();

  @override
  Widget build(BuildContext context) {
    final scene = ctrl.scene;
    return Panel(
      padding: 10,
      child: LayoutBuilder(
        builder: (context, box) {
          final lane = box.maxWidth - _names - _gap;
          final pps = _pps(lane);
          final x = ctrl.t * pps;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Controls(ctrl: ctrl),
              const SizedBox(height: 6),
              Row(
                children: [
                  const SizedBox(
                    width: _names + _gap,
                    child: Text('TIMELINE', style: St.head),
                  ),
                  Expanded(
                    child: _Ruler(
                      ctrl: ctrl,
                      timeAt: (dx) => _timeAt(dx, lane),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Expanded(
                child: Stack(
                  clipBehavior: Clip.hardEdge,
                  children: [
                    SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final l in scene.layers) ...[
                            _layerRow(l, lane, pps),
                            if (ctrl.selected == l.id)
                              for (final g in {
                                for (final p in l.props) p.group,
                              })
                                if (EditorController.keyTimes(l, g).isNotEmpty)
                                  _groupRow(l, g, lane, pps),
                          ],
                        ],
                      ),
                    ),
                    Positioned(
                      left: _names + _gap + x - 1,
                      top: 0,
                      bottom: 0,
                      width: 2,
                      child: const IgnorePointer(
                        child: ColoredBox(color: St.accent),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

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

  Widget _lane({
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
          child: Stack(clipBehavior: Clip.none, children: children),
        ),
      ),
    ),
  );

  Widget _layerRow(DocLayer l, double lane, double pps) {
    final (from, to) = l.span(ctrl.scene.duration);
    final times = EditorController.keyTimes(l);
    final sel = ctrl.selected == l.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        children: [
          _name(l),
          const SizedBox(width: _gap),
          _lane(
            height: 28,
            onTapAt: (dx) {
              ctrl.select(l.id);
              ctrl.settle(dx / pps);
            },
            children: [
              Positioned(
                left: from * pps,
                width: ((to - from) * pps).clamp(2, lane).toDouble(),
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
              for (var i = 0; i < l.presets.length; i++)
                _presetBlock(l, i, pps),
              for (var i = 0; i < l.actions.length; i++) _actionClip(l, i, pps),
              for (var i = 0; i < times.length; i++)
                _diamond(KeyRef(l.id, null, times[i]), i, pps, 28),
            ],
          ),
        ],
      ),
    );
  }

  Widget _groupRow(DocLayer l, String group, double lane, double pps) {
    final times = EditorController.keyTimes(l, group);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          _name(l, group: group),
          const SizedBox(width: _gap),
          _lane(
            height: 22,
            onTapAt: (dx) => ctrl.settle(dx / pps),
            children: [
              for (var i = 0; i < times.length; i++)
                _diamond(KeyRef(l.id, group, times[i]), i, pps, 22),
            ],
          ),
        ],
      ),
    );
  }

  Widget _diamond(KeyRef ref, int i, double pps, double height) {
    const size = 11.0;
    final here = (ref.t - ctrl.t).abs() < 0.5 / ctrl.scene.fps;
    final picked = ctrl.selectedKey == ref;
    return Positioned(
      key: ValueKey('key-${ref.layer}-${ref.group ?? 'all'}-$i'),
      left: ref.t * pps - size * 0.72,
      top: (height - size * 1.45) / 2 - 1,
      child: DragBox(
        cursor: SystemMouseCursors.resizeLeftRight,
        onTap: () => ctrl.pickKey(ref),
        onStart: () {
          ctrl.pickKey(ref);
          _key = ref;
          _from = ref.t;
        },
        onDrag: (dx) {
          final k = _key;
          if (k == null) return;
          _key = ctrl.moveKey(k, _from + dx / pps);
        },
        onEnd: () {
          _key = null;
          ctrl.settle();
        },
        child: Diamond(
          look: here ? DiamondLook.here : DiamondLook.animated,
          size: size,
          selected: picked,
        ),
      ),
    );
  }

  Widget _presetBlock(DocLayer l, int i, double pps) {
    final p = l.presets[i];
    final sel = ctrl.selected == l.id && ctrl.selectedPreset == i;
    // Drawn up to the scene's end; a preset may run on past it (it holds).
    final w = ((p.end.clamp(0, ctrl.scene.duration) - p.at) * pps)
        .clamp(12, double.infinity)
        .toDouble();
    return Positioned(
      key: ValueKey('preset-${l.id}-$i'),
      left: p.at * pps,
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
            onDrag: (dx) => ctrl.movePreset(l.id, i, _from + dx / pps),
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
              onDrag: (dx) => ctrl.trimPreset(l.id, i, _from + dx / pps),
              child: const SizedBox.expand(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionClip(DocLayer l, int i, double pps) {
    final a = l.actions[i];
    final sel = ctrl.selected == l.id && ctrl.selectedAction == i;
    final w = ((a.end.clamp(0, ctrl.scene.duration) - a.at) * pps)
        .clamp(10, double.infinity)
        .toDouble();
    return Positioned(
      key: ValueKey('action-${l.id}-$i'),
      left: a.at * pps,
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
            onDrag: (dx) => ctrl.moveAction(l.id, i, _from + dx / pps),
            onEnd: ctrl.actionsSettled,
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
                },
                onDrag: (dx) => left
                    ? ctrl.trimAction(l.id, i, at: _from + dx / pps)
                    : ctrl.trimAction(l.id, i, length: _from + dx / pps),
                onEnd: ctrl.actionsSettled,
                child: const SizedBox.expand(),
              ),
            ),
        ],
      ),
    );
  }
}

/// Play, the time and the frame.
class _Controls extends StatelessWidget {
  const _Controls({required this.ctrl});
  final EditorController ctrl;

  @override
  Widget build(BuildContext context) {
    final scene = ctrl.scene;
    final frame = (ctrl.t * scene.fps).round();
    final clip = ctrl.selectedAction == null
        ? null
        : ctrl.layer.actions.elementAtOrNull(ctrl.selectedAction!);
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
          '${secs(ctrl.t)} / ${secs(scene.duration)}',
          style: St.num.copyWith(fontSize: 13),
        ),
        const SizedBox(width: 12),
        Text(
          'frame $frame of ${scene.frames}',
          style: St.num.copyWith(color: St.fg3),
        ),
        const Spacer(),
        Text(
          clip == null
              ? 'Drag the ruler to scrub · drag a diamond to move a key · drag a block or a clip, or pull its edge'
              : '${clip.kind.label} clip · ${secs(clip.at)} to ${secs(clip.end)}',
          style: const TextStyle(color: St.fg3, fontSize: 11),
        ),
      ],
    );
  }
}

/// Seconds along the top; drag or click it to move the playhead, let go
/// and the frame shown is exact.
class _Ruler extends StatelessWidget {
  const _Ruler({required this.ctrl, required this.timeAt});
  final EditorController ctrl;
  final double Function(double dx) timeAt;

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
        child: CustomPaint(painter: _RulerPainter(ctrl.scene.duration, ctrl.t)),
      ),
    ),
  );
}

class _RulerPainter extends CustomPainter {
  _RulerPainter(this.duration, this.t);
  final double duration, t;

  @override
  void paint(Canvas canvas, Size size) {
    final pps = size.width / duration;
    final tick = Paint()..color = St.line;
    for (var s = 0.0; s <= duration + 1e-9; s += 0.1) {
      final whole = (s - s.roundToDouble()).abs() < 1e-6;
      final half = ((s * 2) - (s * 2).roundToDouble()).abs() < 1e-6;
      final x = s * pps;
      final h = whole ? 9.0 : (half ? 6.0 : 3.0);
      canvas.drawLine(
        Offset(x, size.height - h),
        Offset(x, size.height),
        tick..color = whole ? St.fg3 : St.line,
      );
      if (whole) {
        final tp = TextPainter(
          text: TextSpan(
            text: '${s.round()}s',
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
    // The playhead's head.
    final x = t * pps;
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
  bool shouldRepaint(_RulerPainter old) =>
      old.t != t || old.duration != duration;
}
