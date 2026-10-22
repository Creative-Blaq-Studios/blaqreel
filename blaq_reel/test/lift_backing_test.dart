import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:blaq_reel/src/part_shape.dart';
import 'package:blaq_reel/src/shot/backing.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _ground = Color(0xFF2050E0);
const _ink = Color(0xFF000000);

/// A row that draws to the very corners of its slot (a letter in each) and
/// nothing between: what a list row with no background of its own is.
class _Row extends StatelessWidget {
  const _Row();

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 200,
    height: 48,
    child: Stack(
      children: [
        Positioned(left: 0, top: 0, width: 4, height: 4, child: _Ink()),
        Positioned(right: 0, top: 0, width: 4, height: 4, child: _Ink()),
        Positioned(left: 0, bottom: 0, width: 4, height: 4, child: _Ink()),
        Positioned(right: 0, bottom: 0, width: 4, height: 4, child: _Ink()),
      ],
    ),
  );
}

class _Ink extends StatelessWidget {
  const _Ink();

  @override
  Widget build(BuildContext context) => const ColoredBox(color: _ink);
}

/// The RGBA of [key]'s boundary, one pixel a point.
Future<(int, Uint8List)> _pixels(WidgetTester tester, GlobalKey key) async {
  final ro = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
    final image = await ro.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final width = image.width;
    image.dispose();
    return (width, bytes!.buffer.asUint8List());
  }))!;
}

Color _at((int, Uint8List) image, int x, int y) {
  final (width, rgba) = image;
  final i = (y * width + x) * 4;
  return Color.fromARGB(rgba[i + 3], rgba[i], rgba[i + 1], rgba[i + 2]);
}

void main() {
  testWidgets('Given a row lifted on a backing with round corners, when it '
      'is drawn, then the letters in its corners are drawn and the backing '
      'shows behind it', (tester) async {
    // Given a row with ink in each corner, lifted on a backing whose
    // corners are well inside those letters
    final key = GlobalKey();
    final ground = ValueNotifier<Color>(_ground);
    addTearDown(ground.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: RepaintBoundary(
            key: key,
            child: LiftBacking(
              of: () => (ground, const PartShape.superellipse(16)),
              child: const _Row(),
            ),
          ),
        ),
      ),
    );

    // When it is drawn
    final image = await _pixels(tester, key);

    // Then every corner's letter is there, not cut to the backing's corners
    for (final (x, y) in [(1, 1), (198, 1), (1, 46), (198, 46)]) {
      expect(_at(image, x, y), _ink, reason: 'the corner at ($x, $y)');
    }
    // And the backing fills behind the row's middle
    expect(_at(image, 100, 24), _ground);
  });

  testWidgets('Given a part that draws its own background, when it lifts, '
      'then nothing is painted behind it', (tester) async {
    // Given no backing (the part has its own)
    final key = GlobalKey();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: RepaintBoundary(
            key: key,
            child: LiftBacking(of: () => null, child: const _Row()),
          ),
        ),
      ),
    );

    // When it is drawn
    final image = await _pixels(tester, key);

    // Then its middle is still clear
    expect(_at(image, 100, 24).a, 0);
  });
}
