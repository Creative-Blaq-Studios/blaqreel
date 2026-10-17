import 'dart:convert';
import 'dart:io';

import 'package:yaml/yaml.dart';

import 'project.dart';

/// The app's own words in each language it is localized into, from its ARB
/// files (`flutter gen-l10n`): `lib/l10n/app_en.arb`, `app_fr.arb`, or
/// wherever `l10n.yaml`'s `arb-dir` says.
///
/// A translation reads them to name what a translated screen shows: a tap on
/// the part whose text is "Save" lands, in French, on the part whose text is
/// "Enregistrer".
class AppStrings {
  /// Each language's strings by key: `{"fr": {"save": "Enregistrer"}}`.
  /// Languages are BlaqReel's tags (`fr`, `pt-br`).
  final Map<String, Map<String, String>> byLanguage;

  /// The language the app is written in: the template ARB's.
  final String template;

  /// Strings.
  const AppStrings(this.byLanguage, {this.template = 'en'});

  /// None: an app that is not localized.
  static const none = AppStrings({});

  /// The ARB files of [project], or [none].
  factory AppStrings.read(Project project) {
    var dir = '${project.root.path}/lib/l10n';
    var template = 'app_en.arb';
    final yaml = File('${project.root.path}/l10n.yaml');
    if (yaml.existsSync()) {
      final doc = loadYaml(yaml.readAsStringSync());
      if (doc is YamlMap) {
        if (doc['arb-dir'] is String) {
          dir = '${project.root.path}/${doc['arb-dir']}';
        }
        if (doc['template-arb-file'] is String) {
          template = '${doc['template-arb-file']}';
        }
      }
    }
    final d = Directory(dir);
    if (!d.existsSync()) return none;
    final out = <String, Map<String, String>>{};
    String? templateLang;
    for (final f in d.listSync().whereType<File>()) {
      final name = f.uri.pathSegments.last;
      if (!name.endsWith('.arb')) continue;
      final Object? doc;
      try {
        doc = jsonDecode(f.readAsStringSync());
      } on FormatException {
        continue;
      }
      if (doc is! Map) continue;
      final locale =
          doc['@@locale'] as String? ??
          RegExp(
            r'_([a-zA-Z]{2,3}(?:_[a-zA-Z0-9]+)?)\.arb$',
          ).firstMatch(name)?[1];
      if (locale == null) continue;
      final lang = locale.toLowerCase().replaceAll('_', '-');
      out[lang] = {
        for (final e in doc.entries)
          if (!'${e.key}'.startsWith('@') && e.value is String)
            '${e.key}': e.value as String,
      };
      if (name == template) templateLang = lang;
    }
    return AppStrings(out, template: templateLang ?? 'en');
  }

  /// The strings of [lang], or of its language alone (`pt` for `pt-br`, and
  /// the other way round); null when the app has none.
  Map<String, String>? of(String lang) {
    if (byLanguage[lang] case final s?) return s;
    final base = lang.split('-').first;
    if (byLanguage[base] case final s?) return s;
    for (final e in byLanguage.entries) {
      if (e.key.split('-').first == base) return e.value;
    }
    return null;
  }

  /// Whether the app is localized into [lang].
  bool has(String lang) => of(lang) != null;

  /// Each string of [from] beside the same string in [to]: `{"Save":
  /// "Enregistrer"}`. Strings with placeholders (`{count}`) and strings the
  /// two share are left out.
  Map<String, String> pairs(String from, String to) {
    final a = of(from), b = of(to);
    if (a == null || b == null) return const {};
    return {
      for (final e in a.entries)
        if (b[e.key] case final t?
            when t != e.value && !e.value.contains('{') && !t.contains('{'))
          e.value: t,
    };
  }
}

/// [text] as a screen in another language shows it, from [pairs] (the
/// app's words in one language beside the other's): the same string, or the
/// same in capitals (a label the widget sets in capitals), or null when the
/// app has no such string.
String? remapText(String text, Map<String, String> pairs) {
  if (pairs[text] case final t?) return t;
  for (final e in pairs.entries) {
    if (e.key.toUpperCase() == text) return e.value.toUpperCase();
    if (e.key.toLowerCase() == text.toLowerCase()) return e.value;
  }
  return null;
}
