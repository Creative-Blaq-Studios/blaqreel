import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/widgets.dart';

import '../layer.dart';
import 'diagram.dart';
import 'diagram_collapse.dart';
import 'diagram_compare.dart';
import 'diagram_flow.dart';
import 'diagram_total.dart';

export 'diagram_collapse.dart';
export 'diagram_compare.dart';
export 'diagram_flow.dart';
export 'diagram_total.dart';

/// The diagram a plan's `diagram` action [a] draws (see `diagramPlan`).
///
/// [local] turns the plan's seconds into the scene's clock; [layerOf]
/// gives the layer that holds a screen at a moment (seconds on the plan's
/// clock); [pick] reads a part as specs name it. [room] is where it goes,
/// [style] how it looks, [phoneScale] how large a copy is on the phone.
FrameDiagram diagramFromPlan(
  Map<String, Object?> a, {
  required Duration Function(double t) local,
  required int Function(String screen, double t) layerOf,
  required Pick Function(Map<String, Object?> part) pick,
  required DiagramRoom room,
  required DiagramStyle style,
  required double phoneScale,
}) {
  double n(Object? x) => (x! as num).toDouble();
  final t = n(a['t']);
  final parts = <DiagramPart>[];
  DiagramSource source(Object? j) {
    final item = DiagramItem.fromPlan((j! as Map).cast());
    final screen = item.screen;
    if (item.kind == 'chip' || screen == null) return DiagramSource(item);
    parts.add(
      DiagramPart(
        layerOf(screen, t),
        pick: item.kind == 'screen' ? null : pick(item.part!),
        every: item.every,
      ),
    );
    return DiagramSource(item, parts.length - 1);
  }

  List<DiagramSource> sources(Object? list) => [
    for (final j in (list as List? ?? const [])) source(j),
  ];
  final labels = [for (final l in (a['labels'] as List? ?? const [])) '$l'];
  final at = local(t);
  final leave = local(n(a['e']));
  final nodes = (a['nodes'] as List? ?? const []);
  final rows = (a['rows'] as List? ?? const []);
  final count = (a['count'] as Map?)?.cast<String, Object?>() ?? const {};
  final made = switch ('${a['form']}') {
    'collapse' => CollapseDiagram(
      parts: parts,
      from: sources(a['from']),
      to: sources(a['to']),
      at: at,
      merge: local(n(a['merge'])),
      leave: leave,
      label: labels.isEmpty ? null : labels.first,
      room: room,
      style: style,
      phoneScale: phoneScale,
    ),
    'flow' => FlowDiagram(
      parts: parts,
      nodes: sources(nodes),
      lights: [for (final j in nodes) local(n((j as Map)['t'] ?? t))],
      at: at,
      leave: leave,
      direction: '${a['direction'] ?? 'auto'}',
      room: room,
      style: style,
      phoneScale: phoneScale,
    ),
    'total' => TotalDiagram(
      parts: parts,
      rows: sources(rows),
      arrivals: [for (final j in rows) local(n((j as Map)['t'] ?? t))],
      count: local(n(count['s'] ?? t + 1)),
      counted: local(n(count['e'] ?? t + 2)),
      at: at,
      leave: leave,
      label: labels.isEmpty ? 'Total' : labels.first,
      to: (a['to'] as num?)?.toDouble(),
      prefix: a['prefix'] as String?,
      suffix: '${a['suffix'] ?? ''}',
      decimals: (a['decimals'] as num?)?.toInt(),
      group: '${a['group'] ?? ','}',
      point: '${a['point'] ?? '.'}',
      room: room,
      style: style,
      phoneScale: phoneScale,
    ),
    _ => CompareDiagram(
      parts: parts,
      before: source(a['before']),
      after: source(a['after']),
      labels: labels.length == 2 ? labels : const ['Before', 'After'],
      at: at,
      swap: local(n(a['swap'] ?? t + compareAfter)),
      leave: leave,
      mode: '${a['style'] ?? 'side'}',
      room: room,
      style: style,
      phoneScale: phoneScale,
    ),
  };
  return room.panel ? PanelDiagram(made, room: room, style: style) : made;
}

/// [inner] on a frosted panel: the ground behind its room blurred and
/// tinted with the look's card colour, so it reads over a look's props or
/// over a screen that fills the frame.
class PanelDiagram extends FrameDiagram {
  /// The diagram on the panel.
  final FrameDiagram inner;

  /// Where it is.
  final DiagramRoom room;

  /// Its colours.
  final DiagramStyle style;

  /// A diagram on a panel.
  const PanelDiagram(this.inner, {required this.room, required this.style});

  @override
  List<DiagramPart> get parts => inner.parts;

  @override
  Duration get at => inner.at;

  @override
  Duration get until => inner.until;

  @override
  Widget build(Duration t, Size stage, List<List<DiagramCopy>> copies) {
    final shown = diagramShown(t, at, until);
    final pad = stage.shortestSide * 0.022;
    final box = room.area.inflate(pad);
    final radius = math.min(box.shortestSide * 0.12, 18.0);
    return Stack(
      children: [
        if (shown > 0)
          Positioned.fromRect(
            rect: box,
            child: ClipRSuperellipse(
              borderRadius: BorderRadius.circular(radius),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 9 * shown, sigmaY: 9 * shown),
                child: DiagramPaint((canvas, size) {
                  final r = RSuperellipse.fromRectAndRadius(
                    Offset.zero & size,
                    Radius.circular(radius),
                  );
                  canvas.drawRSuperellipse(
                    r,
                    Paint()..color = style.card.withValues(alpha: 0.62 * shown),
                  );
                  canvas.drawRSuperellipse(
                    r.deflate(0.5),
                    Paint()
                      ..style = PaintingStyle.stroke
                      ..strokeWidth = 1
                      ..color = style.cardInk.withValues(alpha: 0.12 * shown),
                  );
                }, stamp: shown),
              ),
            ),
          ),
        Positioned.fill(child: inner.build(t, stage, copies)),
      ],
    );
  }
}

/// How far the phone has made room for the diagrams at [t] (seconds), 0 to
/// 1, with the room it makes: easing in from just before each diagram's
/// start over half a second, and out over half a second once it has mostly
/// gone (0.2 s into its leaving).
/// [rooms] are `(start, leave, room)`.
(double, DiagramRoom?) roomAt(
  double t,
  List<(double, double, DiagramRoom)> rooms,
) {
  var best = 0.0;
  DiagramRoom? room;
  for (final (s, e, r) in rooms) {
    final inn = Curves.easeInOutCubic.transform(
      ((t - (s - 0.1)) / 0.55).clamp(0.0, 1.0),
    );
    final out = Curves.easeInOutCubic.transform(
      ((t - e - 0.2) / 0.5).clamp(0.0, 1.0),
    );
    final p = inn * (1 - out);
    if (p > best) {
      best = p;
      room = r;
    }
  }
  return (best, room);
}

/// Whether a moment [t] (seconds) is while a diagram shows, or about to,
/// in [windows] (`(start, leave)`): the camera does not close in on the
/// phone then, which has made room.
bool inDiagram(double t, List<(double, double)> windows) =>
    windows.any((w) => t >= w.$1 - 0.2 && t <= w.$2 + 0.5);
