// The Inspector for notes (step 7): the three ways to pin one (on a
// layer, a box round a region, a moment), the composer for a note being
// written, and the notes of the film and of the scene being edited, each
// with what it is pinned to, its status and its thread. The open note
// shows Claude at work (with Cancel), what Claude did (with Undo or Redo
// of that change), why nothing changed when it could not, a field to
// reply (which asks Claude again), and Resolve or Reopen.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../doc/film.dart';
import '../../notes/notes_controller.dart';
import '../../script/numbers.dart';
import 'controller.dart';
import 'film_panels.dart';
import 'ui.dart';

/// The notes of [ctrl]'s film and of the scene being edited.
class NotesInspector extends StatelessWidget {
  /// The notes [ctrl] holds.
  const NotesInspector({super.key, required this.ctrl});

  /// The editor.
  final EditorController ctrl;

  @override
  Widget build(BuildContext context) {
    final notes = NotesController.of(ctrl);
    return ListenableBuilder(
      listenable: notes,
      builder: (context, _) {
        final film = ctrl.film;
        final scene = ctrl.scene;
        final picked = notes.picked;
        return Column(
          key: const ValueKey('notes-inspector'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingsInspector.title(
              'Notes',
              'pin one, say what you want; Claude edits the script',
            ),
            NoteTools(notes: notes),
            if (notes.draft != null) _Composer(notes: notes),
            if (film.isFilm) ...[
              const Head('Film level'),
              ..._list(notes, -1, film.notes, picked),
            ],
            Head('Scene · ${scene.name}'),
            ..._list(notes, ctrl.sceneIndex, scene.notes, picked),
          ],
        );
      },
    );
  }

  static List<Widget> _list(
    NotesController notes,
    int scene,
    List<NotePin> list,
    NoteRef? picked,
  ) => list.isEmpty
      ? const [
          Text(
            'None yet. Pin one with the tools above.',
            style: TextStyle(color: St.fg3, fontSize: 11),
          ),
        ]
      : [
          for (var i = 0; i < list.length; i++)
            _NoteCard(
              notes: notes,
              ref: NoteRef(scene, list[i].id),
              number: noteNumber(scene, i),
              open: picked == NoteRef(scene, list[i].id),
            ),
        ];
}

/// A note's number as the canvas and the panel show it: `F1` on the film
/// level, `1` in a scene.
String noteNumber(int scene, int i) => scene < 0 ? 'F${i + 1}' : '${i + 1}';

/// What a note is pinned to, in a few words.
String anchorWords(NotePin note, {FilmDoc? film, int scene = 0}) {
  final a = note.anchor;
  String s(double t) => '${fmtNum((t * 100).round() / 100)} s';
  if (a == null) return 'the whole ${scene < 0 ? 'film' : 'scene'}';
  switch (a.kind) {
    case AnchorKind.layer:
      final l = film == null
          ? null
          : (scene < 0
                ? film.layer(a.layer!)
                : film.scenes[scene].layer(a.layer!));
      return '${l?.name ?? a.layer}${a.at == null ? '' : ' at ${s(a.at!)}'}';
    case AnchorKind.region:
      final b = a.box!;
      return 'a box ${b[2].round()}×${b[3].round()} at ${s(a.at!)}';
    case AnchorKind.moment:
      return 'the moment ${s(a.at!)}';
  }
}

/// The three ways to pin a note: on a layer, a box, a moment.
class NoteTools extends StatelessWidget {
  /// The tools for [notes].
  const NoteTools({super.key, required this.notes, this.compact = false});

  /// The notes.
  final NotesController notes;

  /// Without the hint under them.
  final bool compact;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: notes,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final t in const [NoteTool.pin, NoteTool.box, NoteTool.moment])
              Chip(
                t.label,
                key: ValueKey('note-tool-${t.name}'),
                on: notes.tool == t,
                onTap: () => notes.setTool(t),
              ),
          ],
        ),
        if (!compact && notes.tool != NoteTool.none)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '${notes.tool.hint} · Esc to stop',
              style: const TextStyle(color: St.butter, fontSize: 11),
            ),
          ),
      ],
    ),
  );
}

class _Composer extends StatefulWidget {
  const _Composer({required this.notes});
  final NotesController notes;

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _send({bool ask = true}) => widget.notes.submit(_text.text, ask: ask);

  @override
  Widget build(BuildContext context) {
    final notes = widget.notes;
    final d = notes.draft!;
    final probe = NotePin(id: '', text: '', anchor: d.anchor);
    return Container(
      key: const ValueKey('note-draft'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: St.raise,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: St.butter),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'New note on ${anchorWords(probe, film: notes.ctrl.film, scene: d.scene)}'
            '${d.scene < 0 ? ' · film level' : ''}',
            style: const TextStyle(color: St.fg2, fontSize: 11),
          ),
          const SizedBox(height: 6),
          _Field(
            key: const ValueKey('note-composer'),
            controller: _text,
            focus: _focus,
            hint: 'What should change? “Make this card Butter, not black”',
            onSubmitted: (_) => _send(),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Btn(
                'Ask Claude',
                key: const ValueKey('note-ask'),
                primary: true,
                onTap: _send,
              ),
              const SizedBox(width: 6),
              Btn(
                'Just note it',
                key: const ValueKey('note-keep'),
                onTap: () => _send(ask: false),
              ),
              const Spacer(),
              Btn(
                'Cancel',
                key: const ValueKey('note-cancel'),
                onTap: notes.cancelDraft,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A text field in the notes' style: Return sends it.
class _Field extends StatelessWidget {
  const _Field({
    super.key,
    required this.controller,
    required this.focus,
    required this.hint,
    required this.onSubmitted,
  });
  final TextEditingController controller;
  final FocusNode focus;
  final String hint;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
    decoration: BoxDecoration(
      color: St.panel,
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: St.line),
    ),
    child: Stack(
      children: [
        ListenableBuilder(
          listenable: controller,
          builder: (context, _) => controller.text.isEmpty
              ? Text(hint, style: const TextStyle(color: St.fg3, fontSize: 12))
              : const SizedBox.shrink(),
        ),
        EditableText(
          controller: controller,
          focusNode: focus,
          style: St.body,
          cursorColor: St.accent,
          backgroundCursorColor: St.fg3,
          selectionColor: St.accent.withValues(alpha: 0.35),
          maxLines: 4,
          minLines: 1,
          textInputAction: TextInputAction.done,
          onSubmitted: onSubmitted,
          onTapOutside: (_) => focus.unfocus(),
        ),
      ],
    ),
  );
}

class _NoteCard extends StatefulWidget {
  const _NoteCard({
    required this.notes,
    required this.ref,
    required this.number,
    required this.open,
  });
  final NotesController notes;
  final NoteRef ref;
  final String number;
  final bool open;

  @override
  State<_NoteCard> createState() => _NoteCardState();
}

class _NoteCardState extends State<_NoteCard> {
  final _reply = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _reply.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notes = widget.notes;
    final ref = widget.ref;
    final n = notes.note(ref);
    if (n == null) return const SizedBox.shrink();
    final job = notes.jobs[ref];
    final error = notes.errors[ref];
    final open = n.status == NoteStatus.open;
    final key = '${ref.scene}-${n.id}';
    return Container(
      key: ValueKey('note-card-$key'),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: St.raise.withValues(alpha: widget.open ? 1 : 0.6),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: widget.open ? St.accent : (open ? St.butter : St.line),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Tap(
            key: ValueKey('note-open-$key'),
            onTap: () => notes.pick(ref),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  NoteBadge(widget.number, open: open, busy: job != null),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          n.text,
                          style: const TextStyle(color: St.fg, fontSize: 12),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (n.author.isNotEmpty) n.author,
                            'on ${anchorWords(n, film: notes.ctrl.film, scene: ref.scene)}',
                            if (!open) 'resolved',
                          ].join(' · '),
                          style: const TextStyle(color: St.fg3, fontSize: 10.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (widget.open) ..._thread(notes, ref, n, job, error, key),
        ],
      ),
    );
  }

  List<Widget> _thread(
    NotesController notes,
    NoteRef ref,
    NotePin n,
    NoteJob? job,
    String? error,
    String key,
  ) => [
    for (final r in n.replies)
      Padding(
        padding: const EdgeInsets.fromLTRB(36, 0, 8, 8),
        child: _Reply(notes: notes, reply: r),
      ),
    if (job != null)
      Padding(
        key: ValueKey('note-working-$key'),
        padding: const EdgeInsets.fromLTRB(36, 0, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Claude is reading the scene and the note … '
                '${job.seconds.floor()} s',
                style: const TextStyle(color: St.butter, fontSize: 11.5),
              ),
            ),
            Chip(
              'Cancel',
              key: ValueKey('note-stop-$key'),
              onTap: () => notes.cancel(ref),
            ),
          ],
        ),
      ),
    if (error != null)
      Padding(
        key: ValueKey('note-error-$key'),
        padding: const EdgeInsets.fromLTRB(36, 0, 8, 8),
        child: Text(
          error,
          style: const TextStyle(color: St.bad, fontSize: 11.5),
        ),
      ),
    Padding(
      padding: const EdgeInsets.fromLTRB(36, 0, 8, 8),
      child: _Field(
        key: ValueKey('note-reply-$key'),
        controller: _reply,
        focus: _focus,
        hint: 'Reply; Claude reads the thread and tries again',
        onSubmitted: (t) {
          notes.reply(ref, t);
          _reply.clear();
        },
      ),
    ),
    Padding(
      padding: const EdgeInsets.fromLTRB(36, 0, 8, 8),
      child: Row(
        children: [
          Chip(
            'Ask Claude again',
            key: ValueKey('note-again-$key'),
            enabled: job == null,
            onTap: () => notes.ask(ref),
          ),
          const SizedBox(width: 6),
          Chip(
            n.status == NoteStatus.open ? 'Resolve' : 'Reopen',
            key: ValueKey('note-resolve-$key'),
            onTap: () => notes.setResolved(ref, n.status == NoteStatus.open),
          ),
        ],
      ),
    ),
  ];
}

/// One reply: who and what, and for a change Claude made, where it stands
/// (in the scene, undone) with Undo or Redo.
class _Reply extends StatelessWidget {
  const _Reply({required this.notes, required this.reply});
  final NotesController notes;
  final NoteReply reply;

  @override
  Widget build(BuildContext context) {
    final change = reply.change;
    final state = change == null ? null : notes.changeState(change);
    final claude = reply.author == NotesController.claude;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '${reply.author.isEmpty ? 'someone' : reply.author}  ',
                style: TextStyle(
                  color: claude ? St.accent : St.fg2,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              TextSpan(
                text: reply.text,
                style: const TextStyle(color: St.fg, fontSize: 11.5),
              ),
            ],
          ),
        ),
        if (change != null && state != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                Text(
                  switch (state) {
                    ChangeState.applied => 'In the scene',
                    ChangeState.undone => 'Undone',
                    ChangeState.kept => 'Kept',
                  },
                  key: ValueKey('note-change-state-$change'),
                  style: TextStyle(
                    color: state == ChangeState.undone ? St.fg3 : St.ok,
                    fontSize: 10.5,
                    fontFamily: St.mono,
                  ),
                ),
                const SizedBox(width: 8),
                if (state == ChangeState.applied)
                  Chip(
                    'Undo',
                    key: ValueKey('note-undo-$change'),
                    enabled: notes.ctrl.undoChange == change,
                    onTap: () => notes.undoChange(change),
                  ),
                if (state == ChangeState.undone)
                  Chip(
                    'Redo',
                    key: ValueKey('note-redo-$change'),
                    enabled: notes.ctrl.redoChange == change,
                    onTap: () => notes.redoChange(change),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A note's round badge: its number, butter while open, grey once
/// resolved, ringed in orange while Claude works on it.
class NoteBadge extends StatelessWidget {
  /// A badge reading [number].
  const NoteBadge(
    this.number, {
    super.key,
    this.open = true,
    this.busy = false,
    this.size = 20,
  });

  /// Its number.
  final String number;

  /// Whether the note is open.
  final bool open;

  /// Whether Claude is working on it.
  final bool busy;

  /// Across.
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: open ? St.butter : St.fg3,
      shape: BoxShape.circle,
      border: Border.all(
        color: busy ? St.accent : const Color(0xFF111111),
        width: busy ? 2.5 : 1.2,
      ),
    ),
    child: Text(
      number,
      style: TextStyle(
        color: const Color(0xFF111111),
        fontSize: size * 0.5,
        fontWeight: FontWeight.w800,
        height: 1,
      ),
    ),
  );
}
