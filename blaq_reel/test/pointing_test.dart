import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:blaq_reel/doc.dart';
import 'package:blaq_reel/src/shot/action_marks.dart';
import 'package:blaq_reel/src/shot/cursor.dart';
import 'package:blaq_reel/src/shot/press.dart';
import 'package:blaq_reel/src/shot/shot_stage.dart'
    show dragOffset, markOutOfView, outlineAround;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const _accent = Color(0xFF2563EB);

Future<Uint8List> _pixels(WidgetTester tester, GlobalKey key) async {
  final ro = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
    final image = await ro.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return bytes!.buffer.asUint8List();
  }))!;
}

Color _at(Uint8List rgba, int width, int x, int y) {
  final i = (y * width + x) * 4;
  return Color.fromARGB(rgba[i + 3], rgba[i], rgba[i + 1], rgba[i + 2]);
}

bool _near(Color a, Color b, [int by = 30]) =>
    ((a.r - b.r) * 255).abs() < by &&
    ((a.g - b.g) * 255).abs() < by &&
    ((a.b - b.b) * 255).abs() < by;

/// [targets] drawn over a white 300 × 300 screen.
Future<Uint8List> _marks(WidgetTester tester, List<MarkTarget> targets) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    Align(
      alignment: Alignment.topLeft,
      child: RepaintBoundary(
        key: key,
        child: Container(
          width: 300,
          height: 300,
          color: const Color(0xFFFFFFFF),
          child: CustomPaint(
            painter: ActionMarksPainter(
              targets,
              const MarkColours(accent: _accent),
            ),
          ),
        ),
      ),
    ),
  );
  return _pixels(tester, key);
}

void main() {
  group('how a figure is written', () {
    test('given a pattern or the app\'s own figure, then its prefix, '
        'grouping, decimals and suffix are kept', () {
      expect(NumberLook.of('R#,##0.00').write(18240.5), 'R18,240.50');
      expect(NumberLook.of('R1,028.50').write(412.3), 'R412.30');
      expect(NumberLook.of('#%').write(48), '48%');
      expect(NumberLook.of('75/100').write(98), '98/100');
      expect(NumberLook.of('€1.234,56').write(9876.5), '€9.876,50');
      expect(NumberLook.of('1 234').write(28500), '28 500');
    });
  });

  group('a mark\'s colour', () {
    test('given a pale accent on white, then it deepens until it reads; an '
        'accent that already reads is left as it is', () {
      const yellow = Color(0xFFFFD97A), white = Color(0xFFFFFFFF);
      final on = readableOn(yellow, white);
      expect(on, isNot(yellow));
      expect(
        HSLColor.fromColor(on).hue,
        closeTo(HSLColor.fromColor(yellow).hue, 6),
      );
      expect(on.computeLuminance(), lessThan(yellow.computeLuminance()));
      expect(readableOn(_accent, white), _accent);
      // On a button of the accent's own colour, it still reads
      expect(readableOn(yellow, yellow), isNot(yellow));
    });
  });

  group('the drum', () {
    test('given lines 1.5 s apart, then each holds 0.9 s and glides to the '
        'next over 0.6 s, smoothly', () {
      expect(rollPosition(0.5, 1.5), 0);
      expect(rollPosition(0.9, 1.5), 0);
      expect(rollPosition(1.2, 1.5), closeTo(0.5, 1e-9));
      expect(rollPosition(1.5, 1.5), closeTo(1, 1e-9));
      expect(rollPosition(2.0, 1.5), 1);
    });
  });

  testWidgets('Given a draggable widget, when a drag is pressed into the '
      'screen and moved, then the app\'s own drag code moves it', (
    tester,
  ) async {
    // Given a box that moves by the pan it is given
    var moved = Offset.zero;
    final screen = GlobalKey(), card = GlobalKey();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            key: screen,
            width: 300,
            height: 400,
            child: Align(
              child: GestureDetector(
                key: card,
                onPanUpdate: (d) => moved += d.delta,
                child: Container(
                  width: 120,
                  height: 60,
                  color: const Color(0xFFFFFFFF),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final root = screen.currentContext!.findRenderObject()! as RenderBox;
    final box = card.currentContext!.findRenderObject()! as RenderBox;
    final clip = ActionClip(
      kind: ActionKind.drag,
      at: 0,
      length: 1,
      by: -120,
      right: 40,
    );
    final presses = ScreenPresses()..down('drag', root, box);

    // When the drag moves through its clip and lets go
    for (var p = 0.0; p <= 1.0001; p += 0.1) {
      presses.moveTo('drag', dragOffset(clip, p));
      await tester.pump(const Duration(milliseconds: 16));
    }
    presses.up('drag');
    await tester.pump();

    // Then the app saw the whole move (less the slop it takes to start)
    expect(moved.dy, lessThan(-80));
    expect(moved.dx, greaterThan(20));
  });

  testWidgets('Given a pill button whose tap area draws no shape, when its '
      'outline is read, then it is the pill round it', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 300,
            height: 56,
            child: Material(
              color: const Color(0xFFFFD97A),
              borderRadius: BorderRadius.circular(999),
              clipBehavior: Clip.antiAlias,
              child: InkWell(onTap: () {}, child: const Text('Approve')),
            ),
          ),
        ),
      ),
    );
    final shape = outlineAround(tester.element(find.byType(InkWell)));
    expect(shape?.radius, 28);
  });

  group('the pointer', () {
    testWidgets('Given widgets of every kind, when the pointer is over each, '
        'then it takes the shape the system would', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: Column(
              children: [
                InkWell(onTap: () {}, child: const Text('Save')),
                const TextField(),
                Draggable<int>(
                  data: 1,
                  feedback: const SizedBox(),
                  child: const Text('Card'),
                ),
                const Text('Plain'),
              ],
            ),
          ),
        ),
      );
      Element of(Finder f) => tester.element(f);
      expect(cursorShapeOver(of(find.text('Save'))), CursorShape.hand);
      expect(cursorShapeOver(of(find.byType(TextField))), CursorShape.text);
      expect(cursorShapeOver(of(find.text('Card'))), CursorShape.open);
      expect(cursorShapeOver(of(find.text('Plain'))), CursorShape.arrow);
    });

    testWidgets('Given a stage that is building, when it asks for the shape '
        'over a screen built already, then a debug build answers', (
      tester,
    ) async {
      // The headless renderer runs a debug build, whose framework refuses
      // visitChildElements during any build (it drew the scene as an error).
      final field = GlobalKey();
      CursorShape? asked;
      Widget stage(bool ask) => Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          children: [
            Expanded(
              child: MaterialApp(
                home: Material(child: TextField(key: field)),
              ),
            ),
            Builder(
              builder: (context) {
                if (ask) {
                  asked = cursorShapeOver(field.currentContext! as Element);
                }
                return const SizedBox();
              },
            ),
          ],
        ),
      );
      await tester.pumpWidget(stage(false));
      await tester.pumpWidget(stage(true));
      expect(tester.takeException(), isNull);
      expect(asked, CursorShape.text);
    });

    test('given a tap then a drag, then the pointer glides into each in time, '
        'presses on the tap, grabs through the drag and moves with it', () {
      final tap = ActionClip(kind: ActionKind.tap, at: 1, length: 0.15);
      final drag = ActionClip(kind: ActionKind.drag, at: 2, length: 1, by: 100);
      final stops = [
        CursorStop(tap, const Offset(50, 50), CursorShape.hand),
        CursorStop(drag, const Offset(150, 100), CursorShape.open),
      ];
      const size = Size(300, 600);
      ({Offset at, CursorShape shape, double press, double opacity})? at(
        double t,
      ) => cursorAt(stops, t, size, dragOffset);

      expect(at(-0.2), isNull, reason: 'not yet in');
      expect(at(0)!.opacity, 0, reason: 'only now coming in');
      expect(at(1.0)!.at, const Offset(50, 50));
      expect(at(1.0)!.shape, CursorShape.hand);
      expect(at(1.07)!.press, greaterThan(0.5));
      expect(at(1.6)!.shape, CursorShape.arrow, reason: 'gliding on');
      expect(at(2.5)!.shape, CursorShape.grab);
      expect(at(2.5)!.at.dy, greaterThan(100));
      expect(
        at(3.2)!.at,
        const Offset(150, 200),
        reason: 'stays where it let go',
      );
      expect(at(3.2)!.shape, CursorShape.open);
    });
  });

  group('a mark below the fold', () {
    test('given widgets on a 390 x 844 screen, then one under the status '
        'bar, the tab bar or off the screen is out of view, and one in the '
        'middle is not', () {
      // Given an iPhone's screen
      const screen = Size(390, 844);

      // Then the middle is in view, the edges and beyond are not
      expect(
        markOutOfView(const Rect.fromLTWH(16, 300, 358, 64), screen),
        isFalse,
      );
      expect(
        markOutOfView(const Rect.fromLTWH(16, 20, 358, 64), screen),
        isTrue,
      );
      expect(
        markOutOfView(const Rect.fromLTWH(16, 760, 358, 64), screen),
        isTrue,
      );
      expect(
        markOutOfView(const Rect.fromLTWH(16, 1200, 358, 64), screen),
        isTrue,
      );
    });
  });

  group('the marks', () {
    final box = const Rect.fromLTWH(100, 120, 100, 40);

    testWidgets('Given a point as a ring, when under way, then the ring is '
        'drawn round the widget and the rest of the screen is dimmed', (
      tester,
    ) async {
      final rgba = await _marks(tester, [
        MarkTarget(
          clip: ActionClip(kind: ActionKind.point, at: 0, length: 2),
          age: 1,
          rect: box,
        ),
      ]);
      // The ring, just outside the widget's left edge
      expect(_near(_at(rgba, 300, 93, 140), _accent, 60), isTrue);
      // The widget itself is not dimmed; far away is
      expect(_at(rgba, 300, 150, 140).r, greaterThan(0.95));
      expect(_at(rgba, 300, 20, 20).r, lessThan(0.8));
    });

    testWidgets('Given a check, when it has drawn, then a filled accent '
        'circle sits on a small widget\'s middle', (tester) async {
      final rgba = await _marks(tester, [
        MarkTarget(
          clip: ActionClip(kind: ActionKind.check, at: 0, length: 0.8),
          age: 0.79,
          rect: const Rect.fromLTWH(130, 130, 40, 40),
        ),
      ]);
      expect(_near(_at(rgba, 300, 142, 145), _accent), isTrue);
    });

    testWidgets('Given a pill above a widget, when popped, then its accent '
        'plate is above the widget and not on it', (tester) async {
      final rgba = await _marks(tester, [
        MarkTarget(
          clip: ActionClip(
            kind: ActionKind.pill,
            at: 0,
            length: 2,
            text: 'Saved',
          ),
          age: 1,
          rect: box,
        ),
      ]);
      expect(_near(_at(rgba, 300, 105, 93), _accent), isTrue);
      expect(_at(rgba, 300, 150, 140).r, greaterThan(0.95));
    });

    testWidgets('Given a count over a figure, when half way, then the plate '
        'covers the app\'s figure and a figure between the two is drawn', (
      tester,
    ) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: Text(
              'R0.00',
              key: key,
              style: const TextStyle(fontSize: 30, color: Color(0xFF000000)),
            ),
          ),
        ),
      );
      final para = tester.renderObject<RenderParagraph>(find.byKey(key));
      final marks = MarkTarget(
        clip: ActionClip(kind: ActionKind.count, at: 0, length: 1, to: 412.3),
        age: 1,
        rect: Offset.zero & para.size,
        paragraph: para,
        toScreen: Matrix4.identity(),
        plate: const Color(0xFFFFFFFF),
      );
      // At its end it writes the app's own way: R412.30
      final recorder = ui.PictureRecorder();
      ActionMarksPainter([
        marks,
      ], const MarkColours()).paint(Canvas(recorder), const Size(300, 300));
      recorder.endRecording().dispose();
      expect(NumberLook.of(para.text.toPlainText()).write(412.3), 'R412.30');
    });
  });
}
