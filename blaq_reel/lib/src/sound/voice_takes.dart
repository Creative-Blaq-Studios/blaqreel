// Voice-over for a film (step 5): each `voice` line said by its voice
// (Kokoro unless the line names another), or its recorded `take`, with the
// time of each word, for captions and for the music to duck under. Kokoro
// (and ElevenLabs) report the times as they speak; any other voice, and a
// recording, is listened to by whisper.cpp. Without whisper.cpp those lines
// still play, their times estimated from the sound.
//
// It reuses the narration pipeline (lib/cli/voice/): the same providers,
// the same line cache (a line is voiced again only when its words or its
// voice change), the same listening and the same matching of what was
// heard to what was written.
//
// Lines are kept in `app_reels/voice/film/<film>/lines/` in the app's
// folder: `<key>.wav` (mono, 16-bit, 24 kHz, trimmed), `<key>.json` (what
// it is) and `<key>.words.json` (its words' times, and what timed them). A
// render reads them from there, so once a line is voiced every render hears
// the same samples.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../../cli/project.dart' show CliError, Project;
import '../../cli/voice/ffmpeg.dart';
import '../../cli/voice/home.dart';
import '../../cli/voice/lines.dart';
import '../../cli/voice/providers.dart';
import '../../cli/voice/take.dart';
import '../../cli/voice/voice.dart' show VoiceOptions, speechProvider;
import '../../cli/voice/wav.dart';
import '../../cli/voice/whisper.dart';
import '../../cli/voice/word_times.dart';
import '../narration/model.dart';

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

/// Where a film's voiced lines are kept, under [root] (the app's folder).
String voiceDir(String root, String film) =>
    '$root/app_reels/voice/film/${_safe(film)}/lines';

String _safe(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '-');

/// The words of [text] as the script says them (brackets dropped).
List<String> lineWords(String text) =>
    NarratedLine(screen: '', say: text).words;

/// The provider and voice of a line's `by` (`kokoro:af_heart`, `say:Tessa`,
/// `openai`): a provider alone keeps its own default voice.
({String provider, String? voice}) splitVoice(String by) {
  final at = by.indexOf(':');
  return at < 0
      ? (provider: by, voice: null)
      : (provider: by.substring(0, at), voice: by.substring(at + 1));
}

/// The take of a line already voiced, or null when it has not been:
/// nothing is voiced or listened to. For the editor, which shows a line's
/// length and captions once they exist.
VoiceTake? cachedTake(
  String root,
  String film, {
  required String text,
  required String voice,
  String? take,
}) {
  if (take != null) {
    final file = _abs(root, take);
    if (!File(file).existsSync()) return null;
    final kept = _readWords(
      '${voiceDir(root, film)}/${_fileKey(file)}.words.json',
    );
    if (kept == null) return null;
    return VoiceTake(
      file: file,
      seconds: _seconds(file),
      words: kept.words,
      source: 'file:${file.split('/').last}',
      timedBy: kept.timedBy,
    );
  }
  final dir = voiceDir(root, film);
  final key = _key(text, _provider(root, voice));
  final wav = File('$dir/$key.wav');
  if (!wav.existsSync()) return null;
  final kept = _readWords('$dir/$key.words.json');
  if (kept == null) return null;
  return VoiceTake(
    file: wav.path,
    seconds: Pcm.parse(wav.readAsBytesSync()).seconds,
    words: kept.words,
    source: voice,
    timedBy: kept.timedBy,
  );
}

/// Voices one line: [text] said by [voice] (`<provider>:<voice>`), or the
/// recording [take] (a path from [root]) when given, with each word's time:
/// as Kokoro (or ElevenLabs) reports it, else listened to by whisper.cpp.
/// A line already voiced, or a recording already listened to, is read from
/// [voiceDir] and nothing runs.
///
/// Without whisper.cpp, a line that needs listening is still played: its
/// word times are estimated from the sound ([VoiceTake.estimated]), [log]
/// hears why, and the next voicing tries again. [env] is where whisper.cpp
/// is looked for (the process's own by default). Throws a [CliError] saying
/// what to set up when the provider cannot run.
Future<VoiceTake> voiceTake(
  String root,
  String film, {
  required String text,
  required String voice,
  String? take,
  required String ffmpeg,
  void Function(String message)? log,
  Map<String, String>? env,
}) async {
  final kept = cachedTake(root, film, text: text, voice: voice, take: take);
  // An estimate is kept for the editor, and made again here in case the
  // line can be timed now.
  if (kept != null && !kept.estimated) return kept;
  final dir = voiceDir(root, film);
  Directory(dir).createSync(recursive: true);
  final words = lineWords(text);

  if (take != null) {
    final file = _abs(root, take);
    if (!File(file).existsSync()) {
      throw CliError('No recording at $take (looked for $file).');
    }
    final seconds = _seconds(file);
    final listened = await _listen(file, ffmpeg, take, log, env);
    final heard = listened ?? await _estimate(file, ffmpeg, words);
    final aligned = _align(text, heard, seconds);
    final timedBy = listened == null ? 'estimate' : 'listened';
    _writeWords('$dir/${_fileKey(file)}.words.json', aligned, timedBy);
    return VoiceTake(
      file: file,
      seconds: seconds,
      words: aligned,
      source: 'file:${file.split('/').last}',
      timedBy: timedBy,
    );
  }

  final provider = _provider(root, voice)..check();
  if (provider.notice != null) log?.call(provider.notice!);
  final lines = await voiceLines(
    provider: provider,
    texts: [words.join(' ')],
    cache: LineCache(dir),
    say: (m) => log?.call(m),
  );
  final line = lines.single;
  // The line cache's own file: a line voiced once is never voiced again
  // until its words or its voice change.
  final key = _key(text, provider);
  final wav = '$dir/$key.wav';
  final List<HeardWord> heard;
  final String timedBy;
  if (line.words != null) {
    heard = line.words!;
    timedBy = line.estimated == null ? 'voice' : 'estimate';
  } else {
    final listened = await _listen(wav, ffmpeg, '“$text”', log, env);
    heard = listened ?? estimateWordTimes(words, line.pcm);
    timedBy = listened == null ? 'estimate' : 'listened';
  }
  final aligned = _align(text, heard, line.pcm.seconds);
  _writeWords('$dir/$key.words.json', aligned, timedBy);
  return VoiceTake(
    file: wav,
    seconds: line.pcm.seconds,
    words: aligned,
    source: provider.source,
    timedBy: timedBy,
  );
}

/// The words whisper.cpp hears in [file], or null (and a word to [log] on
/// why) when it is not installed.
Future<List<HeardWord>?> _listen(
  String file,
  String ffmpeg,
  String what,
  void Function(String message)? log,
  Map<String, String>? env,
) async {
  final home = BlaqHome.of(env);
  final gone = Whisper.missing(home, env: env);
  if (gone.isNotEmpty) {
    log?.call(
      '! $what: its word times are estimated from the sound, because timing '
      'it needs ${gone.join(' and ')}. The line still plays; its captions '
      'may be a little off.',
    );
    return null;
  }
  log?.call('Listening to $what…');
  return Whisper.locate(home, ffmpeg).listen(file);
}

/// [words] estimated over [file]'s sound (any sound FFmpeg reads).
Future<List<HeardWord>> _estimate(
  String file,
  String ffmpeg,
  List<String> words,
) async {
  final bytes = File(file).readAsBytesSync();
  try {
    return estimateWordTimes(words, Pcm.parse(bytes));
  } on FormatException {
    final work = Directory.systemTemp.createTempSync('blaq_reel_estimate');
    try {
      final wav = '${work.path}/in.wav';
      await convertToWav(ffmpeg, file, wav, rate: 16000);
      return estimateWordTimes(words, Pcm.parse(File(wav).readAsBytesSync()));
    } finally {
      work.deleteSync(recursive: true);
    }
  }
}

/// [text]'s words timed from what was [heard], over a line [seconds] long.
List<TakeWord> _align(String text, List<HeardWord> heard, double seconds) {
  final t = alignToHeard(
    NarrationScript([NarratedLine(screen: '', say: text)]),
    heard,
    source: 'line',
    length: seconds,
  );
  return [for (final w in t.words) TakeWord(w.w, w.s, w.e)];
}

/// The provider a line's `by` names, with its default voice filled in.
/// Making one runs nothing.
SpeechProvider _provider(String root, String voice) {
  final by = splitVoice(voice);
  return speechProvider(
    VoiceOptions(provider: by.provider, voice: by.voice),
    Project(Directory(root)),
  );
}

/// The line cache's key for [text] said by [provider] (voice.dart's).
String _key(String text, SpeechProvider provider) => lineKey(
  text: lineWords(text).join(' '),
  provider: provider.id,
  voice: provider.cacheVoice,
  speed: provider.speed,
);

/// A recording's key: what is in it, so a new recording is listened to
/// again.
String _fileKey(String file) =>
    'take-${sha1.convert(File(file).readAsBytesSync()).toString().substring(0, 16)}';

String _abs(String root, String path) =>
    path.startsWith('/') ? path : '$root/$path';

double _seconds(String file) {
  final bytes = File(file).readAsBytesSync();
  try {
    return Pcm.parse(bytes).seconds;
  } on FormatException {
    // Not a 16-bit WAV: how long FFmpeg says it is, from its header.
    final r = Process.runSync('ffprobe', [
      '-v',
      'error',
      '-show_entries',
      'format=duration',
      '-of',
      'csv=p=0',
      file,
    ]);
    return double.tryParse('${r.stdout}'.trim()) ?? 0;
  }
}

({List<TakeWord> words, String timedBy})? _readWords(String path) {
  final f = File(path);
  if (!f.existsSync()) return null;
  try {
    final j = jsonDecode(f.readAsStringSync()) as Map<String, Object?>;
    return (
      words: [
        for (final w in j['words']! as List<Object?>)
          TakeWord.fromJson((w! as Map).cast<String, Object?>()),
      ],
      // Files from before `timedBy` were all listened to.
      timedBy: '${j['timedBy'] ?? 'listened'}',
    );
  } on Object {
    return null;
  }
}

void _writeWords(String path, List<TakeWord> words, String timedBy) =>
    File(path).writeAsStringSync(
      '${const JsonEncoder.withIndent(' ').convert({
        'timedBy': timedBy,
        'words': [for (final w in words) w.toJson()],
      })}\n',
    );
