import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/cli/app_strings.dart';
import 'package:blaq_reel/cli/claude_run.dart';
import 'package:blaq_reel/cli/narration_check.dart';
import 'package:blaq_reel/cli/project.dart';
import 'package:blaq_reel/cli/translate.dart';
import 'package:blaq_reel/narration.dart';
import 'package:flutter_test/flutter_test.dart';

/// A Claude that gives [answers] in turn and remembers what it was asked.
class FakeClaude {
  FakeClaude(this.answers);

  final List<Object> answers;
  final prompts = <String>[];

  Future<ClaudeRun> ask(
    String prompt, {
    required String task,
    required bool pictures,
  }) async {
    final next = answers[prompts.length];
    prompts.add(prompt);
    if (next is CliError) throw next;
    return ClaudeRun(task, '/')
      ..done = true
      ..ok = true
      ..result = next is String ? next : jsonEncode(next);
  }
}

/// Translating a narrated reel: the prompt, the language file built from the
/// answer (anchors re-keyed, shown text localized, parts renamed from the
/// app's own words), the checks, the one retry, and the files written.
void main() {
  late Directory app;
  late Project project;

  Map<String, Object?> english() => {
    'format': 'wide',
    'look': 'clean',
    'voice': {
      'provider': 'kokoro',
      'voice': 'af_heart',
      'pace': 150,
      'names': ['Tally'],
    },
    'end': {'logo': 'wordmark', 'line': 'Count on it.'},
    'thumbnail': {'title': 'Add one in a tap'},
    'lines': [
      {
        'screen': 'home',
        'say': 'Spent something? Add it in a tap.',
        'chapter': 'Add one',
        'hold': 0.3,
      },
      {
        'screen': 'home',
        'say': 'Tap [add],',
        'do': {
          'add': {
            'tap': {'type': 'AddButton', 'text': 'Add'},
            'go': 'add',
          },
        },
      },
      {
        'screen': 'add',
        'say': 'type [twelve fifty], and [save].',
        'look': 'glass',
        'do': {
          'twelve fifty': {
            'type': {
              'text': 'R12.50',
              'into': {'type': 'AmountField'},
            },
          },
          'save': {
            'tap': {'type': 'SaveButton', 'text': 'SAVE'},
            'pill': {
              'text': 'Saved',
              'at': [0.5, 0.8],
            },
          },
        },
      },
    ],
    'hooks': [
      {'say': 'Where did it all go?'},
    ],
  };

  Map<String, Object?> french() => {
    'lines': [
      {
        'say': 'Une dépense ? Ajoutez-la en un geste.',
        'chapter': 'En ajouter une',
      },
      {
        'say': 'Touchez [Ajouter],',
        'anchors': {'add': 'Ajouter'},
      },
      {
        'say': 'tapez [douze cinquante], puis [enregistrez].',
        'anchors': {'twelve fifty': 'douze cinquante', 'save': 'enregistrez'},
        'shown': {'R12.50': 'R12,50', 'Saved': 'Enregistré'},
      },
    ],
    'hooks': [
      {
        'lines': [
          {'say': 'Où est passé tout cet argent ?'},
        ],
      },
    ],
    'end': 'Comptez dessus.',
    'title': 'Ajoutez en un geste',
    'names': ['Tally'],
  };

  setUp(() {
    app = Directory.systemTemp.createTempSync('blaq_reel_translate');
    File('${app.path}/pubspec.yaml').writeAsStringSync('name: tally\n');
    Directory('${app.path}/app_reels/specs').createSync(recursive: true);
    File('${app.path}/app_reels/reel.yaml').writeAsStringSync('format: wide\n');
    File(
      '${app.path}/app_reels/specs/promo.json',
    ).writeAsStringSync(jsonEncode(english()));
    Directory('${app.path}/lib/l10n').createSync(recursive: true);
    File('${app.path}/lib/l10n/app_en.arb').writeAsStringSync(
      jsonEncode({
        '@@locale': 'en',
        'add': 'Add',
        'save': 'Save',
        'total': 'Total',
        'items': '{count} items',
        '@items': {'description': 'how many'},
      }),
    );
    File('${app.path}/lib/l10n/app_fr.arb').writeAsStringSync(
      jsonEncode({
        'add': 'Ajouter',
        'save': 'Enregistrer',
        'total': 'Total',
        'items': '{count} éléments',
      }),
    );
    project = Project(app);
  });
  tearDown(() => app.deleteSync(recursive: true));

  group('the app\'s own words', () {
    test('Given ARB files, then each language\'s strings are read and paired '
        'with the template\'s', () {
      final s = AppStrings.read(project);
      expect(s.template, 'en');
      expect(s.has('fr'), isTrue);
      expect(s.has('pt'), isFalse);
      // Strings with placeholders and strings the two share are left out.
      expect(s.pairs('en', 'fr'), {'Add': 'Ajouter', 'Save': 'Enregistrer'});
      expect(remapText('SAVE', s.pairs('en', 'fr')), 'ENREGISTRER');
      expect(remapText('Nothing', s.pairs('en', 'fr')), isNull);
    });

    test('Given l10n.yaml naming another folder, then it is read there', () {
      Directory('${app.path}/lib/l10n').deleteSync(recursive: true);
      Directory('${app.path}/res/arb').createSync(recursive: true);
      File('${app.path}/l10n.yaml').writeAsStringSync(
        'arb-dir: res/arb\ntemplate-arb-file: strings_en.arb\n',
      );
      File(
        '${app.path}/res/arb/strings_en.arb',
      ).writeAsStringSync(jsonEncode({'hi': 'Hello'}));
      File(
        '${app.path}/res/arb/strings_pt_BR.arb',
      ).writeAsStringSync(jsonEncode({'hi': 'Olá'}));
      final s = AppStrings.read(project);
      expect(s.has('pt'), isTrue);
      expect(s.pairs('en', 'pt-br'), {'Hello': 'Olá'});
    });
  });

  group('the prompt', () {
    test(
      'Given a reel, then the prompt lists each line with what its '
      'anchors do, the shown text, the hooks, the end and the app\'s words',
      () {
        final t = Translator(project, ask: FakeClaude(const []).ask);
        final p = t.prompt(english(), 'fr');
        expect(p, contains('into French (fr)'));
        expect(
          p,
          contains('[add]: taps AddButton "Add", then goes to the screen'),
        );
        expect(p, contains('[twelve fifty]: types into AmountField'));
        expect(p, contains('shown: ["R12.50","Saved"]'));
        expect(p, contains('Hook 1:'));
        expect(p, contains('Where did it all go?'));
        expect(p, contains('"Count on it."'));
        expect(p, contains('"Add one in a tap"'));
        expect(p, contains('"Save" → "Enregistrer"'));
        expect(p, contains('"anchors" maps each original bracketed phrase'));
        expect(p, isNot(contains('Your last answer broke')));
      },
    );
  });

  group('the language file', () {
    test('Given an answer, then each line keeps its screen, hold and look, '
        'and its actions move to the translated anchors', () {
      final built = Translator.assemble(
        english(),
        'fr',
        french(),
        reel: 'promo',
        strings: AppStrings.read(project),
      );
      final o = built.overlay;
      expect(o['variantOf'], 'promo');
      expect(o['language'], 'fr');
      expect(o['source'], translationSource(english()));
      expect(o['voice'], {
        'provider': 'kokoro',
        'voice': 'ff_siwis',
        'pace': 150,
        'names': ['Tally'],
      });
      final lines = (o['lines']! as List).cast<Map<String, Object?>>();
      expect(lines[0], {
        'screen': 'home',
        'hold': 0.3,
        'say': 'Une dépense ? Ajoutez-la en un geste.',
        'chapter': 'En ajouter une',
      });
      expect(lines[1]['do'], {
        'Ajouter': {
          'tap': {'type': 'AddButton', 'text': 'Ajouter'},
          'go': 'add',
        },
      });
      expect(lines[2]['look'], 'glass');
      expect(lines[2]['do'], {
        'douze cinquante': {
          'type': {
            'text': 'R12,50',
            'into': {'type': 'AmountField'},
          },
        },
        'enregistrez': {
          'tap': {'type': 'SaveButton', 'text': 'ENREGISTRER'},
          'pill': {
            'text': 'Enregistré',
            'at': [0.5, 0.8],
          },
        },
      });
      expect(o['end'], {'line': 'Comptez dessus.'});
      expect(o['thumbnail'], {'title': 'Ajoutez en un geste'});
      expect((o['hooks']! as List).single, {
        'say': 'Où est passé tout cet argent ?',
      });
      // Laid over the reel, every do key is an anchor of its line.
      final merged = mergeVariant(english(), o);
      final script = NarrationScript.fromSpec(merged)!;
      expect(script.lines[2].anchors.map((a) => a.label), [
        'douze cinquante',
        'enregistrez',
      ]);
      expect(
        script.lines[2].anchors.every((a) => a.actions.isNotEmpty),
        isTrue,
      );
      expect(checkTranslation(english(), merged), isEmpty);
    });

    test('Given a language Kokoro cannot speak, then the voice moves to '
        'Azure and says why', () {
      final built = Translator.assemble(english(), 'de', french(), reel: 'p');
      expect((built.overlay['voice']! as Map)['provider'], 'azure');
      expect(built.voiceNote, contains('Kokoro cannot speak German'));
    });
  });

  group('the checks', () {
    List<DraftProblem> check(void Function(Map<String, Object?> a) change) {
      final a = french();
      change(a);
      final o = Translator.assemble(english(), 'fr', a, reel: 'promo').overlay;
      return checkTranslation(english(), mergeVariant(english(), o));
    }

    test('Given an anchor forgotten in the line, then it is bracketed where '
        'it stands; once only, and not when it is not there', () {
      expect(
        bracketAnchors('Touchez Ajouter, puis Ajouter.', ['Ajouter']),
        'Touchez Ajouter, puis Ajouter.',
      );
      expect(
        bracketAnchors('Tapez le montant, puis [Enregistrez].', [
          'montant',
          'Enregistrez',
        ]),
        'Tapez le [montant], puis [Enregistrez].',
      );
      expect(bracketAnchors('Un montantX.', ['montant']), 'Un montantX.');
      expect(
        check((a) {
          ((a['lines']! as List)[1] as Map)['say'] = 'Touchez Ajouter,';
        }),
        isEmpty,
      );
    });

    test('Given an anchor not in the line, then its action has nowhere to '
        'land', () {
      final p = check((a) {
        ((a['lines']! as List)[1] as Map)['say'] = 'Touchez le bouton,';
      });
      expect(p.map((x) => (x.line, x.rule)), [(1, 'anchor')]);
    });

    test('Given an anchor mapped to other words, then it is caught', () {
      final p = check((a) {
        ((a['lines']! as List)[1] as Map)['anchors'] = {'add': 'ajout'};
      });
      expect(p.single.rule, 'anchor');
      expect(p.single.message, contains('"ajout"'));
    });

    test('Given digits said, figures lost, brackets broken, a chapter or a '
        'line missing, too many words, then each is named', () {
      expect(
        check((a) {
          ((a['lines']! as List)[0] as Map)['say'] = 'Dépensé 12 rands ?';
        }).map((x) => x.rule),
        contains('speech'),
      );
      expect(
        check((a) {
          (((a['lines']! as List)[2] as Map)['shown'] as Map)['R12.50'] =
              'douze rands';
        }).map((x) => x.rule),
        ['typed'],
      );
      expect(
        check((a) {
          ((a['lines']! as List)[1] as Map)['say'] = 'Touchez [[Ajouter],';
        }).map((x) => x.rule),
        ['brackets'],
      );
      expect(
        check((a) {
          ((a['lines']! as List)[0] as Map).remove('chapter');
        }),
        isEmpty,
        reason: 'the original chapter name stands in',
      );
      final short = check((a) => (a['lines']! as List).removeLast());
      expect(short.map((x) => x.rule), contains('budget'));
      final long = check((a) {
        ((a['lines']! as List)[0] as Map)['say'] = List.filled(
          30,
          'mot',
        ).join(' ');
      });
      expect(long.map((x) => x.rule), containsAll(['long', 'budget']));
      final hook = check((a) {
        final hook = (a['hooks']! as List).first as Map;
        ((hook['lines'] as List).first as Map)['say'] =
            'Où sont passés 3 rands ?';
      });
      expect(hook.single.message, startsWith('Hook 1, line 1:'));
    });
  });

  group('asking Claude', () {
    test('Given a first answer that breaks a rule, then it is sent back once '
        'with its problems, and the better one is kept', () async {
      final bad = french();
      ((bad['lines']! as List)[1] as Map)['say'] = 'Touchez le bouton,';
      final claude = FakeClaude([bad, french()]);
      final t = Translator(project, ask: claude.ask);
      final log = <String>[];
      final tr = await t.translate(
        english(),
        'fr',
        reel: 'promo',
        log: log.add,
      );
      expect(claude.prompts.length, 2);
      expect(claude.prompts[1], contains('Your last answer broke these rules'));
      expect(claude.prompts[1], contains('Line 2:'));
      expect(tr.retried, isTrue);
      expect(tr.problems, isEmpty);
      expect(tr.overlay.containsKey('problems'), isFalse);
      expect(log.first, contains('1 problem in the French'));
    });

    test('Given two answers that break rules, then the one with fewer is '
        'kept, its problems written into the file', () async {
      final bad = french();
      ((bad['lines']! as List)[1] as Map)['say'] = 'Touchez le bouton,';
      final worse = french();
      ((worse['lines']! as List)[1] as Map)['say'] = 'Touchez le bouton, 12';
      final claude = FakeClaude([bad, worse]);
      final tr = await Translator(
        project,
        ask: claude.ask,
      ).translate(english(), 'fr', reel: 'promo');
      expect(tr.problems.length, 1);
      expect(tr.overlay['problems'], ['Line 2: ${tr.problems.single.message}']);
    });

    test('Given an answer that does not read, then the second is asked; '
        'with neither, it fails', () async {
      final ok = await Translator(
        project,
        ask: FakeClaude(['no json here', french()]).ask,
      ).translate(english(), 'fr', reel: 'promo');
      expect(ok.problems, isEmpty);
      expect(
        Translator(
          project,
          ask: FakeClaude(['nope', 'still nope']).ask,
        ).translate(english(), 'fr', reel: 'promo'),
        throwsA(isA<CliError>()),
      );
    });

    test('Given translate, then each language is written beside the reel, '
        'one already there is kept unless forced, and the reel\'s own is '
        'skipped', () async {
      final claude = FakeClaude([french(), french(), french()]);
      final t = Translator(project, ask: claude.ask);
      final log = <String>[];
      final out = await translateReel(
        project,
        'promo',
        ['fr', 'en'],
        translator: t,
        log: log.add,
      );
      expect(out.map((o) => (o.lang, o.skipped == null)), [
        ('fr', true),
        ('en', false),
      ]);
      final file = File('${app.path}/app_reels/specs/promo.fr.json');
      expect(file.existsSync(), isTrue);
      expect(
        readVariantSpec('${app.path}/app_reels/specs', 'promo.fr')!['look'],
        'clean',
      );
      final again = await translateReel(project, 'promo', [
        'fr',
      ], translator: t);
      expect(again.single.skipped, contains('up to date'));
      expect(claude.prompts.length, 1);
      final forced = await translateReel(
        project,
        'promo',
        ['fr'],
        translator: t,
        force: true,
      );
      expect(forced.single.translation, isNotNull);
      expect(claude.prompts.length, 2);
      // A language the app has no strings for is said so.
      await translateReel(
        project,
        'promo',
        ['pt'],
        translator: t,
        log: log.add,
      );
      expect(log.join('\n'), contains('no Portuguese (Brazil) strings'));
      expect(
        translateReel(project, 'promo.fr', ['de'], translator: t),
        throwsA(isA<CliError>()),
      );
      expect(() => parseLanguages('fr,de_AT, PT'), returnsNormally);
      expect(parseLanguages('fr,de_AT, PT'), ['fr', 'de-at', 'pt']);
      expect(() => parseLanguages('French'), throwsFormatException);
    });
  });
}
