import 'dart:math' as math;

import 'loudness.dart';
import 'time.dart';

export 'loudness.dart';
export 'sfx.dart';

/// A sound at a moment: a name from [Sfx] (`tap`, `whoosh`, …) or a path to
/// a file.
class Cue {
  /// When it plays.
  final Duration at;

  /// What plays.
  final String sound;

  /// Its level, in dB from its own.
  final double gain;

  /// A cue.
  const Cue(this.at, this.sound, {this.gain = 0});

  /// The same sound at [at].
  Cue copyAt(Duration at) => Cue(at, sound, gain: gain);
}

/// A music bed under the whole reel. `Music(Music.pad)` is a soft
/// synthesized pad the length of the reel: a placeholder until real music is
/// chosen.
class Music {
  /// The built-in placeholder pad.
  static const pad = 'pad';

  /// The file.
  final String path;

  /// Its level, in dB.
  final double gain;

  /// Fade in at the start.
  final Duration fadeIn;

  /// Fade out at the end.
  final Duration fadeOut;

  /// How far into the file the reel starts.
  final Duration offset;

  /// Music.
  const Music(
    this.path, {
    this.gain = -6,
    this.fadeIn = const Duration(milliseconds: 600),
    this.fadeOut = const Duration(seconds: 2),
    this.offset = Duration.zero,
  });

  /// This music starting [offset] into the file.
  Music withOffset(Duration offset) => Music(
    path,
    gain: gain,
    fadeIn: fadeIn,
    fadeOut: fadeOut,
    offset: offset,
  );
}

/// One line of voice-over, as a recorded file, from [at]. [text] is what it
/// says, for captions.
class VoiceLine {
  /// When it starts.
  final Duration at;

  /// The recording.
  final String path;

  /// What it says.
  final String text;

  /// Its level, in dB.
  final double gain;

  /// A line.
  const VoiceLine(this.at, this.path, this.text, {this.gain = 0});
}

/// Music, voice-over and cues. Under voice-over the music ducks.
class Soundtrack {
  /// The bed.
  final Music? music;

  /// Voice-over lines.
  final List<VoiceLine> voice;

  /// Whether the reel's cues play.
  final bool cues;

  /// Level of every cue, in dB.
  final double cueGain;

  /// Whether music ducks under voice-over.
  final bool duck;

  /// When someone is speaking, on the video's clock. When set, the music
  /// ducks under exactly these stretches (keyframed from the word times,
  /// starting a little before each and releasing after it) instead of by a
  /// compressor reacting to the voice. Empty: the compressor, as before.
  final List<({Duration start, Duration end})> speech;

  /// How far the music drops under [speech], in dB. 14 keeps speech about
  /// 10 LU above the bed or more, without the music vanishing.
  final double duckDepth;

  /// How long before each stretch of [speech] the music starts to drop, so
  /// it is already down when the first word lands.
  final Duration duckLead;

  /// How long after each stretch of [speech] the music takes to come back.
  /// Slow enough not to pump between sentences.
  final Duration duckRelease;

  /// The master level the finished mix is normalized to, in LUFS: use
  /// [socialLoudness] (-14) for platforms that play at about that. Null
  /// leaves it to the render (`--loudness`, `loudness:` in reel.yaml), then
  /// [standardLoudness] (-16).
  final double? loudness;

  /// A soundtrack. The default plays the reel's cues and nothing else.
  const Soundtrack({
    this.music,
    this.voice = const [],
    this.cues = true,
    this.cueGain = -6,
    this.duck = true,
    this.speech = const [],
    this.duckDepth = 14,
    this.duckLead = const Duration(milliseconds: 200),
    this.duckRelease = const Duration(milliseconds: 600),
    this.loudness,
  });

  /// No sound at all.
  static const silent = Soundtrack(cues: false);

  /// This soundtrack with some of its settings changed. [loudness] can be
  /// set but not cleared.
  Soundtrack copyWith({
    Music? music,
    List<VoiceLine>? voice,
    bool? cues,
    double? cueGain,
    bool? duck,
    List<({Duration start, Duration end})>? speech,
    double? duckDepth,
    Duration? duckLead,
    Duration? duckRelease,
    double? loudness,
  }) => Soundtrack(
    music: music ?? this.music,
    voice: voice ?? this.voice,
    cues: cues ?? this.cues,
    cueGain: cueGain ?? this.cueGain,
    duck: duck ?? this.duck,
    speech: speech ?? this.speech,
    duckDepth: duckDepth ?? this.duckDepth,
    duckLead: duckLead ?? this.duckLead,
    duckRelease: duckRelease ?? this.duckRelease,
    loudness: loudness ?? this.loudness,
  );
}

/// One stretch of the reel in which the music is held down, in seconds on
/// the video's clock: it falls from [downAt] to [lowAt], stays down until
/// [lowUntil], and comes back by [upAt]. Made by [duckStretches].
class DuckStretch {
  /// When the music starts to fall.
  final double downAt;

  /// When it is all the way down.
  final double lowAt;

  /// When it starts to come back.
  final double lowUntil;

  /// When it is back at full level.
  final double upAt;

  /// A stretch.
  const DuckStretch(this.downAt, this.lowAt, this.lowUntil, this.upAt);

  @override
  bool operator ==(Object other) =>
      other is DuckStretch &&
      other.downAt == downAt &&
      other.lowAt == lowAt &&
      other.lowUntil == lowUntil &&
      other.upAt == upAt;

  @override
  int get hashCode => Object.hash(downAt, lowAt, lowUntil, upAt);

  @override
  String toString() => 'DuckStretch($downAt, $lowAt, $lowUntil, $upAt)';
}

/// The stretches the music is held down for, from the times someone is
/// speaking. Pure.
///
/// Each stretch of [speech] is padded: the music starts to fall [lead]
/// before it (but never before the reel starts) and is back [release] after
/// it. Stretches whose padding overlaps, or that would leave the music at
/// full level for less than [minRise] between them, become one, held down
/// throughout: a bed that swells for a blink between two sentences pumps.
/// Stretches that end before the reel starts or begin after [length] are
/// left out, and the rest are cut to it.
List<DuckStretch> duckStretches(
  List<({Duration start, Duration end})> speech, {
  required Duration length,
  Duration lead = const Duration(milliseconds: 200),
  Duration release = const Duration(milliseconds: 600),
  Duration minRise = const Duration(milliseconds: 250),
}) {
  final total = secondsOf(length);
  final spans = <(double, double)>[];
  for (final s in speech) {
    final start = math.max(0.0, secondsOf(s.start));
    final end = math.min(total, secondsOf(s.end));
    if (end > start) spans.add((start, end));
  }
  spans.sort((a, b) => a.$1.compareTo(b.$1));

  final leadS = secondsOf(lead), releaseS = secondsOf(release);
  final bridge = leadS + releaseS + secondsOf(minRise);
  final out = <DuckStretch>[];
  (double, double)? group;
  void flush() {
    final g = group;
    if (g == null) return;
    out.add(
      DuckStretch(math.max(0.0, g.$1 - leadS), g.$1, g.$2, g.$2 + releaseS),
    );
  }

  for (final span in spans) {
    final g = group;
    if (g != null && span.$1 - g.$2 < bridge) {
      group = (g.$1, math.max(g.$2, span.$2));
    } else {
      flush();
      group = span;
    }
  }
  flush();
  return out;
}

/// The FFmpeg `volume` expression (to use with `eval=frame`) that holds the
/// music [depth] dB down through each of [stretches]: the fall and the
/// return are straight lines in dB, which sound even.
///
/// The stretches do not overlap, so each contributes a trapezoid between 0
/// and 1 and the sum is the amount ducked at time `t`; the gain is
/// `10^(-depth * ducked / 20)`.
String duckVolumeExpression(List<DuckStretch> stretches, double depth) {
  String n(double v) => v.toStringAsFixed(3);
  // A fall or return of no time at all would divide by zero; a thousandth
  // of a second is a step the ear cannot tell from one.
  double ramp(double a, double b) => math.max(0.001, b - a);
  final terms = [
    for (final d in stretches)
      'clip(min((t-${n(d.lowAt)})/${n(ramp(d.downAt, d.lowAt))}+1,'
          '(${n(d.lowUntil)}-t)/${n(ramp(d.lowUntil, d.upAt))}+1),0,1)',
  ];
  return 'pow(10,-${depth / 20}*(${terms.join('+')}))';
}

/// How loud a mix is, as measured by a first pass: with it the second pass
/// brings the mix to its target by one steady gain and a limiter.
///
/// That lands within about half a LU of the target and keeps the ducking as
/// it was made. FFmpeg's one-pass `loudnorm`, which it replaces, was a LU
/// or more off either way, and let peaks through above -1 dBTP.
class LoudnessStats {
  /// The loudest the mix may peak, in dB: -1 dBFS, the ceiling the social
  /// platforms ask for.
  static const ceiling = -1.0;

  /// How far over [ceiling] the gain may push the mix's peaks for the
  /// limiter to take back, in dB. A narration's peaks stand well over its
  /// average, so some limiting is how it gets loud enough; more than this
  /// would be heard, so a mix that would need more stays a little under its
  /// target.
  static const maxLimiting = 6.0;

  /// The mix's integrated loudness, in LUFS.
  final double integrated;

  /// Its true peak, in dB.
  final double truePeak;

  /// Stats.
  const LoudnessStats({required this.integrated, required this.truePeak});

  /// Reads the summary the `ebur128` filter prints (run by [measureArgs])
  /// out of [ffmpegOutput] (what FFmpeg wrote to stderr). Null when there is
  /// none, or the mix is silent or too quiet to measure, where there is
  /// nothing to bring to a level.
  static LoudnessStats? parse(String ffmpegOutput) {
    final at = ffmpegOutput.lastIndexOf('Summary:');
    if (at < 0) return null;
    final summary = ffmpegOutput.substring(at);
    double? field(String label, String unit) {
      final m = RegExp('$label:\\s+(-?[\\d.]+) $unit').firstMatch(summary);
      return m == null ? null : double.tryParse(m[1]!);
    }

    final i = field('I', 'LUFS'), peak = field('Peak', 'dBFS');
    // Below the absolute gate there is nothing to measure.
    if (i == null || peak == null || i <= -69) return null;
    return LoudnessStats(integrated: i, truePeak: peak);
  }

  /// The gain, in dB, that brings this mix to [target] LUFS: all of the way
  /// if the limiter need not take back more than [maxLimiting] of it.
  double gainTo(double target) =>
      math.min(target - integrated, ceiling - truePeak + maxLimiting);
}

/// The inputs, the filters and the label of the mix, before the master.
typedef _Mix = ({List<String> inputs, List<String> filters, String mix});

/// Builds the FFmpeg arguments that lay a [Soundtrack] and [cues] under a
/// silent video, writing [out]. Pure: it runs nothing.
///
/// With [Soundtrack.speech] the music is held down under exactly those
/// stretches ([duckStretches]); with voice-over but no `speech`, a
/// compressor listening to the voice does it. The mix is brought to
/// [Soundtrack.loudness], or [standardLoudness] when that is unset: given
/// [measured] (from a run of [measureArgs]) by one steady gain and a limiter
/// at -1 dB, or, without it, by FFmpeg's one-pass `loudnorm`.
///
/// [resolve] turns a cue's sound into a file. Returns null when there is
/// nothing to hear.
List<String>? mixArgs({
  required String video,
  required String out,
  required Duration length,
  required Soundtrack soundtrack,
  required List<Cue> cues,
  required String Function(String sound) resolve,
  LoudnessStats? measured,
}) {
  final built = _mixGraph(video, length, soundtrack, cues, resolve);
  if (built == null) return null;
  final seconds = secondsOf(length).toStringAsFixed(3);
  return [
    '-y',
    '-loglevel',
    'error',
    ...built.inputs,
    '-filter_complex',
    [
      ...built.filters,
      '${built.mix},${_master(soundtrack, measured)},'
          // Padded to the video's length, not for ever: an endless stream
          // after a `loudnorm` sometimes never lets FFmpeg finish.
          'apad=whole_dur=$seconds,atrim=0:$seconds[audio]',
    ].join(';'),
    '-map',
    '0:v',
    '-map',
    '[audio]',
    '-c:v',
    'copy',
    '-c:a',
    'aac',
    '-b:a',
    '192k',
    '-ar',
    '48000',
    '-movflags',
    '+faststart',
    out,
  ];
}

/// The arguments for the first of two passes: the same mix as [mixArgs],
/// run through to nowhere, with the `ebur128` filter listening. Hand its
/// output (stderr) to [LoudnessStats.parse], and the stats to [mixArgs].
/// Null when there is nothing to hear.
List<String>? measureArgs({
  required String video,
  required Duration length,
  required Soundtrack soundtrack,
  required List<Cue> cues,
  required String Function(String sound) resolve,
}) {
  final built = _mixGraph(video, length, soundtrack, cues, resolve);
  if (built == null) return null;
  return [
    '-y',
    '-hide_banner',
    '-nostats',
    '-loglevel',
    'info',
    ...built.inputs,
    '-filter_complex',
    [
      ...built.filters,
      '${built.mix},ebur128=peak=true:framelog=quiet[audio]',
    ].join(';'),
    '-map',
    '[audio]',
    '-f',
    'null',
    '-',
  ];
}

/// The master: the gain and limiter that bring a measured mix to its level,
/// or, unmeasured, FFmpeg's one-pass `loudnorm` and a limiter, as before.
/// Social platforms play at about -14 LUFS; -16 (the default) leaves them
/// headroom and still sounds full on a phone.
String _master(Soundtrack soundtrack, LoudnessStats? measured) {
  final lufs = soundtrack.loudness ?? standardLoudness;
  if (measured == null) {
    return 'loudnorm=I=$lufs:TP=-1.5:LRA=11,alimiter=limit=0.9';
  }
  // `level=disabled`: the limiter only limits, and does not raise the mix
  // back up to its ceiling.
  final limit = math.pow(10, LoudnessStats.ceiling / 20).toStringAsFixed(3);
  return 'volume=${measured.gainTo(lufs).toStringAsFixed(2)}dB,'
      'alimiter=limit=$limit:level=disabled';
}

_Mix? _mixGraph(
  String video,
  Duration length,
  Soundtrack soundtrack,
  List<Cue> cues,
  String Function(String sound) resolve,
) {
  final played = soundtrack.cues ? cues : const <Cue>[];
  if (soundtrack.music == null && soundtrack.voice.isEmpty && played.isEmpty) {
    return null;
  }
  final inputs = <String>['-i', video];
  final filters = <String>[];
  final finals = <String>[];
  var n = 1;
  String ms(Duration d) => '${d.inMilliseconds}';

  final music = soundtrack.music;
  // Music held down exactly under the words, rather than by a compressor
  // that only hears the voice once it is loud.
  final stretches = music != null && soundtrack.duck && soundtrack.duckDepth > 0
      ? duckStretches(
          soundtrack.speech,
          length: length,
          lead: soundtrack.duckLead,
          release: soundtrack.duckRelease,
        )
      : const <DuckStretch>[];
  if (music != null) {
    inputs.addAll(['-i', music.path]);
    final duckFilter = stretches.isEmpty
        ? ''
        : ',${_keyframedDuck(stretches, soundtrack.duckDepth)}';
    final fadeOutAt = secondsOf(length - music.fadeOut).toStringAsFixed(3);
    filters.add(
      '[$n:a]atrim=start=${secondsOf(music.offset)},asetpts=PTS-STARTPTS,'
      'afade=t=in:d=${secondsOf(music.fadeIn)},'
      'afade=t=out:st=$fadeOutAt:d=${secondsOf(music.fadeOut)},'
      'volume=${music.gain}dB$duckFilter[music]',
    );
    n++;
  }

  if (soundtrack.voice.isNotEmpty) {
    final labels = <String>[];
    for (final line in soundtrack.voice) {
      inputs.addAll(['-i', line.path]);
      filters.add(
        '[$n:a]adelay=${ms(line.at)}|${ms(line.at)},'
        'volume=${line.gain}dB[v$n]',
      );
      labels.add('[v$n]');
      n++;
    }
    filters.add(
      '${labels.join()}amix=inputs=${labels.length}:normalize=0[voice]',
    );
    if (music != null && soundtrack.duck && soundtrack.speech.isEmpty) {
      filters
        ..add('[voice]asplit=2[voiceA][voiceB]')
        ..add(
          '[music][voiceA]sidechaincompress=threshold=0.03:ratio=6:'
          'attack=15:release=350[ducked]',
        );
      finals.addAll(['[ducked]', '[voiceB]']);
    } else {
      if (music != null) finals.add('[music]');
      finals.add('[voice]');
    }
  } else if (music != null) {
    finals.add('[music]');
  }

  if (played.isNotEmpty) {
    final labels = <String>[];
    for (final cue in played) {
      inputs.addAll(['-i', resolve(cue.sound)]);
      final gain = cue.gain + soundtrack.cueGain;
      filters.add(
        '[$n:a]adelay=${ms(cue.at)}|${ms(cue.at)},volume=${gain}dB[c$n]',
      );
      labels.add('[c$n]');
      n++;
    }
    filters.add(
      '${labels.join()}amix=inputs=${labels.length}:normalize=0[cues]',
    );
    finals.add('[cues]');
  }

  final mix = finals.length == 1
      ? '${finals.single}anull'
      : '${finals.join()}amix=inputs=${finals.length}:normalize=0';
  return (inputs: inputs, filters: filters, mix: mix);
}

/// The filters that hold the music down through [stretches]: in small
/// frames, so a fall of a fifth of a second is smooth rather than a few
/// steps, and a `volume` whose gain is worked out per frame. (FFmpeg works
/// it out once before there is a frame, with no time; `isnan` keeps that
/// from being a warning.)
String _keyframedDuck(List<DuckStretch> stretches, double depth) =>
    'aresample=48000,asetnsamples=n=480:p=0,'
    "volume='if(isnan(t),1,${duckVolumeExpression(stretches, depth)})'"
    ':eval=frame';
