// Step 7: notes, and Claude acting on them. Claude is played here by a
// stand-in executable that prints a canned CLI answer, so the tests need no
// network; the real CLI is exercised by the scripted run in the editor
// (`BLAQ_REEL_NOTES_TOUR`).
import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/src/doc/evaluate.dart';
import 'package:blaq_reel/src/doc/film.dart';
import 'package:blaq_reel/src/doc/prop.dart';
import 'package:blaq_reel/src/editor/studio/controller.dart';
import 'package:blaq_reel/src/notes/claude_prompt.dart';
import 'package:blaq_reel/src/notes/claude_runner.dart';
import 'package:blaq_reel/src/notes/notes_controller.dart';
import 'package:blaq_reel/src/notes/script_edits.dart';
import 'package:blaq_reel/src/script/schema.dart';
import 'package:blaq_reel/src/editor/studio/film_panels.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _film = '''film "t"
  size 1080×1920
  fps 30

  scene "a" 4s
    phone home
      part Card
        kind card
        lift at 1s
        at 1s move 0 0 0
        at 2s move 0 -40 100

  crossfade for 0.5s

  scene "b" 3s
    phone goals
''';

const _tintEdit = {
  'find': '        lift at 1s\n',
  'replace': '        lift at 1s\n        at 1s tint #FFD97A 80%\n',
};

/// A stand-in for the `claude` CLI that answers [answer] (the answer's
/// JSON, as `structured_output`), or prints [raw] and exits with [code].
String _fakeClaude(
  Directory dir, {
  Map<String, Object?>? answer,
  String? raw,
  int code = 0,
  int sleep = 0,
}) {
  final out = File('${dir.path}/answer.json')
    ..writeAsStringSync(
      raw ??
          jsonEncode({
            'type': 'result',
            'subtype': 'success',
            'is_error': false,
            'result': jsonEncode(answer),
            'structured_output': answer,
            'total_cost_usd': 0.01,
            'modelUsage': {'claude-test': <String, Object?>{}},
          }),
    );
  final args = File('${dir.path}/args.txt');
  final prompt = File('${dir.path}/prompt.txt');
  final f = File('${dir.path}/claude')
    ..writeAsStringSync('''#!/bin/sh
printf '%s\\n' "\$@" > "${args.path}"
cat > "${prompt.path}"
${sleep > 0 ? 'sleep $sleep' : ''}
cat "${out.path}"
exit $code
''');
  Process.runSync('chmod', ['+x', f.path]);
  return f.path;
}

({EditorController ctrl, NotesController notes}) _editor(
  Directory dir,
  String? claude,
) {
  final path = '${dir.path}/t.reel';
  File(path).writeAsStringSync(_film);
  final ctrl = EditorController(path: path, film: FilmDoc.load(path));
  final notes = NotesController(
    ctrl,
    setup: () => claude == null ? null : ClaudeSetup(executable: claude),
    author: 'dan',
  );
  NotesController.attach(ctrl, notes);
  return (ctrl: ctrl, notes: notes);
}

Future<void> _settled(NotesController notes) async {
  for (var i = 0; i < 400 && notes.jobs.isNotEmpty; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  // The answer is handled a microtask or two after the job ends.
  await Future<void>.delayed(const Duration(milliseconds: 20));
}

int _tintOf(EditorController ctrl) =>
    valueAt(ctrl.film.scenes[0].parts.first, Prop.tint, 1.5).toInt();

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('notes_test_'));
  tearDown(() => dir.deleteSync(recursive: true));

  group('script edits', () {
    test('Given a unique find, when applied, then only it changes', () {
      final r = applyEdits('a\nb\nc\n', const [ScriptEdit('b\n', 'B\nb2\n')]);
      expect(r.error, isNull);
      expect(r.text, 'a\nB\nb2\nc\n');
      expect(changedLines('a\nb\nc\n', r.text!), {1, 2});
    });

    test('Given a find that is missing or twice there, then it is refused', () {
      expect(
        applyEdits('a\nb\n', const [ScriptEdit('x', 'y')]).error,
        contains('lacks'),
      );
      expect(
        applyEdits('a\na\n', const [ScriptEdit('a', 'y')]).error,
        contains('more than one'),
      );
      // One bad edit refuses them all.
      expect(
        applyEdits('a\nb\n', const [
          ScriptEdit('a', 'A'),
          ScriptEdit('zz', 'y'),
        ]).text,
        isNull,
      );
    });

    test('Given a script with notes, then Claude is shown it without them', () {
      const s =
          'film "t"\n  note "x" by dan\n    at 1s\n    reply "y"\n'
          '  scene "a" 1s\n    note "z"\n      at 0s\n    phone home\n';
      expect(
        withoutNoteBlocks(s),
        'film "t"\n  scene "a" 1s\n    phone home\n',
      );
    });
  });

  group('the prompt', () {
    test('Given a note, then the prompt holds it, its anchor, the script and '
        'the grammar from the schema, and no note lines', () {
      const brief = NoteBrief(
        text: 'Make this card Butter',
        author: 'dan',
        anchor: 'the layer “Card” (id part-0)',
        context: ['Its values then: none.'],
        focus: ['      part Card'],
      );
      final p = buildPrompt(brief, _film, colours: 'Butter #FFD97A');
      expect(p, contains('dan wrote: "Make this card Butter"'));
      expect(p, contains('pinned to the layer “Card” (id part-0)'));
      expect(p, contains(_film));
      expect(p, contains('Butter #FFD97A'));
      for (final b in ReelSchema.blocks.values) {
        if (b.id == 'note' || b.id == 'root') continue;
        expect(p, contains('## Under `${b.id}`'), reason: b.id);
      }
      expect(p, isNot(contains('`note "text"')));
      // The answer's shape names its three fields.
      expect((answerSchema['required']! as List), [
        'changed',
        'summary',
        'edits',
      ]);
    });

    test('The CLI is run with no tools, no customisations and no session', () {
      const s = ClaudeSetup(executable: 'claude', model: 'sonnet');
      final a = s.args;
      expect(a.first, '-p');
      expect(a, containsAll(['--safe-mode', '--no-session-persistence']));
      expect(a[a.indexOf('--tools') + 1], '');
      expect(a[a.indexOf('--output-format') + 1], 'json');
      expect(a[a.indexOf('--model') + 1], 'sonnet');
      expect(jsonDecode(a[a.indexOf('--json-schema') + 1]), answerSchema);
    });

    test('Given BLAQ_REEL_CLAUDE naming no file, then there is no setup', () {
      expect(
        ClaudeSetup.fromEnvironment({'BLAQ_REEL_CLAUDE': '/no/such/claude'}),
        isNull,
      );
    });
  });

  group('the CLI call', () {
    test('Given an answer, then it is read from structured_output', () async {
      final exe = _fakeClaude(
        dir,
        answer: {
          'changed': true,
          'summary': 'Tinted it.',
          'edits': [_tintEdit],
        },
      );
      final call = ClaudeCall.start(ClaudeSetup(executable: exe), 'hello');
      final a = await call.answer;
      expect(a.changed, isTrue);
      expect(a.summary, 'Tinted it.');
      expect(a.edits.single.find, _tintEdit['find']);
      expect(a.cost, 0.01);
      expect(File('${dir.path}/prompt.txt').readAsStringSync(), 'hello');
    });

    test('Given a failing CLI, then the failure says so plainly', () async {
      final exe = _fakeClaude(dir, raw: 'not json', code: 1);
      await expectLater(
        ClaudeCall.start(ClaudeSetup(executable: exe), 'x').answer,
        throwsA(
          isA<ClaudeFailure>().having(
            (f) => f.message,
            'message',
            contains('exit 1'),
          ),
        ),
      );
    });

    test(
      'Given a slow CLI, when cancelled or timed out, then it stops',
      () async {
        final exe = _fakeClaude(dir, answer: const {}, sleep: 5);
        final call = ClaudeCall.start(ClaudeSetup(executable: exe), 'x');
        await Future<void>.delayed(const Duration(milliseconds: 200));
        call.cancel();
        await expectLater(
          call.answer,
          throwsA(
            isA<ClaudeFailure>().having((f) => f.cancelled, 'by hand', true),
          ),
        );
        final slow = ClaudeCall.start(
          ClaudeSetup(
            executable: exe,
            timeout: const Duration(milliseconds: 300),
          ),
          'x',
        );
        await expectLater(
          slow.answer,
          throwsA(
            isA<ClaudeFailure>().having(
              (f) => f.message,
              'message',
              contains('did not answer'),
            ),
          ),
        );
      },
    );
  });

  group('the editor', () {
    test('Given a script change with an id, then it is one undo step, its '
        'lines light, and undo and redo carry its id', () {
      final e = _editor(dir, null);
      final ctrl = e.ctrl;
      final before = ctrl.film.encode();
      final text = applyEdits(ctrl.scriptText, [
        ScriptEdit.fromJson(_tintEdit),
      ]).text!;
      final r = ctrl.applyScriptChange(
        text,
        label: 'Claude: tint',
        change: 'c-1',
      );
      expect(r.error, isNull);
      expect(ctrl.undoDepth, 1);
      expect(_tintOf(ctrl), 0xCCFFD97A);
      final lit = [for (final i in r.lines) ctrl.scriptText.split('\n')[i]];
      expect(lit, ['        at 1s tint #FFD97A 80%']);
      expect(r.targets.single.layer, 'part-0');
      expect(ctrl.changeState('c-1'), ChangeState.applied);
      expect(ctrl.undoChange, 'c-1');
      ctrl.undo();
      expect(ctrl.film.encode(), before);
      expect(ctrl.changeState('c-1'), ChangeState.undone);
      ctrl.redo();
      expect(_tintOf(ctrl), 0xCCFFD97A);
      expect(ctrl.changeState('c-1'), ChangeState.applied);
    });

    test('Given a change that does not read, then nothing changes', () {
      final e = _editor(dir, null);
      final ctrl = e.ctrl;
      final before = ctrl.film.encode();
      final r = ctrl.applyScriptChange(
        ctrl.scriptText.replaceFirst('lift at 1s', 'lift at 1'),
        label: 'x',
        change: 'c-2',
      );
      expect(r.error, contains('would not read'));
      expect(ctrl.film.encode(), before);
      expect(ctrl.undoDepth, 0);
      final same = ctrl.applyScriptChange(
        ctrl.scriptText,
        label: 'x',
        change: 'c',
      );
      expect(same.error, contains('change nothing'));
    });

    test(
      'Given a note pinned on a layer, when Claude tints it, then the scene '
      'changes in one step, the thread says so, and Undo keeps the thread',
      () async {
        final exe = _fakeClaude(
          dir,
          answer: {
            'changed': true,
            'summary': 'Tinted the card Butter from 1 s.',
            'edits': [_tintEdit],
          },
        );
        final e = _editor(dir, exe);
        final ctrl = e.ctrl, notes = e.notes;
        ctrl.settle(1.5);
        notes.placePin('part-0');
        expect(notes.draft!.anchor.layer, 'part-0');
        expect(ctrl.selected, 'notes');
        final ref = notes.submit('Make this card Butter, not black')!;
        await _settled(notes);
        final n = notes.note(ref)!;
        expect(n.author, 'dan');
        expect(n.anchor!.at, 1.5);
        expect(n.replies.single.text, 'Tinted the card Butter from 1 s.');
        expect(n.replies.single.author, 'claude');
        final change = n.change!;
        expect(n.replies.single.change, change);
        expect(_tintOf(ctrl), 0xCCFFD97A);
        expect(ctrl.undoDepth, 1);
        expect(ctrl.undoLabel, startsWith('Claude: '));
        expect(notes.flash.value!.layers, {'part-0'});
        // The prompt told Claude what the note is pinned to.
        final prompt = File('${dir.path}/prompt.txt').readAsStringSync();
        expect(prompt, contains('Make this card Butter, not black'));
        expect(prompt, contains('id part-0'));
        expect(prompt, isNot(contains('note "')));
        // The note and its reply are in the script.
        expect(
          ctrl.scriptText,
          contains('note "Make this card Butter, not black" by dan'),
        );
        // Undo from the note: the tint goes, the thread stays.
        notes.undoChange(change);
        expect(_tintOf(ctrl), 0);
        expect(notes.note(ref)!.replies, hasLength(1));
        expect(notes.changeState(change), ChangeState.undone);
        notes.redoChange(change);
        expect(_tintOf(ctrl), 0xCCFFD97A);
        // Saved and read back, the note and its thread are there.
        ctrl.save();
        final back = FilmDoc.load(ctrl.path);
        final saved = back.scenes[0].notes.single;
        expect(saved.text, 'Make this card Butter, not black');
        expect(saved.change, change);
        expect(saved.replies.single.change, change);
        expect(back.encode(), ctrl.film.encode());
      },
    );

    test('Given a note Claude cannot act on, then its polite reply goes in '
        'the thread and nothing changes', () async {
      final exe = _fakeClaude(
        dir,
        answer: {
          'changed': false,
          'summary': "I couldn't: a scene has no taste to change.",
          'edits': <Object?>[],
        },
      );
      final e = _editor(dir, exe);
      final before = e.ctrl.film.copy()..scenes[1].notes.clear();
      e.notes
        ..setTool(NoteTool.moment)
        ..submit('Make it taste like Tuesday');
      await _settled(e.notes);
      final n = e.ctrl.scene.notes.single;
      expect(n.replies.single.text, startsWith("I couldn't"));
      expect(n.change, isNull);
      expect(e.ctrl.undoDepth, 0);
      final now = e.ctrl.film.copy();
      for (final s in now.scenes) {
        s.notes.clear();
      }
      for (final s in before.scenes) {
        s.notes.clear();
      }
      expect(now.encode(), before.encode());
    });

    test('Given edits that miss, touch the notes, or no CLI, then the note '
        'keeps an error and nothing changes', () async {
      for (final edits in [
        [
          {'find': 'no such text', 'replace': 'x'},
        ],
        [
          {'find': 'by dan', 'replace': 'by eve'},
        ],
      ]) {
        final sub = Directory('${dir.path}/${edits.hashCode}')..createSync();
        final exe = _fakeClaude(
          sub,
          answer: {'changed': true, 'summary': 'Did it.', 'edits': edits},
        );
        final e = _editor(sub, exe);
        final ref = (e.notes..markMoment()).submit('Do it')!;
        await _settled(e.notes);
        expect(e.notes.errors[ref], contains('not applied'));
        expect(e.notes.note(ref)!.replies, isEmpty);
        expect(e.ctrl.undoDepth, 0);
      }
      final e = _editor(dir, null);
      final ref = (e.notes..markMoment()).submit('Do it')!;
      await _settled(e.notes);
      expect(e.notes.errors[ref], contains('could not be reached'));
    });

    test('Given notes, then resolving and replying are not undo steps, and '
        'undo leaves the notes as they are', () {
      final e = _editor(dir, null);
      final ctrl = e.ctrl, notes = e.notes;
      ctrl.setValue(Prop.opacity, 0.5);
      expect(ctrl.undoDepth, 1);
      notes.markMoment();
      final ref = notes.submit('Hold', ask: false)!;
      notes
        ..setResolved(ref, true)
        ..reply(ref, 'Still to do', ask: false);
      expect(ctrl.undoDepth, 1);
      expect(notes.note(ref)!.status, NoteStatus.open);
      ctrl.undo();
      expect(notes.note(ref)!.replies.single.text, 'Still to do');
      expect(ctrl.scriptText, contains('note "Hold" by dan'));
    });

    test('Given a region note, then its box is kept in frame pixels', () {
      final e = _editor(dir, null);
      e.ctrl.settle(2);
      e.notes.placeBox([100.4, 600, 880, 300.6]);
      final ref = e.notes.submit('Too busy here', ask: false)!;
      final a = e.notes.note(ref)!.anchor!;
      expect(a.kind, AnchorKind.region);
      expect(a.box, [100, 600, 880, 301]);
      expect(a.at, 2);
      final brief = e.notes.brief(ref);
      expect(brief.anchor, contains('a box of the frame'));
    });
  });

  group('the panel', () {
    testWidgets('Given a note with a thread, when it is opened, then the '
        'panel shows it, what it is pinned to, its thread and its change', (
      tester,
    ) async {
      final path = '${dir.path}/p.reel';
      File(path).writeAsStringSync(
        _film.replaceFirst(
          '  scene "b" 3s\n',
          '  scene "b" 3s\n'
              '    note "The card lands too hard." by dan\n'
              '      at 1.2s\n'
              '      change c-0143\n'
              '      reply "Eased it with a spring." by claude change c-0143\n',
        ),
      );
      final ctrl = EditorController(path: path, film: FilmDoc.load(path));
      final notes = NotesController(ctrl, setup: () => null, author: 'dan');
      NotesController.attach(ctrl, notes);
      ctrl.setScene(1);
      ctrl.select('notes');
      Future<void> show() => tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 340,
            height: 900,
            child: SettingsInspector(ctrl: ctrl),
          ),
        ),
      );
      await show();
      expect(find.text('The card lands too hard.'), findsOneWidget);
      expect(find.textContaining('the moment 1.2 s'), findsOneWidget);
      expect(find.textContaining('Eased it'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('note-open-1-note-0')));
      await show();
      expect(find.textContaining('Eased it with a spring.'), findsOneWidget);
      // A change from an earlier session is kept, out of the history.
      expect(
        find.byKey(const ValueKey('note-change-state-c-0143')),
        findsOneWidget,
      );
      expect(find.text('Kept'), findsOneWidget);
      expect(find.byKey(const ValueKey('note-tool-pin')), findsOneWidget);
    });
  });
}
