import 'package:blaq_reel/doc.dart';
import 'package:blaq_reel/src/script/parser.dart';
import 'package:flutter_test/flutter_test.dart';

SceneDoc _scene(
  String name, {
  CameraLayer? camera,
  PhoneLayer? phone,
  List<PhoneLayer> more = const [],
  List<PartLayer> parts = const [],
  List<TextLayer> texts = const [],
}) => SceneDoc(
  name: name,
  width: 1080,
  height: 1920,
  fps: 30,
  duration: 6,
  camera: camera ?? CameraLayer(),
  phone: phone ?? PhoneLayer(screen: 'home'),
  morePhones: [...more],
  parts: [...parts],
  texts: [...texts],
);

void main() {
  group('a whip', () {
    test('given a whip left, then both scenes travel left, smeared most '
        'as they pass fastest, and are sharp at its ends', () {
      final f = FilmDoc(
        name: 'f',
        width: 1080,
        height: 1920,
        fps: 30,
        scenes: [_scene('a'), _scene('b')],
        joins: [SceneJoin(kind: JoinKind.whip, length: 0.5)],
      );
      final start = f.startFrame(1), k = f.joinFrames(0);
      final mid = evaluateFilm(f, (start + (k - 1) / 2) / 30);
      expect(mid.show(0)!.dx, lessThan(0));
      expect(mid.show(1)!.dx, greaterThan(-1));
      expect(mid.show(0)!.smear.dx, closeTo(46, 1));
      expect(evaluateFilm(f, start / 30).show(0)!.smear.dx, 0);
    });
  });

  group('the camera flying between phones', () {
    test('given into phone-1 then into phone-2, then the camera ends facing '
        'the second, whichever phone\'s view works it out', () {
      final s = _scene(
        'fly',
        camera: CameraLayer(
          screen: const [
            ScreenMove(
              kind: ScreenMoveKind.into,
              at: 1,
              length: 1,
              target: 'phone-1',
            ),
            ScreenMove(
              kind: ScreenMoveKind.into,
              at: 3,
              length: 1,
              target: 'phone-2',
            ),
          ],
        ),
        more: [
          PhoneLayer(
            screen: 'goals',
            id: 'phone-1',
            tracks: {Prop.x: PropTrack(Prop.x)..keys.add(DocKey(0, -500))},
          ),
          PhoneLayer(
            screen: 'budgets',
            id: 'phone-2',
            tracks: {Prop.x: PropTrack(Prop.x)..keys.add(DocKey(0, 500))},
          ),
        ],
      );
      expect(evaluate(s, 2.5).camera.targetX, closeTo(-5, 1e-9));
      final end = evaluate(s, 5).camera;
      expect(end.targetX, closeTo(5, 1e-9));
      // Half way between them, it is between them: it flew from the first.
      expect(evaluate(s, 3.5).camera.targetX, inExclusiveRange(-5, 5));
      // The second phone's own view has the same camera.
      final view = s.view(s.phones[2], words: false);
      expect(evaluate(view, 5).camera.targetX, closeTo(end.targetX, 1e-9));
      expect(evaluate(view, 5).camera.distance, closeTo(end.distance, 1e-9));
    });
  });

  group('words that push', () {
    test('given words that push 120 while they show, then the phones move '
        'down by as much and come back after', () {
      final s = _scene(
        'push',
        texts: [
          TextLayer(id: 'text-0', text: 'Saved.', from: 1, to: 3, push: 120),
        ],
      );
      expect(evaluate(s, 0.5).phone.y, 0);
      expect(evaluate(s, 2).phone.y, 120);
      expect(evaluate(s, 4).phone.y, 0);
    });
  });

  group('a carousel', () {
    test('given four parts on a carousel, then they spread round the ring '
        'and settle back at its end', () {
      final s = _scene(
        'carousel',
        phone: PhoneLayer(
          screen: 'home',
          groups: const [GroupMove(kind: GroupKind.carousel, at: 1, length: 4)],
        ),
        parts: [
          for (var i = 0; i < 4; i++)
            PartLayer(id: 'part-$i', type: 'Chip', index: i),
        ],
      );
      final on = evaluate(s, 2.5).parts;
      expect(on.every((p) => p.ring?.weight == 1), isTrue);
      // A quarter of the ring apart.
      final a = on[0].ring!, b = on[2].ring!;
      expect(a.x, closeTo(-b.x, 1e-6));
      expect(a.z, closeTo(-b.z, 1e-6));
      expect(evaluate(s, 5.5).parts.first.ring, isNull);
    });
  });

  group('before and after', () {
    test(
      'given a screen wiping in over 1s, then it is half shown half way',
      () {
        final s = _scene(
          'wipe',
          phone: PhoneLayer(
            screen: 'home',
            wipeIn: const WipeIn(at: 1, length: 1),
          ),
        );
        expect(evaluate(s, 0.5).wiped.amount, 0);
        expect(evaluate(s, 1.5).wiped.amount, closeTo(0.5, 0.05));
        expect(evaluate(_scene('none'), 0).wiped.amount, 1);
      },
    );
  });

  group('the end', () {
    test('given a logo that blooms in, then it reads and writes back as a '
        'logo', () {
      const text = '''
scene "end" 3s
  camera
  logo mark
    size 120
    appear bloom at 0.4s
  phone home
    hidden
''';
      final s = SceneDoc.fromScript(text);
      final logo = s.texts.single;
      expect(logo.logo, 'mark');
      expect(logo.appear, LogoAppear.bloom);
      expect(logo.appearAt, 0.4);
      expect(evaluate(s, 1).texts.single.logo, 'mark');
      final written = s.toScript();
      expect(written, contains('logo mark'));
      expect(written, contains('appear bloom at 0.4s'));
      expect(SceneDoc.fromScript(written).toScript(), written);
    });

    test('given two bursts in a film, then the script warns about the '
        'second', () {
      final doc = parseScript('''
film "f"
  scene "a" 2s
    phone home
      burst "Save" at 1s for 1.5s
  scene "b" 2s
    phone home
      burst "Save" at 1s for 1.5s
''');
      final warns = doc.diagnostics
          .where((d) => d.message.contains('celebrates once'))
          .toList();
      expect(warns.length, 1);
    });

    test('given a device clip line, then it reads and writes back', () {
      const text = '''
scene "clip" 4s
  camera
  phone home
    clip share at 1s for 2s from 0.5s speed 1.25 as frame
''';
      final s = SceneDoc.fromScript(text);
      final a = s.phone.actions.single;
      expect(a.kind, ActionKind.clip);
      expect(a.text, 'share');
      expect(a.from, 0.5);
      expect(a.by, 1.25);
      expect(a.style, 'frame');
      expect(
        s.toScript(),
        contains('clip share at 1s for 2s from 0.5s speed 1.25 as frame'),
      );
    });
  });

  group('variety', () {
    test('given three pushes in a row, two dolly zooms and the same reveal '
        'in three scenes in a row, then the script warns at each', () {
      String scene(String name, String reveal, {bool dolly = false}) =>
          """
  scene "$name" 2s
    camera
${dolly ? '      dolly to 70° at 0.5s for 1s\n' : ''}    text "Words."
      reveal $reveal
    phone home
""";
      final doc = parseScript(
        'film "f"\n'
        '${scene('a', 'word', dolly: true)}'
        '  push left for 0.4s\n'
        '${scene('b', 'word')}'
        '  push left for 0.4s\n'
        '${scene('c', 'word', dolly: true)}'
        '  push left for 0.4s\n'
        '${scene('d', 'mask')}',
      );
      expect(doc.errors, isEmpty);
      final messages = doc.diagnostics.map((d) => d.message).toList();
      expect(messages, contains(startsWith('A third push in a row')));
      expect(messages, contains(startsWith('A dolly zoom is once a film')));
      expect(
        messages,
        contains(startsWith('Words revealed by word in a third scene')),
      );
    });
  });
}
