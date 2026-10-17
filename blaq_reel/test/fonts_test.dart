import 'package:blaq_reel/blaq_reel.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'narrated_test.dart' show narratedHost;

double _width(String text, String family) => (TextPainter(
  text: TextSpan(
    text: text,
    style: TextStyle(fontFamily: family, fontSize: 40),
  ),
  textDirection: TextDirection.ltr,
)..layout()).width;

void main() {
  group('bundled fonts', () {
    test('every one names its files, its licence and its credit', () {
      for (final f in bundledFonts) {
        expect(f.family, startsWith('packages/blaq_reel/'));
        expect(f.files, isNotEmpty);
        expect(f.licence, endsWith('.txt'));
        expect(f.credit, contains('Copyright'));
      }
    });

    testWidgets('a reel loads them, so a look can draw in its own face', (
      tester,
    ) async {
      // Given a reel and the test font, which draws every glyph a full em
      final reel = Reel(
        name: 'fonts',
        format: Format.wide,
        scenes: [
          Scene(
            name: 'a',
            length: 1.s,
            camera: Camera.still(const CameraPose()),
          ),
        ],
        backdrop: const Backdrop(
          top: Color(0xFFFFFFFF),
          bottom: Color(0xFFFFFFFF),
        ),
      );
      expect(_width('WWW', antonFamily), _width('iii', antonFamily));
      // When the reel is mounted
      final r = ReelRenderer(tester, reel, host: narratedHost);
      await r.mount();
      // Then Anton draws with its own widths: narrow letters are narrower
      expect(_width('iii', antonFamily), lessThan(_width('WWW', antonFamily)));
      await r.close();
    });

    testWidgets('its licence is registered with Flutter', (tester) async {
      // Given a reel mounted, which loads the faces
      final reel = Reel(
        name: 'fonts',
        format: Format.wide,
        scenes: [
          Scene(
            name: 'a',
            length: 1.s,
            camera: Camera.still(const CameraPose()),
          ),
        ],
        backdrop: const Backdrop(
          top: Color(0xFFFFFFFF),
          bottom: Color(0xFFFFFFFF),
        ),
      );
      final r = ReelRenderer(tester, reel, host: narratedHost);
      await r.mount();
      // When Flutter lists its licences
      final entries = await tester.runAsync(LicenseRegistry.licenses.toList);
      // Then Anton's is among them, in full
      final anton = entries!.where((e) => e.packages.contains(antonFamily));
      expect(anton, hasLength(1));
      final text = anton.single.paragraphs.map((p) => p.text).join('\n');
      expect(text, contains('SIL OPEN FONT LICENSE Version 1.1'));
      expect(text, contains('The Anton Project Authors'));
      await r.close();
    });

    test('an unknown family is refused', () {
      expect(
        () => loadBundledFont('packages/blaq_reel/Nope'),
        throwsArgumentError,
      );
    });
  });
}
