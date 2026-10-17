import 'dart:convert';
import 'dart:io';

import '../src/narration/languages.dart';
import '../src/narration/variant_files.dart';
import '../src/narration/variants.dart';
import 'app_strings.dart';
import 'project.dart';

/// What the studio's language and hook switcher shows for [reel] (a reel,
/// or one of its variants: the reel's are listed either way), as
/// `GET /api/n/variants` answers it:
///
/// `{reel, own, ownName, languages: [{lang, name, id, current, problems,
/// voice, take, appHasIt}], hooks: [{n, id, say}], kokoro, suggest}`.
///
/// `current` is false when the reel changed since the language was
/// translated; `take` whether the language has been voiced; `appHasIt`
/// whether the app has its own strings in that language (else its screens
/// stay in the reel's). `suggest` lists languages to offer for translating.
Map<String, Object?> variantsOf(Project project, String reel) {
  final v = ReelVariant.parse(reel);
  final dir = '${project.reels}/specs';
  final Map<String, Object?>? base;
  try {
    base = readVariantSpec(dir, v.reel);
  } on FormatException {
    return {'reel': v.reel, 'languages': const [], 'hooks': const []};
  }
  final own = base == null ? 'en' : specLanguage(base);
  final strings = AppStrings.read(project);
  final at = v.lang == null ? base : _safeSpec(dir, v.withoutHook.id);
  return {
    'reel': v.reel,
    'own': own,
    'ownName': languageName(own),
    'languages': [
      for (final lang in languagesOf(dir, v.reel))
        () {
          final file = readLanguageFile(dir, v.reel, lang) ?? const {};
          final id = ReelVariant(v.reel, lang: lang).id;
          return {
            'lang': lang,
            'name': languageName(lang),
            'own': reelLanguage(lang)?.own ?? lang,
            'id': id,
            'current': translationIsCurrent(dir, v.reel, lang),
            'problems': file['problems'] is List
                ? file['problems']
                : const <Object?>[],
            'voice': file['voice'],
            'take': File('${project.reels}/voice/$id/take.wav').existsSync(),
            'appHasIt': strings.has(lang),
          };
        }(),
    ],
    'hooks': [
      for (final (i, h) in hooksOf(at ?? const {}).indexed)
        {
          'n': i + 1,
          'id': ReelVariant(v.reel, lang: v.lang, hook: i + 1).id,
          'say': h.text,
          'replaces': h.replaces,
        },
    ],
    'kokoro': kokoroLanguages,
    'suggest': [
      for (final l in reelLanguages.values)
        if (l.tag != own && !l.tag.startsWith('en') && l.tag != 'pt-br')
          {
            'lang': l.tag,
            'name': l.name,
            'kokoro': l.kokoro != null,
            'appHasIt': strings.has(l.tag),
          },
    ],
  };
}

Map<String, Object?>? _safeSpec(String dir, String id) {
  try {
    return readVariantSpec(dir, id);
  } on FormatException {
    return null;
  }
}

/// Saves [edited], the variant [name] of a reel as the studio edited it,
/// in the specs folder [dir]: for a language, only what it changes from the
/// reel ([overlayOf]), keeping the file's own `variantOf`, `source` and
/// `problems`. A hook is not saved this way (it lives in the reel's
/// `hooks`). Returns null when saved, else why not.
String? saveVariant(String dir, String name, Map<String, Object?> edited) {
  final v = ReelVariant.parse(name);
  if (v.hook != null) {
    return 'A hook is previewed here, not edited: change it in the reel\'s '
        '"hooks".';
  }
  final lang = v.lang!;
  final Map<String, Object?>? base;
  try {
    base = readVariantSpec(dir, v.reel);
  } on FormatException catch (e) {
    return e.message;
  }
  if (base == null) return 'No reel called "${v.reel}".';
  final old = readLanguageFile(dir, v.reel, lang) ?? const {};
  final overlay = overlayOf(
    base,
    {...edited, 'language': lang},
    keep: {
      'variantOf': v.reel,
      for (final k in ['source', 'problems'])
        if (old[k] != null) k: old[k],
    },
  );
  File(languageFile(dir, v.reel, lang)).writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert(overlay)}\n',
  );
  return null;
}
