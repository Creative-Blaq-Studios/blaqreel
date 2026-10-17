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
}
