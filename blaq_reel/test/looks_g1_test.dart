import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show ImageByteFormat, PictureRecorder;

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

final _brand = Brand.from(narratedConfig);

/// The example Say it reel in [look] (wide or vertical), built.
Reel _reel(String look, Format format) {
  final spec = exampleSpec()..['look'] = look;
  for (final l in (spec['lines']! as List).cast<Map<String, Object?>>()) {
    l.remove('look');
  }
  (spec['end']! as Map).remove('look');
  return NarratedReel(
    spec: spec,
    kit: narratedKit(TextEditingController()),
    brand: _brand,
    format: format,
    timing: exampleTake(),
  ).build('g1-$look');
}

/// The spoken lines of [reel]: its words that are not a step label.
List<Words> _lines(Reel reel) => [
  for (final w in reel.scenes.first.words)
    if (!w.text.startsWith('{STEP')) w,
];

/// What [paint] draws on a [size] canvas, as RGBA pixels, and a reader.
Future<Color Function(int, int)> _paint(
  WidgetTester tester,
  Size size,
  void Function(Canvas canvas) paint,
) async {
  final data = (await tester.runAsync<ByteData?>(() async {
    final recorder = PictureRecorder();
    paint(Canvas(recorder));
    final image = await recorder.endRecording().toImage(
      size.width.round(),
      size.height.round(),
    );
    return image.toByteData(format: ImageByteFormat.rawRgba);
  }))!;
  return (int x, int y) {
    final i = (y * size.width.round() + x) * 4;
    return Color.fromARGB(
      data.getUint8(i + 3),
      data.getUint8(i),
      data.getUint8(i + 1),
      data.getUint8(i + 2),
    );
  };
}

/// Three lines: a chapter that opens on a tap, and two that open later.
List<ScriptLine> _script({double? firstTap}) => [
  ScriptLine(
    i: 0,
    s: 0.5,
    e: 4,
    said: 0.8,
    text: 'Tap the plus.',
    step: 1,
    chapter: 'Add it',
    opens: true,
    controls: const [ScriptControl('plus', 1, 1.4)],
    tap: firstTap,
  ),
  const ScriptLine(
    i: 1,
    s: 4,
    e: 8,
    said: 4.3,
    text: 'Check the shop.',
    step: 1,
    chapter: 'Add it',
    controls: [ScriptControl('shop', 4.6, 5)],
  ),
  const ScriptLine(
    i: 2,
    s: 8,
    e: 12,
    said: 8.3,
    text: 'Then share it.',
    step: 2,
    chapter: 'Share it',
    opens: true,
  ),
];

/// A look's props over [stage], at [t], with [lines].
Future<Color Function(int, int)> _props(
  WidgetTester tester,
  Look look,
  double t, {
  required bool front,
  required List<ScriptLine> lines,
  Size stage = const Size(640, 360),
}) => _paint(tester, stage, (canvas) {
  final painter = front ? look.props.front : look.props.behind;
  painter?.call(
    canvas,
    stage,
    LookFrame(
      look: look,
      t: t,
      strength: 1,
      phone: Rect.fromCenter(
        center: Offset(stage.width * 0.68, stage.height / 2),
        width: 143,
        height: 310,
      ),
      lines: lines,
    ),
  );
});

List<Map<String, Object?>> _tips(Map<String, Object?> plan) => [
  for (final a in (plan['actions']! as List).cast<Map<String, Object?>>())
    if (a['kind'] == 'tip') a,
];

/// Two taps: one on a part that goes to the next screen, one on a point.
Map<String, Object?> _taps([Map<String, Object?> extra = const {}]) => {
  'lines': [
    {
      'screen': 'home',
      'say': 'Tap the [plus] to add a spend.',
      'do': {
        'plus': {
          'tap': {'type': 'AddButton'},
          'go': 'add',
        },
      },
    },
    {
      'screen': 'add',
      'say': 'Pick the [wallet] and then [save,] and done.',
      'do': {
        'wallet': {
          'focus': {'type': 'FieldRow', 'text': 'Wallet'},
        },
        'save,': {
          'tap': [0.5, 0.9],
        },
      },
    },
  ],
  ...extra,
};

void main() {
  group('Spotlight Guide', () {
    test('names every tap, in its anchor words', () {
      final tips = _tips(narrationPlan(_taps({'look': 'spot'}), null));
      expect(tips.map((t) => t['text']), ['Plus', 'Save']);
      expect(tips.every((t) => t['implicit'] == true), isTrue);
      // The part, and the point
      expect(tips.first['part'], {'type': 'AddButton'});
      expect(tips.last['at'], [0.5, 0.9]);
    });

    test('is the hand a spec can borrow, and a spec can switch off', () {
      expect(
        _tips(
          narrationPlan(
            _taps({
              'borrow': {'hand': 'spot'},
            }),
            null,
          ),
        ),
        hasLength(2),
      );
      expect(
        _tips(
          narrationPlan(
            _taps({
              'look': 'spot',
              'borrow': {'hand': 'clean'},
            }),
            null,
          ),
        ),
        isEmpty,
      );
      expect(
        _tips(narrationPlan(_taps({'look': 'spot', 'tips': false}), null)),
        isEmpty,
      );
    });

    test('lights the control a tip names, and dims the rest as a scrim', () {
      // Given taps on a named part, in Spotlight Guide and in Clean Studio
      Iterable<Spotlight> spots(String look) {
        final reel = NarratedReel(
          spec: partsSpec()..['look'] = look,
          kit: narratedKit(TextEditingController()),
          brand: _brand,
          format: Format.wide,
        ).build('tip-$look');
        return [for (final l in reel.scenes.first.layers) ...l.spotlights];
      }

      // Then the tip's spotlight keeps the camera still and goes dark (the
      // screen's own dim, as the next pushes in, does not light a part)
      bool lights(Spotlight s) => s.zoom == 1 && s.cut;
      final lit = spots('spot').where(lights);
      expect(lit, hasLength(1));
      final scrim = buildLook(
        'spot',
        _brand,
        LookContext(format: Format.wide),
      ).camera.scrim;
      expect(scrim, isNotNull);
      expect(scrim!.computeLuminance(), lessThan(0.05));
      expect(lit.single.color, scrim);
      expect(lit.single.ring, 0);
      // Its focus and lift go dark too
      expect(
        spots('spot').where((s) => s.zoom > 1).every((s) => s.color == scrim),
        isTrue,
      );
      // A look that does not spot its focus adds none
      expect(spots('clean').where(lights), isEmpty);
    });

    test('does not dim twice where an anchor focuses and tips', () {
      final reel = NarratedReel(
        spec: {
          'look': 'spot',
          'lines': [
            {
              'screen': 'draft',
              'say': 'Check the [shop].',
              'do': {
                'shop': {
                  'focus': {'type': 'DraftRow', 'text': 'Shop'},
                  'tip': true,
                },
              },
            },
          ],
        },
        kit: narratedKit(TextEditingController()),
        brand: _brand,
        format: Format.wide,
      ).build('twice');
      final spots = [for (final l in reel.scenes.first.layers) ...l.spotlights];
      expect(spots, hasLength(1));
      expect(spots.single.zoom, greaterThan(1));
    });

    test('lights only the part a focus names', () {
      final plan = narrationPlan(_taps({'look': 'spot'}), null);
      final focus = (plan['actions']! as List)
          .cast<Map<String, Object?>>()
          .firstWhere((a) => a['kind'] == 'focus');
      expect(focus['style'], 'spot');
    });
  });

  group('the script in a look\'s props', () {
    test('the line on screen is the last whose turn has come', () {
      final look = buildLook('clean', _brand, LookContext(format: Format.wide));
      LookFrame at(double t, [List<ScriptLine>? lines]) => LookFrame(
        look: look,
        t: t,
        strength: 1,
        phone: Rect.zero,
        lines: lines ?? _script(),
      );
      expect(at(0).current!.i, 0, reason: 'before the first, the first');
      expect(at(4).current!.i, 1);
      expect(at(7.9).current!.i, 1);
      expect(at(30).current!.i, 2, reason: 'after the last, the last');
      expect(at(0, const []).current, isNull);
      expect(at(0).steps, 2);
    });

    testWidgets('a narrated reel hands its chapters to the props', (
      tester,
    ) async {
      // Given the Say it reel in Type-led, which writes the step in a folio
      final reel = _reel('type', Format.wide);
      final r = ReelRenderer(tester, reel, host: narratedHost);
      await r.mount();
      Future<Uint8List> folio(double t) async {
        await r.seek(t.s);
        final image = await r.capture(scale: 0.5);
        final data = (await tester.runAsync<ByteData?>(
          () => image.toByteData(format: ImageByteFormat.rawRgba),
        ))!;
        // The top right of the page, where "1 / 3" is written
        final out = <int>[];
        for (var y = 8; y < 40; y++) {
          for (var x = 820; x < 920; x++) {
            out.add(data.getUint8((y * image.width + x) * 4));
          }
        }
        return Uint8List.fromList(out);
      }

      // When it is drawn in the first chapter and in the second
      final first = await folio(3.6);
      final again = await folio(5.2);
      final second = await folio(16.3);
      await r.close();
      // Then the folio changes with the chapter and only then
      expect(again, first);
      expect(second, isNot(first));
    });
  });

  group('the phone and the line, placed', () {
    CameraPose pose(String look, Format format) =>
        _reel(look, format).scenes.first.camera.at(3.s);

    test('a look moves the phone from where the layout puts it', () {
      // Clean Studio leaves it right of centre; Caption Pills centres it
      final clean = pose('clean', Format.wide).pan;
      final pills = pose('pills', Format.wide).pan;
      expect(clean.dx, closeTo(640 * 0.1713, 0.5));
      expect(pills.dx, closeTo(0, 0.5));
      expect(pills.dy, closeTo(-360 * 0.11, 0.5));
      // Tall frames: Step Cards lowers it to make room above
      final tall = pose('steps', Format.vertical).pan;
      expect(tall.dy, closeTo((0.468 - 0.5) * 640, 0.5));
    });

    test('a caption pill sits under the phone, centred on it', () {
      for (final (format, dx) in [
        (Format.wide, 0.0),
        // The tall frame\'s safe area is off centre: its middle is moved back
        (Format.vertical, 0.03),
      ]) {
        final w = _lines(_reel('pills', format));
        expect(w, isNotEmpty);
        for (final line in w) {
          expect(line.align, Alignment.bottomCenter);
          expect(line.plate, _brand.accent);
          expect(line.offset.dx, closeTo(dx, 1e-6), reason: format.name);
        }
      }
    });

    test('a look sets where the line sits: its own alignment, or a move from '
        'the caption\'s', () {
      final steps = _lines(_reel('steps', Format.wide)).first;
      expect(steps.align, Alignment.bottomLeft);
      expect(steps.offset, Offset.zero);
      expect(steps.maxWidth, 0.5);
      final type = _lines(_reel('type', Format.wide)).first;
      expect(type.align, Alignment.centerLeft);
      expect(type.maxWidth, 0.62);
      // Tall: the head of the page, on no plate
      final tall = _lines(_reel('type', Format.vertical)).first;
      expect(tall.align, Alignment.topLeft);
      expect(tall.plate, isNull);
      // Clean Studio keeps the layout's
      final clean = _lines(_reel('clean', Format.wide)).first;
      expect(clean.align, Alignment.topLeft);
      expect(clean.offset, const Offset(0, 0.36));
    });
  });

  group('Step Cards', () {
    final look = buildLook('steps', _brand, LookContext(format: Format.wide));

    testWidgets('a card and a number beside the phone, changing with the '
        'step', (tester) async {
      Future<Color Function(int, int)> at(double t) =>
          _props(tester, look, t, front: true, lines: _script());
      final first = await at(2);
      final second = await at(10);
      // The card is white where the first words are, with the number's
      // square in ink at its left edge
      final badge = first(56, 110);
      expect(badge.a, greaterThan(0.9));
      expect(badge.r, lessThan(0.2), reason: 'the ink square');
      expect(first(200, 70).a, greaterThan(0.9), reason: 'the white card');
      // The second step has a card too, its figure differing from the first
      var differs = 0;
      for (var y = 80; y < 170; y += 3) {
        for (var x = 40; x < 110; x += 3) {
          if (first(x, y) != second(x, y)) differs++;
        }
      }
      expect(differs, greaterThan(20));
    });

    testWidgets('nothing without a script, and the field stands behind the '
        'phone', (tester) async {
      final none = await _props(tester, look, 2, front: true, lines: const []);
      expect(none(56, 110).a, 0);
      final field = await _props(
        tester,
        look,
        2,
        front: false,
        lines: _script(),
      );
      // The accent field is right of the phone's left, and clear of the card
      expect(field(620, 20).a, greaterThan(0.9));
      expect(field(56, 110).a, 0);
    });
  });

  group('Word Cards', () {
    final look = buildLook('words', _brand, LookContext(format: Format.wide));

    testWidgets('a chapter\'s name fills the frame as it starts, and gives '
        'way', (tester) async {
      Future<Color Function(int, int)> at(
        double t, [
        List<ScriptLine>? lines,
      ]) => _props(tester, look, t, front: true, lines: lines ?? _script());
      // At a chapter's start the frame is covered, over the phone too
      final up = await at(1.0);
      expect(up(5, 5).a, 1);
      expect(up(440, 180).a, 1);
      // Past its length (1.4 s) the shot is back
      expect((await at(2.2))(5, 5).a, 0);
      // A line that is not a chapter's first has none; the next chapter has
      expect((await at(4.5))(5, 5).a, 0);
      expect((await at(8.5))(5, 5).a, 1);
    });

    testWidgets('stops short of a tap, and gives up when there is no room', (
      tester,
    ) async {
      Future<Color Function(int, int)> at(double t, double tap) =>
          _props(tester, look, t, front: true, lines: _script(firstTap: tap));
      // A tap at 2.4 s: the finger shows 0.45 s before, the card ends 0.5 s
      // before the press
      expect((await at(1.8, 2.4))(5, 5).a, 1);
      expect((await at(1.95, 2.4))(5, 5).a, 0);
      // A tap too soon for a card to be worth cutting to: none at all
      expect((await at(0.7, 1.2))(5, 5).a, 0);
    });
  });

  group('Type-led', () {
    testWidgets('rules and a folio across the head, a trail at the foot of '
        'wide frames only', (tester) async {
      final wide = buildLook('type', _brand, LookContext(format: Format.wide));
      final head = await _props(
        tester,
        wide,
        2,
        front: false,
        lines: _script(),
      );
      // The head's rule (8.5% down) runs across; the foot's (91.5%) too
      var ruled = 0, footed = 0;
      for (var y = 28; y < 34; y++) {
        if (head(300, y).a > 0.05) ruled++;
      }
      for (var y = 326; y < 334; y++) {
        if (head(300, y).a > 0.05) footed++;
      }
      expect(ruled, greaterThan(0));
      expect(footed, greaterThan(0));
      // Tall frames keep the head only
      final tall = buildLook(
        'type',
        _brand,
        LookContext(format: Format.vertical),
      );
      final page = await _props(
        tester,
        tall,
        2,
        front: false,
        lines: _script(),
        stage: const Size(360, 640),
      );
      var lower = 0;
      for (var y = 400; y < 640; y++) {
        for (var x = 20; x < 340; x += 5) {
          if (page(x, y).a > 0.05) lower++;
        }
      }
      expect(lower, 0);
    });
  });

  group('what is drawn over a screen', () {
    double contrast(Color a, Color b) {
      final x = a.computeLuminance(), y = b.computeLuminance();
      return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
    }

    test('reads in every look: a pill\'s or a tip\'s words on their box', () {
      // The `pill` action and the `tip` set their words in the look's type
      // ink on its type box, light on dark or dark on light, never both light
      for (final id in lookRegistry.keys) {
        for (final format in [Format.wide, Format.vertical]) {
          final t = buildLook(id, _brand, LookContext(format: format)).tokens;
          expect(
            contrast(t.typeInk, Color.alphaBlend(t.typeBox, t.ground.bottom)),
            greaterThanOrEqualTo(4.5),
            reason: '$id, ${format.name}',
          );
        }
      }
    });
  });

  group('the new looks', () {
    test('are listed in the planned order, made for narrated reels', () {
      final ids = [for (final l in lookCatalogue) l.id];
      final mine = ['steps', 'type', 'spot', 'pills', 'words'];
      expect([
        for (final id in mine) ids.indexOf(id),
      ], everyElement(greaterThan(ids.indexOf('story'))));
      final at = [for (final id in mine) ids.indexOf(id)];
      expect(at, [...at]..sort());
      for (final id in mine) {
        expect(lookInfo(id)!.origin, 'new');
        expect(lookRegistry, contains(id));
      }
    });

    test('carry each one\'s own moves', () {
      expect(lookInfo('spot')!.moves.focus, FocusMove.spot);
      expect(lookInfo('spot')!.moves.tips, isTrue);
      expect(lookInfo('pills')!.moves.captions, CaptionMove.pill);
      for (final id in ['steps', 'type', 'words']) {
        expect(lookInfo(id)!.moves.tips, isFalse);
      }
    });

    test('draw in wide and vertical, and the step label stays out of '
        'those that draw their own', () {
      for (final id in ['steps', 'type', 'words', 'pills']) {
        for (final format in [Format.wide, Format.vertical]) {
          final reel = _reel(id, format);
          expect(
            reel.scenes.first.words.where((w) => w.text.startsWith('{STEP')),
            isEmpty,
            reason: '$id, ${format.name}',
          );
        }
      }
    });
  });
}
