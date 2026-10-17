import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/cli/claude_run.dart';
import 'package:blaq_reel/cli/narration_check.dart';
import 'package:blaq_reel/cli/narration_draft.dart';
import 'package:blaq_reel/cli/narration_inventory.dart';
import 'package:blaq_reel/cli/project.dart';
import 'package:blaq_reel/narration.dart';
import 'package:flutter_test/flutter_test.dart';

/// A catalogue as the studio draws it, for an app called tiny: Home, Say it
/// and a wallet, a component the reels cannot narrate on.
const _catalogue = {
  'logos': {'mark': <String, Object?>{}, 'wordmark': <String, Object?>{}},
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
          'name': 'WalletCard',
          'text': 'SHARED',
          'rect': [20.0, 160.0, 280.0, 160.0],
          'pick': 'Pick.type<WalletCard>()',
        },
        {
          'name': '_Island',
          'text': null,
          'rect': [180.0, 704.0, 160.0, 52.0],
          'pick': "Pick.typeName('_Island').nth(1)",
        },
      ],
    },
    {
      'id': 'say',
      'label': 'Say it',
      'kind': 'screen',
      'screen': 'SayScreen',
      'image': 'screen-1.png',
      'width': 400.0,
      'height': 800.0,
      'parts': [
        {
          'name': 'Transcript',
          'text': 'WHAT I HEARD',
          'rect': [20.0, 64.0, 360.0, 96.0],
          'pick': 'Pick.type<Transcript>()',
        },
        {
          'name': 'AppBtn',
          'text': 'Done',
          'rect': [240.0, 720.0, 140.0, 56.0],
          'pick': 'Pick.type<AppBtn>()',
        },
      ],
    },
    {
      'id': 'wallet',
      'label': 'Our home',
      'kind': 'screen',
      'screen': 'WalletScreen',
      'image': 'screen-2.png',
      'width': 400.0,
      'height': 800.0,
      'parts': [
        {
          'name': 'BalanceCard',
          'text': 'Balance',
          'rect': [20.0, 120.0, 360.0, 150.0],
          'pick': 'Pick.type<BalanceCard>()',
        },
      ],
    },
    {
      'id': 'badge',
      'label': 'Badge',
      'kind': 'component',
      'screen': 'Center',
      'image': 'screen-3.png',
      'width': 100.0,
      'height': 60.0,
      'parts': <Object?>[],
    },
  ],
};

const _inventory = {
  'items': [
    {'name': 'HomeScreen', 'description': 'Wallets, bills and recent activity'},
  ],
};

const _kit = '''
  screens: {
    'home': const ReelScreen(homeScreen, label: 'Home'),
    'say': ReelScreen(sayScreen, label: 'Say it'),
    'say-check': ReelScreen(
      checkScreen,
      // Staged after the catalogue was drawn.
      label: 'Say it · check and save',
    ),
    'badge': ReelScreen.component(Center(), label: 'Badge'),
  },
''';

NarrationInventory inventory() => NarrationInventory.from(
  catalogue: _catalogue,
  inventory: _inventory,
  kit: _kit,
  picture: (image) => 'app_reels/out/studio/catalogue/$image',
);

/// A script that follows every rule, on [inventory].
Map<String, Object?> good() => {
  'arc': 'walkthrough',
  'format': 'wide',
  'voice': {'pace': 150},
  'lines': [
    {
      'screen': 'home',
      'say': 'Splitting the shopping again?',
      'hold': 0.3,
      'chapter': 'Say it',
    },
    {
      'screen': 'home',
      'say': 'Tap the [mic] and speak.',
      'do': {
        'mic': {
          'tap': {'type': '_Island', 'nth': 1},
          'go': 'say',
        },
      },
    },
    {
      'screen': 'say',
      'say': '[Corner shop, one hundred and twenty rand.]',
      'do': {
        'Corner shop, one hundred and twenty rand.': {
          'type': {
            'text': 'Corner shop R120',
            'into': [0.06, 0.09, 0.88, 0.12],
          },
        },
      },
    },
    {
      'screen': 'say',
      'say': 'Check it, then tap [Done].',
      'chapter': 'Check it',
      'do': {
        'Done': {
          'tap': {'type': 'AppBtn', 'text': 'Done'},
          'go': 'wallet',
        },
      },
    },
    {
      'screen': 'wallet',
      'say': 'It is in your [balance].',
      'chapter': 'Share it',
      'do': {
        'balance': {
          'focus': {'type': 'BalanceCard', 'text': 'Balance'},
        },
      },
    },
    {
      'screen': 'end',
      'say': 'Khumio. [Spend, say it, done.]',
      'do': {
        'Spend, say it, done.': {'go': 'end'},
      },
    },
  ],
  'end': {'line': 'Spend, say it, done.'},
};

/// [spec] with line [i] changed by [change].
Map<String, Object?> edited(
  int i,
  void Function(Map<String, Object?> line) change, [
  Map<String, Object?>? spec,
]) {
  final out = jsonDecode(jsonEncode(spec ?? good())) as Map<String, Object?>;
  change(((out['lines']! as List)[i] as Map).cast<String, Object?>());
  return out;
}

/// `line:rule` for each problem, to compare.
List<String> rules(
  Map<String, Object?> spec, {
  LengthTarget? target,
  NarrationInventory? on,
}) => [
  for (final p in checkNarration(spec, on ?? inventory(), target: target))
    '${p.line ?? '-'}:${p.rule}',
];

/// What Claude answers for [lines], as the drafter asks for it.
String answer(Object? lines, {String endLine = 'Spend, say it, done.'}) =>
    jsonEncode({
      'lines': lines,
      'end': {'line': endLine},
      'names': ['Khumio'],
      'note': 'It shows saying a purchase.',
    });

/// A Claude that gives [answers] in turn and remembers what it was asked.
class FakeClaude {
  FakeClaude(this.answers);

  final List<Object> answers;
  final prompts = <String>[];
  final pictures = <bool>[];

  Future<ClaudeRun> ask(
    String prompt, {
    required String task,
    required bool pictures,
  }) async {
    final next = answers[prompts.length];
    prompts.add(prompt);
    this.pictures.add(pictures);
    if (next is CliError) throw next;
    return ClaudeRun(task, '/')
      ..done = true
      ..ok = true
      ..result = '$next';
  }
}

void main() {
  late Directory app;
  late Project project;

  NarrationBrief brief({
    double seconds = 13.5,
    bool revise = false,
    Map<String, Object?>? start,
  }) => NarrationBrief(
    brief: 'Show saying a purchase. For housemates.',
    seconds: seconds,
    start: start,
    revise: revise,
  );

  setUp(() {
    app = Directory.systemTemp.createTempSync('blaq_reel_draft');
    File('${app.path}/pubspec.yaml').writeAsStringSync('name: tiny\n');
    final reels = '${app.path}/app_reels';
    final catalogue = Directory('$reels/out/studio/catalogue')
      ..createSync(recursive: true);
    File('$reels/reel.yaml').writeAsStringSync('format: wide\n');
    File(
      '${catalogue.path}/map.json',
    ).writeAsStringSync(jsonEncode(_catalogue));
    File('${catalogue.path}/screen-0.png').writeAsBytesSync([0]);
    File('$reels/inventory.json').writeAsStringSync(jsonEncode(_inventory));
    File('$reels/kit.dart').writeAsStringSync(_kit);
    File(
      '$reels/copy.md',
    ).writeAsStringSync('Tiny keeps shared money. Say it, then save.\n');
    project = Project(app);
  });

  tearDown(() => app.deleteSync(recursive: true));

  group('the inventory', () {
    test('Given a catalogue and a kit, when read, then ids, titles, parts and '
        'boxes in fractions come out', () {
      final inv = inventory();
      expect(
        [for (final s in inv.screens) s.id],
        ['home', 'say', 'wallet', 'say-check'],
      );
      expect(inv.ids, containsAll(['home', 'say-check', 'end']));
      final home = inv.screen('home')!;
      expect(home.label, 'Home');
      expect(home.about, 'Wallets, bills and recent activity');
      expect(home.picture, 'app_reels/out/studio/catalogue/screen-0.png');
      expect(home.parts.first.box, [0.05, 0.2, 0.7, 0.2]);
      expect(home.parts.last.nth, 1);
      expect(home.parts.last.toJson(), {
        'type': '_Island',
        'nth': 1,
        'box': [0.45, 0.88, 0.4, 0.065],
      });
      expect(inv.logos, ['mark', 'wordmark']);
    });

    test('Given a screen only the kit knows, then it is listed without parts '
        'or a picture, and a component is left out', () {
      final inv = inventory();
      final staged = inv.screen('say-check')!;
      expect(staged.label, 'Say it · check and save');
      expect(staged.parts, isEmpty);
      expect(staged.drawn, isFalse);
      expect(inv.screen('badge'), isNull);
    });

    test('Given an app folder, when read, then the studio\'s files are used '
        'and a picture is named relative to the app', () {
      final inv = NarrationInventory.read(project);
      expect(inv.screens, hasLength(4));
      expect(
        inv.screen('home')!.picture,
        'app_reels/out/studio/catalogue/screen-0.png',
      );
      // Only screen-0.png exists on disk.
      expect(inv.screen('say')!.picture, isNull);
      expect(inv.hasPictures, isTrue);
    });
  });

  group('the rules', () {
    test('Given a script that follows them, then nothing is wrong', () {
      expect(rules(good()), isEmpty);
      expect(rules(good(), target: const LengthTarget(13.5, 150)), isEmpty);
    });

    test('Given no lines or a bad line, then the shape is wrong', () {
      expect(rules({'lines': <Object?>[]}), ['-:shape']);
      expect(
        rules({
          'lines': ['no'],
        }),
        ['0:shape'],
      );
      expect(rules(edited(1, (l) => l['say'] = '')), contains('1:shape'));
    });

    test('Given a screen that is not in the inventory, then it is named, '
        'with the ones there are', () {
      final spec = edited(0, (l) => l['screen'] = 'nowhere');
      expect(rules(spec), contains('0:screen'));
      final p = checkNarration(spec, inventory()).first;
      expect(p.message, contains('"nowhere"'));
      expect(p.message, contains('say-check'));
      expect(
        rules(edited(0, (l) => l['screen'] = 'end')),
        isNot(contains('0:screen')),
      );
    });

    test('Given a line that does not start where the one before left, then '
        'it is a continuity problem', () {
      expect(rules(edited(2, (l) => l['screen'] = 'wallet')), [
        '2:continuity',
        '3:continuity',
      ]);
    });

    test('Given brackets that do not pair, or a key that is not an anchor, '
        'then the anchor is wrong', () {
      expect(
        rules(edited(1, (l) => l['say'] = 'Tap the [mic and speak.')),
        contains('1:brackets'),
      );
      expect(
        rules(edited(1, (l) => l['say'] = 'Tap the [[mic]] and speak.')),
        contains('1:brackets'),
      );
      final off = edited(1, (l) => l['say'] = 'Tap the [Mic] and speak.');
      expect(rules(off), contains('1:anchor'));
      expect(checkNarration(off, inventory()).first.message, contains('"Mic"'));
      expect(
        rules(edited(1, (l) => l['say'] = 'Tap the [mic] and [mic].')),
        contains('1:anchor'),
      );
    });

    test('Given an action that is not drafted, then it is refused', () {
      expect(
        rules(
          edited(1, (l) {
            ((l['do']! as Map)['mic'] as Map)['swipe'] = [0.5, 0.5];
          }),
        ),
        contains('1:action'),
      );
      expect(
        rules(
          edited(1, (l) {
            ((l['do']! as Map)['mic'] as Map)['scroll'] = 240;
          }),
        ),
        contains('1:action'),
      );
    });

    test('Given targets, then a part must be one the screen has, copied '
        'exactly, and a place must be on a part', () {
      Map<String, Object?> tapping(Object target) => edited(3, (l) {
        ((l['do']! as Map)['Done'] as Map)['tap'] = target;
      });
      expect(rules(tapping({'type': 'AppBtn', 'text': 'Done'})), isEmpty);
      expect(rules(tapping({'type': 'AppBtn'})), isEmpty);
      expect(rules(tapping({'type': 'AppBtn', 'text': 'Save'})), ['3:target']);
      expect(rules(tapping({'type': 'Ghost'})), ['3:target']);
      expect(rules(tapping({'type': 'AppBtn', 'text': 'Done', 'nth': 2})), [
        '3:target',
      ]);
      expect(rules(tapping({'type': 'WalletCard'})), ['3:target']);
      expect(rules(tapping([0.8, 0.92])), isEmpty);
      expect(rules(tapping([0.2, 0.5])), ['3:target']);
      expect(rules(tapping([1.4, 0.5])), ['3:target']);
      expect(rules(tapping([0.5])), ['3:target']);
      expect(rules(tapping([0.7, 0.9, 0.5, 0.2])), ['3:target']);
      expect(rules(tapping('Done')), ['3:target']);
      final why = checkNarration(
        tapping({'type': 'AppBtn', 'text': 'Save'}),
        inventory(),
      ).single.message;
      expect(why, contains('Transcript "WHAT I HEARD"'));
    });

    test('Given a screen the catalogue has not drawn, then no part can be '
        'targeted on it, but it can be gone to', () {
      final spec = edited(3, (l) {
        ((l['do']! as Map)['Done'] as Map)['go'] = 'say-check';
      });
      final lines = spec['lines']! as List;
      lines[4] = {
        'screen': 'say-check',
        'say': 'Look at [it].',
        'do': {
          'it': {
            'focus': {'type': 'Anything'},
          },
        },
        'chapter': 'Share it',
      };
      expect(rules(spec), ['4:target']);
    });

    test('Given a go, then it names a real screen or the end card, and the '
        'anchors after it act on the screen it brought', () {
      Map<String, Object?> going(Object to) => edited(3, (l) {
        ((l['do']! as Map)['Done'] as Map)['go'] = to;
      });
      expect(rules(going('nowhere')), contains('3:go'));
      expect(rules(going(3)), contains('3:go'));
      // After "Done" goes to the wallet, a later anchor targets the wallet.
      final spec = edited(3, (l) {
        l['say'] = 'Check it, then tap [Done] and see the [balance].';
        (l['do']! as Map)['balance'] = {
          'focus': {'type': 'BalanceCard', 'text': 'Balance'},
        };
      });
      expect(rules(spec), isEmpty);
      final early = edited(3, (l) {
        l['say'] = 'See the [balance] and tap [Done].';
        (l['do']! as Map)['balance'] = {
          'focus': {'type': 'BalanceCard', 'text': 'Balance'},
        };
      });
      expect(rules(early), ['3:target']);
    });

    test('Given typed text, then the spoken form of a figure is not typed, '
        'and nothing is typed without text', () {
      Map<String, Object?> typing(Object? text) => edited(2, (l) {
        (l['do']! as Map)['Corner shop, one hundred and twenty rand.'] = {
          'type': {
            'text': text,
            'into': [0.06, 0.09, 0.88, 0.12],
          },
        };
      });
      expect(rules(typing('Corner shop R120')), isEmpty);
      expect(rules(typing('Corner shop one hundred and twenty rand')), [
        '2:typed',
      ]);
      expect(rules(typing('')), ['2:action']);
      final aloud = edited(2, (l) {
        (l['do']! as Map)['Corner shop, one hundred and twenty rand.'] = {
          'type': 'Corner shop R120',
        };
      });
      expect(rules(aloud), isEmpty);
    });

    test('Given digits or symbols in say, then a voice would stumble', () {
      expect(
        rules(edited(0, (l) => l['say'] = 'Spent R120 at the shop?')),
        contains('0:speech'),
      );
      expect(
        rules(edited(0, (l) => l['say'] = 'Spent 50% on food?')),
        contains('0:speech'),
      );
    });

    test('Given long lines, a long hook or a long end line, then each is '
        'named', () {
      const long =
          'one two three four five six seven eight nine ten eleven twelve '
          'thirteen fourteen fifteen sixteen seventeen eighteen nineteen '
          'twenty twentyone twentytwo twentythree';
      expect(rules(edited(0, (l) => l['say'] = long)), ['0:long', '0:hook']);
      expect(
        rules(edited(0, (l) => l['say'] = 'a b c d e f g h i j k l m n o')),
        ['0:hook'],
      );
      final end = edited(5, (l) {
        l['say'] = 'a b c d e f g h i j k l m [n].';
        l['do'] = {
          'n': {'go': 'end'},
        };
      });
      expect(rules(end), ['5:end']);
    });

    test(
      'Given chapters, then each is two to four words and some are given',
      () {
        expect(rules(edited(0, (l) => l['chapter'] = 'Say')), ['0:chapter']);
        expect(
          rules(edited(0, (l) => l['chapter'] = 'Say it once and again now')),
          ['0:chapter'],
        );
        final none = good();
        for (final l in none['lines']! as List) {
          (l as Map).remove('chapter');
        }
        expect(rules(none), ['-:chapter']);
      },
    );

    test('Given a hold out of range, then it is named', () {
      expect(rules(edited(0, (l) => l['hold'] = 9)), ['0:hold']);
      expect(rules(edited(0, (l) => l['hold'] = 'long')), ['0:hold']);
    });

    test('Given a target length, then the words, the lines and the spoken '
        'length must fit it', () {
      // 31 words: 13.5 s is right; 10 s wants 25; 25 s wants 62.
      expect(rules(good(), target: const LengthTarget(13.5, 150)), isEmpty);
      expect(rules(good(), target: const LengthTarget(10, 150)), ['-:budget']);
      expect(rules(good(), target: const LengthTarget(25, 150)), ['-:budget']);
      final over = checkNarration(
        good(),
        inventory(),
        target: const LengthTarget(10, 150),
      ).single.message;
      expect(over, contains('31 words'));
      expect(over, contains('Cut'));
      // Six lines are too few for two minutes.
      expect(
        rules(good(), target: const LengthTarget(120, 150)),
        contains('-:lines'),
      );
      // On budget in words, but held and paused so long it runs far over.
      final slow = good();
      for (final l in slow['lines']! as List) {
        (l as Map)['hold'] = 3;
      }
      expect(rules(slow, target: const LengthTarget(13.5, 150)), ['-:length']);
    });

    test('Given the target arithmetic, then it is length times pace over '
        'sixty, within a tenth', () {
      const t = LengthTarget(30, 150);
      expect(t.words, 75);
      expect(t.minWords, 68);
      expect(t.maxWords, 82);
      expect([t.minLines, t.maxLines], [3, 7]);
      const long = LengthTarget(90, 150);
      expect([long.minLines, long.maxLines], [8, 15]);
    });
  });

  group('the prompt', () {
    test('Given a brief, then it carries the screens, parts and boxes, the '
        'copy, the budget and the rules', () {
      final text = NarrationDrafter(project).prompt(
        NarrationBrief(
          brief: 'Show saying a purchase. For housemates.',
          seconds: 30,
          format: 'vertical',
        ),
        inventory(),
        copy: 'Tiny keeps shared money.',
      );
      expect(text, contains('"tiny"'));
      expect(text, contains('Show saying a purchase. For housemates.'));
      expect(text, contains('Tiny keeps shared money.'));
      expect(text, contains('home — Home: Wallets, bills and recent activity'));
      expect(
        text,
        contains('picture: app_reels/out/studio/catalogue/screen-0.png'),
      );
      expect(
        text,
        contains(
          '{"type":"WalletCard","text":"SHARED","box":[0.05,0.2,0.7,0.2]}',
        ),
      );
      expect(text, contains('"nth":1'));
      expect(text, contains('say-check — Say it · check and save'));
      expect(text, contains('not drawn yet'));
      expect(text, contains('end — the end card'));
      expect(text, contains('30 seconds at 150 words a minute is 75 words'));
      expect(text, contains('68 to 82 words'));
      expect(text, contains('3 to 7 lines'));
      expect(text, contains('at most 14 words'));
      expect(text, contains('two to four words'));
      expect(text, contains('letter for letter'));
      expect(text, contains('written exactly as listed'));
      expect(text, contains('Product only: no people'));
      expect(text, contains('keep lines to 12 words'));
      expect(text, contains('open the file with the Read tool'));
      expect(text, contains('round what the brief wants remembered'));
      expect(text, contains('in the order it happens'));
      expect(text, contains('names, items and figures it already shows'));
    });

    test('Given an explainer, no pictures and a script to revise, then the '
        'arc, no Read advice and the lines are in it', () {
      final bare = NarrationInventory.from(
        catalogue: {
          'screens': [
            {'id': 'home', 'label': 'Home', 'parts': <Object?>[]},
          ],
        },
      );
      final text = NarrationDrafter(project).prompt(
        NarrationBrief(
          brief: 'Why shared wallets.',
          arc: 'explainer',
          start: good(),
          revise: true,
        ),
        bare,
      );
      expect(text, contains('An explainer makes one idea clear'));
      expect(text, isNot(contains('Read tool')));
      expect(text, contains('The person already has a script'));
      expect(text, contains('Splitting the shopping again?'));
      expect(text, contains('no copy file'));
    });

    test('Given problems and the last answer, then they are sent back', () {
      final text = NarrationDrafter(project).prompt(
        brief(),
        inventory(),
        fix: const [
          DraftProblem(2, 'screen', '"nope" is not a screen'),
          DraftProblem(null, 'budget', 'It has 99 words'),
        ],
        last: {'lines': <Object?>[]},
      );
      expect(text, contains('Your last answer broke these rules'));
      expect(text, contains('- Line 3: "nope" is not a screen'));
      expect(text, contains('- It has 99 words'));
      expect(text, contains('Your last answer:'));
    });
  });

  group('drafting', () {
    test('Given a clean first answer, when drafted, then Claude is asked '
        'once and the spec is set in the reel\'s settings', () async {
      final claude = FakeClaude([answer(good()['lines'])]);
      final steps = <String>[];
      final draft = await NarrationDrafter(
        project,
        ask: claude.ask,
        onUpdate: (run) => steps.add(run.result ?? ''),
      ).draft(brief(), log: steps.add);
      expect(claude.prompts, hasLength(1));
      expect(claude.pictures, [true]);
      expect(claude.prompts.single, contains('Tiny keeps shared money.'));
      expect(draft.problems, isEmpty);
      expect(draft.retried, isFalse);
      expect(draft.note, 'It shows saying a purchase.');
      expect(draft.words, 31);
      expect(draft.seconds, closeTo(16, 0.5));
      final spec = draft.spec;
      expect(spec['arc'], 'walkthrough');
      expect(spec['format'], 'wide');
      expect(spec['look'], 'clean');
      expect(spec['timing'], 'voice');
      expect(spec['voice'], {
        'provider': 'kokoro',
        'voice': 'af_heart',
        'pace': 150,
        'tone': NarrationBrief.defaultTone,
        'names': ['Khumio'],
      });
      expect(spec['end'], {'logo': 'wordmark', 'line': 'Spend, say it, done.'});
      expect(NarrationScript.fromSpec(spec)!.lines, hasLength(6));
      expect(steps, contains('Drafted 6 lines, 31 words'));
      expect(draft.toJson()['target'], {
        'seconds': 13.5,
        'pace': 150.0,
        'words': 34,
        'minWords': 31,
        'maxWords': 37,
      });
    });

    test(
      'Given a first answer that breaks a rule, when drafted, then the '
      'problems go back to Claude once and the corrected draft is kept',
      () async {
        final bad = edited(0, (l) => l['screen'] = 'nope')['lines'];
        final claude = FakeClaude([answer(bad), answer(good()['lines'])]);
        final log = <String>[];
        final draft = await NarrationDrafter(
          project,
          ask: claude.ask,
        ).draft(brief(), log: log.add);
        expect(claude.prompts, hasLength(2));
        expect(claude.prompts.last, contains('Your last answer broke'));
        expect(
          claude.prompts.last,
          contains('- Line 1: "nope" is not a screen'),
        );
        expect(claude.prompts.last, contains('"screen": "nope"'));
        expect(draft.retried, isTrue);
        expect(draft.problems, isEmpty);
        expect(log.join('\n'), contains('1 problem in the first draft'));
      },
    );

    test('Given an answer that is not JSON, when drafted, then it is asked '
        'again with what was wrong', () async {
      final claude = FakeClaude([
        'Sure! Here is the script, I hope you like it.',
        'Here you go:\n```json\n${answer(good()['lines'])}\n```',
      ]);
      final draft = await NarrationDrafter(
        project,
        ask: claude.ask,
      ).draft(brief());
      expect(claude.prompts.last, contains('The answer has no JSON object'));
      expect(draft.problems, isEmpty);
      expect(draft.retried, isTrue);
    });

    test(
      'Given a first answer with stray keys, then it is sent back too',
      () async {
        final claude = FakeClaude([
          answer([
            {'screen': 'home', 'say': 'Hello.', 'do': 'tap'},
            {
              'screen': 'home',
              'say': 'Again.',
              'do': {'x': 1},
            },
          ]),
          answer(good()['lines']),
        ]);
        final draft = await NarrationDrafter(
          project,
          ask: claude.ask,
        ).draft(brief());
        expect(draft.retried, isTrue);
        expect(claude.prompts, hasLength(2));
      },
    );

    test('Given two answers that break rules, when drafted, then the one '
        'with fewer problems is returned with them listed', () async {
      final worse = edited(0, (l) {
        l['screen'] = 'nope';
        l['chapter'] = 'One';
      })['lines'];
      final better = edited(0, (l) => l['screen'] = 'nope')['lines'];
      final second = await NarrationDrafter(
        project,
        ask: FakeClaude([
          answer(worse, endLine: 'Worse'),
          answer(better, endLine: 'Better'),
        ]).ask,
      ).draft(brief());
      expect(second.problems.map((p) => p.rule), ['screen']);
      expect(second.retried, isTrue);
      expect((second.spec['end']! as Map)['line'], 'Better');
      // The corrected draft is no better: the first one stays.
      final kept = await NarrationDrafter(
        project,
        ask: FakeClaude([
          answer(better, endLine: 'Better'),
          answer(worse, endLine: 'Worse'),
        ]).ask,
      ).draft(brief());
      expect(kept.problems.map((p) => p.rule), ['screen']);
      expect((kept.spec['end']! as Map)['line'], 'Better');
    });

    test('Given answers that cannot be read at all, then drafting fails '
        'saying why', () async {
      final claude = FakeClaude(['nothing', '{"lines": []}']);
      await expectLater(
        NarrationDrafter(project, ask: claude.ask).draft(brief()),
        throwsA(
          isA<CliError>().having(
            (e) => e.message,
            'message',
            contains('"lines"'),
          ),
        ),
      );
    });

    test('Given Claude failing on the second ask, then the first draft is '
        'returned with the failure among its problems', () async {
      final bad = edited(0, (l) => l['screen'] = 'nope')['lines'];
      final claude = FakeClaude([answer(bad), const CliError('timed out')]);
      final draft = await NarrationDrafter(
        project,
        ask: claude.ask,
      ).draft(brief());
      expect(draft.problems.map((p) => p.rule), ['screen', 'retry']);
      expect(draft.problems.last.message, 'timed out');
      // And when the very first ask fails, so does drafting.
      await expectLater(
        NarrationDrafter(
          project,
          ask: FakeClaude([const CliError('no claude')]).ask,
        ).draft(brief()),
        throwsA(isA<CliError>()),
      );
    });

    test(
      'Given an app with no screens, then there is nothing to draft from',
      () async {
        File(
          '${app.path}/app_reels/out/studio/catalogue/map.json',
        ).deleteSync();
        File('${app.path}/app_reels/kit.dart').deleteSync();
        final claude = FakeClaude([]);
        await expectLater(
          NarrationDrafter(project, ask: claude.ask).draft(brief()),
          throwsA(isA<CliError>()),
        );
        expect(claude.prompts, isEmpty);
      },
    );

    test('Given a reel to revise, then its settings carry over and press is '
        'dropped', () async {
      final start = {
        ...good(),
        'look': 'glass',
        'music': 'none',
        'voice': {
          'provider': 'elevenlabs',
          'voice': 'abc',
          'pace': 140,
          'names': ['Sipho'],
        },
        'end': {'logo': 'mark', 'line': 'Old line', 'address': 'tiny.app'},
      };
      final lines = good()['lines']! as List;
      ((((lines[1] as Map)['do'] as Map)['mic'] as Map)['tap']
              as Map)['press'] =
          true;
      final claude = FakeClaude([answer(lines, endLine: 'New line')]);
      final draft = await NarrationDrafter(
        project,
        ask: claude.ask,
      ).draft(brief(start: start, revise: true));
      expect(
        claude.prompts.single,
        contains('The person already has a script'),
      );
      final spec = draft.spec;
      expect(spec['look'], 'glass');
      expect(spec['music'], 'none');
      expect(spec['voice'], {
        'provider': 'elevenlabs',
        'voice': 'abc',
        'pace': 150,
        'tone': NarrationBrief.defaultTone,
        'names': ['Sipho', 'Khumio'],
      });
      expect(spec['end'], {
        'logo': 'mark',
        'line': 'New line',
        'address': 'tiny.app',
      });
      final tap =
          ((((spec['lines']! as List)[1] as Map)['do'] as Map)['mic']
              as Map)['tap'];
      expect(tap, {'type': '_Island', 'nth': 1});
    });
  });

  group('the request', () {
    test('Given a request, then it is checked', () {
      void bad(NarrationBrief b, String says) => expect(
        b.validate,
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains(says),
          ),
        ),
      );
      brief().validate();
      bad(const NarrationBrief(brief: '  '), 'Say what the reel shows');
      bad(
        const NarrationBrief(brief: 'x', arc: 'film'),
        'walkthrough or explainer',
      );
      bad(const NarrationBrief(brief: 'x', format: 'tall'), 'format');
      bad(const NarrationBrief(brief: 'x', seconds: 5), '10 to 180');
      bad(const NarrationBrief(brief: 'x', pace: 50), '100 to 200');
      bad(
        const NarrationBrief(brief: 'x', revise: true),
        'no script to revise',
      );
    });

    test(
      'Given a studio body, then it is read with the defaults filled in',
      () {
        final b = NarrationBrief.fromJson({
          'brief': ' Show it. ',
          'arc': 'explainer',
          'seconds': 45,
          'tone': '',
          'revise': true,
        }, start: good());
        expect(b.brief, 'Show it.');
        expect(b.arc, 'explainer');
        expect(b.seconds, 45);
        expect(b.pace, 150);
        expect(b.tone, NarrationBrief.defaultTone);
        expect(b.format, 'wide');
        expect(b.revise, isTrue);
        expect(
          () => NarrationBrief.fromJson({'brief': ''}),
          throwsFormatException,
        );
      },
    );

    test('Given Claude\'s words around a JSON object, then the object is '
        'found', () {
      expect(jsonObjectIn('{"a": 1}'), {'a': 1});
      expect(jsonObjectIn('Here:\n```json\n{"a": {"b": 2}}\n```\nDone.'), {
        'a': {'b': 2},
      });
      expect(() => jsonObjectIn('none'), throwsFormatException);
      expect(() => jsonObjectIn('{"a": }'), throwsFormatException);
    });
  });

  group('saving a draft', () {
    NarrationDrafter drafter(FakeClaude claude) =>
        NarrationDrafter(project, ask: claude.ask);

    test('Given a reel that is there, when drafted without --force, then it '
        'is refused before Claude is asked', () async {
      final file = File('${app.path}/app_reels/specs/story.json')
        ..createSync(recursive: true)
        ..writeAsStringSync('{"keep": true}');
      final claude = FakeClaude([answer(good()['lines'])]);
      await expectLater(
        draftReel(project, 'story', brief(), drafter: drafter(claude)),
        throwsA(
          isA<CliError>().having(
            (e) => e.message,
            'message',
            contains('--force'),
          ),
        ),
      );
      expect(claude.prompts, isEmpty);
      expect(file.readAsStringSync(), '{"keep": true}');
    });

    test('Given a new reel or --force, then the spec is written as JSON '
        'the engine reads', () async {
      final claude = FakeClaude([
        answer(good()['lines']),
        answer(good()['lines'], endLine: 'Second.'),
      ]);
      final first = await draftReel(
        project,
        'story',
        brief(),
        drafter: drafter(claude),
      );
      final file = File('${app.path}/app_reels/specs/story.json');
      expect(jsonDecode(file.readAsStringSync()), first.spec);
      expect(file.readAsStringSync(), endsWith('}\n'));
      await draftReel(
        project,
        'story',
        brief(),
        force: true,
        drafter: drafter(claude),
      );
      expect(
        ((jsonDecode(file.readAsStringSync()) as Map)['end'] as Map)['line'],
        'Second.',
      );
    });

    test('Given a name that is not a file name, then it is refused', () async {
      await expectLater(
        draftReel(
          project,
          'My Reel',
          brief(),
          drafter: drafter(FakeClaude([])),
        ),
        throwsA(isA<CliError>()),
      );
    });
  });

  group('the app does what the line says', () {
    Map<String, Object?> focusing(Object target) => edited(4, (l) {
      ((l['do']! as Map)['balance'] as Map)['focus'] = target;
    });
    Map<String, Object?> hearing(Object hear) => edited(2, (l) {
      l['do'] = {
        'Corner shop, one hundred and twenty rand.': {'hear': hear},
      };
    });
    NarrationInventory hosted(String? host) => NarrationInventory.from(
      catalogue: _catalogue,
      inventory: _inventory,
      kit: _kit,
      host: host,
    );

    test('Given parts nested in each other, when a box is drawn on one, then '
        'the tightest part that covers it is the one it was drawn on', () {
      const card = InventoryPart('Card', null, [0, 0, 1, 0.5]);
      const row = InventoryPart('Row', 'Rent', [0.1, 0.1, 0.5, 0.2]);
      expect(partUnder([0.1, 0.1, 0.5, 0.2], [card, row]), row);
      // A box a little loose round the row is still on it.
      expect(partUnder([0.08, 0.09, 0.54, 0.22], [card, row]), row);
      // Half off the row, it is on neither.
      expect(partUnder([0.4, 0.1, 0.5, 0.2], [card, row]), isNull);
      // A sliver of the card is not the card: it is far bigger.
      expect(partUnder([0.7, 0.3, 0.1, 0.1], [card, row]), isNull);
      expect(partUnder([0.5, 0.5], [card, row]), isNull);
    });

    test('Given a box drawn on a part the catalogue names, when checked, '
        'then the part is suggested in its place', () {
      expect(rules(focusing([0.04, 0.14, 0.92, 0.2])), ['4:part']);
      final why = checkNarration(
        focusing([0.04, 0.14, 0.92, 0.2]),
        inventory(),
      ).single.message;
      expect(why, contains('BalanceCard "Balance"'));
      expect(why, contains('{"type":"BalanceCard","text":"Balance"}'));
      final tap = edited(3, (l) {
        ((l['do']! as Map)['Done'] as Map)['tap'] = [0.6, 0.9, 0.35, 0.07];
      });
      expect(rules(tap), ['3:part']);
      // A box on no one part, a point, or the part itself: nothing to say.
      expect(rules(focusing([0, 0.1, 1, 0.5])), isEmpty);
      expect(rules(focusing([0.1, 0.2, 0.1, 0.05])), isEmpty);
      expect(rules(focusing([0.5, 0.2])), isEmpty);
      expect(
        rules(focusing({'type': 'BalanceCard', 'text': 'Balance'})),
        isEmpty,
      );
    });

    test("Given a host file, when its cues are read, then a written-out map's "
        'keys are known, no cues is none, and anything else is unknown', () {
      expect(NarrationInventory.hostCues(null), isNull);
      expect(NarrationInventory.hostCues('const wrap = 1;'), isNull);
      expect(
        NarrationInventory.hostCues('final host = ReelHost(wrap: w);'),
        isEmpty,
      );
      expect(
        NarrationInventory.hostCues(
          "// cues: {'old': x}\nfinal host = ReelHost(wrap: w);",
        ),
        isEmpty,
      );
      expect(
        NarrationInventory.hostCues('''
final host = ReelHost(
  wrap: w,
  cues: {
    'speech': speech.hear,
    "search": (q) => find(q, {'a': 1}),
  },
);'''),
        {'speech', 'search'},
      );
      expect(
        NarrationInventory.hostCues(
          "ReelHost(wrap: w, cues: <String, void Function(String)>{'speech': "
          's.hear})',
        ),
        {'speech'},
      );
      expect(
        NarrationInventory.hostCues('ReelHost(wrap: w, cues: appCues)'),
        isNull,
      );
      expect(
        NarrationInventory.hostCues(
          "ReelHost(wrap: w, cues: {...base, 'speech': s.hear})",
        ),
        isNull,
      );
    });

    test('Given an app folder with a host, when read, then its cues come '
        'with the inventory', () {
      expect(NarrationInventory.read(project).cues, isNull);
      File('${app.path}/app_reels/host.dart').writeAsStringSync(
        "final host = ReelHost(wrap: w, cues: {'speech': speech.hear});\n",
      );
      expect(NarrationInventory.read(project).cues, {'speech'});
    });

    test('Given a hear, when checked, then it needs text written as the '
        'recogniser writes it and a cue the host offers', () {
      const speaking = "ReelHost(wrap: w, cues: {'speech': s.hear})";
      expect(rules(hearing('Corner shop R120'), on: hosted(speaking)), isEmpty);
      expect(rules(hearing('Corner shop R120'), on: hosted(null)), isEmpty);
      expect(
        rules(
          hearing({'text': 'Corner shop R120', 'cue': 'search'}),
          on: hosted(speaking),
        ),
        ['2:cue'],
      );
      expect(
        rules(hearing('Corner shop R120'), on: hosted('ReelHost(wrap: w)')),
        ['2:cue'],
      );
      expect(
        checkNarration(
          hearing('Corner shop R120'),
          hosted('ReelHost(wrap: w)'),
        ).single.message,
        contains('offers no cues'),
      );
      expect(rules(hearing('Corner shop one hundred and twenty')), ['2:typed']);
      expect(rules(hearing('  ')), ['2:action']);
    });

    test('Given a line that names a part of its screen, when nothing on it '
        'looks at anything, then the camera is sent to the part', () {
      final unseen = edited(4, (l) {
        l['say'] = 'It is in your balance.';
        l.remove('do');
      });
      expect(rules(unseen), ['4:unseen']);
      expect(
        checkNarration(unseen, inventory()).single.message,
        contains('{"type":"BalanceCard","text":"Balance"}'),
      );
      // A word that only contains the part's text does not name it.
      expect(
        rules(
          edited(4, (l) {
            l['say'] = 'It is all balanced now.';
            l.remove('do');
          }),
        ),
        isEmpty,
      );
      // A go alone does not look at anything.
      expect(
        rules(
          edited(3, (l) {
            ((l['do']! as Map)['Done'] as Map).remove('tap');
          }),
        ),
        ['3:unseen'],
      );
      // The hook may name a part: nothing happens on it yet.
      expect(
        rules(
          edited(0, (l) {
            l['say'] = 'Your shared wallets, again?';
          }),
        ),
        isEmpty,
      );
    });

    test('Given the prompt, then it asks for named parts, for hear or type '
        'where the person speaks or types, and for spoken input in the '
        "app's order", () {
      final text = NarrationDrafter(
        project,
      ).prompt(NarrationBrief(brief: 'Show saying a purchase.'), inventory());
      expect(text, contains('"hear": "842 at Fynbos Market"'));
      expect(text, contains('Name a part wherever one is listed'));
      expect(text, contains('a box drawn over a listed part is sent back'));
      expect(text, contains('The camera looks at what the voice talks about'));
      expect(text, contains('The app does what the line says'));
      expect(text, contains('never already in the state the line describes'));
      expect(text, contains('in the order the app reads it'));
      expect(text, contains('{"hear": "Milk and eggs at 6"}'));
      final none = NarrationDrafter(project).prompt(
        NarrationBrief(brief: 'Show saying a purchase.'),
        NarrationInventory(inventory().screens, cues: const {}),
      );
      expect(none, contains('There is no "hear" in this app'));
      expect(none, isNot(contains('Milk and eggs at 6')));
      final other = NarrationDrafter(project).prompt(
        NarrationBrief(brief: 'Show saying a purchase.'),
        NarrationInventory(inventory().screens, cues: const {'voice'}),
      );
      expect(other, contains('one of the cues the host offers: "voice"'));
    });
  });
}
