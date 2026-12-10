// A voiced line's words and their times: what captions and the sound
// plan read. Apart from voice_takes.dart, which voices the lines with the
// command line's providers, so that the page the browser lane draws
// (which shows captions but voices nothing) compiles without the command
// line's code, and a change there does not make its build stale.

/// One word of a line, in seconds from the line's first sample.
class TakeWord {
  /// A word.
  const TakeWord(this.word, this.start, this.end);

  /// The word as the script writes it.
  final String word;

  /// When it is said.
  final double start, end;

  /// As a file keeps it.
  Map<String, Object?> toJson() => {'w': word, 's': start, 'e': end};

  /// Reads [toJson]'s form.
  factory TakeWord.fromJson(Map<String, Object?> j) => TakeWord(
    '${j['w']}',
    (j['s']! as num).toDouble(),
    (j['e']! as num).toDouble(),
  );
}

/// A line of voice-over, voiced: the [file] to play, how long it runs,
/// and when each of its [words] is said. [source] says who said it
/// (`kokoro:af_heart`, `file:take.wav`).
class VoiceTake {
  /// A take.
  const VoiceTake({
    required this.file,
    required this.seconds,
    required this.words,
    required this.source,
    this.timedBy = 'listened',
  });

  /// The sound, as an absolute path.
  final String file;

  /// How long it runs.
  final double seconds;

  /// Its words, in order.
  final List<TakeWord> words;

  /// Who said it.
  final String source;

  /// What timed its [words]: `voice` (the voice reported them as it spoke:
  /// Kokoro, ElevenLabs), `listened` (whisper.cpp heard them) or `estimate`
  /// (spread over the sound, with no one to time them: captions close, not
  /// exact).
  final String timedBy;

  /// Whether [words] are only an estimate.
  bool get estimated => timedBy == 'estimate';

  /// Whether [source]'s voice may be published. macOS's own voices are
  /// licensed for personal use only: drafts.
  bool get publishable => !source.startsWith('say:');
}
