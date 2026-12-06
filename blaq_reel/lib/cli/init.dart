import 'dart:io';
import 'dart:math' as math;

import 'package:yaml/yaml.dart';
import 'package:yaml_edit/yaml_edit.dart';

import 'launcher.dart';
import 'project.dart';

/// What `init` reads from an app before writing `app_reels/`.
class AppSurvey {
  /// The package name.
  final String name;

  /// Font families the screens can use, as a `TextStyle` names them: the
  /// app's own (`Inter`) and those of the packages it takes by path
  /// (`packages/my_ui/Gabarito`), the app's first.
  final List<String> fonts;

  /// Colours that appear most in lib/ (and in the lib/ of the packages the
  /// app takes by path), most frequent first, as #RRGGBB.
  final List<String> colors;

  /// Colours the source names by their role (`accent: Color(…)`, `ink =
  /// Color(…)`, `seedColor: Colors.teal`): `accent`, `ink`, `paper`.
  final Map<String, String> named;

  /// Screen classes found in lib/: `(class, import)`.
  final List<(String, String)> screens;

  /// `riverpod`, `bloc`, `get_it`, `provider` or `none`.
  final String state;

  /// The package `ProviderScope` is imported from (`hooks_riverpod` or
  /// `flutter_riverpod`), for a riverpod app.
  final String riverpod;

  /// Whether the app draws with `package:material_ui` (the unbundled
  /// Material) rather than `package:flutter/material.dart`.
  final bool materialUi;

  /// The app's home as lib/main.dart builds it (`home: const
  /// MyHomePage(title: 'Home')`), when it is a public widget built from
  /// literals alone, so a kit can stage it as written; else null.
  final AppHome? home;

  /// The app's light theme: a public `static ThemeData` of a class
  /// (`AppTheme.light`), or the `theme:` main.dart gives its `MaterialApp`
  /// when that is made of Flutter's own names alone; else null.
  final AppThemeRef? theme;

  /// A survey.
  const AppSurvey({
    required this.name,
    required this.fonts,
    required this.colors,
    required this.screens,
    required this.state,
    this.named = const {},
    this.riverpod = 'flutter_riverpod',
    this.materialUi = false,
    this.home,
    this.theme,
  });

  /// Surveys [project].
  factory AppSurvey.of(Project project) {
    final pubspec = loadYaml(
      File('${project.root.path}/pubspec.yaml').readAsStringSync(),
    );
    final name = pubspec is YamlMap ? '${pubspec['name']}' : 'app';
    final deps = <String>{};
    if (pubspec is YamlMap) {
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

    // The app, then the packages it takes by path (a workspace's shared
    // package, where the theme and the fonts often live).
    final packages = <(String, Directory)>[
      (name, project.root),
      ..._pathPackages(project.root, pubspec),
    ];
    final fonts = <String>[
      for (final (pkg, dir) in packages)
        for (final family in _fontFamilies(dir))
          pkg == name ? family : 'packages/$pkg/$family',
    ];

    final counts = <String, int>{};
    final roles = <String, Map<String, int>>{};
    final screens = <(String, String)>[];
    final themes = <AppThemeRef>[];
    var materialUi = false;
    final color = RegExp(r'Color\(0x[fF]{2}([0-9a-fA-F]{6})\)');
    final namedColor = RegExp(
      r'\b(\w+)\s*[:=]\s*(?:const\s+)?Color\(0x[fF]{2}([0-9a-fA-F]{6})\)',
    );
    final namedSwatch = RegExp(
      r'\b(seedColor|primarySwatch)\s*:\s*Colors\.(\w+)',
    );
    final screen = RegExp(r'class (\w+Screen) extends');
    for (final (pkg, dir) in packages) {
      final lib = Directory('${dir.path}/lib');
      if (!lib.existsSync()) continue;
      for (final f in lib.listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.dart') || f.path.endsWith('.g.dart')) continue;
        final text = f.readAsStringSync();
        final rel = f.path.substring(lib.path.length + 1);
        for (final m in color.allMatches(text)) {
          final hex = '#${m.group(1)!.toUpperCase()}';
          counts[hex] = (counts[hex] ?? 0) + 1;
        }
        void role(String label, String hex) {
          final r = _roleOf(label);
          if (r == null) return;
          final seen = roles.putIfAbsent(r, () => {});
          seen[hex] = (seen[hex] ?? 0) + 1;
        }

        for (final m in namedColor.allMatches(text)) {
          role(m.group(1)!, '#${m.group(2)!.toUpperCase()}');
        }
        for (final m in namedSwatch.allMatches(text)) {
          final hex = _materialColors[m.group(2)!];
          if (hex != null) role(m.group(1)!, hex);
        }
        if (pkg == name) {
          if (text.contains("'package:material_ui/")) materialUi = true;
          for (final m in screen.allMatches(text)) {
            screens.add((m.group(1)!, 'package:$name/$rel'));
          }
        }
        final t = AppThemeRef.find(text, 'package:$pkg/$rel');
        if (t != null) themes.add(t);
      }
    }
    if (!deps.contains('material_ui')) materialUi = false;
    final colors = counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    screens.sort((a, b) => a.$1.compareTo(b.$1));
    final lib = Directory('${project.root.path}/lib');
    return AppSurvey(
      name: name,
      fonts: fonts,
      colors: colors.take(12).toList(),
      named: {
        for (final MapEntry(:key, :value) in roles.entries)
          // The commonest value the role is given; the first seen on a tie
          // (a light theme is usually written before its dark one).
          key: value.entries.reduce((a, b) => b.value > a.value ? b : a).key,
      },
      screens: screens,
      state: state,
      riverpod: deps.contains('hooks_riverpod')
          ? 'hooks_riverpod'
          : 'flutter_riverpod',
      materialUi: materialUi,
      home: lib.existsSync() ? AppHome.find(lib, name) : null,
      theme:
          AppThemeRef.best(themes) ??
          (lib.existsSync() ? AppThemeRef.inMain(lib) : null),
    );
  }

  /// The packages [pubspec] (the app's, in [root]) takes by a relative
  /// path, by name, with their folders.
  static List<(String, Directory)> _pathPackages(
    Directory root,
    Object? pubspec,
  ) {
    if (pubspec is! YamlMap) return const [];
    final out = <(String, Directory)>[];
    final deps = pubspec['dependencies'];
    if (deps is! YamlMap) return out;
    for (final e in deps.entries) {
      final spec = e.value;
      if (spec is! YamlMap || spec['path'] is! String) continue;
      final path = spec['path'] as String;
      final dir = Directory(
        path.startsWith('/') ? path : '${root.path}/$path',
      ).absolute;
      if (!File('${dir.path}/pubspec.yaml').existsSync()) continue;
      out.add(('${e.key}', dir));
    }
    return out;
  }

  static List<String> _fontFamilies(Directory dir) {
    final f = File('${dir.path}/pubspec.yaml');
    if (!f.existsSync()) return const [];
    final doc = loadYaml(f.readAsStringSync());
    if (doc is! YamlMap) return const [];
    final flutter = doc['flutter'];
    if (flutter is! YamlMap || flutter['fonts'] is! YamlList) return const [];
    return [
      for (final font in flutter['fonts'] as YamlList)
        if (font is YamlMap && font['family'] != null) '${font['family']}',
    ];
  }

  /// The role a colour named [label] plays, or null.
  static String? _roleOf(String label) {
    final l = label.toLowerCase();
    const accent = {
      'accent',
      'accentcolor',
      'primary',
      'primarycolor',
      'seed',
      'seedcolor',
      'primaryswatch',
      'brand',
      'brandcolor',
    };
    const ink = {
      'ink',
      'onsurface',
      'onbackground',
      'text',
      'textcolor',
      'textprimary',
      'foreground',
    };
    const paper = {
      'bg',
      'background',
      'backgroundcolor',
      'page',
      'paper',
      'surface',
      'scaffold',
      'scaffoldbackgroundcolor',
    };
    if (accent.contains(l)) return 'accent';
    if (ink.contains(l)) return 'ink';
    if (paper.contains(l)) return 'paper';
    return null;
  }

  /// Material's swatches at 500, for a `seedColor: Colors.teal`.
  static const _materialColors = {
    'red': '#F44336',
    'pink': '#E91E63',
    'purple': '#9C27B0',
    'deepPurple': '#673AB7',
    'indigo': '#3F51B5',
    'blue': '#2196F3',
    'lightBlue': '#03A9F4',
    'cyan': '#00BCD4',
    'teal': '#009688',
    'green': '#4CAF50',
    'lightGreen': '#8BC34A',
    'lime': '#CDDC39',
    'yellow': '#FFEB3B',
    'amber': '#FFC107',
    'orange': '#FF9800',
    'deepOrange': '#FF5722',
    'brown': '#795548',
    'blueGrey': '#607D8B',
  };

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

  /// The ink: the colour named so, else the darkest of the common ones.
  String get ink =>
      named['ink'] ??
      (colors.isEmpty
          ? '#111111'
          : colors.reduce((a, b) => _luma(a) <= _luma(b) ? a : b));

  /// The paper: the colour named so, else the lightest.
  String get paper =>
      named['paper'] ??
      (colors.isEmpty
          ? '#F5F5F5'
          : colors.reduce((a, b) => _luma(a) >= _luma(b) ? a : b));

  /// The accent: the colour named so, else the most colourful.
  String get accent =>
      named['accent'] ??
      (colors.isEmpty
          ? '#FF6B00'
          : colors.reduce((a, b) => _chroma(a) >= _chroma(b) ? a : b));

  /// Whether a colour was read from its name rather than guessed.
  bool isNamed(String role) => named.containsKey(role);
}

/// The app's theme, as a kit and a host can name it.
class AppThemeRef {
  /// How Dart writes it: `AppTheme.light`, or main.dart's `ThemeData(…)`.
  final String expression;

  /// The library to import for it; null when [expression] is made of
  /// Flutter's own names.
  final String? import;

  /// The class to `show` from [import].
  final String? type;

  /// A theme.
  const AppThemeRef({required this.expression, this.import, this.type});

  /// The first public `static ThemeData` of a public class in [text] (the
  /// library [import]), the one named `light` when there are several.
  static AppThemeRef? find(String text, String import) {
    final member = RegExp(
      r'static\s+(?:final\s+|const\s+)?ThemeData\s+(?:get\s+)?([a-zA-Z]\w*)',
    );
    final classes = RegExp(r'\bclass\s+(\w+)');
    AppThemeRef? first;
    for (final m in member.allMatches(text)) {
      String? owner;
      for (final c in classes.allMatches(text.substring(0, m.start))) {
        owner = c.group(1);
      }
      if (owner == null || owner.startsWith('_')) continue;
      final ref = AppThemeRef(
        expression: '$owner.${m.group(1)}',
        import: import,
        type: owner,
      );
      if (m.group(1)!.toLowerCase() == 'light') return ref;
      first ??= ref;
    }
    return first;
  }

  /// The likeliest of [found] to be the app's light theme: a `light` of a
  /// class named for a theme first.
  static AppThemeRef? best(List<AppThemeRef> found) {
    int score(AppThemeRef t) =>
        (t.expression.toLowerCase().endsWith('.light') ? 2 : 0) +
        ((t.type ?? '').contains('Theme') ? 1 : 0);
    AppThemeRef? best;
    for (final t in found) {
      if (best == null || score(t) > score(best)) best = t;
    }
    return best;
  }

  /// The `theme:` lib/main.dart gives its `MaterialApp`, when it is a
  /// `ThemeData(…)` made of Flutter's own names and literals alone (as
  /// `flutter create` writes it).
  static AppThemeRef? inMain(Directory lib) {
    final main = File('${lib.path}/main.dart');
    if (!main.existsSync()) return null;
    final text = main.readAsStringSync().replaceAll(
      RegExp(r'^\s*//.*$', multiLine: true),
      '',
    );
    final m = RegExp(r'\btheme:\s*(ThemeData)\s*\(').firstMatch(text);
    if (m == null) return null;
    final close = AppHome._closing(text, m.end - 1);
    if (close == null) return null;
    final raw = text.substring(m.start, close + 1);
    // A remark at a line's end would swallow the rest once joined.
    if (raw.contains('//') || raw.contains('/*')) return null;
    final expression = text
        .substring(m.start + m.group(0)!.indexOf('ThemeData'), close + 1)
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll('( ', '(')
        .replaceAll(RegExp(r',?\s*\)'), ')');
    const flutter = {
      'ThemeData',
      'ColorScheme',
      'Colors',
      'Color',
      'Brightness',
      'true',
      'false',
      'null',
      'const',
    };
    final bare = expression
        .replaceAll(RegExp(r"'(?:[^'\\]|\\.)*'"), "''")
        .replaceAll(RegExp(r'"(?:[^"\\]|\\.)*"'), "''");
    for (final id in RegExp(
      r'(\.)?\b([A-Za-z_]\w*)\b(\s*:)?',
    ).allMatches(bare)) {
      // A member (`.fromSeed`, `Colors.teal`) or a named argument.
      if (id.group(1) != null || id.group(3) != null) continue;
      if (!flutter.contains(id.group(2))) return null;
    }
    return AppThemeRef(expression: expression);
  }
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

/// [text], an `app_reels/reel.yaml`, with `lane:` set to [lane] (added
/// after the file's own lines when it has none); null when it says
/// [lane] already. Every other line is kept as it is.
String? withReelLane(String text, String lane) {
  final doc = loadYaml(text);
  if (doc is YamlMap && doc['lane'] == lane) return null;
  if (doc is YamlMap && doc.containsKey('lane')) {
    return (YamlEditor(text)..update(['lane'], lane)).toString();
  }
  return '${text.isEmpty || text.endsWith('\n') ? text : '$text\n'}'
      '# The lane every film command takes (`--lane` wins).\n'
      'lane: $lane\n';
}

/// Writes `app_reels/` for [project]. Existing files are kept unless
/// [force] is set. Returns the files written.
List<String> initReels(Project project, {bool force = false}) {
  final s = AppSurvey.of(project);
  final ffmpeg = _which('ffmpeg') ?? 'ffmpeg';
  final files = <String, String>{
    'reel.yaml': _reelYaml(s, ffmpeg),
    'host.dart': hostTemplate(s),
    'kit.dart': kitTemplate(s),
    'render_test.dart': _renderTest(s),
    'REELS.md': _guide(s),
    // The studio's scratch reel: a beat, the intro or the outro on its own.
    '.gitignore': 'out/\nsound/\nspecs/_beat.json\n',
    'shots/.gitkeep': '',
    'music/.gitkeep': '',
    'specs/.gitkeep': '',
    'cuts/.gitkeep': '',
    'voice/.gitkeep': '',
    'scenes/.gitkeep': '',
  };
  final written = <String>[];
  for (final MapEntry(:key, :value) in files.entries) {
    final file = File('${project.reels}/$key');
    if (file.existsSync() && !force) continue;
    // A folder already in use needs no placeholder.
    if (key.endsWith('/.gitkeep') &&
        file.parent.existsSync() &&
        file.parent.listSync().isNotEmpty &&
        !force) {
      continue;
    }
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(value);
    written.add('app_reels/$key');
  }
  // BlaqReel's own launchers, kept up to date whatever [force] says.
  for (final name in writeLaunchers(project.reels)) {
    written.add('app_reels/$name');
  }
  return written;
}

/// What `init` prints after it has set [s]'s app up: the next steps, a
/// line each, for the `.reel` flow (where the film package was set up,
/// [mac]: a Mac or Linux) or for the older JSON reels elsewhere. [editor]
/// is whether the Mac editor can open here; [staged] is whether the kit
/// stages a screen yet.
List<String> nextSteps(
  AppSurvey s, {
  required bool mac,
  bool editor = true,
  required bool staged,
}) {
  if (!mac) {
    return [
      'Next (no film package here, so no 3D renderer):',
      '  1. app_reels/host.dart: the app\'s theme and demo data, no backend.',
      '  2. app_reels/kit.dart: stage the screens a film shows.',
      '  3. Write a film in app_reels/shots/<film>.reel and check it: '
          '`dart run blaq_reel lsp --check app_reels/shots/<film>.reel`.',
      '  Render it on a Mac or on Linux (`dart run blaq_reel render '
          '<film.reel>`), or use the older JSON reels here (reference.md → '
          'Older JSON reels).',
    ];
  }
  return [
    'Next:',
    '  1. app_reels/host.dart: the app\'s theme and demo data, no backend '
        '(take them from its widget tests or screenshot set-up).',
    '  2. app_reels/kit.dart: ${staged ? 'check the staged home, and stage' : 'stage'} '
        "the screens a film shows ('<id>': ReelScreen(TheScreen(), label: '…')).",
    '  3. dart run blaq_reel doctor',
    '  4. dart run blaq_reel stills app_reels/shots/first.reel   '
        '(builds the film the first time: a minute or so), then open its '
        'contact.png',
    '  5. Write app_reels/shots/<film>.reel; '
        '`dart run blaq_reel render app_reels/shots/<film>.reel` makes the MP4.',
    if (editor)
      '  To adjust by hand: dart run blaq_reel edit app_reels/shots/<film>.reel'
    else
      '  The editor, to adjust by hand, opens on a Mac; here the frames are '
          "drawn on the CPU (Flutter's runner has its own software GPU): "
          'slower, the same film.',
  ];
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
  String note(String role) =>
      s.isNamed(role) ? ' # named $role in the source' : '';
  return '''
# BlaqReel: ${s.name}'s promo reels. See REELS.md.
name: ${s.name}
fps: 30
format: vertical # vertical 1080x1920 · wide 1920x1080 · square · portrait 4:5
out: app_reels/out
# The FFmpeg every render uses, the Mac app's too (\$BLAQ_REEL_FFMPEG wins).
ffmpeg: $ffmpeg
music: pad # a synthesized placeholder; point at a track in app_reels/music/
sound: app_reels/sound

brand:
  # Read from the colours lib/ uses: check them.
  ink: "${s.ink}"${note('ink')}
  accent: "${s.accent}"${note('accent')}
  paper: "${s.paper}"${note('paper')}
  # Other common colours: ${s.colors.join(', ')}
  fonts:
    # A font in a package is "packages/<package>/<family>".
    display: $display
    text: $text
''';
}

/// The imports a host or kit for [s] draws Material from.
String _materialImport(AppSurvey s) => s.materialUi
    ? "import 'package:material_ui/material_ui.dart';\n"
    : "import 'package:flutter/material.dart';\n";

String _themeImport(AppThemeRef? t) =>
    t?.import == null ? '' : "import '${t!.import}' show ${t.type};\n";

/// `app_reels/host.dart` for [s]: the Mac path's host (a `prepare`, the
/// screen on a transparent `Material`, the app's theme), with
/// `package:material_ui` and its compatibility bridge for an app that
/// draws with it.
String hostTemplate(AppSurvey s) {
  final theme = s.theme;
  // The MaterialApp, its lines indented by [pad] (where it sits in wrap).
  String app(String pad) {
    final themeLine = theme == null
        ? "$pad  // TODO: the app's theme, as its MaterialApp has it.\n"
        : s.materialUi
        ? '$pad  theme: steadyInk(${theme.expression}),\n'
        : '$pad  theme: ${theme.expression},\n';
    final screen = s.materialUi
        ? '$pad  // ignore: deprecated_member_use\n'
              '$pad  home: MaterialUiCompatibilityBridge(\n'
              '$pad    child: Material(type: MaterialType.transparency, child: screen),\n'
              '$pad  ),\n'
        : '$pad  home: Material(type: MaterialType.transparency, child: screen),\n';
    return 'MaterialApp(\n'
        '$pad  debugShowCheckedModeBanner: false,\n'
        '$themeLine'
        "$pad  // A film in another language sets the device's language: give\n"
        "$pad  // this the app's localizationsDelegates and supportedLocales, as\n"
        '$pad  // main.dart does (an app fixed to one language: locale: reelLocale).\n'
        '$screen'
        '$pad)';
  }

  final wrap = switch (s.state) {
    'riverpod' =>
      '''
  wrap: (screen) => ProviderScope(
    // TODO: the overrides the app's widget tests use for demo data, so
    // nothing reaches a server, a database or a platform plugin.
    overrides: const [],
    child: ${app('    ')},
  ),''',
    'bloc' =>
      '''
  wrap: (screen) => MultiRepositoryProvider(
    // TODO: fake repositories with demo data, as the app's widget tests
    // have them.
    providers: const [],
    child: ${app('    ')},
  ),''',
    'get_it' =>
      '''
  // TODO: register fakes with demo data in GetIt in prepare, as the app's
  // widget tests do.
  wrap: (screen) => ${app('  ')},''',
    _ =>
      '''
  wrap: (screen) => ${app('  ')},''',
  };
  final imports = switch (s.state) {
    'riverpod' => "import 'package:${s.riverpod}/${s.riverpod}.dart';\n",
    'bloc' => "import 'package:flutter_bloc/flutter_bloc.dart';\n",
    _ => '',
  };
  return '''
// BlaqReel's one adapter for ${s.name}: given a screen, return it drawn the
// way the app draws it (its theme, its fonts, demo data) with no backend.
// The app's widget tests, golden tests or store-screenshot set-up already
// do this: take the fakes from there. If this imports them (test/…,
// mocktail), run `dart run blaq_reel init` again: it adds those packages to
// app_reels/editor/.
${([_materialImport(s), imports, _themeImport(theme), "import 'package:blaq_reel/blaq_reel.dart';\n"]..sort()).join()}
${s.materialUi ? _steadyInkTemplate : ''}final host = ReelHost(
$wrap
  // Runs once in the Mac editor and renderer, before anything is drawn:
  // whatever the screens need first (fakes registered, a clock pinned,
  // pictures put in the image cache, a gate the test harness opens). The
  // fonts the app's pubspec declares load by themselves there. For the
  // app's plugins, `dart run blaq_reel fakes` writes stand-ins into
  // fakes.dart: import it and call `reelFakes()` here.
  prepare: () async {},
);
''';
}

/// What a material_ui host adds so a tap's ink repeats: BlaqReel makes
/// Flutter's own sparkle steady by itself, but material_ui draws with its
/// own copy, which BlaqReel cannot reach.
const _steadyInkTemplate = '''
// Material's sparkle ink seeds each tap from a random number outside a
// debug build, so a render would not repeat: the same sparkle from a fixed
// seed. Any other ink is left as the app draws it.
ThemeData steadyInk(ThemeData theme) =>
    identical(theme.splashFactory, InkSparkle.splashFactory)
    ? theme.copyWith(
        splashFactory: InkSparkle.constantTurbulenceSeedSplashFactory,
      )
    : theme;

''';

String _renderTest(AppSurvey s) => '''
// The older renderer (JSON reels in specs/, Dart reels in cuts/), run
// inside `flutter test`. Outside test/, so the app's own `flutter test` run
// never picks it up. A film in shots/*.reel never comes here: it renders
// in the app's own build (`dart run blaq_reel render app_reels/shots/<film>.reel`).
//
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

/// `app_reels/kit.dart` for [s]: the app's home staged when main.dart
/// names one a kit can make (else nothing staged), its fonts as the
/// film's type, its theme as the palette.
String kitTemplate(AppSurvey s) {
  final home = s.home;
  final theme = s.theme;
  final screens = home == null
      ? '''
  // The screens a film shows, by id (a .reel's `phone <id>`), each in the
  // demo state it needs (a ProviderScope with its own overrides, a
  // fixture id):
  //   'home': ReelScreen(HomeScreen(), label: 'Home'),
  screens: {},'''
      : '''
  // The screens a film shows, by id (a .reel's `phone <id>`), each in the
  // demo state it needs (a ProviderScope with its own overrides, a
  // fixture id). The app's home, as lib/main.dart makes it, to start from.
  screens: {
    'home': ${home.isConst ? 'const ' : ''}ReelScreen(
      ${home.expression},
      label: 'Home',
    ),
  },''';
  final type = s.fonts.isEmpty
      ? '''
  // The app's faces for titles, words and captions (else BlaqReel's Anton):
  // type: ReelType(headline: ReelFace('Display'), body: ReelFace('Text')),'''
      : '''
  // The app's faces for titles, words and captions, from its pubspecs:
  // check which is the display face.
  type: const ReelType(
    headline: ReelFace('${s.fonts.first}'),
    body: ReelFace('${s.fonts.length > 1 ? s.fonts[1] : s.fonts.first}'),
  ),''';
  final String palette;
  if (theme == null) {
    palette = '''
  // The app's colours, which every ground takes its own from. Null uses
  // reel.yaml's brand; better, the app's real tokens:
  // ReelPalette.fromTokens(page:, card:, ink:, inkSoft:, accent:, onAccent:)
  palette: null,''';
  } else if (s.materialUi) {
    palette = '''
  // The app's colours, which every ground takes its own from. A
  // material_ui theme is not package:flutter's ThemeData, which
  // ReelPalette.fromTheme takes, so its colours go in one by one.
  palette: ReelPalette.fromTokens(
    page: _theme.scaffoldBackgroundColor,
    card: _theme.colorScheme.surfaceContainerLowest,
    ink: _theme.colorScheme.onSurface,
    inkSoft: _theme.colorScheme.onSurfaceVariant,
    accent: _theme.colorScheme.primary,
    onAccent: _theme.colorScheme.onPrimary,
  ),''';
  } else {
    palette = '''
  // The app's colours, which every ground takes its own from.
  palette: ReelPalette.fromTheme(_theme),''';
  }
  final imports = [
    if (home != null) "import '${home.import}' show ${home.type};\n",
    if (theme != null && theme.import == null) _materialImport(s),
    if (theme != null && theme.import != null) _themeImport(theme),
  ]..sort();
  return '''
// What a film can use: ${s.name}'s screens, its type, its colours, its logos
// and its web address.
${([...imports, "import 'package:blaq_reel/blaq_reel.dart';\n"]..sort()).join()}
final kit = ReelKit(
$screens
$type
$palette
  // The app's logos, built from the clock so they animate:
  // 'mark': (t, color) => AppMark(color: color),
  logos: {},
  // The app's own icons, for a film's `icon <name>` (never a stock set):
  // 'spark': (color) => AppIcon(AppIcons.spark, color: color),
  icons: {},
  // The app's web address, on an end card.
  url: null,
);
${theme == null ? '' : '\nfinal _theme = ${theme.expression};\n'}''';
}

String _guide(AppSurvey s) =>
    '''
# Films of ${s.name}

Promo videos made from ${s.name}'s real screens by
[BlaqReel](https://github.com/Creative-Blaq-Studios/blaqreel): the app's
widgets, live, on a 3D phone, rendered by a Mac build of the app. Nothing
here ships in the app.

## A film, from the terminal (from the app's root)

1. `app_reels/host.dart` draws any screen the way the app does, with demo
   data and no backend. State management found: **${s.state}**.
2. `app_reels/kit.dart` stages the screens a film shows, by id.
3. `dart run blaq_reel doctor` says what is missing, each with its fix.
4. A film is a scene script, `app_reels/shots/<film>.reel`.
   `dart run blaq_reel lsp --check app_reels/shots/<film>.reel` checks it.
5. `dart run blaq_reel stills app_reels/shots/<film>.reel` draws stills and
   a contact sheet (`app_reels/out/stills/<film>/contact.png`). The first
   run builds the Mac app (minutes); later runs rebuild only when the Dart
   changed.
6. `dart run blaq_reel render app_reels/shots/<film>.reel` makes the MP4
   (`app_reels/out/render/<film>/<film>.mp4`).
7. `dart run blaq_reel export app_reels/shots/<film>.reel --lock machine`
   makes what the film's `export` block lists (other shapes, scene clips,
   see-through layers).
8. `dart run blaq_reel edit app_reels/shots/<film>.reel` opens the film in
   the Mac editor, to adjust it by hand.

`dart run blaq_reel repeat app_reels/shots/<film>.reel --runs 2 --lock machine`
renders it twice and fails if any frame differs.

## Files

- `reel.yaml`: FFmpeg, brand colours and faces, and the older reels' settings.
- `host.dart`: how a screen is drawn: theme, fonts, demo data, no backend.
- `kit.dart`: the screens a film can show, the type, palette, logos and address.
- `shots/`: the films, one `.reel` each; `first.reel` is the starter.
- `music/`: tracks for films (commit them; `sound/` is generated and ignored).
- `editor/`: on a Mac, the package the editor and the 3D renderer are built
  from (its own pubspec and macOS target, so the app's stay as they are);
  `editor_main.dart` is its launcher.
- `out/`, `sound/`: generated; git-ignored.
- `render_test.dart`, `specs/`, `cuts/`, `scenes/`, `voice/`: the older JSON
  and Dart reels, rendered inside `flutter test` with a 2D phone.

## Screens in lib/

${s.screens.isEmpty ? '_None found._' : s.screens.map((e) => '- `${e.$1}`, `${e.$2}`').join('\n')}

## Older JSON reels

A reel can also be a JSON spec in `specs/` (made in the browser studio,
`dart run blaq_reel studio`) or Dart in `cuts/`, rendered inside
`flutter test` with a 2D phone: `dart run blaq_reel render <name>`. That
path works off a Mac too. BlaqReel's `skill/blaq-reel/reference.md` →
Older JSON reels has the rest.
''';
