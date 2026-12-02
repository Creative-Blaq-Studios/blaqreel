/// A reel's voice on disk: `app_reels/voice/<reel>/`, its cached lines, and
/// the keys that say when a cached line is still the one asked for.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import '../../src/fnv.dart';
import '../../src/narration/model.dart';
import '../../src/narration/variant_files.dart';
import '../../src/narration/variants.dart';
import '../project.dart';
import 'wav.dart';

/// The files of one reel's voice, under `app_reels/voice/<reel>/`.
class VoiceFiles {
  /// The app.
  final Project project;

  /// The reel's name.
  final String reel;

  /// The files of [reel] in [project].
  const VoiceFiles(this.project, this.reel);

  /// The reel's spec: `app_reels/specs/<reel>.json`.
  String get spec => '${project.reels}/specs/$reel.json';

  /// The folder, absolute.
  String get dir => '${project.reels}/voice/$reel';

  /// The voice, holds included.
  String get take => '$dir/take.wav';

  /// When every word is spoken.
  String get timing => '$dir/timing.json';

  /// Cached lines: the reel's own, shared by its variants (a hook voices
  /// only its own lines; the rest are the reel's, already voiced).
  String get lines =>
      '${project.reels}/voice/${ReelVariant.parse(reel).reel}/lines';

  /// The script for a person or a voice model.
  String get voiceScript => '$dir/voice-script.txt';

  /// The script as one block for a voice tool.
  String get tts => '$dir/tts.txt';

  /// [path] as the app's folder sees it: `app_reels/voice/<reel>/take.wav`.
  String relative(String path) {
    final root = project.root.path;
    return path.startsWith('$root/') ? path.substring(root.length + 1) : path;
  }

  /// The reel's spec as a map: for a variant (`promo.fr`, `promo.hook2`),
  /// the reel's spec with its language laid over it and its hook in place.
  /// Throws a [CliError] saying what to do when there is none.
  Map<String, Object?> readSpec() {
    if (ReelVariant.parse(reel).isVariant) return _readVariant();
    final file = File(spec);
    if (!file.existsSync()) {
      throw CliError(
        'No reel "$reel": ${relative(spec)} does not exist. '
        '`dart run blaq_reel list` shows the reels.',
      );
    }
    final Object? doc;
    try {
      doc = jsonDecode(file.readAsStringSync());
    } on FormatException catch (e) {
      throw CliError('${relative(spec)} is not valid JSON: ${e.message}');
    }
    if (doc is! Map) throw CliError('${relative(spec)} is not a JSON object.');
    return doc.cast<String, Object?>();
  }

  Map<String, Object?> _readVariant() {
    final v = ReelVariant.parse(reel);
    try {
      final spec = readVariantSpec('${project.reels}/specs', reel);
      if (spec != null) return spec;
    } on FormatException catch (e) {
      throw CliError(e.message);
    }
    throw CliError(
      'No reel "${v.reel}": app_reels/specs/${v.reel}.json does not exist. '
      '`dart run blaq_reel list` shows the reels.',
    );
  }

  /// The language the reel is spoken in: its `language`, else English.
  String get language => specLanguage(readSpec());

  /// The reel's script. Throws a [CliError] when the spec is not narrated.
  NarrationScript readScript() {
    final NarrationScript? script;
    try {
      script = NarrationScript.fromSpec(readSpec());
    } on FormatException catch (e) {
      throw CliError(
        '${relative(spec)} has a line that cannot be read: ${e.message}',
      );
    }
    if (script == null) {
      throw CliError(
        '${relative(spec)} has no "lines", so there is nothing to voice. '
        'A narrated reel is a spec with a "lines" list.',
      );
    }
    return script;
  }

  /// `timing.json`, or null when there is none or it cannot be read.
  Timing? readTiming() {
    final file = File(timing);
    if (!file.existsSync()) return null;
    try {
      return Timing.fromJson(
        (jsonDecode(file.readAsStringSync()) as Map).cast<String, Object?>(),
      );
    } on Object {
      return null;
    }
  }

  /// Writes [t] as `timing.json`.
  void writeTiming(Timing t) {
    Directory(dir).createSync(recursive: true);
    File(timing).writeAsStringSync(
      '${const JsonEncoder.withIndent(' ').convert(t.toJson())}\n',
    );
  }
}

/// The cache key of a line: a hash of what was said and who said it, so a
/// line is voiced again only when its text, provider, voice or speed changes.
/// [text] is the line without its brackets.
String lineKey({
  required String text,
  required String provider,
  required String voice,
  required double speed,
}) => fnv64('$provider\n$voice\n$speed\n$text');

/// FNV-1a over [s]'s UTF-8 bytes, as 16 hex digits. Not for secrets: it only
/// names cache files.
String fnv64(String s) {
  var h = fnvOffset;
  for (final b in utf8.encode(s)) {
    h ^= b;
    h *= fnvPrime;
  }
  String half(int x) => (x & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0');
  // Dart's int is signed, so write the two halves of the 64 bits apart.
  return half(h >>> 32) + half(h);
}

/// What a cached line holds: its sound, trimmed, and (when the provider or
/// a listening pass gave them) the words in it with their times, in seconds
/// from the start of that trimmed sound.
class CachedLine {
  /// The sound.
  final Pcm pcm;

  /// Its words, or null when none were found yet.
  final List<HeardWord>? words;

  /// Why [words] are only an estimate (see `SynthJob.estimated`), for a line
  /// just voiced; null when they are the provider's own, or none.
  final String? estimated;

  /// A cached line.
  const CachedLine(this.pcm, this.words, {this.estimated});
}

/// The cached lines of a reel: `lines/<key>.wav` and `lines/<key>.json`.
class LineCache {
  /// The folder.
  final String dir;

  /// A cache in [dir].
  const LineCache(this.dir);

  /// The line under [key], or null.
  CachedLine? read(String key) {
    final wav = File('$dir/$key.wav');
    if (!wav.existsSync()) return null;
    final Pcm pcm;
    try {
      pcm = Pcm.parse(wav.readAsBytesSync());
    } on FormatException {
      return null;
    }
    List<HeardWord>? words;
    final meta = File('$dir/$key.json');
    if (meta.existsSync()) {
      try {
        words = heardFromJson(
          (jsonDecode(meta.readAsStringSync()) as Map)['words'],
        );
      } on Object {
        words = null;
      }
    }
    return CachedLine(pcm, words);
  }

  /// Keeps [pcm] under [key], with [words] and a note of what it is.
  void write(
    String key,
    Pcm pcm, {
    required Map<String, Object?> note,
    List<HeardWord>? words,
  }) {
    Directory(dir).createSync(recursive: true);
    File('$dir/$key.wav').writeAsBytesSync(pcm.toWav());
    final json = {
      ...note,
      'seconds': double.parse(pcm.seconds.toStringAsFixed(3)),
      if (words != null) 'words': heardToJson(words),
    };
    File(
      '$dir/$key.json',
    ).writeAsStringSync('${const JsonEncoder.withIndent(' ').convert(json)}\n');
  }

  /// Forgets the line under [key], so the next voicing makes it again.
  void evict(String key) {
    for (final ext in ['wav', 'json']) {
      final f = File('$dir/$key.$ext');
      if (f.existsSync()) f.deleteSync();
    }
  }
}

/// [words] as JSON: `[{"w", "s", "e"}]`.
List<Map<String, Object?>> heardToJson(List<HeardWord> words) => [
  for (final w in words)
    {
      'w': w.w,
      's': double.parse(w.s.toStringAsFixed(3)),
      'e': double.parse(w.e.toStringAsFixed(3)),
    },
];

/// Reads what [heardToJson] wrote; null when [json] is not that.
List<HeardWord>? heardFromJson(Object? json) {
  if (json is! List) return null;
  return [
    for (final w in json)
      HeardWord(
        '${(w as Map)['w']}',
        (w['s']! as num).toDouble(),
        (w['e']! as num).toDouble(),
      ),
  ];
}

/// [words] moved later by [by] seconds (earlier when negative), and never
/// before zero.
List<HeardWord> shiftWords(List<HeardWord> words, double by) => [
  for (final w in words)
    HeardWord(w.w, math.max(0, w.s + by), math.max(0, w.e + by)),
];
