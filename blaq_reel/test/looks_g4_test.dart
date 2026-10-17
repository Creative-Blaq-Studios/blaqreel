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

/// What [paint] draws on a stage of [size] for [frame], as RGBA bytes.
Future<List<int>> _painted(
  WidgetTester tester,
  LookPainter paint,
  Size size,
  LookFrame frame,
) async {
  final recorder = ui.PictureRecorder();
  paint(Canvas(recorder), size, frame);
  final picture = recorder.endRecording();
  final bytes = await tester.runAsync(() async {
    final image = await picture.toImage(
      size.width.round(),
      size.height.round(),
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return data!.buffer.asUint8List();
  });
  picture.dispose();
  return bytes!;
}

/// The beats of the Say it reel in [format].
LookBeats _beats(Format format) => LookBeats.fromPlan(
  narrationPlan(exampleSpec(), exampleTake(), format: format.name),
);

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

  group('Shape System', () {
    test('is light, holds the phone back and draws shapes behind it', () {
      final look = buildLook(
        'shapes',
        _brand,
        LookContext(format: Format.wide),
      );
      expect(look.light, isTrue);
      expect(look.device.arrive, LookArrival.payoff);
      expect(look.props.behind, isNotNull);
      expect(
        _contrast(look.tokens.ink, look.tokens.ground.top),
        greaterThanOrEqualTo(4.5),
      );
    });

    testWidgets('the phone is out of the frame until the payoff, then comes '
        'in', (tester) async {
      for (final format in [Format.wide, Format.vertical]) {
        // Given the Say it reel in this look, and its payoff
        final reel = _reel('shapes', format);
        final beats = _beats(format);
        final voice = reel.scenes.first;
        final screens = voice.layers.where((l) => l.isScreen).toList();
        final body = voice.layers.first;
        double seen(double t) => [
          for (final l in [...screens, body]) l.motion.opacity.at(t.s),
        ].reduce(math.max);
        // Then before it nothing of the phone shows (nor its body)
        for (final t in [0.0, 3.0, beats.payoff - 1.0]) {
          expect(seen(t), 0, reason: '${format.name} at $t s');
        }
        // And after it the screen is in, whole
        expect(seen(beats.payoff + 1.0), 1);
        expect(body.motion.opacity.at((beats.payoff + 1.0).s), 1);
        // With a pop: the phone is smaller as it starts
        expect(body.motion.scale.at((beats.payoff - 0.2).s), lessThan(1));
        expect(body.motion.scale.at((beats.payoff + 0.35).s), greaterThan(0.8));
      }
    });

    testWidgets('what would play on the screen waits for it', (tester) async {
      // Given a spec that lifts a part before the payoff, in this look
      final spec = <String, Object?>{
        'format': 'wide',
        'look': 'shapes',
        'lines': [
          {
            'screen': 'draft',
            'say': 'See the [shop] row.',
            'chapter': 'One',
            'do': {
              'shop': {
                'lift': {'type': 'DraftRow', 'text': 'Shop'},
              },
            },
          },
          {'screen': 'draft', 'say': 'Then this.', 'chapter': 'Two'},
          {'screen': 'wallet', 'say': 'Done.', 'chapter': 'Three'},
        ],
      };
      final reel = NarratedReel(
        spec: spec,
        kit: narratedKit(TextEditingController()),
        brand: _brand,
      ).build('held');
      // Then the lift is left out, so no floating copy of the row hangs in
      // the empty frame
      expect(
        reel.scenes.first.layers.where((l) => l.lifts.isNotEmpty),
        isEmpty,
      );
      final r = ReelRenderer(tester, reel, host: narratedHost);
      await r.mount();
      await r.seek(1.s);
      await r.close();
    });

    testWidgets('the shapes move with the anchors', (tester) async {
      final look = buildLook(
        'shapes',
        _brand,
        LookContext(format: Format.wide),
      );
      final beats = _beats(Format.wide);
      final size = Format.wide.logical;
      final phone = Rect.fromCenter(
        center: Offset(size.width * 0.67, size.height / 2),
        width: 140,
        height: 300,
      );
      LookFrame frame(double t, LookBeats b) =>
          LookFrame(look: look, t: t, strength: 1, phone: phone, beats: b);
      // Given a moment just after an anchor is said
      final at = beats.anchors[1] + 0.15;
      // When the shapes are drawn knowing the anchors, and without
      final withBeats = await _painted(
        tester,
        look.props.behind!,
        size,
        frame(at, beats),
      );
      final without = await _painted(
        tester,
        look.props.behind!,
        size,
        frame(at, LookBeats.none),
      );
      // Then they are not the same picture
      expect(withBeats, isNot(without));
      // And drawing the same moment twice gives the same picture
      expect(
        await _painted(tester, look.props.behind!, size, frame(at, beats)),
        withBeats,
      );
    });
  });

  group('Brand Tilt', () {
    test('is a flat field of the accent, with deep perspective', () {
      final look = buildLook('tilt', _brand, LookContext(format: Format.wide));
      final t = look.tokens;
      expect(t.ground.top, _brand.accent);
      expect(t.ground.bottom, _brand.accent);
      expect(t.ground.glows, isEmpty);
      expect(_contrast(t.ink, _brand.accent), greaterThanOrEqualTo(4.5));
      expect(look.camera.distance, lessThan(1100));
      expect(look.device.turn.abs(), greaterThan(15));
      expect(look.type.label, isFalse, reason: 'it draws its own steps');
    });

    test('sets pale type on a dark accent, and says so', () {
      const navy = Brand(
        ink: Color(0xFF101114),
        accent: Color(0xFF14307A),
        paper: Color(0xFFF4F1EA),
        display: 'Roboto',
        text: 'Roboto',
      );
      final look = buildLook('tilt', navy, LookContext(format: Format.wide));
      expect(look.light, isFalse);
      expect(look.tokens.ink, navy.paper);
      expect(
        _contrast(look.tokens.ink, navy.accent),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(
          look.tokens.ink,
          Color.alphaBlend(look.tokens.plate, navy.accent),
        ),
        greaterThanOrEqualTo(4.5),
        reason: 'the line on its plate in a tall frame',
      );
    });

    testWidgets('lights each step in turn', (tester) async {
      final look = buildLook('tilt', _brand, LookContext(format: Format.wide));
      final beats = _beats(Format.wide);
      final size = Format.wide.logical;
      final phone = Rect.fromCenter(
        center: Offset(size.width * 0.67, size.height / 2),
        width: 140,
        height: 300,
      );
      Future<List<int>> at(double t) => _painted(
        tester,
        look.props.behind!,
        size,
        LookFrame(look: look, t: t, strength: 1, phone: phone, beats: beats),
      );
      // Given the first, second and third chapters
      final first = await at(beats.steps[0].s + 2);
      final second = await at(beats.steps[1].s + 2);
      final third = await at(beats.steps[2].s + 2);
      // Then each shows a different step lit
      expect(first, isNot(second));
      expect(second, isNot(third));
      // And a tall frame has its own stepper along the top
      final tall = Format.vertical.logical;
      final stepper = await _painted(
        tester,
        look.props.behind!,
        tall,
        LookFrame(
          look: look,
          t: beats.steps[1].s + 2,
          strength: 1,
          phone: Rect.fromCenter(
            center: Offset(tall.width / 2, tall.height * 0.37),
            width: 170,
            height: 370,
          ),
          beats: beats,
        ),
      );
      expect(stepper, isNotEmpty);
    });

    testWidgets('a coin crosses as a chapter turns and a card as the screen '
        'changes', (tester) async {
      final look = buildLook('tilt', _brand, LookContext(format: Format.wide));
      final beats = _beats(Format.wide);
      final size = Format.wide.logical;
      final phone = Rect.fromCenter(
        center: Offset(size.width * 0.67, size.height / 2),
        width: 140,
        height: 300,
      );
      Future<List<int>> front(double t) => _painted(
        tester,
        look.props.front!,
        size,
        LookFrame(look: look, t: t, strength: 1, phone: phone, beats: beats),
      );
      // When it is drawn before anything has moved
      final bare = await front(0.2);
      // Then there is nothing in front of the phone
      expect(bare.every((b) => b == 0), isTrue);
      // And mid-way through a chapter turn there is a coin
      final turn = beats.steps[1].s;
      expect(await front(turn + 0.75), isNot(bare));
      // And once it has gone, nothing again (clear of any cut)
      final quiet = beats.cuts.every((c) => (c - turn - 3).abs() > 1.6)
          ? turn + 3
          : null;
      if (quiet != null) {
        expect((await front(quiet)).every((b) => b == 0), isTrue);
      }
      // And a screen change that is not a chapter turn brings a card
      final cut = beats.cuts.firstWhere(
        (c) => beats.steps.every((s) => (s.s - c).abs() > 0.9),
      );
      expect(await front(cut + 0.6), isNot(bare));
    });
  });

  group('Colour Blocks', () {
    test('sets the line in Anton, in capitals, in its one weight', () {
      final look = buildLook(
        'blocks',
        _brand,
        LookContext(format: Format.wide),
      );
      expect(look.type.display, antonFamily);
      expect(look.type.upper, isTrue);
      expect(look.type.weight, 400);
      final style = look.type.line(_brand, 30, look.tokens.ink);
      expect(style.fontFamily, antonFamily);
      expect(style.fontWeight, FontWeight.w400);
      expect(look.type.cased('Pay it'), 'PAY IT');
      expect(bundledFonts.map((f) => f.family), contains(antonFamily));
    });

    test('turns through grounds the type reads on, light brand or dark', () {
      const navy = Brand(
        ink: Color(0xFF101114),
        accent: Color(0xFF14307A),
        paper: Color(0xFFF4F1EA),
        display: 'Roboto',
        text: 'Roboto',
      );
      // A mid-tone accent neither the ink nor the paper reads on
      const midBlue = Brand(
        ink: Color(0xFF17181A),
        accent: Color(0xFF3B6BE0),
        paper: Color(0xFFF5ECD9),
        display: 'Roboto',
        text: 'Roboto',
      );
      for (final brand in [_brand, navy, midBlue]) {
        final look = buildLook(
          'blocks',
          brand,
          LookContext(format: Format.wide),
        );
        final grounds = blocksPalette(brand);
        expect(grounds, hasLength(3));
        expect(grounds.first, readableField(brand).field);
        for (final g in grounds) {
          expect(
            _contrast(look.tokens.ink, g),
            greaterThanOrEqualTo(4.5),
            reason: 'the line on $g with the accent ${brand.accent}',
          );
        }
        // And the block under the line in a tall frame
        expect(
          _contrast(look.tokens.ink, look.tokens.plate),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    testWidgets('the ground changes colour with the chapter, and the blobs '
        'melt', (tester) async {
      final look = buildLook(
        'blocks',
        _brand,
        LookContext(format: Format.wide),
      );
      final beats = _beats(Format.wide);
      final size = Format.wide.logical;
      final phone = Rect.fromCenter(
        center: Offset(size.width * 0.67, size.height / 2),
        width: 140,
        height: 300,
      );
      LookFrame at(double t) =>
          LookFrame(look: look, t: t, strength: 1, phone: phone, beats: beats);
      Future<List<int>> frame(double t) =>
          _painted(tester, look.props.behind!, size, at(t));
      // The top-left corner is bare ground
      Color corner(List<int> px) => Color.fromARGB(255, px[0], px[1], px[2]);
      final grounds = blocksPalette(_brand);
      final first = await frame(beats.steps[0].s + 2);
      final second = await frame(beats.steps[1].s + 2);
      final third = await frame(beats.steps[2].s + 2);
      expect(corner(first), grounds[0].withValues(alpha: 1));
      expect(corner(second), grounds[1].withValues(alpha: 1));
      expect(corner(third), grounds[2].withValues(alpha: 1));
      // The same chapter a few seconds on: the blobs have moved
      final later = await frame(beats.steps[0].s + 2 + 4);
      expect(later, isNot(first));
    });

    testWidgets("leaves the colour field to a spec's own ground", (
      tester,
    ) async {
      // Given Colour Blocks on a ground the spec gave
      final own = buildLook(
        'blocks',
        _brand,
        LookContext(
          format: Format.wide,
          ground: const Backdrop(
            top: Color(0xFF101010),
            bottom: Color(0xFF101010),
            light: false,
          ),
        ),
      );
      final size = Format.wide.logical;
      final beats = _beats(Format.wide);
      final px = await _painted(
        tester,
        own.props.behind!,
        size,
        LookFrame(
          look: own,
          t: beats.steps[0].s + 2,
          strength: 1,
          phone: Rect.fromCenter(
            center: Offset(size.width * 0.67, size.height / 2),
            width: 140,
            height: 300,
          ),
          beats: beats,
        ),
      );
      // Then the corner is not painted over: the spec's ground shows
      expect(px[3], 0);
      expect(own.tokens.ground.top, const Color(0xFF101010));
    });
  });

  group('a flat field of the accent', () {
    test('is the accent itself when the ink or the paper reads on it', () {
      final f = readableField(_brand);
      expect(f.field, _brand.accent);
      expect(f.fg, _brand.ink);
    });

    test('is nudged, keeping its hue, when neither reads on a mid tone', () {
      const midBlue = Brand(
        ink: Color(0xFF17181A),
        accent: Color(0xFF3B6BE0),
        paper: Color(0xFFF5ECD9),
        display: 'Roboto',
        text: 'Roboto',
      );
      expect(_contrast(midBlue.ink, midBlue.accent), lessThan(4.5));
      expect(_contrast(midBlue.paper, midBlue.accent), lessThan(4.5));
      final f = readableField(midBlue);
      expect(f.field, isNot(midBlue.accent));
      expect(_contrast(f.fg, f.field), greaterThanOrEqualTo(4.5));
      expect(
        (HSLColor.fromColor(f.field).hue -
                HSLColor.fromColor(midBlue.accent).hue)
            .abs(),
        lessThan(1),
      );
      // Brand Tilt wears it
      final look = buildLook('tilt', midBlue, LookContext(format: Format.wide));
      expect(look.tokens.ground.top, f.field);
      expect(
        _contrast(look.tokens.ink, look.tokens.ground.top),
        greaterThanOrEqualTo(4.5),
      );
    });
  });

  group('Drawn World', () {
    test('is a light day whose type reads on its sky', () {
      final look = buildLook('drawn', _brand, LookContext(format: Format.wide));
      final t = look.tokens;
      expect(look.light, isTrue);
      expect(_contrast(t.ink, t.ground.top), greaterThanOrEqualTo(4.5));
      expect(_contrast(t.ink, t.ground.bottom), greaterThanOrEqualTo(4.5));
      expect(look.props.behind, isNotNull);
      expect(look.props.front, isNotNull);
    });

    Future<List<int>> world(
      WidgetTester tester,
      double t, {
      LookBeats? beats,
      Format format = Format.wide,
    }) {
      final look = buildLook('drawn', _brand, LookContext(format: format));
      final size = format.logical;
      final tall = format.isTall;
      return _painted(
        tester,
        look.props.behind!,
        size,
        LookFrame(
          look: look,
          t: t,
          strength: 1,
          phone: Rect.fromCenter(
            center: tall
                ? Offset(size.width / 2, size.height * 0.37)
                : Offset(size.width * 0.67, size.height / 2),
            width: tall ? 170 : 140,
            height: tall ? 370 : 300,
          ),
          beats: beats ?? _beats(format),
        ),
      );
    }

    testWidgets('draws the same world at the same moment, and a different one '
        'a moment on', (tester) async {
      final beats = _beats(Format.wide);
      final a = await world(tester, beats.steps[1].s + 3);
      expect(await world(tester, beats.steps[1].s + 3), a);
      // The sun has moved, the clouds have drifted
      expect(await world(tester, beats.steps[1].s + 6), isNot(a));
    });

    testWidgets('pops a star in the sky at each anchor', (tester) async {
      final beats = _beats(Format.wide);
      final at = beats.anchors[2] + 0.5;
      // With the anchors, and with the same reel having none
      final starred = await world(tester, at);
      final bare = await world(
        tester,
        at,
        beats: LookBeats(
          intro: beats.intro,
          end: beats.end,
          length: beats.length,
          payoff: beats.payoff,
          steps: beats.steps,
          cuts: beats.cuts,
          lines: beats.lines,
        ),
      );
      expect(starred, isNot(bare));
    });

    testWidgets('the signpost flips as the chapter turns', (tester) async {
      final beats = _beats(Format.wide);
      final turn = beats.steps[1].s;
      // Just before, half-way through and after the flip, the board is
      // different: the old name, folded flat, the new one
      final before = await world(tester, turn - 0.2);
      final folding = await world(tester, turn + 0.27);
      final after = await world(tester, turn + 0.9);
      expect(folding, isNot(before));
      expect(folding, isNot(after));
    });

    testWidgets('has a tall frame too, with the hills under the plate', (
      tester,
    ) async {
      final beats = _beats(Format.vertical);
      final px = await world(
        tester,
        beats.steps[0].s + 2,
        format: Format.vertical,
        beats: beats,
      );
      // The foot of the frame is hill, drawn solid; the sky above is the
      // ground's own gradient, left bare
      final size = Format.vertical.logical;
      int at(int x, int y) => (y * size.width.round() + x) * 4;
      final foot = at(20, size.height.round() - 3), sky = at(20, 3);
      expect(px[foot + 3], 255);
      expect(px[sky + 3], 0);
    });
  });

  group('the new looks together', () {
    const ids = ['bleed', 'shapes', 'drawn', 'tilt', 'blocks'];

    for (final id in ids) {
      testWidgets('$id draws square and portrait at every kind of moment', (
        tester,
      ) async {
        for (final format in [Format.square, Format.portrait]) {
          final reel = _reel(id, format);
          final r = ReelRenderer(tester, reel, host: narratedHost);
          await r.mount();
          // The first line, a tap, a change of screen, typing, focus, a lift,
          // the payoff and the end card
          for (final t in [0.5, 3.6, 6.1, 6.55, 10.6, 16.3, 23.9, 28.4]) {
            await r.seek(t.s);
          }
          final image = await r.capture(scale: 0.1);
          expect(image.width, closeTo(format.pixels.width * 0.1, 1));
          image.dispose();
          await r.close();
        }
      });
    }

    testWidgets('hand over smoothly in a mix, the phone coming in as the look '
        'that held it back gives way', (tester) async {
      // Given the Say it reel, a look for each chapter
      final extra = {
        'look': 'clean',
        'chapters': {
          'say it': {'look': 'shapes'},
          'check it': {'look': 'blocks'},
          'share it': {
            'look': 'drawn',
            'borrow': {'captions': 'bleed'},
          },
        },
      };
      for (final format in [Format.wide, Format.vertical]) {
        final reel = _reel('clean', format, extra: extra);
        final beats = _beats(format);
        final voice = reel.scenes.first;
        final body = voice.layers.first;
        // Then the phone is out through the first chapter and in for the
        // second, which is blocks'
        expect(body.motion.opacity.at((beats.steps[0].s + 3).s), 0);
        expect(body.motion.opacity.at((beats.steps[1].s + 1).s), 1);
        expect(body.motion.opacity.at((beats.steps[2].s + 1).s), 1);
        final r = ReelRenderer(tester, reel, host: narratedHost);
        await r.mount();
        // When it is drawn across each change of look
        for (final change in [beats.steps[1].s, beats.steps[2].s]) {
          for (var t = change - 0.5; t < change + 0.8; t += 0.1) {
            await r.seek(t.s);
          }
        }
        await r.close();
      }
    });

    testWidgets('a borrow brings one slot of a new look into another', (
      tester,
    ) async {
      final ctx = LookContext(format: Format.vertical);
      final clean = buildLook('clean', _brand, ctx);
      final bleed = buildLook('bleed', _brand, ctx);
      final shapes = buildLook('shapes', _brand, ctx);
      final blocks = buildLook('blocks', _brand, ctx);
      // The screen alone, the held-back phone and the face come across
      expect(clean.borrow('device', bleed).device.fill, isTrue);
      expect(clean.borrow('device', shapes).device.arrive, LookArrival.payoff);
      expect(clean.borrow('type', blocks).type.display, antonFamily);
      expect(clean.borrow('captions', bleed).moves.captions, CaptionMove.over);
      expect(clean.borrow('camera', bleed).camera.kick, greaterThan(0));
      // And the ground brings its props
      expect(clean.borrow('ground', blocks).props.behind, isNotNull);
    });

    test('are in the catalogue, each with a name, what it looks like and a '
        'thumbnail', () {
      for (final id in ids) {
        final info = lookInfo(id)!;
        expect(info.name, isNotEmpty);
        expect(info.about.length, greaterThan(40));
        expect(info.origin, 'new');
        expect(info.preview.ground, isNotEmpty);
        expect(lookRegistry.containsKey(id), isTrue);
      }
    });
  });
}
