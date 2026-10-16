import 'dart:convert';

import 'package:blaq_reel/cli/voice/align.dart';
import 'package:blaq_reel/cli/voice/numbers.dart';
import 'package:blaq_reel/cli/voice/whisper.dart';
import 'package:blaq_reel/narration.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> token(String text, int ms, {int dtw = -1}) => {
  'text': text,
  'offsets': {'from': ms, 'to': ms},
  't_dtw': dtw,
};

/// The shape of `whisper-cli -ojf -dtw base.en` output, cut down.
String fullJson() => jsonEncode({
  'transcription': [
    {
      'offsets': {'from': 0, 'to': 3360},
      'text': " Paid for the groceries again, don't type it in.",
      'tokens': [
        token('[_BEG_]', 0),
        token(' Paid', 270, dtw: 50),
        token(' for', 360, dtw: 70),
        token(' the', 470, dtw: 82),
        token(' groceries', 700, dtw: 102),
        token(' again', 1290, dtw: 152),
        token(',', 1630, dtw: 196),
        token(' don', 2030, dtw: 210),
        token("'t", 2090, dtw: 220),
        token(' type', 2270, dtw: 238),
        token(' it', 2670, dtw: 258),
        token(' in', 2860, dtw: 282),
        token('.', 3360, dtw: 338),
        token('[_TT_168]', 3360),
      ],
    },
    {
      'offsets': {'from': 3400, 'to': 4000},
      'text': ' [BLANK_AUDIO]',
      'tokens': [
        token('[_BEG_]', 3400),
        token(' [', 3400, dtw: 340),
        token('BLANK', 3450, dtw: 345),
        token('_', 3500, dtw: 350),
        token('AUDIO', 3550, dtw: 355),
        token(']', 3600, dtw: 360),
      ],
    },
  ],
});

void main() {
  group('reading whisper.cpp output', () {
    test(
      'Given full JSON, when parsed, then words start at their DTW time',
      () {
        final words = parseWhisperJson(fullJson());
        expect(words.map((w) => w.w), [
          'Paid',
          'for',
          'the',
          'groceries',
          'again,',
          "don't",
          'type',
          'it',
          'in.',
        ]);
        // DTW times are in hundredths of a second.
        expect(words.first.s, 0.50);
        expect(words[1].s, 0.70);
        // A word runs to the start of the next; the last to the segment's end.
        expect(words.first.e, 0.70);
        expect(words.last.e, 3.36);
        // A word in two tokens ("don" + "'t") is one word, from the first.
        expect(words[5].s, 2.10);
      },
    );

    test('Given a token without a DTW time, then its own time is used', () {
      final json = jsonEncode({
        'transcription': [
          {
            'offsets': {'from': 0, 'to': 1000},
            'text': ' Hi',
            'tokens': [token(' Hi', 250)],
          },
        ],
      });
      expect(parseWhisperJson(json).single.s, 0.25);
    });

    test('Given sound markers, then they are not words', () {
      final words = parseWhisperJson(fullJson());
      expect(words.any((w) => w.w.contains('BLANK')), isFalse);
      expect(words.any((w) => w.w.startsWith('[')), isFalse);
    });

    test(
      'Given segments with no tokens, then their text is split by length',
      () {
        final json = jsonEncode({
          'transcription': [
            {
              'offsets': {'from': 1000, 'to': 2000},
              'text': ' Tap the mic.',
            },
            {
              'offsets': {'from': 2000, 'to': 2500},
              'text': ' (music)',
            },
          ],
        });
        final words = parseWhisperJson(json);
        expect(words.map((w) => w.w), ['Tap', 'the', 'mic.']);
        expect(words.first.s, 1.0);
        expect(words.last.e, closeTo(2.0, 1e-9));
      },
    );

    test('Given output that is not whisper\'s, then it is refused', () {
      expect(() => parseWhisperJson('{"x": 1}'), throwsFormatException);
    });

    test('Given a model file, then -dtw gets its preset name', () {
      expect(dtwPreset('/m/ggml-base.en.bin'), 'base.en');
      expect(dtwPreset('/m/ggml-small.bin'), 'small');
      expect(dtwPreset('/m/ggml-large-v3-turbo.bin'), 'large.v3.turbo');
      expect(dtwPreset('/m/ggml-base.en-q5_1.bin'), 'base.en');
      expect(dtwPreset('/m/my-own.bin'), isNull);
    });

    test('Given a model, then the arguments ask for DTW and full JSON', () {
      final args = whisperArgs(
        model: '/m/ggml-base.en.bin',
        input: 'in.wav',
        outBase: '/tmp/out',
        prompt: 'Khumio.',
      );
      expect(args, containsAllInOrder(['-m', '/m/ggml-base.en.bin']));
      expect(args, containsAllInOrder(['-dtw', 'base.en']));
      expect(args, contains('-nfa'));
      expect(args, contains('-ojf'));
      expect(args, containsAllInOrder(['-of', '/tmp/out']));
      expect(args, containsAllInOrder(['--prompt', 'Khumio.']));
    });

    test('Given an unknown model, then DTW is left out', () {
      final args = whisperArgs(model: 'x.bin', input: 'a', outBase: 'b');
      expect(args, isNot(contains('-dtw')));
      expect(args, isNot(contains('--prompt')));
    });

    test('Given names, then the prompt is only the names, once each', () {
      expect(
        whisperPrompt(['Khumio', 'Checkers', 'khumio']),
        'Khumio. Checkers.',
      );
      expect(whisperPrompt(const []), '');
      expect(spokenAppName('my_app'), 'My App');
      expect(spokenAppName('khumio'), 'Khumio');
    });
  });

  group('numbers heard as digits', () {
    test('Given numbers, then they are said the British way', () {
      expect(numberWords(7), ['seven']);
      expect(numberWords(24), ['twenty-four']);
      expect(numberWords(760), ['seven', 'hundred', 'and', 'sixty']);
      expect(numberWords(100), ['one', 'hundred']);
      expect(numberWords(12480), [
        'twelve',
        'thousand',
        'four',
        'hundred',
        'and',
        'eighty',
      ]);
      expect(numberWords(2005), ['two', 'thousand', 'and', 'five']);
    });

    test('Given "760" heard, when spelled out, then its time is shared', () {
      final out = spellOutNumbers(const [
        HeardWord('spent', 0, 0.5),
        HeardWord('760', 1.0, 2.0),
        HeardWord('rand.', 2.0, 2.5),
      ]);
      expect(out.map((w) => w.w), [
        'spent',
        'seven',
        'hundred',
        'and',
        'sixty',
        'rand.',
      ]);
      expect(out[1].s, 1.0);
      expect(out[4].e, closeTo(2.0, 1e-9));
      // In order, without gaps.
      for (var i = 2; i <= 4; i++) {
        expect(out[i].s, closeTo(out[i - 1].e, 1e-9));
      }
    });

    test('Given words that only look like numbers, then they stay', () {
      final out = spellOutNumbers(const [
        HeardWord('R760', 0, 1),
        HeardWord('7.5', 1, 2),
        HeardWord('1st', 2, 3),
      ]);
      expect(out.map((w) => w.w), ['R760', '7.5', '1st']);
    });
  });

  group('aligning a take line by line', () {
    NarrationScript script() => NarrationScript.fromSpec({
      'lines': [
        {'screen': 'a', 'say': 'Tap the [mic].'},
        {'screen': 'a', 'say': 'Khumio says hello.'},
      ],
    })!;

    test('Given everything heard, then each word takes its heard time', () {
      final t = alignByLines(
        script(),
        const [
          HeardWord('tap', 0.4, 0.6),
          HeardWord('the', 0.6, 0.8),
          HeardWord('mic', 0.8, 1.2),
          HeardWord('Khumio', 2.0, 2.5),
          HeardWord('says', 2.5, 2.8),
          HeardWord('hello', 2.8, 3.2),
        ],
        starts: [0.35, 1.9],
        ends: [1.3, 3.3],
        source: 'kokoro:af_heart',
        length: 3.8,
        audio: 'a.wav',
      );
      expect(t.matched, 6);
      expect(t.words.map((w) => w.line), [0, 0, 0, 1, 1, 1]);
      expect(t.words[3].s, closeTo(2.0, 1e-9));
      expect(t.words[3].index, 0);
      expect(t.source, 'kokoro:af_heart');
      expect(t.audio, 'a.wav');
      expect(t.fits(script()), isTrue);
    });

    test('Given a misheard first word, then it stays inside its own line', () {
      // "Khumio" was heard as "Cumeo": it is spread over the line, starting
      // at the line's start, not back through the pause.
      final t = alignByLines(
        script(),
        const [
          HeardWord('tap', 0.4, 0.6),
          HeardWord('the', 0.6, 0.8),
          HeardWord('mic', 0.8, 1.2),
          HeardWord('Cumeo', 2.0, 2.5),
          HeardWord('says', 2.5, 2.8),
          HeardWord('hello', 2.8, 3.2),
        ],
        starts: [0.35, 1.9],
        ends: [1.3, 3.3],
        source: 'x',
        length: 3.8,
      );
      expect(t.matched, 5);
      final first = t.line(1).first;
      expect(first.w, 'Khumio');
      expect(first.s, greaterThanOrEqualTo(1.9));
      expect(first.e, lessThanOrEqualTo(2.5 + 1e-9));
    });

    test('Given nothing heard for a line, then it is still timed in place', () {
      final t = alignByLines(
        script(),
        const [HeardWord('tap', 0.4, 0.6)],
        starts: [0.35, 1.9],
        ends: [1.3, 3.3],
        source: 'x',
        length: 3.8,
      );
      expect(t.words, hasLength(6));
      expect(t.line(1).first.s, greaterThanOrEqualTo(1.9));
      expect(t.line(1).last.e, lessThanOrEqualTo(3.3 + 1e-9));
    });
  });
}
