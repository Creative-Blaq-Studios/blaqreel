import 'package:blaq_reel/narration.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _spec() => {
  'voice': {'pace': 150},
  'lines': [
    {
      'screen': 'home',
      'say': 'Paid for the groceries again?',
      'hold': 0.3,
      'chapter': 'Say it',
    },
    {
      'screen': 'home',
      'say': 'Tap the [mic], then [say seven hundred].',
      'do': {
        'mic': {
          'tap': [0.645, 0.954],
          'go': 'say',
        },
        'say seven hundred': {
          'type': {
            'text': 'R700',
            'into': [0.04, 0.09, 0.91, 0.1],
          },
        },
      },
    },
  ],
};

void main() {
  group('a narrated script', () {
    test('reads lines, holds, chapters and anchors with their actions', () {
      // Given a spec with two lines
      // When it is read
      final s = NarrationScript.fromSpec(_spec())!;
      // Then each line keeps its screen, hold and chapter
      expect(s.lines, hasLength(2));
      expect(s.lines[0].hold, 0.3);
      expect(s.lines[0].chapter, 'Say it');
      // And bracketed runs become anchors over the right words
      final a = s.lines[1].anchors;
      expect(a.map((x) => x.label), ['mic', 'say seven hundred']);
      expect((a[0].first, a[0].last), (2, 2));
      expect((a[1].first, a[1].last), (4, 6));
      // And their actions are read
      expect(a[0].actions.map((x) => x.kind), [ActionKind.tap, ActionKind.go]);
      expect(a[0].actions[0].box, [0.645, 0.954]);
      expect(a[0].actions[1].screen, 'say');
      expect(a[1].actions.single.text, 'R700');
      expect(a[1].actions.single.box, hasLength(4));
    });

    test('accepts "into" beside "type" as part of the typing', () {
      final line = NarratedLine.fromJson({
        'screen': 'say',
        'say': 'say [it]',
        'do': {
          'it': {
            'type': 'R760',
            'into': [0.1, 0.1, 0.8, 0.1],
          },
        },
      });
      final a = line.anchors.single.actions.single;
      expect(a.kind, ActionKind.type);
      expect(a.text, 'R760');
      expect(a.box, hasLength(4));
    });

    test('is null for a spec with no lines', () {
      expect(NarrationScript.fromSpec({'beats': []}), isNull);
    });

    test('writes back what it read', () {
      final s = NarrationScript.fromSpec(_spec())!;
      final again = NarratedLine.fromJson(s.lines[1].toJson());
      expect(again.say, s.lines[1].say);
      expect(again.anchors[0].actions.map((x) => x.kind), [
        ActionKind.tap,
        ActionKind.go,
      ]);
    });
  });

  group('timing', () {
    test(
      'an estimate keeps words in order, pauses at punctuation and holds',
      () {
        final s = NarrationScript.fromSpec(_spec())!;
        final t = estimateTiming(s);
        expect(t.source, 'estimate');
        expect(t.words, hasLength(s.words.length));
        for (var i = 1; i < t.words.length; i++) {
          expect(t.words[i].s, greaterThanOrEqualTo(t.words[i - 1].e));
        }
        // The question mark and the hold leave a gap before the second line
        final gap = t.lineSpan(1).s - t.lineSpan(0).e;
        expect(gap, closeTo(0.45 + 0.3, 1e-9));
      },
    );

    test('a reel with no voice reads at its pace', () {
      // Given the same script at the default pace and twice as fast
      final spec = _spec();
      final slow = NarrationScript.fromSpec(spec)!;
      final fast = NarrationScript.fromSpec({
        ...spec,
        'voice': {...?(spec['voice'] as Map<String, Object?>?), 'pace': 300},
      })!;
      // Then the faster one reads in less time
      expect(readingTiming(fast).length, lessThan(readingTiming(slow).length));
    });

    test('reading pace is slower than speaking pace', () {
      final s = NarrationScript.fromSpec(_spec())!;
      expect(readingTiming(s).length, greaterThan(estimateTiming(s).length));
    });

    test(
      'aligning to what was heard takes matched times and spreads the rest',
      () {
        // Given a script and a recording where "seven hundred" was heard as "700"
        final s = NarrationScript.fromSpec(_spec())!;
        final heard = [
          for (final (i, w)
              in 'Paid for the groceries again? Tap the mic, then say 700.'
                  .split(' ')
                  .indexed)
            HeardWord(w, i * 0.4, i * 0.4 + 0.3),
        ];
        // When they are aligned
        final t = alignToHeard(s, heard, source: 'file:take.wav', length: 6);
        // Then every script word has a time, in order
        expect(t.words, hasLength(s.words.length));
        for (var i = 1; i < t.words.length; i++) {
          expect(t.words[i].s, greaterThanOrEqualTo(t.words[i - 1].s));
        }
        // And matched words keep the heard times
        expect(t.line(1)[2].w, 'mic,');
        expect(t.line(1)[2].s, closeTo(7 * 0.4, 1e-9));
        // And the unmatched words sit between "say" and the end
        expect(t.matched, 10);
        final hundred = t.line(1)[6];
        expect(hundred.s, greaterThan(t.line(1)[4].s));
        // And the anchor spans the words it covers
        final span = t.anchorSpan(1, s.lines[1].anchors[1]);
        expect(span.s, t.line(1)[4].s);
        expect(span.e, t.line(1)[6].e);
      },
    );

    test('round-trips through timing.json', () {
      final s = NarrationScript.fromSpec(_spec())!;
      final t = estimateTiming(s);
      final again = Timing.fromJson(t.toJson());
      expect(again.words.length, t.words.length);
      expect(again.fits(s), isTrue);
      expect(again.words.last.e, closeTo(t.words.last.e, 1e-3));
    });
  });
}
