import 'package:blaq_reel/src/stage3d/paint_hidden.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Counting extends CustomPainter {
  int paints = 0;
  @override
  void paint(Canvas canvas, Size size) => paints++;
  @override
  bool shouldRepaint(_Counting old) => true;
}

void main() {
  testWidgets(
    'Given a child under PaintSkipped, when skip is set, then it is laid out '
    'but never painted, and it paints again once skip is cleared',
    (tester) async {
      // Given
      final painter = _Counting();
      Widget at(bool skip) => Center(
        child: PaintSkipped(
          skip: skip,
          child: SizedBox(
            width: 40,
            height: 30,
            child: CustomPaint(painter: painter),
          ),
        ),
      );

      // When
      await tester.pumpWidget(at(true));

      // Then
      expect(painter.paints, 0);
      expect(tester.getSize(find.byType(CustomPaint).last), const Size(40, 30));

      // When
      await tester.pumpWidget(at(false));

      // Then
      expect(painter.paints, 1);
    },
  );
}
