// The look a fresh-install rehearsal found wanting: a row that lifts with
// no background of its own, a ghost's corners, a scene fading in from
// nothing (a zoom-through), and the status bar a screen is drawn under.
import 'package:blaq_reel/blaq_reel.dart';
import 'package:blaq_reel/src/part_shape.dart';
import 'package:blaq_reel/src/shot/film_stage.dart' show fadeScene;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('the outline of what holds a part', () {
    testWidgets('Given a row in a card, then the row draws no outline and '
        'the card round it draws its continuous corners', (tester) async {
      // Given a card in continuous corners holding two rows that draw
      // nothing of their own but a line between them
      const row = ValueKey('row'), card = ValueKey('card');
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: DecoratedBox(
              key: card,
              decoration: ShapeDecoration(
                color: const Color(0xFFFFFFFF),
                shape: RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(22),
                ),
              ),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(key: row, width: 300, height: 64),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: Color(0xFFEEEEEE))),
                    ),
                    child: SizedBox(width: 300, height: 64),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // Then the row has no outline of its own
      expect(PartShape.of(tester.element(find.byKey(row))), isNull);
      // And the card round it draws one: what a lifted row's background and
      // its patch take their corners from
      final box = tester.renderObject<RenderBox>(find.byKey(card));
      expect(
        PartShape.drawnBy(box),
        const PartShape(PartShapeKind.superellipse, 22),
      );
    });
  });

  group('a scene fading in from nothing', () {
    testWidgets('Given a scene at no opacity, then it is still painted, so '
        'its screen can be read; an Opacity of 0 would never paint it', (
      tester,
    ) async {
      final faded = GlobalKey(), hidden = GlobalKey();
      Widget screen(GlobalKey key) => RepaintBoundary(
        key: key,
        child: const ColoredBox(
          color: Color(0xFF3366FF),
          child: SizedBox(width: 20, height: 20),
        ),
      );
      // Given two scenes at opacity 0, one through fadeScene
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              fadeScene(0, screen(faded)),
              Opacity(opacity: 0, child: screen(hidden)),
            ],
          ),
        ),
      );

      RenderRepaintBoundary boundary(GlobalKey k) =>
          k.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      // Then the one through fadeScene has painted (its parts can be found
      // and their grounds read), the plain Opacity's never has
      expect(boundary(faded).debugNeedsPaint, isFalse);
      expect(boundary(hidden).debugNeedsPaint, isTrue);
      // And it draws nothing
      expect(find.byType(ColorFiltered), findsOneWidget);
      // While a scene part of the way in is a plain fade, and a whole one
      // is left as it is
      expect(fadeScene(0.5, const SizedBox()), isA<Opacity>());
      final whole = const SizedBox();
      expect(fadeScene(1, whole), same(whole));
    });
  });

  group('the status bar', () {
    testWidgets('Given the default, then it draws the time, the island and '
        'the icons in the screen\'s top inset', (tester) async {
      // Given the phone's top inset
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 393, height: 59, child: ReelStatusBar()),
          ),
        ),
      );

      // Then the time is there, left of the island, in the bar's ink
      final time = tester.widget<Text>(find.text('9:41'));
      expect(time.style!.color, const Color(0xFF111114));
      expect(tester.getCenter(find.text('9:41')).dx, lessThan(393 / 3));
      // And the island sits in the middle, the icons on the right
      final island = find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is ShapeDecoration &&
            (w.decoration as ShapeDecoration).shape is StadiumBorder,
      );
      expect(tester.getCenter(island).dx, closeTo(393 / 2, 0.5));
      expect(tester.getSize(island), const Size(125, 37));
      final icons = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.size == const Size(78, 13),
      );
      expect(tester.getCenter(icons).dx, greaterThan(393 * 2 / 3));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Given a dark app, then it draws in the colour given, with '
        'no island if asked', (tester) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 393,
            height: 59,
            child: ReelStatusBar(color: Color(0xFFFFFFFF), island: false),
          ),
        ),
      );
      final time = tester.widget<Text>(find.text('9:41'));
      expect(time.style!.color, const Color(0xFFFFFFFF));
      expect(find.byType(DecoratedBox), findsNothing);
    });
  });
}
