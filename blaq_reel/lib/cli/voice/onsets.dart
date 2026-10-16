/// Fitting word times to the sound itself.
///
/// A speech-to-text model says roughly when each word is spoken, but its
/// times are made from the model's attention, not from the waveform: they run
/// about a tenth of a second behind the first consonant. For an action that
/// has to land on a word that is too late to look right, and the sound is
/// right there to ask. So each word's start is moved to the loudest rise in
/// the sound just before the model's time, and its end to where the sound
/// dies away.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import '../../src/narration/model.dart';
import 'wav.dart';

/// Frame length of the loudness curve, in seconds.
const _frame = 0.01;

/// Loudness of [samples] in decibels, a value every [_frame] seconds, lightly
/// smoothed.
Float64List loudness(Pcm pcm) {
  final hop = math.max(1, (pcm.rate * _frame).round());
  final n = pcm.samples.length ~/ hop;
  final raw = Float64List(n);
  for (var i = 0; i < n; i++) {
    var sum = 0.0;
    for (var j = i * hop; j < (i + 1) * hop; j++) {
      final v = pcm.samples[j] / 32768;
      sum += v * v;
    }
    raw[i] = 10 * math.log(sum / hop + 1e-9) / math.ln10;
  }
  final out = Float64List(n);
  for (var i = 0; i < n; i++) {
    out[i] =
        (raw[math.max(0, i - 1)] + raw[i] + raw[math.min(n - 1, i + 1)]) / 3;
  }
  return out;
}

/// [words] with each start moved onto the sound and each end trimmed to it.
///
/// A start moves to a sharp rise in loudness (at least [minRise] dB in 30 ms)
/// found from [back] seconds before the model's time to [forward] seconds
/// after it, never earlier than [gap] after the word before. Of several, the
/// one that rises most wins, less [penalty] dB for every second it lies before
/// the model's time; with none, the start stays. An end is the last moment the
/// sound holds within 22 dB of the word's loudest, up to the next word's start
/// (or the end of [pcm]).
List<HeardWord> snapToSound(
  List<HeardWord> words,
  Pcm pcm, {
  double back = 0.35,
  double forward = 0.03,
  double minRise = 6,
  double gap = 0.04,
  double penalty = 40,
}) {
  if (words.isEmpty || pcm.samples.length < pcm.rate ~/ 10) return words;
  final db = loudness(pcm);
  final n = db.length;
  final rise = Float64List(n);
  for (var i = 0; i < n - 3; i++) {
    rise[i] = db[i + 3] - db[i];
  }
  int frameOf(double t) => (t / _frame).round().clamp(0, n - 1);

  final starts = <double>[];
  var previous = -1.0;
  for (final w in words) {
    final lo = math.max(
      frameOf(w.s - back),
      previous < 0 ? 0 : frameOf(previous + gap) + 1,
    );
    final hi = math.min(n - 4, frameOf(w.s + forward));
    var best = -1;
    var top = -1e9;
    for (var i = lo; i <= hi; i++) {
      // A peak of the rise, not its shoulder.
      if (rise[i] < minRise ||
          rise[i] < rise[math.max(0, i - 1)] ||
          rise[i] < rise[i + 1]) {
        continue;
      }
      final score = rise[i] - penalty * math.max(0, w.s - i * _frame);
      if (score > top) {
        top = score;
        best = i;
      }
    }
    var s = best < 0 ? w.s : best * _frame;
    if (previous >= 0 && s < previous + gap) s = math.max(w.s, previous + gap);
    starts.add(s);
    previous = s;
  }

  final out = <HeardWord>[];
  for (var k = 0; k < words.length; k++) {
    final s = starts[k];
    final limit = k + 1 < words.length ? starts[k + 1] : pcm.seconds;
    // Two frames short of the next word, whose rise the smoothing spreads back.
    final a = frameOf(s), b = math.max(a, math.min(n - 1, frameOf(limit)) - 2);
    var peak = -200.0;
    for (var i = a; i <= b; i++) {
      peak = math.max(peak, db[i]);
    }
    var end = limit;
    if (peak > -80) {
      // The last stretch of two loud frames before the next word: a lone
      // frame is the next word's consonant, or a click.
      for (var i = b; i > a; i--) {
        if (db[i] > peak - 22 && db[i - 1] > peak - 22) {
          end = math.min(limit, (i + 1) * _frame);
          break;
        }
      }
    }
    out.add(HeardWord(words[k].w, s, math.max(end, s + _frame)));
  }
  return out;
}
