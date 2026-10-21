// Voice-over for a film (step 5): each `voice` line said by its voice
// (Kokoro unless the line names another), or its recorded `take`, then
// listened to by whisper.cpp so each word has its time, for captions and
// for the music to duck under.
//
// It reuses the narration pipeline (lib/cli/voice/): the same providers,
// the same line cache (a line is voiced again only when its words or its
// voice change), the same listening and the same matching of what was
// heard to what was written.
//
// Lines are kept in `app_reels/voice/film/<film>/lines/` in the app's
// folder: `<key>.wav` (mono, 16-bit, 24 kHz, trimmed) and `<key>.json` (what
// it is, and the words heard). A render reads them from there, so once a
// line is voiced every render hears the same samples.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../../cli/project.dart' show CliError, Project;
import '../../cli/voice/home.dart';
import '../../cli/voice/lines.dart';
import '../../cli/voice/providers.dart';
import '../../cli/voice/take.dart';
import '../../cli/voice/voice.dart' show VoiceOptions, speechProvider;
import '../../cli/voice/wav.dart';
import '../../cli/voice/whisper.dart';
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
  });

  /// The sound, as an absolute path.
  final String file;

  /// How long it runs.
  final double seconds;

  /// Its words, in order.
  final List<TakeWord> words;

  /// Who said it.
  final String source;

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
    final words = _readWords(
      '${voiceDir(root, film)}/${_fileKey(file)}.words.json',
    );
    if (words == null) return null;
    return VoiceTake(
      file: file,
      seconds: _seconds(file),
      words: words,
      source: 'file:${file.split('/').last}',
    );
  }
  final dir = voiceDir(root, film);
  final key = _key(text, _provider(root, voice));
  final wav = File('$dir/$key.wav');
  if (!wav.existsSync()) return null;
  final words = _readWords('$dir/$key.words.json');
  if (words == null) return null;
  return VoiceTake(
    file: wav.path,
    seconds: Pcm.parse(wav.readAsBytesSync()).seconds,
    words: words,
    source: voice,
  );
}

/// Voices one line: [text] said by [voice] (`<provider>:<voice>`), or the
/// recording [take] (a path from [root]) when given, then listened to so
/// each word has its time. A line already voiced, or a recording already
/// listened to, is read from [voiceDir] and nothing runs.
///
/// Throws a [CliError] saying what to set up when the provider or
/// whisper.cpp cannot run.
Future<VoiceTake> voiceTake(
  String root,
  String film, {
  required String text,
  required String voice,
  String? take,
  required String ffmpeg,
  void Function(String message)? log,
}) async {
  final kept = cachedTake(root, film, text: text, voice: voice, take: take);
  if (kept != null) return kept;
  final dir = voiceDir(root, film);
  Directory(dir).createSync(recursive: true);
  final words = lineWords(text);

  if (take != null) {
    final file = _abs(root, take);
    if (!File(file).existsSync()) {
      throw CliError('No recording at $take (looked for $file).');
    }
    log?.call('Listening to $take…');
    final heard = await Whisper.locate(BlaqHome.of(), ffmpeg).listen(file);
    final seconds = _seconds(file);
    final aligned = _align(text, heard, seconds);
    _writeWords('$dir/${_fileKey(file)}.words.json', aligned);
    return VoiceTake(
      file: file,
      seconds: seconds,
      words: aligned,
      source: 'file:${file.split('/').last}',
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
  if (line.words != null) {
    heard = line.words!;
  } else {
    log?.call('Listening to “$text”…');
    heard = await Whisper.locate(BlaqHome.of(), ffmpeg).listen(wav);
  }
  final aligned = _align(text, heard, line.pcm.seconds);
  _writeWords('$dir/$key.words.json', aligned);
  return VoiceTake(
    file: wav,
    seconds: line.pcm.seconds,
    words: aligned,
    source: provider.source,
  );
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

List<TakeWord>? _readWords(String path) {
  final f = File(path);
  if (!f.existsSync()) return null;
  try {
    final j = jsonDecode(f.readAsStringSync()) as Map<String, Object?>;
    return [
      for (final w in j['words']! as List<Object?>)
        TakeWord.fromJson((w! as Map).cast<String, Object?>()),
    ];
  } on Object {
    return null;
  }
}

void _writeWords(String path, List<TakeWord> words) =>
    File(path).writeAsStringSync(
      '${const JsonEncoder.withIndent(' ').convert({
        'words': [for (final w in words) w.toJson()],
      })}\n',
    );
