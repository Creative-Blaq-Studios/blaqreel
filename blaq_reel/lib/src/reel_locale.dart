import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrintSynchronously;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'narration/languages.dart';
import 'narration/variant_files.dart';
import 'narration/variants.dart';
import 'reel.dart';

Locale? _locale;

/// The language the reel being drawn is in, or null for the app's own.
///
/// A language variant (`dart run blaq_reel render promo --lang fr`) draws
/// the app in that language: BlaqReel sets the device's language to it, so
/// an app whose `MaterialApp` follows the device (no `locale:`, its own
/// `supportedLocales` and `localizationsDelegates`) needs nothing more. An
/// app fixed to one language reads this in `app_reels/host.dart`:
///
/// ```dart
/// wrap: (screen) => MaterialApp(
///   locale: reelLocale,
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: screen,
/// ),
/// ```
Locale? get reelLocale => _locale;

/// [lang] (`fr`, `pt-br`, `zh-hant`) as a Flutter [Locale].
Locale localeOf(String lang) {
  final p = localeParts(lang);
  return Locale.fromSubtags(
    languageCode: p.language,
    scriptCode: p.script,
    countryCode: p.country,
  );
}

/// The language the reel [id] is drawn in: a variant's own (`promo.fr`), or
/// the `language` its spec in [specs] names when that is not English; null
/// for an English reel or one written in Dart.
String? reelLanguageOf(String specs, String id) {
  final v = ReelVariant.parse(id);
  if (v.lang != null) return v.lang;
  final file = File('$specs/${v.reel}.json');
  if (!file.existsSync()) return null;
  try {
    final spec = readVariantSpec(specs, v.reel);
    final lang = spec == null ? 'en' : specLanguage(spec);
    return lang == 'en' ? null : lang;
  } on FormatException {
    return null;
  }
}

final _told = <String>{};

/// [host], drawing its screens in [lang]: [reelLocale] is [lang] while it
/// wraps a screen, and the device's language is [lang] from the moment the
/// reel is mounted. With [lang] null, the app's own language: the device's
/// is put back.
///
/// Once the app is drawn, if it has no localizations for [lang] (its
/// screens stay in another language), BlaqReel says so, once per language.
ReelHost localizedHost(ReelHost host, String? lang) {
  final locale = lang == null ? null : localeOf(lang);
  return ReelHost(
    wrap: (screen) {
      _locale = locale;
      return host.wrap(screen);
    },
    ready: (tester) async {
      final pd = tester.platformDispatcher;
      if (locale == null) {
        pd
          ..clearLocaleTestValue()
          ..clearLocalesTestValue();
      } else {
        pd
          ..localeTestValue = locale
          ..localesTestValue = [locale];
      }
      // The app redraws in the language from the host's own pumps, after it
      // has loaded its fonts: a frame before would lay the language's words
      // out in the test font.
      await host.ready?.call(tester);
      if (lang != null) {
        await tester.pump();
        _tell(lang);
      }
    },
    settle: host.settle,
    prepare: () async {
      _locale = locale;
      await host.prepare?.call();
    },
    cues: host.cues,
  );
}

void _tell(String lang) {
  if (_told.contains(lang)) return;
  final shown = <String>{
    for (final e in find.byType(Localizations, skipOffstage: false).evaluate())
      (e.widget as Localizations).locale.toLanguageTag(),
  };
  final want = localeParts(lang).language;
  if (shown.isEmpty || shown.any((t) => t.split('-').first == want)) return;
  _told.add(lang);
  debugPrintSynchronously(
    'blaq_reel: the app has no ${languageName(lang)} ($lang) localizations, '
    'so its screens stay in ${shown.join(', ')}. Add $lang to its '
    'supportedLocales and delegates, or set `locale: reelLocale` in '
    'app_reels/host.dart.',
  );
}
