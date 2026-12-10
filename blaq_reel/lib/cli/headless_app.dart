// The headless build a `.reel` renders in: the app's Dart and assets as a
// bundle (`flutter build bundle`: no Xcode project, no Mac app), started in
// the runner every Flutter SDK carries (`flutter_tester`) with Impeller and
// Flutter GPU switched on, on the Mac's own GPU. The build leaves a small
// launcher beside the bundle, so `render`, `stills`, `export` and `repeat`
// start it as they start a Mac app: one path, the same environment.
//
// A bundle build packs its assets as Android's whatever platform is named,
// so on a Mac two things are put right after it: flutter_scene's Metal
// shaders are copied in, and the fragment shaders are compiled again for
// Metal.
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import '../src/export/warm.dart' show buildIdMark;
import 'build_inputs.dart';
import 'build_lock.dart';
import 'build_watch.dart';
import 'mac_app.dart';

/// The headless lane's name where a Mac build's mode is named: the build
/// lock, the build's log, the warm app's state.
const headlessMode = 'headless';

/// What the headless runner is on a machine: where Flutter keeps it, the
/// platform a bundle is built for, and the GPU it draws with.
class HeadlessHost {
  /// A host.
  const HeadlessHost({
    required this.engine,
    required this.target,
    required this.backend,
  });

  /// The engine folder under `bin/cache/artifacts/engine/` that holds the
  /// runner and the shader compiler (`darwin-x64`, both chips in one).
  final String engine;

  /// `flutter build bundle`'s `--target-platform`.
  final String target;

  /// The runner's `--impeller-backend`: `metal` on a Mac (its GPU), else
  /// `vulkan` (the software GPU built into the runner).
  final String backend;

  /// Whether it draws with Metal, so the bundle's shaders must be Metal's.
  bool get metal => backend == 'metal';

  /// This machine's; null where there is no runner to launch this way
  /// (Windows).
  static HeadlessHost? current() => of('${Abi.current()}');

  /// The host for [abi] (`macos_arm64`, `linux_x64`, …), or null.
  static HeadlessHost? of(String abi) => switch (abi) {
    'macos_arm64' || 'macos_x64' => const HeadlessHost(
      engine: 'darwin-x64',
      target: 'darwin',
      backend: 'metal',
    ),
    'linux_x64' => const HeadlessHost(
      engine: 'linux-x64',
      target: 'linux-x64',
      backend: 'vulkan',
    ),
    'linux_arm64' => const HeadlessHost(
      engine: 'linux-arm64',
      target: 'linux-arm64',
      backend: 'vulkan',
    ),
    _ => null,
  };
}

/// The headless build of the app at [root]: where it is, what it is made
/// from, and what is left to do once `flutter build bundle` has run.
class HeadlessBuild {
  /// The build of the app at [root] for [host] (this machine's).
  HeadlessBuild(
    this.root, {
    this.target = MacAppBuild.defaultTarget,
    HeadlessHost? host,
  }) : from = MacAppBuild(root, target: target),
       host =
           host ??
           HeadlessHost.current() ??
           (throw StateError(
             'The headless lane runs on macOS and Linux, not here '
             '(${Abi.current()}).',
           ));

  /// The app's folder.
  final String root;

  /// The entry point built.
  final String target;

  /// The machine it runs on.
  final HeadlessHost host;

  /// What it shares with the Mac build: where it is built, the files it
  /// is made from, the packages.
  final MacAppBuild from;

  /// Where it is built: the editor package, else the app's own folder.
  String get buildRoot => from.buildRoot;

  /// The build's folder.
  String get folder => '$buildRoot/build/headless';

  /// The bundle: the compiled Dart (`kernel_blob.bin`) and the assets.
  String get assets => '$folder/flutter_assets';

  /// The file a command launches: a shell script that starts the runner on
  /// the bundle. Written last, so its time is the build's.
  String get launcher => '$folder/render';

  /// What the build was made with (the Flutter SDK), kept to tell when
  /// that changes.
  String get madeWith => '$folder/build.json';

  /// What the last build read, kept: the files a change to which makes
  /// it stale.
  String get inputsFile => '$folder/inputs.json';

  /// A file that stands while a build runs and stays when one fails.
  String get unfinishedMark =>
      '$root/app_reels/out/build/.unfinished-$headlessMode';

  /// The build's log.
  String get logFile => '$root/app_reels/out/build/$headlessMode.log';

  /// The `flutter build` arguments: a debug bundle (the runner has no
  /// ahead-of-time mode), into [assets]. The folders are named whole:
  /// Flutter's build keeps a list of what it wrote by the path it was
  /// given, and clears a folder of everything a build under another
  /// spelling of the same path wrote.
  List<String> get buildArguments => [
    'build',
    'bundle',
    '--debug',
    '--target-platform',
    host.target,
    '--asset-dir',
    assets,
    '--depfile',
    '$folder/bundle.d',
    '-t',
    from.buildTarget,
  ];

  /// The Flutter SDK the app's packages were resolved with, and its
  /// version: what `package_config.json` says (`flutterRoot`, else the
  /// folder two above the `flutter` package). Null before a `pub get`.
  ({String root, String version})? get flutter {
    final config = from.packageConfig;
    if (config == null) return null;
    return flutterOf(config.readAsStringSync(), config.uri);
  }

  /// The runner in the SDK at [flutterRoot].
  String runnerIn(String flutterRoot) =>
      '$flutterRoot/bin/cache/artifacts/engine/${host.engine}/flutter_tester';

  /// Why the build must be made again, or null when it is current.
  String? staleBecause() {
    if (File(unfinishedMark).existsSync()) {
      return 'the last build did not finish';
    }
    final script = File(launcher);
    if (!script.existsSync() || !File('$assets/kernel_blob.bin').existsSync()) {
      return 'not built yet';
    }
    final now = flutter;
    final was = _madeWith();
    if (now != null &&
        (was == null || was.root != now.root || was.version != now.version)) {
      return 'Flutter changed since the build '
          '(${was?.version ?? 'unknown'} then, ${now.version} now)';
    }
    final built = script.lastModifiedSync();
    // What the build read, when it was kept: a change anywhere else (the
    // command line's own files) leaves it as it is.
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

  ({String root, String version})? _madeWith() {
    final f = File(madeWith);
    if (!f.existsSync()) return null;
    try {
      final j = jsonDecode(f.readAsStringSync()) as Map<String, Object?>;
      return (root: '${j['flutter']}', version: '${j['version']}');
    } on Object {
      return null;
    }
  }

  /// What is left once `flutter build bundle` has run: on a Mac the
  /// shaders are made Metal's, then the launcher is written. [log] hears
  /// what was done. Throws [StateError] when the SDK has no runner.
  Future<void> finish({void Function(String message)? log}) async {
    final sdk = flutter;
    if (sdk == null) {
      throw StateError(
        'No package_config.json for ${from.buildRoot} after the build, so '
        'the Flutter SDK cannot be found: run `flutter pub get` there.',
      );
    }
    final runner = runnerIn(sdk.root);
    if (!File(runner).existsSync()) {
      throw StateError(
        'This Flutter has no headless runner at $runner: run '
        '`flutter precache --universal`, then render again.',
      );
    }
    for (final part in ['kernel_blob.bin', 'AssetManifest.bin']) {
      if (!File('$assets/$part').existsSync()) {
        throw StateError(
          'The headless build left no $part in $assets: delete $folder and '
          'render again.',
        );
      }
    }
    final config = from.packageConfig!;
    if (host.metal) {
      final packages = packageRoots(config.readAsStringSync(), config.uri);
      final pack = addMetalPack(assets, packages['flutter_scene']);
      if (pack != null) log?.call(pack);
      final shaders = await shadersForMetal(
        assets: assets,
        impellerc:
            '${sdk.root}/bin/cache/artifacts/engine/${host.engine}/impellerc',
        packages: packages,
        appFolders: [buildRoot, root],
        flutterRoot: sdk.root,
      );
      if (shaders.done > 0) {
        log?.call('${shaders.done} shaders compiled for Metal');
      }
      for (final s in shaders.kept) {
        log?.call('  a shader kept as the bundle built it, not for Metal: $s');
      }
    }
    final kernel = File('$assets/kernel_blob.bin').statSync();
    final id =
        '$headlessMode:${kernel.size}:${kernel.modified.millisecondsSinceEpoch}';
    File(madeWith).writeAsStringSync(
      jsonEncode({
        'flutter': sdk.root,
        'version': sdk.version,
        'backend': host.backend,
      }),
    );
    final read = BuildInputs.record(
      depfiles: ['$folder/bundle.d'],
      packages: packageRoots(config.readAsStringSync(), config.uri),
      extra: [
        for (final p in {root, buildRoot, ...from.pathPackages()})
          '$p/pubspec.yaml',
      ],
      skip: [sdk.root, '$buildRoot/.dart_tool', '$buildRoot/build'],
    );
    if (read == null) {
      if (File(inputsFile).existsSync()) File(inputsFile).deleteSync();
    } else {
      read.save(inputsFile);
    }
    final tmp = File('$launcher.tmp')
      ..writeAsStringSync(
        launcherScript(
          runner: runner,
          backend: host.backend,
          assets: assets,
          packageConfig: config.path,
          buildId: id,
        ),
      );
    final mode = await Process.run('chmod', ['755', tmp.path]);
    if (mode.exitCode != 0) {
      throw StateError('Could not make ${tmp.path} runnable: ${mode.stderr}');
    }
    tmp.renameSync(launcher);
  }
}

/// The launcher's text: a shell script that names its build ([buildId],
/// which a warm app is told apart by) and becomes the runner, so the
/// process a command starts, watches and stops is the runner itself.
String launcherScript({
  required String runner,
  required String backend,
  required String assets,
  required String packageConfig,
  required String buildId,
}) {
  String q(String s) => "'${s.replaceAll("'", "'\\''")}'";
  return [
    '#!/bin/sh',
    '# Written by blaq_reel: starts this app\'s headless build in Flutter\'s',
    '# own runner. Made again by every build; not for editing.',
    'export $buildIdMark${q(buildId)}',
    [
      'exec',
      q(runner),
      '--enable-impeller',
      '--impeller-backend=$backend',
      '--enable-flutter-gpu',
      '--non-interactive',
      '--run-forever',
      '--disable-vm-service',
      q('--flutter-assets-dir=$assets'),
      q('--packages=$packageConfig'),
      q('$assets/kernel_blob.bin'),
    ].join(' '),
    '',
  ].join('\n');
}

/// The Flutter SDK [json] (a `package_config.json` at [at]) was written
/// for and its version; null when it names neither.
({String root, String version})? flutterOf(String json, Uri at) {
  final j = jsonDecode(json) as Map<String, Object?>;
  String folder(String uri) {
    final p = at.resolve(uri.endsWith('/') ? uri : '$uri/').toFilePath();
    return p.endsWith('/') ? p.substring(0, p.length - 1) : p;
  }

  String? root;
  if (j['flutterRoot'] case final String named when named.isNotEmpty) {
    root = folder(named);
  } else if (packageRoots(json, at)['flutter'] case final pkg?) {
    // <sdk>/packages/flutter
    root = Directory(pkg).parent.parent.path;
  }
  if (root == null) return null;
  var version = '${j['flutterVersion'] ?? ''}';
  if (version.isEmpty) {
    final f = File('$root/version');
    version = f.existsSync() ? f.readAsStringSync().trim() : 'unknown';
  }
  return (root: root, version: version);
}

/// Each package [json] (a `package_config.json` at [at]) names, with its
/// folder.
Map<String, String> packageRoots(String json, Uri at) {
  final j = jsonDecode(json) as Map<String, Object?>;
  return {
    for (final p
        in (j['packages'] as List? ?? const []).cast<Map<String, Object?>>())
      '${p['name']}': () {
        var uri = '${p['rootUri']}';
        if (!uri.endsWith('/')) uri = '$uri/';
        final path = at.resolve(uri).toFilePath();
        return path.endsWith('/') ? path.substring(0, path.length - 1) : path;
      }(),
  };
}

/// Copies flutter_scene's Metal shaders into the bundle at [assets] when
/// it carries flutter_scene's shaders without them (a bundle build packs
/// Android's set only, and on a Mac flutter_scene asks for Metal's by the
/// operating system's name). [flutterScene] is the package's folder.
/// Returns what it did in a line, or null when there was nothing to do.
/// Throws [StateError] when the package has no Metal set to copy.
String? addMetalPack(String assets, String? flutterScene) {
  const generated = 'flutter_scene_generated';
  const pack = 'metal_desktop';
  final into = Directory('$assets/packages/flutter_scene/$generated');
  if (!into.existsSync()) return null;
  final there = Directory('${into.path}/$pack');
  if (there.existsSync() && there.listSync().isNotEmpty) return null;
  final have = Directory('$flutterScene/$generated/$pack');
  if (flutterScene == null || !have.existsSync()) {
    throw StateError(
      'This flutter_scene has no Metal shaders to draw the 3D stage with '
      '(${have.path}): BlaqReel needs flutter_scene 0.24 or newer, which '
      'ships them.',
    );
  }
  var files = 0;
  for (final f in have.listSync(recursive: true).whereType<File>()) {
    final to = File('${there.path}${f.path.substring(have.path.length)}');
    to.parent.createSync(recursive: true);
    f.copySync(to.path);
    files++;
  }
  return "flutter_scene's Metal shaders added ($files files)";
}

/// Where the source of the bundle's shader [key] (its path inside the
/// bundle) is, or null: a package's (`packages/<name>/…`, in the package's
/// folder or its `lib/`), the app's own (in [appFolders]), or one Flutter
/// adds itself (`shaders/…`, from its material and widgets libraries).
String? shaderSource(
  String key, {
  required Map<String, String> packages,
  required List<String> appFolders,
  required String flutterRoot,
}) {
  final parts = key.split('/');
  final candidates = <String>[];
  if (parts.first == 'packages' && parts.length > 2) {
    final pkg = packages[parts[1]];
    final rest = parts.skip(2).join('/');
    if (pkg != null) candidates.addAll(['$pkg/$rest', '$pkg/lib/$rest']);
  } else {
    candidates.addAll([
      for (final a in appFolders) '$a/$key',
      for (final lib in ['material', 'widgets'])
        '$flutterRoot/packages/flutter/lib/src/$lib/$key',
    ]);
  }
  for (final c in candidates) {
    if (File(c).existsSync()) return c;
  }
  return null;
}

/// Compiles every fragment shader in the bundle at [assets] again for
/// Metal, from its source ([shaderSource]), with Flutter's own shader
/// compiler [impellerc] and the options the Flutter tool gives it for a
/// Mac. A shader whose source is not found, or that does not compile, is
/// left as the bundle built it and named in `kept` (it draws nothing on
/// Metal if the film uses it).
Future<({int done, List<String> kept})> shadersForMetal({
  required String assets,
  required String impellerc,
  required Map<String, String> packages,
  required List<String> appFolders,
  required String flutterRoot,
}) async {
  final dir = Directory(assets);
  final shaders =
      dir
          .listSync(recursive: true, followLinks: false)
          .whereType<File>()
          .where((f) => f.path.endsWith('.frag'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  if (shaders.isEmpty) return (done: 0, kept: const <String>[]);
  if (!File(impellerc).existsSync()) {
    return (
      done: 0,
      kept: ['all ${shaders.length}: no shader compiler at $impellerc'],
    );
  }
  final shaderLib = '${File(impellerc).parent.path}/shader_lib';
  var done = 0;
  final kept = <String>[];
  for (final out in shaders) {
    final key = out.path.substring(dir.path.length + 1);
    final source = shaderSource(
      key,
      packages: packages,
      appFolders: appFolders,
      flutterRoot: flutterRoot,
    );
    if (source == null) {
      kept.add('$key (its source was not found)');
      continue;
    }
    final tmp = '${out.path}.metal';
    Future<ProcessResult> compile(List<String> targets) =>
        Process.run(impellerc, [
          ...targets,
          '--iplr',
          '--sl=$tmp',
          '--spirv=$tmp.spirv',
          '--input=$source',
          '--input-type=frag',
          '--include=${File(source).parent.path}',
          '--include=$shaderLib',
        ]);
    // As the Flutter tool does for a Mac, and as it does when a shader
    // will not compile for the older renderer: once more without it.
    var r = await compile(['--sksl', '--runtime-stage-metal']);
    if (r.exitCode != 0) r = await compile(['--runtime-stage-metal']);
    final spirv = File('$tmp.spirv');
    if (spirv.existsSync()) spirv.deleteSync();
    if (r.exitCode != 0 || !File(tmp).existsSync()) {
      if (File(tmp).existsSync()) File(tmp).deleteSync();
      final said = '${r.stderr}'.trim().split('\n').first;
      kept.add('$key (${said.isEmpty ? 'it did not compile' : said})');
      continue;
    }
    File(tmp).renameSync(out.path);
    done++;
  }
  return (done: done, kept: kept);
}

/// Finds the app's headless build for a render, building it first when it
/// is missing or stale (unless [build] is false). Returns the launcher.
/// [log] hears what it does; a failed build throws [StateError] with the
/// end of its output. A build that does nothing for [stall] is stopped and
/// made once more; stuck twice, it throws. A null [stall] watches nothing.
Future<String> ensureHeadlessApp({
  required String root,
  String target = MacAppBuild.defaultTarget,
  bool build = true,
  Duration? stall = BuildWatch.defaultStall,
  void Function(String message)? log,
}) async {
  final b = HeadlessBuild(root, target: target);
  final lockPath = BuildLock.pathFor(root, headlessMode);
  // A build running now rewrites the bundle: never launch it half made.
  await BuildLock.waitWhileHeld(lockPath, waiting: log);
  if (build) await b.from.matchBlaqReel(log: log);
  final why = b.staleBecause();
  if (why != null) {
    if (!build) {
      if (!File(b.launcher).existsSync()) {
        throw StateError(
          'No headless build of the app in ${b.folder} ($why): leave out '
          '--no-build.',
        );
      }
      log?.call('the build is stale ($why); using it anyway (--no-build)');
    } else {
      final lock = await BuildLock.take(lockPath, waiting: log);
      try {
        final still = b.staleBecause();
        if (still == null) {
          log?.call('the build that was running made it current');
        } else {
          await runFlutterBuild(
            what: 'the headless bundle',
            name: 'headless build',
            arguments: b.buildArguments,
            workingDirectory: b.buildRoot,
            unfinishedMark: b.unfinishedMark,
            logFile: File(b.logFile),
            why: still,
            changedSince: b.from.changedSince,
            lock: lock,
            stall: stall,
            log: log,
            after: () => b.finish(log: log),
          );
        }
      } finally {
        lock.release();
      }
    }
  }
  return b.launcher;
}
