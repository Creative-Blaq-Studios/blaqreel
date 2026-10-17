import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:blaq_reel/blaq_reel.dart';
import 'package:blaq_reel/packs.dart';
import 'package:blaq_reel/palette.dart' as pal;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

/// Three apps: Khumio's butter on cool greys, a teal one and a red one.
const _brands = {
  'khumio': Brand(
    ink: Color(0xFF17181A),
    accent: Color(0xFFFFD97A),
    paper: Color(0xFFF1F1F3),
    display: 'Roboto',
    text: 'Roboto',
  ),
  'teal': Brand(
    ink: Color(0xFF0E1A1B),
    accent: Color(0xFF14B8A6),
    paper: Color(0xFFF0F4F4),
    display: 'Roboto',
    text: 'Roboto',
  ),
  'red': Brand(
    ink: Color(0xFF1C1314),
    accent: Color(0xFFE5484D),
    paper: Color(0xFFF6F1F1),
    display: 'Roboto',
    text: 'Roboto',
  ),
};

/// How far apart two hues are, in degrees, 0 to 180.
double _hueGap(double a, double b) {
  final d = (a - b).abs() % 360;
  return d > 180 ? 360 - d : d;
}

/// [paint] drawn on the vertical stage, shrunk to [w] pixels wide.
Future<ByteData> _draw(
  WidgetTester tester,
  void Function(Canvas canvas, Size stage) paint, {
  double w = 135,
}) async {
  final stage = Format.vertical.logical;
  final k = w / stage.width;
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec)..scale(k);
  paint(canvas, stage);
  final pic = rec.endRecording();
  final bytes = await tester.runAsync(() async {
    final img = await pic.toImage(w.round(), (stage.height * k).round());
    return img.toByteData();
  });
  return bytes!;
}

/// The pixels of [rgba] as ARGB ints, every [step]th, leaving out [skip]
/// (in the image's own pixels).
Iterable<int> _pixels(
  ByteData rgba,
  int width, {
  int step = 2,
  Rect? skip,
}) sync* {
  final n = rgba.lengthInBytes ~/ 4;
  for (var i = 0; i < n; i += step) {
    final x = i % width, y = i ~/ width;
    if (skip != null && skip.contains(Offset(x.toDouble(), y.toDouble()))) {
      continue;
    }
    final o = i * 4;
    yield 0xFF000000 |
        (rgba.getUint8(o) << 16) |
        (rgba.getUint8(o + 1) << 8) |
        rgba.getUint8(o + 2);
  }
}

/// Every pixel of [rgba] with chroma above 10 lies within 35° of [brand]'s
/// accent or one of its companions; the count of those that do not.
(int, int, String) _strays(ByteData rgba, int width, Brand brand, Rect skip) {
  final palette = brand.palette;
  final hues = [
    Hct.fromInt(brand.accent.toARGB32()).hue,
    for (final c in [...palette.light.companions, ...palette.dark.companions])
      Hct.fromInt(c.toARGB32()).hue,
  ];
  final seen = <int, bool>{};
  var strays = 0, total = 0;
  String? first;
  for (final px in _pixels(rgba, width, skip: skip)) {
    total++;
    final bad = seen[px] ??= () {
      final h = Hct.fromInt(px);
      if (h.chroma <= 10) return false;
      return hues.every((a) => _hueGap(h.hue, a) > 35);
    }();
    if (bad) {
      strays++;
      first ??= pal.hexOf(px);
    }
  }
  return (strays, total, first ?? '');
}

void main() {
  final stage = Format.vertical.logical;
  // Where the phone sits, give or take: its screen is the app's, not the
  // ground.
  final phone = Rect.fromCenter(
    center: stage.center(Offset.zero),
    width: stage.width * 0.42,
    height: stage.height * 0.62,
  );
  const width = 135.0;
  final k = width / stage.width;
  final skip = Rect.fromLTRB(
    phone.left * k,
    phone.top * k,
    phone.right * k,
    phone.bottom * k,
  );

  group('every ground takes its colours from the app', () {
    for (final MapEntry(key: name, value: brand) in _brands.entries) {
      testWidgets('every look, for the $name brand', (tester) async {
        for (final id in lookRegistry.keys) {
          // Given the look built for this brand
          final look = buildLook(
            id,
            brand,
            const LookContext(format: Format.vertical),
          );
          for (final (part, tokens) in [
            ('ground', look.tokens),
            if (look.endTokens != null) ('end card', look.endTokens!),
          ]) {
            // When its ground and the props behind the phone are drawn at
            // two moments
            for (final t in [4.0, 12.0]) {
              final rgba = await _draw(tester, (canvas, size) {
                BackdropPainter(tokens.ground, t.s).paint(canvas, size);
                look.props.behind?.call(
                  canvas,
                  size,
                  LookFrame(
                    look: look.copyWith(tokens: tokens),
                    t: t,
                    strength: 1,
                    phone: phone,
                    chapters: const [0, 8, 16],
                  ),
                );
              });
              // Then no coloured pixel strays from the accent's family
              final (strays, total, first) = _strays(
                rgba,
                width.round(),
                brand,
                skip,
              );
              expect(
                strays,
                lessThanOrEqualTo(total ~/ 1000),
                reason:
                    '$id ($part) for $name at ${t}s: $strays of $total '
                    'pixels stray from the accent, first $first',
              );
            }
          }
          // And the ground alone sits apart from the screens' page in tone
          // (or, when it is the accent itself, in hue and chroma)
          final rgba = await _draw(
            tester,
            (canvas, size) =>
                BackdropPainter(look.tokens.ground, 4.s).paint(canvas, size),
            w: 54,
          );
          final tones = [
            for (final px in _pixels(rgba, 54, step: 1)) Hct.fromInt(px),
          ];
          final tone =
              tones.map((h) => h.tone).reduce((a, b) => a + b) / tones.length;
          final chroma =
              tones.map((h) => h.chroma).reduce((a, b) => a + b) / tones.length;
          final page = Hct.fromInt(brand.palette.page.toARGB32());
          expect(
            (tone - page.tone).abs() >= 3 || chroma - page.chroma >= 12,
            isTrue,
            reason:
                '$id for $name: its ground (tone ${tone.toStringAsFixed(1)}, '
                'chroma ${chroma.toStringAsFixed(1)}) is too close to the '
                'page (tone ${page.tone.toStringAsFixed(1)})',
          );
        }
      });
    }
  });

  group('the palette', () {
    test("Khumio's light and dark roles land near the research's", () {
      // Given Khumio's own tokens, light and dark
      final light = ReelPalette.fromTokens(
        page: const Color(0xFFF1F1F3),
        card: const Color(0xFFFFFFFF),
        ink: const Color(0xFF17181A),
        inkSoft: const Color(0xFF65686F),
        accent: const Color(0xFFFFD97A),
        onAccent: const Color(0xFF17181A),
      );
      final dark = ReelPalette.fromTokens(
        page: const Color(0xFF15171A),
        card: const Color(0xFF1E2126),
        ink: const Color(0xFFF1F2F4),
        accent: const Color(0xFFFFD97A),
        onAccent: const Color(0xFF17181A),
        brightness: Brightness.dark,
      );
      double tone(Color c) => Hct.fromInt(c.toARGB32()).tone;
      double hue(Color c) => Hct.fromInt(c.toARGB32()).hue;
      // Then the ground sits a few tones under the page, in its cool grey
      expect(light.isLight, isTrue);
      expect(tone(light.base), closeTo(93, 1.5));
      expect(tone(light.baseDeep), closeTo(88, 1.5));
      expect(Hct.fromInt(light.base.toARGB32()).chroma, lessThan(6));
      expect(light.tint, const Color(0xFFFFEFD0));
      expect(light.glow, const Color(0xFFFFDF94));
      // And the companions are the accent's neighbours, not far hues
      for (final c in light.companions) {
        expect(_hueGap(hue(c), hue(light.accent)), inInclusiveRange(15, 26));
      }
      expect(dark.isLight, isFalse);
      expect(tone(dark.base), lessThan(7.6));
      expect(dark.glow, const Color(0xFFE7C266));
      // And the light palette's dark side is a night of the same greys
      expect(light.dark.isLight, isFalse);
      expect(light.dark.ink, isNot(light.ink));
    });

    test('mixing in OKLab keeps the middle of two colours a colour', () {
      // Given butter and a blue, which sRGB mixes to a grey
      const a = Color(0xFFFFD97A), b = Color(0xFF3B7BFF);
      final ok = Hct.fromInt(ReelPalette.mix(a, b, 0.5).toARGB32()).chroma;
      final srgb = Hct.fromInt(Color.lerp(a, b, 0.5)!.toARGB32()).chroma;
      // Then OKLab's middle keeps more of their colour
      expect(ok, greaterThan(srgb));
    });

    test(
      'a palette is the same in the studio (pure Dart) as in the engine',
      () {
        final brand = _brands['teal']!;
        final json = pal.paletteJson(
          pal.PaletteSource.fromBrand(
            ink: brand.ink.toARGB32(),
            accent: brand.accent.toARGB32(),
            paper: brand.paper.toARGB32(),
          ),
        );
        final light = (json['light']! as Map)['match']! as Map;
        expect(light['base'], pal.hexOf(brand.palette.base.toARGB32()));
        expect(light['glow'], pal.hexOf(brand.palette.glow.toARGB32()));
      },
    );

    test('moods: deep is dark, bold is the accent, lifted keeps the side', () {
      final p = _brands['khumio']!.palette;
      expect(p.inMood(GroundMood.deep).isLight, isFalse);
      expect(p.inMood(GroundMood.bold).base, p.accent);
      expect(p.inMood(GroundMood.lifted).isLight, isTrue);
      expect(GroundMood.parse('deep'), GroundMood.deep);
      expect(GroundMood.parse('violet'), isNull);
    });
  });

  group('moving grounds', () {
    testWidgets('every pattern in every mood keeps to the app\'s colours', (
      tester,
    ) async {
      await tester.runAsync(GroundShaders.load);
      for (final brand in _brands.values) {
        for (final mood in GroundMood.values) {
          final p = brand.palette.inMood(mood);
          for (final pattern in GroundPattern.values) {
            // Given the pattern in the palette's colours
            final ground = Backdrop(
              top: p.base,
              bottom: p.baseDeep,
              light: p.isLight,
              motion: GroundMotion.of(p, pattern: pattern, grain: 1),
            );
            // When it is drawn
            final rgba = await _draw(
              tester,
              (canvas, size) =>
                  BackdropPainter(ground, 9.s).paint(canvas, size),
              w: 72,
            );
            // Then no coloured pixel strays from the accent's family
            final (strays, total, first) = _strays(rgba, 72, brand, Rect.zero);
            expect(
              strays,
              lessThanOrEqualTo(total ~/ 1000),
              reason: '${pattern.name} (${mood.name}): first stray $first',
            );
          }
        }
      }
    });

    testWidgets('silk and mesh move slowly and are the same each time', (
      tester,
    ) async {
      await tester.runAsync(GroundShaders.load);
      final p = _brands['khumio']!.palette;
      for (final pattern in [GroundPattern.silk, GroundPattern.mesh]) {
        Future<Uint8List> at(double t, {int seed = 7}) async {
          final ground = Backdrop(
            top: p.base,
            bottom: p.baseDeep,
            light: true,
            vignette: 0,
            motion: GroundMotion.of(p, pattern: pattern, seed: seed),
          );
          final b = await _draw(
            tester,
            (canvas, size) => paintGround(
              canvas,
              size,
              t,
              ground.motion!,
              ground.top,
              ground.bottom,
            ),
            w: 48,
          );
          return b.buffer.asUint8List();
        }

        double gap(Uint8List a, Uint8List b) {
          var d = 0;
          for (var i = 0; i < a.length; i++) {
            d += (a[i] - b[i]).abs();
          }
          return d / a.length;
        }

        // Given the same moment drawn twice, a frame later, and much later
        final one = await at(5), again = await at(5);
        final next = await at(5 + 1 / 30), later = await at(20);
        // Then it is the same each time, a frame barely moves it, and over
        // seconds it changes
        expect(gap(one, again), 0, reason: pattern.name);
        expect(gap(one, next), lessThan(0.5), reason: pattern.name);
        expect(gap(one, later), greaterThan(0.5), reason: pattern.name);
        // And another seed draws another ground
        expect(gap(one, await at(5, seed: 8)), greaterThan(0.5));
      }
    });

    testWidgets('the shaders load in a test, so grain is drawn in the frame', (
      tester,
    ) async {
      await tester.runAsync(GroundShaders.load);
      expect(GroundShaders.silk, isNotNull);
      expect(GroundShaders.mesh, isNotNull);
      expect(GroundShaders.ready, isTrue);
      // Given a flat ground with film grain, drawn twice at one moment and
      // once at the next frame
      Future<Uint8List> at(double t) async {
        final b = await _draw(
          tester,
          (canvas, size) => BackdropPainter(
            Backdrop(
              top: const Color(0xFF808080),
              bottom: const Color(0xFF808080),
              vignette: 0,
              motion: const GroundMotion(
                pattern: GroundPattern.drift,
                colours: [Color(0x00000000)],
                grain: 1,
              ),
            ),
            t.s,
          ).paint(canvas, size),
          w: 40,
        );
        return b.buffer.asUint8List();
      }

      final a = await at(2), b = await at(2), c = await at(2 + 1 / 30);
      // Then the grain is there, the same in a still as in its frame, and
      // new each frame
      expect(a.toSet().length, greaterThan(4));
      expect(a, b);
      expect(a, isNot(c));
    });

    test('a spec ground names a preset and a mood, with no colours', () {
      // Given a spec whose ground is silk in the deep mood
      final spec = ReelSpec({
        'ground': {'preset': 'silk', 'mood': 'deep', 'grain': true},
        'pack': 'glass',
        'beats': [
          {'screen': 'home', 'word': 'Hi.'},
        ],
      });
      // When it is built
      final reel = spec.build(
        name: 'x',
        kit: ReelKit(
          screens: {'home': const ReelScreen(SizedBox(), label: 'Home')},
          palette: _brands['teal']!.palette,
        ),
        config: const ReelConfig(
          name: 'x',
          colors: {
            'ink': Color(0xFF000000),
            'accent': Color(0xFFFF0000),
            'paper': Color(0xFFFFFFFF),
          },
          fonts: {'display': 'Roboto'},
        ),
        format: Format.vertical,
      );
      // Then the ground is the kit's palette, deep, moving as silk
      final b = reel.backdrop;
      final deep = _brands['teal']!.palette.inMood(GroundMood.deep);
      expect(b.top, deep.base);
      expect(b.bottom, deep.baseDeep);
      expect(b.light, isFalse);
      expect(b.motion!.pattern, GroundPattern.silk);
      expect(b.motion!.grain, 0.6);
    });
  });

  test('hue gaps wrap round the circle', () {
    expect(_hueGap(350, 10), 20);
    expect(_hueGap(10, 190), 180);
    expect(math.max(_hueGap(0, 90), 0), 90);
  });
}
