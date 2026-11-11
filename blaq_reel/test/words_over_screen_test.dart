import 'package:blaq_reel/src/shot/overlap.dart';
import 'package:blaq_reel/shot.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

List<Offset> _rect(double l, double t, double r, double b) => [
  Offset(l, t),
  Offset(r, t),
  Offset(r, b),
  Offset(l, b),
];

void main() {
  group('overlapDepth', () {
    test('given two boxes apart, then they do not overlap', () {
      expect(overlapDepth(_rect(0, 0, 10, 10), _rect(20, 0, 30, 10)), 0);
    });

    test('given boxes that run 4 points into each other, then the depth is '
        '4', () {
      expect(
        overlapDepth(_rect(0, 0, 10, 10), _rect(6, 2, 30, 8)),
        closeTo(4, 1e-9),
      );
    });

    test('given a tilted screen whose corner only nears a line of words, '
        'then they do not overlap, though their bounding boxes do', () {
      // Given a screen turned 45°, its top corner at (50, 20), and a line
      // of words above and left of that corner
      final screen = [
        const Offset(50, 20),
        const Offset(90, 60),
        const Offset(50, 100),
        const Offset(10, 60),
      ];
      final words = _rect(0, 0, 35, 30);

      // Then the edge between them separates them
      expect(overlapDepth(screen, words), 0);
    });

    test('given a line of words over a screen, then the words cover it; a '
        'graze of a point does not', () {
      final screen = _rect(100, 200, 400, 800);
      expect(wordsCover(screen, [_rect(50, 180, 300, 230)]), isTrue);
      expect(wordsCover(screen, [_rect(50, 150, 300, 201)]), isFalse);
    });
  });

  testWidgets('Given words on the frame, when their lines are read, then '
      'each line is a box where it is drawn, and words faded out are left '
      'out', (tester) async {
    // Given two lines of words near the top of a 540 × 960 frame, and a
    // second text faded out
    TextState state(String id, double opacity) => TextState(
      id: id,
      text: 'Who paid,\nas it happens.',
      size: 20,
      weight: 800,
      color: const Color(0xFF111114),
      visible: true,
      pose: Pose(y: -370, opacity: opacity),
    );
    final texts = [state('text-0', 1), state('text-1', 0)];
    final keys = {'text-0': GlobalKey(), 'text-1': GlobalKey()};
    await tester.binding.setSurfaceSize(const Size(540, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          children: [
            for (final t in texts)
              TextOnFrame(
                state: t,
                centre: const Offset(270, 480),
                width: 492,
                textKey: keys[t.id]!,
              ),
          ],
        ),
      ),
    );

    // When the lines are read
    final words = wordsOnFrame(texts, keys);

    // Then only the shown words, two lines of them, near y = 110
    expect(words.map((w) => w.id), ['text-0']);
    final lines = words.single.lines;
    expect(lines, hasLength(2));
    for (final l in lines) {
      expect(l.every((p) => p.dy > 40 && p.dy < 180), isTrue);
      expect(l.every((p) => p.dx > 0 && p.dx < 540), isTrue);
    }
    // And a screen below them is not covered; one reaching up to them is
    expect(
      lines.any((l) => wordsCover(_rect(70, 200, 470, 900), [l])),
      isFalse,
    );
    expect(wordsCover(_rect(70, 100, 470, 900), lines), isTrue);
  });

  group('the accent words take', () {
    TextState words(Color ink) => TextState(
      id: 'text-0',
      text: 'Shared money, {no awkward chats}.',
      size: 40,
      weight: 800,
      color: ink,
      visible: true,
      pose: const Pose(),
    );
    double contrast(Color a, Color b) {
      final la = a.computeLuminance(), lb = b.computeLuminance();
      return (la > lb ? la + 0.05 : lb + 0.05) /
          (la > lb ? lb + 0.05 : la + 0.05);
    }

    test('given a butter accent and dark words (a light ground), then it is '
        'deepened until it reads on a light ground, in the same hue', () {
      const butter = Color(0xFFF5D36B);
      final drawn = TextOnFrame(
        state: words(const Color(0xFF111114)),
        centre: Offset.zero,
        width: 400,
        textKey: GlobalKey(),
        accent: butter,
      ).readableAccent;
      expect(contrast(drawn, const Color(0xFFF2F2F4)), greaterThan(2.6));
      expect(
        (HSLColor.fromColor(drawn).hue - HSLColor.fromColor(butter).hue).abs(),
        lessThan(2),
      );
    });

    test('given a butter accent as a box behind the words, then the box '
        'keeps the brand\'s butter', () {
      const butter = Color(0xFFF5D36B);
      final boxed = TextState(
        id: 'text-0',
        text: 'Shared money, {no awkward chats}.',
        size: 40,
        weight: 800,
        color: const Color(0xFF111114),
        visible: true,
        pose: const Pose(),
        words: const WordsLook(emphasis: WordEmphasis.box),
      );
      expect(
        TextOnFrame(
          state: boxed,
          centre: Offset.zero,
          width: 400,
          textKey: GlobalKey(),
          accent: butter,
        ).readableAccent,
        butter,
      );
    });

    test('given an accent that already reads, then it is drawn as it is', () {
      const deep = Color(0xFF9C6B00);
      expect(
        TextOnFrame(
          state: words(const Color(0xFF111114)),
          centre: Offset.zero,
          width: 400,
          textKey: GlobalKey(),
          accent: deep,
        ).readableAccent,
        deep,
      );
    });
  });
}
