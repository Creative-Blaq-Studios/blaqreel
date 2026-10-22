/// When each word of a voiced line is said, without listening to it.
///
/// Kokoro makes its sound from a duration for every phoneme, so the words'
/// times are known as the line is made: [kokoroWordTimes] reads them from
/// what `synth.py` reports. For a line no one can time (a voice that reports
/// nothing, with whisper.cpp not installed), [estimateWordTimes] spreads the
/// words over the stretch of the sound that is speech, so the line still
/// plays, with captions that are close.
library;

import 'dart:math' as math;

import '../../src/narration/model.dart';
import 'onsets.dart' show loudness;
import 'wav.dart';

/// Samples of sound Kokoro makes for each frame of a phoneme's duration.
const kokoroHop = 600;

/// One stretch of a Kokoro line as `synth.py` reports it: Kokoro says a long
/// line in pieces, each phonemised, voiced and trimmed of its silence alone.
class KokoroPiece {
  /// The piece's phonemes, one per token Kokoro read.
  final String phonemes;

  /// Frames per token: the start pad, one per phoneme, the end pad.
  final List<int> frames;

  /// Samples trimmed from the start of the piece's sound.
  final int trimStart;

  /// Samples the piece kept, after trimming.
  final int samples;

  /// A piece.
  const KokoroPiece({
    required this.phonemes,
    required this.frames,
    required this.trimStart,
    required this.samples,
  });

  /// Reads `{phonemes, frames, trimStart, samples}`; null for anything else.
  static KokoroPiece? fromJson(Object? j) {
    if (j is! Map) return null;
    final phonemes = j['phonemes'];
    final frames = j['frames'];
    final trim = j['trimStart'];
    final samples = j['samples'];
    if (phonemes is! String ||
        frames is! List ||
        trim is! num ||
        samples is! num) {
      return null;
    }
    return KokoroPiece(
      phonemes: phonemes,
      frames: [for (final f in frames) (f as num).round()],
      trimStart: trim.round(),
      samples: samples.round(),
    );
  }
}

/// Characters that carry no sound of their own: spaces and punctuation.
/// Their frames are pauses, between words.
final _silent = RegExp(r'''[\s;:,.!?¡¿—–…"'«»“”()\[\]-]''');

class _Ph {
  final String c;
  final double s, e;
  final int word;
  const _Ph(this.c, this.s, this.e, [this.word = -1]);
}

/// The [words] of a Kokoro line timed from its [pieces], in seconds from the
/// first sample of the line's sound at [rate].
///
/// Kokoro phonemises a line as a whole, which is not word by word: "for a"
/// comes out as one word, `fɚɹə`, and "R12,480" as several. So each word is
/// [spelled] alone too (its phonemes said on their own), and the two are
/// lined up a phoneme at a time, by the fewest changes that turn one into
/// the other. A word then runs from the start of the first phoneme of the
/// line matched to it to the end of the last; the pauses at spaces and
/// punctuation fall between words. A word with no phoneme of its own (a
/// dash) gets a sliver where it falls.
///
/// Returns null when there is nothing to go on: no pieces, a piece whose
/// frames do not match its phonemes, or [spelled] not one per word.
List<HeardWord>? kokoroWordTimes({
  required List<String> words,
  required List<String> spelled,
  required List<KokoroPiece> pieces,
  int rate = 24000,
  int hop = kokoroHop,
}) {
  if (words.isEmpty || pieces.isEmpty || spelled.length != words.length) {
    return null;
  }
  // The line's phonemes, each with its time, the silent ones left out.
  final line = <_Ph>[];
  var offset = 0;
  for (final p in pieces) {
    final chars = p.phonemes.runes.map(String.fromCharCode).toList();
    if (p.frames.length != chars.length + 2) return null;
    var at = p.frames.first * hop - p.trimStart;
    for (var k = 0; k < chars.length; k++) {
      final len = p.frames[k + 1] * hop;
      final s = at.clamp(0, p.samples);
      final e = (at + len).clamp(0, p.samples);
      at += len;
      if (_silent.hasMatch(chars[k])) continue;
      line.add(_Ph(chars[k], (offset + s) / rate, (offset + e) / rate));
    }
    offset += p.samples;
  }
  if (line.isEmpty) return null;
  // Each word's phonemes alone, in order, marked with the word.
  final alone = <_Ph>[
    for (var w = 0; w < words.length; w++)
      for (final c in spelled[w].runes.map(String.fromCharCode))
        if (!_silent.hasMatch(c)) _Ph(c, 0, 0, w),
  ];
  final owner = _lineUp(alone, line);

  // Each word's stretch: its first and last phoneme in the line.
  final first = List<int?>.filled(words.length, null);
  final last = List<int?>.filled(words.length, null);
  for (var i = 0; i < line.length; i++) {
    final w = owner[i];
    first[w] ??= i;
    last[w] = i;
  }
  final out = <HeardWord>[];
  for (var w = 0; w < words.length; w++) {
    final a = first[w], b = last[w];
    if (a != null && b != null) {
      out.add(HeardWord(words[w], line[a].s, line[b].e));
      continue;
    }
    // Nothing of its own: a sliver at the end of the word before (or the
    // start of the line).
    final at = out.isEmpty ? line.first.s : out.last.e;
    out.add(HeardWord(words[w], at, at));
  }
  return out;
}

/// For each phoneme of [line], the word of [alone] it belongs to: the two
/// lined up by the fewest changes (Levenshtein), a phoneme the line adds
/// going to the word of the phoneme before it (the first word at the start).
/// Words come out in order, never going back.
List<int> _lineUp(List<_Ph> alone, List<_Ph> line) {
  final n = alone.length, m = line.length;
  if (n == 0) return List.filled(m, 0);
  // cost[i][j]: changes to make alone[0, i) into line[0, j).
  final cost = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
  for (var i = 0; i <= n; i++) {
    cost[i][0] = i;
  }
  for (var j = 0; j <= m; j++) {
    cost[0][j] = j;
  }
  for (var i = 1; i <= n; i++) {
    for (var j = 1; j <= m; j++) {
      final same = alone[i - 1].c == line[j - 1].c ? 0 : 1;
      cost[i][j] = math.min(
        cost[i - 1][j - 1] + same,
        math.min(cost[i - 1][j] + 1, cost[i][j - 1] + 1),
      );
    }
  }
  final owner = List<int>.filled(m, -1);
  var i = n, j = m;
  while (j > 0) {
    if (i > 0 &&
        cost[i][j] ==
            cost[i - 1][j - 1] + (alone[i - 1].c == line[j - 1].c ? 0 : 1)) {
      owner[j - 1] = alone[i - 1].word;
      i--;
      j--;
    } else if (i > 0 && cost[i][j] == cost[i - 1][j] + 1) {
      i--;
    } else {
      // The line has a phoneme the words alone do not: it is the word's
      // that comes before it, settled below.
      j--;
    }
  }
  var word = alone.first.word;
  for (var k = 0; k < m; k++) {
    if (owner[k] < 0) {
      owner[k] = word;
    } else {
      // Keep them in order: an alignment never goes back, but be sure.
      word = math.max(word, owner[k]);
      owner[k] = word;
    }
  }
  return owner;
}

/// [words] spread over the speech in [pcm], as an estimate where nothing
/// can time them.
///
/// The speech is the stretch from the first to the last moment within 35 dB
/// of the loudest. Each word takes a share of it by its syllables (vowel
/// groups, at least one), and a comma, a colon or a full stop after a word
/// leaves a pause of about a syllable or two. Good enough for captions,
/// which show a few words at a time; not for an action that must land on a
/// word.
List<HeardWord> estimateWordTimes(List<String> words, Pcm pcm) {
  if (words.isEmpty) return const [];
  final db = loudness(pcm);
  var from = 0.0, to = pcm.seconds;
  if (db.isNotEmpty) {
    final peak = db.reduce(math.max);
    final a = db.indexWhere((d) => d > peak - 35);
    final b = db.lastIndexWhere((d) => d > peak - 35);
    if (a >= 0 && b > a) {
      from = a * 0.01;
      to = math.min(pcm.seconds, (b + 1) * 0.01);
    }
  }
  final weights = [for (final w in words) syllables(w).toDouble()];
  final pauses = [
    for (var i = 0; i < words.length; i++)
      i == words.length - 1 ? 0.0 : _pauseAfter(words[i]),
  ];
  final total =
      weights.fold<double>(0, (a, b) => a + b) +
      pauses.fold<double>(0, (a, b) => a + b);
  final unit = (to - from) / total;
  final out = <HeardWord>[];
  var at = from;
  for (var i = 0; i < words.length; i++) {
    final e = at + weights[i] * unit;
    out.add(HeardWord(words[i], at, e));
    at = e + pauses[i] * unit;
  }
  return out;
}

/// About how many syllables [word] has: its groups of vowels (y included),
/// a final silent e left out, a number read out digit by digit; at least
/// one.
int syllables(String word) {
  final w = word.toLowerCase();
  final digits = RegExp(r'\d').allMatches(w).length;
  final letters = w.replaceAll(RegExp(r'[^a-zà-ÿ]'), '');
  var groups = RegExp(r'[aeiouyà-ÿ]+').allMatches(letters).length;
  if (letters.length > 2 &&
      letters.endsWith('e') &&
      !letters.endsWith('le') &&
      groups > 1) {
    groups--;
  }
  return math.max(1, groups + digits);
}

double _pauseAfter(String word) {
  final w = word.trimRight();
  if (RegExp(r'[.!?…]["”’)]*$').hasMatch(w)) return 1.5;
  if (RegExp(r'[,;:—–]["”’)]*$').hasMatch(w)) return 1.0;
  return 0;
}
