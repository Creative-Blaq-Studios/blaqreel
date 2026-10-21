// The Inspector for the export (step 6's panel): the shapes the film is
// made in, the nudges to each scene's framing, what comes out, the quality
// and the rate, as the script holds them. Shown only: changing them and
// making them is step 6's.
import 'package:flutter/widgets.dart';

import '../../doc/film.dart';
import '../../script/numbers.dart';
import 'controller.dart';
import 'film_panels.dart';
import 'ui.dart';

/// The export of [ctrl]'s film, read-only.
class ExportInspector extends StatelessWidget {
  /// The export [ctrl] shows.
  const ExportInspector({super.key, required this.ctrl});

  /// The editor.
  final EditorController ctrl;

  @override
  Widget build(BuildContext context) {
    final film = ctrl.film;
    final e = film.export;
    return Column(
      key: const ValueKey('export-inspector'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsInspector.title('Export', 'shown here; made from step 6'),
        const Head('Quality'),
        _Line(
          '${e.quality.word} · '
          '${e.fps == null ? 'the film\'s ${film.fps} fps' : '${e.fps} fps'}',
        ),
        const Head('Shapes'),
        if (e.formats.isEmpty)
          _Line('The film\'s own frame, ${film.width}×${film.height}'),
        for (final f in e.formats) ...[
          _Line(
            '${f.aspect.word} · ${f.pixels.$1}×${f.pixels.$2} · '
            '${f.aspect.about}',
          ),
          for (final n in f.nudges)
            _Line(
              '    ${n.scene}: x ${fmtNum(n.x)} y ${fmtNum(n.y)} '
              'scale ${fmtPercent(n.scale)}%',
              dim: true,
            ),
        ],
        const Head('Outputs'),
        if (e.outputs.isEmpty) const _Line('The film, as an MP4'),
        for (final o in e.outputs)
          _Line(switch (o.kind) {
            OutputKind.film => 'The film, as an MP4',
            OutputKind.clips =>
              'A clip per scene, ${fmtNum(o.handles)}s handles either side',
            OutputKind.alpha => 'See-through: ${o.codec.about}',
            OutputKind.layers =>
              'Layers apart (${o.layers.map((l) => l.word).join(', ')}), '
                  '${o.codec.word}',
          }),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.text, {this.dim = false});

  final String text;
  final bool dim;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(
      text,
      style: TextStyle(color: dim ? St.fg3 : St.fg2, fontSize: 11.5),
    ),
  );
}
