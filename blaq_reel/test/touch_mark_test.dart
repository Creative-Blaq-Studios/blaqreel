import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:blaq_reel/doc.dart';
import 'package:blaq_reel/reel_script.dart';
import 'package:blaq_reel/src/shot/touch_mark.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('the mark over time', () {
    test('given a press, then its disc presses in over the first fifth, its '
        'ring spreads, and it is gone at 0.52 s', () {
      // Given the press style, a tap held 0.15 s
      TouchMarkFrame? at(double s) => touchMarkAt(TouchStyle.press, s, 0.15);

      // Then nothing before the finger goes down
      expect(at(-0.01), isNull);
      // And the disc is fully in, smallest, at a fifth of the way
      final pressed = at(0.104)!;
      expect(pressed.disc, closeTo(22, 1e-9));
      expect(pressed.discOpacity, closeTo(0.34, 1e-9));
      // And the ring has spread most of the way near the end
      final late = at(0.5)!;
      expect(late.ring, greaterThan(50));
      expect(late.ringOpacity, lessThan(0.01));
      // And it is gone at 0.52 s
      expect(at(0.52), isNull);
      expect(touchMarkLength(TouchStyle.press, 0.15), 0.52);
    });

    test('given a fingertip, then it is held for the press and fades over '
        '0.15 s after', () {
      // Given a press held 0.6 s
      TouchMarkFrame? at(double s) =>
          touchMarkAt(TouchStyle.fingertip, s, 0.6);

      // Then it is whole while held, with a white rim
      expect(at(0.5)!.discOpacity, closeTo(0.4, 1e-9));
      expect(at(0.5)!.lightRing, isTrue);
      // And half gone halfway through its fade, and gone after
      expect(at(0.675)!.discOpacity, closeTo(0.2, 1e-9));
      expect(at(0.75), isNull);
    });

    test('given none, then nothing is ever drawn', () {
      expect(touchMarkAt(TouchStyle.none, 0.1, 0.15), isNull);
      expect(touchMarkLength(TouchStyle.none, 0.15), 0);
    });
  });

  testWidgets('Given a press mark at its deepest, when it is painted, then '
      'its disc is drawn in the colour at its centre and nothing far off', (
    tester,
  ) async {
    // Given a mark pressed in, at the middle of a 120-point box
    final key = GlobalKey();
    final frame = touchMarkAt(TouchStyle.press, 0.104, 0.15)!;
    await tester.pumpWidget(
      Align(
        alignment: Alignment.topLeft,
        child: RepaintBoundary(
          key: key,
          child: CustomPaint(
            size: const Size(120, 120),
            painter: TouchMarkPainter([
              (const Offset(60, 60), frame),
            ], const Color(0xFF000000)),
          ),
        ),
      ),
    );

    // When it is painted
    final ro = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final (width, rgba) = (await tester.runAsync(() async {
      final image = await ro.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final w = image.width;
      image.dispose();
      return (w, bytes!.buffer.asUint8List());
    }))!;
    int alphaAt(int x, int y) => rgba[(y * width + x) * 4 + 3];

    // Then the centre carries 34% of the colour, and a corner nothing
    expect(alphaAt(60, 60), closeTo(0.34 * 255, 2));
    expect(alphaAt(2, 2), 0);
  });

  group('the script', () {
    const source =
        'scene "keys" 3s\n'
        '  phone add-expense\n'
        '    touches fingertip colour #FFFFFFFF\n'
        '    tap "4" at 0.5s for 0.12s\n'
        '    touch "Save expense" at 2s for 0.15s\n';

    test('given touches and a touch, when read, then the phone shows its '
        'touches that way and the touch is an action that does not press', () {
      // Given a phone that shows fingertips in white, with a tap and a touch
      // When it is read
      final scene = sceneFromScript(source);

      // Then the phone's touches are set
      expect(scene.phone.touches, TouchStyle.fingertip);
      expect(scene.phone.touchColour, const Color(0xFFFFFFFF));
      // And the touch is its own kind of action, on its widget
      final touch = scene.phone.actions.last;
      expect(touch.kind, ActionKind.touch);
      expect(touch.target, 'Save expense');
      expect(touch.at, 2);
    });

    test('given touches and a touch, when written and read back, then they '
        'are the same', () {
      final scene = sceneFromScript(source);
      final again = sceneFromScript(sceneToScript(scene));
      expect(again.toJson(), scene.toJson());
      expect(sceneToScript(again), sceneToScript(scene));
    });

    test('given the default, then no touches line is written', () {
      final scene = sceneFromScript(
        'scene "keys" 3s\n  phone add-expense\n    tap "4" at 0.5s for 0.12s\n',
      );
      expect(scene.phone.touches, TouchStyle.press);
      expect(sceneToScript(scene), isNot(contains('touches')));
    });

    test('given an unknown touches style, then it names the four', () {
      final d = parseScript(
        'scene "x" 3s\n  phone p\n    touches finger\n',
      ).diagnostics;
      expect(d, isNotEmpty);
      expect(d.first.message, contains('fingertip'));
    });
  });
}
