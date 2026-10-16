/// Mono 16-bit sound in memory, and the arithmetic of a take: trimming a
/// line's silence, and joining lines with the gaps and holds between them.
/// Pure Dart, so none of it needs FFmpeg or a voice.
library;

import 'dart:math' as math;
import 'dart:typed_data';

/// Mono, 16-bit sound: what every line and every take is made of.
class Pcm {
  /// Samples a second.
  final int rate;

  /// The samples.
  final Int16List samples;

  /// Sound at [rate].
  const Pcm(this.rate, this.samples);

  /// [seconds] of silence at [rate].
  factory Pcm.silence(int rate, double seconds) =>
      Pcm(rate, Int16List((seconds * rate).round()));

  /// How long it runs.
  double get seconds => samples.length / rate;

  /// Samples sent with no header: 16-bit little-endian mono at [rate]. A last
  /// odd byte is half a sample and is dropped.
  factory Pcm.fromRaw(int rate, Uint8List bytes) {
    final n = bytes.length ~/ 2;
    final data = ByteData.sublistView(bytes);
    final out = Int16List(n);
    for (var i = 0; i < n; i++) {
      out[i] = data.getInt16(i * 2, Endian.little);
    }
    return Pcm(rate, out);
  }

  /// Reads a `.wav` file's bytes: PCM, 16 bits (stereo is averaged to mono).
  /// Anything else is for FFmpeg to convert first.
  factory Pcm.parse(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    if (bytes.length < 12 ||
        _tag(bytes, 0) != 'RIFF' ||
        _tag(bytes, 8) != 'WAVE') {
      throw const FormatException('Not a WAV file.');
    }
    int? rate, channels, bits, format;
    var at = 12;
    while (at + 8 <= bytes.length) {
      final id = _tag(bytes, at);
      final size = data.getUint32(at + 4, Endian.little);
      final body = at + 8;
      if (id == 'fmt ' && body + 16 <= bytes.length) {
        format = data.getUint16(body, Endian.little);
        channels = data.getUint16(body + 2, Endian.little);
        rate = data.getUint32(body + 4, Endian.little);
        bits = data.getUint16(body + 14, Endian.little);
        // WAVE_FORMAT_EXTENSIBLE carries the real format in its sub-format.
        if (format == 0xFFFE && size >= 26 && body + 26 <= bytes.length) {
          format = data.getUint16(body + 24, Endian.little);
        }
      } else if (id == 'data') {
        if (rate == null || channels == null || format != 1 || bits != 16) {
          throw FormatException(
            'Only 16-bit PCM WAV is read here (got format $format, '
            '$bits bits).',
          );
        }
        // A streamed file may claim more (or 0xFFFFFFFF) than it holds.
        final end = math.min(bytes.length, body + size);
        final frames = (end - body) ~/ (2 * channels);
        final out = Int16List(frames);
        for (var i = 0; i < frames; i++) {
          var sum = 0;
          for (var c = 0; c < channels; c++) {
            sum += data.getInt16(body + (i * channels + c) * 2, Endian.little);
          }
          out[i] = channels == 1 ? sum : (sum / channels).round();
        }
        return Pcm(rate, out);
      }
      at = body + size + (size.isOdd ? 1 : 0);
    }
    throw const FormatException('The WAV file has no sound in it.');
  }

  static String _tag(Uint8List b, int at) =>
      String.fromCharCodes(b.sublist(at, at + 4));

  /// This sound as a `.wav` file's bytes.
  Uint8List toWav() {
    final n = samples.length * 2;
    final out = ByteData(44 + n);
    void tag(int at, String s) {
      for (var i = 0; i < 4; i++) {
        out.setUint8(at + i, s.codeUnitAt(i));
      }
    }

    tag(0, 'RIFF');
    out.setUint32(4, 36 + n, Endian.little);
    tag(8, 'WAVE');
    tag(12, 'fmt ');
    out.setUint32(16, 16, Endian.little);
    out.setUint16(20, 1, Endian.little);
    out.setUint16(22, 1, Endian.little);
    out.setUint32(24, rate, Endian.little);
    out.setUint32(28, rate * 2, Endian.little);
    out.setUint16(32, 2, Endian.little);
    out.setUint16(34, 16, Endian.little);
    tag(36, 'data');
    out.setUint32(40, n, Endian.little);
    for (var i = 0; i < samples.length; i++) {
      out.setInt16(44 + i * 2, samples[i], Endian.little);
    }
    return out.buffer.asUint8List();
  }

  /// This sound without the silence at either end: everything before the first
  /// and after the last sample louder than [threshold] (a fraction of full
  /// scale) goes, leaving [head] seconds before it and [tail] after, so the
  /// holds in a script mean what they say. [removed] says how many samples
  /// came off the front, to move word times by. A sound that never reaches
  /// the threshold is returned whole.
  ({Pcm pcm, int removed}) trimmed({
    double threshold = 0.01,
    double head = 0.01,
    double tail = 0.1,
  }) {
    final limit = (threshold * 32768).round();
    var first = -1, last = -1;
    for (var i = 0; i < samples.length; i++) {
      if (samples[i].abs() > limit) {
        if (first < 0) first = i;
        last = i;
      }
    }
    if (first < 0) return (pcm: this, removed: 0);
    final from = math.max(0, first - (head * rate).round());
    final to = math.min(samples.length, last + 1 + (tail * rate).round());
    return (
      pcm: Pcm(rate, Int16List.sublistView(samples, from, to)),
      removed: from,
    );
  }

  /// This sound scaled so its loudest sample reaches [peak] (a fraction of
  /// full scale). Silence stays silent.
  Pcm normalised({double peak = 0.89}) {
    var top = 0;
    for (final s in samples) {
      top = math.max(top, s.abs());
    }
    if (top == 0) return this;
    final k = peak * 32767 / top;
    final out = Int16List(samples.length);
    for (var i = 0; i < out.length; i++) {
      out[i] = (samples[i] * k).round().clamp(-32768, 32767);
    }
    return Pcm(rate, out);
  }
}

/// Where each line of a take begins, and how long the take is.
class TakePlan {
  /// The sample each line starts at.
  final List<int> starts;

  /// The take's length in samples, the last line's gap and hold included.
  final int total;

  /// The sample rate the numbers are in.
  final int rate;

  /// A plan.
  const TakePlan(this.starts, this.total, this.rate);

  /// When [line] starts, in seconds.
  double startOf(int line) => starts[line] / rate;

  /// The take's length in seconds.
  double get seconds => total / rate;
}

/// Seconds of silence before the first line of a take.
const takeLead = 0.35;

/// Seconds of silence after each line, before its hold.
const takeGap = 0.18;

/// Lays lines of [lengths] samples end to end at [rate]: [lead] seconds of
/// silence first, then each line followed by [gap] plus its entry in [holds]
/// seconds.
TakePlan planTake(
  List<int> lengths,
  List<double> holds,
  int rate, {
  double lead = takeLead,
  double gap = takeGap,
}) {
  assert(lengths.length == holds.length);
  var at = (lead * rate).round();
  final starts = <int>[];
  for (var i = 0; i < lengths.length; i++) {
    starts.add(at);
    at += lengths[i] + ((gap + holds[i]) * rate).round();
  }
  return TakePlan(starts, at, rate);
}

/// [lines] joined as [planTake] lays them out, with [holds] after each.
Pcm joinTake(
  List<Pcm> lines,
  List<double> holds, {
  double lead = takeLead,
  double gap = takeGap,
}) {
  final rate = lines.first.rate;
  if (lines.any((l) => l.rate != rate)) {
    throw StateError('Every line of a take must have the same sample rate.');
  }
  final plan = planTake(
    [for (final l in lines) l.samples.length],
    holds,
    rate,
    lead: lead,
    gap: gap,
  );
  final out = Int16List(plan.total);
  for (var i = 0; i < lines.length; i++) {
    out.setRange(
      plan.starts[i],
      plan.starts[i] + lines[i].samples.length,
      lines[i].samples,
    );
  }
  return Pcm(rate, out);
}
