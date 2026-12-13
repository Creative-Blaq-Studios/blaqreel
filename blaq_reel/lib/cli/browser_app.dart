// The browser lane's build: the app's film package (`app_reels/editor/`)
// compiled for the web from `app_reels/web_main.dart`, into
// `app_reels/editor/build/web_reel/`. `blaq_reel render --lane browser`
// opens it in headless Chrome (`browser_host.dart`), which draws the film on
// the machine's GPU wherever Chrome reaches one: off a Mac, Flutter's own
// headless runner draws on the CPU.
//
// The build is a profile one: a release build shortens class names, and a
// script names a part by its widget's class.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'build_inputs.dart';
import 'build_lock.dart';
import 'build_watch.dart';
import 'headless_app.dart' show HeadlessHost, flutterOf, packageRoots;
import 'mac_app.dart';
import 'web_scan.dart';

/// The lane's build mode, as locks, logs and marks name it.
const browserMode = 'browser';

/// The web launcher `init` and the lane write, against the app's folder.
const webLauncher = 'app_reels/web_main.dart';

/// The web launcher's text for the app named [app]. (Its lines are
/// joined, not written as one block: a line here that began with `import`
/// would read as this file's own to anything that scans for them.)
String webLauncherText(String app) => [
  "// BlaqReel's browser lane for $app: the film drawn in headless Chrome, on",
  '// the machine\'s GPU where Chrome reaches one (`dart run blaq_reel render',
  '// <film>.reel --lane browser`). Built for the web from app_reels/editor/;',
  '// the host and the kit are the ones every lane draws with.',
  "import 'package:blaq_reel/web.dart';",
  '',
  "import 'host.dart';",
  "import 'kit.dart';",
  '',
  'void main() => blaqReelWeb(host: host, kit: kit);',
  '',
].join('\n');

/// The page the web build starts from: Flutter's own loader, and a line
/// telling the render command which GPU the browser draws with.
const webIndexHtml = '''
<!DOCTYPE html>
<html>
<head>
  <base href="\$FLUTTER_BASE_HREF">
  <meta charset="UTF-8">
  <title>BlaqReel</title>
  <script>
    (function () {
      var info = 'none: this browser has no WebGL2';
      try {
        var gl = document.createElement('canvas').getContext('webgl2');
        if (gl) {
          var e = gl.getExtension('WEBGL_debug_renderer_info');
          info = e ? gl.getParameter(e.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER);
        }
      } catch (err) { info = 'unknown: ' + err; }
      fetch('blaq_reel/gpu', { method: 'POST', body: info });
    })();
  </script>
</head>
<body>
  <script src="flutter_bootstrap.js" async></script>
</body>
</html>
''';

/// The web build of the app at [root].
class BrowserBuild {
  /// The build of the app at [root].
  BrowserBuild(this.root) : from = MacAppBuild(root, target: webLauncher);

  /// The app's folder.
  final String root;

  /// What it shares with the other builds: where it is built, the files
  /// it is made from, the packages.
  final MacAppBuild from;

  /// Where it is built: the editor package, else the app's own folder.
  String get buildRoot => from.buildRoot;

  /// The build's folder: what the render command serves.
  String get folder => '$buildRoot/build/web_reel';

  /// The page a render opens.
  String get index => '$folder/index.html';

  /// What the build was made with (the Flutter SDK) and when, kept beside
  /// the folder (Flutter clears the folder itself on a build).
  String get madeWith => '$buildRoot/build/web_reel.json';

  /// What the last build read, kept beside the folder: the files a
  /// change to which makes the build stale.
  String get inputsFile => '$buildRoot/build/web_reel.inputs.json';

  /// A file that stands while a build runs and stays when one fails.
  String get unfinishedMark =>
      '$root/app_reels/out/build/.unfinished-$browserMode';

  /// The build's log.
  String get logFile => '$root/app_reels/out/build/$browserMode.log';

  /// The `flutter build` arguments: the folder named whole, class names
  /// kept (profile), no trial WebAssembly compile, which takes minutes
  /// and is not used, and dart2js's lightest optimising (`-O1`, where
  /// Flutter's default is 4): on Khumio it built in 113 s against 152 s,
  /// drew the film at 41 ms a frame against 43 (three alternating
  /// renders), and drew every still the same to the byte (13 Dec 2026).
  List<String> get buildArguments => [
    'build',
    'web',
    '--profile',
    '--no-wasm-dry-run',
    '-O1',
    '-o',
    folder,
    '-t',
    from.buildTarget,
  ];

  /// Writes what a web build starts from when it is not there: the web
  /// launcher beside the host and the kit, and the page in the build
  /// root's `web/`. Returns what it wrote, against the app's folder.
  List<String> prepare() {
    final wrote = <String>[];
    final launcher = File('$root/$webLauncher');
    if (!launcher.existsSync()) {
      launcher
        ..createSync(recursive: true)
        ..writeAsStringSync(webLauncherText(_appName()));
      wrote.add(webLauncher);
    }
    final page = File('$buildRoot/web/index.html');
    if (!page.existsSync()) {
      page
        ..createSync(recursive: true)
        ..writeAsStringSync(webIndexHtml);
      wrote.add(
        page.path.startsWith('$root/')
            ? page.path.substring(root.length + 1)
            : page.path,
      );
    }
    return wrote;
  }

  String _appName() {
    final pubspec = File('$root/pubspec.yaml');
    if (!pubspec.existsSync()) return 'this app';
    final m = RegExp(
      r'^name:\s*(\S+)',
      multiLine: true,
    ).firstMatch(pubspec.readAsStringSync());
    return m?.group(1) ?? 'this app';
  }

  /// The Flutter SDK the app's packages were resolved with; null before a
  /// `pub get`.
  ({String root, String version})? get flutter {
    final config = from.packageConfig;
    if (config == null) return null;
    return flutterOf(config.readAsStringSync(), config.uri);
  }

  /// Why the build must be made again, or null when it is current.
  String? staleBecause() {
    if (File(unfinishedMark).existsSync()) {
      return 'the last build did not finish';
    }
    final made = File(madeWith);
    if (!made.existsSync() ||
        !File(index).existsSync() ||
        !File('$folder/main.dart.js').existsSync()) {
      return 'not built yet';
    }
    final now = flutter;
    String? was;
    try {
      was =
          '${(jsonDecode(made.readAsStringSync()) as Map<String, Object?>)['version']}';
    } on Object {
      was = null;
    }
    if (now != null && was != now.version) {
      return 'Flutter changed since the build '
          '(${was ?? 'unknown'} then, ${now.version} now)';
    }
    final built = made.lastModifiedSync();
    // What the build read, when it was kept: a change anywhere else (the
    // command line's own files, the Mac editor) leaves the page as it is.
    final kept = BuildInputs.load(inputsFile);
    final config = from.packageConfig;
    if (kept != null && config != null) {
      final why = kept.changed(
        packages: packageRoots(config.readAsStringSync(), config.uri),
        builtAt: built,
      );
      return why == null ? null : '$why since the build';
    }
    final src = from.newestSource();
    if (src != null && src.modified.isAfter(built)) {
      final p = src.path;
      return '${p.startsWith('$root/') ? p.substring(root.length + 1) : p} '
          'changed since the build';
    }
    return null;
  }

  /// Marks the build made, once `flutter build web` has run.
  void finish() {
    if (!File('$folder/main.dart.js').existsSync()) {
      throw StateError(
        'The web build left no main.dart.js in $folder: delete the folder '
        'and render again.',
      );
    }
    File(madeWith).writeAsStringSync(
      jsonEncode({
        'flutter': flutter?.root,
        'version': flutter?.version,
        'mode': 'profile',
      }),
    );
    final read = recordInputs();
    if (read == null) {
      final f = File(inputsFile);
      if (f.existsSync()) f.deleteSync();
    } else {
      read.save(inputsFile);
    }
  }

  /// What the build that has just ended read, from the depfiles Flutter
  /// left in the build root's `.dart_tool/flutter_build/`: the compiled
  /// code's (`dart2js.d`, the newest), and beside it the assets' and the
  /// page's. Flutter's own files are left to the version check, and what
  /// the build writes itself is left out. Null when there is no depfile
  /// or no packages.
  BuildInputs? recordInputs() {
    final config = from.packageConfig;
    final dir = Directory('$buildRoot/.dart_tool/flutter_build');
    if (config == null || !dir.existsSync()) return null;
    File? code;
    for (final d in dir.listSync().whereType<Directory>()) {
      final f = File('${d.path}/dart2js.d');
      if (!f.existsSync()) continue;
      if (code == null ||
          f.lastModifiedSync().isAfter(code.lastModifiedSync())) {
        code = f;
      }
    }
    if (code == null) return null;
    final at = code.parent.path;
    final packages = packageRoots(config.readAsStringSync(), config.uri);
    return BuildInputs.record(
      depfiles: [code.path, '$at/flutter_assets.d', '$at/web_resources.d'],
      packages: packages,
      extra: [
        for (final p in {root, buildRoot, ...from.pathPackages()})
          '$p/pubspec.yaml',
      ],
      skip: [?flutter?.root, '$buildRoot/.dart_tool', '$buildRoot/build'],
    );
  }
}

/// The browser lane's sound host: `package:blaq_reel/sound_host.dart`
/// compiled into the build root's `build/sound_host/`, started by each
/// render in Flutter's own runner (it makes the film's sound, which this
/// plain Dart program cannot: the film's model is Flutter's). It is made
/// from BlaqReel alone, so only a change of BlaqReel or Flutter makes it
/// again.
class SoundHostBuild {
  /// The sound host of the app at [root].
  SoundHostBuild(this.root) : from = MacAppBuild(root, target: webLauncher);

  /// The app's folder.
  final String root;

  /// Where it is built, and the packages.
  final MacAppBuild from;

  /// The build's folder.
  String get folder => '${from.buildRoot}/build/sound_host';

  /// The compiled program and its (empty) assets.
  String get assets => '$folder/flutter_assets';

  /// The compiled program.
  String get kernel => '$assets/kernel_blob.bin';

  /// The entry point, written into the build root's `.dart_tool/` (never
  /// a file of the app's).
  String get entry => '${from.buildRoot}/.dart_tool/blaq_reel/sound_main.dart';

  /// The build's log.
  String get logFile => '$root/app_reels/out/build/sound-host.log';

  /// What the last build read, kept: the files a change to which makes it
  /// stale.
  String get inputsFile => '$folder/inputs.json';

  /// The Flutter SDK the packages were resolved with.
  ({String root, String version})? get flutter {
    final config = from.packageConfig;
    if (config == null) return null;
    return flutterOf(config.readAsStringSync(), config.uri);
  }

  /// The folder under the SDK's `bin/cache/artifacts/engine/` that holds
  /// this machine's runner; null where Flutter ships none.
  static String? get engine =>
      HeadlessHost.current()?.engine ??
      (Platform.isWindows ? 'windows-x64' : null);

  /// The platform the sound host's bundle is built for: this machine's,
  /// as the headless lane's is. Left to Flutter's default (Android), the
  /// build runs the packages' build hooks for Android and stops where
  /// there is no Android SDK.
  static String? get target =>
      HeadlessHost.current()?.target ??
      (Platform.isWindows ? 'windows-x64' : null);

  /// The `flutter build` arguments: a debug bundle for this machine.
  List<String> get buildArguments => [
    'build',
    'bundle',
    '--debug',
    '--no-pub',
    if (target case final t?) ...['--target-platform', t],
    '--asset-dir',
    assets,
    '--depfile',
    '$folder/bundle.d',
    '-t',
    entry,
  ];

  /// Flutter's runner for this machine in the SDK at [flutterRoot].
  static String? runnerIn(String flutterRoot) {
    final e = engine;
    if (e == null) return null;
    return '$flutterRoot/bin/cache/artifacts/engine/$e/'
        'flutter_tester${Platform.isWindows ? '.exe' : ''}';
  }

  /// How a render starts it: the runner on the compiled program, with no
  /// drawing asked of it. Null when this machine has no runner.
  ({String executable, List<String> arguments})? get launch {
    final sdk = flutter, config = from.packageConfig;
    if (sdk == null || config == null) return null;
    final runner = runnerIn(sdk.root);
    if (runner == null) return null;
    return (
      executable: runner,
      arguments: [
        '--non-interactive',
        '--run-forever',
        '--disable-vm-service',
        '--flutter-assets-dir=$assets',
        '--packages=${config.path}',
        kernel,
      ],
    );
  }

  /// Why it must be made again, or null when it is current.
  String? staleBecause() {
    final built = File(kernel);
    if (!built.existsSync()) return 'not built yet';
    final stamp = File('$folder/build.json');
    String? was;
    try {
      was =
          '${(jsonDecode(stamp.readAsStringSync()) as Map<String, Object?>)['version']}';
    } on Object {
      was = null;
    }
    final now = flutter;
    if (now != null && was != now.version) return 'Flutter changed';
    // Against the stamp, written after every build: Flutter leaves the
    // kernel untouched when nothing it is made from changed, so the
    // kernel's own time would call it stale on every run after.
    final at = stamp.existsSync()
        ? stamp.lastModifiedSync()
        : built.lastModifiedSync();
    // What the build read, by package and hash, when it was kept: a
    // BlaqReel taken from git at a new revision lands in a new folder,
    // and the depfile's paths, in the old one, never change.
    final kept = BuildInputs.load(inputsFile);
    final config = from.packageConfig;
    if (kept != null && config != null) {
      return kept.changed(
        packages: packageRoots(config.readAsStringSync(), config.uri),
        builtAt: at,
      );
    }
    // What the build read, from its depfile: a change anywhere else in
    // BlaqReel (the 3D stage, the page) does not touch the sound host.
    // Flutter's own files are left to the version check above (each run
    // of `flutter` touches its engine stamp).
    final inputs = depfileInputs('$folder/bundle.d');
    if (inputs != null) {
      for (final f in inputs) {
        if (now != null && f.startsWith(now.root)) continue;
        final file = File(f);
        if (file.existsSync() && file.lastModifiedSync().isAfter(at)) {
          return f.contains('/blaq_reel/') || f.contains(r'\blaq_reel\')
              ? 'BlaqReel changed'
              : '${f.split(RegExp(r'[/\\]')).last} changed';
        }
      }
      return null;
    }
    final lib = config == null
        ? null
        : packageRoots(config.readAsStringSync(), config.uri)['blaq_reel'];
    if (lib != null) {
      for (final f in Directory('$lib/lib').listSync(recursive: true)) {
        if (f is File &&
            f.path.endsWith('.dart') &&
            f.lastModifiedSync().isAfter(at)) {
          return 'BlaqReel changed';
        }
      }
    }
    return null;
  }

  /// Makes it: a debug bundle of the entry point (`flutter build bundle`,
  /// which builds nothing native). [log] hears what it does. Throws
  /// [StateError] with the end of the build's output when it fails.
  Future<void> build({void Function(String message)? log}) async {
    File(entry)
      ..createSync(recursive: true)
      ..writeAsStringSync(
        "// Written by blaq_reel: the browser lane's sound. Not for editing.\n"
        "import 'package:blaq_reel/sound_host.dart';\n\n"
        'void main() => blaqReelSoundHost();\n',
      );
    final flutter = Platform.environment['FLUTTER'] ?? 'flutter';
    final watch = Stopwatch()..start();
    log?.call('building the sound host (${staleBecause() ?? 'again'})');
    final r = await Process.run(
      flutter,
      buildArguments,
      workingDirectory: from.buildRoot,
      runInShell: Platform.isWindows,
    );
    File(logFile)
      ..createSync(recursive: true)
      ..writeAsStringSync('${r.stdout}\n${r.stderr}');
    if (r.exitCode != 0 || !File(kernel).existsSync()) {
      final said = '${r.stdout}\n${r.stderr}'.trim().split('\n');
      throw StateError(
        'The sound host did not build:\n'
        '${said.skip(said.length > 12 ? said.length - 12 : 0).join('\n')}\n'
        '  log: $logFile',
      );
    }
    File(
      '$folder/build.json',
    ).writeAsStringSync(jsonEncode({'version': this.flutter?.version}));
    final config = from.packageConfig;
    final read = config == null
        ? null
        : BuildInputs.record(
            depfiles: ['$folder/bundle.d'],
            packages: packageRoots(config.readAsStringSync(), config.uri),
            skip: [?this.flutter?.root, '${from.buildRoot}/.dart_tool'],
          );
    if (read == null) {
      if (File(inputsFile).existsSync()) File(inputsFile).deleteSync();
    } else {
      read.save(inputsFile);
    }
    log?.call(
      'the sound host is built '
      '(${(watch.elapsedMilliseconds / 1000).toStringAsFixed(1)} s)',
    );
  }
}

/// Reads the imports a web build of the app at [root] would follow, from
/// the film's launcher (the host and the kit, before the launcher is
/// written), and says what stops that build: about a second, where the
/// build takes a minute and a half to say the same. Null when there is
/// nothing to read yet: no `pub get`, or neither a host nor a kit.
WebScan? scanAppForWeb(String root) {
  final b = BrowserBuild(root);
  final config = b.from.packageConfig;
  if (config == null) return null;
  final launcher = File('$root/$webLauncher');
  final entries = [
    if (launcher.existsSync())
      launcher.path
    else
      for (final f in ['$root/app_reels/host.dart', '$root/app_reels/kit.dart'])
        if (File(f).existsSync()) f,
  ];
  if (entries.isEmpty) return null;
  final text = config.readAsStringSync();
  // BlaqReel's own web side, which the launcher imports once it is written.
  if (packageRoots(text, config.uri)['blaq_reel'] case final pkg?
      when !launcher.existsSync()) {
    entries.add('$pkg/lib/web.dart');
  }
  final sdk = b.flutter;
  // What earlier scans read of the packages, which do not change while
  // the app resolves the same ones: a cold disk reads thousands of files
  // slowly, and all but the app's own are the same every time.
  final keptIn = File('${b.buildRoot}/.dart_tool/blaq_reel/web_scan.json');
  final key = '${sha1.convert(utf8.encode(text))} ${sdk?.version}';
  var kept = <String, Object?>{};
  try {
    final j = jsonDecode(keptIn.readAsStringSync()) as Map<String, Object?>;
    if (j['key'] == key) kept = (j['files'] as Map).cast<String, Object?>();
  } on Object {
    // None yet, or one that does not read: this scan makes it.
  }
  final had = kept.length;
  final scan = scanForWeb(
    root: root,
    entries: entries,
    packageConfig: text,
    packageConfigAt: config.uri,
    libraries: sdk == null
        ? WebLibraries.fallback
        : WebLibraries.read(sdk.root),
    kept: kept,
  );
  if (kept.length != had) {
    try {
      keptIn
        ..createSync(recursive: true)
        ..writeAsStringSync(jsonEncode({'key': key, 'files': kept}));
    } on Object {
      // Not kept this time: the next scan reads them again.
    }
  }
  return scan;
}

/// Why a web build failed, in a sentence, from its [log]: the native-only
/// library the app reaches and the packages it reaches it through, when the
/// compiler says so; null when it says nothing of the kind.
String? webBuildBlocker(String log) {
  final libs = <String>{};
  for (final m in RegExp(
    r"Dart library '(dart:[a-z_]+)' is not available on this platform",
  ).allMatches(log)) {
    libs.add(m.group(1)!);
  }
  if (libs.isEmpty) return null;
  // `a.dart => package:x => package:y => dart:ffi`: the packages on the
  // way, the app's own files left out.
  final through = <String>{};
  for (final m in RegExp(
    r'^\s+\S+ => (package:.+ => dart:[a-z_]+)\s*$',
    multiLine: true,
  ).allMatches(log)) {
    through.add(m.group(1)!);
    if (through.length == 3) break;
  }
  return 'This app does not compile for the web: it reaches '
      '${libs.join(' and ')}, which a browser does not have'
      '${through.isEmpty ? '' : ' (through ${through.join('; ')})'}. Give '
      'that part a web path (a conditional import), or render with --lane '
      'headless.';
}

/// Finds the app's web build for a render, building it first when it is
/// missing or stale (unless [build] is false). Returns its folder. [log]
/// hears what it does; a failed build throws [StateError] saying why. A
/// build that does nothing for [stall] is stopped and made once more.
Future<String> ensureBrowserApp({
  required String root,
  bool build = true,
  Duration? stall = BuildWatch.defaultStall,
  void Function(String message)? log,
}) async {
  final b = BrowserBuild(root);
  final lockPath = BuildLock.pathFor(root, browserMode);
  await BuildLock.waitWhileHeld(lockPath, waiting: log);
  if (build) {
    for (final f in b.prepare()) {
      log?.call('wrote $f');
    }
    await b.from.matchBlaqReel(log: log);
  }
  final why = b.staleBecause();
  if (why != null) {
    if (!build) {
      if (!File(b.index).existsSync()) {
        throw StateError(
          'No web build of the app in ${b.folder} ($why): leave out '
          '--no-build.',
        );
      }
      log?.call('the build is stale ($why); using it anyway (--no-build)');
    } else {
      // A second of reading before a minute and a half of building: what
      // a browser lacks stops the compile wherever the app reaches it.
      if (Platform.environment['BLAQ_REEL_WEB_SCAN'] != 'off') {
        if (scanAppForWeb(root) case final scan?) {
          if (!scan.ready) throw StateError(scan.blockedLines().join('\n'));
          log?.call(
            'read the film\'s imports (${scan.files} files, '
            '${scan.filesRead} opened, '
            '${(scan.ms / 1000).toStringAsFixed(1)} s): nothing a browser '
            'lacks',
          );
          if (scan.platformReads.length case final n when n > 0) {
            log?.call(
              '${n == 1 ? 'one line reads' : '$n lines read'} dart:io\'s '
              'Platform, which throws in a browser when run: dart run '
              'blaq_reel web-check lists ${n == 1 ? 'it' : 'them'}',
            );
          }
        }
      }
      final lock = await BuildLock.take(lockPath, waiting: log);
      try {
        final still = b.staleBecause();
        if (still == null) {
          log?.call('the build that was running made it current');
        } else {
          try {
            await runFlutterBuild(
              what: 'the web build',
              name: 'web build',
              arguments: b.buildArguments,
              workingDirectory: b.buildRoot,
              unfinishedMark: b.unfinishedMark,
              logFile: File(b.logFile),
              why: still,
              changedSince: b.from.changedSince,
              lock: lock,
              stall: stall,
              log: log,
              after: () async => b.finish(),
            );
          } on StateError {
            final said = File(b.logFile).existsSync()
                ? webBuildBlocker(File(b.logFile).readAsStringSync())
                : null;
            if (said != null) throw StateError('$said\n  log: ${b.logFile}');
            rethrow;
          }
        }
      } finally {
        lock.release();
      }
    }
  }
  // The sound host, made from BlaqReel alone: seconds, and seldom.
  final sound = SoundHostBuild(root);
  if (build && SoundHostBuild.engine != null && sound.staleBecause() != null) {
    final lock = await BuildLock.take(lockPath, waiting: log);
    try {
      if (sound.staleBecause() != null) await sound.build(log: log);
    } finally {
      lock.release();
    }
  }
  return b.folder;
}
