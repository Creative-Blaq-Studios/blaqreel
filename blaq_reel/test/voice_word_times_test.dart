// Word times without listening: Kokoro's own durations, and the estimate
// a line falls back on when nothing can time it. The Kokoro reports below
// are what `synth.py` printed for two real lines (af_heart, speed 1).
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:blaq_reel/cli/voice/home.dart';
import 'package:blaq_reel/cli/voice/kokoro.dart';
import 'package:blaq_reel/cli/voice/setup.dart';
import 'package:blaq_reel/cli/voice/wav.dart';
import 'package:blaq_reel/cli/voice/word_times.dart';
import 'package:blaq_reel/src/sound/voice_takes.dart';
import 'package:flutter_test/flutter_test.dart';

/// "Save for a goal together, a month at a time." Kokoro runs "for a" and
/// "at a" together (`fɚɹə`, `æɾə`), so its words are not the line's.
const _goal = r'''
{"seconds": 2.5813333333333333, "rate": 24000, "pieces": [{"phonemes": "sˈeɪv fɚɹə ɡˈoʊl təɡˈɛðɚ, ɐ mˈʌnθ æɾə tˈaɪm.", "frames": [15, 2, 2, 2, 2, 1, 2, 1, 2, 2, 1, 2, 1, 1, 1, 2, 2, 2, 1, 2, 2, 2, 2, 3, 9, 4, 2, 2, 3, 2, 2, 2, 3, 2, 2, 2, 2, 2, 2, 2, 4, 3, 3, 13, 6, 1], "trimStart": 5632, "samples": 61952}], "words": ["Save", "for", "a", "goal", "together,", "a", "month", "at", "a", "time."], "spelled": ["sˈeɪv", "fɔːɹ", "ˈeɪ", "ɡˈoʊl", "təɡˈɛðɚ,", "ˈeɪ", "mˈʌnθ", "æt", "ˈeɪ", "tˈaɪm."]}
''';

/// "Pay R12,480 on 12 Dec, then say it." One written word, R12,480, is
/// several spoken ones.
const _money = r'''
{"seconds": 3.52, "rate": 24000, "pieces": [{"phonemes": "pˈeɪ ˈɑːɹ twˈɛlv, fˈɔːɹhˈʌndɹɪd ˈeɪɾi ˌɔn twˈɛlv dˈɛk, ðˈɛn sˈeɪ ɪt.", "frames": [13, 2, 2, 2, 2, 2, 2, 1, 1, 2, 2, 2, 2, 3, 4, 3, 4, 3, 2, 1, 2, 1, 1, 2, 1, 1, 1, 2, 2, 1, 1, 1, 2, 2, 2, 2, 3, 2, 1, 1, 1, 1, 2, 2, 1, 2, 2, 2, 2, 2, 2, 4, 3, 7, 3, 2, 1, 2, 2, 2, 3, 2, 2, 2, 2, 2, 3, 12, 6, 1], "trimStart": 6144, "samples": 84480}], "words": ["Pay", "R12,480", "on", "12", "Dec,", "then", "say", "it."], "spelled": ["pˈeɪ", "ˈɑːɹ twˈɛlv,fˈɔːɹhˈʌndɹɪd ˈeɪɾi", "ˈɔn", "twˈɛlv", "dˈɛk,", "ðˈɛn", "sˈeɪ", "ɪt."]}
''';

Map<String, Object?> _report(String json) =>
    (jsonDecode(json) as Map).cast<String, Object?>();

/// Speech-like sound: a 220 Hz tone in each of [bursts] (start, end in
/// seconds), silence elsewhere, [seconds] long at 24 kHz.
Pcm _bursts(double seconds, List<(double, double)> bursts) {
  const rate = 24000;
  final out = Int16List((seconds * rate).round());
  for (final (a, b) in bursts) {
    for (var i = (a * rate).round(); i < (b * rate).round(); i++) {
      out[i] = (8000 * math.sin(2 * math.pi * 220 * i / rate)).round();
    }
  }
  return Pcm(rate, out);
}

void main() {
  group('Kokoro times its own words', () {
    test('Given a line Kokoro says in fewer words than it is written, when '
        'timed, then every written word gets its own stretch, in order, '
        'inside the sound', () {
      final words = kokoroLineWords(_report(_goal))!;
      expect(words.map((w) => w.w), [
        'Save',
        'for',
        'a',
        'goal',
        'together,',
        'a',
        'month',
        'at',
        'a',
        'time.',
      ]);
      for (var i = 0; i < words.length; i++) {
        expect(words[i].e, greaterThan(words[i].s), reason: words[i].w);
        if (i > 0) {
          expect(words[i].s, greaterThanOrEqualTo(words[i - 1].e - 1e-9));
        }
      }
      expect(words.first.s, greaterThan(0));
      expect(words.last.e, lessThanOrEqualTo(2.5814));
      // "for a" is one spoken word: "for" has its start, "a" its end.
      expect(words[1].s, closeTo(0.42, 0.03));
      expect(words[2].e, closeTo(0.57, 0.03));
      // The comma's pause lies between "together," and "a".
      expect(words[5].s - words[4].e, greaterThan(0.1));
    });

    test('Given a written word said as several (R12,480), when timed, then '
        'it spans all of them and the next word starts after', () {
      final words = kokoroLineWords(_report(_money))!;
      expect(words.map((w) => w.w).toList(), [
        'Pay',
        'R12,480',
        'on',
        '12',
        'Dec,',
        'then',
        'say',
        'it.',
      ]);
      final money = words[1];
      expect(money.e - money.s, greaterThan(1.2));
      expect(words[2].s, greaterThanOrEqualTo(money.e));
    });

    test('Given a long line said in two pieces, when timed, then the second '
        "piece's words follow the first's sound", () {
      const one = KokoroPiece(
        phonemes: 'ab cd.',
        frames: [4, 2, 2, 1, 2, 2, 3, 1],
        trimStart: 1200,
        samples: 7200,
      );
      final words = kokoroWordTimes(
        words: ['ab', 'cd.', 'ab', 'cd.'],
        spelled: ['ab', 'cd.', 'ab', 'cd.'],
        pieces: [one, one],
      )!;
      // Piece one: the pad's 4 frames, less 1200 trimmed, is 1200 samples.
      expect(words[0].s, closeTo(1200 / 24000, 1e-9));
      expect(words[2].s, closeTo((7200 + 1200) / 24000, 1e-9));
      expect(words[3].e, lessThanOrEqualTo(14400 / 24000));
    });

    test('Given no pieces, frames that do not match the phonemes, or a '
        'spelling missing, then there are no times', () {
      expect(kokoroLineWords(null), isNull);
      expect(kokoroLineWords({'out': '/x.wav', 'seconds': 1.0}), isNull);
      expect(
        kokoroWordTimes(
          words: ['ab'],
          spelled: ['ab'],
          pieces: const [
            KokoroPiece(
              phonemes: 'ab',
              frames: [1, 1],
              trimStart: 0,
              samples: 600,
            ),
          ],
        ),
        isNull,
      );
      final r = _report(_goal)..['spelled'] = ['sˈeɪv'];
      expect(kokoroLineWords(r), isNull);
    });

    test('Given the synthesis script, then it asks the model for its '
        'durations and reports each line with its pieces and spellings', () {
      expect(kokoroScript, contains("DURATIONS = '/encoder/Clip_output_0'"));
      expect(kokoroScript, contains("done['pieces']"));
      expect(kokoroScript, contains("done['spelled']"));
      // An older model without the tensor still voices, untimed.
      expect(kokoroScript, contains('kokoro.create('));
      expect(
        KokoroProvider(
          const BlaqHome('/h'),
          voice: 'af_heart',
          speed: 1,
        ).timesWords,
        isTrue,
      );
    });
  });

  group('An estimate when nothing can time a line', () {
    test('Given a line and its sound, when estimated, then the words share '
        'the speech by syllables, with a pause at the comma', () {
      final pcm = _bursts(3, [(0.3, 1.2), (1.5, 2.7)]);
      final words = estimateWordTimes([
        'Share',
        'a',
        'wallet,',
        'and',
        'see',
        'who',
        'paid',
      ], pcm);
      expect(words.first.s, closeTo(0.3, 0.03));
      expect(words.last.e, closeTo(2.7, 0.03));
      for (var i = 1; i < words.length; i++) {
        expect(words[i].s, greaterThanOrEqualTo(words[i - 1].e - 1e-9));
      }
      // "wallet," is two syllables, "a" one; a pause follows the comma.
      expect(
        words[2].e - words[2].s,
        closeTo(2 * (words[1].e - words[1].s), 1e-6),
      );
      expect(words[3].s - words[2].e, greaterThan(0.1));
    });

    test('Given silence, then the words share the whole line', () {
      final words = estimateWordTimes(['one', 'two'], Pcm.silence(24000, 1));
      expect(words.first.s, 0);
      expect(words.last.e, closeTo(1, 1e-9));
    });

    test('Syllables: vowel groups, a silent e dropped, digits one each', () {
      expect(syllables('wallet'), 2);
      expect(syllables('time.'), 1);
      expect(syllables('table'), 2);
      expect(syllables('together'), 3);
      expect(syllables('R12'), 2);
      expect(syllables('—'), 1);
    });

    test('Given a recording and no whisper.cpp, when voiced, then the line '
        'plays with estimated words, says so, and is estimated again next '
        'time rather than kept as heard', () async {
      final root = Directory.systemTemp.createTempSync('voice_estimate').path;
      addTearDown(() => Directory(root).deleteSync(recursive: true));
      File(
        '$root/take.wav',
      ).writeAsBytesSync(_bursts(2, [(0.2, 0.8), (1.0, 1.8)]).toWav());
      final env = {
        'PATH': '',
        'HOME': root,
        'WHISPER_CLI': '/nonexistent/whisper-cli',
      };
      final said = <String>[];
      final t = await voiceTake(
        root,
        'promo',
        text: 'Just say it, then go.',
        voice: 'kokoro:af_heart',
        take: 'take.wav',
        ffmpeg: 'ffmpeg',
        log: said.add,
        env: env,
      );
      expect(t.estimated, isTrue);
      expect(t.words.map((w) => w.word), ['Just', 'say', 'it,', 'then', 'go.']);
      expect(t.words.first.start, closeTo(0.2, 0.03));
      expect(said.single, allOf(contains('estimated'), contains('whisper')));
      final kept = cachedTake(
        root,
        'promo',
        text: 'Just say it, then go.',
        voice: 'kokoro:af_heart',
        take: 'take.wav',
      )!;
      expect(kept.timedBy, 'estimate');
      said.clear();
      await voiceTake(
        root,
        'promo',
        text: 'Just say it, then go.',
        voice: 'kokoro:af_heart',
        take: 'take.wav',
        ffmpeg: 'ffmpeg',
        log: said.add,
        env: env,
      );
      expect(said, isNotEmpty, reason: 'tried again, not read as heard');
    });
  });

  group('voice setup', () {
    test('Given nothing installed, then the plan lists Kokoro with sizes '
        'and a time, and no whisper model unless asked', () {
      final h = BlaqHome(
        Directory.systemTemp.createTempSync('blaq_reel_plan').path,
      );
      addTearDown(() => Directory(h.root).deleteSync(recursive: true));
      final plain = setupPlan(
        h,
        packages: true,
        whisper: false,
        multilingual: false,
      );
      expect(plain.join('\n'), contains('Kokoro model'));
      expect(plain.join('\n'), isNot(contains('whisper')));
      expect(plain.last, contains('About 170 MB'));
      expect(plain.last, contains('minutes'));
      final all = setupPlan(
        h,
        packages: true,
        whisper: true,
        multilingual: true,
      );
      expect(all.where((l) => l.contains('whisper')).length, 2);
      expect(all.last, contains('About 466 MB'));
    });

    test('Given everything there, then there is nothing to fetch', () {
      final h = BlaqHome(
        Directory.systemTemp.createTempSync('blaq_reel_plan').path,
      );
      addTearDown(() => Directory(h.root).deleteSync(recursive: true));
      for (final f in [h.kokoroModel, h.kokoroVoices, h.whisperModel]) {
        File(f)
          ..createSync(recursive: true)
          ..writeAsStringSync('x');
      }
      expect(
        setupPlan(h, packages: false, whisper: true, multilingual: false),
        isEmpty,
      );
    });

    test('Given no whisper.cpp, then doctor calls it optional for Kokoro '
        'lines and names the current Homebrew formula', () {
      final checks = checkVoiceTools(
        home: BlaqHome('${Directory.systemTemp.path}/none'),
        env: {'PATH': '/nonexistent'},
        // Not this machine's Homebrew, which may have it.
        brewBins: const [],
      );
      final cli = checks.firstWhere((c) => c.name.contains('whisper-cli'));
      expect(cli.ok, isFalse);
      expect(cli.fix, startsWith('optional'));
      expect(cli.fix, contains('Kokoro times its own words'));
      expect(cli.fix, contains('brew install whisper.cpp'));
      expect(cli.fix, isNot(contains('whisper-cpp')));
    });
  });
}
