import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:blaq_reel/beats.dart';

/// Sample rate of the synthetic tracks: the analysis's own.
const synthRate = beatSampleRate;

/// A repeatable stream of noise between -1 and 1.
class Noise {
  int _s;

  /// Noise from [seed].
  Noise(this._s);

  /// The next sample.
  double next() {
    _s = (_s * 1103515245 + 12345) & 0x7fffffff;
    return _s / 0x7fffffff * 2 - 1;
  }
}

/// A track and where its beats and bars truly are.
class Synth {
  /// The mono samples.
  final Float32List samples;

  /// Every beat, in seconds.
  final List<double> beats;

  /// The bar starts, in seconds.
  final List<double> bars;

  /// A track.
  Synth(this.samples, this.beats, [this.bars = const []]);
}

Float32List silence(double seconds) =>
    Float32List((seconds * synthRate).round());

/// A short decaying 1 kHz burst at [t].
void addClick(Float32List out, double t, double amp) {
  final n0 = (t * synthRate).round();
  for (var i = 0; i < 0.02 * synthRate; i++) {
    if (n0 + i >= out.length) break;
    final s = i / synthRate;
    out[n0 + i] +=
        amp * math.sin(2 * math.pi * 1000 * s) * math.exp(-s / 0.002);
  }
}

/// A kick drum at [t]: a sine falling from 150 Hz to [base], dying away over
/// a fifth of a second.
void addKick(Float32List out, double t, double amp, {double base = 50}) {
  final n0 = (t * synthRate).round();
  var phase = 0.0;
  for (var i = 0; i < 0.45 * synthRate; i++) {
    if (n0 + i >= out.length) break;
    final s = i / synthRate;
    phase += 2 * math.pi * (base + 100 * math.exp(-s / 0.03)) / synthRate;
    out[n0 + i] += amp * math.sin(phase) * math.exp(-s / 0.12);
  }
}

/// A burst of high noise at [t]: a hi-hat when short, a snare when longer.
void addNoise(
  Float32List out,
  double t,
  double amp,
  double decay,
  Noise noise,
) {
  final n0 = (t * synthRate).round();
  var prev = 0.0;
  for (var i = 0; i < 6 * decay * synthRate; i++) {
    if (n0 + i >= out.length) break;
    final w = noise.next();
    final s = i / synthRate;
    out[n0 + i] += amp * (w - prev) * 0.5 * math.exp(-s / decay);
    prev = w;
  }
}

/// A click on every beat of [bpm], the first at [start].
Synth clickTrack(double bpm, double seconds, {double start = 0.3}) {
  final x = silence(seconds);
  final beats = <double>[];
  for (var t = start; t < seconds - 0.1; t += 60 / bpm) {
    addClick(x, t, 0.8);
    beats.add(t);
  }
  return Synth(x, beats);
}

/// A kick on every beat of [bpm]; with [accent] the first beat of every bar
/// of [perBar] louder and lower; with [hats] hi-hats between the beats; with
/// [snare] a snare on the second and fourth.
Synth kitTrack(
  double bpm,
  double seconds, {
  double start = 0.3,
  bool accent = false,
  bool hats = false,
  bool snare = false,
  int perBar = 4,
}) {
  final x = silence(seconds);
  final beats = <double>[], bars = <double>[];
  final noise = Noise(7);
  final period = 60 / bpm;
  var i = 0;
  for (var t = start; t < seconds - 0.1; t += period, i++) {
    final down = i % perBar == 0;
    if (down) bars.add(t);
    addKick(
      x,
      t,
      accent ? (down ? 0.9 : 0.55) : 0.8,
      base: accent && down ? 42 : 50,
    );
    if (snare && (i % 4 == 1 || i % 4 == 3)) addNoise(x, t, 0.5, 0.08, noise);
    if (hats) addNoise(x, t + period / 2, 0.25, 0.02, noise);
    beats.add(t);
  }
  return Synth(x, beats, bars);
}

/// A beat grid made by hand: a beat every 60 / [bpm] seconds from [first],
/// every fourth the start of a bar.
BeatGrid regularGrid(
  double bpm,
  double seconds, {
  double first = 0,
  double barConfidence = 0.9,
}) {
  final beats = <double>[], bars = <double>[];
  var i = 0;
  for (var t = first; t < seconds; t += 60 / bpm, i++) {
    beats.add(double.parse(t.toStringAsFixed(3)));
    if (i % 4 == 0) bars.add(beats.last);
  }
  return BeatGrid(
    bpm: bpm,
    confidence: 0.95,
    beats: beats,
    downbeats: bars,
    barConfidence: barConfidence,
    length: seconds,
  );
}

/// A 16-bit mono WAV of [x] at [synthRate].
Uint8List wavBytes(Float32List x) {
  final b = ByteData(44 + x.length * 2);
  void tag(int at, String s) {
    for (var i = 0; i < 4; i++) {
      b.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  b.setUint32(4, 36 + x.length * 2, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 1, Endian.little);
  b.setUint32(24, synthRate, Endian.little);
  b.setUint32(28, synthRate * 2, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  b.setUint32(40, x.length * 2, Endian.little);
  for (var i = 0; i < x.length; i++) {
    b.setInt16(
      44 + i * 2,
      (x[i].clamp(-1.0, 1.0) * 32767).round(),
      Endian.little,
    );
  }
  return b.buffer.asUint8List();
}

/// Whether FFmpeg is installed.
final hasFfmpeg = () {
  try {
    return Process.runSync('ffmpeg', ['-version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}();
