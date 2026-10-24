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
}
