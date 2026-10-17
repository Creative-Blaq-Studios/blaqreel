/// Finding the beats in a piece of music: pure Dart, from mono samples.
///
/// The method is the usual one for a steady pulse (Ellis, "Beat tracking by
/// dynamic programming", 2007): an onset-strength envelope from the change in
/// a mel spectrogram, a tempo from its autocorrelation with a prior toward
/// 120 beats a minute, and the beats by dynamic programming over the envelope
/// with a penalty on straying from the tempo. Each beat is then moved onto
/// the sharpest rise in the signal beside it, and the bars are found by which
/// beat of four (or three) carries the accent.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'grid.dart';

/// The sample rate [analyzeBeats] expects its samples at, and the one the
/// decoder in `cache.dart` writes.
const beatSampleRate = 22050;

/// The slowest and fastest tempo the analysis will name, in beats a minute.
const slowestTempo = 70.0, fastestTempo = 180.0;

const _fftSize = 1024;
const _hop = 256;
const _bands = 40;

/// Finds the beats in [samples] (mono, between -1 and 1, at [rate]).
///
/// Returns a grid with no beats and a note when the track is silent, too
/// short or has no steady pulse. Otherwise the tempo is between
/// [slowestTempo] and [fastestTempo] (a track that could be read at half or
/// double speed lists the other in [BeatGrid.alternatives]), the beats are in
/// seconds, and [BeatGrid.confidence] and [BeatGrid.barConfidence] say how far
/// to trust them.
BeatGrid analyzeBeats(Float32List samples, {int rate = beatSampleRate}) {
  final length = samples.length / rate;
  if (length < 4) {
    return BeatGrid.none(
      length: length,
      notes: const ['The track is too short to find a beat in.'],
    );
  }
  var peak = 0.0;
  for (final s in samples) {
    peak = math.max(peak, s.abs());
  }
  if (peak < 1e-4) {
    return BeatGrid.none(length: length, notes: const ['The track is silent.']);
  }

  final spectra = _Spectra.of(samples, rate);
  final fps = rate / _hop;
  final onset = spectra.onset;
  final tempo = _tempo(onset, fps);
  if (tempo == null || tempo.pulse < 0.1) {
    return BeatGrid.none(
      length: length,
      notes: const ['No steady pulse: the track has no beat to follow.'],
    );
  }

  final frames = _onBass(spectra, _track(onset, tempo.period));
  final times = [
    for (final f in frames) _refine(samples, rate, f * _hop / rate),
  ];
  final steady = _steady(times, tempo.period / fps, onset, fps);
  if (steady.length < 4) {
    return BeatGrid.none(
      length: length,
      notes: const ['No steady pulse: the beats do not keep time.'],
    );
  }
  final bpm = _bpmOf(steady);
  final period = 60 / bpm;

  final confidence = _confidence(
    onset: onset,
    beats: steady,
    fps: fps,
    pulse: tempo.pulse,
    period: period,
  );
  final bars = _bars(spectra, steady, fps);

  final notes = <String>[];
  if (confidence < confidentTempo) {
    notes.add('The pulse is weak: the beats are a best guess.');
  }
  if (bars.confidence < confidentBars) {
    notes.add('Bar starts are a guess: no steady accent pattern was heard.');
  }
  return BeatGrid(
    bpm: bpm,
    confidence: confidence,
    beatsPerBar: bars.perBar,
    barConfidence: bars.confidence,
    length: length,
    beats: steady,
    downbeats: [for (final i in bars.starts) steady[i]],
    alternatives: [
      for (final a in tempo.alternatives) a > bpm ? bpm * 2 : bpm / 2,
    ],
    notes: notes,
  );
}

// ── The spectrogram ─────────────────────────────────────────────────────────

/// What the analysis reads from the sound, one row per frame of [_hop]
/// samples.
class _Spectra {
  /// Frames.
  final int count;

  /// Onset strength: how much each frame's mel bands rose over the last.
  final Float64List onset;

  /// Level in dB of the bass (30 to 160 Hz).
  final Float64List bass;

  /// How much the bass rose over the last frame, in dB.
  final Float64List bassOnset;

  /// Level in dB of the whole frame.
  final Float64List loud;

  /// 12 pitch classes a frame, flat.
  final Float64List chroma;

  _Spectra(
    this.count,
    this.onset,
    this.bass,
    this.bassOnset,
    this.loud,
    this.chroma,
  );

  factory _Spectra.of(Float32List x, int rate) {
    final count = x.length ~/ _hop + 1;
    final fft = _Fft(_fftSize);
    final bands = _Bands.mel(rate);
    final window = Float64List(_fftSize);
    for (var i = 0; i < _fftSize; i++) {
      window[i] = 0.5 - 0.5 * math.cos(2 * math.pi * i / _fftSize);
    }
    // A full-scale sine comes out at a power of about a quarter.
    final norm = 1 / math.pow(_fftSize / 2, 2);

    final mel = Float64List(count * _bands);
    final bass = Float64List(count);
    final loud = Float64List(count);
    final chroma = Float64List(count * 12);
    final re = Float64List(_fftSize), im = Float64List(_fftSize);
    final pa = Float64List(_fftSize ~/ 2 + 1);
    final pb = Float64List(_fftSize ~/ 2 + 1);

    void take(int k, Float64List power) {
      var total = 0.0, low = 0.0;
      for (var j = 1; j <= _fftSize ~/ 2; j++) {
        final p = power[j] * norm;
        total += p;
        if (j >= bands.bassFrom && j <= bands.bassTo) low += p;
        final c = bands.pitchClass[j];
        if (c >= 0) chroma[k * 12 + c] += math.sqrt(p);
      }
      for (var b = 0; b < _bands; b++) {
        final w = bands.weights[b];
        var s = 0.0;
        for (var i = 0; i < w.length; i++) {
          s += w[i] * power[bands.start[b] + i];
        }
        mel[k * _bands + b] = s * norm;
      }
      bass[k] = low;
      loud[k] = total;
    }

    for (var k = 0; k < count; k += 2) {
      // Two real frames in one complex transform: one in the real part, one
      // in the imaginary, told apart again by symmetry.
      final two = k + 1 < count;
      final a0 = k * _hop - _fftSize ~/ 2;
      final b0 = (k + 1) * _hop - _fftSize ~/ 2;
      for (var i = 0; i < _fftSize; i++) {
        final ia = a0 + i, ib = b0 + i;
        re[i] = ia >= 0 && ia < x.length ? x[ia] * window[i] : 0;
        im[i] = two && ib >= 0 && ib < x.length ? x[ib] * window[i] : 0;
      }
      fft.forward(re, im);
      for (var j = 0; j <= _fftSize ~/ 2; j++) {
        final n = (_fftSize - j) % _fftSize;
        final ar = (re[j] + re[n]) / 2, ai = (im[j] - im[n]) / 2;
        final br = (im[j] + im[n]) / 2, bi = (re[n] - re[j]) / 2;
        pa[j] = ar * ar + ai * ai;
        pb[j] = br * br + bi * bi;
      }
      take(k, pa);
      if (two) take(k + 1, pb);
    }

    // In dB, with nothing counted that is more than 60 dB below the loudest:
    // the noise floor of a quiet passage is not an onset.
    for (var i = 0; i < mel.length; i++) {
      mel[i] = 10 * math.log(math.max(mel[i], 1e-10)) / math.ln10;
    }
    for (var k = 0; k < count; k++) {
      bass[k] = 10 * math.log(math.max(bass[k], 1e-10)) / math.ln10;
      loud[k] = 10 * math.log(math.max(loud[k], 1e-10)) / math.ln10;
    }
    var top = -200.0;
    for (final v in mel) {
      top = math.max(top, v);
    }
    final floor = top - 60;
    for (var i = 0; i < mel.length; i++) {
      mel[i] = math.max(mel[i], floor);
    }

    // The rise over the loudest of the three neighbouring bands a frame
    // earlier: a note sliding between bands is not an onset.
    final onset = Float64List(count);
    for (var k = 1; k < count; k++) {
      var sum = 0.0;
      for (var b = 0; b < _bands; b++) {
        var before = mel[(k - 1) * _bands + b];
        if (b > 0) before = math.max(before, mel[(k - 1) * _bands + b - 1]);
        if (b < _bands - 1) {
          before = math.max(before, mel[(k - 1) * _bands + b + 1]);
        }
        final d = mel[k * _bands + b] - before;
        if (d > 0) sum += d;
      }
      onset[k] = sum / _bands;
    }
    var low = -200.0;
    for (final v in bass) {
      low = math.max(low, v);
    }
    final bassOnset = Float64List(count);
    for (var k = 1; k < count; k++) {
      final now = math.max(bass[k], low - 60);
      final before = math.max(bass[k - 1], low - 60);
      bassOnset[k] = math.max(0, now - before);
    }
    return _Spectra(count, onset, bass, bassOnset, loud, chroma);
  }
}

/// A radix-2 FFT of a fixed size.
class _Fft {
  final int n;
  final Float64List _cos, _sin;
  final Int32List _rev;

  _Fft(this.n)
    : _cos = Float64List(n ~/ 2),
      _sin = Float64List(n ~/ 2),
      _rev = Int32List(n) {
    for (var i = 0; i < n ~/ 2; i++) {
      final a = -2 * math.pi * i / n;
      _cos[i] = math.cos(a);
      _sin[i] = math.sin(a);
    }
    final bits = (math.log(n) / math.ln2).round();
    for (var i = 0; i < n; i++) {
      var r = 0, v = i;
      for (var b = 0; b < bits; b++) {
        r = (r << 1) | (v & 1);
        v >>= 1;
      }
      _rev[i] = r;
    }
  }

  /// The transform of ([re], [im]), in place.
  void forward(Float64List re, Float64List im) {
    for (var i = 0; i < n; i++) {
      final j = _rev[i];
      if (j > i) {
        final tr = re[i], ti = im[i];
        re[i] = re[j];
        im[i] = im[j];
        re[j] = tr;
        im[j] = ti;
      }
    }
    for (var size = 2; size <= n; size <<= 1) {
      final half = size >> 1, step = n ~/ size;
      for (var i = 0; i < n; i += size) {
        for (var j = 0, k = 0; j < half; j++, k += step) {
          final a = i + j, b = a + half;
          final wr = _cos[k], wi = _sin[k];
          final tr = re[b] * wr - im[b] * wi;
          final ti = re[b] * wi + im[b] * wr;
          re[b] = re[a] - tr;
          im[b] = im[a] - ti;
          re[a] += tr;
          im[a] += ti;
        }
      }
    }
  }
}

/// The mel bands, and which bins are bass or which pitch class.
class _Bands {
  final List<int> start;
  final List<Float64List> weights;
  final Int8List pitchClass;
  final int bassFrom, bassTo;

  _Bands(this.start, this.weights, this.pitchClass, this.bassFrom, this.bassTo);

  factory _Bands.mel(int rate) {
    const fMin = 30.0;
    final fMax = math.min(10000.0, rate / 2);
    double mel(double f) => 2595 * math.log(1 + f / 700) / math.ln10;
    double hz(double m) => 700 * (math.pow(10, m / 2595) - 1);
    final lo = mel(fMin), hi = mel(fMax);
    final edge = [
      for (var i = 0; i < _bands + 2; i++)
        hz(lo + (hi - lo) * i / (_bands + 1)),
    ];
    final binHz = rate / _fftSize;
    final start = <int>[];
    final weights = <Float64List>[];
    for (var b = 0; b < _bands; b++) {
      final left = edge[b], mid = edge[b + 1], right = edge[b + 2];
      final from = math.max(1, (left / binHz).floor());
      final to = math.min(_fftSize ~/ 2, (right / binHz).ceil());
      final w = <double>[];
      for (var j = from; j <= to; j++) {
        final f = j * binHz;
        w.add(
          f <= left || f >= right
              ? 0
              : f <= mid
              ? (f - left) / (mid - left)
              : (right - f) / (right - mid),
        );
      }
      if (w.every((x) => x == 0)) {
        // A band narrower than a bin: the bin beside its middle.
        final j = (mid / binHz).round().clamp(1, _fftSize ~/ 2);
        start.add(j);
        weights.add(Float64List.fromList([1]));
      } else {
        start.add(from);
        weights.add(Float64List.fromList(w));
      }
    }
    final pitch = Int8List(_fftSize ~/ 2 + 1)
      ..fillRange(0, _fftSize ~/ 2 + 1, -1);
    for (var j = 1; j <= _fftSize ~/ 2; j++) {
      final f = j * binHz;
      if (f < 140 || f > 2500) continue;
      final semis = (12 * math.log(f / 440) / math.ln2).round();
      pitch[j] = (semis + 9) % 12;
    }
    return _Bands(
      start,
      weights,
      pitch,
      math.max(1, (30 / binHz).round()),
      math.max(2, (160 / binHz).round()),
    );
  }
}

// ── The tempo ───────────────────────────────────────────────────────────────

/// The tempo the autocorrelation of the onsets settles on.
class _Tempo {
  /// Frames between beats.
  final double period;

  /// How steady the pulse is, 0 to 1.
  final double pulse;

  /// Other tempos that fit about as well, in beats a minute.
  final List<double> alternatives;

  _Tempo(this.period, this.pulse, this.alternatives);
}

_Tempo? _tempo(Float64List onset, double fps) {
  final n = onset.length;
  var mean = 0.0;
  for (final v in onset) {
    mean += v;
  }
  mean /= n;
  final x = Float64List(n);
  for (var i = 0; i < n; i++) {
    x[i] = onset[i] - mean;
  }
  // Four seconds of lag: two bars at 120.
  final maxLag = math.min((4.2 * fps).round(), n ~/ 2);
  final r = Float64List(maxLag + 2);
  for (var lag = 0; lag <= maxLag; lag++) {
    var s = 0.0;
    for (var i = 0; i + lag < n; i++) {
      s += x[i] * x[i + lag];
    }
    r[lag] = s / (n - lag);
  }
  if (r[0] <= 1e-12) return null;
  for (var lag = maxLag; lag >= 0; lag--) {
    r[lag] /= r[0];
  }

  double at(double pos) {
    final i = pos.floor();
    if (i < 0 || i >= maxLag) return 0;
    final f = pos - i;
    return r[i] * (1 - f) + r[i + 1] * f;
  }

  // The pulse at a period: the mean of the autocorrelation at its multiples,
  // each allowed a frame either side for the rounding of a frame.
  double combTolerant(double tau) {
    var sum = 0.0, count = 0;
    for (var m = 1; m * tau <= maxLag - 1; m++) {
      final c = (m * tau).round();
      sum += math.max(0.0, math.max(r[c - 1], math.max(r[c], r[c + 1])));
      count++;
    }
    return count == 0 ? 0 : sum / count;
  }

  double combExact(double tau) {
    var sum = 0.0, count = 0;
    for (var m = 1; m * tau <= maxLag - 1; m++) {
      sum += at(m * tau);
      count++;
    }
    return count == 0 ? 0 : sum / count;
  }

  double prior(double bpm) {
    final octaves = math.log(bpm / 120) / math.ln2;
    return math.exp(-0.5 * octaves * octaves);
  }

  final slowest = 60 * fps / fastestTempo, fastest = 60 * fps / slowestTempo;
  var best = 0.0, bestTau = 0.0;
  for (var tau = slowest; tau <= fastest; tau += 0.25) {
    if (tau - 1 < 1 || tau * 2 > maxLag) continue;
    final score = combTolerant(tau) * prior(60 * fps / tau);
    if (score > best) {
      best = score;
      bestTau = tau;
    }
  }
  if (bestTau == 0) return null;

  var tau = bestTau, top = -1.0;
  for (var t = bestTau - 1.5; t <= bestTau + 1.5; t += 0.02) {
    final v = combExact(t);
    if (v > top) {
      top = v;
      tau = t;
    }
  }
  final pulse = combTolerant(tau).clamp(0.0, 1.0);

  // The tempos a listener might tap instead.
  final others = <double>[];
  for (final f in [2.0, 0.5]) {
    final other = tau * f;
    if (other < 0.15 * fps || other * 2 > maxLag) continue;
    if (combTolerant(other) >= 0.6 * pulse) {
      others.add(60 * fps / other);
    }
  }
  return _Tempo(tau, pulse, others..sort());
}

// ── The beats ───────────────────────────────────────────────────────────────

/// The beat frames: dynamic programming over the onset envelope, a beat at
/// each of which scores its onset strength less a penalty for its distance
/// from the last beat straying from [period] (in frames).
List<int> _track(Float64List onset, double period) {
  final n = onset.length;
  // The envelope in units of its deviation, a little blurred.
  var mean = 0.0;
  for (final v in onset) {
    mean += v;
  }
  mean /= n;
  var variance = 0.0;
  for (final v in onset) {
    variance += (v - mean) * (v - mean);
  }
  final deviation = math.sqrt(variance / n);
  if (deviation < 1e-9) return const [];
  final sigma = math.max(1.0, period / 32);
  final reach = (3 * sigma).ceil();
  final kernel = Float64List(2 * reach + 1);
  for (var i = -reach; i <= reach; i++) {
    kernel[i + reach] = math.exp(-0.5 * i * i / (sigma * sigma));
  }
  final local = Float64List(n);
  for (var i = 0; i < n; i++) {
    var s = 0.0;
    for (var j = -reach; j <= reach; j++) {
      final k = i + j;
      if (k >= 0 && k < n) s += onset[k] / deviation * kernel[j + reach];
    }
    local[i] = s;
  }
  var localMax = 0.0;
  for (final v in local) {
    localMax = math.max(localMax, v);
  }

  const tightness = 100.0;
  final near = (period / 2).round(), far = (2 * period).round();
  final cost = Float64List(far - near + 1);
  for (var d = near; d <= far; d++) {
    final l = math.log(d / period);
    cost[d - near] = -tightness * l * l;
  }
  final total = Float64List(n);
  final back = Int32List(n);
  var first = true;
  for (var i = 0; i < n; i++) {
    var best = double.negativeInfinity;
    var bestAt = 0;
    for (var d = near; d <= far; d++) {
      final j = i - d;
      final v = cost[d - near] + (j >= 0 ? total[j] : 0);
      if (v > best) {
        best = v;
        bestAt = d;
      }
    }
    total[i] = local[i] + best;
    if (first && local[i] < 0.01 * localMax) {
      back[i] = -1;
    } else {
      back[i] = i - bestAt;
      first = false;
    }
  }

  // The last beat is where the running score is highest: the first such
  // frame, so the beats laid on over silence after it are not counted.
  var last = 0;
  for (var i = 1; i < n; i++) {
    if (total[i] > total[last] + 1e-9) last = i;
  }
  final out = <int>[];
  for (var i = last; i >= 0; i = back[i]) {
    out.add(i);
    if (back[i] < 0) break;
  }
  final beats = out.reversed.toList();

  // Weak beats at either end are not beats.
  final smooth = <double>[];
  const hann = [0.0, 0.5, 1.0, 0.5, 0.0];
  for (var b = 0; b < beats.length; b++) {
    var s = 0.0;
    for (var k = -2; k <= 2; k++) {
      final j = b + k;
      if (j >= 0 && j < beats.length) s += local[beats[j]] * hann[k + 2];
    }
    smooth.add(s);
  }
  var sq = 0.0;
  for (final s in smooth) {
    sq += s * s;
  }
  final threshold = 0.5 * math.sqrt(sq / smooth.length);
  var from = 0, to = beats.length - 1;
  while (from < to && smooth[from] <= threshold) {
    from++;
  }
  while (to > from && smooth[to] <= threshold) {
    to--;
  }
  return beats.sublist(from, to + 1);
}

/// How far the spectrogram's onset frames fall before the hit they find, on
/// average, in seconds: a frame is a window that sees a hit just before it
/// is under its middle.
const _frameLag = 0.007;

/// The time of the onset beside [t]: where the signal's level climbs fastest,
/// the level over the next few milliseconds against the last few. The
/// spectrogram finds the beat to a frame or two; this puts it on the hit.
double _refine(Float32List x, int rate, double t) {
  const side = 64;
  final from = math.max(side, ((t - 0.015) * rate).round());
  final to = math.min(x.length - side, ((t + 0.03) * rate).round());
  if (to <= from) return t + _frameLag;
  // Prefix sums of the energy.
  final lo = from - side, hi = to + side;
  final sums = Float64List(hi - lo + 1);
  for (var i = lo; i < hi; i++) {
    sums[i - lo + 1] = sums[i - lo] + x[i] * x[i];
  }
  var best = 0.0, bestAt = -1, level = 0.0;
  for (var s = from; s <= to; s += 4) {
    final a = sums[s - lo] - sums[s - side - lo];
    final b = sums[s + side - lo] - sums[s - lo];
    level = math.max(level, math.sqrt(b / side));
    final rise = math.sqrt(b / side) - math.sqrt(a / side);
    if (rise > best) {
      best = rise;
      bestAt = s;
    }
  }
  // A rise that is a sliver of the level is no hit: keep the frame's time,
  // less its usual lag.
  if (bestAt < 0 || best < 0.4 * level) return t + _frameLag;
  return bestAt / rate;
}

/// The beats moved onto the bass if it hits between them: a track whose hats
/// out-shout its kick can have the beats found on the hats, a fraction of a
/// beat off.
List<int> _onBass(_Spectra s, List<int> beats) {
  if (beats.length < 8) return beats;
  double hit(int f) {
    var m = 0.0;
    for (var k = f - 2; k <= f + 2; k++) {
      if (k >= 0 && k < s.count) m = math.max(m, s.bassOnset[k]);
    }
    return m;
  }

  // The beats a fraction [by] of a beat later, with one more at either end:
  // the shifted beats begin and end half a beat from where these do.
  List<int> shifted(double by) {
    final gaps = [
      beats[1] - beats[0],
      for (var i = 0; i + 1 < beats.length; i++) beats[i + 1] - beats[i],
      beats.last - beats[beats.length - 2],
    ];
    final from = [beats.first - gaps.first, ...beats];
    return [
      for (var i = 0; i < from.length; i++)
        if ((from[i] + by * gaps[i]).round() >= 0 &&
            (from[i] + by * gaps[i]).round() < s.count)
          (from[i] + by * gaps[i]).round(),
    ];
  }

  double strength(List<int> fs) {
    var sum = 0.0;
    for (final f in fs) {
      sum += hit(f);
    }
    return sum / fs.length;
  }

  var best = beats;
  var top = strength(beats);
  final here = top;
  for (final by in const [0.5, 0.25, 0.75]) {
    final moved = shifted(by);
    final v = strength(moved);
    if (v > top) {
      top = v;
      best = moved;
    }
  }
  return top > 1.5 * here && top > 3 ? best : beats;
}

/// The beats that keep time and sit on something: from the first run of four
/// whose gaps are near the period and that each have an onset by them, to the
/// last such run. An intro or a tail that does not keep time, or where the
/// beats were laid out over silence, is left out.
List<double> _steady(
  List<double> beats,
  double period,
  Float64List onset,
  double fps,
) {
  if (beats.length < 5) return beats;
  final sorted = onset.toList()..sort();
  var strong = 0.0;
  final fifth = math.max(1, sorted.length ~/ 5);
  for (var i = sorted.length - fifth; i < sorted.length; i++) {
    strong += sorted[i];
  }
  strong /= fifth;
  bool heard(int i) {
    final f = (beats[i] * fps).round();
    var top = 0.0;
    for (
      var k = math.max(0, f - 3);
      k <= math.min(onset.length - 1, f + 3);
      k++
    ) {
      top = math.max(top, onset[k]);
    }
    return top >= 0.3 * strong;
  }

  // Every gap is about a period, with a hit at one end of it at least: a
  // slow track read at double speed has a hit on every other beat.
  bool kept(int i) {
    final gap = beats[i + 1] - beats[i];
    return (gap / period - 1).abs() < 0.15 && (heard(i) || heard(i + 1));
  }

  int? first, last;
  for (var i = 0; i + 4 < beats.length; i++) {
    if (kept(i) && kept(i + 1) && kept(i + 2) && kept(i + 3)) {
      first ??= i;
      last = i + 4;
    }
  }
  if (first == null || last == null) return const [];
  return beats.sublist(first, last + 1);
}

/// The tempo of [beats], from how long four beats take, the middle one of
/// them: steady to a hundredth of a beat a minute on a steady track.
double _bpmOf(List<double> beats) {
  final spans = <double>[];
  final k = math.min(4, beats.length - 1);
  for (var i = 0; i + k < beats.length; i++) {
    spans.add((beats[i + k] - beats[i]) / k);
  }
  spans.sort();
  return 60 / spans[spans.length ~/ 2];
}

/// How far to trust the tempo and the beats, 0 to 1: the strength of the
/// pulse, how many beats sit on a real onset, and how evenly they fall.
double _confidence({
  required Float64List onset,
  required List<double> beats,
  required double fps,
  required double pulse,
  required double period,
}) {
  // What a strong onset is: the mean of the loudest fifth of the frames.
  final sorted = onset.toList()..sort();
  var strong = 0.0;
  final fifth = math.max(1, sorted.length ~/ 5);
  for (var i = sorted.length - fifth; i < sorted.length; i++) {
    strong += sorted[i];
  }
  strong /= fifth;
  var lock = 0.0;
  for (final t in beats) {
    final f = (t * fps).round();
    var top = 0.0;
    for (
      var k = math.max(0, f - 3);
      k <= math.min(onset.length - 1, f + 3);
      k++
    ) {
      top = math.max(top, onset[k]);
    }
    lock += strong <= 0 ? 0 : math.min(1.0, top / (0.5 * strong));
  }
  lock /= beats.length;

  final devs = <double>[];
  for (var i = 0; i + 1 < beats.length; i++) {
    devs.add(((beats[i + 1] - beats[i]) / period - 1).abs());
  }
  devs.sort();
  final steady = 1 - (devs[devs.length ~/ 2] / 0.06).clamp(0.0, 1.0);
  return (0.4 * pulse + 0.3 * lock + 0.3 * steady).clamp(0.0, 1.0);
}

// ── The bars ────────────────────────────────────────────────────────────────

/// Which beats start a bar: the indexes into the beats, how many beats a bar
/// has, and how sure the reading is.
class _Bars {
  final List<int> starts;
  final int perBar;
  final double confidence;

  _Bars(this.starts, this.perBar, this.confidence);
}

_Bars _bars(_Spectra s, List<double> beats, double fps) {
  List<int> every(int per, int phase) => [
    for (var i = phase; i < beats.length; i += per) i,
  ];
  if (beats.length < 12) return _Bars(every(4, 0), 4, 0);

  final period = (beats.last - beats.first) / (beats.length - 1);
  final frames = [for (final t in beats) (t * fps).round()];
  int clampFrame(int f) => f.clamp(0, s.count - 1);

  // Per beat: the bass just after it, the rise in the onsets round it, the
  // loudness over the beat, and how far the harmony moved from the beat
  // before.
  final bass = <double>[], flux = <double>[], loud = <double>[];
  final shape = <Float64List>[];
  for (var i = 0; i < beats.length; i++) {
    final f = frames[i];
    final next = i + 1 < beats.length
        ? frames[i + 1]
        : f + (period * fps).round();
    var b = 0.0, l = 0.0, o = 0.0;
    var nb = 0, nl = 0;
    for (var k = f; k <= math.min(f + 3, next); k++) {
      b += s.bass[clampFrame(k)];
      nb++;
    }
    for (var k = f; k < math.max(f + 1, next); k++) {
      l += s.loud[clampFrame(k)];
      nl++;
    }
    for (var k = f - 2; k <= f + 2; k++) {
      o += s.onset[clampFrame(k)];
    }
    bass.add(b / nb);
    loud.add(l / nl);
    flux.add(o);
    final c = Float64List(12);
    for (var k = f; k < math.max(f + 1, next); k++) {
      for (var p = 0; p < 12; p++) {
        c[p] += s.chroma[clampFrame(k) * 12 + p];
      }
    }
    shape.add(c);
  }
  final novelty = <double>[0];
  for (var i = 1; i < beats.length; i++) {
    var dot = 0.0, na = 0.0, nb = 0.0;
    for (var p = 0; p < 12; p++) {
      dot += shape[i][p] * shape[i - 1][p];
      na += shape[i][p] * shape[i][p];
      nb += shape[i - 1][p] * shape[i - 1][p];
    }
    novelty.add(na <= 0 || nb <= 0 ? 0 : 1 - dot / math.sqrt(na * nb));
  }

  // Against the beats round them, in units of the spread: what stands out
  // from its neighbours, not what is loud in a loud part.
  List<double> stands(List<double> v) {
    final out = <double>[];
    for (var i = 0; i < v.length; i++) {
      var sum = 0.0;
      var n = 0;
      for (var k = math.max(0, i - 6); k < math.min(v.length, i + 6); k++) {
        sum += v[k];
        n++;
      }
      out.add(v[i] - sum / n);
    }
    var sq = 0.0;
    for (final d in out) {
      sq += d * d;
    }
    final spread = math.sqrt(sq / out.length);
    return spread < 1e-9 ? out : [for (final d in out) d / spread];
  }

  final a = stands(bass),
      b = stands(flux),
      c = stands(loud),
      d = stands(novelty);
  final accent = [
    for (var i = 0; i < beats.length; i++) a[i] + b[i] + c[i] + d[i],
  ];

  ({int phase, double confidence}) read(int per) {
    final means = List<double>.filled(per, 0);
    final counts = List<int>.filled(per, 0);
    for (var i = 0; i < accent.length; i++) {
      means[i % per] += accent[i];
      counts[i % per]++;
    }
    var phase = 0;
    for (var p = 0; p < per; p++) {
      means[p] /= counts[p];
      if (means[p] > means[phase]) phase = p;
    }
    // How often, bar by bar, the accent falls on that beat.
    var wins = 0, bars = 0;
    for (var i = phase; i + per <= accent.length; i += per) {
      var top = i;
      for (var k = i; k < i + per; k++) {
        if (accent[k] > accent[top]) top = k;
      }
      bars++;
      if (top == i) wins++;
    }
    if (bars == 0) return (phase: phase, confidence: 0);
    // How far that beat stands over the next best, in standard errors: a
    // pattern that repeats every other beat (a snare on two and four) has
    // two equally good answers, and is not a bar start.
    var sq = 0.0;
    for (final v in accent) {
      sq += v * v;
    }
    final spread = math.sqrt(sq / accent.length);
    var second = phase == 0 ? 1 : 0;
    for (var p = 0; p < per; p++) {
      if (p != phase && means[p] > means[second]) second = p;
    }
    final z = spread < 1e-9
        ? 0.0
        : (means[phase] - means[second]) /
              (spread * math.sqrt(1 / counts[phase] + 1 / counts[second]));
    final share = wins / bars;
    final steady = ((share - 1 / per) / (1 - 1 / per)).clamp(0.0, 1.0);
    final apart = ((z - 1.5) / 3).clamp(0.0, 1.0);
    return (phase: phase, confidence: math.min(steady, apart));
  }

  final four = read(4), three = read(3);
  // Four unless three is clearly better: most music is in four.
  final useThree = three.confidence > four.confidence + 0.2;
  final per = useThree ? 3 : 4;
  final pick = useThree ? three : four;
  return _Bars(every(per, pick.phase), per, pick.confidence);
}
