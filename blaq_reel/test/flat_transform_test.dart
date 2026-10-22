import 'package:blaq_reel/stage3d.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// A homography like the camera's: a tilt with perspective.
Matrix4 _tilted() => Matrix4.identity()
  ..setEntry(3, 0, 0.0004)
  ..setEntry(3, 1, -0.0006)
  ..translateByDouble(40, 30, 0, 1)
  ..rotateZ(0.2)
  ..scaleByDouble(1.3, 1.1, 1, 1);

void main() {
  group('FlatTransform.oversample', () {
    test('a layer at its own size is drawn at its own size', () {
      // Given no transform but a move
      final m = Matrix4.translationValues(12.5, 7, 0);

      // When the oversample is worked out
      final k = FlatTransform.oversample(m, const Size(393, 852));

      // Then the picture is drawn once over
      expect(k, 1);
    });

    test('a layer the camera brings close is drawn larger', () {
      // Given a layer shown at 2.4 times its size
      final m = Matrix4.diagonal3Values(2.4, 2.4, 1);

      // When the oversample is worked out
      final k = FlatTransform.oversample(m, const Size(100, 40));

      // Then the picture is drawn three times over, the next whole number
      expect(k, 3);
    });

    test('perspective counts the part shown largest', () {
      // Given a perspective that enlarges the far corner most
      final m = Matrix4.identity()..setEntry(3, 0, -0.004);

      // When the oversample is worked out
      final k = FlatTransform.oversample(m, const Size(200, 100));

      // Then the corner at x = 200 (w = 0.2, about ×5) sets it, capped at 3
      expect(k, FlatTransform.maxOversample);
    });

    test('a picture is never drawn larger than the clip above keeps', () {
      // Given a phone screen brought close, inside a 540 × 960 frame
      final m = Matrix4.diagonal3Values(2.4, 2.4, 1);

      // When the oversample is worked out with the frame's room
      final k = FlatTransform.oversample(
        m,
        const Size(393, 852),
        room: const Size(540, 960),
      );

      // Then it is drawn once over: twice over would run past the frame,
      // and the engine would cull everything beyond it
      expect(k, 1);
    });

    test('a small part still draws larger when the room allows', () {
      // Given a 100 × 40 part shown at 2.4 times its size in the frame
      final m = Matrix4.diagonal3Values(2.4, 2.4, 1);

      // When the oversample is worked out with the frame's room
      final k = FlatTransform.oversample(
        m,
        const Size(100, 40),
        room: const Size(540, 960),
      );

      // Then it is drawn three times over, as without a room
      expect(k, 3);
    });
  });

  group('FlatTransform', () {
    Future<(Matrix4, Matrix4)> place(
      WidgetTester tester,
      AlignmentGeometry? alignment,
    ) async {
      final flatKey = GlobalKey(), plainKey = GlobalKey();
      Widget box(Key key) => SizedBox(key: key, width: 120, height: 60);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            children: [
              Positioned(
                left: 10,
                top: 20,
                child: FlatTransform(
                  transform: _tilted(),
                  alignment: alignment,
                  child: box(flatKey),
                ),
              ),
              Positioned(
                left: 10,
                top: 20,
                child: Transform(
                  transform: _tilted(),
                  alignment: alignment,
                  child: box(plainKey),
                ),
              ),
            ],
          ),
        ),
      );
      Matrix4 of(GlobalKey k) =>
          (k.currentContext!.findRenderObject()! as RenderBox).getTransformTo(
            null,
          );
      return (of(flatKey), of(plainKey));
    }

    testWidgets('places its child exactly where Transform does', (
      tester,
    ) async {
      // Given the same tilt through FlatTransform and through Transform,
      // about the top left and about the centre
      for (final alignment in [null, Alignment.center]) {
        // When both are laid out
        final (flat, plain) = await place(tester, alignment);

        // Then the child's transform to the screen is the same
        for (var i = 0; i < 16; i++) {
          expect(flat.storage[i], closeTo(plain.storage[i], 1e-9));
        }
      }
    });

    testWidgets('paints its child flat, then through the transform', (
      tester,
    ) async {
      // Given a FlatTransform shown at 2.4 times its size
      final key = GlobalKey();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: FlatTransform(
              key: key,
              transform: Matrix4.diagonal3Values(2.4, 2.4, 1),
              child: const SizedBox(width: 50, height: 20),
            ),
          ),
        ),
      );

      // When its layers are read
      final r = key.currentContext!.findRenderObject()! as RenderFlatTransform;
      final filter = r.debugLayer! as ImageFilterLayer;
      final scale = filter.firstChild! as TransformLayer;

      // Then the child is drawn three times larger by a pure scale inside
      // an image filter that lays the picture on the transform
      expect(scale.transform!.storage[0], 3);
      expect(scale.transform!.storage[5], 3);
      expect(filter.imageFilter, isNotNull);
    });
  });
}
