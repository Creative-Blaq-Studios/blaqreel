// The brief: app_reels/brief.md read answer by answer with who chose it,
// checked, and turned into what it means for the film; doctor counting the
// voice not needed (or needed) from it; and the app's candidate features
// listed by name from its source, with no build.
import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/cli/brief.dart';
import 'package:blaq_reel/cli/cli.dart';
import 'package:blaq_reel/cli/doctor.dart';
import 'package:blaq_reel/cli/features.dart';
import 'package:blaq_reel/cli/project.dart';
import 'package:blaq_reel/cli/voice/voice.dart';
import 'package:flutter_test/flutter_test.dart';

const _full = '''
# Brief: launch

<!-- BlaqReel brief. One answer a line: `- key: value (person)` or (agent).
- shape: this is a remark, not an answer (person)
-->

## Round 1
- asks: key (person)
- film: launch (agent)
- shape: 9:16, 16:9 (person)
- length: 30s (agent)
- sound: music only (person)

## Round 2
- features: say-it, shared-wallet, budgets (person)
- pace: steady (agent)
- look: Paper (person)
- joins: push left (agent)

## Round 3
- title: "Share a wallet. Then just say it." (person)
- line say-it: "Say what you spent (out loud)." (agent)

## Notes
- the person wants the yellow kept: a note, not an answer
- Music: Motivating Mornings, Mixkit's free licence
- End card: name and address
''';

/// The narration tools as `voice setup` reports them, none set up.
const _tools = [
  VoiceCheck('whisper.cpp (whisper-cli)', false, 'optional'),
  VoiceCheck('Python 3.10 to 3.13', false, 'brew install python@3.13'),
  VoiceCheck(
    'Kokoro voice (missing venv)',
    false,
    'dart run blaq_reel voice setup',
  ),
  VoiceCheck('OPENAI_API_KEY not set', false, 'optional'),
];

Brief _brief(String sound) => Brief.parse('''
- asks: none (person)
- shape: 9:16 (agent)
- length: 15s (agent)
- sound: $sound (person)
''');

void main() {
  group('reading a brief', () {
    test('Given a full brief, when it is read, then each answer has its '
        'value, who chose it and its line, remarks and notes are left out, '
        'and it is ok', () {
      final b = Brief.parse(_full);

      expect(b.ok, isTrue, reason: '${b.problems}');
      expect(b.answers.map((a) => a.key), [
        'asks',
        'film',
        'shape',
        'length',
        'sound',
        'features',
        'pace',
        'look',
        'joins',
        'title',
        'line say-it',
      ]);
      expect(b['asks'], 'key');
      expect(b.chooser('asks'), Chooser.person);
      expect(b.chooser('length'), Chooser.agent);
      expect(b['look'], 'paper');
      expect(b['line say-it'], '"Say what you spent (out loud)."');
      expect(b.answers.firstWhere((a) => a.key == 'sound').line, 12);
      expect(b.problems, isEmpty);
    });

    test('Given a full brief, when what it means is asked, then it gives the '
        'frame, the other shapes, no voice setup, the placeholder pad, '
        "the cues and the pace's numbers", () {
      final b = Brief.parse(_full);

      expect(b.voice, isFalse);
      expect(b.music, isTrue);
      expect(b.shapes, ['9:16', '16:9']);
      expect(b.seconds, 30);
      expect(b.pace!.scenesIn(30), 4);
      expect(b.meaning, [
        'the film: app_reels/shots/launch.reel',
        'size 1080×1920; export also 16:9 (format lines, output film)',
        'no voice-over: skip `voice setup` (doctor counts it not needed)',
        'music: a placeholder pad, `dart run blaq_reel sfx --pad 31` (say it '
            'is a placeholder)',
        'cues taps: a tick on each tap and nothing else (no key clicks, '
            'rises, whooshes or chimes)',
        'pace steady: a beat every 2.5–4 s, hold the result 1.2–1.8 s, lifts '
            '0.6–0.7 s, joins 0.6 s; about 9 beats in 2 acts in 30 s',
        'asks key: round 2 features, pace, look and music; the words go '
            'straight into the film, read and changed in the draft',
      ]);
    });

    test('Given a reference film in round 2, when what it means is asked, '
        'then it says to match how the film moves', () {
      final b = Brief.parse(
        '$_full\n- reference motion: 17 beats, 1.9 s each, 0 hard cuts\n'
        '## Round 2b\n- reference: app_reels/reference/launch.mp4 (person)\n',
      );

      expect(b.problems, isEmpty);
      expect(b['reference'], 'app_reels/reference/launch.mp4');
      expect(
        b.meaning,
        contains(
          startsWith('a reference film: app_reels/reference/launch.mp4'),
        ),
      );
    });

    test(
      'Given a style in round 2, when what it means is asked, then it '
      'gives the style\'s proportions; a short word for one is read as it',
      () {
        final b = Brief.parse('$_full\n- style: launch (agent)\n');

        expect(b.problems, isEmpty);
        expect(b['style'], 'words-led launch');
        expect(
          b.meaning,
          contains(startsWith('style words-led launch: words lead about half')),
        );
        expect(b.toJson()['style'], 'words-led launch');
      },
    );

    test('Given words for the shapes and the sound, when read, then they '
        'read as their names', () {
      final b = Brief.parse('''
- asks: all (person)
- shape: vertical, square (person)
- length: ~60s (person)
- sound: Neither (person)
''');

      expect(b.ok, isTrue, reason: '${b.problems}');
      expect(b.shapes, ['9:16', '1:1']);
      expect(b.seconds, 60);
      expect(b['sound'], 'none');
      expect(b.voice, isFalse);
      expect(b.music, isFalse);
      expect(Brief.parse('- shape: all (agent)').shapes, briefShapes.keys);
    });

    test('Given joins: varied, when read, then it is a join', () {
      final b = Brief.parse('$_full\n- joins: varied (person)\n');
      expect(b.problems.where((p) => p.error), isEmpty);
    });

    test('Given the old defaults chosen by the agent, when read, then they '
        'read as words lead and carry, each with a warning saying why', () {
      final b = Brief.parse(
        '$_full\n- titles: words each scene (agent)\n- joins: varied (agent)\n',
      );

      expect(b['titles'], 'words lead');
      expect(b['joins'], 'carry');
      expect(b.problems.where((p) => p.error), isEmpty);
      expect(
        b.problems.map((p) => p.message),
        containsAll([
          startsWith('titles: words each scene is read as words lead'),
          startsWith('joins: varied is read as carry'),
        ]),
      );
    });

    test('Given the old defaults chosen by the person, when read, then they '
        'are kept, with a warning to mention the new ones', () {
      final b = Brief.parse('$_full\n- titles: words each scene (person)\n');

      expect(b['titles'], 'words each scene');
      expect(
        b.problems.single.message,
        startsWith('titles: words each scene is kept, as the person chose it'),
      );
    });

    test('Given 11 features in 60 s, when read, then it warns to group them '
        'into 4 acts, not a scene each', () {
      final b = Brief.parse('''
- asks: key (person)
- shape: 9:16 (person)
- length: 60s (person)
- sound: music only (person)
- pace: punchy (person)
- features: a, b, c, d, e, f, g, h, i, j, k (person)
''');

      expect(
        b.problems.single.message,
        startsWith('11 features in 60 s: group them into the 4 acts'),
      );
      expect(b.meaning, contains(endsWith('about 30 beats in 4 acts in 60 s')));
    });

    test('Given 12 features in 30 s and a film written in its 2 acts, when '
        'read, then the features are grouped and nothing is said; given a '
        'scene each, it still warns, naming the scenes', () {
      // Given
      const brief = '''
- asks: key (person)
- film: launch (agent)
- shape: 9:16 (person)
- length: 30s (person)
- sound: music only (person)
- pace: steady (person)
- features: a, b, c, d, e, f, g, h, i, j, k, l (person)
''';
      final app = Directory.systemTemp.createTempSync('brief_scenes');
      addTearDown(() => app.deleteSync(recursive: true));
      final reels = '${app.path}/app_reels';
      File('$reels/brief.md')
        ..createSync(recursive: true)
        ..writeAsStringSync(brief);
      String film(int scenes) => [
        'film "launch"',
        '  size 1080×1920',
        for (var i = 0; i < scenes; i++) '  scene "s$i" 2s',
      ].join('\n');
      final script = File('$reels/shots/launch.reel')
        ..createSync(recursive: true);

      // When
      script.writeAsStringSync(film(2));
      final grouped = Brief.read(Project(app))!;
      script.writeAsStringSync(film(12));
      final each = Brief.read(Project(app))!;
      final unwritten = Brief.parse(brief);

      // Then
      expect(Brief.scenesOfFilm(reels, brief), 12);
      expect(grouped.problems, isEmpty);
      expect(
        each.problems.single.message,
        startsWith('12 features in 30 s, and the film gives them 12 scenes'),
      );
      expect(
        unwritten.problems.single.message,
        startsWith('12 features in 30 s: group them'),
      );
    });

    test('Given a reference film and no motion note, when read, then it '
        'warns to write the reference\'s beats, cuts and shares first', () {
      final b = Brief.parse(
        '$_full\n- reference: app_reels/reference/launch.mp4 (person)\n',
      );

      expect(
        b.problems.single.message,
        startsWith('the reference has no motion note'),
      );
    });

    test('Given notes under ## Notes that start like answers, when read, '
        'then they are left alone', () {
      final b = Brief.parse(_full);
      expect(b.problems.where((p) => p.error), isEmpty);
      expect(b.answers.where((a) => a.key == 'music'), isEmpty);
    });

    test('Given mistakes, when read, then each is on its line, saying what '
        'to write, and a missing round 1 is named', () {
      final b = Brief.parse('''
- asks: some (person)
- shape: 3:2 (person)
- length: half a minute (agent)
- pace: brisk (agent)
- look: purple (agent)
- joins: wipe (agent)
- extras: clips, gif (agent)
- film: My Launch (agent)
- sound: music only
- colour: yellow (person)
''');

      expect(b.ok, isFalse);
      String at(int line) =>
          b.problems.firstWhere((p) => p.line == line).message;
      expect(at(1), contains('“asks” is none, key, all'));
      expect(at(2), contains('9:16, 16:9, 1:1 or 4:5'));
      expect(at(3), 'write the length in seconds: 30s');
      expect(at(4), contains('calm, steady, punchy'));
      expect(at(5), contains('paper'));
      expect(at(6), contains('not “wipe”'));
      expect(at(7), contains('not “gif”'));
      expect(at(8), contains('lower-case'));
      expect(at(9), contains('(person) or (agent)'));
      final note = b.problems.firstWhere((p) => p.line == 10);
      expect(note.error, isFalse);
      expect(note.message, contains('read as a note'));
      expect(
        b.problems.firstWhere((p) => p.line == 0).message,
        'round 1 is not answered: sound (SKILL.md → Brief first)',
      );
    });

    test('Given a picture for the look and captions with no voice, when '
        "read, then the picture's path keeps its case and the captions are a "
        'warning', () {
      final b = Brief.parse('''
- asks: all (person)
- shape: 16:9 (person)
- length: 20s (person)
- sound: none (person)
- look: image "app_reels/media/Wash.png" (person)
- captions: on (agent)
''');

      expect(b.ok, isTrue);
      expect(b['look'], 'image "app_reels/media/Wash.png"');
      final w = b.problems.single;
      expect(w.error, isFalse);
      expect(w.line, 6);
    });
  });

  group('the doctor and the brief', () {
    test('Given a brief with no voice-over, when the narration lines are '
        'made, then they are one line, ticked, saying voice setup is not '
        'needed', () {
      final lines = narrationChecks(_tools, _brief('music only'));

      expect(lines, hasLength(1));
      expect(lines.single.ok, isTrue);
      expect(lines.single.id, 'voice:not-needed');
      expect(lines.single.name, contains('sound: music only'));
      expect(doctorOk(lines), isTrue);
    });

    test('Given a brief that wants a voice-over, when the narration lines '
        'are made, then Python and Kokoro are required and say why, and the '
        'rest stay optional', () {
      final lines = narrationChecks(_tools, _brief('voice and music'));

      expect(
        [
          for (final c in lines)
            if (c.required) c.id,
        ],
        ['voice:Python 3.10 to 3.13', 'voice:Kokoro voice (missing venv)'],
      );
      expect(
        lines[2].name,
        contains('needed, app_reels/brief.md wants a voice-over'),
      );
      expect(doctorOk(lines), isFalse);
      expect(doctorReport(lines).join('\n'), contains('✗ Kokoro voice'));
    });

    test('Given no brief, when the narration lines are made, then every '
        'one is optional, as before', () {
      final lines = narrationChecks(_tools, null);

      expect(lines, hasLength(_tools.length));
      expect(lines.every((c) => !c.required), isTrue);
      expect(lines.first.name, 'whisper.cpp (whisper-cli)');
    });
  });

  group('the features', () {
    late Directory app;
    setUp(() {
      app = Directory.systemTemp.createTempSync('blaq_reel_brief');
    });
    tearDown(() => app.deleteSync(recursive: true));

    void write(String path, String text) => File('${app.path}/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync(text);

    void wallet() {
      write('pubspec.yaml', 'name: wallet\n');
      write('lib/features/capture/views/screens/say_it_screen.dart', '''
/// Screen 31 — Say it: speak an expense and it is written down. The
/// draft is the same as the keypad's.
class SayItScreen extends HookConsumerWidget {
  static const routeName = 'say-it';
  static const routeLocation = '/say-it';
}
''');
      write('lib/features/capture/views/screens/add_expense_screen.dart', '''
/// Add an expense with the keypad.
@immutable
class AddExpenseScreen extends StatelessWidget {}

class _Hidden extends StatelessWidget {}
''');
      write('lib/features/wallets/views/screens/wallet_screen.dart', '''
class WalletScreen extends StatelessWidget {}
''');
      write('lib/features/home/views/screens/home_screen.dart', '''
/// What the person sees first: every wallet.
class HomeScreen extends StatelessWidget {}
''');
      write('lib/features/auth/views/screens/sign_in_screen.dart', '''
class SignInScreen extends StatelessWidget {}
''');
      write('lib/core/router.dart', '''
final router = GoRouter(routes: [
  GoRoute(
    path: '/wallets/:id',
    builder: (context, state) => const WalletScreen(),
  ),
  GoRoute(
    path: SayItScreen.routeLocation,
    builder: (context, state) => const SayItScreen(),
  ),
]);
''');
      write('lib/main.dart', '''
class MyHomePage extends StatefulWidget {}

final app = MaterialApp(home: const MyHomePage(title: 'Home'));
''');
      write(
        'app_reels/inventory.json',
        jsonEncode({
          'items': [
            {
              'name': 'HomeScreen',
              'kind': 'screen',
              'file': 'lib/features/home/views/screens/home_screen.dart',
              'description': 'Every wallet, with what is left this month',
            },
            {
              'name': 'CaptureSheet',
              'kind': 'sheet',
              'file': 'lib/features/capture/views/widgets/capture_sheet.dart',
              'description': 'Choose how to add: keypad, Say it or Scan',
            },
            {'name': 'AppBadge', 'kind': 'component', 'file': 'x.dart'},
          ],
        }),
      );
    }

    test('Given an app, when its features are listed, then each has a '
        'plain name, an id, its area, what it is and its route, the '
        "inventory's sheets come in, and signing in comes last", () {
      wallet();
      final found = featureCandidates(Project(app));
      final byId = {for (final f in found) f.id: f};

      expect(found.map((f) => f.id), [
        'my-home',
        'say-it',
        'add-expense',
        'capture',
        'home',
        'wallet',
        'sign-in',
      ]);
      final say = byId['say-it']!;
      expect(say.name, 'Say it');
      expect(say.area, 'Capture');
      expect(say.about, 'Say it: speak an expense and it is written down.');
      expect(say.route, '/say-it');
      expect(byId['wallet']!.route, '/wallets/:id');
      expect(byId['add-expense']!.about, 'Add an expense with the keypad.');
      expect(byId['home']!.about, 'Every wallet, with what is left this month');
      expect(byId['capture']!.kind, 'sheet');
      expect(byId['my-home']!.area, 'App');
      expect(byId['my-home']!.route, '/');
      expect(byId['sign-in']!.setup, isTrue);
      expect(found.where((f) => f.widget == 'AppBadge'), isEmpty);
    });

    test(
      'Given an app, when brief --features runs, then it prints an area '
      'a heading with its features by name, and the set-up ones last',
      () async {
        wallet();
        final lines = featureReport('wallet', featureCandidates(Project(app)));

        expect(lines.first, startsWith('Features of wallet, by area'));
        expect(
          lines,
          contains(
            '  say-it: Say it · Say it: speak an expense and it is written '
            'down.  [SayItScreen, /say-it]',
          ),
        );
        expect(
          lines,
          contains(
            '  capture: Capture (sheet) · Choose how to add: '
            'keypad, Say it or Scan  [CaptureSheet]',
          ),
        );
        final setup = lines.indexWhere((l) => l.startsWith('Usually left out'));
        expect(setup, greaterThan(lines.indexOf('Wallets')));
        expect(lines[setup + 1], '  Auth');
      },
    );

    test('Given names in camel case, when made plain, then words are split '
        'and acronyms kept', () {
      expect(featureName('SayItScreen'), 'Say it');
      expect(featureName('MyHomePage'), 'My home');
      expect(featureName('AIAccountsScreen'), 'AI accounts');
      expect(featureName('Year2025ReviewPage'), 'Year 2025 review');
    });
  });

  group('the brief command', () {
    late Directory app;
    late Directory was;
    setUp(() {
      app = Directory.systemTemp.createTempSync('blaq_reel_brief_cli');
      File('${app.path}/pubspec.yaml').writeAsStringSync('name: tiny\n');
      was = Directory.current;
      Directory.current = app;
    });
    tearDown(() {
      Directory.current = was;
      app.deleteSync(recursive: true);
    });

    test('Given no brief, then a broken one, then a good one, when brief '
        'runs, then it exits 1, 1 and 0', () async {
      expect(await runCli(['brief']), 1);
      final f = File('${app.path}/app_reels/brief.md')
        ..createSync(recursive: true)
        ..writeAsStringSync('- asks: none (person)\n');
      expect(await runCli(['brief']), 1);
      f.writeAsStringSync(_full);
      expect(await runCli(['brief']), 0);
      expect(await runCli(['brief', '--json']), 0);
      expect(await runCli(['brief', '--features']), 0);
    });

    test('Given a brief, when it is printed, then each answer shows who chose '
        'it, then what it means', () {
      final lines = briefReport(Brief.parse(_full));

      expect(lines, contains('  sound        music only  (person)'));
      expect(lines, contains('  length       30s  (agent)'));
      expect(
        lines,
        contains(
          '  · no voice-over: skip `voice setup` (doctor counts it not needed)',
        ),
      );
      expect(lines.last, startsWith('The brief reads.'));
    });
  });

  group('music', () {
    test('given music: find, then the brief says to find a free track and '
        'keep its licence; given a path, that file', () {
      final find = Brief.parse(
        _full.replaceFirst(
          '- sound: music only (person)\n',
          '- sound: music only (person)\n- music: find (person)\n',
        ),
      );
      expect(
        find.meaning,
        contains(startsWith('music: find a free track for it')),
      );
      final file = Brief.parse(
        _full.replaceFirst(
          '- sound: music only (person)\n',
          '- sound: music only (person)\n- music: app_reels/music/bed.m4a (person)\n',
        ),
      );
      expect(
        file.meaning,
        contains('music: app_reels/music/bed.m4a (kept in app_reels/music/)'),
      );
    });
  });

  group('the cues', () {
    test('Given a brief with no cues, when its meaning is read, then it is '
        'a tick on each tap and nothing else', () {
      final b = _brief('music only');

      expect(b.problems, isEmpty);
      expect(b.meaning, contains(startsWith('cues taps: a tick on each tap')));
    });

    test('Given cues some or none, when it is read, then each says what it '
        'plays, and a value it does not know is a problem', () {
      final some = Brief.parse('''
- asks: none (person)
- shape: 9:16 (agent)
- length: 15s (agent)
- sound: music only (person)
- cues: some (person)
''');
      final odd = Brief.parse('''
- asks: none (person)
- shape: 9:16 (agent)
- length: 15s (agent)
- sound: music only (person)
- cues: loud (person)
''');

      expect(some.problems, isEmpty);
      expect(some.meaning, contains(startsWith('cues some:')));
      expect(odd.problems, isNotEmpty);
    });
  });
}
