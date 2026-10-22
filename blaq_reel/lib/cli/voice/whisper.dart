/// Listening: whisper.cpp turns a recording into words with times, which
/// `alignToHeard` then matches to the script. It runs on this machine, from
/// the `whisper-cli` that `brew install whisper.cpp` provides (or one built
/// into `~/.blaqreel/bin`). Kokoro and ElevenLabs time their own words; this
/// is for recordings and the voices that do not.
library;

import 'dart:convert';
import 'dart:io';

import '../../src/narration/model.dart';
import '../project.dart';
import 'ffmpeg.dart';
import 'home.dart';
import 'numbers.dart';
import 'onsets.dart';
import 'wav.dart';

/// The text to prompt whisper with: the [names] a reel says, and nothing
/// else. Given the whole script, whisper takes it for text already said and
/// skips ahead; names alone steer its spelling of "Khumio" without that.
String whisperPrompt(List<String> names) {
  final seen = <String>{};
  final kept = [
    for (final n in names)
      if (n.trim().isNotEmpty && seen.add(n.trim().toLowerCase())) n.trim(),
  ];
  return kept.isEmpty ? '' : '${kept.join('. ')}.';
}

/// An app's package name (`khumio`, `my_app`) as it would be said: `Khumio`,
/// `My App`.
String spokenAppName(String packageName) => packageName
    .split(RegExp(r'[_\-\s]+'))
    .where((w) => w.isNotEmpty)
    .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
    .join(' ');

/// The model name `-dtw` wants for the model file at [modelPath]
/// (`…/ggml-base.en.bin` is `base.en`), or null for a model it has no preset
/// for.
String? dtwPreset(String modelPath) {
  final name = modelPath.split('/').last;
  final m = RegExp(r'^ggml-(.+?)(-q\d.*)?\.bin$').firstMatch(name);
  const known = {
    'tiny',
    'tiny.en',
    'base',
    'base.en',
    'small',
    'small.en',
    'medium',
    'medium.en',
    'large-v1',
    'large-v2',
    'large-v3',
    'large-v3-turbo',
  };
  final id = m?.group(1);
  return id != null && known.contains(id) ? id.replaceAll('-', '.') : null;
}

/// The arguments for `whisper-cli`: the [language] (whisper's code, `en`,
/// `fr`, `pt`), no console chatter, and the full
/// JSON (`-ojf`) written to `<outBase>.json`, with each token's time worked
/// out by dynamic time warping over the model's attention (`-dtw`, which
/// needs flash attention off). Those times are far steadier than the default
/// ones, which can be off by a third of a second.
List<String> whisperArgs({
  required String model,
  required String input,
  required String outBase,
  String prompt = '',
  String language = 'en',
}) {
  final dtw = dtwPreset(model);
  return [
    '-m',
    model,
    '-f',
    input,
    '-l',
    language.split('-').first,
    if (dtw != null) ...['-dtw', dtw, '-nfa'],
    '-ojf',
    '-of',
    outBase,
    '-np',
    if (prompt.isNotEmpty) ...['--prompt', prompt],
  ];
}

bool _isMarker(String w) => RegExp(r'^[\[(*].*[\])*]$').hasMatch(w);

/// The words in whisper.cpp's JSON output (`-ojf`, or `-oj`).
///
/// With tokens, a word starts at the DTW time (`t_dtw`, in hundredths of a
/// second) of its first token, or at that token's own time where there is no
/// DTW time, and runs to the start of the next word (the end of the segment
/// for the last). Without tokens each segment is taken as the words in its
/// text, its time shared by length. Sound markers such as `[BLANK_AUDIO]`
/// and `(music)`, and punctuation standing alone, are dropped.
List<HeardWord> parseWhisperJson(String json) {
  final doc = jsonDecode(json);
  final segments = doc is Map ? doc['transcription'] : null;
  if (segments is! List) {
    throw const FormatException('No "transcription" in whisper.cpp output.');
  }
  final out = <HeardWord>[];
  for (final seg in segments) {
    if (seg is! Map) continue;
    final offsets = seg['offsets'];
    if (offsets is! Map) continue;
    final segStart = (offsets['from']! as num) / 1000;
    final segEnd = (offsets['to']! as num) / 1000;
    final tokens = seg['tokens'];
    final words = tokens is List
        ? _wordsFromTokens(tokens, segEnd.toDouble())
        : _wordsFromText(
            '${seg['text'] ?? ''}',
            segStart.toDouble(),
            segEnd.toDouble(),
          );
    out.addAll(words);
  }
  return out;
}

List<HeardWord> _wordsFromText(String text, double s, double e) {
  final words = text.trim().split(RegExp(r'\s+'));
  final kept = [
    for (final w in words)
      if (normWord(w).isNotEmpty && !_isMarker(w)) w,
  ];
  if (kept.isEmpty) return const [];
  final total = kept.fold<int>(0, (n, w) => n + w.length + 1);
  var at = s;
  return [
    for (final w in kept)
      () {
        final d = (e - s) * (w.length + 1) / total;
        final h = HeardWord(w, at, at + d);
        at += d;
        return h;
      }(),
  ];
}

List<HeardWord> _wordsFromTokens(List<Object?> tokens, double segEnd) {
  final text = <StringBuffer>[];
  final starts = <double>[];
  for (final t in tokens) {
    if (t is! Map) continue;
    final piece = '${t['text'] ?? ''}';
    // [_BEG_], [_TT_168], [_EOT_]: whisper.cpp's own markers.
    if (piece.startsWith('[_')) continue;
    final dtw = (t['t_dtw'] as num?) ?? -1;
    final offsets = t['offsets'];
    final at = dtw >= 0
        ? dtw / 100
        : offsets is Map
        ? (offsets['from']! as num) / 1000
        : 0.0;
    if (piece.startsWith(' ') || text.isEmpty) {
      text.add(StringBuffer(piece.trim()));
      starts.add(at.toDouble());
    } else {
      text.last.write(piece);
    }
  }
  final out = <HeardWord>[];
  for (var i = 0; i < text.length; i++) {
    final w = text[i].toString();
    if (normWord(w).isEmpty || _isMarker(w)) continue;
    final end = i + 1 < starts.length ? starts[i + 1] : segEnd;
    out.add(HeardWord(w, starts[i], end < starts[i] ? starts[i] : end));
  }
  return out;
}

/// whisper.cpp, ready to listen.
class Whisper {
  /// The `whisper-cli` program.
  final String cli;

  /// The model file.
  final String model;

  /// FFmpeg, to make the 16 kHz mono copy whisper reads.
  final String ffmpeg;

  /// The language it listens for: `en`, `fr`, `pt-br`.
  final String language;

  /// A listener.
  const Whisper(this.cli, this.model, this.ffmpeg, {this.language = 'en'});

  /// What is missing for listening to [language]: empty when ready.
  static List<String> missing(
    BlaqHome home, {
    Map<String, String>? env,
    String language = 'en',
  }) => [
    if (findWhisperCli(home, env: env) == null)
      'whisper.cpp (`brew install whisper.cpp`, or built with no Homebrew: '
          'INSTALL.md, "whisper.cpp without Homebrew")',
    if (!File(home.whisperModelFor(language)).existsSync())
      language.split('-').first == 'en'
          ? 'the whisper model (`dart run blaq_reel voice setup --whisper`)'
          : 'the multilingual whisper model, which listens to languages '
                'other than English (`dart run blaq_reel voice setup '
                '--multilingual`)',
  ];

  /// A listener for [language] from what is installed (the English model
  /// for English, the multilingual one for the rest), or a [CliError] that
  /// says what to install.
  static Whisper locate(
    BlaqHome home,
    String ffmpeg, {
    String language = 'en',
  }) {
    final gone = missing(home, language: language);
    if (gone.isNotEmpty) {
      throw CliError(
        'Listening needs ${gone.join(' and ')}. '
        '`dart run blaq_reel doctor` shows what is ready.',
      );
    }
    return Whisper(
      findWhisperCli(home)!,
      home.whisperModelFor(language),
      ffmpeg,
      language: language,
    );
  }

  /// The words in [audio] (any sound FFmpeg reads), with their times.
  /// [names] prompt the model; see [whisperPrompt]. With [snap] (the default)
  /// the times are fitted to the sound, see [snapToSound].
  Future<List<HeardWord>> listen(
    String audio, {
    List<String> names = const [],
    bool snap = true,
  }) async {
    final work = Directory.systemTemp.createTempSync('blaq_reel_listen');
    try {
      final wav = '${work.path}/in.16k.wav';
      await convertToWav(ffmpeg, audio, wav, rate: 16000);
      final r = await Process.run(
        cli,
        whisperArgs(
          model: model,
          input: wav,
          outBase: '${work.path}/out',
          prompt: whisperPrompt(names),
          language: language,
        ),
      );
      final json = File('${work.path}/out.json');
      if (r.exitCode != 0 || !json.existsSync()) {
        throw CliError(
          'whisper-cli failed (exit ${r.exitCode}): '
          '${'${r.stderr}'.trim().split('\n').take(6).join('\n')}',
        );
      }
      final heard = parseWhisperJson(json.readAsStringSync());
      return spellOutNumbers(
        snap
            ? snapToSound(heard, Pcm.parse(File(wav).readAsBytesSync()))
            : heard,
        language: language,
      );
    } finally {
      work.deleteSync(recursive: true);
    }
  }
}
