// The step 9 ideas: the cloud, loader and light reveals; the pour and rings
// joins; the set and stage grounds; parts converging on a hub and flowing
// through the mark; a drag; a phone's wireframe; a ribbon into a part; a
// logo docking into one and appearing from another layer; and a wipe from
// words.
import 'package:blaq_reel/doc.dart';
import 'package:blaq_reel/src/board/board.dart';
import 'package:blaq_reel/src/script/parser.dart';
import 'package:flutter_test/flutter_test.dart';

/// A scene holding [body] (indented under the scene), as a script.
String _scene(String body) =>
    'scene "s" 4s\n'
    '  size 1080×1920\n'
    '  fps 30\n'
    '${body.split('\n').map((l) => '  $l').join('\n')}\n';

/// A film of two scenes, [a] and [b] (each indented under its scene),
/// joined by [join].
String _film(String a, String join, String b) {
  String indent(String body) =>
      body.split('\n').map((l) => '    $l').join('\n');
  return 'film "f"\n'
      '  size 1080×1920\n'
      '  fps 30\n'
      '  scene "a" 2s\n'
      '${indent(a)}\n'
      '\n'
      '  $join\n'
      '\n'
      '  scene "b" 2s\n'
      '${indent(b)}\n';
}

/// The messages [source] is told, warnings and errors, one a line.
String _said(String source) =>
    [for (final d in parseScript(source).diagnostics) d.message].join('\n');

SceneDoc _read(String body) => sceneFromScript(_scene(body));

void main() {
  group('converge on', () {
    test('parts on hidden phones each take their own place round the hub', () {
      // Given three parts on hidden phones converging on one hub
      final s = _read('''
phone wallet-detail
  part _BalanceCard
    kind card
phone wallet-detail
  id two
  hidden
  part _NeedsYou
    kind card
    converge on part-0 at 0.5s for 0.9s
phone budgets
  hidden
  part AppCard
    kind card
    converge on part-0 at 0.6s for 0.9s
phone goals
  hidden
  part _LeadGoalCard
    kind card
    converge on part-0 at 0.7s for 0.9s''');

      // When the scene is evaluated once they have settled
      final parts = evaluate(s, 3).parts;

      // Then each has its own place among the three
      final places = [
        for (final p in parts.skip(1)) (p.converging!.i, p.converging!.count),
      ];
      expect(places, [(0, 3), (1, 3), (2, 3)]);
    });

    test('the places survive the scene read back from JSON', () {
      // Given the scene written as JSON and read back, as a render reads it
      final s = _read('''
phone wallet-detail
  part _BalanceCard
    kind card
phone budgets
  hidden
  part AppCard
    kind card
    converge on part-0 at 0.6s for 0.9s
phone goals
  hidden
  part _LeadGoalCard
    kind card
    converge on part-0 at 0.7s for 0.9s''');
      final back = SceneDoc.fromJson(s.toJson());

      // When it is evaluated
      final parts = evaluate(back, 3).parts;

      // Then the parts still have their own places
      expect([for (final p in parts.skip(1)) p.converging!.i], [0, 1]);
    });

    test('each phone\'s own view gives a part the same place', () {
      // Given three parts on three phones converging on a fourth's part
      final s = _read('''
phone wallet-detail
  part _BalanceCard
    kind card
phone wallet-detail
  id two
  hidden
  part _NeedsYou
    kind card
    converge on part-0 at 0.5s for 0.9s
phone budgets
  hidden
  part AppCard
    kind card
    converge on part-0 at 0.6s for 0.9s
phone goals
  hidden
  part _LeadGoalCard
    kind card
    converge on part-0 at 0.7s for 0.9s''');

      // When each phone's view of it is evaluated, as each phone's stage
      // draws it
      final places = [
        for (final phone in s.phones.skip(1))
          evaluate(s.view(phone), 3).parts.single.converging,
      ];

      // Then each part keeps its own place among all three
      expect(
        [for (final c in places) (c!.i, c.count)],
        [(0, 3), (1, 3), (2, 3)],
      );
    });
  });

  group('words', () {
    test('given a cloud, then each line flies past in turn and the last '
        'one stays sharp', () {
      // Given a cloud of three lines, 0.45 s apart
      // When each is placed well after it set off
      final first = cloudAt(0, 3, 3, 0.45);
      final last = cloudAt(2, 3, 3, 0.45);

      // Then the first has flown on past the eye and the last stopped
      // sharp in the middle
      expect(first, greaterThan(1));
      expect(last, 0.5);
      expect(cloudAt(1, 3, 0, 0.45), lessThan(0));
    });

    test('given a loader, then the letters start once the squares have '
        'bounced, one after another', () {
      // Given a loader reveal of three letters
      final starts = unitStarts(WordReveal.loader, ['R', 'e', 'a'], 0.03);

      // Then the first starts as the bounce ends, the rest each a step on
      expect(starts[0], loaderBounce);
      expect(starts[2], closeTo(loaderBounce + 0.06, 1e-9));
    });

    test('given a light, then the words nearest where it lands open first', () {
      // Given units across a line, the light landing in its middle
      final starts = lightStarts([0, 50, 100], 50, 50);

      // Then the middle opens as the light lands and the ends after it
      expect(starts[1], lightFall);
      expect(starts[0], greaterThan(starts[1]));
      expect(starts[0], starts[2]);
    });

    test('given a second light in a film, then the script warns', () {
      // Given a film whose two scenes both open on a light
      final said = _said(
        _film(
          'phone home\ntext "One"\n  reveal light',
          'cut',
          'phone home\ntext "Two"\n  reveal light',
        ),
      );

      // Then it says a light leads in once
      expect(said, contains('A light leads in once a film'));
    });
  });

  group('joins', () {
    test('given a pour with its colours, then they are kept through the '
        'script and the opening carries them', () {
      // Given a film joined by a pour with three colours
      final source = _film(
        'phone home',
        'pour right #FFD97A #F5C842 #B07D00 for 0.8s',
        'phone home',
      );

      // When it is read, written and read again
      final film = filmFromScript(filmToScript(filmFromScript(source)));

      // Then the join keeps its way and colours, and the next scene opens
      // with them half way through
      final join = film.joins.single;
      expect(join.kind, JoinKind.pour);
      expect(join.colours, [0xFFFFD97A, 0xFFF5C842, 0xFFB07D00]);
      final mid = evaluateFilm(film, 1.6);
      final b = mid.scenes.firstWhere((x) => x.index == 1);
      expect(b.opening!.kind, JoinKind.pour);
      expect(b.opening!.colours, join.colours);
    });

    test('given rings, then the next scene rides in tilted and lands '
        'straight', () {
      // Given a film joined by rings
      final film = filmFromScript(
        _film('phone home', 'rings left for 0.8s', 'phone home'),
      );

      // When it is evaluated as the join starts and once it is over
      final early = evaluateFilm(
        film,
        1.25,
      ).scenes.firstWhere((x) => x.index == 1);
      final late = evaluateFilm(
        film,
        2.5,
      ).scenes.firstWhere((x) => x.index == 1);

      // Then it is turned at first and straight at the end
      expect(early.turn.abs(), greaterThan(ringsTilt / 2));
      expect(late.turn, 0);
    });

    test('given a wipe from words, then it reads; from nothing, it warns', () {
      // Given a wipe from the words of the scene before, and one from an
      // id that scene lacks
      final ok = _said(
        _film(
          'phone home\ntext "Who paid ✦ who owes"',
          'wipe star from text-0 for 0.9s',
          'phone home',
        ),
      );
      final missing = _said(
        _film(
          'phone home\ntext "Who paid"',
          'wipe star from text-4 for 0.9s',
          'phone home',
        ),
      );

      // Then the first says nothing and the second names what is missing
      expect(ok, isEmpty);
      expect(missing, contains('The scene before has nothing called “text-4”'));
    });
  });

  group('grounds', () {
    test('given the set and the stage, then both are patterns', () {
      // Given the two new pattern names
      // Then each reads as a moving ground
      expect(GroundPattern.values.length, 22);
      for (final p in ['set', 'stage']) {
        final doc = parseScript(
          _scene(
            'ground $p #F6EEDD #EADBB9 #FFD97A #C99A1E #FFF6DC\n'
            'phone home',
          ),
        );
        expect(doc.errors, isEmpty, reason: p);
      }
    });
  });

  group('the phone and its parts', () {
    test('given a wireframe with an until, then the screen goes and comes '
        'back', () {
      // Given a phone that becomes its blueprint and comes back
      final s = _read('phone home\n  wireframe at 1s for 0.8s until 2.5s');

      // When it is evaluated before, during and after
      // Then the blueprint is none, then all, then none
      expect(evaluate(s, 0.5).wire, 0);
      expect(evaluate(s, 2).wire, 1);
      expect(evaluate(s, 3.9).wire, 0);
    });

    test(
      'given a drag, then it reads as a becoming carried by the pointer',
      () {
        // Given a part that becomes another as a drag
        final s = _read('''
phone invite-partner
  part AppCard
    becomes part-1 at 1s for 1.2s as drag
phone join-request
  part AppCard''');

        // Then its becoming is a drag and survives the script
        expect(s.parts.first.becomes!.style, BecomeStyle.drag);
        expect(sceneToScript(s), contains('as drag'));
      },
    );

    test('given a part flowing into the mark, then it reaches the mark and '
        'its line draws only while it goes', () {
      // Given a part flowing into a logo at 0.5 s for 0.8 s
      final s = _read('''
logo mark
phone receipt-review
  hidden
  part ScanPhoto
    flows into text-0 at 0.5s for 0.8s''');

      // When it is evaluated as it goes and after
      final going = evaluate(s, 0.9).parts.single.flowing!;
      final done = evaluate(s, 3).parts.single.flowing!;

      // Then it is on its way with its line, then in, with none
      expect(going.into, 'text-0');
      expect(going.k, inExclusiveRange(0, 1));
      expect(going.line, isTrue);
      expect(done.k, 1);
      expect(done.line, isFalse);
    });

    test('given converge and flows naming nothing, then each warns', () {
      // Given a part converging on no part and one flowing into no layer
      final said = _said(
        _scene('''
phone home
  part AppCard
    converge on part-7 at 0.5s
  part B
    flows into text-3 at 0.5s'''),
      );

      // Then both name the missing id
      expect(said, contains('Nothing here is called “part-7”'));
      expect(said, contains('Nothing here is called “text-3”'));
    });
  });

  group('fading in', () {
    test('given a phone fading in, then its lifted parts fade in with it', () {
      // Given a phone at no opacity until 1 s, in by 2 s, with a part
      final s = _read('''
phone splash
  at 0s opacity 0%
  at 1s opacity 0%
  at 2s opacity 100%
  part KhumioMark
    kind card''');

      // When it is evaluated before, during and after the fade
      double shows(double t) => evaluate(s, t).parts.single.pose.opacity;

      // Then the part shows nothing, then some, then all
      expect(shows(0.5), 0);
      expect(shows(1.5), inExclusiveRange(0, 1));
      expect(shows(3), 1);
    });

    test('given a ribbon into a part, then it lies on it a moment and then '
        'fades into it', () {
      // Given a ribbon going into a part at 1 s for 0.8 s
      const into = TargetClip(target: 'part-0', at: 1, length: 0.8);

      // Then it is all there as it lands and through its rest, then gone
      expect(into.goneAt(1.8), 0);
      expect(into.goneAt(1.8 + TargetClip.handRest), 0);
      expect(
        into.goneAt(1.8 + TargetClip.handRest + TargetClip.handOff),
        closeTo(1, 1e-9),
      );
    });
  });

  group('over the frame', () {
    test('given a ribbon into a part and a logo docking into one, then '
        'both name their part, and a missing one warns', () {
      // Given a ribbon and a logo going into the phone's part
      final s = _read('''
ribbon
  into part-0 at 1s
logo mark
  dock into part-0 at 0.7s for 0.9s
phone home
  part AppProgressBar''');

      // Then each keeps its part and its time
      expect(s.texts[0].into!.target, 'part-0');
      expect(s.texts[1].dock!.target, 'part-0');
      expect(s.texts[1].dock!.length, 0.9);

      // And a ribbon into a part that is not there warns
      expect(
        _said(_scene('ribbon\n  into part-5 at 1s\nphone home')),
        contains('No part here is called “part-5”'),
      );
    });

    test('given a logo appearing from an icon, then it keeps the layer it '
        'grows from, and with none it warns', () {
      // Given a check, and the mark growing out of it
      final s = _read('''
icon check
  shows from 0s to 1s
logo mark
  appear from text-0 at 0.85s
phone home''');

      // Then the logo grows from the icon
      expect(s.texts[1].appearFrom, 'text-0');
      expect(sceneToScript(s), contains('appear from text-0 at 0.85s'));

      // And an appear from with no layer warns
      expect(
        _said(_scene('logo mark\n  appear from at 0.5s\nphone home')),
        contains('“appear from” names the layer'),
      );
    });

    test('given a ribbon and a docking logo over the phone, then the '
        'storyboard does not ask to move them off it', () {
      // Given layers that are meant to lie on the phone's parts
      final b = boardOf(
        _scene('''
ribbon
  size 40
  into part-0 at 1s
logo mark
  size 220
  dock into part-0 at 0.7s
phone home
  part AppProgressBar'''),
      );

      // Then no problem says they cover the screen
      expect(
        b.problems.where((p) => p.message.contains('covers the phone')),
        isEmpty,
      );
    });
  });

  group('a swap that stays', () {
    test('given a swap with then stay, then it goes through its words once '
        'and holds the last, and the script keeps it', () {
      // Given three words swapping 1 s apart, staying on the last
      final s = _read('''
phone home
text "{Say it|Snap it|Type it}."
  swap each 1s at 1s then stay''');

      // Then the look stays and the script writes it back
      expect(s.texts.single.words.swapOnce, isTrue);
      expect(sceneToScript(s), contains('swap each 1s at 1s then stay'));

      // And past the last word it holds there, where a loop goes round
      expect(swapAt(5, 1, 3, once: true).to, 2);
      expect(swapAt(5, 1, 3).to, isNot(2));
    });
  });
}
