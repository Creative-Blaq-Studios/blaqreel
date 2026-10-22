/// Who reads a script: the providers that turn one line of text into sound.
library;

import '../../src/narration/model.dart';

/// One line to voice: its [text], where the provider writes the sound, and
/// (for providers that report them) the words in it.
class SynthJob {
  /// What is said, without brackets.
  final String text;

  /// Where the provider writes the line: a mono 16-bit 24 kHz `.wav`, with
  /// whatever silence the engine leaves at either end.
  final String wav;

  /// When each word is spoken in [wav], in seconds from its first sample.
  /// Set by a provider that knows (Kokoro, ElevenLabs); left null otherwise,
  /// so the line is listened to.
  List<HeardWord>? words;

  /// Why [words] are only an estimate, spread over the sound, when the
  /// provider meant to time them and could not; null when they are its own.
  String? estimated;

  /// A job.
  SynthJob(this.text, this.wav);
}

/// Sample rate of every line a provider writes, and of a take made of them.
const lineRate = 24000;

/// A way of turning text into speech.
abstract class SpeechProvider {
  /// `kokoro`, `openai`, `azure`, `elevenlabs` or `say`.
  String get id;

  /// The voice, with the provider's default filled in.
  String get voice;

  /// How fast it reads (1 is the provider's own).
  double get speed;

  /// What distinguishes cached lines beyond [voice]: ElevenLabs' model, say.
  String get cacheVoice => voice;

  /// Whether the provider reports when each word is spoken, which spares the
  /// listening pass.
  bool get timesWords => false;

  /// What `timing.json` calls the source: `kokoro:af_heart`.
  String get source => '$id:$voice';

  /// Writes every job's sound, setting [SynthJob.words] where it can, and
  /// awaits [onDone] with each job as it is finished, so a failure part-way
  /// keeps the lines already made.
  Future<void> synthesize(
    List<SynthJob> jobs,
    Future<void> Function(SynthJob job) onDone,
  );

  /// A note to print before voicing (a licence, a cost), or null.
  String? get notice => null;

  /// Throws a [CliError] saying what to set up, before any work is done, when
  /// the provider cannot run.
  void check();
}
