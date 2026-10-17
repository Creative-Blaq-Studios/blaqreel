/// Reading a reel's variants from `app_reels/specs/`: the reel's spec, its
/// language files beside it, and its hooks. No Flutter: the engine reads
/// them inside `flutter test`, the command line and the studio outside it.
library;

import 'dart:convert';
import 'dart:io';

import 'variants.dart';

/// The language file of [reel] in [lang], in the specs folder [dir]:
/// `<dir>/<reel>.<lang>.json`.
String languageFile(String dir, String reel, String lang) =>
    '$dir/$reel.$lang.json';

/// The languages [reel] has been translated into: a language file for each,
/// beside its spec in [dir]. Sorted.
List<String> languagesOf(String dir, String reel) {
  final d = Directory(dir);
  if (!d.existsSync()) return const [];
  final prefix = '$reel.';
  return [
    for (final f in d.listSync().whereType<File>())
      if (_name(f) case final n
          when n.startsWith(prefix) &&
              n.endsWith('.json') &&
              n.length > prefix.length + '.json'.length)
        n.substring(prefix.length, n.length - '.json'.length),
  ].where(languageTag.hasMatch).toList()..sort();
}

String _name(File f) => f.uri.pathSegments.last;

Map<String, Object?>? _read(String path) {
  final file = File(path);
  if (!file.existsSync()) return null;
  final doc = jsonDecode(file.readAsStringSync());
  if (doc is! Map) throw FormatException('$path is not a JSON object.');
  return doc.cast<String, Object?>();
}

/// The language file of [reel] in [lang] as written (not laid over the
/// reel), or null when there is none.
Map<String, Object?>? readLanguageFile(String dir, String reel, String lang) =>
    _read(languageFile(dir, reel, lang));

/// The spec of the variant [id] (`promo`, `promo.fr`, `promo.fr.hook2`) in
/// the specs folder [dir]: the reel's spec, with its language file laid
/// over it ([mergeVariant]) and opened with its hook ([withHook]). Null when
/// the reel has no spec.
///
/// Throws a [FormatException] saying what is missing when the reel has no
/// such language or hook, or a file does not read.
Map<String, Object?>? readVariantSpec(String dir, String id) {
  final v = ReelVariant.parse(id);
  final base = _read('$dir/${v.reel}.json');
  if (base == null) return null;
  var spec = base;
  if (v.lang case final lang?) {
    final overlay = readLanguageFile(dir, v.reel, lang);
    if (overlay == null) {
      throw FormatException(
        '${v.reel} has not been translated into $lang: there is no '
        '${v.reel}.$lang.json. `dart run blaq_reel translate ${v.reel} '
        '--to $lang` makes it.',
      );
    }
    spec = mergeVariant(base, overlay);
  }
  if (v.hook case final hook?) spec = withHook(spec, hook);
  return spec;
}

/// Whether the language file of [reel] in [lang] was translated from the
/// reel as it is now: its `source` is the reel's [translationSource]. False
/// when either is missing.
bool translationIsCurrent(String dir, String reel, String lang) {
  final base = _read('$dir/$reel.json');
  final overlay = readLanguageFile(dir, reel, lang);
  return base != null &&
      overlay != null &&
      overlay['source'] == translationSource(base);
}
