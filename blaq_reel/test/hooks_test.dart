// Hooks: drafting them, checking them, and (where `voice setup` has been
// run) voicing them, and a French reel, for real with Kokoro and whisper.cpp.
import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/cli/claude_run.dart';
import 'package:blaq_reel/cli/hook_draft.dart';
import 'package:blaq_reel/cli/narration_draft.dart';
import 'package:blaq_reel/cli/narration_inventory.dart';
import 'package:blaq_reel/cli/project.dart';
import 'package:blaq_reel/cli/voice/home.dart';
import 'package:blaq_reel/cli/voice/hooks.dart';
import 'package:blaq_reel/cli/voice/kokoro.dart';
import 'package:blaq_reel/cli/voice/take.dart';
import 'package:blaq_reel/cli/voice/voice.dart';
import 'package:blaq_reel/cli/voice/whisper.dart';
import 'package:blaq_reel/narration.dart';
import 'package:flutter_test/flutter_test.dart';

const _catalogue = {
  'logos': {'wordmark': <String, Object?>{}},
  'screens': [
    {
      'id': 'home',
      'label': 'Home',
      'kind': 'screen',
      'screen': 'HomeScreen',
      'image': 'screen-0.png',
      'width': 400.0,
      'height': 800.0,
      'parts': [
        {
          'name': 'AddButton',
          'text': 'Add',
          'rect': [240.0, 700.0, 140.0, 60.0],
          'pick': 'Pick.type<AddButton>()',
        },
        {
          'name': 'TotalCard',
          'text': 'Total',
          'rect': [20.0, 120.0, 360.0, 160.0],
          'pick': 'Pick.type<TotalCard>()',
        },
      ],
    },
  ],
};

NarrationInventory _inventory() =>
    NarrationInventory.from(catalogue: _catalogue, picture: (image) => null);

class _FakeClaude {
  _FakeClaude(this.answers);
  final List<Object> answers;
  final prompts = <String>[];

  Future<ClaudeRun> ask(
    String prompt, {
    required String task,
    required bool pictures,
  }) async {
    final next = answers[prompts.length];
    prompts.add(prompt);
    return ClaudeRun(task, '/')
      ..done = true
      ..ok = true
      ..result = jsonEncode(next);
  }
}

Map<String, Object?> _reel() => {
  'lines': [
    {
      'screen': 'home',
      'say': 'Where did the money go?',
      'chapter': 'Get started',
    },
    {
      'screen': 'home',
      'say': 'Look at the [total], then tap [add].',
      'chapter': 'Add one',
      'do': {
        'total': {
          'focus': {'type': 'TotalCard', 'text': 'Total'},
        },
        'add': {
          'tap': {'type': 'AddButton', 'text': 'Add'},
        },
      },
    },
    {'screen': 'home', 'say': 'Tally, kept for you.', 'chapter': 'All done'},
  ],
};

void main() {
  group('drafting hooks', () {
    late Directory app;
    late Project project;
    setUp(() {
      app = Directory.systemTemp.createTempSync('blaq_reel_hooks');
      File('${app.path}/pubspec.yaml').writeAsStringSync('name: tally\n');
      final cat = Directory('${app.path}/app_reels/out/studio/catalogue')
        ..createSync(recursive: true);
      File('${cat.path}/map.json').writeAsStringSync(jsonEncode(_catalogue));
      File(
        '${app.path}/app_reels/reel.yaml',
      ).writeAsStringSync('format: wide\n');
      project = Project(app);
    });
    tearDown(() => app.deleteSync(recursive: true));

    test('Given --hooks 3, then the prompt asks for three and the answer\'s '
        'hooks are kept in the spec, cleaned', () async {
      final answer = {
        'lines': _reel()['lines'],
        'hooks': [
          {'screen': 'home', 'say': 'Lost track again?'},
          {
            'screen': 'home',
            'say': 'Every [total], in one place.',
            'do': {
              'total': {
                'focus': {'type': 'TotalCard', 'text': 'Total', 'press': true},
              },
            },
          },
          {'say': 'Count it in a tap.', 'extra': 'dropped'},
          {'say': 'A fourth, not asked for.'},
        ],
      };
      final claude = _FakeClaude([answer, answer]);
      final draft = await NarrationDrafter(project, ask: claude.ask).draft(
        const NarrationBrief(brief: 'Adding a spend.', seconds: 10, hooks: 3),
      );
      expect(
        claude.prompts.first,
        contains('Also write 3 alternative openings'),
      );
      expect(claude.prompts.first, contains('"hooks": [{"screen"'));
      final hooks = (draft.spec['hooks']! as List).cast<Map<String, Object?>>();
      expect(hooks.length, 3);
      expect(hooks[2], {'say': 'Count it in a tap.'});
      expect(
        (((hooks[1]['do']! as Map)['total']! as Map)['focus']! as Map)
            .containsKey('press'),
        isFalse,
      );
      expect(withHook(draft.spec, 2)['lines'], isA<List<Object?>>());
    });

    test('Given no --hooks, then nothing is asked and the reel\'s own hooks '
        'carry over a revision', () async {
      final answer = {'lines': _reel()['lines']};
      final claude = _FakeClaude([answer, answer]);
      final draft = await NarrationDrafter(project, ask: claude.ask).draft(
        NarrationBrief(
          brief: 'Adding a spend.',
          seconds: 10,
          start: {
            ..._reel(),
            'hooks': [
              {'say': 'Kept.'},
            ],
          },
          revise: true,
        ),
      );
      expect(claude.prompts.first, isNot(contains('alternative openings')));
      expect(draft.spec['hooks'], [
        {'say': 'Kept.'},
      ]);
    });

    test(
      'Given hooks that break the rules, then each problem names its hook',
      () {
        final spec = {
          ..._reel(),
          'hooks': [
            {
              'say':
                  'One two three four five six seven eight nine ten eleven '
                  'twelve thirteen fourteen fifteen?',
            },
            {
              'say': 'Tap the [button].',
              'do': {
                'knob': {
                  'tap': [0.5, 0.5],
                },
              },
            },
            {'say': 'Spent 20 rand?', 'screen': 'nowhere'},
          ],
        };
        final p = checkHooks(spec, _inventory(), count: 4);
        final text = p.map((x) => x.toString()).toList();
        expect(text.first, contains('Write 4 hooks'));
        expect(text, contains(startsWith('Hook 1: The hook is 15 words')));
        expect(text.where((t) => t.startsWith('Hook 2:')), isNotEmpty);
        expect(
          text.where((t) => t.startsWith('Hook 3:')).length,
          greaterThan(1),
        );
        expect(p.every((x) => x.line == null), isTrue);
        expect(
          checkHooks({
            ..._reel(),
            'hooks': [
              {'say': 'Lost track again?'},
            ],
          }, _inventory()),
          isEmpty,
        );
      },
    );

    test('Given a brief with too many hooks, then it is refused', () {
      expect(
        () => const NarrationBrief(brief: 'x', hooks: 9).validate(),
        throwsFormatException,
      );
      expect(NarrationBrief.fromJson({'brief': 'x', 'hooks': 2}).hooks, 2);
    });
  });

  group('voicing for real', () {
    String? whyNot(String language) {
      final home = BlaqHome.of();
      final kokoro = kokoroMissing(home);
      if (kokoro.isNotEmpty) return 'Kokoro is not set up';
      final listen = Whisper.missing(home, language: language);
      if (listen.isNotEmpty) return 'cannot listen: ${listen.join(', ')}';
      try {
        if (Process.runSync('ffmpeg', ['-version']).exitCode != 0) {
          return 'FFmpeg does not run';
        }
      } on ProcessException {
        return 'FFmpeg is not installed';
      }
      return null;
    }

    late Directory app;
    late Project project;
    setUp(() {
      app = Directory.systemTemp.createTempSync('blaq_reel_hooks_run');
      File('${app.path}/pubspec.yaml').writeAsStringSync('name: tally\n');
      Directory('${app.path}/app_reels/specs').createSync(recursive: true);
      File(
        '${app.path}/app_reels/reel.yaml',
      ).writeAsStringSync('format: wide\n');
      File('${app.path}/app_reels/specs/short.json').writeAsStringSync(
        jsonEncode({
          'voice': {'pace': 150},
          'lines': [
            {'screen': 'home', 'say': 'Lost track of it?', 'hold': 0.3},
            {'screen': 'home', 'say': 'Tap [add], and say what you spent.'},
          ],
          'hooks': [
            {'say': 'Every spend, counted the moment it happens.'},
          ],
        }),
      );
      File('${app.path}/app_reels/specs/short.fr.json').writeAsStringSync(
        jsonEncode({
          'language': 'fr',
          'voice': {'voice': 'ff_siwis'},
          'lines': [
            {'screen': 'home', 'say': 'Vous perdez le fil ?', 'hold': 0.3},
            {
              'screen': 'home',
              'say': 'Touchez [ajouter], et dites ce que vous avez dépensé.',
            },
          ],
        }),
      );
      project = Project(app);
    });
    tearDown(() => app.deleteSync(recursive: true));

    test(
      'Given a voiced reel, when its hooks are voiced, then only the hook is '
      'voiced and the rest of the reel moves by the hook\'s length',
      () async {
        final base = await voiceReel(project, 'short');
        final log = <String>[];
        final takes = await voiceHooks(project, 'short', log: log.add);
        expect(takes.single.id, 'short.hook1');
        expect(
          log.where((l) => l.contains('(kept from before)')),
          hasLength(1),
        );
        expect(log.join('\n'), contains('Voicing 1 line'));
        final t = takes.single.timing;
        expect(t.audio, 'app_reels/voice/short.hook1/take.wav');
        expect(File('${app.path}/${t.audio}').existsSync(), isTrue);
        // The second line is the reel's own, moved by one amount.
        final was = base.timing.line(1), now = t.line(1);
        expect(now.length, was.length);
        final by = now.first.s - was.first.s;
        for (var i = 0; i < was.length; i++) {
          // Within the millisecond timing.json keeps.
          expect(now[i].s - was[i].s, closeTo(by, 0.002));
        }
        expect(by, greaterThan(0.5), reason: 'the hook is longer');
        expect(
          t.fits(
            NarrationScript.fromSpec(
              VoiceFiles(project, 'short.hook1').readSpec(),
            )!,
          ),
          isTrue,
        );
      },
      skip: whyNot('en'),
      timeout: const Timeout(Duration(minutes: 3)),
    );

    test(
      'Given a French reel, when voiced, then Kokoro reads it in French and '
      'the multilingual model times it',
      () async {
        final r = await voiceReel(project, 'short.fr');
        expect(r.audio, 'app_reels/voice/short.fr/take.wav');
        expect(r.timing.source, 'kokoro:ff_siwis');
        expect(r.timing.matched, greaterThanOrEqualTo(10));
        // "fil ?": French sets a space before a question mark, so the mark
        // is a word of its own, timed between its neighbours.
        expect(r.timing.words.length, 14);
        final anchor = NarrationScript.fromSpec(
          VoiceFiles(project, 'short.fr').readSpec(),
        )!.lines[1].anchors.single;
        expect(anchor.label, 'ajouter');
        expect(r.timing.anchorSpan(1, anchor).s, greaterThan(0));
      },
      skip: whyNot('fr'),
      timeout: const Timeout(Duration(minutes: 3)),
    );
  });
}
