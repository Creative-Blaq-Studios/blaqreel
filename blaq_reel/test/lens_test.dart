import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:blaq_reel/blaq_reel.dart';
import 'package:blaq_reel/src/lens.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fine black and white stripes, 3 units a period: all edge, so how much of
/// it is left says how sharp a part of the frame is.
class _Stripes extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF000000),
    );
    for (var x = 0.0; x < size.width; x += 3) {
      canvas.drawRect(
        Rect.fromLTWH(x, 0, 1.5, size.height),
        Paint()..color = const Color(0xFFFFFFFF),
      );
    }
  }

  @override
  bool shouldRepaint(_Stripes old) => false;
}

/// The stripes through [lens], as RGBA at one pixel to the unit.
Future<Uint8List> _shoot(
  WidgetTester tester,
  Lens? lens, {
  double ratio = 1,
}) async {
  tester.view.physicalSize = Size(320 * ratio, 180 * ratio);
  tester.view.devicePixelRatio = ratio;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  final snap = SnapshotController(allowSnapshotting: true);
  addTearDown(snap.dispose);
  final painter = LensPainter()
    ..lens = lens
    ..center = const Offset(160, 90);
  addTearDown(painter.dispose);
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: RepaintBoundary(
        key: key,
        child: SnapshotWidget(
          controller: snap,
          painter: painter,
          mode: SnapshotMode.permissive,
          child: CustomPaint(painter: _Stripes(), size: const Size(320, 180)),
        ),
      ),
    ),
  );
  snap.clear();
  await tester.pump();
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await tester.runAsync(() => boundary.toImage());
  final data = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.rawRgba),
  );
  return data!.buffer.asUint8List();
}

/// How much edge there is in [area] of a 320-wide RGBA picture: the sum of
/// the steps between neighbours across it.
int _edges(Uint8List px, Rect area) {
  var sum = 0;
  for (var y = area.top.toInt(); y < area.bottom; y++) {
    for (var x = area.left.toInt(); x < area.right - 1; x++) {
      sum += (px[(y * 320 + x) * 4] - px[(y * 320 + x + 1) * 4]).abs();
    }
  }
  return sum;
}

void main() {
  group('Lens', () {
    const lens = Lens(blur: 8, band: 0.1, reach: 0.5, bloom: 0.4);

    test('a missing lens is the other with no blur, so one eases in', () {
      expect(Lens.lerp(null, null, 0.5), isNull);
      expect(Lens.lerp(null, lens, 0.25)!.blur, closeTo(2, 1e-9));
      expect(Lens.lerp(lens, null, 0.75)!.blur, closeTo(2, 1e-9));
      expect(Lens.lerp(lens, null, 1)!.active, isFalse);
      final other = lens.moved(const Offset(0.2, 0));
      final mid = Lens.lerp(lens, other, 0.5)!;
      expect(mid.focus.dx, closeTo(0.1, 1e-9));
      expect(mid.blur, 8);
    });

    test('scaled and moved change only what they say', () {
      final s = lens.scaled(0.5);
      expect(s.blur, 4);
      expect(s.bloom, closeTo(0.2, 1e-9));
      expect(s.band, lens.band);
      final m = lens.moved(const Offset(0.1, -0.1));
      expect(m.focus, const Offset(0.1, -0.1));
      expect(m.blur, lens.blur);
    });

    test('a camera pose carries its lens through a transition nudge', () {
      final pose = const CameraPose(lens: lens).nudged(zoom: 2);
      expect(pose.lens, same(lens));
      expect(pose.zoom, 2);
    });

    testWidgets('the focus stays sharp and what is far from it goes soft', (
      tester,
    ) async {
      // Given fine stripes seen through a lens whose focus is the middle
      final px = await _shoot(tester, lens);
      final sharp = await _shoot(tester, null);
      const middle = Rect.fromLTWH(150, 82, 20, 16);
      const corner = Rect.fromLTWH(0, 0, 60, 40);
      // Then the middle keeps its edges, as the world without a lens has them
      expect(_edges(px, middle), greaterThan(_edges(sharp, middle) * 0.9));
      // And the corner has lost most of them
      expect(_edges(px, corner), lessThan(_edges(sharp, corner) * 0.35));
    });

    testWidgets('the blur is the same at any pixel ratio', (tester) async {
      // Given the same world snapshotted at one pixel to the unit and at two
      const corner = Rect.fromLTWH(0, 0, 60, 40);
      Future<double> kept(double ratio) async =>
          _edges(await _shoot(tester, lens, ratio: ratio), corner) /
          _edges(await _shoot(tester, null, ratio: ratio), corner);
      // Then the share of its edges that survive the blur does not depend on
      // how many pixels it was drawn in
      expect(await kept(2), closeTo(await kept(1), 0.08));
    });

    testWidgets('a lens with no blur leaves the world as it is', (
      tester,
    ) async {
      final plain = await _shoot(tester, const Lens(blur: 0));
      final none = await _shoot(tester, null);
      expect(plain, none);
    });

    testWidgets('a slanting zone is sharp along its length', (tester) async {
      // Given a long, thin zone turned to run left to right
      const band = Lens(blur: 8, band: 0.05, reach: 0.5, stretch: 6);
      final px = await _shoot(tester, band);
      final sharp = await _shoot(tester, null);
      // Then the stripes keep their edges along the middle row, and lose them
      // well above it
      const along = Rect.fromLTWH(115, 84, 50, 12);
      const above = Rect.fromLTWH(135, 8, 50, 16);
      expect(_edges(px, along), greaterThan(_edges(sharp, along) * 0.6));
      expect(_edges(px, above), lessThan(_edges(sharp, above) * 0.4));
    });
  });
}
