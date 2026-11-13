// The film's shape, measured from its script: the template every agent
// fell into (a caption over an upright phone, a scene a feature, a new
// join between every pair, nothing carried) fails `review`; a planned film
// whose beats hand over passes.
import 'dart:io';

import 'package:blaq_reel/src/board/board.dart';
import 'package:blaq_reel/src/script/parser.dart';
import 'package:blaq_reel/src/review/review_page.dart';
import 'package:flutter_test/flutter_test.dart';

/// Four features, a scene each, a caption over the phone all scene, a
/// push between every pair, a pale ground: the template.
const _template = '''
film "template"
  size 1080×1920
  ground drift #F7F6F3 #ECEAE4 #EFEDE8 speed 0.6

  scene "home" 6s
    camera
      at 0s turn 0° tilt 4° distance 25
    phone home
    text "Your money, at a glance."
      at 0s y -420

  push left for 0.5s

  scene "budgets" 6s
    camera
      at 0s turn 0° tilt 4° distance 25
    phone budgets
    text "Budgets that keep up."
      at 0s y -420

  push left for 0.5s

  scene "goals" 6s
    camera
      at 0s turn 0° tilt 4° distance 25
    phone goals
    text "Goals you share."
      at 0s y -420

  push left for 0.5s

  scene "end" 6s
    camera
      at 0s turn 0° tilt 4° distance 25
    phone home
    text "Khumio."
      at 0s y -420
''';

/// Two acts, one take each, planned: words alone, a part held in the
/// sentence that goes on alone and becomes the next, an iris out of it,
/// phones turning, grounds that show.
const _carried = '''
// Idea: money you share, without the awkward chat.
// Hook: "Money, together." alone on a moving ground, by 0.3 s.
// Thread: the code card: shared, used, then the wallet it opened.
// Act 1 "together" 0–7.5s: invite-partner, join-request · ground silk
//   0.1  words  "Money, together."             → the next line takes over
//   1.9  part   the code card in the sentence  → goes on alone
//   3.6  part   the card alone                 → becomes the request
// Act 2 "wallet" 6.7–15.7s: wallet-detail, goals · ground drift
//   6.7  phone  the wallet                     → its card goes on alone
film "carried"
  size 1080×1920

  scene "together" 7.5s
    ground silk #0B1020 #1E1B4B #4338CA #DB2777 speed 0.6
    camera
      at 0s turn -6° tilt 6° distance 14
      at 7.5s turn 12° tilt 8° distance 12
    phone join-request
      hidden
      part AppCard
        alone at 5.6s for 0s
    phone invite-partner
      hidden
      part AppCard
        alone at 3.6s for 0s place centre
        becomes part-0 at 4.8s for 1s as flip
    text "Money, {together}."
      shows from 0.1s to 1.7s
      reveal word at 0.1s
    text "Share [part-1] one code."
      shows from 1.9s to 3.6s
      reveal word at 1.9s

  iris through part-0 for 0.8s

  scene "wallet" 9s
    ground drift #EEF0FB #8E9BEA #F7D9A8 speed 0.6
    camera
      at 0s turn -24° tilt 10° distance 15
      at 9s turn 14° tilt 6° distance 12
    phone wallet-detail
      at 0s turn y -20°
      at 3s turn y 10°
      part AppCard
        alone at 1.6s for 0.6s until 3.4s place centre
    text "Then see it, {together}."
      shows from 4.2s to 5.8s
      reveal word at 4.2s
    phone goals
      hidden
      part AppCard
        alone at 6s for 0s
    logo mark
      shows from 7.6s
''';

void main() {
  group('the template', () {
    final shape = filmShapeOf(_template);
    final problems = shapeProblems(shape, pace: 'punchy');
    final fixes = problems.where((p) => p.fix).map((p) => p.message);

    test('given a caption over the phone in every scene, then the phone is '
        'the subject nearly all film, with words over it', () {
      expect(shape.phone, greaterThan(0.9));
      expect(shape.captionOverPhone, greaterThan(0.9));
      expect(shape.alone, lessThan(0.05));
    });

    test('given a scene a feature and a push between each, then beats are '
        'too long, nothing carries, and the phones park on a pale ground: '
        'each is a fix', () {
      expect(shape.meanBeat, greaterThan(5));
      expect(shape.carryShare, 0);
      expect(fixes, contains(startsWith('The script has no plan')));
      expect(fixes, contains(startsWith('Beats last')));
      expect(fixes, contains(startsWith('A phone is the subject')));
      expect(fixes, contains(startsWith('Words sit over a phone')));
      expect(fixes, contains(startsWith('0 of')));
      expect(fixes, contains(contains('holds still')));
      expect(fixes, contains(contains('barely shows')));
    });
  });

  group('a planned film that carries', () {
    final shape = filmShapeOf(_carried);

    test('given words alone, a part held in the words and alone, a becomes '
        'and an iris, then most of the film is words or parts alone and '
        'most changes carry', () {
      expect(shape.hasIdea && shape.hasActs, isTrue);
      expect(shape.alone, greaterThan(0.5));
      expect(shape.phone, lessThan(0.35));
      expect(shape.carryShare, greaterThanOrEqualTo(0.6));
      expect(shape.wholeFrameJoins, 0);
      expect(shape.grounds.every((g) => g.gap >= 15), isTrue);
    });

    test('given the same film at punchy, then nothing is left to fix', () {
      expect(shapeProblems(shape, pace: 'punchy').where((p) => p.fix), isEmpty);
    });
  });

  group('the limits', () {
    test('given a lit ground with close colours, then it is not flagged; '
        'a drift with the same colours is', () {
      String film(String pattern) =>
          '''
// Idea: x
// Act 1 "a" 0–4s: a
film "g"
  size 1080×1920
  ground $pattern #F7F6F3 #ECEAE4 speed 0.6
  scene "a" 4s
    camera
      at 0s turn 0° distance 20
      at 4s turn 20° distance 18
    phone home
''';
      bool faint(String pattern) => shapeProblems(
        filmShapeOf(film(pattern)),
      ).any((p) => p.message.contains('barely shows'));

      expect(faint('studio'), isFalse);
      expect(faint('drift'), isTrue);
    });

    test(
      'given each pace, then the longest average beat is 2.5, 4 and 6 s',
      () {
        expect(shapeBeatLimit('punchy'), 2.5);
        expect(shapeBeatLimit('steady'), 4);
        expect(shapeBeatLimit('calm'), 6);
        expect(shapeBeatLimit(null), 4);
      },
    );

    test('given a device showcase, then a phone leading most of the film is '
        'only something to look at', () {
      final shape = filmShapeOf(_template);
      final phone = shapeProblems(
        shape,
        style: 'device showcase',
      ).where((p) => p.message.startsWith('A phone is the subject'));
      expect(phone.single.fix, isFalse);
    });
  });

  group('the plan on the review page', () {
    test('given the remarks a script opens with, then the idea, the hook, '
        'the thread and the acts on the clock are read', () {
      final plan = reviewPlanOf(_carried);

      expect(plan.idea, 'money you share, without the awkward chat.');
      expect(plan.hook, startsWith('"Money, together." alone'));
      expect(plan.thread, startsWith('the code card'));
      expect(plan.acts, [
        (name: 'together', from: 0.0, to: 7.5),
        (name: 'wallet', from: 6.7, to: 15.7),
      ]);
    });

    test('given a script with no plan, then the plan is empty', () {
      final plan = reviewPlanOf(_template);
      expect(plan.idea, isEmpty);
      expect(plan.acts, isEmpty);
    });
  });

  group('the skill\'s worked examples', () {
    final techniques = File(
      '../skill/blaq-reel/TECHNIQUES.md',
    ).readAsStringSync();

    /// The plan and the script under [heading]: its first two code blocks.
    String example(String heading) {
      final at = techniques.indexOf(heading);
      final blocks = RegExp(
        r'```\n(.*?)```',
        dotAll: true,
      ).allMatches(techniques.substring(at)).take(2).map((m) => m.group(1)!);
      return blocks.join('\n');
    }

    for (final heading in ['### A words-led chain', '### A device-led film']) {
      test('given $heading, then it parses and nothing in its shape is '
          'left to fix at punchy: the examples agents copy pass review', () {
        final source = example(heading);
        expect(parseScript(source).errors, isEmpty);
        final shape = filmShapeOf(source);
        expect(
          shapeProblems(shape, pace: 'punchy').where((p) => p.fix),
          isEmpty,
        );
        expect(shape.carryShare, greaterThanOrEqualTo(0.6));
        expect(shape.centreGrows, lessThanOrEqualTo(2));
      });
    }

    test('given the scene-script guide\'s example, then it parses', () {
      final guide = File('../docs/scene-script.md').readAsStringSync();
      final first = RegExp(
        r'```\n(.*?)```',
        dotAll: true,
      ).firstMatch(guide)!.group(1)!;
      expect(parseScript(first).errors, isEmpty);
    });
  });

  group('a new formula', () {
    test('given seven scenes of the same length, then the beats are all '
        'alike: something to look at', () {
      final film = StringBuffer('film "even"\n  size 1080×1920\n');
      for (var i = 0; i < 7; i++) {
        film.write('''
  scene "s$i" 4s
    camera
      at 0s turn 0° distance 20
      at 4s turn 10° distance 18
    phone home
    text "Line $i."
      at 0s y -420

''');
      }
      final looks = shapeProblems(
        filmShapeOf('$film'),
      ).where((p) => !p.fix).map((p) => p.message);

      expect(
        looks,
        contains(startsWith('Beats are all about the same length')),
      );
    });

    test('given three parts that each go alone to the centre and grow, and '
        'one that a becomes brings in, then the move is counted three '
        'times: something to look at', () {
      String part(String type, double at, {String? becomes}) =>
          '''
      part $type
        alone at ${at}s for 0.4s place centre
        at ${at}s scale 180%
${becomes == null ? '' : '        becomes $becomes at ${at + 0.5}s for 0.8s\n'}''';
      final film = '''
film "lifts"
  size 1080×1920
  scene "a" 9s
    camera
      at 0s turn 0° distance 20
      at 9s turn 20° distance 18
    phone home
${part('AppCard', 1)}${part('GoalCard', 3)}${part('BudgetCard', 5, becomes: 'part-3')}${part('BillCard', 6)}''';
      final shape = filmShapeOf(film);

      expect(shape.centreGrows, 3);
      expect(
        shapeProblems(shape).map((p) => p.message),
        contains(startsWith('The same move 3 times')),
      );
    });
  });

  group('parts as subjects', () {
    test('given two cards of the same type alone one after the other, then '
        'they are two beats, not one', () {
      final shape = filmShapeOf('''
film "cards"
  size 1080×1920
  scene "a" 4s
    camera
      at 0s turn 0° distance 20
      at 4s turn 20° distance 18
    phone home
      hidden
      part AppCard
        alone at 0s for 0s until 2s
      part AppCard #2
        alone at 2s for 0s
''');

      expect(shape.beats, 2);
    });
  });

  group('a favourite move', () {
    test('given five parts that each go alone, then the technique is used '
        'five times: something to look at', () {
      final parts = [
        for (var k = 0; k < 5; k++)
          '      part Card$k\n        alone at ${k + 0.5}s for 0.4s\n',
      ].join();
      final shape = filmShapeOf('''
film "alone"
  size 1080×1920
  scene "a" 6s
    camera
      at 0s turn 0° distance 20
      at 6s turn 20° distance 18
    phone home
$parts''');

      expect(shape.techniques['a part alone'], 5);
      expect(
        shapeProblems(shape).map((p) => p.message),
        contains(startsWith('A part alone 5 times')),
      );
    });
  });
}
