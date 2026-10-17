import 'dart:ui' show ImageByteFormat;

import 'package:blaq_reel/blaq_reel.dart';
import 'package:blaq_reel/src/part_shape.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _key = ValueKey('part');

/// [child] on its own, to read the shape of the widget keyed [_key].
Future<PartShape?> _shapeOf(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: child),
    ),
  );
  return PartShape.of(tester.element(find.byKey(_key)));
}

Widget _decorated(
  Decoration d, {
  double width = 200,
  double height = 100,
  Key? key = _key,
}) => DecoratedBox(
  key: key,
  decoration: d,
  child: SizedBox(width: width, height: height),
);

/// A round button of the app, found by its type.
class _Round extends StatelessWidget {
  const _Round();

  @override
  Widget build(BuildContext context) => const Positioned(
    left: 100,
    top: 200,
    child: DecoratedBox(
      decoration: ShapeDecoration(
        color: Color(0xFFFFFFFF),
        shape: CircleBorder(),
      ),
      child: SizedBox(width: 100, height: 100),
    ),
  );
}

void main() {
  group('PartShape.of', () {
    testWidgets('Given a card in continuous corners, then it is a '
        'superellipse of that radius', (tester) async {
      final shape = await _shapeOf(
        tester,
        _decorated(
          ShapeDecoration(
            color: const Color(0xFFFFFFFF),
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(24),
            ),
          ),
        ),
      );
      expect(shape, const PartShape(PartShapeKind.superellipse, 24));
    });

    testWidgets('Given a pill, whether a stadium border or a radius as big '
        'as half its height, then it is a stadium', (tester) async {
      final stadium = await _shapeOf(
        tester,
        _decorated(
          const ShapeDecoration(
            color: Color(0xFFFFFFFF),
            shape: StadiumBorder(),
          ),
          height: 56,
        ),
      );
      expect(stadium?.kind, PartShapeKind.stadium);
      final radius = await _shapeOf(
        tester,
        _decorated(
          BoxDecoration(
            color: const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(28),
          ),
          height: 56,
        ),
      );
      expect(radius?.kind, PartShapeKind.stadium);
    });

    testWidgets('Given a round button, then it is a circle', (tester) async {
      final border = await _shapeOf(
        tester,
        _decorated(
          const ShapeDecoration(
            color: Color(0xFFFFD97A),
            shape: CircleBorder(),
          ),
          width: 80,
          height: 80,
        ),
      );
      expect(border?.kind, PartShapeKind.circle);
      final box = await _shapeOf(
        tester,
        _decorated(
          const BoxDecoration(color: Color(0xFFFFD97A), shape: BoxShape.circle),
          width: 80,
          height: 80,
        ),
      );
      expect(box?.kind, PartShapeKind.circle);
    });

    testWidgets('Given a rounded rectangle, then it is rounded, and a '
        'plain one is a rect', (tester) async {
      final rounded = await _shapeOf(
        tester,
        _decorated(
          BoxDecoration(
            color: const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
      expect(rounded, const PartShape(PartShapeKind.rounded, 12));
      final plain = await _shapeOf(
        tester,
        _decorated(const BoxDecoration(color: Color(0xFFFFFFFF))),
      );
      expect(plain?.kind, PartShapeKind.rect);
    });

    testWidgets('Given a clip round a card, then the outermost shape wins '
        'and a label round it is looked through', (tester) async {
      final shape = await _shapeOf(
        tester,
        Semantics(
          key: _key,
          label: 'Card',
          child: ClipRSuperellipse(
            borderRadius: BorderRadius.circular(30),
            child: _decorated(
              BoxDecoration(
                color: const Color(0xFFFFFFFF),
                borderRadius: BorderRadius.circular(8),
              ),
              key: null,
            ),
          ),
        ),
      );
      expect(shape, const PartShape(PartShapeKind.superellipse, 30));
    });

    testWidgets('Given a part that draws no outline of its own, then there '
        'is no shape: bare text, or a card with padding round it', (
      tester,
    ) async {
      expect(await _shapeOf(tester, const Text('Hi', key: _key)), isNull);
      final padded = await _shapeOf(
        tester,
        Padding(
          key: _key,
          padding: const EdgeInsets.all(8),
          child: _decorated(
            ShapeDecoration(
              color: const Color(0xFFFFFFFF),
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
            key: null,
          ),
        ),
      );
      expect(padded, isNull);
    });

    test('Given a shape, then it round-trips through map.json', () {
      const shape = PartShape(PartShapeKind.superellipse, 24);
      expect(shape.toJson(), {'kind': 'superellipse', 'radius': 24.0});
      expect(PartShape.fromJson(shape.toJson()), shape);
      expect(PartShape.fromJson({'kind': 'blob'}), isNull);
    });
  });

  group('A spotlight on a part', () {
    final host = ReelHost(
      wrap: (screen) => Directionality(
        textDirection: TextDirection.ltr,
        child: DefaultTextStyle(
          style: const TextStyle(fontSize: 14, color: Color(0xFF000000)),
          child: screen,
        ),
      ),
    );

    /// Whether the pixel at screen point (x, y) is the ring's ink, in a
    /// frame where a 393-wide phone sits at half size in the middle.
    Future<bool Function(num, num)> ringed(
      WidgetTester tester, {
      required bool fitShape,
    }) async {
      final reel = Reel(
        name: 'ring',
        backdrop: const Backdrop(
          top: Color(0xFFFFFFFF),
          bottom: Color(0xFFFFFFFF),
          vignette: 0,
        ),
        format: const Format('small', Size(360, 640), pixelRatio: 1),
        scenes: [
          Scene(
            name: 'one',
            length: 3.s,
            camera: Camera.still(const CameraPose(zoom: 0.5)),
            layers: [
              Layer.screen(
                const Stack(
                  children: [
                    ColoredBox(color: Color(0xFFFFFFFF)),
                    _Round(),
                  ],
                ),
                spotlights: [
                  Spotlight(
                    where: Pick.type<_Round>(),
                    at: 0.s,
                    until: 3.s,
                    zoom: 1,
                    dim: 0,
                    ring: 12,
                    color: const Color(0xFF000000),
                    fitShape: fitShape,
                  ),
                ],
              ),
            ],
          ),
        ],
      );
      final r = ReelRenderer(tester, reel, host: host);
      await r.mount();
      for (var t = 0; t <= 1000; t += 100) {
        await r.seek(Duration(milliseconds: t));
      }
      final image = await r.capture();
      final rgba = (await tester.runAsync(
        () => image.toByteData(format: ImageByteFormat.rawRgba),
      ))!;
      await r.close();
      return (num x, num y) {
        final px = (180 + (x - 196.5) / 2).round();
        final py = (320 + (y - 426) / 2).round();
        return rgba.getUint8((py * image.width + px) * 4) < 80;
      };
    }

    testWidgets('Given a round button, when it is ringed, then the ring '
        'runs round the circle, not round a rounded box', (tester) async {
      // The ring is 12 wide round a circle of 100 at (150, 250): the middle
      // of its top, and the box's corner, which a rounded box's ring covers
      // and a circle's ring does not.
      final fit = await ringed(tester, fitShape: true);
      expect(fit(150, 194), isTrue);
      expect(fit(100, 200), isFalse);
      final box = await ringed(tester, fitShape: false);
      expect(box(150, 194), isTrue);
      expect(box(100, 200), isTrue);
    });
  });
}
