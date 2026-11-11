// The Mac editor's own package, `app_reels/editor/`: what `blaq_reel init`
// sets up so the editor and the 3D renderer build, and what `doctor` checks
// of it.
//
// Why a package of its own: flutter_scene's shaders are assets of
// flutter_scene, and Flutter bundles a package's assets into an app only
// when the package is a regular dependency (a dev dependency's assets are
// left out of every build but `flutter test`). With blaq_reel in the app's
// own `dependencies`, every release of the app (iOS, Android, all of them)
// would carry the 3D engine's shaders. So the editor is built from a small
// package that depends on the app (by path) and on blaq_reel, with its own
// macOS target, and the app's pubspec and platforms stay as they are. The
// app's own assets and fonts are listed again in the editor's pubspec,
// through links to the app's folders, so `Image.asset('assets/x.png')` and
// `fontFamily: 'Anton'` find them under the same names.
import 'dart:convert';
import 'dart:io';

import 'package:yaml/yaml.dart';
import 'package:yaml_edit/yaml_edit.dart';

import '../reel_script.dart';
import 'app_fakes.dart';
import 'project.dart';
import 'repeat.dart' show editorPackage;

/// Runs a program and returns what it did: [Process.run], or a fake in
/// tests.
typedef RunProcess =
    Future<ProcessResult> Function(
      String executable,
      List<String> arguments, {
      String? workingDirectory,
    });

Future<ProcessResult> _run(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
}) => Process.run(executable, arguments, workingDirectory: workingDirectory);

String get _flutter => Platform.environment['FLUTTER'] ?? 'flutter';

/// The launcher, against the app's folder.
const editorLauncher = 'app_reels/editor_main.dart';

/// The scene a new project starts from, against the app's folder.
const starterShot = 'app_reels/shots/first.reel';

/// What the app's pubspec says that the editor's package needs to follow.
class AppPubspec {
  /// The app at [root].
  AppPubspec(this.root) {
    final doc = loadYaml(File('${root.path}/pubspec.yaml').readAsStringSync());
    yaml = doc is YamlMap ? doc : YamlMap();
  }

  /// The app's folder.
  final Directory root;

  /// Its pubspec, read.
  late final YamlMap yaml;

  /// The app's package name.
  String get name => '${yaml['name'] ?? 'app'}';

  /// The editor package's name.
  String get editorName => '${name}_reels';

  /// Its SDK constraint, or null.
  String? get sdk => switch (yaml['environment']) {
    final YamlMap env when env['sdk'] != null => '${env['sdk']}',
    _ => null,
  };

  Map<String, Object?> _section(String key) => switch (yaml[key]) {
    final YamlMap m => _plain(m) as Map<String, Object?>,
    _ => const {},
  };

  /// `dependencies`, as plain values.
  Map<String, Object?> get dependencies => _section('dependencies');

  /// `dev_dependencies`, as plain values.
  Map<String, Object?> get devDependencies => _section('dev_dependencies');

  /// The `flutter:` section, as plain values.
  Map<String, Object?> get flutter => _section('flutter');

  /// Whether the app is a member of a pub workspace.
  bool get inWorkspace => '${yaml['resolution']}' == 'workspace';

  /// Where its packages are resolved: the workspace's root for a member,
  /// else the app's own folder.
  Directory get resolutionRoot {
    if (!inWorkspace) return root;
    for (
      Directory? d = root.parent;
      d != null;
      d = d.parent.path == d.path ? null : d.parent
    ) {
      final f = File('${d.path}/pubspec.yaml');
      if (!f.existsSync()) continue;
      final doc = loadYaml(f.readAsStringSync());
      if (doc is YamlMap && doc['workspace'] != null) return d;
    }
    return root;
  }

  /// blaq_reel as the app names it (from `dev_dependencies`, or
  /// `dependencies`), else BlaqReel's repository.
  Object? get blaqReel =>
      devDependencies['blaq_reel'] ??
      dependencies['blaq_reel'] ??
      const {
        'git': {
          'url': 'https://github.com/Creative-Blaq-Studios/blaqreel.git',
          'path': 'blaq_reel',
          'ref': 'main',
        },
      };
}

/// [node] as plain Dart maps, lists and scalars.
Object? _plain(Object? node) => switch (node) {
  final YamlMap m => {for (final e in m.entries) '${e.key}': _plain(e.value)},
  final YamlList l => [for (final v in l) _plain(v)],
  final YamlScalar s => s.value,
  _ => node,
};

/// The editor package's folder in [project].
Directory editorDir(Project project) =>
    Directory('${project.root.path}/$editorPackage');

/// [to] relative to the folder [from], both absolute.
String relativePath(String from, String to) {
  List<String> parts(String p) => [
    for (final s in p.split('/'))
      if (s.isNotEmpty && s != '.') s,
  ];
  final a = _normal(parts(from)), b = _normal(parts(to));
  var i = 0;
  while (i < a.length && i < b.length && a[i] == b[i]) {
    i++;
  }
  final up = List.filled(a.length - i, '..');
  final rest = b.sublist(i);
  final out = [...up, ...rest].join('/');
  return out.isEmpty ? '.' : out;
}

List<String> _normal(List<String> parts) {
  final out = <String>[];
  for (final p in parts) {
    if (p == '..') {
      if (out.isNotEmpty) out.removeLast();
    } else {
      out.add(p);
    }
  }
  return out;
}

String _join(String dir, String path) => path.startsWith('/')
    ? path
    : '/${_normal([for (final s in '$dir/$path'.split('/'))
        if (s.isNotEmpty && s != '.') s]).join('/')}';

/// A dependency [spec] written against the folder [from], rewritten for
/// the folder [to]: a relative `path` is moved; anything else is kept.
Object? rebaseDependency(Object? spec, String from, String to) {
  if (spec is! Map || spec['path'] is! String) return spec;
  final path = spec['path'] as String;
  if (path.startsWith('/')) return spec;
  return {...spec, 'path': relativePath(to, _join(from, path))};
}

// ── What app_reels/ imports ─────────────────────────────────────────────

/// The packages the reel files import ([project]'s `app_reels/*.dart`, and
/// every file they reach by relative imports, such as the app's test
/// fakes), by name.
Set<String> reelImports(Project project) {
  final seen = <String>{};
  final packages = <String>{};
  final queue = <File>[];
  final reels = Directory(project.reels);
  if (!reels.existsSync()) return packages;
  for (final f in reels.listSync(recursive: true, followLinks: false)) {
    if (f is! File || !f.path.endsWith('.dart')) continue;
    final rel = f.path.substring(reels.path.length + 1);
    if (rel.startsWith('editor/') ||
        rel.startsWith('out/') ||
        rel.split('/').any((s) => s.startsWith('.'))) {
      continue;
    }
    queue.add(f);
  }
  final directive = RegExp(
    r'''^\s*(?:import|export|part)\s+['"]([^'"]+)['"]''',
    multiLine: true,
  );
  while (queue.isNotEmpty) {
    final f = queue.removeLast();
    if (!seen.add(f.absolute.path)) continue;
    for (final m in directive.allMatches(f.readAsStringSync())) {
      final uri = m.group(1)!;
      if (uri.startsWith('package:')) {
        packages.add(uri.substring(8).split('/').first);
      } else if (!uri.startsWith('dart:')) {
        final next = File(_join(f.parent.absolute.path, uri));
        if (next.existsSync() &&
            next.path.startsWith('${project.root.absolute.path}/')) {
          queue.add(next);
        }
      }
    }
  }
  return packages;
}

/// The test packages a host written from the app's fakes takes with them:
/// added with the fakes' first import of them, before the host is written,
/// so the build after the host needs no second `init`. Only these: other
/// test tools (a UI test driver with native code) stay out of the Mac app.
const fakeTestPackages = {'flutter_test', 'mocktail', 'mockito', 'fake_async'};

/// The packages the app's own fakes and harness files ([appFakes]) import,
/// by name.
Set<String> fakesImports(Project project) {
  final root = project.root.absolute.path;
  final packages = <String>{};
  final import = RegExp(
    r'''^\s*import\s+['"]package:([^/'"]+)/''',
    multiLine: true,
  );
  for (final rel in appFakes(root)) {
    try {
      final text = File('$root/$rel').readAsStringSync();
      for (final m in import.allMatches(text)) {
        packages.add(m.group(1)!);
      }
    } on FileSystemException {
      continue;
    }
  }
  return packages;
}

/// The app's dev dependencies that the reel files import: the editor
/// package depends on them itself, since an app's dev dependencies are not
/// a dependent's. The [fakeTestPackages] the app's fakes (`appFakes`)
/// import count as well.
Map<String, Object?> neededDevDependencies(Project project, AppPubspec app) {
  final used = {
    ...reelImports(project),
    ...fakesImports(project).intersection(fakeTestPackages),
  };
  return {
    for (final e in app.devDependencies.entries)
      if (used.contains(e.key) && e.key != 'blaq_reel') e.key: e.value,
  };
}

// ── The editor's pubspec ────────────────────────────────────────────────

/// The folders and files of the app that the editor package links to, so
/// the app's assets, fonts and shaders keep their names: the first part of
/// each path the app's `flutter:` section lists, or the first two where the
/// first is a folder the package needs for itself.
Set<String> assetLinks(Map<String, Object?> flutter) {
  const own = {
    'lib',
    'macos',
    'build',
    'test',
    'android',
    'ios',
    'web',
    'linux',
    'windows',
  };
  final out = <String>{};
  void add(String path) {
    final parts = [
      for (final s in path.split('/'))
        if (s.isNotEmpty && s != '.') s,
    ];
    if (parts.isEmpty || parts.first == 'packages' || parts.first == '..') {
      return;
    }
    if (parts.first.startsWith('.') ||
        parts.first == 'pubspec.yaml' ||
        parts.first == 'pubspec.lock') {
      return;
    }
    if (own.contains(parts.first)) {
      if (parts.length > 1) out.add('${parts[0]}/${parts[1]}');
      return;
    }
    out.add(parts.first);
  }

  for (final a in (flutter['assets'] as List?) ?? const []) {
    if (a is String) add(a);
    if (a is Map && a['path'] is String) add(a['path'] as String);
  }
  for (final f in (flutter['fonts'] as List?) ?? const []) {
    if (f is! Map) continue;
    for (final face in (f['fonts'] as List?) ?? const []) {
      if (face is Map && face['asset'] is String) add(face['asset'] as String);
    }
  }
  for (final s in (flutter['shaders'] as List?) ?? const []) {
    if (s is String) add(s);
  }
  return out;
}

/// The parts of the app's `flutter:` section the editor repeats.
Map<String, Object?> editorFlutterSection(Map<String, Object?> app) => {
  'uses-material-design': app['uses-material-design'] ?? true,
  for (final k in const ['assets', 'fonts', 'shaders'])
    if (app[k] is List && (app[k]! as List).isNotEmpty) k: app[k],
};

/// The editor package's `dependencies`: Flutter, the app by path, blaq_reel
/// as the app names it, and the dev dependencies the reel files import.
Map<String, Object?> editorDependencies(Project project, AppPubspec app) {
  final dir = editorDir(project).absolute.path;
  final root = project.root.absolute.path;
  return {
    'flutter': {'sdk': 'flutter'},
    app.name: {'path': relativePath(dir, root)},
    'blaq_reel': rebaseDependency(app.blaqReel, root, dir),
    for (final e in neededDevDependencies(project, app).entries)
      e.key: rebaseDependency(e.value, root, dir),
  };
}

/// The overrides the app's packages are resolved with (the workspace
/// root's, for a member): from its pubspec ([local] false) or its
/// `pubspec_overrides.yaml` ([local] true), moved to the editor's folder.
/// For a workspace member, a `pubspec_overrides.yaml` in the app's own
/// folder counts too (a local BlaqReel is often pointed at there), over
/// the root's: without it the editor would quietly build against
/// BlaqReel's repository instead of the copy the app's commands run.
Map<String, Object?> editorOverrides(
  Project project,
  AppPubspec app, {
  required bool local,
}) {
  final roots = {
    app.resolutionRoot.absolute.path,
    if (local) app.root.absolute.path,
  };
  final dir = editorDir(project).absolute.path;
  final out = <String, Object?>{};
  for (final from in roots) {
    final file = File(
      '$from/${local ? 'pubspec_overrides.yaml' : 'pubspec.yaml'}',
    );
    if (!file.existsSync()) continue;
    final doc = loadYaml(file.readAsStringSync());
    final o = doc is YamlMap ? _plain(doc['dependency_overrides']) : null;
    if (o is! Map) continue;
    for (final e in o.entries) {
      // The editor is not a member: an override of the app itself, or of
      // a workspace member, is its path dependency already.
      if (e.key != app.name) {
        out['${e.key}'] = rebaseDependency(e.value, from, dir);
      }
    }
  }
  return out;
}

/// The editor package's pubspec, new.
String editorPubspec(Project project, AppPubspec app) {
  final overrides = editorOverrides(project, app, local: false);
  final doc = <String, Object?>{
    'name': app.editorName,
    'description': "BlaqReel's Mac editor and 3D renderer for ${app.name}.",
    'publish_to': 'none',
    'environment': {'sdk': app.sdk ?? '^3.12.0'},
    'dependencies': editorDependencies(project, app),
    if (overrides.isNotEmpty) 'dependency_overrides': overrides,
    'flutter': editorFlutterSection(app.flutter),
  };
  return '''
# BlaqReel's Mac editor and 3D renderer for ${app.name}, built apart from the
# app so that its 3D engine and shaders never reach the app's own builds.
# Made by `blaq_reel init`, which also adds what is missing here when run
# again (the dev dependencies app_reels/ imports, the app's assets and fonts)
# and keeps blaq_reel as the app's pubspec names it.
#
#   dart run blaq_reel edit app_reels/shots/<film>.reel   (from the app's folder)
#
# The app's assets, fonts and shaders are listed as the app lists them,
# through links to its folders, so they keep their names.
${writeYaml(doc)}''';
}

/// [doc] as block YAML, keys in the order given.
String writeYaml(Map<String, Object?> doc) => '${_yamlLines(doc).join('\n')}\n';

List<String> _yamlLines(Object? v) {
  bool full(Object? x) =>
      (x is Map && x.isNotEmpty) || (x is List && x.isNotEmpty);
  if (v is Map) {
    return [
      for (final e in v.entries)
        if (full(e.value)) ...[
          '${_scalar(e.key)}:',
          for (final l in _yamlLines(e.value)) '  $l',
        ] else
          '${_scalar(e.key)}: ${switch (e.value) {
            Map() => '{}',
            List() => '[]',
            final x => _scalar(x),
          }}',
    ];
  }
  if (v is List) {
    return [
      for (final item in v)
        if (full(item))
          for (final (i, l) in _yamlLines(item).indexed)
            i == 0 ? '- $l' : '  $l'
        else
          '- ${_scalar(item)}',
    ];
  }
  return [_scalar(v)];
}

String _scalar(Object? v) {
  if (v == null) return 'null';
  if (v is bool || v is num) return '$v';
  final s = '$v';
  final plain = RegExp(r'^[A-Za-z_./][A-Za-z0-9_./-]*( [A-Za-z0-9_./-]+)*$');
  final other = RegExp(
    r'^(true|false|null|yes|no|on|off|y|n|~)$',
    caseSensitive: false,
  );
  return plain.hasMatch(s) && !other.hasMatch(s) ? s : jsonEncode(s);
}

/// [text], the editor's `pubspec_overrides.yaml`, with the app's local
/// overrides ([local], moved to the editor's folder) laid over it: each one
/// the app has is added or brought up to date; any other is kept. Null when
/// nothing changes.
String? updateEditorOverrides(String text, Map<String, Object?> local) {
  final doc = loadYaml(text);
  final ed = YamlEditor(text);
  final have = doc is YamlMap && doc['dependency_overrides'] is YamlMap
      ? _plain(doc['dependency_overrides']) as Map<String, Object?>
      : null;
  if (have == null) {
    if (local.isEmpty) return null;
    if (doc is YamlMap) {
      ed.update(['dependency_overrides'], local);
    } else {
      return '$text${text.isEmpty || text.endsWith('\n') ? '' : '\n'}'
          '${writeYaml({'dependency_overrides': local})}';
    }
  } else {
    for (final e in local.entries) {
      if (jsonEncode(have[e.key]) == jsonEncode(e.value)) continue;
      ed.update(['dependency_overrides', e.key], e.value);
    }
  }
  final out = ed.toString();
  return out == text ? null : out;
}

/// [text], an editor pubspec, with what [project]'s app now needs added:
/// dependencies it lacks, and asset, font and shader entries the app lists
/// that it does not. Nothing there is changed or taken away. Null when
/// nothing is missing.
String? updateEditorPubspec(String text, Project project, AppPubspec app) {
  final doc = loadYaml(text);
  if (doc is! YamlMap) return null;
  final ed = YamlEditor(text);
  final deps = doc['dependencies'];
  for (final e in editorDependencies(project, app).entries) {
    if (deps is YamlMap && deps.containsKey(e.key)) {
      // blaq_reel follows the app's: a change there (HTTPS to SSH, another
      // ref, a local path) reaches the editor the next time init runs.
      if (e.key == 'blaq_reel' &&
          jsonEncode(_plain(deps['blaq_reel'])) != jsonEncode(e.value)) {
        ed.update(['dependencies', 'blaq_reel'], e.value);
      }
      continue;
    }
    if (deps is YamlMap) {
      ed.update(['dependencies', e.key], e.value);
    } else {
      ed.update(['dependencies'], {e.key: e.value});
    }
  }
  final wanted = editorFlutterSection(app.flutter);
  final have = doc['flutter'] is YamlMap
      ? _plain(doc['flutter']) as Map<String, Object?>
      : <String, Object?>{};
  if (doc['flutter'] is! YamlMap) {
    ed.update(['flutter'], wanted);
  } else {
    for (final k in const ['assets', 'shaders']) {
      final list = (wanted[k] as List?) ?? const [];
      final there = (have[k] as List?) ?? const [];
      final missing = [
        for (final a in list)
          if (!there.any((b) => jsonEncode(b) == jsonEncode(a))) a,
      ];
      if (missing.isEmpty) continue;
      // The whole list again, with the new entries at its end: appending
      // to a block list followed by another key put them under that key.
      ed.update(['flutter', k], [...there, ...missing]);
    }
    final fonts = (wanted['fonts'] as List?) ?? const [];
    final haveFonts = {
      for (final f in (have['fonts'] as List?) ?? const [])
        if (f is Map) '${f['family']}',
    };
    final missingFonts = [
      for (final f in fonts)
        if (f is Map && !haveFonts.contains('${f['family']}')) f,
    ];
    if (missingFonts.isNotEmpty) {
      ed.update(
        ['flutter', 'fonts'],
        [...((have['fonts'] as List?) ?? const []), ...missingFonts],
      );
    }
  }
  final out = ed.toString();
  return out == text ? null : out;
}

// ── The macOS target ────────────────────────────────────────────────────

/// The organisation the app's own builds are signed as, read from its iOS,
/// macOS or Android project (`com.example` when none says).
String appOrganisation(Directory root) {
  final sources = [
    (
      'ios/Runner.xcodeproj/project.pbxproj',
      r'PRODUCT_BUNDLE_IDENTIFIER = ([\w.-]+);',
    ),
    (
      'macos/Runner/Configs/AppInfo.xcconfig',
      r'PRODUCT_BUNDLE_IDENTIFIER = ([\w.-]+)',
    ),
    ('android/app/build.gradle.kts', r'''applicationId\s*=\s*"([\w.]+)"'''),
    ('android/app/build.gradle', r'''applicationId\s+["']([\w.]+)["']'''),
  ];
  for (final (path, pattern) in sources) {
    final f = File('${root.path}/$path');
    if (!f.existsSync()) continue;
    for (final m in RegExp(pattern).allMatches(f.readAsStringSync())) {
      final id = m.group(1)!;
      if (id.contains('RunnerTests') || !id.contains('.')) continue;
      return id.substring(0, id.lastIndexOf('.'));
    }
  }
  return 'com.example';
}

/// [plist] with the boolean [key] set to [value]: changed where it is, or
/// added at the end of the top dictionary.
String setPlistBool(String plist, String key, bool value) {
  final tag = value ? '<true/>' : '<false/>';
  final there = RegExp(
    '(<key>${RegExp.escape(key)}</key>\\s*)<(?:true|false)\\s*/>',
  );
  if (there.hasMatch(plist)) {
    return plist.replaceFirstMapped(there, (m) => '${m.group(1)}$tag');
  }
  final end = plist.lastIndexOf('</dict>');
  if (end < 0) return plist;
  return '${plist.substring(0, end)}\t<key>$key</key>\n\t$tag\n'
      '${plist.substring(end)}';
}

/// The boolean [key] in [plist], or null when it is not set.
bool? plistBool(String plist, String key) {
  final m = RegExp(
    '<key>${RegExp.escape(key)}</key>\\s*<(true|false)\\s*/>',
  ).firstMatch(plist);
  return m == null ? null : m.group(1) == 'true';
}

/// The entitlements the renderer needs, in each build's file: no app
/// sandbox (it reads the app's folder, writes renders where it is told and
/// runs FFmpeg), and network out (for an app whose screens fetch, and for
/// Claude in the editor) should the sandbox ever be turned back on.
const rendererEntitlements = {
  'com.apple.security.app-sandbox': false,
  'com.apple.security.network.client': true,
};

/// The entitlements files of a macOS target.
const entitlementFiles = [
  'macos/Runner/DebugProfile.entitlements',
  'macos/Runner/Release.entitlements',
];

/// The window BlaqReel's renders want (from Khumio's editor, where it was
/// found): sized for the editor, on one display in one colour space whatever
/// has the focus, so a frame never depends on the display. A render's
/// window is kept out of sight (the app never becomes active, so it never
/// takes the focus; `BLAQ_REEL_VISIBLE=1` shows it), and every render is
/// kept out of App Nap.
const mainFlutterWindow = r'''
import Cocoa
import FlutterMacOS

// The runner of BlaqReel's editor and renderer (app_reels/editor/), made by
// `blaq_reel init`.
enum ReelActivity { static var token: NSObjectProtocol? }

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    // The editor wants room: BLAQ_REEL_WINDOW=WxH, else 1600x960 (or the
    // screen, if smaller).
    let env = ProcessInfo.processInfo.environment
    let rendering = ["BLAQ_REEL_RENDER", "BLAQ_REEL_JOB", "BLAQ_REEL_PLAN"].contains {
      !(env[$0] ?? "").isEmpty
    }
    // A render is kept out of sight (BLAQ_REEL_VISIBLE=1 shows it): the
    // app never becomes active (no Dock icon, never takes the focus) and
    // its window stays where a shown one would be, on the first display,
    // drawn fully clear and passing clicks through. BLAQ_REEL_HIDE picks
    // how: `clear` (that), `out` (never ordered onto a screen).
    let hidden = rendering && env["BLAQ_REEL_VISIBLE"] != "1"
    let hide = env["BLAQ_REEL_HIDE"] ?? "clear"
    if hidden {
      NSApp.setActivationPolicy(.prohibited)
      self.isExcludedFromWindowsMenu = true
      self.collectionBehavior = [.transient, .ignoresCycle]
      self.ignoresMouseEvents = true
      self.hasShadow = false
      self.alphaValue = 0
    }
    var size = NSSize(width: 1600, height: 960)
    if let spec = env["BLAQ_REEL_WINDOW"], case let parts = spec.split(separator: "x"),
       parts.count == 2, let w = Double(parts[0]), let h = Double(parts[1]) {
      size = NSSize(width: w, height: h)
    }
    // The display it opens on: BLAQ_REEL_SCREEN=<n> picks one (0 is the
    // one with the menu bar); a render always opens on that one, so its
    // frames never depend on which display had the focus.
    let screens = NSScreen.screens
    var target = NSScreen.main
    if let n = env["BLAQ_REEL_SCREEN"].flatMap({ Int($0) }), n >= 0, n < screens.count {
      target = screens[n]
    } else if rendering, let first = screens.first {
      target = first
    }
    if let screen = target?.visibleFrame.size {
      size = NSSize(width: min(size.width, screen.width), height: min(size.height, screen.height - 28))
    }
    // Not restored from a last launch's size: the size is set here.
    self.isRestorable = false
    let place: (NSWindow) -> Void = { window in
      window.setContentSize(size)
      if let area = target?.visibleFrame {
        let f = window.frame
        window.setFrameOrigin(NSPoint(x: area.midX - f.width / 2, y: area.midY - f.height / 2))
      } else {
        window.center()
      }
    }
    // One colour space whatever the display: the display's own profile
    // otherwise changes how gradients and soft edges come out.
    self.colorSpace = NSColorSpace.sRGB
    place(self)
    // Again once launched, after anything that sizes the window on the way.
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      place(self)
      if hidden && hide == "out" {
        self.orderOut(nil)
      }
      if rendering {
        let name = self.screen?.localizedName ?? "none"
        let space = self.screen?.colorSpace?.localizedName ?? "none"
        print("blaq_reel window: on display \(name) (\(space)), window \(self.colorSpace?.localizedName ?? "none")"
          + (hidden ? ", hidden (\(hide))" : ", shown"))
        // Printed to a pipe, a line waits in a buffer the app's own exit
        // never flushes.
        fflush(stdout)
        // What macOS makes of it a moment later: whether the app came to
        // the front, and whether the window counts as seen.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
          print("blaq_reel window: app active \(NSApp.isActive), key \(self.isKeyWindow), "
            + "on screen \(self.isVisible), seen \(self.occlusionState.contains(.visible)), "
            + "alpha \(self.alphaValue)")
          fflush(stdout)
        }
      }
    }
    // A render runs whether or not its window can be seen: kept out of App
    // Nap, which would slow its timers to a crawl once the window is
    // covered or clear.
    if rendering {
      ReelActivity.token = ProcessInfo.processInfo.beginActivity(
        options: [.userInitiated, .latencyCritical, .idleSystemSleepDisabled],
        reason: "BlaqReel render")
    }
    // BLAQ_REEL_FLOAT=1 keeps the window above others (macOS stops drawing
    // a covered window) and out of App Nap: for scripted runs.
    if env["BLAQ_REEL_FLOAT"] == "1" {
      self.level = .floating
      ReelActivity.token = ReelActivity.token ?? ProcessInfo.processInfo.beginActivity(
        options: [.userInitiated, .latencyCritical],
        reason: "BlaqReel scripted run")
    }

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
''';

/// The window an earlier `init` wrote: brought up to date when found
/// untouched.
const earlierMainFlutterWindows = [
  r'''
import Cocoa
import FlutterMacOS

// The runner of BlaqReel's editor and renderer (app_reels/editor/), made by
// `blaq_reel init`.
enum ReelActivity { static var token: NSObjectProtocol? }

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    // The editor wants room: BLAQ_REEL_WINDOW=WxH, else 1600x960 (or the
    // screen, if smaller).
    let env = ProcessInfo.processInfo.environment
    var size = NSSize(width: 1600, height: 960)
    if let spec = env["BLAQ_REEL_WINDOW"], case let parts = spec.split(separator: "x"),
       parts.count == 2, let w = Double(parts[0]), let h = Double(parts[1]) {
      size = NSSize(width: w, height: h)
    }
    // The display it opens on: BLAQ_REEL_SCREEN=<n> picks one (0 is the
    // one with the menu bar); a render always opens on that one, so its
    // frames never depend on which display had the focus.
    let screens = NSScreen.screens
    var target = NSScreen.main
    if let n = env["BLAQ_REEL_SCREEN"].flatMap({ Int($0) }), n >= 0, n < screens.count {
      target = screens[n]
    } else if env["BLAQ_REEL_RENDER"] != nil, let first = screens.first {
      target = first
    }
    if let screen = target?.visibleFrame.size {
      size = NSSize(width: min(size.width, screen.width), height: min(size.height, screen.height - 28))
    }
    // Not restored from a last launch's size: the size is set here.
    self.isRestorable = false
    let place: (NSWindow) -> Void = { window in
      window.setContentSize(size)
      if let area = target?.visibleFrame {
        let f = window.frame
        window.setFrameOrigin(NSPoint(x: area.midX - f.width / 2, y: area.midY - f.height / 2))
      } else {
        window.center()
      }
    }
    // One colour space whatever the display: the display's own profile
    // otherwise changes how gradients and soft edges come out.
    self.colorSpace = NSColorSpace.sRGB
    place(self)
    // Again once launched, after anything that sizes the window on the way.
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      place(self)
      if env["BLAQ_REEL_RENDER"] != nil {
        let name = self.screen?.localizedName ?? "none"
        let space = self.screen?.colorSpace?.localizedName ?? "none"
        print("blaq_reel window: on display \(name) (\(space)), window \(self.colorSpace?.localizedName ?? "none")")
      }
    }
    // BLAQ_REEL_FLOAT=1 keeps the window above others (macOS stops drawing
    // a covered window) and out of App Nap: for scripted runs.
    if env["BLAQ_REEL_FLOAT"] == "1" {
      self.level = .floating
      ReelActivity.token = ProcessInfo.processInfo.beginActivity(
        options: [.userInitiated, .latencyCritical],
        reason: "BlaqReel scripted run")
    }

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
''',
];

/// Whether [swift] is the window `flutter create` writes, untouched.
bool isStockWindow(String swift) =>
    !swift.contains('BLAQ_REEL') &&
    swift.contains('RegisterGeneratedPlugins') &&
    swift.split('\n').where((l) => l.trim().isNotEmpty).length <= 14;

void _copyTree(Directory from, Directory to) {
  to.createSync(recursive: true);
  for (final e in from.listSync(followLinks: false)) {
    final name = e.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
    if (e is Directory) {
      _copyTree(e, Directory('${to.path}/$name'));
    } else if (e is File) {
      e.copySync('${to.path}/$name');
    } else if (e is Link) {
      Link('${to.path}/$name').createSync(e.targetSync());
    }
  }
}

// ── init ────────────────────────────────────────────────────────────────

/// What setting up the Mac build did: the files made or changed (against
/// the app's folder, with what was done), and things to tell the person.
class MacSetup {
  /// What was made or changed.
  final List<String> done = [];

  /// What the person should know.
  final List<String> notes = [];
}

/// Sets up [project]'s Mac editor and renderer: the editor package
/// (`app_reels/editor/`: its pubspec, the links to the app's assets, its
/// macOS target with Flutter GPU on, the renderer's entitlements and
/// window), the launcher `app_reels/editor_main.dart` and the starter scene
/// `app_reels/shots/first.reel`, then resolves the editor's packages
/// ([pub]). Only what is missing is made: nothing of the person's is
/// changed, so running it twice changes nothing.
Future<MacSetup> setUpMac(
  Project project, {
  bool pub = true,
  RunProcess run = _run,
}) async {
  final s = MacSetup();
  final app = AppPubspec(project.root);
  final dir = editorDir(project)..createSync(recursive: true);
  String rel(String path) => path.substring(project.root.path.length + 1);

  // The pubspec, new or with what is missing added.
  final pubspec = File('${dir.path}/pubspec.yaml');
  if (!pubspec.existsSync()) {
    pubspec.writeAsStringSync(editorPubspec(project, app));
    s.done.add(rel(pubspec.path));
  } else {
    final updated = updateEditorPubspec(
      pubspec.readAsStringSync(),
      project,
      app,
    );
    if (updated != null) {
      pubspec.writeAsStringSync(updated);
      s.done.add('${rel(pubspec.path)}: added what app_reels/ now needs');
    }
  }
  final local = editorOverrides(project, app, local: true);
  final overrides = File('${dir.path}/pubspec_overrides.yaml');
  if (local.isNotEmpty && !overrides.existsSync()) {
    overrides.writeAsStringSync(
      '# Local only, like the app\'s own: copied from '
      '${relativePath(dir.absolute.path, '${(File('${app.root.path}/pubspec_overrides.yaml').existsSync() ? app.root : app.resolutionRoot).absolute.path}/pubspec_overrides.yaml')}.\n'
      '${writeYaml({'dependency_overrides': local})}',
    );
    s.done.add(rel(overrides.path));
  } else if (local.isNotEmpty) {
    final updated = updateEditorOverrides(overrides.readAsStringSync(), local);
    if (updated != null) {
      overrides.writeAsStringSync(updated);
      s.done.add("${rel(overrides.path)}: brought up to date with the app's");
    }
  }
  // The versions the app resolved, so the editor builds against the same.
  final lock = File('${app.resolutionRoot.path}/pubspec.lock');
  final editorLock = File('${dir.path}/pubspec.lock');
  if (lock.existsSync() && !editorLock.existsSync()) {
    lock.copySync(editorLock.path);
  }
  final ignore = File('${dir.path}/.gitignore');
  if (!ignore.existsSync()) {
    ignore.writeAsStringSync(
      '# Built and resolved here; the overrides are local, like the app\'s.\n'
      'build/\n.dart_tool/\n.flutter-plugins-dependencies\n'
      'pubspec_overrides.yaml\n',
    );
    s.done.add(rel(ignore.path));
  }

  // Links to the app's folders, so its assets keep their names.
  for (final path in assetLinks(app.flutter).toList()..sort()) {
    final link = Link('${dir.path}/$path');
    final target = '${project.root.path}/$path';
    if (FileSystemEntity.typeSync(link.path, followLinks: false) !=
        FileSystemEntityType.notFound) {
      continue;
    }
    if (FileSystemEntity.typeSync(target) == FileSystemEntityType.notFound) {
      s.notes.add('The app lists $path, which is not there: no link made.');
      continue;
    }
    link.parent.createSync(recursive: true);
    link.createSync(relativePath(link.parent.absolute.path, target));
    s.done.add('${rel(link.path)} → $path');
  }

  // The macOS target, from `flutter create` in a scratch folder: only its
  // macos/ comes across, so nothing else is written into the package.
  final macos = Directory('${dir.path}/macos');
  if (!macos.existsSync()) {
    final scratch = Directory.systemTemp.createTempSync('blaq_reel_macos');
    try {
      final made = '${scratch.path}/${app.editorName}';
      final r = await run(_flutter, [
        'create',
        '--platforms=macos',
        '--project-name',
        app.editorName,
        '--org',
        appOrganisation(project.root),
        '--no-pub',
        made,
      ]);
      if (r.exitCode != 0 || !Directory('$made/macos').existsSync()) {
        throw CliError(
          'flutter create --platforms=macos failed:\n${r.stdout}${r.stderr}',
        );
      }
      _copyTree(Directory('$made/macos'), macos);
      s.done.add('${rel(macos.path)}/ (flutter create --platforms=macos)');
    } finally {
      scratch.deleteSync(recursive: true);
    }
  }
  final plist = File('${macos.path}/Runner/Info.plist');
  if (plist.existsSync()) {
    final text = plist.readAsStringSync();
    final on = setPlistBool(text, 'FLTEnableFlutterGPU', true);
    if (on != text) {
      plist.writeAsStringSync(on);
      s.done.add('${rel(plist.path)}: Flutter GPU on');
    }
  }
  for (final name in entitlementFiles) {
    final f = File('${dir.path}/$name');
    if (!f.existsSync()) continue;
    final text = f.readAsStringSync();
    var next = text;
    for (final e in rendererEntitlements.entries) {
      next = setPlistBool(next, e.key, e.value);
    }
    if (next != text) {
      f.writeAsStringSync(next);
      s.done.add('${rel(f.path)}: no app sandbox, network out');
    }
  }
  final window = File('${macos.path}/Runner/MainFlutterWindow.swift');
  if (window.existsSync()) {
    final had = window.readAsStringSync();
    if (isStockWindow(had) || earlierMainFlutterWindows.contains(had)) {
      window.writeAsStringSync(mainFlutterWindow);
      s.done.add(
        '${rel(window.path)}: one display, one colour space, renders out '
        'of sight',
      );
    }
  }

  // The launcher and the starter scene.
  final launcher = File('${project.root.path}/$editorLauncher');
  if (!launcher.existsSync()) {
    launcher.writeAsStringSync(launcherSource(app.name));
    s.done.add(editorLauncher);
  } else if (earlierLaunchers(app.name).contains(launcher.readAsStringSync())) {
    launcher.writeAsStringSync(launcherSource(app.name));
    s.done.add(
      '$editorLauncher: opens the film named at launch (no longer pinned '
      'to first.reel)',
    );
  }
  final starter = File('${project.root.path}/$starterShot');
  if (!starter.existsSync()) {
    final screens = kitScreens(project);
    final screen = screens.firstOrNull;
    starter
      ..createSync(recursive: true)
      ..writeAsStringSync(
        starterScript(
          name: 'first',
          screen: screen?.$1 ?? 'home',
          label: screen?.$2,
        ),
      );
    // With no screen staged yet (a fresh init) it shows `home`: staging
    // the kit is init's next step, so it is not said again as a note.
    s.done.add(starterShot);
  }

  if (pub && !editorResolved(project)) {
    final r = await run(_flutter, ['pub', 'get'], workingDirectory: dir.path);
    if (r.exitCode != 0) {
      s.notes.add(
        'flutter pub get in $editorPackage failed:\n${r.stdout}${r.stderr}',
      );
    } else {
      s.done.add('$editorPackage: packages resolved (flutter pub get)');
    }
  }
  return s;
}

/// The launcher `init` writes for [app]: the editor opens the film named
/// at launch, not one written into it.
String launcherSource(String app) =>
    '''
// BlaqReel's Mac editor for $app: the app's real screens, live, on the 3D
// stage, over one film. It is built from app_reels/editor/, a package of
// its own, so the app's pubspec and platforms stay as they are. From the
// app's folder:
//
//   dart run blaq_reel edit app_reels/shots/<film>.reel
//
// or, to hot reload the screens while it is open:
//
//   cd app_reels/editor && flutter run -d macos -t ../editor_main.dart \\
//     --dart-define=BLAQ_REEL_SHOT=app_reels/shots/<film>.reel
//
// With no film named it opens the newest in app_reels/shots/ (first.reel,
// the starter, in a new project). A film not there yet starts as the
// starter.
// The same build renders: `blaq_reel render`, `stills`, `export`, `repeat`
// and the editor's Render button launch it with BLAQ_REEL_RENDER set.
import 'package:blaq_reel/editor.dart';

import 'host.dart';
import 'kit.dart';

void main() => blaqReelStudio(host: host, kit: kit);
''';

/// The launchers earlier versions of `init` wrote for [app], pinned to the
/// starter: brought up to date when found untouched.
List<String> earlierLaunchers(String app) => [
  '''
// BlaqReel's Mac editor for $app: the app's real screens, live, on the 3D
// stage, over one scene script. It is built from app_reels/editor/, a
// package of its own, so the app's pubspec and platforms stay as they are:
//
//   cd app_reels/editor && flutter run -d macos -t ../editor_main.dart
//
// The same build renders: the editor's Render button, `blaq_reel repeat`
// and `blaq_reel export` launch it with BLAQ_REEL_RENDER in its
// environment. A scene that is not there yet starts as the starter.
import 'package:blaq_reel/editor.dart';

import 'host.dart';
import 'kit.dart';

void main() =>
    blaqReelStudio(host: host, kit: kit, shot: '$starterShot');
''',
];

/// The screens `app_reels/kit.dart` stages, in order: each id and its
/// label, read from the source (`'home': ReelScreen(HomeScreen(), label:
/// 'Home')`). Components (`ReelScreen.component`) are not screens.
List<(String, String?)> kitScreens(Project project) {
  final kit = File('${project.reels}/kit.dart');
  if (!kit.existsSync()) return const [];
  final text = kit.readAsStringSync().replaceAll(
    RegExp(r'^\s*//.*$', multiLine: true),
    '',
  );
  final entry = RegExp(
    r'''['"]([^'"\s]+)['"]\s*:\s*(?:const\s+)?ReelScreen\s*\(''',
  );
  final label = RegExp(r'''label:\s*(?:'([^']*)'|"([^"]*)")''');
  final out = <(String, String?)>[];
  for (final m in entry.allMatches(text)) {
    // The label is in this entry: before the next one starts.
    final next = entry.firstMatch(text.substring(m.end));
    final body = text.substring(
      m.end,
      next == null ? text.length : m.end + next.start,
    );
    final l = label.firstMatch(body);
    out.add((m.group(1)!, l?.group(1) ?? l?.group(2)));
  }
  return out;
}

/// Whether the editor package's packages were resolved after its pubspec
/// and overrides last changed.
bool editorResolved(Project project) {
  final dir = editorDir(project).path;
  final config = File('$dir/.dart_tool/package_config.json');
  if (!config.existsSync()) return false;
  final at = config.lastModifiedSync();
  for (final name in ['pubspec.yaml', 'pubspec_overrides.yaml']) {
    final f = File('$dir/$name');
    if (f.existsSync() && f.lastModifiedSync().isAfter(at)) return false;
  }
  return true;
}
