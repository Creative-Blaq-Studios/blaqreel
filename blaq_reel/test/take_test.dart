import 'dart:ui';

import 'package:blaq_reel/doc.dart';
import 'package:blaq_reel/src/script/parser.dart';
import 'package:blaq_reel/src/shot/film_stage.dart' show openingPath;
import 'package:flutter_test/flutter_test.dart';

SceneDoc _scene(
  String name, {
  List<PartLayer> parts = const [],
  List<ScreenMove> screen = const [],
}) => SceneDoc(
  name: name,
  width: 1080,
  height: 1920,
  fps: 30,
  duration: 3,
  camera: CameraLayer(screen: [...screen]),
  phone: PhoneLayer(screen: 'home'),
  parts: [...parts],
);

void main() {
  group('one part becoming another', () {
    SceneDoc scene({int rows = 1}) => _scene(
      'become',
      parts: [
        for (var i = 0; i < rows; i++)
          PartLayer(
            id: 'row-$i',
            type: 'Row',
            lift: 2,
            becomes: const BecomeClip(into: 'total', at: 1),
          ),
        PartLayer(id: 'total', type: 'Total', lift: 0),
      ],
    );

    test('given a row becoming the total at 1s, then the row is off the '
        'glass from 1s, goes onto the total, and fades over the second half; '
        'the total comes in over the same half, out of the row', () {
      final s = scene();
      PartState row(double t) => evaluate(s, t).part('row-0')!;
      PartState total(double t) => evaluate(s, t).part('total')!;
      expect(row(0.9).lifted, isFalse);
      expect(row(1).lifted, isTrue);
      expect(row(1).becoming, 'total');
      expect(row(1.2).pose.opacity, 1, reason: 'first half: all there');
      expect(row(1.8).pose.opacity, 0);
      expect(total(1).pose.opacity, 0, reason: 'nothing before it arrives');
      expect(total(1).arrivingFrom, 'row-0');
      expect(total(1.8).pose.opacity, 1);
      // Its slot is a soft space while it arrives, so it never shows twice.
      expect(total(1).leave, LeaveBehind.ghost);
    });

    test('given three rows becoming the total, then it comes in where it is, '
        'from none of them', () {
      final t = evaluate(scene(rows: 3), 1.5).part('total')!;
      expect(t.arrivingFrom, isNull);
      expect(t.arriving, greaterThan(0));
    });

    test(
      'given a part becoming one the scene lacks, then the script warns',
      () {
        final doc = parseScript('''
scene "become" 3s
  phone home
    part AppCard
      becomes part-9 at 1s
''');
        expect(doc.errors, isEmpty);
        expect(
          doc.diagnostics.map((d) => d.message),
          contains(contains('No part here is called')),
        );
      },
    );
  });

  group('into a part', () {
    test('given into part-0 at 1s, then the camera keeps its keys in the '
        'scene and the stage is told to face the part', () {
      final s = _scene(
        'match',
        screen: const [
          ScreenMove(
            kind: ScreenMoveKind.into,
            at: 1,
            length: 0.5,
            target: 'part-0',
          ),
        ],
      );
      final now = evaluate(s, 2);
      expect(now.intoPart?.part, 'part-0');
      expect(now.intoPart?.amount, 1);
      expect(now.screenIn, 0, reason: 'the screen is not what it goes into');
      expect(now.body, 1);
    });

    test('given into screen, then it still reads and writes as before', () {
      const text = '''
scene "into" 3s
  camera
    into screen at 1s for 0.8s
    out of part-0 at 2s for 0.5s
  phone home
''';
      final doc = SceneDoc.fromScript(text);
      expect(doc.camera.screen.first.target, ScreenMove.screen);
      expect(doc.camera.screen.last.target, 'part-0');
      expect(doc.toScript(), contains('into screen at 1s for 0.8s'));
      expect(doc.toScript(), contains('out of part-0 at 2s for 0.5s'));
    });
  });

  group('an iris and a wipe', () {
    FilmDoc film(SceneJoin join) => FilmDoc(
      name: 'f',
      width: 1080,
      height: 1920,
      fps: 30,
      scenes: [
        _scene(
          'a',
          parts: [PartLayer(id: 'part-0', type: 'AppCard')],
        ),
        _scene('b'),
      ],
      joins: [join],
    );

    test('given an iris through part-0, when half way, then the next scene '
        'is on top, opening out of the part', () {
      final f = film(
        SceneJoin(kind: JoinKind.iris, length: 0.6, part: 'part-0'),
      );
      final start = f.startFrame(1), k = f.joinFrames(0);
      final mid = evaluateFilm(f, (start + (k - 1) / 2) / 30);
      expect(mid.scenes.last.index, 1, reason: 'on top');
      final o = mid.scenes.last.opening!;
      expect(o.part, 'part-0');
      expect(o.from, 0);
      expect(o.progress, inExclusiveRange(0, 1));
    });

    test('given an opening, then it grows from the part to past the frame\'s '
        'corners', () {
      const box = Size(540, 960);
      const part = Rect.fromLTWH(100, 400, 200, 100);
      SceneOpening at(double e, JoinKind k, [WipeShape s = WipeShape.circle]) =>
          SceneOpening(kind: k, progress: e, from: 0, shape: s, part: 'p');
      final start = openingPath(at(0, JoinKind.iris), part, box).getBounds();
      expect(start.center, part.center);
      expect(start.width, closeTo(200, 1e-6));
      for (final k in [JoinKind.iris, JoinKind.wipe]) {
        for (final s in WipeShape.values) {
          final end = openingPath(at(1, k, s), part, box);
          for (final c in const [
            Offset(1, 1),
            Offset(539, 1),
            Offset(1, 959),
            Offset(539, 959),
          ]) {
            expect(end.contains(c), isTrue, reason: '$k $s at $c');
          }
        }
      }
    });

    test('given joins of each kind written, then they read back', () {
      const text = '''
film "joins"
  size 1080×1920
  fps 30

  scene "a" 2s
    phone home
      part AppCard

  iris through part-0 for 0.6s

  scene "b" 2s
    phone home

  wipe star for 0.8s

  scene "c" 2s
    phone home
''';
      final f = FilmDoc.fromScript(text);
      expect(f.joins[0].kind, JoinKind.iris);
      expect(f.joins[0].part, 'part-0');
      expect(f.joins[1].kind, JoinKind.wipe);
      expect(f.joins[1].shape, WipeShape.star);
      final written = f.toScript();
      expect(written, contains('iris through part-0 for 0.6s'));
      expect(written, contains('wipe star for 0.8s'));
      expect(FilmDoc.fromScript(written).toScript(), written);
    });

    test('given an iris through a part the scene before lacks, then the '
        'script warns', () {
      final doc = parseScript('''
film "joins"
  scene "a" 2s
    phone home
  iris through part-0 for 0.6s
  scene "b" 2s
    phone home
''');
      expect(
        doc.diagnostics.map((d) => d.message),
        contains(contains('The scene before has no part called')),
      );
    });
  });
}
