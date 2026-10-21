// The Inspector for sound (step 5's panel): the film's music, cues and
// voice-over, and the scene's, as the script holds them. Shown only:
// changing them is step 5's, and so is hearing them.
import 'package:flutter/widgets.dart';

import '../../doc/film.dart';
import '../../script/numbers.dart';
import 'controller.dart';
import 'film_panels.dart';
import 'ui.dart';

/// The sound of [ctrl]'s film and of the scene being edited, read-only.
class SoundInspector extends StatelessWidget {
  /// The sound [ctrl] shows.
  const SoundInspector({super.key, required this.ctrl});

  /// The editor.
  final EditorController ctrl;

  @override
  Widget build(BuildContext context) {
    final film = ctrl.film;
    final scene = ctrl.scene;
    return Column(
      key: const ValueKey('sound-inspector'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsInspector.title('Sound', 'shown here; heard from step 5'),
        if (film.isFilm) ...[
          const Head('Film level · the film\'s clock'),
          ..._lines(film.sound),
        ],
        Head('Scene · ${scene.name} · its own clock'),
        ..._lines(scene.sound),
      ],
    );
  }

  static List<Widget> _lines(DocSound s) {
    if (s.isEmpty) {
      return const [
        Text(
          'None. Lines like music "media/bed.m4a", cue sound tap at 1s and '
          'voice "…" at 2s are read, written and shown here.',
          style: TextStyle(color: St.fg3, fontSize: 11),
        ),
      ];
    }
    return [
      for (final m in s.music)
        _Row(
          '♪ ${m.file}',
          [
            'from ${_s(m.from)}${m.to.isFinite ? ' to ${_s(m.to)}' : ''}',
            if (m.trimIn != 0 || m.trimOut != null)
              'trim ${_s(m.trimIn)}'
                  '${m.trimOut == null ? '' : ' to ${_s(m.trimOut!)}'}',
            '${fmtNum(m.gain)}dB',
            'fades ${_s(m.fadeIn)} / ${_s(m.fadeOut)}',
            if (m.duck) 'ducks under voice' else 'no ducking',
          ].join(' · '),
        ),
      for (final c in s.cues)
        _Row(
          '• ${c.sound ?? c.file} at ${_s(c.at)}',
          [
            if (c.gain != 0) '${fmtNum(c.gain)}dB',
            if (c.auto) 'suggested from ${c.origin}' else 'placed by hand',
          ].join(' · '),
        ),
      for (final v in s.voice)
        _Row(
          '“${v.text}”',
          [
            'at ${_s(v.at)}',
            v.voice,
            if (v.take != null) 'take ${v.take}',
            if (v.gain != 0) '${fmtNum(v.gain)}dB',
            if (v.captions) 'captions' else 'no captions',
          ].join(' · '),
        ),
    ];
  }

  static String _s(double t) => '${fmtNum(t)}s';
}

class _Row extends StatelessWidget {
  const _Row(this.a, this.b);

  final String a, b;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(a, style: const TextStyle(color: St.fg, fontSize: 11.5)),
        Text(
          b,
          style: const TextStyle(
            color: St.fg3,
            fontSize: 10,
            fontFamily: St.mono,
          ),
        ),
      ],
    ),
  );
}
