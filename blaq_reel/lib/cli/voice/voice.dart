/// Voicing and timing a narrated reel, for the command line and the studio.
///
/// The interface is agreed in `docs/narration.md`. Everything here runs
/// outside Flutter: it writes files under `app_reels/voice/<reel>/` that the
/// engine then reads (`take.wav`, `timing.json`), and a cache of the lines
/// already voiced in `lines/`.
///
/// How a reel is voiced:
///
/// 1. Each line is voiced alone by the provider, or taken from the cache when
///    its text, provider, voice and speed are unchanged.
/// 2. The silence the engine leaves at either end of a line is trimmed, so a
///    line's `hold` means what it says.
/// 3. The lines are joined into `take.wav`: [takeLead] seconds of silence,
///    then each line followed by [takeGap] plus its hold. Mono, 16-bit PCM at
///    24 kHz (what Kokoro makes natively), loudest sample at -1 dB.
/// 4. Each line's words are found: the provider reports them (Kokoro,
///    ElevenLabs), or whisper.cpp listens to the take; without whisper.cpp
///    they are estimated from each line's sound ([estimateWordTimes]). The
///    lines' words, moved to where the line sits in the take, are matched to
///    the script by `alignToHeard`, and `timing.json` is written.
library;

import 'dart:io';

import '../../src/narration/model.dart';
import '../project.dart';
import 'align.dart';
import 'azure.dart';
import 'elevenlabs.dart';
import 'ffmpeg.dart';
import 'home.dart';
import 'kokoro.dart';
import 'lines.dart';
import 'openai.dart';
import 'providers.dart';
import 'say.dart';
import 'setup.dart';
import 'take.dart';
import 'wav.dart';
import 'whisper.dart';
import 'word_times.dart';

export 'wav.dart' show takeGap, takeLead;

/// Who reads the script, and how.
class VoiceOptions {
  /// `kokoro` (free, local, publishable), `openai` (needs `OPENAI_API_KEY`),
  /// `azure` (needs `AZURE_SPEECH_KEY` and `AZURE_SPEECH_REGION`),
  /// `elevenlabs` (needs `ELEVENLABS_API_KEY`), `say` (macOS voices: drafts
  /// only, Apple's licence is personal and non-commercial) or `file` (a
  /// recording you bring).
  final String provider;

  /// The provider's voice: `af_heart` for Kokoro, `alloy` for OpenAI,
  /// `en-US-AvaMultilingualNeural` for Azure, a voice id for ElevenLabs,
  /// `Tessa` for `say`.
  final String? voice;

  /// How fast the provider reads, where it has a speed control (1 is its own).
  final double speed;

  /// For `file`: the recording, relative to the app's folder.
  final String? audio;

  /// How the voice should sound, in words ("warm, unhurried"). Only OpenAI's
  /// `gpt-` models read it.
  final String? tone;

  /// For OpenAI, the model: `gpt-4o-mini-tts` (default) or `tts-1-hd`.
  final String? model;

  /// Options.
  const VoiceOptions({
    this.provider = 'kokoro',
    this.voice,
    this.speed = 1,
    this.audio,
    this.tone,
    this.model,
  });

  /// The options a spec's `voice` map asks for.
  ///
  /// Kokoro reads at about 200 words a minute at speed 1, brisk for a
  /// walkthrough. So when a Kokoro spec gives a `pace` and no `speed`, the
  /// speed is the pace over that ([kokoroNaturalPace]): `"pace": 150` reads
  /// at 0.75, and the take comes out about as long as the estimate that the
  /// voice script's target times were made from.
  factory VoiceOptions.fromSpec(Map<String, Object?> voice) {
    final provider =
        '${voice['provider'] ?? (voice['audio'] != null ? 'file' : 'kokoro')}';
    final pace = (voice['pace'] as num?)?.toDouble();
    return VoiceOptions(
      provider: provider,
      voice: voice['voice'] as String?,
      speed:
          (voice['speed'] as num?)?.toDouble() ??
          (provider == 'kokoro' && pace != null && pace > 0
              ? (pace / kokoroNaturalPace).clamp(0.5, 1.5)
              : 1),
      audio: voice['audio'] as String?,
      tone: _text(voice['tone']),
      model: _text(voice['model']),
    );
  }

  static String? _text(Object? v) {
    final t = v is String ? v.trim() : '';
    return t.isEmpty ? null : t;
  }

  /// These options with the given values replaced.
  VoiceOptions copyWith({
    String? provider,
    String? voice,
    double? speed,
    String? audio,
    String? tone,
    String? model,
  }) => VoiceOptions(
    provider: provider ?? this.provider,
    voice: voice ?? this.voice,
    speed: speed ?? this.speed,
    audio: audio ?? this.audio,
    tone: tone ?? this.tone,
    model: model ?? this.model,
  );

  /// These options with the spec's `tone` filled in when none was given, and
  /// its `model` too when the provider is the spec's own. A caller that
  /// changes only the provider, voice or speed (the command line, the studio)
  /// keeps how the spec asks the voice to sound.
  VoiceOptions withStyleFrom(Map<String, Object?> voice) {
    final spec = VoiceOptions.fromSpec(voice);
    return copyWith(
      tone: tone == null ? spec.tone : null,
      model: model == null && provider == spec.provider ? spec.model : null,
    );
  }
}

/// What voicing a reel produced.
class VoiceResult {
  /// The take, relative to the app's folder: `app_reels/voice/<reel>/take.wav`.
  final String audio;

  /// When every word is spoken in it; also written to `timing.json`.
  final Timing timing;

  /// A result.
  const VoiceResult(this.audio, this.timing);
}

/// One line of `doctor`'s report.
class VoiceCheck {
  /// What was checked.
  final String name;

  /// Whether it is ready.
  final bool ok;

  /// What to do when it is not.
  final String? fix;

  /// A check.
  const VoiceCheck(this.name, this.ok, [this.fix]);
}

/// What the spec of [reel] asks for: its `voice` map as [VoiceOptions]. For a
/// caller (the command line, the studio) that wants to change one value and
/// keep the rest.
VoiceOptions specVoiceOptions(Project project, String reel) =>
    VoiceOptions.fromSpec(VoiceFiles(project, reel).readScript().voice);

/// The provider [options] ask for, with its defaults filled in. Throws a
/// [CliError] for one that does not exist.
SpeechProvider speechProvider(
  VoiceOptions options,
  Project project, {
  BlaqHome? home,
  Map<String, String>? env,
}) {
  switch (options.provider) {
    case 'kokoro':
      return KokoroProvider(
        home ?? BlaqHome.of(env),
        voice: options.voice ?? kokoroDefaultVoice,
        speed: options.speed,
      );
    case 'openai':
      return OpenAiProvider(
        voice: options.voice ?? openAiDefaultVoice,
        speed: options.speed,
        model: options.model,
        tone: options.tone,
        env: env,
      );
    case 'azure':
      return AzureProvider(
        voice: options.voice ?? azureDefaultVoice,
        speed: options.speed,
        env: env,
      );
    case 'elevenlabs':
      return ElevenLabsProvider(
        voice: options.voice ?? elevenLabsDefaultVoice,
        speed: options.speed,
        ffmpeg: project.ffmpeg,
        env: env,
      );
    case 'say':
      return SayProvider(
        voice: options.voice ?? sayDefaultVoice,
        speed: options.speed,
        ffmpeg: project.ffmpeg,
      );
    default:
      throw CliError(
        'Unknown voice provider "${options.provider}". Use kokoro (free, '
        'local), openai, azure, elevenlabs, say (macOS, drafts only) or file '
        '(a recording; `blaq_reel align`).',
      );
  }
}

/// The names to prompt whisper with: the app's, and the spec's
/// `voice.names`. Whisper hears "Khumio" as "Kumio" unless told.
List<String> reelNames(Project project, NarrationScript script) {
  final extra = script.voice['names'];
  return [
    spokenAppName(project.name),
    if (extra is List) ...extra.map((n) => '$n'),
  ];
}

/// Voices [reel]'s script with [options] (or the spec's own `voice`; options
/// that leave out a `tone` or, for the spec's own provider, a `model` take
/// them from the spec): each
/// line synthesised (or taken from the cache when its text, voice and speed
/// are unchanged), joined with the lines' holds into one take, then listened
/// to and aligned, writing `take.wav` and `timing.json`. With [line] (a
/// zero-based index into the spec's `lines`) set, that line is voiced again
/// even if it is cached, and the take rebuilt.
///
/// Throws a [CliError] saying what to do when the spec is missing or not
/// narrated, a tool is not set up, or the provider refuses.
Future<VoiceResult> voiceReel(
  Project project,
  String reel, {
  int? line,
  VoiceOptions? options,
  void Function(String message)? log,
}) async {
  void say(String m) => log?.call(m);
  final files = VoiceFiles(project, reel);
  final script = files.readScript();
  final opts =
      options?.withStyleFrom(script.voice) ??
      VoiceOptions.fromSpec(script.voice);
  if (opts.provider == 'file') {
    final timing = await alignReel(project, reel, audio: opts.audio, log: log);
    return VoiceResult(timing.audio!, timing);
  }
  final count = script.lines.length;
  if (line != null && (line < 0 || line >= count)) {
    throw CliError(
      'There is no line ${line + 1}: $reel has $count lines (1 to $count).',
    );
  }
  final provider = speechProvider(opts, project)..check();
  final whisper = provider.timesWords
      ? null
      : optionalListener(project.ffmpeg, files.language, say);
  if (provider.notice != null) say(provider.notice!);

  final parts = await voiceLines(
    provider: provider,
    texts: [for (final l in script.lines) l.words.join(' ')],
    cache: LineCache(files.lines),
    redo: line,
    say: say,
  );

  // The lines, joined, are the take.
  final holds = [for (final l in script.lines) l.hold];
  final plan = planTake(
    [for (final p in parts) p.pcm.samples.length],
    holds,
    lineRate,
  );
  final take = joinTake([for (final p in parts) p.pcm], holds).normalised();
  Directory(files.dir).createSync(recursive: true);
  File(files.take).writeAsBytesSync(take.toWav());

  // When each word is spoken: as the provider reports, or by listening.
  final List<HeardWord> heard;
  if (whisper == null) {
    heard = [
      for (var i = 0; i < parts.length; i++)
        ...shiftWords(
          parts[i].words ??
              estimateWordTimes(script.lines[i].words, parts[i].pcm),
          plan.startOf(i),
        ),
    ];
  } else {
    say('Listening to the take…');
    heard = await whisper.listen(files.take, names: reelNames(project, script));
  }
  final timing = alignByLines(
    script,
    heard,
    starts: [for (var i = 0; i < parts.length; i++) plan.startOf(i)],
    ends: [
      for (var i = 0; i < parts.length; i++)
        plan.startOf(i) + parts[i].pcm.seconds,
    ],
    source: provider.source,
    length: take.seconds,
    audio: files.relative(files.take),
  );
  files.writeTiming(timing);
  say(
    'Take: ${files.relative(files.take)}, ${take.seconds.toStringAsFixed(1)} s; '
    '${timing.matched} of ${timing.words.length} words matched.',
  );
  return VoiceResult(timing.audio!, timing);
}

/// whisper.cpp, ready to listen to [language], or null when it is not
/// installed: [say] then hears that the words will be estimated from the
/// sound, and what would time them. For a voice that does not time its own
/// words (OpenAI, Azure, `say`); a recording ([alignReel]) needs it.
Whisper? optionalListener(
  String ffmpeg,
  String language,
  void Function(String message) say,
) {
  final home = BlaqHome.of();
  final gone = Whisper.missing(home, language: language);
  if (gone.isEmpty) return Whisper.locate(home, ffmpeg, language: language);
  say(
    '! Word times will be estimated from the sound, because timing this '
    'voice needs ${gone.join(' and ')}. Kokoro times its own words; '
    'captions of an estimate may be a little off.',
  );
  return null;
}

/// Listens to [audio] (or the take already in `app_reels/voice/<reel>/`) and
/// aligns [reel]'s script to it, writing `timing.json`. For recordings made
/// anywhere: a person reading the voice script, a client's voice-over.
///
/// A recording from [audio] (or the spec's `voice.audio`) is converted to
/// `take.wav` (mono, 16-bit, 48 kHz) so everything downstream reads the same
/// kind of file; the original is left alone. With neither, the existing
/// take is listened to again (after editing the script, say).
Future<Timing> alignReel(
  Project project,
  String reel, {
  String? audio,
  void Function(String message)? log,
}) async {
  void say(String m) => log?.call(m);
  final files = VoiceFiles(project, reel);
  final script = files.readScript();
  final input = audio ?? script.voice['audio'] as String?;
  final String source;
  String? convertFrom;
  if (input != null) {
    final from = input.startsWith('/') ? input : '${project.root.path}/$input';
    if (!File(from).existsSync()) {
      throw CliError('No recording at $input (looked for $from).');
    }
    source = 'file:${from.split('/').last}';
    if (File(from).absolute.path != File(files.take).absolute.path) {
      convertFrom = from;
    }
  } else {
    if (!File(files.take).existsSync()) {
      throw CliError(
        'Nothing to align: give a recording with --audio <file>, or set '
        '"voice": {"audio": …} in ${files.relative(files.spec)}.',
      );
    }
    source = files.readTiming()?.source ?? 'file:take.wav';
  }
  final whisper = Whisper.locate(
    BlaqHome.of(),
    project.ffmpeg,
    language: files.language,
  );
  if (convertFrom != null) {
    say('Converting $input to ${files.relative(files.take)}…');
    Directory(files.dir).createSync(recursive: true);
    final part = '${files.take}.part.wav';
    await convertToWav(project.ffmpeg, convertFrom, part, rate: 48000);
    File(part).renameSync(files.take);
  }
  say('Listening to ${files.relative(files.take)}…');
  final heard = await whisper.listen(
    files.take,
    names: reelNames(project, script),
  );
  final length = Pcm.parse(File(files.take).readAsBytesSync()).seconds;
  final timing = alignToHeard(
    script,
    heard,
    source: source,
    length: length,
    audio: files.relative(files.take),
  );
  files.writeTiming(timing);
  say(
    '${timing.matched} of ${timing.words.length} words matched in '
    '${length.toStringAsFixed(1)} s.',
  );
  return timing;
}

/// Sets up the free local tools once per machine: a Python environment with
/// Kokoro and its model in `~/.blaqreel/kokoro`, and (when whisper.cpp is
/// installed, or [whisper] asks) whisper.cpp's English model in
/// `~/.blaqreel/models`, the multilingual one too with [multilingual].
/// whisper.cpp itself is optional and comes from Homebrew or a build. Safe
/// to run again: it does only what is missing. Returns the warnings about
/// optional parts still missing; throws a [CliError] when Kokoro cannot be
/// set up.
Future<List<String>> voiceSetup({
  void Function(String message)? log,
  bool? whisper,
  bool multilingual = false,
}) => runVoiceSetup(log: log, whisper: whisper, multilingual: multilingual);

/// What `doctor` reports about voicing and timing.
List<VoiceCheck> voiceDoctor() => checkVoiceTools();
