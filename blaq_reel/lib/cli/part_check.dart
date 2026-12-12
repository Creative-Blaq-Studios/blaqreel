// Whether the screen a part is lifted from builds the part's widget, read
// from the app's code with patterns: nothing is built or launched. `lsp
// --check` and `review` run it, so a part that would match no widget is
// caught before a render draws the film without it (the render's own
// warning comes only after the frames are drawn).
//
// A screen's code is the file that declares the widget the kit stages for
// it, and every file of the app's own packages that file reaches through
// its imports. A part's type is built there when one of them calls its
// constructor (`SayItRow(`, `const SayItRow(`, `SayItRow.compact(`)
// outside the class's own declaration. Packages from pub and the SDK are
// not read: a widget only they build is not seen, so a type the app never
// mentions is something to look at, not an error.
import 'dart:convert';
import 'dart:io';

import '../reel_script.dart';
import 'app_screens.dart' show balanced, classOf, isScreenFile, staticMethodsOf;

/// A part whose screen, as far as the app's code says, does not build it.
class PartMiss {
  /// A miss.
  const PartMiss({
    required this.at,
    required this.scene,
    required this.screen,
    required this.type,
    this.widget,
    this.builtIn,
  });

  /// Where the part's type is written in the script (an offset).
  final int at;

  /// The scene it is in, by name.
  final String scene;

  /// The kit's id of the screen the part's phone shows.
  final String screen;

  /// The part's widget type, as written.
  final String type;

  /// The widget the kit stages for [screen], when it was found.
  final String? widget;

  /// A file of the app (from its folder) that builds [type], when one
  /// does: the screen to show it on instead.
  final String? builtIn;

  /// Whether the app builds the type somewhere else, so the part is surely
  /// on the wrong screen (else the type may be one only a package builds).
  bool get elsewhere => builtIn != null;

  /// What is wrong, and what to do.
  String get message {
    final on = 'the screen “$screen”${widget == null ? '' : ' ($widget)'}';
    return elsewhere
        ? 'scene "$scene": part $type is not built by $on, so it would '
              'match no widget and be left out of the film; $builtIn builds '
              'it. Lift it from a phone showing that screen, or name a part '
              'this one builds (`dart run blaq_reel screens $screen` lists '
              'them)'
        : 'scene "$scene": part $type: nothing in the app\'s code builds '
              '$type, so on $on it would likely match no widget. Check the '
              'name against `dart run blaq_reel screens $screen` (a widget '
              "built only inside a package's own widget is not seen here)";
  }
}

/// The parts in [doc] whose screen does not build them, read from the app
/// at [appRoot]. None when the app has no kit, or a screen's widget is
/// not found in its code (nothing can be said then).
List<PartMiss> unbuiltParts(String appRoot, ScriptDoc doc) {
  final kit = File('$appRoot/app_reels/kit.dart');
  if (doc.root == null || !kit.existsSync()) return const [];
  final code = _AppCode(appRoot);
  final staged = code.kitScreens(kit.readAsStringSync());
  final out = <PartMiss>[];
  final reached = <String, List<String>?>{};
  void walk(ScriptLine l, String scene, String? screen) {
    if (l.form.id == 'scene') scene = '${l.values['name'] ?? ''}';
    if (l.form.id == 'phone') screen = l.values['screen'] as String?;
    final type = l.values['type'];
    if (l.form.id == 'part' && screen != null && type is String) {
      final widgets = staged[screen];
      if (widgets != null && widgets.isNotEmpty) {
        final texts = reached.putIfAbsent(
          screen,
          () => code.reachedFrom(widgets),
        );
        final statics = code.staticsOf(type);
        if (texts != null &&
            !texts.any((t) => builds(t, type, statics: statics))) {
          out.add(
            PartMiss(
              at: (l.spans['type'] ?? l.span).start,
              scene: scene,
              screen: screen,
              type: type,
              widget: widgets.join(', '),
              builtIn: code.builtIn(type),
            ),
          );
        }
      }
    }
    for (final c in l.children) {
      walk(c, scene, screen);
    }
  }

  walk(doc.root!, '', null);
  return out;
}

/// Whether [text] calls [type]'s constructor outside the class's own
/// declaration (where its constructors are declared, not called).
/// [statics] are the class's static methods: `SayItSummary.word(…)` calls
/// one, and builds nothing.
bool builds(String text, String type, {Set<String> statics = const {}}) {
  var t = text.replaceAll(RegExp(r'//.*$', multiLine: true), '');
  final own = classOf(type).firstMatch(t);
  if (own != null) {
    final brace = t.indexOf('{', own.end);
    if (brace > 0) {
      final body = balanced(t, brace);
      t = t.replaceRange(own.start, brace + body.length, '');
    }
  }
  return RegExp(
    r'(?<![\w.$])(?:const\s+|new\s+)?' +
        RegExp.escape(type) +
        r'(?:<[^>()]*>)?(?:\.(\w+))?\s*\(',
  ).allMatches(t).any((m) => !statics.contains(m.group(1)));
}

/// Folders a screen's widgets are not in: other screens (a screen that
/// opens another imports it), and what feeds a screen rather than draws it.
final _feeds = RegExp(
  r'/(?:controllers?|repositor(?:y|ies)|services?|models?|data|providers?|'
  r'api)/',
);

bool _notDrawn(String path) => isScreenFile(path) || _feeds.hasMatch(path);

/// The app's own code, read as it is asked for.
class _AppCode {
  _AppCode(String root)
    : appRoot = Directory(root).absolute.path,
      packages = _localPackages(root);

  /// The app's folder, absolute.
  final String appRoot;

  /// Each of the app's own packages (the app and the ones beside it, not
  /// pub's or the SDK's) by name: its `lib/` folder.
  final Map<String, String> packages;

  final _texts = <String, String?>{};

  String? _read(String path) => _texts.putIfAbsent(path, () {
    try {
      return File(path).readAsStringSync();
    } on FileSystemException {
      return null;
    }
  });

  /// Each screen the kit stages, by id: the app's widgets its entry builds
  /// (`'say-it': const ReelScreen(SayItScreen(), …)` gives SayItScreen).
  Map<String, List<String>> kitScreens(String kit) {
    final text = kit.replaceAll(RegExp(r'^\s*//.*$', multiLine: true), '');
    final entry = RegExp(
      r'''['"]([^'"\s]+)['"]\s*:\s*(?:const\s+)?ReelScreen\s*\(''',
    );
    final made = RegExp(r'(?<![\w.$])([A-Z]\w*)(?:<[^>()]*>)?(?:\.\w+)?\s*\(');
    final out = <String, List<String>>{};
    for (final m in entry.allMatches(text)) {
      final next = entry.firstMatch(text.substring(m.end));
      final body = text.substring(
        m.end,
        next == null ? text.length : m.end + next.start,
      );
      out[m.group(1)!] = [
        for (final w in made.allMatches(body))
          if (w.group(1) != 'ReelScreen') w.group(1)!,
      ];
    }
    _kitImports = _imports(kit, '$appRoot/app_reels/kit.dart');
    return out;
  }

  List<String> _kitImports = const [];

  /// The texts of the files that declare [widgets] and of every file of
  /// the app's own packages they reach; null when none of [widgets] is
  /// declared there.
  List<String>? reachedFrom(List<String> widgets) {
    final starts = <String>{};
    final seen = <String>{};
    final queue = [..._kitImports];
    // The files the kit's imports reach, until each widget is found.
    final want = {...widgets};
    while (queue.isNotEmpty && want.isNotEmpty) {
      final path = queue.removeLast();
      if (!seen.add(path)) continue;
      final text = _read(path);
      if (text == null) continue;
      for (final w in [...want]) {
        if (classOf(w).hasMatch(text)) {
          starts.add(path);
          want.remove(w);
        }
      }
      queue.addAll(_imports(text, path));
    }
    if (starts.isEmpty) return null;
    final texts = <String>[];
    final done = <String>{};
    final more = [...starts];
    while (more.isNotEmpty) {
      final path = more.removeLast();
      if (!done.add(path)) continue;
      if (!starts.contains(path) && _notDrawn(path)) continue;
      final text = _read(path);
      if (text == null) continue;
      texts.add(text);
      more.addAll(_imports(text, path));
    }
    return texts;
  }

  final _statics = <String, Set<String>>{};

  /// The static methods of the class [type], from the file that declares
  /// it among those read so far or the app's own; empty when not found.
  Set<String> staticsOf(String type) => _statics.putIfAbsent(type, () {
    for (final text in [
      ..._texts.values,
      for (final f in _appFiles()) _read(f.path),
    ]) {
      if (text == null || !text.contains(type)) continue;
      if (classOf(type).hasMatch(text)) return staticMethodsOf(text, type);
    }
    return const {};
  });

  List<File>? _files;

  List<File> _appFiles() {
    final lib = Directory('$appRoot/lib');
    return _files ??= !lib.existsSync()
        ? const []
        : (lib
              .listSync(recursive: true, followLinks: false)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart'))
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path)));
  }

  /// The first file of the app itself that builds [type], from the app's
  /// folder; null when none does.
  String? builtIn(String type) {
    final statics = staticsOf(type);
    for (final f in _appFiles()) {
      final text = _read(f.path);
      if (text != null &&
          text.contains(type) &&
          builds(text, type, statics: statics)) {
        return f.path.substring(appRoot.length + 1);
      }
    }
    return null;
  }

  /// The files of the app's own packages that [text] (the file at [path])
  /// imports, exports or takes parts from.
  List<String> _imports(String text, String path) {
    final out = <String>[];
    for (final m in RegExp(
      r'''^\s*(?:import|export|part)\s+['"]([^'"]+)['"]''',
      multiLine: true,
    ).allMatches(text)) {
      final uri = m.group(1)!;
      if (uri.startsWith('package:')) {
        final rest = uri.substring('package:'.length);
        final slash = rest.indexOf('/');
        if (slash < 0) continue;
        final lib = packages[rest.substring(0, slash)];
        if (lib != null) out.add('$lib/${rest.substring(slash + 1)}');
      } else if (!uri.contains(':')) {
        out.add(
          File(
            '${File(path).parent.path}/$uri',
          ).absolute.uri.normalizePath().toFilePath(),
        );
      }
    }
    return out;
  }
}

/// The app's own packages by name, each its `lib/` folder: from the
/// package config at [appRoot] or a folder above it (a workspace's),
/// leaving out pub's cache, the Flutter SDK's packages and BlaqReel. With
/// no config, the app's own `lib/`.
Map<String, String> _localPackages(String appRoot) {
  var dir = Directory(appRoot).absolute;
  for (var up = 0; up < 4; up++) {
    final config = File('${dir.path}/.dart_tool/package_config.json');
    if (config.existsSync()) {
      try {
        final json =
            jsonDecode(config.readAsStringSync()) as Map<String, Object?>;
        final out = <String, String>{};
        final base = Uri.directory('${dir.path}/.dart_tool');
        for (final p
            in (json['packages'] as List).cast<Map<String, Object?>>()) {
          final name = p['name'] as String;
          // A root is a folder, written with or without its last slash.
          final rootUri = p['rootUri'] as String;
          final root = base.resolve(
            rootUri.endsWith('/') ? rootUri : '$rootUri/',
          );
          if (root.scheme != 'file' || name == 'blaq_reel') continue;
          final path = root.toFilePath();
          if (path.contains('/.pub-cache/') ||
              path.contains('/hosted/') ||
              path.contains('/git/') ||
              Directory('$path/../../bin/cache').existsSync()) {
            continue;
          }
          final lib = root
              .resolve(p['packageUri'] as String? ?? 'lib/')
              .toFilePath();
          out[name] = lib.endsWith('/')
              ? lib.substring(0, lib.length - 1)
              : lib;
        }
        return out;
      } on Object {
        break;
      }
    }
    if (dir.parent.path == dir.path) break;
    dir = dir.parent;
  }
  final name = RegExp(
    r'^name:\s*(\w+)',
    multiLine: true,
  ).firstMatch(_readOr('$appRoot/pubspec.yaml'))?.group(1);
  return {?name: '${Directory(appRoot).absolute.path}/lib'};
}

String _readOr(String path) {
  try {
    return File(path).readAsStringSync();
  } on FileSystemException {
    return '';
  }
}
