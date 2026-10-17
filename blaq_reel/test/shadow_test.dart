import 'dart:ui' show ImageByteFormat;

import 'package:blaq_reel/blaq_reel.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

final _host = ReelHost(
  wrap: (screen) =>
      Directionality(textDirection: TextDirection.ltr, child: screen),
);

void main() {
  testWidgets('Given a phone with its own shadow in the first scene, when a '
      'still is taken, then the shadow is soft, not a solid block', (
    tester,
  ) async {
    // Given a white ground and one phone, drawn at half size in a small
    // frame: its foot at y 533, its shadow 18 below and blurred by 35
    final reel = Reel(
      name: 'shadow',
      backdrop: const Backdrop(
        top: Color(0xFFFFFFFF),
        bottom: Color(0xFFFFFFFF),
        vignette: 0,
      ),
      format: const Format('small', Size(360, 640), pixelRatio: 1),
      scenes: [
        Scene(
          name: 'one',
          length: 2.s,
          camera: Camera.still(const CameraPose(zoom: 0.5)),
          layers: [Layer.screen(const ColoredBox(color: Color(0xFFFFFFFF)))],
        ),
      ],
    );
    final r = ReelRenderer(tester, reel, host: _host);
    // When it is mounted (its first paint) and drawn at a moment
    await r.mount();
    await r.seek(1.s);
    final image = await r.capture();
    final rgba = (await tester.runAsync(
      () => image.toByteData(format: ImageByteFormat.rawRgba),
    ))!;
    int red(int x, int y) => rgba.getUint8((y * image.width + x) * 4);

    // Then just past where a solid shadow would end, the ground is shaded
    // (a blur spreads there; a solid block stops dead at y 551)
    expect(red(180, 566), lessThan(250));
    // And it fades: lighter further out, and the far ground untouched
    expect(red(180, 600), greaterThan(red(180, 566)));
    // (white but for the ground's dither, a step or two at most)
    expect(red(4, 636), greaterThanOrEqualTo(252));
    // And the flag is back on for the test's end-of-test check
    expect(debugDisableShadows, isTrue);
    await r.close();
  });
}
