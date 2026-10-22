import 'dart:io';
import 'dart:math' as math;

import 'package:yaml/yaml.dart';

import 'project.dart';

/// What `init` reads from an app before writing `app_reels/`.
class AppSurvey {
  /// The package name.
  final String name;

  /// Font families declared in pubspec.yaml.
  final List<String> fonts;

  /// Colours that appear most in lib/, most frequent first, as #RRGGBB.
  final List<String> colors;

  /// Screen classes found in lib/: `(class, import)`.
  final List<(String, String)> screens;

  /// `riverpod`, `bloc`, `get_it`, `provider` or `none`.
  final String state;

  /// The app's home as lib/main.dart builds it (`home: const
  /// MyHomePage(title: 'Home')`), when it is a public widget built from
  /// literals alone, so a kit can stage it as written; else null.
  final AppHome? home;

  /// A survey.
  const AppSurvey({
    required this.name,
    required this.fonts,
    required this.colors,
    required this.screens,
    required this.state,
    this.home,
  });

  /// Surveys [project].
  factory AppSurvey.of(Project project) {
    final pubspec = loadYaml(
      File('${project.root.path}/pubspec.yaml').readAsStringSync(),
    );
    final name = pubspec is YamlMap ? '${pubspec['name']}' : 'app';
    final fonts = <String>[];
    final deps = <String>{};
    if (pubspec is YamlMap) {
      final flutter = pubspec['flutter'];
      if (flutter is YamlMap && flutter['fonts'] is YamlList) {
        for (final f in flutter['fonts'] as YamlList) {
          if (f is YamlMap) fonts.add('${f['family']}');
        }
      }
      for (final key in ['dependencies', 'dev_dependencies']) {
        final d = pubspec[key];
        if (d is YamlMap) deps.addAll(d.keys.map((k) => '$k'));
      }
    }
    final state =
        deps.contains('hooks_riverpod') || deps.contains('flutter_riverpod')
        ? 'riverpod'
        : deps.contains('flutter_bloc')
        ? 'bloc'
        : deps.contains('get_it')
        ? 'get_it'
        : deps.contains('provider')
        ? 'provider'
        : 'none';

    final counts = <String, int>{};
    final screens = <(String, String)>[];
    final lib = Directory('${project.root.path}/lib');
    if (lib.existsSync()) {
      final color = RegExp(r'Color\(0x[fF]{2}([0-9a-fA-F]{6})\)');
      final screen = RegExp(r'class (\w+Screen) extends');
      for (final f in lib.listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.dart') || f.path.endsWith('.g.dart')) continue;
        final text = f.readAsStringSync();
        for (final m in color.allMatches(text)) {
          final hex = '#${m.group(1)!.toUpperCase()}';
          counts[hex] = (counts[hex] ?? 0) + 1;
        }
        for (final m in screen.allMatches(text)) {
          final rel = f.path.substring(lib.path.length + 1);
          screens.add((m.group(1)!, 'package:$name/$rel'));
        }
      }
    }
    final colors = counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    screens.sort((a, b) => a.$1.compareTo(b.$1));
    return AppSurvey(
      name: name,
      fonts: fonts,
      colors: colors.take(12).toList(),
      screens: screens,
      state: state,
      home: lib.existsSync() ? AppHome.find(lib, name) : null,
    );
  }

  static double _luma(String hex) {
    final v = int.parse(hex.substring(1), radix: 16);
    final r = (v >> 16) & 0xFF, g = (v >> 8) & 0xFF, b = v & 0xFF;
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  }

  static double _chroma(String hex) {
    final v = int.parse(hex.substring(1), radix: 16);
    final r = (v >> 16) & 0xFF, g = (v >> 8) & 0xFF, b = v & 0xFF;
    return (math.max(r, math.max(g, b)) - math.min(r, math.min(g, b))) / 255;
  }

  /// The darkest of the common colours.
  String get ink => colors.isEmpty
      ? '#111111'
      : colors.reduce((a, b) => _luma(a) <= _luma(b) ? a : b);

  /// The lightest.
  String get paper => colors.isEmpty
      ? '#F5F5F5'
      : colors.reduce((a, b) => _luma(a) >= _luma(b) ? a : b);

  /// The most colourful.
  String get accent => colors.isEmpty
      ? '#FF6B00'
      : colors.reduce((a, b) => _chroma(a) >= _chroma(b) ? a : b);
}

/// The widget an app's `MaterialApp` opens on, as lib/main.dart writes it.
class AppHome {
  /// Its class.
  final String type;

  /// How main.dart makes it: `MyHomePage(title: 'Flutter Demo Home Page')`.
  final String expression;

  /// Whether main.dart makes it `const`.
  final bool isConst;

  /// The library that declares it: `package:app/main.dart`.
  final String import;

  /// A home.
  const AppHome({
    required this.type,
    required this.expression,
    required this.isConst,
    required this.import,
  });

  /// The home lib/main.dart of the package [name] in [lib] names, or null
  /// when there is none, it is private, or it is made from anything but
  /// literals (another variable, say, which a kit could not reach).
  static AppHome? find(Directory lib, String name) {
    final main = File('${lib.path}/main.dart');
    if (!main.existsSync()) return null;
    final text = main.readAsStringSync().replaceAll(
      RegExp(r'^\s*//.*$', multiLine: true),
      '',
    );
    final m = RegExp(r'\bhome:\s*(const\s+)?([A-Z]\w*)\s*\(').firstMatch(text);
    if (m == null) return null;
    final open = m.end - 1;
    final close = _closing(text, open);
    if (close == null) return null;
    final args = text.substring(open + 1, close);
    final bare = args
        .replaceAll(RegExp(r"'(?:[^'\\]|\\.)*'"), "''")
        .replaceAll(RegExp(r'"(?:[^"\\]|\\.)*"'), "''");
    for (final id in RegExp(r'\b([A-Za-z_]\w*)\b(\s*:)?').allMatches(bare)) {
      if (id.group(2) != null) continue;
      if (const {'true', 'false', 'null', 'const'}.contains(id.group(1))) {
        continue;
      }
      return null;
    }
    final type = m.group(2)!;
    final declared = RegExp('class $type\\b');
    for (final f in lib.listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      if (!declared.hasMatch(f.readAsStringSync())) continue;
      return AppHome(
        type: type,
        expression: text.substring(
          m.start + m.group(0)!.indexOf(type),
          close + 1,
        ),
        isConst: m.group(1) != null,
        import: 'package:$name/${f.path.substring(lib.path.length + 1)}',
      );
    }
    return null;
  }

  /// Where the bracket at [open] in [text] closes, past strings.
  static int? _closing(String text, int open) {
    var depth = 0;
    String? quote;
    for (var i = open; i < text.length; i++) {
      final c = text[i];
      if (quote != null) {
        if (c == '\\') {
          i++;
        } else if (c == quote) {
          quote = null;
        }
        continue;
      }
      if (c == "'" || c == '"') {
        quote = c;
      } else if (c == '(' || c == '[' || c == '{') {
        depth++;
      } else if (c == ')' || c == ']' || c == '}') {
        depth--;
        if (depth == 0) return i;
      }
    }
    return null;
  }
}

/// Writes `app_reels/` for [project]. Existing files are kept unless
/// [force] is set. Returns the files written.
List<String> initReels(Project project, {bool force = false}) {
  final s = AppSurvey.of(project);
  final ffmpeg = _which('ffmpeg') ?? 'ffmpeg';
  final files = <String, String>{
    'reel.yaml': _reelYaml(s, ffmpeg),
    'host.dart': _host(s),
    'kit.dart': _kit(s),
    'render_test.dart': _renderTest(s),
    'REELS.md': _guide(s),
    // The studio's scratch reel: a beat, the intro or the outro on its own.
    '.gitignore': 'out/\nsound/\nspecs/_beat.json\n',
    'specs/.gitkeep': '',
    'cuts/.gitkeep': '',
    'music/.gitkeep': '',
    'voice/.gitkeep': '',
    'scenes/.gitkeep': '',
  };
  final written = <String>[];
  for (final MapEntry(:key, :value) in files.entries) {
    final file = File('${project.reels}/$key');
    if (file.existsSync() && !force) continue;
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(value);
    written.add('app_reels/$key');
  }
  return written;
}

String? _which(String bin) {
  for (final dir in [
    '/opt/homebrew/bin',
    '/usr/local/bin',
    '/usr/bin',
    ...(Platform.environment['PATH'] ?? '').split(':'),
  ]) {
    if (File('$dir/$bin').existsSync()) return '$dir/$bin';
  }
  return null;
}

String _reelYaml(AppSurvey s, String ffmpeg) {
  final display = s.fonts.isEmpty ? 'Roboto' : s.fonts.first;
  final text = s.fonts.length > 1 ? s.fonts[1] : display;
  return '''
# BlaqReel: ${s.name}'s promo reels. See REELS.md.
name: ${s.name}
fps: 30
format: vertical # vertical 1080x1920 · wide 1920x1080 · square · portrait 4:5
out: app_reels/out
ffmpeg: $ffmpeg
music: pad # a synthesized placeholder; point at a track in app_reels/music/
sound: app_reels/sound

brand:
  # Guessed from the colours lib/ uses most: check them.
  ink: "${s.ink}"
  accent: "${s.accent}"
  paper: "${s.paper}"
  # Other common colours: ${s.colors.join(', ')}
  fonts:
    # A font in a package is "packages/<package>/<family>".
    display: $display
    text: $text
''';
}

String _host(AppSurvey s) {
  final wrap = switch (s.state) {
    'riverpod' =>
      '''
  wrap: (screen) => ProviderScope(
    // TODO: the overrides your widget tests use for demo data.
    overrides: const [],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      // TODO: your app's theme.
      home: screen,
    ),
  ),''',
    'bloc' =>
      '''
  wrap: (screen) => MultiRepositoryProvider(
    // TODO: fake repositories with demo data, as in your widget tests.
    providers: const [],
    child: MaterialApp(debugShowCheckedModeBanner: false, home: screen),
  ),''',
    'get_it' =>
      '''
  // TODO: register fakes with demo data in GetIt before the reel mounts,
  // as your widget tests do.
  wrap: (screen) =>
      MaterialApp(debugShowCheckedModeBanner: false, home: screen),''',
    _ =>
      '''
  wrap: (screen) =>
      MaterialApp(debugShowCheckedModeBanner: false, home: screen),''',
  };
  final imports = switch (s.state) {
    'riverpod' => "import 'package:flutter_riverpod/flutter_riverpod.dart';\n",
    'bloc' => "import 'package:flutter_bloc/flutter_bloc.dart';\n",
    _ => '',
  };
  return '''
// BlaqReel's one adapter for ${s.name}: given a screen, return it ready to
// draw — the app's theme, fonts and demo data, and no backend. Your widget
// tests already do this; copy from them.
import 'package:blaq_reel/blaq_reel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
$imports
// A reel in another language (`dart run blaq_reel render <reel> --lang fr`)
// sets the device's language, so an app that follows it is drawn in it: give
// the MaterialApp below your app's localizationsDelegates and
// supportedLocales, as main.dart does. An app fixed to one language sets
// `locale: reelLocale` (null for the reel's own language).
final host = ReelHost(
$wrap
  // Load the app's fonts, or every glyph draws as a box.
  ready: (tester) async {
    await tester.runAsync(loadFonts);
    await tester.pumpAndSettle();
  },
);

/// Loads the fonts reel.yaml names. Add every family the screens use.
Future<void> loadFonts() async {
  // TODO: one FontLoader per family, with its files:
  // final loader = FontLoader('Inter')
  //   ..addFont(rootBundle.load('assets/fonts/Inter-Regular.ttf'));
  // await loader.load();
}
''';
}

String _renderTest(AppSurvey s) =>
    '''
// Renders ${s.name}'s reels. Outside test/, so the normal `flutter test` run
// never picks it up. Every spec in specs/ is a reel; use the CLI from the
// app's root:
//
//   dart run blaq_reel studio
//   dart run blaq_reel render <reel>
import 'package:blaq_reel/blaq_reel.dart';

import 'host.dart';
import 'kit.dart';

void main() {
  final config = ReelConfig.load('app_reels/reel.yaml');
  // Reels written in Dart (cuts/) are added to `reels` by name.
  blaqReelMain(config: config, host: host, kit: kit, reels: {});
}
''';

/// The kit with the app's home staged, when main.dart names one a kit can
/// make, else with nothing staged yet: the studio's inventory finds the
/// app's screens, and staging one adds it here with its own demo data.
String _kit(AppSurvey s) {
  final home = s.home;
  final import = home == null
      ? ''
      : "import '${home.import}' show ${home.type};\n";
  final screens = home == null
      ? '''
  // Staged by the studio: 'home': ReelScreen(HomeScreen(), label: 'Home').
  screens: {},'''
      : '''
  // Staged by the studio: 'home': ReelScreen(HomeScreen(), label: 'Home').
  // The app's home, as lib/main.dart makes it, to start from.
  screens: {
    'home': ${home.isConst ? 'const ' : ''}ReelScreen(
      ${home.expression},
      label: 'Home',
    ),
  },''';
  return '''
// What a reel can use: ${s.name}'s screens, its logos and its web address.
// The studio fills `screens`: take the inventory, choose what to show, and
// stage it; each staged screen brings its own demo data. Fill in the rest.
import 'package:blaq_reel/blaq_reel.dart';
$import
final kit = ReelKit(
$screens
  // The app's logos, built from the clock so they animate:
  // 'mark': (t, color) => AppMark(color: color),
  logos: {},
  // The app's web address, on the end card.
  url: null,
  // The app's theme, which every ground takes its colours from:
  // ReelPalette.fromTokens(page:, card:, ink:, inkSoft:, accent:, onAccent:)
  // or ReelPalette.fromTheme(AppTheme.light). Null uses reel.yaml's brand.
  palette: null,
);
''';
}

String _guide(AppSurvey s) =>
    '''
# Reels for ${s.name}

Promo videos rendered from ${s.name}'s real screens by
[BlaqReel](https://github.com/Creative-Blaq-Studios/BlaqReel). Nothing here
ships in the app.

## Commands (from the app's root)

| | |
| --- | --- |
| `dart run blaq_reel studio` | the studio: find and stage screens, build a reel, preview and render it |
| `dart run blaq_reel list` | the reels, their scenes and lengths |
| `dart run blaq_reel stills <reel> --at 1,3.5` | PNGs at those seconds, in `out/stills/` |
| `dart run blaq_reel render <reel> [--format all]` | the MP4s, in `out/` |
| `dart run blaq_reel sfx` | the built-in sounds and the placeholder pad, in `sound/` |
| `cd app_reels/editor && flutter run -d macos -t ../editor_main.dart` | the Mac editor: the screens live on the 3D phone, over a scene script in `shots/` |
| `dart run blaq_reel repeat app_reels/shots/first.reel --runs 2` | a scene rendered twice in the built Mac editor, frames compared |

## Files

- `reel.yaml`: brand colours and faces, fps, format, music, FFmpeg.
- `host.dart`: the one adapter: the app's theme and fonts, and no backend.
  State management found: **${s.state}**.
- `kit.dart`: the screens a reel can use (staged from the studio, each with
  its own demo data), the logos, the web address and the palette.
- `specs/`: the reels, one JSON file each, made and edited in the studio.
- `cuts/`: reels written in Dart, for what a spec cannot do.
- `scenes/`: scenes written straight from the blocks, when no pack fits.
- `music/`, `voice/`: tracks and voice-over lines.
- `out/`, `sound/`: generated; git-ignored.
- `editor/`: on a Mac, the package the editor and the 3D renderer are built
  from (its own pubspec and macOS target, so the app's stay as they are);
  `editor_main.dart` is its launcher and `shots/*.reel` its scenes.

## Screens in lib/

${s.screens.isEmpty ? '_None found._' : s.screens.map((e) => '- `${e.$1}`, `${e.$2}`').join('\n')}

## How a reel is made

Open the studio (`dart run blaq_reel studio`), take the inventory of the
app's screens, stage the ones to show, and build the reel there; it saves a
spec in `specs/`. For what a spec cannot do, a reel can also be Dart: a pack (`GlassLayers(beats: [...])`) or scenes built from
the blocks: `Layer`, `Layer.screen`, `Lift`, `Tap`, `Scroll`, `TypeText`,
`Camera`, `Words`, `Backdrop`, `Transition`, `Soundtrack`. Pick widgets in a
screen with `Pick`: `Pick.type<WalletCard>()`, `Pick.text('Done')`,
`Pick.type<Card>().containing(Pick.text('Total'))`, `Pick.typeName('_Private')`.
Look at stills at the moments that matter, fix, look again, then render.
''';
