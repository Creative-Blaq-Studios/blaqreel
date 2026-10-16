import 'package:blaq_reel/blaq_reel.dart';
import 'package:blaq_reel/packs.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'narrated_test.dart'
    show
        exampleSpec,
        exampleTake,
        narratedConfig,
        narratedHost,
        narratedKit,
        partsSpec;

/// [spec] with every look taken out: drawn in Clean Studio throughout.
Map<String, Object?> _clean(Map<String, Object?> spec) => {
  ...spec,
  'lines': [
    for (final l in (spec['lines']! as List).cast<Map<String, Object?>>())
      {...l}..remove('look'),
  ],
  if (spec['end'] is Map) 'end': {...(spec['end']! as Map)}..remove('look'),
}..remove('look');

Reel _build(Map<String, Object?> spec, Format format, {Timing? timing}) =>
    NarratedReel(
      spec: spec,
      kit: narratedKit(TextEditingController()),
      brand: Brand.from(narratedConfig),
      format: format,
      timing: timing,
      end: GlassEnd(
        logo: (t) => const Text('Khumio'),
        logoSize: const Size(340, 110),
        line: 'Spend, say it, done.',
      ),
    ).build('golden');

void main() {
  // Clean Studio as it was drawn before looks became a system: these frames
  // were saved before the refactor, and the `clean` look must match them.
  for (final format in [Format.wide, Format.vertical]) {
    testWidgets('Clean Studio draws the Say it reel as before, '
        '${format.name}', (tester) async {
      // Given the Say it reel with no looks named, and its take
      final reel = _build(_clean(exampleSpec()), format, timing: exampleTake());
      final r = ReelRenderer(tester, reel, host: narratedHost);
      await r.mount();
      // When it is drawn at a line, a push, typing, focus, a lift and the
      // end card
      for (final t in [2.0, 4.95, 9.0, 14.7, 22.3, 26.5]) {
        await r.seek(t.s);
        final image = await r.capture(scale: 0.25);
        // Then each frame is the one saved
        await expectLater(
          image,
          matchesGoldenFile('goldens/clean-${format.name}-$t.png'),
        );
      }
      await r.close();
    });
  }

  testWidgets('Clean Studio acts on named parts as before', (tester) async {
    final reel = _build(partsSpec(), Format.wide);
    final r = ReelRenderer(tester, reel, host: narratedHost);
    await r.mount();
    for (var t = 0.0; t < 6.0; t += 0.25) {
      await r.seek(t.s);
    }
    for (final t in [1.0, 3.0, 5.5]) {
      await r.seek(t.s);
      await expectLater(
        await r.capture(scale: 0.25),
        matchesGoldenFile('goldens/clean-parts-$t.png'),
      );
    }
    await r.close();
  });
}
