import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:blaq_reel/shot.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// [ground] at [t], as RGBA, 90 × 160.
Future<Uint8List> _draw(WidgetTester tester, Backdrop ground, double t) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    Align(
      alignment: Alignment.topLeft,
      child: RepaintBoundary(
        key: key,
        child: SizedBox(
          width: 90,
          height: 160,
          child: BackdropView(ground, seconds: t),
        ),
      ),
    ),
  );
  final ro = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
    final image = await ro.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return bytes!.buffer.asUint8List();
  }))!;
}

int _diff(Uint8List a, Uint8List b) {
  var most = 0;
  for (var i = 0; i < a.length; i++) {
    final d = (a[i] - b[i]).abs();
    if (d > most) most = d;
  }
  return most;
}

void main() {
  const light = [Color(0xFFF4F4F6), Color(0xFFE3E3E8)];
  const dark = [Color(0xFF0B1020), Color(0xFF1E1B4B)];
  const moving = [Color(0xFF4338CA), Color(0xFFDB2777), Color(0xFF22D3EE)];

  for (final p in GroundPattern.values) {
    for (final (name, gradient) in [('light', light), ('dark', dark)]) {
      testWidgets('Given a $name ${p.key} ground, when drawn twice at one '
          'moment, then the pixels match; and four seconds on, it has moved', (
        tester,
      ) async {
        final ground = Backdrop(gradient, move: GroundMove(p, colours: moving));

        final a = await _draw(tester, ground, 3);
        final b = await _draw(tester, ground, 3);
        final later = await _draw(tester, ground, 7);

        expect(_diff(a, b), 0, reason: 'the same moment draws the same');
        expect(_diff(a, later), greaterThan(0), reason: 'it moves');
      });
    }
  }

  testWidgets('Given a moving ground with no colours of its own, when drawn, '
      'then it moves in tones of its gradient', (tester) async {
    const ground = Backdrop(light, move: GroundMove(GroundPattern.drift));
    final a = await _draw(tester, ground, 1);
    final b = await _draw(tester, ground, 9);
    expect(_diff(a, b), greaterThan(0));
  });

  testWidgets('Given a still ground, when drawn at two moments, then it does '
      'not change', (tester) async {
    const ground = Backdrop(light);
    expect(
      _diff(await _draw(tester, ground, 1), await _draw(tester, ground, 9)),
      0,
    );
  });
}
