// `blaq_reel doctor`: what this machine and this app have, and what they
// lack, for each way BlaqReel makes a reel. Each line is ok or missing,
// with the exact fix; the command fails when something required is
// missing. `--json` gives the same for an agent.
//
// On a Mac what a film needs comes first: macOS with a Metal GPU, the
// command line tools, a Flutter new enough for flutter_scene with its
// headless runner, FFmpeg with libx264, and the app's film package
// (`app_reels/editor/`: its dependency on blaq_reel, the launcher and a
// scene; and, for the Mac app, its macOS target with Flutter GPU on and the
// renderer's entitlements). Xcode is apart and optional: only the Mac app
// (the editor, `--lane app`) is built with it. Elsewhere it says plainly
// that 3D rendering needs a Mac, and checks what still works there.
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:yaml/yaml.dart';

import '../reel_script.dart';
import '../src/narration/deliver_ffmpeg.dart';
import 'brief.dart';
import 'categories.dart';
import 'clips.dart';
import 'headless_app.dart' show HeadlessHost;
import 'hero.dart';
import 'mac_app.dart' show defaultBuildMode;
import 'mac_setup.dart';
import 'narration_check.dart';
import 'narration_inventory.dart';
import 'project.dart';
import 'repeat.dart' show editorPackage;
import 'voice/voice.dart';

/// The oldest Flutter flutter_scene 0.24.3 builds with: the first stable
/// with the Flutter GPU support it needs (its pubspec's `flutter: >=3.47.0`).
const flutterFloor = (3, 47, 0);

/// One line of the doctor's report.
class DoctorCheck {
  /// A line.
  const DoctorCheck(
    this.group,
    this.id,
    this.name, {
    required this.ok,
    this.required = true,
    this.fix,
  });

  /// The heading it goes under.
  final String group;

  /// A stable id, for agents.
  final String id;

  /// What it says: what was found, or what is missing.
  final String name;

  /// Whether it is there.
  final bool ok;

  /// Whether the command fails without it.
  final bool required;

  /// What to do when it is missing: the exact command or change.
  final String? fix;

  /// As JSON.
  Map<String, Object?> toJson() => {
    'group': group,
    'id': id,
    'name': name,
    'ok': ok,
    'required': required,
    'fix': ?fix,
  };
}

/// Group headings, in the order they print.
const doctorGroups = {
  'mac': 'Rendering a film on this Mac',
  'linux': 'Rendering a film on Linux',
  'machine': 'This machine',
  'mac-app':
      'The Mac app: the editor and --lane app (optional; films render '
      'without it)',
  'app': 'The app',
  'editor': "The app's film package (app_reels/editor/)",
  'warnings': 'Hand-measured boxes (warnings only)',
  'narration': 'Narration (optional, unless the brief wants a voice-over)',
  'loops': 'Loops (optional)',
  'hero': 'Hero clips (optional)',
  'clips': 'Device clips (optional)',
};

/// Runs a program, or null when it is not there.
Future<ProcessResult?> _try(
  RunProcess run,
  String exe,
  List<String> args, {
  String? workingDirectory,
}) async {
  try {
    return await run(exe, args, workingDirectory: workingDirectory);
  } on ProcessException {
    return null;
  }
}

String _first(Object? out) => '$out'.trim().split('\n').first.trim();

/// Whether [version] (`3.47.2`, `3.48.0-1.0.pre`) is at least [floor].
bool atLeast(String version, (int, int, int) floor) {
  final m = RegExp(r'^(\d+)\.(\d+)\.(\d+)').firstMatch(version);
  if (m == null) return false;
  final v = [for (var i = 1; i <= 3; i++) int.parse(m.group(i)!)];
  final f = [floor.$1, floor.$2, floor.$3];
  for (var i = 0; i < 3; i++) {
    if (v[i] != f[i]) return v[i] > f[i];
  }
  // A pre-release of the floor itself sorts below it.
  return !version.substring(m.end).startsWith('-');
}

/// What this Mac has for rendering a film (macOS, a Metal GPU, the command
/// line tools), then, optional and under a heading of their own, what the
/// Mac app is built with: Xcode, its first launch, CocoaPods. A film
/// renders headless without them; the editor and `--lane app` need them.
/// On Linux ([isLinux]), what rendering there is like, and whether it has
/// fonts ([hasFonts]); elsewhere, one line saying 3D rendering needs a Mac.
Future<List<DoctorCheck>> machineChecks({
  required RunProcess run,
  required bool isMac,
  bool isLinux = false,
  bool Function() hasFonts = systemFonts,
  String os = '',
}) async {
  if (!isMac && isLinux) {
    final fonts = hasFonts();
    return [
      const DoctorCheck(
        'linux',
        'linux',
        'Linux: films render headless, in Flutter\'s own runner, on the '
            'CPU: the runner carries its own software GPU (SwiftShader) and '
            'does not use a graphics card here (about 0.8 s a full-size '
            'frame on 10 cores). The editor and `--lane app` need a Mac.',
        ok: true,
        required: false,
      ),
      DoctorCheck(
        'linux',
        'fonts',
        fonts
            ? 'fonts installed, for text the app does not bundle'
            : 'no fonts installed: text the app does not bundle draws blank',
        ok: fonts,
        required: false,
        fix:
            'apt install fonts-roboto (an app that bundles its fonts needs '
            'none)',
      ),
    ];
  }
  if (!isMac) {
    return [
      DoctorCheck(
        'mac',
        'mac',
        '3D rendering needs a Mac: the editor and its renderer draw the '
            'phone with Flutter GPU on Metal, and this is ${os.isEmpty ? Platform.operatingSystem : os}. '
            'Here, `render`, `stills`, `check`, the browser `studio`, `lsp` '
            'and narration still work (the flutter test renderer, with the '
            '2D phone).',
        ok: false,
        required: false,
        fix: 'Set up and render 3D scenes on a Mac.',
      ),
    ];
  }
  const g = 'mac';
  final out = <DoctorCheck>[];
  final sw = await _try(run, 'sw_vers', ['-productVersion']);
  final arch = await _try(run, 'uname', ['-m']);
  final version = sw == null ? '' : _first(sw.stdout);
  final major = int.tryParse(version.split('.').first) ?? 0;
  out.add(
    DoctorCheck(
      g,
      'macos',
      major >= 12
          ? 'macOS $version on ${arch == null ? 'this Mac' : _first(arch.stdout)}'
          : 'macOS 12 or newer (this is ${version.isEmpty ? 'unknown' : version})',
      ok: major >= 12,
      fix: 'Update macOS (System Settings → General → Software Update).',
    ),
  );
  final gpu = await _try(run, 'system_profiler', [
    'SPDisplaysDataType',
    '-json',
  ]);
  String? metal;
  try {
    final j = jsonDecode('${gpu?.stdout}') as Map<String, Object?>;
    for (final d in (j['SPDisplaysDataType'] as List?) ?? const []) {
      if (d is Map && d['spdisplays_mtlgpufamilysupport'] != null) {
        final family = '${d['spdisplays_mtlgpufamilysupport']}'
            .replaceFirst('spdisplays_', '')
            .replaceFirst('metal', 'Metal ');
        metal = '${d['_name'] ?? d['sppci_model'] ?? 'GPU'} ($family)';
        break;
      }
    }
  } on FormatException {
    // No report: no GPU found.
  } on TypeError {
    // Not the shape expected: no GPU found.
  }
  out.add(
    DoctorCheck(
      g,
      'gpu',
      metal == null ? 'a GPU with Metal' : 'GPU with Metal: $metal',
      ok: metal != null,
      fix:
          'Render on a Mac with a Metal GPU (any Apple silicon Mac); a '
          'virtual machine without one cannot draw the 3D phone.',
    ),
  );
  final tools = await _try(run, 'xcode-select', ['-p']);
  out.add(
    DoctorCheck(
      g,
      'command-line-tools',
      tools?.exitCode == 0
          ? 'command line tools (git, and clang for a package with native '
                'code): ${_first(tools!.stdout)}'
          : 'command line tools (git, and clang for a package with native '
                'code)',
      ok: tools?.exitCode == 0,
      fix: 'xcode-select --install',
    ),
  );
  const a = 'mac-app';
  final xcode = await _try(run, 'xcodebuild', ['-version']);
  final hasXcode = xcode != null && xcode.exitCode == 0;
  out.add(
    DoctorCheck(
      a,
      'xcode',
      hasXcode
          ? '${_first(xcode.stdout)} (xcodebuild)'
          : 'Xcode (builds the Mac app: the editor, `edit`, and --lane app)',
      ok: hasXcode,
      required: false,
      fix:
          'Only for the editor or --lane app. Install Xcode from the App '
          'Store, then: sudo xcode-select -s '
          '/Applications/Xcode.app/Contents/Developer && sudo xcodebuild '
          '-runFirstLaunch',
    ),
  );
  if (hasXcode) {
    final first = await _try(run, 'xcodebuild', ['-checkFirstLaunchStatus']);
    out.add(
      DoctorCheck(
        a,
        'xcode-setup',
        first?.exitCode == 0
            ? "Xcode's first launch done, licence accepted"
            : "Xcode's first launch (its components and licence)",
        ok: first?.exitCode == 0,
        required: false,
        fix:
            'sudo xcodebuild -license accept && sudo xcodebuild -runFirstLaunch',
      ),
    );
  }
  final pod = await _try(run, 'pod', ['--version']);
  out.add(
    DoctorCheck(
      a,
      'cocoapods',
      pod?.exitCode == 0
          ? 'CocoaPods ${_first(pod!.stdout)}'
          : 'CocoaPods (only for a plugin with no Swift package)',
      ok: pod?.exitCode == 0,
      required: false,
      fix: 'brew install cocoapods',
    ),
  );
  return out;
}

/// Flutter, new enough for flutter_scene, with the headless runner films
/// render in (for [host], this machine's; no line where there is none or
/// Flutter does not say where it is), and FFmpeg with libx264 and the
/// filters the mixes use. [exists] says whether a file is there (a seam
/// for tests).
Future<List<DoctorCheck>> toolChecks({
  required RunProcess run,
  required String ffmpeg,
  HeadlessHost? host,
  bool Function(String path)? exists,
}) async {
  const g = 'machine';
  final out = <DoctorCheck>[];
  final flutter = Platform.environment['FLUTTER'] ?? 'flutter';
  final f = await _try(run, flutter, ['--version', '--machine']);
  String? version;
  String? flutterRoot;
  try {
    final j = jsonDecode('${f?.stdout}');
    if (j is Map) {
      version = '${j['frameworkVersion']}';
      if (j['flutterRoot'] case final String r when r.isNotEmpty) {
        flutterRoot = r;
      }
    }
  } on FormatException {
    version = RegExp(
      r'Flutter (\d+\.\d+\.\d+\S*)',
    ).firstMatch('${f?.stdout}')?.group(1);
  }
  final floor = '${flutterFloor.$1}.${flutterFloor.$2}.${flutterFloor.$3}';
  out.add(
    DoctorCheck(
      g,
      'flutter',
      f == null
          ? 'flutter not on PATH (or set FLUTTER)'
          : version == null
          ? 'Flutter (its version could not be read)'
          : 'Flutter $version (flutter_scene needs $floor or newer, for '
                'Flutter GPU on Impeller)',
      ok: version != null && atLeast(version, flutterFloor),
      fix: f == null
          ? 'Install Flutter: https://docs.flutter.dev/get-started/install'
          : 'flutter channel stable && flutter upgrade',
    ),
  );
  final runs = host ?? HeadlessHost.current();
  if (flutterRoot != null && runs != null) {
    final engine = '$flutterRoot/bin/cache/artifacts/engine/${runs.engine}';
    final there = exists ?? (String p) => File(p).existsSync();
    final missing = [
      for (final tool in ['flutter_tester', if (runs.metal) 'impellerc'])
        if (!there('$engine/$tool')) tool,
    ];
    out.add(
      DoctorCheck(
        g,
        'headless-runner',
        missing.isEmpty
            ? "Flutter's headless runner (films render in it, with no Xcode "
                  'build)'
            : "Flutter's headless runner: ${missing.join(' and ')} "
                  'missing from $engine',
        ok: missing.isEmpty,
        fix: 'flutter precache --universal',
      ),
    );
  }
  final v = await _try(run, ffmpeg, ['-hide_banner', '-version']);
  if (v == null) {
    out.add(
      DoctorCheck(
        g,
        'ffmpeg',
        'FFmpeg not found at "$ffmpeg"',
        ok: false,
        fix: Platform.isMacOS
            ? 'brew install ffmpeg (or set ffmpeg: in app_reels/reel.yaml)'
            : 'Install FFmpeg with libx264 (apt install ffmpeg; winget install ffmpeg)',
      ),
    );
    return out;
  }
  out.add(DoctorCheck(g, 'ffmpeg', _first(v.stdout), ok: v.exitCode == 0));
  final enc = await _try(run, ffmpeg, ['-hide_banner', '-encoders']);
  out.add(
    DoctorCheck(
      g,
      'libx264',
      'libx264 in FFmpeg (the H.264 encoder every film uses)',
      ok: '${enc?.stdout}'.contains('libx264'),
      fix:
          'brew reinstall ffmpeg (Homebrew\'s has libx264), or an FFmpeg built with --enable-libx264',
    ),
  );
  final filters = await _try(run, ffmpeg, ['-hide_banner', '-filters']);
  for (final name in ['tmix', 'noise', 'loudnorm', 'sidechaincompress']) {
    out.add(
      DoctorCheck(
        g,
        'filter-$name',
        'filter $name',
        ok: RegExp('\\s$name\\s').hasMatch('${filters?.stdout}'),
        fix: 'An FFmpeg with every standard filter (brew install ffmpeg)',
      ),
    );
  }
  return out;
}

/// What [project]'s film package (`app_reels/editor/`) has of what a
/// render and the Mac editor need, from its files alone.
List<DoctorCheck> editorChecks(Project project) {
  const g = 'editor';
  const init = 'dart run blaq_reel init';
  final out = <DoctorCheck>[];
  final dir = editorDir(project);
  final pubspecFile = File('${dir.path}/pubspec.yaml');
  if (!pubspecFile.existsSync()) {
    return [
      DoctorCheck(
        g,
        'editor-package',
        'the editor package, $editorPackage/ (its own pubspec and macOS '
            'target, so the app\'s stay as they are)',
        ok: false,
        // Before init, init makes it: not a failure. After, it is.
        required: project.initialized,
        fix: init,
      ),
    ];
  }
  final app = AppPubspec(project.root);
  final doc = loadYaml(pubspecFile.readAsStringSync());
  final deps = doc is YamlMap && doc['dependencies'] is YamlMap
      ? doc['dependencies'] as YamlMap
      : YamlMap();
  final devDeps = doc is YamlMap && doc['dev_dependencies'] is YamlMap
      ? doc['dev_dependencies'] as YamlMap
      : YamlMap();
  out.add(
    DoctorCheck(
      g,
      'blaq-reel-dependency',
      deps.containsKey('blaq_reel')
          ? 'blaq_reel in its dependencies (so flutter_scene\'s shaders build into it)'
          : devDeps.containsKey('blaq_reel')
          ? 'blaq_reel is a dev dependency of the editor: a dev dependency\'s '
                'assets (flutter_scene\'s shaders) are left out of its build'
          : 'blaq_reel in its dependencies',
      ok: deps.containsKey('blaq_reel'),
      fix:
          'Under dependencies: in $editorPackage/pubspec.yaml (`$init` adds '
          'it when missing)',
    ),
  );
  if (deps.containsKey('blaq_reel')) {
    // The editor's blaq_reel follows the app's: a change there that init
    // has not carried over builds the editor from another BlaqReel.
    final wantedSource = editorDependencies(project, app)['blaq_reel'];
    final same =
        jsonEncode(jsonDecode(jsonEncode(deps['blaq_reel']))) ==
        jsonEncode(wantedSource);
    out.add(
      DoctorCheck(
        g,
        'blaq-reel-source',
        same
            ? "blaq_reel taken as the app's pubspec takes it"
            : "blaq_reel taken otherwise than the app's pubspec takes it "
                  '(${jsonEncode(deps['blaq_reel'])} against '
                  '${jsonEncode(wantedSource)})',
        ok: same,
        fix: '$init (brings it in line with the app\'s)',
      ),
    );
  }
  out.add(
    DoctorCheck(
      g,
      'app-dependency',
      '${app.name} in its dependencies, by path',
      ok:
          deps[app.name] is YamlMap &&
          (deps[app.name] as YamlMap)['path'] != null,
      fix: '${app.name}: {path: ../..} under dependencies: ($init adds it)',
    ),
  );
  final missingDeps = [
    for (final k in neededDevDependencies(project, app).keys)
      if (!deps.containsKey(k) && !devDeps.containsKey(k)) k,
  ];
  out.add(
    DoctorCheck(
      g,
      'reel-imports',
      missingDeps.isEmpty
          ? 'every package app_reels/ imports is in reach'
          : 'app_reels/ imports ${missingDeps.join(', ')}, the app\'s dev '
                'dependencies, which the editor does not depend on',
      ok: missingDeps.isEmpty,
      fix: '$init (adds them, as the app names them)',
    ),
  );
  final wanted = editorFlutterSection(app.flutter);
  final have = doc is YamlMap && doc['flutter'] is YamlMap
      ? jsonDecode(jsonEncode(doc['flutter'])) as Map<String, Object?>
      : <String, Object?>{};
  final missingAssets = <String>[
    for (final k in const ['assets', 'shaders'])
      for (final a in (wanted[k] as List?) ?? const [])
        if (!((have[k] as List?) ?? const []).any(
          (b) => jsonEncode(b) == jsonEncode(a),
        ))
          a is Map ? '${a['path']}' : '$a',
    for (final f in (wanted['fonts'] as List?) ?? const [])
      if (f is Map &&
          !((have['fonts'] as List?) ?? const []).any(
            (b) => b is Map && b['family'] == f['family'],
          ))
        'font ${f['family']}',
    for (final l in assetLinks(app.flutter))
      if (FileSystemEntity.typeSync('${dir.path}/$l', followLinks: false) ==
          FileSystemEntityType.notFound)
        'the link $editorPackage/$l',
  ];
  out.add(
    DoctorCheck(
      g,
      'app-assets',
      missingAssets.isEmpty
          ? "the app's assets, fonts and shaders, under their own names"
          : "the app's assets, fonts and shaders: missing ${missingAssets.join(', ')}",
      ok: missingAssets.isEmpty,
      fix: '$init (lists them again and links the app\'s folders)',
    ),
  );
  final plist = File('${dir.path}/macos/Runner/Info.plist');
  final hasMac = plist.existsSync();
  out.add(
    DoctorCheck(
      g,
      'macos-target',
      'a macOS target, $editorPackage/macos/',
      ok: hasMac,
      fix: '$init (runs flutter create --platforms=macos for the editor alone)',
    ),
  );
  if (hasMac) {
    final text = plist.readAsStringSync();
    out.add(
      DoctorCheck(
        g,
        'flutter-gpu',
        plistBool(text, 'FLTEnableFlutterGPU') == true
            ? 'Flutter GPU on (FLTEnableFlutterGPU in Info.plist)'
            : 'Flutter GPU off: the 3D phone cannot draw',
        ok:
            plistBool(text, 'FLTEnableFlutterGPU') == true &&
            plistBool(text, 'FLTEnableImpeller') != false,
        fix:
            '<key>FLTEnableFlutterGPU</key><true/> in $editorPackage/macos/Runner/Info.plist '
            '(and no FLTEnableImpeller false); $init sets it',
      ),
    );
    final sandboxed = [
      for (final name in entitlementFiles)
        if (File('${dir.path}/$name').existsSync() &&
            plistBool(
                  File('${dir.path}/$name').readAsStringSync(),
                  'com.apple.security.app-sandbox',
                ) !=
                false)
          name.split('/').last,
    ];
    out.add(
      DoctorCheck(
        g,
        'entitlements',
        sandboxed.isEmpty
            ? 'entitlements: no app sandbox (renders read the app\'s folder, '
                  'write files and run FFmpeg)'
            : 'the app sandbox is on in ${sandboxed.join(' and ')}: a render '
                  'cannot write its files or run FFmpeg',
        ok: sandboxed.isEmpty,
        fix:
            '<key>com.apple.security.app-sandbox</key><false/> in both '
            'entitlements files; $init sets it',
      ),
    );
    final window = File('${dir.path}/macos/Runner/MainFlutterWindow.swift');
    final ours =
        window.existsSync() && window.readAsStringSync().contains('BLAQ_REEL');
    out.add(
      DoctorCheck(
        g,
        'window',
        ours
            ? "BlaqReel's window (renders on one display, in one colour space)"
            : "the window is not BlaqReel's: a render's colours can follow the display it opens on",
        ok: ours,
        required: false,
        fix:
            'Replace $editorPackage/macos/Runner/MainFlutterWindow.swift with '
            "BlaqReel's (delete it and run $init)",
      ),
    );
  }
  final launcher = File('${project.root.path}/$editorLauncher');
  out.add(
    DoctorCheck(
      g,
      'launcher',
      'the launcher, $editorLauncher',
      ok: launcher.existsSync(),
      fix: init,
    ),
  );
  // The scenes: each reads, and each phone's screen is staged in the kit.
  final shots = Directory('${project.reels}/shots');
  final reels = shots.existsSync()
      ? (shots
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.reel'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path)))
      : <File>[];
  if (reels.isEmpty) {
    out.add(
      const DoctorCheck(
        g,
        'scene',
        'a scene in app_reels/shots/ (*.reel)',
        ok: false,
        fix: '$init (writes the starter, $starterShot)',
      ),
    );
  }
  final staged = {for (final s in kitScreens(project)) s.$1};
  for (final f in reels) {
    final name = 'app_reels/shots/${f.uri.pathSegments.last}';
    final script = parseScript(f.readAsStringSync());
    final errors = script.errors.toList();
    final screens = <String>{};
    void walk(ScriptLine l) {
      if (l.form.id == 'phone' && l.values['screen'] is String) {
        screens.add(l.values['screen']! as String);
      }
      l.children.forEach(walk);
    }

    if (script.root != null) walk(script.root!);
    final unstaged = screens.difference(staged).toList()..sort();
    // The starter is init's, not a film: its screen left unstaged (a kit
    // of only the brief's features) is something to look at, never a stop.
    final starter = name == starterShot && errors.isEmpty;
    out.add(
      DoctorCheck(
        g,
        'scene:${f.uri.pathSegments.last}',
        required: !starter,
        errors.isNotEmpty
            ? '$name: ${errors.first.message} (line ${script.lineAt(errors.first.span.start) + 1})'
            : unstaged.isNotEmpty
            ? '$name shows ${unstaged.map((s) => '“$s”').join(', ')}, which '
                  'app_reels/kit.dart does not stage'
            : '$name (${screens.isEmpty ? 'no phone' : screens.join(', ')} on the phone)',
        ok: errors.isEmpty && unstaged.isEmpty,
        fix: errors.isNotEmpty
            ? 'dart run blaq_reel lsp --check $name'
            : "In kit.dart's screens: '${unstaged.firstOrNull}': ReelScreen(TheScreen(), label: '…')",
      ),
    );
  }
  out.add(
    DoctorCheck(
      g,
      'packages',
      editorResolved(project)
          ? "the editor's packages resolved"
          : "the editor's packages are not resolved since its pubspec changed",
      ok: editorResolved(project),
      fix: 'cd $editorPackage && flutter pub get',
    ),
  );
  bool builtIn(String folder) {
    final products = Directory(
      '${dir.path}/build/macos/Build/Products/$folder',
    );
    return products.existsSync() &&
        products.listSync().any(
          (e) => e is Directory && e.path.endsWith('.app'),
        );
  }

  final builds = [
    for (final m in ['profile', 'debug', 'release'])
      if (builtIn(m[0].toUpperCase() + m.substring(1))) m,
  ];
  // Any lane's build will do: headless is what a render takes unless
  // told otherwise, the web build what --lane browser does, the Mac app
  // in $defaultBuildMode what --lane app does.
  final headless = File('${dir.path}/build/headless/render').existsSync();
  final web = File('${dir.path}/build/web_reel/main.dart.js').existsSync();
  final built = headless || web || builds.contains(defaultBuildMode);
  final made = [
    if (headless) 'headless',
    if (web) 'the web build',
    for (final m in builds) 'the Mac app in $m',
  ];
  out.add(
    DoctorCheck(
      g,
      'built',
      built
          ? 'built (${made.join(', ')})'
          : 'not built yet'
                '${made.isEmpty ? '' : ' (only ${made.join(', ')})'} '
                '(stills and render build it when needed)',
      ok: built,
      required: false,
      fix: 'dart run blaq_reel build',
    ),
  );
  return out;
}

/// Every check for [project] (null outside an app), in [doctorGroups]'
/// order.
Future<List<DoctorCheck>> doctorChecks(
  Project? project, {
  RunProcess? run,
  bool? isMac,
  bool? isLinux,
  bool optional = true,
}) async {
  final runner = run ?? _processRun;
  final mac = isMac ?? Platform.isMacOS;
  final linux = !mac && (isLinux ?? Platform.isLinux);
  final out = <DoctorCheck>[
    ...await machineChecks(run: runner, isMac: mac, isLinux: linux),
    ...await toolChecks(
      run: runner,
      ffmpeg: project != null && project.initialized
          ? project.ffmpeg
          : 'ffmpeg',
    ),
  ];
  if (project == null) {
    out.add(
      const DoctorCheck(
        'app',
        'app',
        'no pubspec.yaml here or above: run doctor from the app',
        ok: false,
      ),
    );
  } else {
    out.add(
      DoctorCheck(
        'app',
        'app-reels',
        project.initialized
            ? 'app_reels/ in ${project.name}'
            : 'no app_reels/ in ${project.name}',
        ok: project.initialized,
        // Before init, init makes it: not a failure (○, and exit 0).
        required: false,
        fix: 'dart run blaq_reel init',
      ),
    );
    if (mac || linux) out.addAll(editorChecks(project));
  }
  if (!optional) return out;
  if (project != null && project.initialized) {
    final notes = handBoxNotes(project);
    out.add(
      DoctorCheck(
        'warnings',
        'hand-boxes',
        notes.isEmpty
            ? 'none sits on a part the catalogue lists'
            : notes.join('\n'),
        ok: notes.isEmpty,
        required: false,
      ),
    );
  }
  out.addAll(
    narrationChecks(
      voiceDoctor(),
      project == null ? null : Brief.read(project),
    ),
  );
  final webp = await webpEncoder(
    project != null && project.initialized ? project.ffmpeg : 'ffmpeg',
  );
  out.add(
    DoctorCheck(
      'loops',
      'webp',
      'animated WebP${webp == null ? '' : ' (with $webp)'}',
      ok: webp != null,
      required: false,
      fix: 'brew install webp (for img2webp), or an FFmpeg with libwebp',
    ),
  );
  for (final c in heroDoctor()) {
    out.add(
      DoctorCheck(
        'hero',
        'hero:${c.name}',
        c.name,
        ok: c.ok,
        required: false,
        fix: c.fix,
      ),
    );
  }
  for (final c in clipDoctor()) {
    out.add(
      DoctorCheck(
        'clips',
        'clips:${c.name}',
        c.name,
        ok: c.ok,
        required: false,
        fix: c.fix,
      ),
    );
  }
  return out;
}

/// The narration lines for [tools], as the app's [brief] (null: none)
/// wants them. A brief whose sound has no voice-over makes them one line,
/// not needed, so `voice setup` is skipped; one that wants a voice-over
/// makes Python and the Kokoro voice required. With no brief, or one that
/// does not say, every line is optional.
List<DoctorCheck> narrationChecks(List<VoiceCheck> tools, Brief? brief) {
  final voice = brief?.voice;
  if (voice == false) {
    return [
      DoctorCheck(
        'narration',
        'voice:not-needed',
        'not needed: app_reels/brief.md says sound: ${brief!['sound']}, so '
            'no voice setup',
        ok: true,
        required: false,
      ),
    ];
  }
  bool needed(VoiceCheck c) =>
      c.name.startsWith('Kokoro') || c.name.startsWith('Python');
  return [
    for (final c in tools)
      DoctorCheck(
        'narration',
        'voice:${c.name}',
        voice == true && needed(c) && !c.ok
            ? '${c.name}: needed, app_reels/brief.md wants a voice-over'
            : c.name,
        ok: c.ok,
        required: voice == true && needed(c),
        fix: c.fix,
      ),
  ];
}

Future<ProcessResult> _processRun(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
}) => Process.run(executable, arguments, workingDirectory: workingDirectory);

/// Whether nothing required is missing.
bool doctorOk(List<DoctorCheck> checks) =>
    checks.every((c) => c.ok || !c.required);

/// [checks] as the report prints them: a heading per group, a line per
/// check (✓ there, ✗ missing), and under each missing one its fix.
List<String> doctorReport(List<DoctorCheck> checks) {
  final out = <String>[];
  for (final MapEntry(key: group, value: heading) in doctorGroups.entries) {
    final mine = [
      for (final c in checks)
        if (c.group == group) c,
    ];
    if (mine.isEmpty) continue;
    out.add(heading);
    for (final c in mine) {
      // An optional thing not there yet is not a failure: ○, not ✗.
      final mark = c.ok
          ? '✓'
          : c.required
          ? '✗'
          : group == 'warnings'
          ? '!'
          : '○';
      final lines = c.name.split('\n');
      out.add('  $mark ${lines.first}');
      for (final l in lines.skip(1)) {
        out.add('  ${group == 'warnings' ? '!' : ' '} $l');
      }
      if (!c.ok && c.fix != null) out.add('      ${c.fix}');
    }
  }
  final missing = [
    for (final c in checks)
      if (!c.ok && c.required) c,
  ];
  out.add(
    '${missing.isEmpty ? 'Everything required is there.' : '${missing.length} required thing${missing.length == 1 ? ' is' : 's are'} missing.'}'
    '${checks.any((c) => !c.ok && !c.required && c.group != 'warnings') ? ' ○ is optional, or made later by itself.' : ''}',
  );
  return out;
}

/// `blaq_reel doctor`.
class DoctorCommand extends Command<int> {
  @override
  String get category => setUpCategory;

  /// The command.
  DoctorCommand() {
    argParser.addFlag(
      'json',
      negatable: false,
      help:
          'Print the checks as JSON (ok, platform, and each check\'s group, '
          'id, name, ok, required and fix), for an agent.',
    );
  }

  @override
  String get name => 'doctor';

  @override
  String get description =>
      'Check what rendering a film needs (macOS, a Metal GPU, Flutter, '
      'FFmpeg, the app\'s film package), what the Mac editor adds (Xcode), '
      'and the rest.';

  @override
  Future<int> run() async {
    Project? project;
    try {
      project = Project.find();
    } on CliError {
      project = null;
    }
    final checks = await doctorChecks(project);
    final ok = doctorOk(checks);
    if (argResults!['json'] as bool) {
      stdout.writeln(
        const JsonEncoder.withIndent('  ').convert({
          'ok': ok,
          'platform': Platform.operatingSystem,
          'app': ?project?.name,
          'checks': [for (final c in checks) c.toJson()],
        }),
      );
    } else {
      doctorReport(checks).forEach(stdout.writeln);
    }
    return ok ? 0 : 1;
  }
}

/// Where a narrated spec or a Dart reel of [project] aims at a box measured
/// by hand where a part the catalogue lists covers the same area
/// ([warnNarration], [warnDartBoxes]), one line each: the file, then what to
/// use instead. Nothing is flagged for a screen the catalogue has not drawn.
List<String> handBoxNotes(Project project) {
  final inventory = NarrationInventory.read(project);
  final out = <String>[];
  String where(File f) => f.path.startsWith('${project.root.path}/')
      ? f.path.substring(project.root.path.length + 1)
      : f.path;
  List<File> files(String dir, String ext) {
    final d = Directory(dir);
    if (!d.existsSync()) return const [];
    return [
      for (final f in d.listSync(recursive: ext == '.dart'))
        if (f is File &&
            f.path.endsWith(ext) &&
            !where(f).contains('/out/') &&
            !where(f).contains('/editor/') &&
            !where(f).contains('/.'))
          f,
    ]..sort((a, b) => a.path.compareTo(b.path));
  }

  for (final f in files('${project.reels}/specs', '.json')) {
    final Object? spec;
    try {
      spec = jsonDecode(f.readAsStringSync());
    } on FormatException {
      continue;
    }
    if (spec is! Map) continue;
    for (final p in warnNarration(spec.cast<String, Object?>(), inventory)) {
      out.add('${where(f)}: $p');
    }
  }
  for (final f in files(project.reels, '.dart')) {
    for (final p in warnDartBoxes(f.readAsStringSync(), inventory)) {
      out.add('${where(f)}:${p.line! + 1}: ${p.message}');
    }
  }
  return out;
}

/// Whether this machine has a font file where Linux keeps them: the
/// headless runner draws text the app does not bundle in one of these.
bool systemFonts() {
  final home = Platform.environment['HOME'];
  for (final path in [
    '/usr/share/fonts',
    '/usr/local/share/fonts',
    if (home != null) ...['$home/.fonts', '$home/.local/share/fonts'],
  ]) {
    final dir = Directory(path);
    if (!dir.existsSync()) continue;
    try {
      for (final f in dir.listSync(recursive: true)) {
        final name = f.path.toLowerCase();
        if (name.endsWith('.ttf') ||
            name.endsWith('.otf') ||
            name.endsWith('.ttc')) {
          return true;
        }
      }
    } on FileSystemException {
      // Unreadable: look in the next.
    }
  }
  return false;
}
