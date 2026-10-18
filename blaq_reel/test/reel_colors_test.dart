import 'dart:ui';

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
    expect(c.top, const Color(0xFF102030));
    expect(c.bottom, const Color(0xFF102030));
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

  test('Given a ground, then it is light only when its middle is', () {
    expect(
      ReelColors.isLight(const Color(0xFFF1F1F3), const Color(0xFFDDDDDF)),
      isTrue,
    );
    expect(
      ReelColors.isLight(const Color(0xFF101010), const Color(0xFF000000)),
      isFalse,
    );
  });
}
