import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:blaq_reel/src/doc/words.dart';
import 'package:blaq_reel/src/fonts.dart';
import 'package:blaq_reel/src/words/kinetic_text.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _ink = Color(0xFF111114);
const _style = TextStyle(
  fontFamily: antonFamily,
  fontSize: 44,
  height: 1.1,
  letterSpacing: -0.4,
  color: _ink,
);

/// [child] in a white 520 × 200 boundary, centred.
Widget _frame(GlobalKey key, Widget child) => Directionality(
  textDirection: TextDirection.ltr,
  child: Align(
    alignment: Alignment.topLeft,
    child: RepaintBoundary(
      key: key,
      child: Container(
        width: 520,
        height: 200,
        color: const Color(0xFFFFFFFF),
        alignment: Alignment.center,
        child: child,
      ),
    ),
  ),
);

Future<Uint8List> _pixels(WidgetTester tester, GlobalKey key) async {
  final ro = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
    final image = await ro.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return bytes!.buffer.asUint8List();
  }))!;
}

/// The largest difference of any channel between two images.
int _maxDiff(Uint8List a, Uint8List b) {
  var most = 0;
  for (var i = 0; i < a.length; i++) {
    final d = (a[i] - b[i]).abs();
    if (d > most) most = d;
  }
  return most;
}

/// The right-most column with ink darker than the page, or -1.
int _lastInk(Uint8List rgba, {int width = 520}) {
  var last = -1;
  for (var i = 0; i < rgba.length; i += 4) {
    if (rgba[i] < 160) last = (i ~/ 4) % width > last ? (i ~/ 4) % width : last;
  }
  return last;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadBundledFonts();
  });

  tearDown(() => RenderKineticText.debugUnitsAlways = false);

  group('the timing', () {
    test('given typing, then keys are uneven but the same every time, and '
        'a space, a comma and a full stop each pause longer', () {
      final units = 'Hi, there. Ok'.split('');
      final a = unitStarts(WordReveal.type, units, 0.08);
      final b = unitStarts(WordReveal.type, units, 0.08);

      // Then it is the same on every render
      expect(a, b);
      // And it only ever moves forward
      for (var i = 1; i < a.length; i++) {
        expect(a[i], greaterThan(a[i - 1]));
      }
      double gapAfter(int i) => a[i + 1] - a[i];
      // And letters are uneven, but within a typist's range
      final letterGaps = [gapAfter(0), gapAfter(5), gapAfter(6), gapAfter(7)];
      expect(letterGaps.toSet().length, greaterThan(1));
      for (final g in letterGaps) {
        expect(g, inInclusiveRange(0.08 * 0.65, 0.08 * 1.35));
      }
      // And a comma pauses more than a space, a full stop most
      expect(gapAfter(2), greaterThan(gapAfter(3))); // ',' then ' '
      expect(gapAfter(9), greaterThan(gapAfter(2))); // '.'
    });

    test('given braces, then accent words and swap slots are read, and '
        'the plain words have none', () {
      final p = wordPieces('See {who paid} what, {now|today}');
      expect(p.map((x) => x.choices.join('|')), [
        'See ',
        'who paid',
        ' what, ',
        'now|today',
      ]);
      expect(p[1].accent, isTrue);
      expect(p[3].swaps, isTrue);
      expect(
        plainWords('See {who paid} what, {now|today}', 1),
        'See who paid what, today',
      );
    });

    test('given a swap every 1.2 s, then it changes over half a second and '
        'holds the rest', () {
      expect(swapAt(-1, 1.2, 3), (from: 0, to: 0, change: 0.0));
      final mid = swapAt(0.25, 1.2, 3);
      expect(mid.from, 0);
      expect(mid.to, 1);
      expect(mid.change, closeTo(0.5, 1e-9));
      expect(swapAt(0.8, 1.2, 3), (from: 1, to: 1, change: 0.0));
      expect(swapAt(3.6 + 0.1, 1.2, 3).to, 1); // round again after three
    });

    test('given a caret, then it is solid while typing, blinks after, and '
        'goes', () {
      expect(caretShows(0.5, 1.0), isTrue);
      expect(caretShows(1.4, 1.0), isTrue);
      expect(caretShows(1.5 + 0.2, 1.0), isFalse); // first blink off
      expect(caretShows(1.5 + 0.7, 1.0), isTrue);
      expect(caretShows(1.0 + 0.5 + 1.7, 1.0), isFalse); // gone
    });
  });

  group('the drawing', () {
    testWidgets('Given words at rest, when drawn, then they are exactly '
        'plain text', (tester) async {
      // Given the same line as plain text and as moving words, at rest
      final plain = GlobalKey(), kinetic = GlobalKey();
      await tester.pumpWidget(
        _frame(plain, const Text('Shared money, no fuss.', style: _style)),
      );
      final a = await _pixels(tester, plain);
      await tester.pumpWidget(
        _frame(
          kinetic,
          const KineticText(raw: 'Shared money, no fuss.', style: _style),
        ),
      );
      final b = await _pixels(tester, kinetic);

      // Then every pixel is the same
      expect(_maxDiff(a, b), 0);
    });

    testWidgets('Given words that wrap onto two lines, when at rest, then '
        'they are exactly plain text too', (tester) async {
      const words = 'Share a wallet with the people you live with.';
      final plain = GlobalKey(), kinetic = GlobalKey();
      await tester.pumpWidget(
        _frame(
          plain,
          const SizedBox(
            width: 300,
            child: Text(words, style: _style, textAlign: TextAlign.center),
          ),
        ),
      );
      final a = await _pixels(tester, plain);
      await tester.pumpWidget(
        _frame(
          kinetic,
          const SizedBox(
            width: 300,
            child: Center(
              child: KineticText(raw: words, style: _style),
            ),
          ),
        ),
      );
      final b = await _pixels(tester, kinetic);
      expect(_maxDiff(a, b), 0);
    });

    for (final reveal in [WordReveal.word, WordReveal.letter]) {
      testWidgets('Given words drawn ${reveal.key} by ${reveal.key}, when '
          'every unit has arrived, then each lands exactly where the whole '
          'paragraph sets its glyphs', (tester) async {
        // Given a line with kerned pairs ("AV", "To") and an accent word
        final whole = GlobalKey(), units = GlobalKey();
        await tester.pumpWidget(
          _frame(
            whole,
            KineticText(
              raw: 'To AVOID {wavy} type',
              style: _style,
              look: WordsLook(reveal: reveal),
              t: 10,
            ),
          ),
        );
        final a = await _pixels(tester, whole);

        // When the same moment is drawn a unit at a time
        RenderKineticText.debugUnitsAlways = true;
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
          _frame(
            units,
            KineticText(
              raw: 'To AVOID {wavy} type',
              style: _style,
              look: WordsLook(reveal: reveal),
              t: 10,
            ),
          ),
        );
        final b = await _pixels(tester, units);

        // Then not one pixel moves
        expect(_maxDiff(a, b), 0);
      });
    }

    testWidgets('Given typing, when part of the line is typed, then no ink '
        'lies past the caret, and the caret moves on as keys land', (
      tester,
    ) async {
      // Given "Hello there" typed from 0 s, 0.08 s a key
      const look = WordsLook(reveal: WordReveal.type, each: 0.08);
      final starts = unitStarts(WordReveal.type, 'Hellothere'.split(''), 0.08);
      Future<int> inkAt(double t) async {
        final key = GlobalKey();
        await tester.pumpWidget(
          _frame(
            key,
            KineticText(raw: 'Hello there', style: _style, look: look, t: t),
          ),
        );
        return _lastInk(await _pixels(tester, key));
      }

      // When three keys have landed, then five, then all
      final three = await inkAt(starts[2] + 0.001);
      final five = await inkAt(starts[4] + 0.001);
      final all = await inkAt(starts.last + 0.2);

      // Then the ink ends further right each time
      expect(three, lessThan(five));
      expect(five, lessThan(all));
      // And "Hel" plus a caret is under half of the whole line's ink
      final whole = await inkAt(100);
      expect(three, lessThan(whole / 2 + 260 / 2));
    });

    testWidgets('Given a swap, when it changes, then the box grows from the '
        'old word\'s width to the new one\'s', (tester) async {
      // Given "{Go|Organize} now", the first swap at 1 s
      const look = WordsLook(swapAt: 1, swapEach: 2);
      Future<double> widthAt(double t) async {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: KineticText(
                raw: '{Go|Organize} now',
                style: _style,
                look: look,
                t: t,
              ),
            ),
          ),
        );
        return tester.getSize(find.byType(KineticText)).width;
      }

      final before = await widthAt(0.5);
      final mid = await widthAt(1.25);
      final after = await widthAt(1.8);

      // Then it widens smoothly, through the middle
      expect(before, lessThan(mid));
      expect(mid, lessThan(after));
    });

    testWidgets('Given a box behind the accent words, when it has played, '
        'then they are white on the accent colour', (tester) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        _frame(
          key,
          const KineticText(
            raw: 'One {BIG LEAK}',
            style: _style,
            accent: [Color(0xFFE04F5F)],
            look: WordsLook(emphasis: WordEmphasis.box, emphasisAt: 0),
            t: 5,
          ),
        ),
      );
      final rgba = await _pixels(tester, key);
      var red = 0, white = 0;
      // Across the right half, where the accent words sit
      for (var y = 70; y < 130; y++) {
        for (var x = 300; x < 470; x++) {
          final i = (y * 520 + x) * 4;
          final (r, g, b) = (rgba[i], rgba[i + 1], rgba[i + 2]);
          if (r > 200 && g < 110 && b < 120) red++;
          if (r > 245 && g > 245 && b > 245) white++;
        }
      }
      expect(red, greaterThan(1000)); // the box
      expect(white, greaterThan(300)); // the words on it
    });

    testWidgets('Given a word turning up into place, when half way, then it '
        'stands on its own baseline, upright and not sheared sideways', (
      tester,
    ) async {
      // Given one word, turned half way, and at rest
      Future<Uint8List> at(double t) async {
        final key = GlobalKey();
        await tester.pumpWidget(
          _frame(
            key,
            KineticText(
              raw: 'AVOID',
              style: _style,
              look: const WordsLook(reveal: WordReveal.turn),
              t: t,
            ),
          ),
        );
        return _pixels(tester, key);
      }

      (int, int, int, int) inkBox(Uint8List rgba) {
        var l = 520, r = -1, top = 200, bottom = -1;
        for (var i = 0; i < rgba.length; i += 4) {
          if (rgba[i] > 200) continue;
          final x = (i ~/ 4) % 520, y = (i ~/ 4) ~/ 520;
          if (x < l) l = x;
          if (x > r) r = x;
          if (y < top) top = y;
          if (y > bottom) bottom = y;
        }
        return (l, r, top, bottom);
      }

      final rest = inkBox(await at(5));
      final half = inkBox(await at(0.3));

      // Then it is shorter, standing on the same baseline
      expect(half.$4, closeTo(rest.$4, 3));
      expect(half.$4 - half.$3, lessThan(rest.$4 - rest.$3));
      // And its middle stays over the word's middle: no shear
      expect((half.$1 + half.$2) / 2, closeTo((rest.$1 + rest.$2) / 2, 4));
    });

    testWidgets('Given a light box, when it has played, then the words on it '
        'are dark', (tester) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        _frame(
          key,
          const KineticText(
            raw: 'One {BIG LEAK}',
            style: _style,
            look: WordsLook(
              accent: [0xFFFFD97A],
              emphasis: WordEmphasis.box,
              emphasisAt: 0,
            ),
            t: 5,
          ),
        ),
      );
      final rgba = await _pixels(tester, key);
      var dark = 0;
      for (var y = 70; y < 130; y++) {
        for (var x = 300; x < 470; x++) {
          final i = (y * 520 + x) * 4;
          if (rgba[i] < 60 && rgba[i + 1] < 60) dark++;
        }
      }
      expect(dark, greaterThan(300));
    });
  });
}
