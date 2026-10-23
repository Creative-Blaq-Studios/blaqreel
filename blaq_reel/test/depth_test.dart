import 'dart:typed_data';

import 'package:blaq_reel/doc.dart';
import 'package:blaq_reel/src/clock/frame_capture.dart';
import 'package:blaq_reel/src/script/parser.dart';
import 'package:flutter_test/flutter_test.dart';

SceneDoc _scene(String name, {List<FocusMove> focus = const []}) => SceneDoc(
  name: name,
  width: 1080,
  height: 1920,
  fps: 30,
  duration: 2,
  camera: CameraLayer(focus: [...focus]),
  phone: PhoneLayer(screen: 'home'),
);

void main() {
  group('the lens', () {
    test('given no focus line, then nothing is soft', () {
      expect(evaluate(_scene('a'), 1).lens.any, isFalse);
    });

    test('given focus on a part at 1s, then the blur comes in over the '
        'rack and the focal plane is the part\'s', () {
      final s = _scene(
        'a',
        focus: const [FocusMove(on: 'part-0', at: 1, length: 0.6)],
      );
      expect(evaluate(s, 0.9).lens.any, isFalse);
      final mid = evaluate(s, 1.3).lens;
      expect(mid.to, 'part-0');
      expect(mid.blur, inExclusiveRange(0, FocusMove.defaultBlur));
      expect(evaluate(s, 1.8).lens.blur, FocusMove.defaultBlur);
    });

    test('given a rack from the phone to a part, then the focus travels '
        'between them and then lets go', () {
      final s = _scene(
        'a',
        focus: const [
          FocusMove(on: 'phone', at: 0, length: 0),
          FocusMove(on: 'part-0', at: 1, length: 1),
          FocusMove(at: 3, length: 0.5),
        ],
      );
      final rack = evaluate(s, 1.5).lens;
      expect(rack.from, 'phone');
      expect(rack.to, 'part-0');
      expect(rack.progress, inExclusiveRange(0, 1));
      expect(evaluate(s, 4).lens.any, isFalse);
    });

    test('given distances from the focal plane, then the blur grows with '
        'them, to twice the setting at most', () {
      expect(FocusState.sigmaAt(0, 10), 0);
      expect(FocusState.sigmaAt(2, 10), 5);
      expect(FocusState.sigmaAt(-4, 10), 10);
      expect(FocusState.sigmaAt(40, 10), 20);
    });

    test('given focus on a layer the scene lacks, then the script warns', () {
      final doc = parseScript('''
scene "lens" 3s
  camera
    focus on part-3 at 1s
  phone home
''');
      expect(doc.errors, isEmpty);
      expect(
        doc.diagnostics.map((d) => d.message),
        contains(contains('No layer here is called')),
      );
    });
  });

  group('a blur join', () {
    FilmDoc film() => FilmDoc(
      name: 'f',
      width: 1080,
      height: 1920,
      fps: 30,
      scenes: [_scene('a'), _scene('b')],
      joins: [SceneJoin(kind: JoinKind.blur, length: 0.6)],
    );

    test('given a blur join, when half way, then both scenes show soft; '
        'at its ends each is sharp', () {
      final f = film();
      final start = f.startFrame(1);
      final k = f.joinFrames(0);
      final mid = evaluateFilm(f, (start + (k - 1) / 2) / 30);
      expect(mid.scenes.length, 2);
      expect(mid.scenes.every((s) => s.blur > 0), isTrue);
      final first = evaluateFilm(f, start / 30);
      expect(first.show(0)!.blur, 0);
      final last = evaluateFilm(f, (start + k - 1) / 30);
      expect(last.show(1)!.blur, 0);
      expect(last.show(1)!.opacity, 1);
    });

    test('given a film, when evaluated between frames, then each scene\'s '
        'clock runs on from the frame nearest', () {
      final f = film();
      final at = evaluateFilm(f, 10 / 30).show(0)!.local;
      final between = evaluateFilm(f, 10.25 / 30).show(0)!.local;
      expect(between - at, closeTo(0.25 / 30, 1e-9));
      // A frame's own moment, to a hair, is the frame.
      expect(evaluateFilm(f, 10 / 30 + 1e-9).show(0)!.local, at);
    });
  });

  group('motion blur', () {
    test('given a shutter of 180° and 4 drawings, then they fall evenly '
        'across half a frame, centred on it', () {
      final o = const MotionBlur(shutter: 180, samples: 4).offsets;
      expect(o, [-0.1875, -0.0625, 0.0625, 0.1875]);
    });

    test('given drawings of a frame, when averaged, then each pixel is '
        'their mean; see-through colour is weighted by its alpha', () {
      CapturedFrame f(List<int> px, {bool pre = true}) =>
          CapturedFrame(1, 1, Uint8List.fromList(px), pre);
      expect(
        averageFrames([
          f([0, 0, 0, 255]),
          f([255, 255, 255, 255]),
        ]).rgba,
        [128, 128, 128, 255],
      );
      // Straight colour: a clear drawing adds no colour, only clearness.
      expect(
        averageFrames([
          f([200, 0, 0, 255], pre: false),
          f([0, 0, 0, 0], pre: false),
        ]).rgba,
        [200, 0, 0, 128],
      );
    });

    test('given a shutter past 360°, then the script says so', () {
      final doc = parseScript('''
scene "blur" 3s
  phone home
  export
    motion blur shutter 400° samples 1
''');
      expect(doc.errors.length, 2);
    });
  });

  group('an orbit', () {
    test('given an orbit line, then it reads and writes back', () {
      const text = '''
scene "orbit" 3s
  phone home
    orbit "Wallets" at 1s for 1.2s
''';
      final doc = SceneDoc.fromScript(text);
      expect(doc.phone.actions.single.kind, ActionKind.orbit);
      expect(doc.toScript(), contains('orbit "Wallets" at 1s for 1.2s'));
    });
  });
}
