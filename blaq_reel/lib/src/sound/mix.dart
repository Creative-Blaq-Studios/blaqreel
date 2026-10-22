// The soundtrack of a film, as FFmpeg mixes it (step 5): music, cues and
// voice-over laid on the film's clock to the sample, music ducked under
// the voice, the whole brought to its loudness, written as 16-bit PCM and
// then laid under the frames.
//
// Everything here builds arguments and runs nothing, so it is tested
// without FFmpeg. It reuses audio.dart's ducking and loudness. What a
// film's script asks for becomes a MixPlan in plan.dart; the render runs it
// in render_sound.dart.
//
// Every time is a whole sample at [MixPlan.rate] (48 kHz). A film of 900
// frames at 30 fps is exactly 1,440,000 samples, a frame exactly 1,600,
// so a cue on a frame starts on that frame's first sample. Every filter
// used is deterministic: the same files give the same samples on every
// launch (`blaq_reel repeat` hashes the decoded PCM to hold it to that).
import 'dart:math' as math;

import '../audio.dart' show DuckStretch, LoudnessStats, duckVolumeExpression;

/// A stretch of music on the film's clock: [file] played from [trimIn]
/// samples into it, placed at [start] for [length] samples, faded in over
/// [fadeIn] and out over [fadeOut] samples, at [gain] dB, and held down
/// under the voice-over when [duck] is on.
class MixMusic {
  /// A stretch of music.
  const MixMusic({
    required this.file,
    required this.start,
    required this.length,
    this.trimIn = 0,
    this.gain = -6,
    this.fadeIn = 0,
    this.fadeOut = 0,
    this.duck = true,
  });

  /// The audio file, as FFmpeg is to open it.
  final String file;

  /// Where it starts on the film's clock, in samples.
  final int start;

  /// How long it plays, in samples (already cut to the file and the film).
  final int length;

  /// How far into the file it starts, in samples.
  final int trimIn;

  /// Its level, in dB.
  final double gain;

  /// How long it fades in and out, in samples.
  final int fadeIn, fadeOut;

  /// Whether it dips under the voice-over.
  final bool duck;
}

/// A sound at a moment: [file] from its first sample, starting at [at]
/// samples on the film's clock, at [gain] dB.
class MixCue {
  /// A cue.
  const MixCue({required this.file, required this.at, this.gain = 0});

  /// The audio file.
  final String file;

  /// Where it starts, in samples.
  final int at;

  /// Its level, in dB.
  final double gain;
}

/// A line of voice-over: [file] from [at] samples, at [gain] dB, and the
/// stretches of it that are speech ([speech], in samples on the film's
/// clock), which the music ducks under.
class MixVoice {
  /// A line.
  const MixVoice({
    required this.file,
    required this.at,
    required this.length,
    this.gain = 0,
    this.speech = const [],
  });

  /// The take.
  final String file;

  /// Where it starts, in samples.
  final int at;

  /// How long it is, in samples.
  final int length;

  /// Its level, in dB.
  final double gain;

  /// When it is speaking, as (start, end) samples on the film's clock; the
  /// whole line when empty.
  final List<(int, int)> speech;
}

/// Everything heard in a film, placed: what [mixArgs] turns into one
/// stereo track [length] samples long.
class MixPlan {
  /// A plan.
  const MixPlan({
    required this.length,
    this.rate = 48000,
    this.music = const [],
    this.cues = const [],
    this.voice = const [],
    this.cueGain = -4,
    this.duckDepth = 12,
    this.duckLead = 0.2,
    this.duckRelease = 0.5,
    this.loudness = -16,
  });

  /// The film's length, in samples.
  final int length;

  /// Samples a second.
  final int rate;

  /// The music.
  final List<MixMusic> music;

  /// The cues.
  final List<MixCue> cues;

  /// The voice-over.
  final List<MixVoice> voice;

  /// The level every cue is moved by, in dB: cues sit under the voice.
  final double cueGain;

  /// How far ducked music drops under speech, in dB.
  final double duckDepth;

  /// How long before speech the music starts to drop, and how long after
  /// it the music takes to come back, in seconds.
  final double duckLead, duckRelease;

  /// The master level, in LUFS.
  final double loudness;

  /// Whether there is anything to hear.
  bool get isEmpty => music.isEmpty && cues.isEmpty && voice.isEmpty;

  /// The film seconds of sample [n].
  double seconds(int n) => n / rate;

  /// The stretches the ducked music is held down for: each line's speech,
  /// padded by [duckLead] and [duckRelease], close ones joined.
  List<DuckStretch> get duckStretches {
    final spans = <(double, double)>[
      for (final v in voice)
        for (final (a, b)
            in v.speech.isEmpty ? [(v.at, v.at + v.length)] : v.speech)
          (seconds(a), seconds(b)),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    final total = seconds(length);
    // Two stretches closer than the music needs to come up and go down
    // again are one: a bed that swells for a blink between words pumps.
    final bridge = duckLead + duckRelease + 0.25;
    final out = <DuckStretch>[];
    (double, double)? group;
    void flush() {
      final g = group;
      if (g == null) return;
      out.add(
        DuckStretch(
          math.max(0, g.$1 - duckLead),
          g.$1,
          g.$2,
          math.min(total, g.$2 + duckRelease),
        ),
      );
    }

    for (final s in spans) {
      final g = group;
      if (g != null && s.$1 - g.$2 < bridge) {
        group = (g.$1, math.max(g.$2, s.$2));
      } else {
        flush();
        group = s;
      }
    }
    flush();
    return out;
  }
}

/// The inputs and the filter graph of [plan]'s mix, ending in `[mix]`.
({List<String> inputs, String graph}) mixGraph(MixPlan plan) {
  if (plan.isEmpty) {
    return (
      inputs: const <String>[],
      graph:
          'anullsrc=r=${plan.rate}:cl=stereo,'
          'atrim=end_sample=${plan.length}[mix]',
    );
  }
  // Each file is opened once, made 48 kHz stereo float, and split to as
  // many uses as it has: forty key clicks are one input, not forty.
  final files = <String>[];
  final uses = <String, int>{};
  void use(String f) {
    if (!uses.containsKey(f)) files.add(f);
    uses[f] = (uses[f] ?? 0) + 1;
  }

  for (final m in plan.music) {
    use(m.file);
  }
  for (final v in plan.voice) {
    use(v.file);
  }
  for (final c in plan.cues) {
    use(c.file);
  }

  final chains = <String>[];
  final taken = <String, int>{};
  for (var k = 0; k < files.length; k++) {
    final n = uses[files[k]]!;
    final head =
        '[$k:a]aresample=${plan.rate},'
        'aformat=sample_fmts=flt:channel_layouts=stereo';
    chains.add(
      n == 1
          ? '$head[f${k}_0]'
          : '$head,asplit=$n${[for (var i = 0; i < n; i++) '[f${k}_$i]'].join()}',
    );
  }
  String next(String file) {
    final k = files.indexOf(file);
    final i = taken[file] ?? 0;
    taken[file] = i + 1;
    return '[f${k}_$i]';
  }

  String db(double g) => '${_n(g)}dB';
  String delay(int at) => 'adelay=delays=${at}S:all=1';
  final stretches = plan.duckStretches;
  final out = <String>[];

  for (var j = 0; j < plan.music.length; j++) {
    final m = plan.music[j];
    final fadeIn = math.min(m.fadeIn, m.length);
    final fadeOut = math.min(m.fadeOut, m.length);
    final duck = m.duck && stretches.isNotEmpty && plan.duckDepth > 0;
    chains.add(
      '${next(m.file)}atrim=start_sample=${m.trimIn}:'
      'end_sample=${m.trimIn + m.length},asetpts=N/SR/TB,'
      // A file shorter than its stretch is padded with silence, so the
      // fade out still lands on the stretch's last sample.
      'apad=whole_len=${m.length},atrim=end_sample=${m.length},'
      '${fadeIn > 0 ? 'afade=t=in:ss=0:ns=$fadeIn,' : ''}'
      '${fadeOut > 0 ? 'afade=t=out:ss=${m.length - fadeOut}:ns=$fadeOut,' : ''}'
      'volume=${db(m.gain)},${delay(m.start)}'
      '${duck ? ',${_duck(stretches, plan.duckDepth)}' : ''}[m$j]',
    );
    out.add('[m$j]');
  }
  for (var j = 0; j < plan.voice.length; j++) {
    final v = plan.voice[j];
    chains.add(
      '${next(v.file)}atrim=end_sample=${v.length},'
      'volume=${db(v.gain)},${delay(v.at)}[v$j]',
    );
    out.add('[v$j]');
  }
  for (var j = 0; j < plan.cues.length; j++) {
    final c = plan.cues[j];
    chains.add(
      '${next(c.file)}volume=${db(c.gain + plan.cueGain)},${delay(c.at)}[c$j]',
    );
    out.add('[c$j]');
  }
  final sum = out.length == 1
      ? '${out.single}anull'
      : '${out.join()}amix=inputs=${out.length}:normalize=0:'
            'duration=longest:dropout_transition=0';
  chains.add(
    '$sum,apad=whole_len=${plan.length},atrim=end_sample=${plan.length}[mix]',
  );
  return (
    inputs: [
      for (final f in files) ...['-i', f],
    ],
    graph: chains.join(';'),
  );
}

/// The music held down through [stretches], by a gain worked out every
/// 240 samples (5 ms) from the film's clock: smooth to the ear, and the
/// same on every run.
String _duck(List<DuckStretch> stretches, double depth) =>
    'asetnsamples=n=240:p=0,'
    "volume='if(isnan(t),1,${duckVolumeExpression(stretches, depth)})'"
    ':eval=frame';

/// The arguments of the first pass: [plan]'s mix measured by `ebur128`.
/// Hand FFmpeg's stderr to [LoudnessStats.parse].
List<String> measureArgs(MixPlan plan) {
  final g = mixGraph(plan);
  return [
    '-y',
    '-hide_banner',
    '-nostats',
    '-loglevel',
    'info',
    ...g.inputs,
    '-filter_complex',
    '${g.graph};[mix]ebur128=peak=true:framelog=quiet[out]',
    '-map',
    '[out]',
    '-f',
    'null',
    '-',
  ];
}

/// The arguments of the second pass: [plan]'s mix, brought to its loudness
/// by one steady gain from [measured] (none when it is silent) and a
/// limiter at -1 dB that does not shift the sound in time, written to
/// [wav] as 16-bit stereo PCM, exactly [MixPlan.length] samples.
List<String> mixArgs(MixPlan plan, String wav, {LoudnessStats? measured}) {
  final g = mixGraph(plan);
  final limit = math.pow(10, LoudnessStats.ceiling / 20).toStringAsFixed(4);
  final master = measured == null
      ? 'anull'
      : 'volume=${_n(measured.gainTo(plan.loudness))}dB,'
            'alimiter=limit=$limit:level=disabled:latency=1,'
            'apad=whole_len=${plan.length},atrim=end_sample=${plan.length}';
  return [
    '-y',
    '-hide_banner',
    '-loglevel',
    'error',
    ...g.inputs,
    '-filter_complex',
    '${g.graph};[mix]$master[out]',
    '-map',
    '[out]',
    '-c:a',
    'pcm_s16le',
    '-ar',
    '${plan.rate}',
    '-ac',
    '2',
    '-bitexact',
    wav,
  ];
}

/// The arguments that lay [wav] under the frames of [video], writing [out]:
/// the frames copied as they are, the sound as AAC.
List<String> muxArgs(String video, String wav, String out) => [
  '-y',
  '-hide_banner',
  '-loglevel',
  'error',
  '-i',
  video,
  '-i',
  wav,
  '-map',
  '0:v',
  '-map',
  '1:a',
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
  '-bitexact',
  out,
];

/// The arguments that decode [file]'s sound to raw 16-bit stereo PCM on
/// stdout: what is hashed to show two renders sound the same.
List<String> decodeArgs(String file, {int rate = 48000}) => [
  '-hide_banner',
  '-loglevel',
  'error',
  '-i',
  file,
  '-map',
  '0:a:0',
  '-f',
  's16le',
  '-ac',
  '2',
  '-ar',
  '$rate',
  '-',
];

/// [v] for a filter: a few decimals, no `-0`.
String _n(double v) {
  final s = v.toStringAsFixed(3);
  final t = s.contains('.')
      ? s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')
      : s;
  return t == '-0' ? '0' : t;
}
