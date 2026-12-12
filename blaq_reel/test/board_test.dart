import 'dart:io';

import 'package:blaq_reel/src/board/board.dart';
import 'package:blaq_reel/src/board/board_page.dart';
import 'package:flutter_test/flutter_test.dart';

const _film = '''
film "promo"
  size 1080×1920
  fps 30
  ground #F4F1EA #E4DED2
  title "Share a wallet.\\nThen just {say it}."
    shows from 0.4s to 3s
    at 0s y -350
  voice "Say what you spent." at 1s
  voice "Snap the slip." at 10.5s
  export
    format 9:16
    format 16:9
      scene "say-it" scale 160%
    output film

  scene "say-it" 10s
    camera
      at 0s turn 28° tilt 14° distance 31 fov 35° aim x 0 aim y 0.3
      at 0.5s turn 26° tilt 14° distance 31 fov 35° aim x 0 aim y 0.3
      at 4s turn 0° tilt 0° distance 23 fov 35° aim x 0 aim y 0.8
      at 10s turn 0° tilt 0° distance 23 fov 35° aim x 0 aim y 0.8
    phone say-it
      type "Coffee forty rand" at 4.5s for 2s
      part AppCard
        lift at 6s
    cue sound key at 4.5s

  crossfade for 1s

  scene "receipt" 6s
    camera
      at 0s turn 0° tilt 0° distance 23
    phone receipt
''';

void main() {
  group('the shots', () {
    test('given camera keys at 0.5 s, 4 s and 10 s, then the scene is cut '
        'at 4 s only, a stretch under 1.2 s joining the next', () {
      final board = boardOf(_film);
      final first = board.shots.where((s) => s.scene == 0).toList();
      expect(first.length, 2);
      expect(first[0].from, 0);
      expect(first[0].to, 4);
      expect(first[1].to, 10);
    });

    test('given a crossfade of 1 s, then the next scene starts 1 s before '
        'the first ends, and the film runs 15 s', () {
      final board = boardOf(_film);
      final receipt = board.shots.firstWhere((s) => s.scene == 1);
      expect(receipt.from, 9);
      expect(board.duration, 15);
      expect(board.shots[1].then, 'Crossfade 1s');
    });
  });

  group('what happens', () {
    test('given a push in with a turn, then the camera says so', () {
      final shot = boardOf(_film).shots.first;
      expect(shot.camera, contains('Push in, distance 31 → 23'));
      expect(shot.camera, contains('Turn 28° → 0°'));
      expect(shot.move, 'push');
    });

    test('given typing and a lift, then the shot lists both in time order, '
        'and a shot where nothing acts lists nothing', () {
      final shots = boardOf(_film).shots;
      expect(shots[1].actions, [
        '“Coffee forty rand” typed into speech',
        'AppCard lifts off the screen',
      ]);
      expect(shots[0].actions, isEmpty);
      expect(shots[2].actions, isEmpty);
    });

    test('given voice lines and cues on the film\'s clock, then each lands '
        'on the shot it starts in', () {
      final shots = boardOf(_film).shots;
      expect(shots[0].voice, ['Say what you spent.']);
      expect(shots[1].sounds, ['key']);
      expect(shots[2].voice, ['Snap the slip.']);
    });

    test('given a title over the opening, then the first shot shows it and '
        'draws it with its accent marked', () {
      final shot = boardOf(_film).shots.first;
      expect(shot.words, ['Share a wallet. Then just say it.']);
      expect(shot.drawn.single.text, contains('{say it}'));
    });
  });

  group('the sketch', () {
    test('given a camera 23 units away, then the phone is 8.76 / (2 · 23 · '
        'tan 17.5°) of the frame tall, aimed above so it sits low', () {
      final phone = boardOf(_film).shots[1].phones.single;
      expect(phone.screen, 'say-it');
      expect(phone.height, closeTo(0.604, 0.002));
      expect(phone.y, greaterThan(0.5));
    });
  });

  group('the page', () {
    test('given a narrow window, then the player takes its size from the '
        'width, so nothing pushes the page wider than the window', () {
      final page = boardPage(boardOf(_film), app: 'Khumio');
      expect(page, contains('grid-template-columns:minmax(0,1fr);gap:26px'));
      expect(
        page,
        contains('width:min(100%,calc(min(64vh,720px)*var(--ar,1.778)))'),
      );
      expect(
        page,
        contains("frame.style.setProperty('--ar', shape.width / shape.height)"),
      );
      expect(page, isNot(contains('.pv .frame{height:')));
    });
  });

  group('the shapes', () {
    test('given formats 9:16 and 16:9 with a nudge, then the board shows '
        'the film\'s own shape and 16:9 with its nudge', () {
      final shapes = boardOf(_film).shapes;
      expect(shapes.map((s) => s.name), ['9:16', '16:9']);
      expect(shapes[1].nudges['say-it']?.scale, 1.6);
    });
  });

  group('the page', () {
    test('given a board, then the page holds its data whole and no word of '
        'it can close the script', () {
      final board = boardOf(_film.replaceFirst('Coffee', '</script>Coffee'));
      final page = boardPage(board, app: 'Khumio');
      expect(page, contains('<title>Promo storyboard</title>'));
      expect(page, contains('Khumio'));
      expect(page, isNot(contains('</script>Coffee')));
      expect(page, contains(r'<\/script>Coffee'));
    });

    test('given a board, then the page carries the script whole for the '
        'player: the film, its scenes with their lines, a size as [w, h], '
        'and where each scene starts', () {
      final json = boardOf(_film).toJson();
      final script = json['script']! as Map<String, Object?>;
      expect(script['f'], 'film');
      final lines = (script['c']! as List).cast<Map<String, Object?>>();
      final size = lines.firstWhere((l) => l['f'] == 'size');
      expect((size['v']! as Map)['size'], [1080, 1920]);
      final scenes = lines.where((l) => l['f'] == 'scene').toList();
      expect(scenes.length, 2);
      final phone = (scenes.first['c']! as List)
          .cast<Map<String, Object?>>()
          .firstWhere((l) => l['f'] == 'phone');
      final type = (phone['c']! as List).cast<Map<String, Object?>>().first;
      expect(type['f'], 'type');
      expect((type['v']! as Map)['text'], 'Coffee forty rand');
      expect(json['starts'], [0, 9]);
    });

    test('given screen sketches, then the page draws from them, and words '
        'in a sketch cannot close the script either', () {
      final page = boardPage(
        boardOf(_film),
        app: 'Khumio',
        screens: {
          'screens': {
            'say-it': {
              'blocks': [
                {'kind': 'top', 'title': '</script>Say it'},
              ],
            },
          },
        },
      );
      expect(page, contains(r'<\/script>Say it'));
      expect(page, isNot(contains('</script>Say it')));
    });

    test('given a script with an error, then reading it names the line', () {
      expect(
        () => boardOf('film "x"\n  scene "a" 2s\n    phone\n'),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('the check', () {
    // The film with no nudge in 16:9, so its title stays in that frame.
    final calm = _film.replaceFirst(
      'scene "say-it" scale 160%',
      'scene "say-it" scale 100%',
    );
    const screens = {
      'screens': {
        'say-it': {
          'blocks': [
            {'kind': 'top', 'title': 'Say it'},
            {'kind': 'field', 'seam': 'speech', 'placeholder': 'Listening'},
            {'kind': 'card', 'id': 'AppCard', 'title': 'Records'},
          ],
        },
        'receipt': {
          'blocks': [
            {'kind': 'top', 'title': 'Document read'},
          ],
        },
      },
    };

    test('given a film whose actions all land, then the check finds '
        'nothing to fix', () {
      final board = boardOf(calm, screens: screens);
      expect(board.problems.where((p) => p.fix), isEmpty);
      // The receipt does nothing: a thing to look at. The opening does
      // nothing either, but it holds the title, which the skill allows.
      expect(board.problems.map((p) => p.shot), [2]);
      expect(
        board.problems.every(
          (p) => !p.fix && p.message.startsWith('Nothing happens in the app'),
        ),
        isTrue,
      );
    });

    test('given typing into a seam the screen has no field for, a tap on '
        'a widget it does not have, a lift of a part with no block and a '
        'scroll up from the top, then each is to fix, on its shot', () {
      final film = calm
          .replaceFirst(
            'type "Coffee forty rand" at 4.5s for 2s',
            'type "Coffee forty rand" into budgets at 4.5s for 2s\n'
                '      tap "Approve" at 5s for 0.3s\n'
                '      scroll by -220 at 7s for 1s',
          )
          .replaceFirst('part AppCard', 'part _BalanceCard');
      final fix = boardOf(
        film,
        screens: screens,
      ).problems.where((p) => p.fix).toList();
      expect(fix.map((p) => p.shot).toSet(), {1});
      final said = fix.map((p) => p.message).join('\n');
      expect(said, contains('Typing into the "budgets" seam'));
      expect(said, contains('tap "Approve"'));
      expect(said, contains('_BalanceCard lifts'));
      expect(said, contains('scroll -220'));
    });

    test('given a title nudged to 160 % in 16:9, then it runs off that '
        'frame, and only that one', () {
      final fix = boardOf(
        _film,
        screens: screens,
      ).problems.where((p) => p.fix).toList();
      expect(fix, isNotEmpty);
      expect(fix.every((p) => p.message.contains('in 16:9')), isTrue);
      expect(fix.first.message, contains('runs off the frame'));
    });

    test('given a bold line one reckoning wraps and the other does not, '
        'near the top, then it is a thing to look at, not to fix', () {
      // Trial 5: "Spend. Say it. Done." at 52, y -460, fitted on one line
      // in the render; the wide reckoning wrapped it off the top.
      final film = calm.replaceFirst(
        'title "Share a wallet.\\nThen just {say it}."\n'
            '    shows from 0.4s to 3s\n'
            '    at 0s y -350',
        'title "Spend. Say it. {Done.}"\n'
            '    size 52\n'
            '    shows from 0.4s to 3s\n'
            '    at 0s y -460',
      );
      final problems = boardOf(film, screens: screens).problems;
      // In 9:16 (the 16:9 frame has the scene at 160 %).
      final words = problems.where(
        (p) => p.message.contains('Spend.') && !p.message.contains('16:9'),
      );
      expect(words.single.fix, isFalse);
      expect(words.single.message, contains('may run off the frame'));
    });

    test('given a line too wide even read narrowly, at the top, then it '
        'runs off the frame, to fix', () {
      final film = calm.replaceFirst(
        'title "Share a wallet.\\nThen just {say it}."\n'
            '    shows from 0.4s to 3s\n'
            '    at 0s y -350',
        'title "Spend. Say it. {Done.}"\n'
            '    size 90\n'
            '    shows from 0.4s to 3s\n'
            '    at 0s y -460',
      );
      final problems = boardOf(film, screens: screens).problems;
      final words = problems.where((p) => p.message.contains('Spend.'));
      expect(words.first.fix, isTrue);
      expect(words.first.message, contains('runs off the frame'));
    });

    test('given letters of every width, then a full stop and a space reckon '
        'narrower than an m', () {
      expect(letterEms('m'), greaterThan(letterEms('n')));
      expect(letterEms('. '), lessThan(letterEms('nn')));
      expect(letterEms('Spend. Say it. Done.'), closeTo(9.39, 0.01));
    });

    test('given the camera aimed far from the phone, then the phone is out '
        'of the frame', () {
      final film = calm.replaceFirst(
        'at 4s turn 0° tilt 0° distance 23 fov 35° aim x 0 aim y 0.8',
        'at 4s turn 0° tilt 0° distance 23 fov 35° aim x 12 aim y 0.8',
      );
      final said = boardOf(
        film,
        screens: screens,
      ).problems.map((p) => p.message).join('\n');
      expect(said, contains('is mostly out of the frame'));
    });
  });

  group('the music', () {
    test('given the way to the app\'s folder, then the page plays the film\'s '
        'music from there', () {
      final page = boardPage(
        boardOf(
          _film.replaceFirst(
            '  export',
            '  music "app_reels/music/bed.m4a"\n    fade out 2s\n  export',
          ),
        ),
        app: 'Khumio',
        root: '../../../',
      );
      expect(page, contains('const ROOT = "../../../";'));
      expect(page, contains('app_reels/music/bed.m4a'));
    });
  });

  group('the check, from runs', () {
    const off = '''
scene "a" 3s
  camera
    at 0s turn 0° tilt 0° distance 26 fov 35° aim x 0 aim y 0
  text "Words"
    at 0s y -300
  phone home
    at 0s x 2000
    tap "Go" at 1s for 0.3s
  phone home
    tap "Go" at 1s for 0.3s
''';

    test('given a phone far out of the frame, then it is to fix; faded out '
        'to nothing, it is not looked at', () {
      bool flagged(String film) => boardOf(film).problems.any(
        (p) =>
            p.message.startsWith('The phone home is mostly out of the frame'),
      );
      expect(flagged(off), isTrue);
      expect(
        flagged(off.replaceFirst('at 0s x 2000', 'at 0s x 2000 opacity 0%')),
        isFalse,
      );
    });

    test('given two phones on top of each other, then it is a look; set '
        'apart, it is not', () {
      const two = '''
scene "a" 3s
  camera
    at 0s turn 0° tilt 0° distance 26 fov 35° aim x 0 aim y 0
  phone home
    at 0s x 40
    tap "Go" at 1s for 0.3s
  phone plans
    at 0s x -40
    tap "Go" at 1s for 0.3s
''';
      bool flagged(String film) => boardOf(film).problems.any(
        (p) => !p.fix && p.message.startsWith('Two phones overlap'),
      );
      expect(flagged(two), isTrue);
      expect(
        flagged(
          two.replaceFirst('x 40', 'x 260').replaceFirst('x -40', 'x -260'),
        ),
        isFalse,
      );
    });

    test('given a part shown alone with no scale, then it is a look; scaled, '
        'it is not', () {
      const alone = '''
scene "a" 3s
  camera
    at 0s turn 0° tilt 0° distance 26 fov 35° aim x 0 aim y 0
  phone bill
    part BillCard
      alone at 1s place centre
    tap "Pay" at 0.5s for 0.3s
''';
      bool flagged(String film) => boardOf(film).problems.any(
        (p) => !p.fix && p.message.startsWith('BillCard is shown alone'),
      );
      expect(flagged(alone), isTrue);
      expect(
        flagged(
          alone.replaceFirst(
            '      alone at 1s place centre',
            '      alone at 1s place centre\n      at 1.2s scale 280%',
          ),
        ),
        isFalse,
      );
    });

    test('given typing that starts in one shot and runs on into the next, '
        'then the next is not flagged for doing nothing', () {
      const film = '''
scene "a" 4s
  camera
    at 0s turn 0° tilt 0° distance 26 fov 35° aim x 0 aim y 0
    at 2s turn 10° tilt 0° distance 20 fov 35° aim x 0 aim y 0
  phone home
    type "Coffee forty" into speech at 1s for 2.5s
''';
      final board = boardOf(film);
      expect(board.shots.length, greaterThan(1));
      for (var k = 0; k < board.shots.length; k++) {
        expect(board.shots[k].actions, isNotEmpty, reason: 'shot $k');
      }
    });
  });

  test('given a film of two scenes joined by a crossfade, then each '
      'action\'s moment is on the film\'s clock: just into a tap, at the '
      'end of typing', () {
    const film = '''
film "f"
  size 1080×1920
  fps 30
  scene "a" 4s
    phone home
      tap "Go" at 1s for 0.3s
  crossfade for 0.5s
  scene "b" 3s
    phone home
      type "Coffee" into speech at 0.5s for 1s
      pulse "Total" at 2s for 0.6s
''';
    // Scene b starts at 4 - 0.5 = 3.5 s.
    expect(actionMoments(film), [1.1, 4.95, 5.86]);
  });

  group('joins in the script\'s order', () {
    // Scene "a" ends in a cut (no join line); the blur hands "b" to "c".
    const film = '''
film "joins"
  size 1080×1920
  scene "a" 4s
    camera
      at 0s turn 0° tilt 0° distance 23
    phone a
  scene "b" 5s
    camera
      at 0s turn 0° tilt 0° distance 23
    phone b
      tap "Pay" at 1s for 0.3s
  blur for 1s
  scene "c" 6s
    camera
      at 0s turn 0° tilt 0° distance 23
    phone c
''';

    test(
      'given no join after the first scene and a blur after the second, '
      'then the blur overlaps the second and third, as the film plays it',
      () {
        final board = boardOf(film);

        expect(board.starts, [0, 4, 8]);
        expect(board.duration, 14);
        expect(
          board.shots.where((s) => s.then != null).map((s) => s.sceneName),
          ['b'],
        );
      },
    );

    test('given the same film, then a tap in the second scene is drawn '
        'at its time on the film\'s clock', () {
      expect(actionMoments(film), [5.1]);
    });
  });

  group('phones turned edge-on', () {
    test('given the tunnel recipe from TECHNIQUES.md, its walls laid along '
        'the tunnel, then the check finds nothing to fix: walls out at the '
        'edges and words in the hole are the recipe', () {
      final techniques = File(
        '../skill/blaq-reel/TECHNIQUES.md',
      ).readAsStringSync();
      final at = techniques.indexOf('**Phones line a tunnel**');
      final lines = RegExp(
        r'```\n(.*?)```',
        dotAll: true,
      ).firstMatch(techniques.substring(at))!.group(1)!;
      final film =
          'film "tunnel"\n  size 1080×1920\n  scene "tunnel" 4.5s\n'
          '${lines.trimRight().split('\n').map((l) => '    $l').join('\n')}\n';

      final board = boardOf(film);

      expect(board.problems.where((p) => p.fix), isEmpty);
    });

    test('given a phone facing the camera far off to one side, then it is '
        'still out of the frame', () {
      final board = boardOf('''
film "off"
  size 1080×1920
  scene "off" 3s
    camera
      at 0s turn 0° tilt 0° distance 23
    phone home
      at 0s x 2400
      tap "Pay" at 1s for 0.3s
''');

      expect(
        board.problems.map((p) => p.message),
        contains(startsWith('The phone home is mostly out of the frame')),
      );
    });
  });

  group('words and phones at the same moment', () {
    bool covers(Board b) =>
        b.problems.any((p) => p.message.contains('covers the phone'));

    test('given words in the middle that go before the phone rises into '
        'their place, then they do not cover it', () {
      final board = boardOf('''
film "rise"
  size 1080×1920
  scene "rise" 4s
    camera
      at 0s turn 0° tilt 0° distance 23
    phone home
      at 0s y 1600
      at 1.6s y 1600
      at 2.4s y 0 ease cinematic
      tap "Pay" at 3s for 0.3s
    text "Words first."
      size 64
      shows from 0.2s to 1.5s
''');

      expect(covers(board), isFalse);
    });

    test('given the same words still showing as the phone arrives, then they '
        'cover it', () {
      final board = boardOf('''
film "rise"
  size 1080×1920
  scene "rise" 4s
    camera
      at 0s turn 0° tilt 0° distance 23
    phone home
      at 0s y 1600
      at 1.6s y 1600
      at 2.4s y 0 ease cinematic
      tap "Pay" at 3s for 0.3s
    text "Words first."
      size 64
''');

      expect(covers(board), isTrue);
    });

    test('given words over a phone whose part has gone alone, then the '
        'faded phone is not covered', () {
      final board = boardOf('''
film "alone"
  size 1080×1920
  scene "alone" 4s
    camera
      at 0s turn 0° tilt 0° distance 23
    phone home
      part AppCard
        alone at 0.5s for 0.4s
      tap "Pay" at 0.2s for 0.2s
    text "Just the card."
      size 64
      shows from 1.2s
''');

      expect(covers(board), isFalse);
    });
  });

  group('a part alone, framed by the camera', () {
    String film(String camera) =>
        '''
film "alone"
  size 1080×1920
  scene "alone" 4s
    camera
      at 0s turn 0° tilt 0° distance 23
$camera    phone home
      part AppCard
        alone at 0.5s for 0.4s
      tap "Pay" at 0.2s for 0.2s
''';
    bool small(Board b) =>
        b.problems.any((p) => p.message.contains('shown alone at its size'));

    test('given a part alone at its size, then it is something to look at', () {
      expect(small(boardOf(film(''))), isTrue);
    });

    test('given the camera going into it, then it is framed, not small', () {
      expect(
        small(boardOf(film('      into part-0 at 0.9s for 0.8s\n'))),
        isFalse,
      );
    });
  });
}
