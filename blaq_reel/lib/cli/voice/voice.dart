/// Voicing and timing a narrated reel, for the command line and the studio.
///
/// The interface is agreed in `docs/narration.md`; the voice workstream fills
/// in the bodies. Everything here runs outside Flutter: it writes files under
/// `app_reels/voice/<reel>/` that the engine then reads.
library;

import '../../src/narration/model.dart';
import '../project.dart';

/// Who reads the script, and how.
class VoiceOptions {
  /// `kokoro` (free, local, publishable), `elevenlabs` (needs
  /// `ELEVENLABS_API_KEY`), `say` (macOS voices: drafts only, Apple's licence
  /// is personal and non-commercial) or `file` (a recording you bring).
  final String provider;

  /// The provider's voice: `af_heart` for Kokoro, a voice id for ElevenLabs,
  /// `Tessa` for `say`.
  final String? voice;

  /// How fast the provider reads, where it has a speed control (1 is its own).
  final double speed;

  /// For `file`: the recording, relative to the app's folder.
  final String? audio;

  /// Options.
  const VoiceOptions({
    this.provider = 'kokoro',
    this.voice,
    this.speed = 1,
    this.audio,
  });

  /// The options a spec's `voice` map asks for.
  factory VoiceOptions.fromSpec(Map<String, Object?> voice) => VoiceOptions(
    provider:
        '${voice['provider'] ?? (voice['audio'] != null ? 'file' : 'kokoro')}',
    voice: voice['voice'] as String?,
    speed: (voice['speed'] as num?)?.toDouble() ?? 1,
    audio: voice['audio'] as String?,
  );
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

/// Voices [reel]'s script with [options] (or the spec's own `voice`): each
/// line synthesised (or taken from the cache when its text, voice and speed
/// are unchanged), joined with the lines' holds into one take, then listened
/// to and aligned, writing `take.wav` and `timing.json`. With [line] set,
/// only that line is voiced again and the take rebuilt.
Future<VoiceResult> voiceReel(
  Project project,
  String reel, {
  int? line,
  VoiceOptions? options,
  void Function(String message)? log,
}) => throw UnimplementedError('voiceReel: the voice workstream fills this in');

/// Listens to [audio] (or the take already in `app_reels/voice/<reel>/`) and
/// aligns [reel]'s script to it, writing `timing.json`. For recordings made
/// anywhere: a person reading the voice script, a client's voice-over.
Future<Timing> alignReel(
  Project project,
  String reel, {
  String? audio,
  void Function(String message)? log,
}) => throw UnimplementedError('alignReel: the voice workstream fills this in');

/// Sets up the free local tools once per machine: a Python environment with
/// Kokoro and its model in `~/.blaqreel/kokoro`, and a whisper.cpp model in
/// `~/.blaqreel/models`. whisper.cpp itself comes from Homebrew.
Future<void> voiceSetup({void Function(String message)? log}) =>
    throw UnimplementedError('voiceSetup: the voice workstream fills this in');

/// What `doctor` reports about voicing and timing.
List<VoiceCheck> voiceDoctor() => const [];
