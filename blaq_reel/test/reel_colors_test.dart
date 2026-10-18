import 'dart:ui';

import 'package:blaq_reel/src/backdrop.dart';
import 'package:blaq_reel/src/looks/colors.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Given a spec\'s colors, then each is read, a single ground is top '
      'and bottom, and an eight-digit colour keeps its opacity', () {
    final c = ReelColors.of({
      'ground': '#102030',
      'ink': '#FFFFFF',
      'plate': '#00000080',
      'label': 'not a colour',
    })!;
    expect(c.ground, const [Color(0xFF102030)]);
    expect(c.ink, const Color(0xFFFFFFFF));
    expect(c.plate, const Color(0x80000000));
    expect(c.label, isNull);
  });

  test('Given a ground of two colours, then they are its top and bottom', () {
    final c = ReelColors.of({
      'ground': ['#FFFFFF', '#000000'],
    })!;
    expect(
      (c.top, c.bottom),
      (const Color(0xFFFFFFFF), const Color(0xFF000000)),
    );
  });

  test(
    'Given no colours, or none that read, then there is nothing to wear',
    () {
      expect(ReelColors.of(null), isNull);
      expect(ReelColors.of(const {}), isNull);
      expect(ReelColors.of({'ink': 'red'}), isNull);
    },
  );

  test('Given a ground, then it is light only when its colours are on '
      'average', () {
    expect(
      ReelColors.isLight(const [Color(0xFFF1F1F3), Color(0xFFDDDDDF)]),
      isTrue,
    );
    expect(
      ReelColors.isLight(const [Color(0xFF101010), Color(0xFF000000)]),
      isFalse,
    );
  });

  test('Given a gradient of three colours at stops and an angle, then the '
      'backdrop draws exactly it, without the look\'s glows', () {
    final c = ReelColors.of({
      'ground': {
        'colors': ['#1E3A8A', '#7C3AED', '#0B1220'],
        'stops': [0, 0.55, 1],
        'angle': 160,
      },
    })!;
    final b = c.backdrop(
      const Backdrop(
        top: Color(0xFFFFFFFF),
        bottom: Color(0xFFFFFFFF),
        glows: [Glow(Color(0xFFFFD97A))],
        vignette: 0.4,
      ),
    )!;
    expect(b.colors, const [
      Color(0xFF1E3A8A),
      Color(0xFF7C3AED),
      Color(0xFF0B1220),
    ]);
    expect(b.stops, [0, 0.55, 1]);
    expect(b.angle, 160);
    expect(b.glows, isEmpty);
    expect(b.vignette, 0.4);
    expect(b.light, isFalse);
  });

  test('Given stops that do not match the colours, then they are spaced '
      'evenly, top to bottom', () {
    final c = ReelColors.of({
      'ground': {
        'colors': ['#FFFFFF', '#000000'],
        'stops': [0.2],
      },
    })!;
    expect(c.groundStops, isNull);
    expect(c.groundAngle, 180);
  });
}
