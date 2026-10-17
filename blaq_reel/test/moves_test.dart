import 'dart:ui' as ui;

import 'package:blaq_reel/blaq_reel.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _ink = Color(0xFF17181A);

/// Paints [painter] onto a canvas of [size] and returns how many draw calls
/// it took, roughly: the picture's approximate size.
int _paint(CustomPainter painter, [Size size = const Size(400, 200)]) {
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), size);
  final picture = recorder.endRecording();
  final bytes = picture.approximateBytesUsed;
  picture.dispose();
  return bytes;
}

Words _line(SpokenReveal reveal) => Words(
  'Every account in {one place}',
  at: Duration.zero,
  reveal: Reveal.spoken,
  times: [for (var i = 0; i < 5; i++) (0.3 + 0.4 * i).s],
  spokenReveal: reveal,
  style: const TextStyle(fontSize: 30, color: _ink),
  accent: const Color(0xFF5B4BE0),
  marker: true,
  markerColor: const Color(0xFFB9B0FF),
);

void main() {
  group('spoken reveals', () {
    test('each paints at every moment of its line', () {
      // Given a spoken line in each reveal
      for (final reveal in SpokenReveal.values) {
        final words = _line(reveal);
        // When it is painted before, during and after its words
        for (final t in [0.0, 0.2, 0.5, 0.9, 1.4, 1.9, 2.4, 3.5]) {
          // Then it paints without error
          _paint(WordsPainter(words, t.s, maxWidth: 400));
        }
      }
    });

    test('a typed line shows nothing of a word before it is said', () {
      // Given a typed line and a lit one, before their first word
      final typed = _paint(
        WordsPainter(_line(SpokenReveal.type), 0.2.s, maxWidth: 400),
      );
      final lit = _paint(
        WordsPainter(_line(SpokenReveal.light), 0.2.s, maxWidth: 400),
      );
      // Then the typed one draws only its caret, the lit one every word
      expect(typed, lessThan(lit));
    });

    test('a spec names its reveal', () {
      expect(SpokenReveal.of('type'), SpokenReveal.type);
      expect(SpokenReveal.of('mask'), SpokenReveal.mask);
      expect(SpokenReveal.of('swap'), SpokenReveal.swap);
      expect(SpokenReveal.of('spoken'), SpokenReveal.light);
      expect(SpokenReveal.of(null), SpokenReveal.light);
    });

    test('an accent drawn as text is darkened until it reads', () {
      // Given a pale butter accent on a pale paper ground
      const butter = Color(0xFFFFD97A), paper = Color(0xFFF5ECD9);
      // When it is made readable
      final c = readableOn(butter, paper);
      // Then it stands out by at least 3:1, and a strong colour is kept
      double ratio(Color a, Color b) {
        final x = a.computeLuminance(), y = b.computeLuminance();
        return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
      }

      expect(ratio(c, paper), greaterThanOrEqualTo(3));
      expect(readableOn(_ink, paper), _ink);
    });
  });

  group('morphs', () {
    final go = PhoneMorph(at: 1.s, length: 0.7.s);
    final fold = PhoneMorph(
      at: 3.s,
      length: 0.75.s,
      end: true,
      to: const Offset(-300, -80),
      scale: 0.5,
      aspect: 0.3,
    );
    final moves = PhoneMoves([go, fold]);

    test('the phone shrinks and comes back, then folds away', () {
      // Given a go by morph and the fold into the end card
      final m = moves.motion();
      // Then it is whole before, smaller under the accent, whole after
      expect(m.scale.at(0.9.s), 1);
      expect(m.scale.at(1.35.s), lessThan(0.95));
      expect(m.scale.at(2.s), 1);
      // And at the end it has flown to the logo at the logo's size
      expect(m.scale.at(3.75.s), closeTo(0.5, 1e-9));
      expect(m.x.at(3.75.s), closeTo(-300, 1e-9));
      expect(m.y.at(4.s), closeTo(-80, 1e-9));
    });

    test('the screens hide only while the accent covers the phone', () {
      final shown = moves.shown();
      expect(shown.at(1.1.s), 1);
      expect(shown.at(1.35.s), 0);
      expect(shown.at(1.7.s), 1);
      expect(shown.at(3.1.s), 1);
      expect(shown.at(3.5.s), 0);
      expect(shown.at(10.s), 0);
    });

    test('a part above the centre scales about the phone, not itself', () {
      // Given the status bar, 400 above the phone's centre
      final bar = moves.motion(at: const Offset(0, -400));
      // Then at half size it sits 200 above the centre: moved down by 200
      final s = bar.scale.at(3.75.s);
      expect(bar.y.at(3.75.s), closeTo(-400 * (s - 1) - 80, 1e-9));
    });

    test('the shape paints through every moment of both', () {
      for (var t = 0.8; t < 4.2; t += 0.05) {
        _paint(
          MorphPainter([go, fold], t.s, const Color(0xFF6D5DFC), 63),
          const Size(410, 869),
        );
      }
      // And paints nothing between them
      final none = _paint(
        MorphPainter([go, fold], 2.5.s, const Color(0xFF6D5DFC), 63),
        const Size(410, 869),
      );
      final some = _paint(
        MorphPainter([go, fold], 1.35.s, const Color(0xFF6D5DFC), 63),
        const Size(410, 869),
      );
      expect(none, lessThan(some));
    });
  });

  group('the end card button', () {
    test('its text is dark where that reads, else white', () {
      const butter = Color(0xFFFFD97A), violet = Color(0xFF3A2BB8);
      expect(ctaInk(butter, _ink), _ink);
      expect(ctaInk(violet, _ink), const Color(0xFFFFFFFF));
    });

    testWidgets(
      'it rises, is pressed and springs back, drawing all the while',
      (tester) async {
        const style = TextStyle(fontSize: 16, fontWeight: FontWeight.w700);
        final size = CtaPill.sizeOf('Get the app', style);
        expect(size.height, closeTo(16 * 2.7, 1e-9));
        expect(size.width, greaterThan(size.height * 2));
        final box = size + const Offset(CtaPill.pad * 2, CtaPill.pad * 2);
        for (var t = 1.9; t < 4.2; t += 0.05) {
          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                child: SizedBox.fromSize(
                  size: box,
                  child: CtaPill(
                    text: 'Get the app',
                    style: style,
                    color: const Color(0xFFFFD97A),
                    ink: _ink,
                    t: t.s,
                    rise: 2.s,
                    press: 3.1.s,
                  ),
                ),
              ),
            ),
          );
        }
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('orbits', () {
    Orbit orbit({Offset? point, String lines = 'dashed'}) => Orbit(
      items: const [
        (text: 'Cash', icon: 'coin'),
        (text: 'Card', icon: 'card'),
        (text: 'Bank', icon: null),
        (text: 'Savings', icon: 'shield'),
      ],
      at: 1.s,
      until: 3.s,
      lines: lines,
      point: point,
    );

    test(
      'chips come out, orbit and fold back, around the phone or a point',
      () {
        for (final o in [
          orbit(),
          orbit(point: const Offset(0.5, 0.6), lines: 'solid'),
          orbit(lines: 'none'),
        ]) {
          final hub = OrbitView.hubOf(o, const Size(393, 852));
          for (var t = 0.8; t < 4.2; t += 0.1) {
            _paint(OrbitPainter(o, t.s, hub: hub), const Size(393, 852));
          }
        }
        // Nothing before it, chips while it holds, nothing once folded
        final o = orbit();
        final hub = OrbitView.hubOf(o, const Size(393, 852));
        int at(double t) =>
            _paint(OrbitPainter(o, t.s, hub: hub), const Size(393, 852));
        expect(at(0.9), lessThan(at(2)));
        expect(at(4.1), lessThan(at(2)));
        expect(o.showsAt(4.5.s), isFalse);
      },
    );

    test('a part it circles is found only once laid out; until then, none', () {
      final o = Orbit(
        items: const [(text: 'A', icon: null)],
        at: Duration.zero,
        until: 1.s,
        around: Pick.text('nothing'),
      );
      expect(OrbitView.hubOf(o, const Size(393, 852)), isNull);
      expect(o.found, isNull);
    });

    test('every icon draws, and an unknown one draws a dot', () {
      for (final name in [...orbitIcons, 'nonsense']) {
        _paint(_Icon(name), const Size(24, 24));
      }
    });
  });
}

class _Icon extends CustomPainter {
  final String name;

  _Icon(this.name);

  @override
  void paint(Canvas canvas, Size size) => OrbitIcon.paint(
    canvas,
    name,
    Offset.zero & size,
    const Color(0xFF6D5DFC),
  );

  @override
  bool shouldRepaint(_Icon old) => false;
}
