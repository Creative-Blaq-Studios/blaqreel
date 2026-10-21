// The Layers panel: the camera, the words over the frame, the phone and,
// under it, the parts detached from its screen. Click to select; the eye
// shows or hides a layer (in the preview and the render).
import 'package:flutter/widgets.dart';

import '../../doc/film.dart';
import '../../doc/layers.dart';
import '../../spec.dart';
import 'controller.dart';
import 'film_panels.dart';
import 'ui.dart';

/// The Layers panel: the film level (its titles, ground and music, on the
/// film's clock) above the scene being edited (its ground, camera, words,
/// and each phone with its parts).
class LayersPanel extends StatefulWidget {
  /// The panel for [ctrl]'s film, adding phones from [kit]'s screens.
  const LayersPanel({super.key, required this.ctrl, this.kit});

  /// The editor.
  final EditorController ctrl;

  /// The app's screens, for a new phone.
  final ReelKit? kit;

  @override
  State<LayersPanel> createState() => _LayersPanelState();
}

class _LayersPanelState extends State<LayersPanel> {
  EditorController get ctrl => widget.ctrl;
  bool _phone = false;

  Widget _add(String label, String key, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(left: 8),
    child: Tap(
      key: ValueKey(key),
      onTap: onTap,
      child: Text(
        label,
        style: const TextStyle(
          color: St.accent,
          fontSize: 11,
          fontFamily: St.mono,
        ),
      ),
    ),
  );

  static Widget _group(String a, String b) => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 4),
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(text: a.toUpperCase(), style: St.head),
          TextSpan(
            text: '  $b',
            style: const TextStyle(color: St.fg3, fontSize: 9.5),
          ),
        ],
      ),
    ),
  );

  /// The rows for what is shown but not yet edited (steps 5–7): the sound
  /// and the notes (the film's and this scene's), and the export.
  List<Widget> _shown(FilmDoc film) {
    final scene = ctrl.scene;
    final sounds = film.sounds
        .where((p) => p.scene < 0 || p.scene == ctrl.sceneIndex)
        .length;
    final notes = film.notes.length + scene.notes.length;
    final open = [
      ...film.notes,
      ...scene.notes,
    ].where((n) => n.status == NoteStatus.open).length;
    final e = film.export;
    return [
      _setting(
        'sound',
        '♪',
        'Sound',
        sounds == 0
            ? 'music, cues, voice · step 5'
            : '$sounds clip${sounds == 1 ? '' : 's'} · heard from step 5',
      ),
      _setting(
        'export',
        '⇪',
        'Export',
        e.isEmpty
            ? 'the film, ${film.width}×${film.height} · step 6'
            : '${e.formats.isEmpty ? 'own frame' : e.formats.map((f) => f.aspect.word).join(' ')}'
                  ' · ${e.outputs.isEmpty ? 'film' : e.outputs.map((o) => o.kind.word).join(', ')}',
      ),
      _setting(
        'notes',
        '✎',
        'Notes',
        notes == 0
            ? 'none pinned · Claude answers them'
            : '$notes pinned · $open open',
      ),
    ];
  }

  Widget _setting(
    String id,
    String icon,
    String name,
    String subtitle, {
    Widget? lead,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 3),
    child: Tap(
      key: ValueKey('layer-$id'),
      onTap: () => ctrl.select(id),
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
        decoration: BoxDecoration(
          color: ctrl.selected == id
              ? St.accent.withValues(alpha: 0.14)
              : St.raise.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: ctrl.selected == id ? St.accent : const Color(0x00000000),
          ),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 18,
              child:
                  lead ??
                  Text(
                    icon,
                    style: const TextStyle(
                      color: St.fg2,
                      fontSize: 12,
                      fontFamily: St.mono,
                    ),
                  ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: St.body),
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
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final scene = ctrl.scene;
    final film = ctrl.film;
    final ground = film.grounds.isEmpty ? null : film.grounds.last.look;
    return Panel(
      title: 'Layers',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _add('+ Title', 'add-title', ctrl.addTitle),
          _add('+ Text', 'add-text', ctrl.addText),
          if (widget.kit != null)
            _add(
              '+ Phone',
              'add-phone',
              () => setState(() => _phone = !_phone),
            ),
        ],
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_phone && widget.kit != null) ...[
              const Text(
                'A phone in front, showing',
                style: TextStyle(color: St.fg3, fontSize: 10.5),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final k in widget.kit!.screens.keys)
                    Chip(
                      k,
                      key: ValueKey('new-phone-$k'),
                      onTap: () {
                        setState(() => _phone = false);
                        ctrl.addPhone(k);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            if (film.isFilm) ...[
              _group('Film level', 'the film\'s clock'),
              for (final l in film.titles)
                _LayerRow(
                  key: ValueKey('layer-${l.id}'),
                  layer: l,
                  selected: ctrl.selected == l.id,
                  indent: false,
                  subtitle:
                      'title · ${l.from.toStringAsFixed(1)}–'
                      '${(l.to.isFinite ? l.to : film.duration).toStringAsFixed(1)} s',
                  onTap: () => ctrl.select(l.id),
                  onEye: () => ctrl.toggleVisible(l.id),
                ),
              _setting(
                'film-ground',
                '▦',
                'Film ground',
                ground?.words ?? 'standard',
                lead: GroundSwatch(ground, size: 13),
              ),
              ..._shown(film),
              const SizedBox(height: 6),
              _group('Scene · ${scene.name}', 'its own clock'),
            ],
            _setting(
              'ground',
              '▦',
              'Ground',
              scene.ground?.words ?? (film.isFilm ? 'the film\'s' : 'standard'),
              lead: GroundSwatch(scene.ground, size: 13),
            ),
            // A lone scene has no film level: its sound, export and notes
            // sit with it.
            if (!film.isFilm) ..._shown(film),
            for (final l in scene.layers)
              _LayerRow(
                key: ValueKey('layer-${l.id}'),
                layer: l,
                selected: ctrl.selected == l.id,
                indent: l is PartLayer,
                subtitle: switch (l) {
                  final PartLayer p =>
                    '${p.partKind?.label ?? 'part'} · leaves ${p.leaves.label}'
                        '${p.morph == null ? '' : ' · ⇄ ${p.morph}'}',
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
