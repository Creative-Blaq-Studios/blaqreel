// The Inspector for notes (step 7's panel): the notes pinned to the film
// and to the scene being edited, with what each is pinned to, its status,
// the change it made and its thread, as the script holds them. Shown only:
// writing, answering and acting on them is step 7's.
import 'package:flutter/widgets.dart';

import '../../doc/film.dart';
import '../../script/numbers.dart';
import 'controller.dart';
import 'film_panels.dart';
import 'ui.dart';

/// The notes of [ctrl]'s film and of the scene being edited, read-only.
class NotesInspector extends StatelessWidget {
  /// The notes [ctrl] shows.
  const NotesInspector({super.key, required this.ctrl});

  /// The editor.
  final EditorController ctrl;

  @override
  Widget build(BuildContext context) {
    final film = ctrl.film;
    final scene = ctrl.scene;
    return Column(
      key: const ValueKey('notes-inspector'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsInspector.title('Notes', 'shown here; acted on from step 7'),
        if (film.isFilm) ...[const Head('Film level'), ..._notes(film.notes)],
        Head('Scene · ${scene.name}'),
        ..._notes(scene.notes),
      ],
    );
  }

  static List<Widget> _notes(List<NotePin> notes) => notes.isEmpty
      ? const [
          Text(
            'None. A line like note "…" by dan, with on part-0 at 2s under '
            'it, is read, written and shown here.',
            style: TextStyle(color: St.fg3, fontSize: 11),
          ),
        ]
      : [for (final n in notes) _Note(n)];
}

class _Note extends StatelessWidget {
  const _Note(this.note);

  final NotePin note;

  @override
  Widget build(BuildContext context) {
    final a = note.anchor;
    String s(double t) => '${fmtNum(t)}s';
    final pinned = a == null
        ? 'the whole'
        : switch (a.kind) {
            AnchorKind.layer =>
              '${a.layer}${a.at == null ? '' : ' at ${s(a.at!)}'}',
            AnchorKind.region =>
              'box ${a.box!.map(fmtNum).join(' ')} at ${s(a.at!)}',
            AnchorKind.moment => s(a.at!),
          };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: St.raise.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: note.status == NoteStatus.open ? St.butter : St.line,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${note.author.isEmpty ? '' : '${note.author}: '}${note.text}',
            style: const TextStyle(color: St.fg, fontSize: 11.5),
          ),
          Text(
            [
              note.id,
              'on $pinned',
              note.status.word,
              if (note.change != null) 'change ${note.change}',
            ].join(' · '),
            style: const TextStyle(
              color: St.fg3,
              fontSize: 10,
              fontFamily: St.mono,
            ),
          ),
          for (final r in note.replies)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 10),
              child: Text(
                '${r.author.isEmpty ? '' : '${r.author}: '}${r.text}'
                '${r.change == null ? '' : ' (change ${r.change})'}',
                style: const TextStyle(color: St.fg2, fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }
}
