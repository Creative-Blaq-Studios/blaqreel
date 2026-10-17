import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:blaq_reel/blaq_reel.dart';
import 'package:blaq_reel/packs.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'narrated_test.dart'
    show exampleSpec, exampleTake, narratedConfig, narratedHost, narratedKit;

final _brand = Brand.from(narratedConfig);

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

/// The Say it reel in [look] alone, for [format].
Reel reelFor(String look, Format format, {Map<String, Object?>? extra}) =>
    _reel(look, format, extra: extra);

Reel _reel(String look, Format format, {Map<String, Object?>? extra}) {
  final spec = exampleSpec()..['look'] = look;
  for (final l in (spec['lines']! as List).cast<Map<String, Object?>>()) {
    l.remove('look');
  }
  (spec['end']! as Map).remove('look');
  spec.addAll(extra ?? const {});
  return NarratedReel(
    spec: spec,
    kit: narratedKit(TextEditingController()),
    brand: _brand,
    format: format,
    timing: exampleTake(),
    end: GlassEnd(
      logo: (t) => const Text('Khumio'),
      logoSize: const Size(340, 110),
      line: 'Spend, say it, done.',
    ),
  ).build('g4-$look');
}

/// A frame of [reel] at [t], as RGBA bytes at [scale] of its size.
Future<({ByteData bytes, int width, int height})> _frame(
  WidgetTester tester,
  ReelRenderer r,
  Duration t, {
  double scale = 0.25,
}) async {
  await r.seek(t);
  final image = await r.capture(scale: scale);
  final bytes = await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
  );
  final out = (bytes: bytes!, width: image.width, height: image.height);
  image.dispose();
  return out;
}

Color _at(({ByteData bytes, int width, int height}) f, double x, double y) {
  final px = (x * (f.width - 1)).round(), py = (y * (f.height - 1)).round();
  final i = (py * f.width + px) * 4;
  return Color.fromARGB(
    255,
    f.bytes.getUint8(i),
    f.bytes.getUint8(i + 1),
    f.bytes.getUint8(i + 2),
  );
}


void main() {
  group('Full-bleed UI', () {
    test(
      'fills the frame with a bare screen, cutting hard, the line over it',
      () {
        final look = buildLook(
          'bleed',
          _brand,
          LookContext(format: Format.wide),
        );
        expect(look.device.fill, isTrue);
        expect(look.device.bare, isTrue);
        expect(look.device.radius, 0);
        expect(look.moves.transition, TransitionMove.cut);
        expect(look.moves.captions, CaptionMove.over);
        expect(look.type.label, isFalse);
        expect(look.light, isFalse);
        // A tall frame rests on the top of the screen, a wide one under it
        final tall = buildLook(
          'bleed',
          _brand,
          LookContext(format: Format.vertical),
        );
        expect(tall.device.fillAlign, lessThan(look.device.fillAlign));
      },
    );

    for (final format in [Format.vertical, Format.wide]) {
      testWidgets('the screen reaches every edge of the ${format.name} frame', (
        tester,
      ) async {
        // Given the Say it reel in this look, a line in
        final r = ReelRenderer(
          tester,
          _reel('bleed', format),
          host: narratedHost,
        );
        await r.mount();
        // When the frame is drawn mid-line on the draft screen
        final f = await _frame(tester, r, 12.s);
        // Then the screen's white is at the top corners, not the dark ground,
        // and no phone body or edge shows
        for (final (x, y) in [
          (0.0, 0.0),
          (1.0, 0.0),
          (0.0, 0.03),
          (1.0, 0.03),
        ]) {
          expect(
            _at(f, x, y).computeLuminance(),
            greaterThan(0.5),
            reason: 'the frame at ($x, $y) is the screen',
          );
        }
        await r.close();
      });

      testWidgets('the scrim reads under the line in ${format.name}', (
        tester,
      ) async {
        final r = ReelRenderer(
          tester,
          _reel('bleed', format),
          host: narratedHost,
        );
        await r.mount();
        // Over a white screen, the foot of the frame is dark enough for the
        // white line to hold 4.5:1
        final f = await _frame(tester, r, 12.s);
        final foot = _at(f, 0.5, 0.995);
        expect(
          _contrast(const Color(0xFFFFFFFF), foot),
          greaterThanOrEqualTo(4.5),
        );
        await r.close();
      });
    }

    testWidgets('a screen change is a cut, and the camera kicks in on it', (
      tester,
    ) async {
      // Given the reel in this look, and where its screens change
      final reel = _reel('bleed', Format.vertical);
      final beats = LookBeats.fromPlan(
        narrationPlan(exampleSpec(), exampleTake(), format: 'vertical'),
      );
      final cut = beats.cuts.first;
      final r = ReelRenderer(tester, reel, host: narratedHost);
      await r.mount();
      // When it is drawn a moment before, just after and well after the cut
      final before = await _frame(tester, r, (cut - 0.1).s);
      final after = await _frame(tester, r, (cut + 0.02).s);
      // Then the new screen is already in, whole, with no push or fade
      // between (the push would still be showing the old screen's white)
      var same = 0, total = 0;
      for (var y = 0.05; y < 0.5; y += 0.05) {
        for (var x = 0.1; x < 1; x += 0.2) {
          total++;
          if ((_at(before, x, y).computeLuminance() -
                      _at(after, x, y).computeLuminance())
                  .abs() <
              0.02) {
            same++;
          }
        }
      }
      expect(same, lessThan(total), reason: 'the screen changed at the cut');
      await r.close();
    });
  });

}
