/// The beats of a piece of music: where each one falls, which of them start
/// a bar, how fast they come and how sure the analysis is. Pure Dart, so the
/// command line, the studio and the engine read the same grid.
library;

import 'dart:math' as math;

/// The version the analysis writes into [BeatGrid.toJson]. A cached grid of
/// another version is made again, so a better analysis replaces old results.
const beatAnalysisVersion = 1;

/// A tempo reading below this is too unsure to lean on.
const confidentTempo = 0.5;

/// A bar reading below this is a guess: the music shows no steady accent.
const confidentBars = 0.35;

/// The beats of one track, in seconds from the start of the file.
class BeatGrid {
  /// The tempo in beats a minute, 0 when no beat was found.
  final double bpm;

  /// How sure the tempo and the beats are, 0 to 1: how steady the pulse is
  /// and how well the beats sit on real onsets.
  final double confidence;

  /// Beats in a bar, 4 or 3.
  final int beatsPerBar;

  /// How sure the bars are, 0 to 1: how often the same beat of the bar is
  /// the accented one. Low when the music has no steady accent.
  final double barConfidence;

  /// How long the track is, in seconds.
  final double length;

  /// Every beat, in seconds, in order.
  final List<double> beats;

  /// The beats that start a bar, in seconds: a subset of [beats].
  final List<double> downbeats;

  /// Other tempos that could be right (half and double), in beats a minute.
  final List<double> alternatives;

  /// What the analysis wants said: why it is unsure, what it left out.
  final List<String> notes;

  /// The track's file name, when read from a file.
  final String? file;

  /// A hash of the track's bytes, to tell a changed file from the same one.
  final String? hash;

  /// A grid.
  const BeatGrid({
    required this.bpm,
    required this.confidence,
    required this.beats,
    required this.downbeats,
    this.beatsPerBar = 4,
    this.barConfidence = 0,
    this.length = 0,
    this.alternatives = const [],
    this.notes = const [],
    this.file,
    this.hash,
  });

  /// A grid with no beats: the track is silent, too short or has no pulse.
  const BeatGrid.none({
    this.length = 0,
    this.notes = const [],
    this.file,
    this.hash,
  }) : bpm = 0,
       confidence = 0,
       beatsPerBar = 4,
       barConfidence = 0,
       beats = const [],
       downbeats = const [],
       alternatives = const [];

  /// Reads a grid written by [toJson]. Throws a [FormatException] for
  /// anything else, or for another [beatAnalysisVersion].
  factory BeatGrid.fromJson(Map<String, Object?> json) {
    if (json['version'] != beatAnalysisVersion) {
      throw const FormatException('A beat grid of another version');
    }
    List<double> times(Object? v) => [
      for (final x in (v as List?) ?? const []) (x! as num).toDouble(),
    ];
    return BeatGrid(
      bpm: (json['bpm']! as num).toDouble(),
      confidence: (json['confidence']! as num).toDouble(),
      beatsPerBar: (json['beatsPerBar'] as num?)?.toInt() ?? 4,
      barConfidence: (json['barConfidence'] as num?)?.toDouble() ?? 0,
      length: (json['length'] as num?)?.toDouble() ?? 0,
      beats: times(json['beats']),
      downbeats: times(json['downbeats']),
      alternatives: times(json['alternatives']),
      notes: [for (final n in (json['notes'] as List?) ?? const []) '$n'],
      file: json['file'] as String?,
      hash: json['hash'] as String?,
    );
  }

  /// The grid as the JSON the cache and the studio use.
  Map<String, Object?> toJson() => {
    'version': beatAnalysisVersion,
    'file': ?file,
    'hash': ?hash,
    'length': _r(length),
    'bpm': _r(bpm, 100),
    'confidence': _r(confidence, 100),
    'beatsPerBar': beatsPerBar,
    'barConfidence': _r(barConfidence, 100),
    'alternatives': [for (final a in alternatives) _r(a, 100)],
    'notes': notes,
    'beats': [for (final b in beats) _r(b)],
    'downbeats': [for (final b in downbeats) _r(b)],
  };

  /// This grid for a track read from [file] whose bytes hash to [hash].
  BeatGrid forFile(String file, String hash) => BeatGrid(
    bpm: bpm,
    confidence: confidence,
    beats: beats,
    downbeats: downbeats,
    beatsPerBar: beatsPerBar,
    barConfidence: barConfidence,
    length: length,
    alternatives: alternatives,
    notes: notes,
    file: file,
    hash: hash,
  );

  /// Whether any beat was found.
  bool get hasBeats => beats.isNotEmpty;

  /// Whether the tempo and the beats can be leaned on.
  bool get isConfident => hasBeats && confidence >= confidentTempo;

  /// Whether the bars can be leaned on: bar starts need a steady accent.
  bool get barsTrusted =>
      downbeats.isNotEmpty && barConfidence >= confidentBars;

  /// The beat nearest [t], or null with no beats.
  double? nearestBeat(double t) => _nearest(beats, t);

  /// The start of the bar nearest [t], or null with no bars.
  double? nearestBar(double t) => _nearest(downbeats, t);

  /// The beat (or, with [bars], the bar start) nearest [t] among those from
  /// [lo] to [hi], or null when there is none in that stretch.
  double? nearestWithin(double t, double lo, double hi, {bool bars = false}) {
    final times = bars ? downbeats : beats;
    double? best;
    for (var i = _lowerBound(times, lo - 1e-9); i < times.length; i++) {
      final b = times[i];
      if (b > hi + 1e-9) break;
      if (best == null || (b - t).abs() < (best - t).abs()) best = b;
    }
    return best;
  }

  /// The index in [beats] of the beat nearest [t], or -1 with none.
  int beatIndex(double t) {
    final b = _nearest(beats, t);
    return b == null ? -1 : beats.indexOf(b);
  }

  /// The first bar start at or after [t], or null when the track has none
  /// later.
  double? barAtOrAfter(double t) {
    final i = _lowerBound(downbeats, t - 1e-6);
    return i < downbeats.length ? downbeats[i] : null;
  }

  /// This grid on the clock of a reel whose music starts [offset] seconds
  /// into the file: every time earlier by [offset], those before the reel
  /// starts left out.
  BeatGrid shifted(double offset) {
    if (offset == 0) return this;
    List<double> move(List<double> ts) => [
      for (final t in ts)
        if (t - offset >= -1e-6) t - offset,
    ];
    return BeatGrid(
      bpm: bpm,
      confidence: confidence,
      beats: move(beats),
      downbeats: move(downbeats),
      beatsPerBar: beatsPerBar,
      barConfidence: barConfidence,
      length: math.max(0, length - offset),
      alternatives: alternatives,
      notes: notes,
      file: file,
      hash: hash,
    );
  }

  static double _r(double x, [double scale = 1000]) =>
      (x * scale).roundToDouble() / scale;

  /// The value in [sorted] nearest [t]; the earlier of two equally near.
  static double? _nearest(List<double> sorted, double t) {
    if (sorted.isEmpty) return null;
    final i = _lowerBound(sorted, t);
    if (i == 0) return sorted.first;
    if (i == sorted.length) return sorted.last;
    final before = sorted[i - 1], after = sorted[i];
    return t - before <= after - t ? before : after;
  }

  static int _lowerBound(List<double> sorted, double t) {
    var lo = 0, hi = sorted.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (sorted[mid] < t) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }
}
