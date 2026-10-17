import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/blaq_reel.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// ── A tiny localized app: one string, in English and French ──────────────

class Greeting {
  final Locale locale;
  const Greeting(this.locale);

  String get hello => switch (locale.languageCode) {
    'fr' => 'Bonjour',
    'pt' => 'Olá',
    _ => 'Hello',
  };

  static Greeting of(BuildContext context) =>
      Localizations.of<Greeting>(context, Greeting)!;
}

class _GreetingDelegate extends LocalizationsDelegate<Greeting> {
  final Set<String> languages;
  const _GreetingDelegate(this.languages);

  @override
  bool isSupported(Locale locale) => languages.contains(locale.languageCode);

  @override
  Future<Greeting> load(Locale locale) => SynchronousFuture(Greeting(locale));

  @override
  bool shouldReload(_GreetingDelegate old) => false;
}

class HelloScreen extends StatelessWidget {
  const HelloScreen({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFFFFFFFF),
    child: Center(child: Text(Greeting.of(context).hello)),
  );
}

/// The app's host, as an app that follows the device's language writes it:
/// its delegates and supported locales, no `locale`.
ReelHost appHost({
  List<String> languages = const ['en', 'fr'],
  bool fixed = false,
}) => ReelHost(
  wrap: (screen) => WidgetsApp(
    color: const Color(0xFF000000),
    debugShowCheckedModeBanner: false,
    locale: fixed ? reelLocale : null,
    supportedLocales: [for (final l in languages) Locale(l)],
    localizationsDelegates: [
      _GreetingDelegate(languages.toSet()),
      DefaultWidgetsLocalizations.delegate,
    ],
    builder: (context, _) => Directionality(
      textDirection: TextDirection.ltr,
      child: DefaultTextStyle(
        style: const TextStyle(fontSize: 16, color: Color(0xFF111111)),
        child: screen,
      ),
    ),
  ),
);

/// A language variant draws the app in its language: the device's language
/// is set (an app that follows it needs nothing), `reelLocale` is there for
/// an app fixed to one, and an app with no such localizations is said so.
void main() {
  Future<List<String>> pumpIn(
    WidgetTester tester,
    ReelHost host,
    String? lang,
  ) async {
    final printed = <String>[];
    final h = localizedHost(host, lang);
    await tester.pumpWidget(h.wrap(const HelloScreen()));
    await runZoned(
      () => h.ready!(tester),
      zoneSpecification: ZoneSpecification(
        print: (self, parent, zone, line) => printed.add(line),
      ),
    );
    await tester.pump();
    return printed;
  }

  testWidgets('Given French, then an app that follows the device is drawn '
      'in French', (tester) async {
    await pumpIn(tester, appHost(), 'fr');
    expect(find.text('Bonjour'), findsOneWidget);
    expect(reelLocale, const Locale('fr'));
  });

  testWidgets('Given the reel\'s own language, then the app is drawn as '
      'it is, and reelLocale is null', (tester) async {
    await pumpIn(tester, appHost(), 'fr');
    await pumpIn(tester, appHost(), null);
    expect(find.text('Hello'), findsOneWidget);
    expect(reelLocale, isNull);
  });

  testWidgets('Given an app fixed to its language, then reelLocale draws '
      'it in French', (tester) async {
    final h = localizedHost(appHost(fixed: true), 'fr');
    await tester.pumpWidget(h.wrap(const HelloScreen()));
    expect(find.text('Bonjour'), findsOneWidget);
  });

  testWidgets('Given Portuguese and an app that has no Portuguese, then its '
      'screens stay in English and that is said once', (tester) async {
    final first = await pumpIn(tester, appHost(), 'pt');
    expect(find.text('Hello'), findsOneWidget);
    expect(first.single, contains('no Portuguese (Brazil) (pt) localizations'));
    expect(first.single, contains('stay in en'));
    final again = await pumpIn(tester, appHost(), 'pt');
    expect(again, isEmpty);
    final fr = await pumpIn(tester, appHost(), 'fr');
    expect(fr, isEmpty);
  });

  testWidgets('Given a reel\'s French spec, then the renderer draws its '
      'screens in French, and its plan says the French', (tester) async {
    final dir = Directory.systemTemp.createTempSync('blaq_reel_locale');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/demo.json').writeAsStringSync(
      jsonEncode({
        'format': 'wide',
        'lines': [
          {'screen': 'hello', 'say': 'Here is the [greeting].'},
          {'screen': 'hello', 'say': 'That is all.'},
        ],
      }),
    );
    File('${dir.path}/demo.fr.json').writeAsStringSync(
      jsonEncode({
        'language': 'fr',
        'lines': [
          {'screen': 'hello', 'say': 'Voici le [bonjour].'},
          {'screen': 'hello', 'say': 'C\'est tout.'},
        ],
      }),
    );
    expect(reelLanguageOf(dir.path, 'demo.fr'), 'fr');
    expect(reelLanguageOf(dir.path, 'demo'), isNull);
    final reel = ReelSpec.variant(dir.path, 'demo.fr')!.build(
      name: 'demo.fr',
      kit: const ReelKit(
        screens: {'hello': ReelScreen(HelloScreen(), label: 'Hello')},
      ),
      config: const ReelConfig(
        name: 'test',
        colors: {
          'ink': Color(0xFF17181A),
          'accent': Color(0xFFFFD97A),
          'paper': Color(0xFFF5ECD9),
        },
        fonts: {'display': 'Roboto', 'text': 'Roboto'},
      ),
      format: Format.wide,
    );
    final r = ReelRenderer(
      tester,
      reel,
      host: localizedHost(appHost(), reelLanguageOf(dir.path, 'demo.fr')),
    );
    await r.mount();
    await r.seek(const Duration(milliseconds: 900));
    expect(find.text('Bonjour'), findsWidgets);
    expect(find.text('Hello'), findsNothing);
    await r.close();
    final plan = narrationPlan(
      ReelSpec.variant(dir.path, 'demo.fr')!.json,
      null,
    );
    expect(
      ((plan['lines']! as List).first as Map)['text'],
      'Voici le bonjour.',
    );
    expect(
      ((plan['captions']! as List).first as Map)['text'],
      'Voici le bonjour.',
    );
  });
}
