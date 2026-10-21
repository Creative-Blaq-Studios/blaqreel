// The Layers panel: the camera, the words over the frame, the phone and,
// under it, the parts detached from its screen. Click to select; the eye
// shows or hides a layer (in the preview and the render).
import 'package:flutter/widgets.dart';

import '../../doc/layers.dart';
import 'controller.dart';
import 'ui.dart';

/// The Layers panel.
class LayersPanel extends StatelessWidget {
  /// The panel for [ctrl]'s scene.
  const LayersPanel({super.key, required this.ctrl});

  /// The editor.
  final EditorController ctrl;

  @override
  Widget build(BuildContext context) {
    final scene = ctrl.scene;
    return Panel(
      title: 'Layers',
      trailing: Tap(
        key: const ValueKey('add-text'),
        onTap: ctrl.addText,
        child: const Text(
          '+ Text',
          style: TextStyle(color: St.accent, fontSize: 11, fontFamily: St.mono),
        ),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final l in scene.layers)
              _LayerRow(
                key: ValueKey('layer-${l.id}'),
                layer: l,
                selected: ctrl.selected == l.id,
                indent: l is PartLayer,
                subtitle: switch (l) {
                  final PartLayer p =>
                    '${p.partKind?.label ?? 'part'} · leaves ${p.leaves.label}',
                  final PhoneLayer p => 'screen ${p.screen}',
                  TextLayer() => 'words',
                  CameraLayer() => 'orbit',
                  _ => '',
                },
                onTap: () => ctrl.select(l.id),
                onEye: () => ctrl.toggleVisible(l.id),
              ),
          ],
        ),
      ),
    );
  }
}

class _LayerRow extends StatelessWidget {
  const _LayerRow({
    super.key,
    required this.layer,
    required this.selected,
    required this.indent,
    required this.subtitle,
    required this.onTap,
    required this.onEye,
  });

  final DocLayer layer;
  final bool selected, indent;
  final String subtitle;
  final VoidCallback onTap, onEye;

  @override
  Widget build(BuildContext context) {
    final icon = switch (layer.kind) {
      LayerKind.camera => '◉',
      LayerKind.text => 'T',
      LayerKind.phone => '▯',
      LayerKind.part => '◧',
    };
    final live = layer.kind == LayerKind.phone || layer.kind == LayerKind.part;
    final dim = !layer.visible;
    return Padding(
      padding: EdgeInsets.only(left: indent ? 16 : 0, bottom: 3),
      child: Tap(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
          decoration: BoxDecoration(
            color: selected
                ? St.accent.withValues(alpha: 0.14)
                : St.raise.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? St.accent : const Color(0x00000000),
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 18,
                child: Text(
                  icon,
                  style: TextStyle(
                    color: selected ? St.accent : St.fg2,
                    fontSize: 12,
                    fontFamily: St.mono,
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      layer.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: St.body.copyWith(color: dim ? St.fg3 : St.fg),
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: St.fg3,
                          fontSize: 10,
                          height: 1.3,
                        ),
                      ),
                  ],
                ),
              ),
              if (live)
                const Padding(
                  padding: EdgeInsets.only(left: 4),
                  child: LiveBadge(),
                ),
              if (layer.kind != LayerKind.camera)
                Tap(
                  key: ValueKey('eye-${layer.id}'),
                  onTap: onEye,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: CustomPaint(
                      size: const Size(16, 12),
                      painter: _Eye(!dim),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// An eye, open (shown) or struck through (hidden).
class _Eye extends CustomPainter {
  _Eye(this.open);
  final bool open;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = open ? St.fg2 : St.fg3
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    final c = size.center(Offset.zero);
    final eye = Path()
      ..moveTo(1, c.dy)
      ..quadraticBezierTo(c.dx, -2, size.width - 1, c.dy)
      ..quadraticBezierTo(c.dx, size.height + 2, 1, c.dy);
    canvas.drawPath(eye, p);
    if (open) {
      canvas.drawCircle(c, 2.2, p..style = PaintingStyle.fill);
    } else {
      canvas.drawLine(const Offset(2, 11), Offset(size.width - 2, 1), p);
    }
  }

  @override
  bool shouldRepaint(_Eye old) => old.open != open;
}
