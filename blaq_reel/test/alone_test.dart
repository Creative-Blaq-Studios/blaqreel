import 'package:blaq_reel/doc.dart';
import 'package:blaq_reel/src/script/parser.dart';
import 'package:blaq_reel/src/fonts.dart';
import 'package:blaq_reel/src/words/kinetic_text.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// A scene of [parts] on one phone, with [texts] and a camera of [screen]
/// moves.
SceneDoc _scene({
  List<PartLayer> parts = const [],
  List<TextLayer> texts = const [],
  List<ScreenMove> screen = const [],
  bool framed = true,
}) => SceneDoc(
  name: 'alone',
  width: 1080,
  height: 1920,
  fps: 30,
  duration: 8,
  camera: CameraLayer(
    tracks: {
      Prop.yaw: PropTrack(Prop.yaw)..keys.add(DocKey(0, 30)),
      Prop.distance: PropTrack(Prop.distance)..keys.add(DocKey(0, 24)),
      Prop.fov: PropTrack(Prop.fov)..keys.add(DocKey(0, 35)),
    },
    screen: [...screen],
  ),
  phone: PhoneLayer(screen: 'home', framed: framed),
  parts: [...parts],
  texts: [...texts],
);

void main() {
  group('a screen with no phone', () {
    test('given frame none, then the phone\'s body never shows and its '
        'screen does', () {
      final s = evaluate(_scene(framed: false), 1);
      expect(s.body, 0);
      expect(s.phone.opacity, 1);
      expect(evaluate(_scene(), 1).body, 1);
    });
  });

  group('a part alone', () {
    PartLayer card({AloneClip? alone, double lift = 0}) =>
        PartLayer(id: 'part-0', type: 'AppCard', lift: lift, alone: alone);

    test('given a part alone at 1s, when the rest has gone, then the body, '
        'the screen and the other parts have faded and it has not', () {
      final scene = _scene(
        parts: [
          card(alone: const AloneClip(at: 1)),
          PartLayer(id: 'part-1', type: 'Row', lift: 0),
        ],
      );
      final before = evaluate(scene, 0.9), after = evaluate(scene, 1.6);
      expect(before.body, 1);
      expect(before.phone.opacity, 1);
      expect(after.body, 0);
      expect(after.phone.opacity, 0);
      expect(after.part('part-0')!.pose.opacity, 1);
      expect(after.part('part-0')!.alone, 1);
      expect(after.part('part-1')!.pose.opacity, 0);
      // Early on, the body is part gone, and goes first.
      final mid = evaluate(scene, 1.15);
      expect(mid.body, inExclusiveRange(0, 1));
      expect(mid.body, lessThan(mid.phone.opacity));
    });

    test('given a part alone until 3s, when the rest comes back, then the '
        'phone is whole again', () {
      final scene = _scene(
        parts: [card(alone: const AloneClip(at: 1, until: 3))],
      );
      expect(evaluate(scene, 2.5).body, 0);
      expect(
        evaluate(scene, 3.3).body,
        0,
        reason: 'the screen comes back first',
      );
      expect(evaluate(scene, 3.5).body, inExclusiveRange(0, 1));
      expect(evaluate(scene, 3.7).body, 1);
      expect(evaluate(scene, 3.7).phone.opacity, 1);
    });

    test('given a part that lifts later than it goes alone, then it is off '
        'the glass from when it goes alone', () {
      final scene = _scene(
        parts: [card(lift: 4, alone: const AloneClip(at: 1))],
      );
      expect(evaluate(scene, 0.9).parts.first.lifted, isFalse);
      expect(evaluate(scene, 1).parts.first.lifted, isTrue);
    });

    test('given place centre, then it glides to the middle as the rest '
        'goes', () {
      final scene = _scene(
        parts: [card(alone: const AloneClip(at: 1, centre: true))],
      );
      expect(evaluate(scene, 1).parts.first.centring, 0);
      expect(evaluate(scene, 2).parts.first.centring, 1);
    });
  });

  group('into the screen', () {
    test('given an untouched phone, when the camera faces its screen to fill '
        'a tall frame, then it looks straight on from where the screen\'s '
        'width is the frame\'s', () {
      final f = screenFacing(
        x: 0,
        y: 0,
        z: 0,
        rotateX: 0,
        rotateY: 0,
        scale: 1,
        fov: 35,
        aspect: 1080 / 1920,
      );
      expect(f.yaw, closeTo(0, 1e-9));
      expect(f.pitch, closeTo(0, 1e-9));
      // The frame seen at that distance is the screen's width across.
      final across = 2 * f.distance * 0.3153 * (1080 / 1920);
      expect(across, closeTo(3.93, 0.01));
      // Fitted, the whole height shows: further back.
      final fit = screenFacing(
        x: 0,
        y: 0,
        z: 0,
        rotateX: 0,
        rotateY: 0,
        scale: 1,
        fov: 35,
        aspect: 1080 / 1920,
        fit: ScreenFit.fit,
      );
      expect(fit.distance, greaterThan(f.distance));
    });

    test('given a phone turned 20° and moved, then the camera faces its '
        'glass and aims at it', () {
      final f = screenFacing(
        x: 100,
        y: -50,
        z: 0,
        rotateX: 0,
        rotateY: 20,
        scale: 1,
        fov: 35,
        aspect: 1,
      );
      expect(f.yaw.abs(), closeTo(20, 1e-6));
      expect(f.targetX, closeTo(1, 1e-9));
      expect(f.targetY, closeTo(0.5, 1e-9));
    });

    test('given into screen at 1s for 1s and out at 4s, then the camera '
        'moves from its keys to face the screen, holds, and comes back; the '
        'body goes over the second half of the way in', () {
      final scene = _scene(
        screen: const [
          ScreenMove(kind: ScreenMoveKind.into, at: 1, length: 1),
          ScreenMove(kind: ScreenMoveKind.out, at: 4, length: 1),
        ],
      );
      final keyed = evaluate(scene, 0.5);
      expect(keyed.camera.yaw, 30);
      expect(keyed.screenIn, 0);
      expect(evaluate(scene, 1.3).body, 1, reason: 'not half way yet');
      final inside = evaluate(scene, 3);
      expect(inside.screenIn, 1);
      expect(inside.camera.yaw, closeTo(0, 1e-9));
      expect(inside.body, 0);
      final back = evaluate(scene, 5.5);
      expect(back.screenIn, 0);
      expect(back.camera.yaw, 30);
      expect(back.body, 1);
    });
  });

  group('a part in a sentence', () {
    test('given words holding [part-0], then the line has a gap for it and '
        'reads without it', () {
      final pieces = wordPieces(r'Any language [part-0] instantly \[sic]');
      expect(pieces.map((p) => p.part), [null, 'part-0', null]);
      expect(heldParts('Any [part-0] and {more}'), ['part-0']);
      expect(
        plainWords('Any language [part-0] instantly'),
        'Any language  instantly',
      );
    });

    test('given a line holding a part from 1s to 3s, then the part is off '
        'the glass from 1s, in the line until 3s, and glides out after', () {
      final scene = _scene(
        parts: [PartLayer(id: 'part-0', type: 'AppCard', lift: 5)],
        texts: [
          TextLayer(
            id: 'text-0',
            text: 'Any language [part-0] instantly',
            from: 1,
            to: 3,
          ),
        ],
      );
      PartState at(double t) => evaluate(scene, t).parts.first;
      expect(at(0.5).lifted, isFalse);
      expect(at(1).lifted, isTrue);
      expect(at(1).heldBy, 'text-0');
      expect(at(2).held, 1);
      expect(at(3.3).held, inExclusiveRange(0, 1));
      expect(at(3 + heldOut).held, 0);
    });

    test('given words that hold a part the scene does not have, then the '
        'script warns', () {
      final doc = parseScript('''
scene "held" 3s
  text "Share [part-1] one code"
  phone home
    part AppCard
''');
      expect(doc.errors, isEmpty);
      expect(
        doc.diagnostics.map((d) => d.message),
        contains(contains('no part here has that id')),
      );
      final fine = parseScript('''
scene "held" 3s
  text "Share [part-0] one code"
  phone home
    part AppCard
''');
      expect(fine.diagnostics, isEmpty);
    });

    testWidgets('Given a line holding a part, when it is laid out, then the '
        'words make the part\'s room between them, and the part comes in '
        'with the reveal', (tester) async {
      const style = TextStyle(fontFamily: antonFamily, fontSize: 40);
      RenderKineticText line(Map<String, Size> held, double t) =>
          RenderKineticText()..configure(
            raw: 'Any language [part-0] instantly',
            style: style,
            look: const WordsLook(reveal: WordReveal.word),
            accent: const [],
            onAccent: const Color(0xFFFFFFFF),
            t: t,
            from: 0,
            textAlign: TextAlign.center,
            held: held,
          );
      const room = Size(150, 76);
      final slot = line({'part-0': room}, 10).heldSlot('part-0', 1000)!;
      expect(slot.rect.size, room);
      expect(slot.progress, 1);
      // Centred on the line: the words either side balance it.
      final wide = line({
        'part-0': const Size(300, 76),
      }, 10).heldSlot('part-0', 1000)!;
      expect(wide.rect.left, lessThan(slot.rect.left));
      // Third of three units' words: not in yet at the start.
      expect(line({'part-0': room}, 0).heldSlot('part-0', 1000)!.progress, 0);
      expect(line({'part-0': room}, 10).heldSlot('part-1', 1000), isNull);
    });
  });
}
