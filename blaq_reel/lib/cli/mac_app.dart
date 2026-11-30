// The built Mac app a `.reel` renders in (the app with BlaqReel inside,
// built from `app_reels/editor_main.dart`): found in the editor package's
// build folder (`app_reels/editor/`, which `blaq_reel init` makes), else in
// the app's own (an app that depends on BlaqReel directly), or built there
// when it is missing or older than what it is built from (the app's Dart,
// its assets, the Mac runner, the pubspecs, and the packages taken by
// path, BlaqReel among them).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'build_lock.dart';
import 'build_watch.dart';
import 'render_progress.dart' show clock;

/// The build `render`, `stills`, `export`, `repeat` and `edit` use unless
/// `--mode` names another: profile, whose Dart is compiled ahead of time,
/// so a render draws, captures and hashes its frames several times faster
/// than in a debug build, with the same pixels (all 600 frames of a test
/// film byte for byte the same in both).
const defaultBuildMode = 'profile';

/// What the build is made from, and when it was made.
class MacAppBuild {
  /// The build of the app at [root] in [mode] (`debug`, `profile`,
  /// `release`).
  MacAppBuild(
    this.root, {
    this.mode = defaultBuildMode,
    this.target = defaultTarget,
  });

  /// The entry point a `.reel` renders through: the editor, whose build
  /// renders when launched with `BLAQ_REEL_RENDER`.
  static const defaultTarget = 'app_reels/editor_main.dart';

  /// The app's folder.
  final String root;

  /// Where the Mac app is built: the editor package `blaq_reel init` makes
  /// (`app_reels/editor/`) when there is one, else the app's own folder.
  String get buildRoot {
    final editor = '$root/$editorPackageFolder';
    return File('$editor/pubspec.yaml').existsSync() ? editor : root;
  }

  /// The editor package's folder, against the app's.
  static const editorPackageFolder = 'app_reels/editor';

  /// [target] (against the app's folder) as the build in [buildRoot]
  /// names it: `../editor_main.dart` from the editor package.
  String get buildTarget {
    final from = buildRoot == root
        ? const <String>[]
        : editorPackageFolder.split('/');
    final to = target.split('/');
    var common = 0;
    while (common < from.length &&
        common < to.length - 1 &&
        from[common] == to[common]) {
      common++;
    }
    return [
      for (var i = common; i < from.length; i++) '..',
      ...to.skip(common),
    ].join('/');
  }

  /// The build mode.
  final String mode;

  /// The entry point built.
  final String target;

  /// `Debug`, `Profile` or `Release`.
  String get folder => mode[0].toUpperCase() + mode.substring(1);

  /// The build's products folder.
  String get products => '$buildRoot/build/macos/Build/Products/$folder';

  /// The one `.app` in [products]; null when there is none (or several).
  Directory? get bundle {
    final d = Directory(products);
    if (!d.existsSync()) return null;
    final apps = d
        .listSync()
        .whereType<Directory>()
        .where((a) => a.path.endsWith('.app'))
        .toList();
    return apps.length == 1 ? apps.single : null;
  }

  /// When the build in [app] was made: its newest product (the
  /// executable, the compiled Dart, the App framework).
  static DateTime? builtAt(Directory app) {
    DateTime? newest;
    for (final p in [
      'Contents/Frameworks/App.framework/Resources/flutter_assets/kernel_blob.bin',
      'Contents/Frameworks/App.framework/Versions/A/App',
      'Contents/Frameworks/App.framework/App',
      'Contents/Info.plist',
      ..._executables(app),
    ]) {
      final f = File('${app.path}/$p');
      if (!f.existsSync()) continue;
      final t = f.lastModifiedSync();
      if (newest == null || t.isAfter(newest)) newest = t;
    }
    return newest;
  }

  static List<String> _executables(Directory app) {
    final d = Directory('${app.path}/Contents/MacOS');
    if (!d.existsSync()) return const [];
    return [
      for (final f in d.listSync().whereType<File>())
        'Contents/MacOS/${f.uri.pathSegments.last}',
    ];
  }

  /// Every file the build is made from, as folders to walk (with the file
  /// endings that count, or all) and single files.
  List<SourceSet> sources() {
    final sets = <SourceSet>[
      SourceSet.files([
        for (final n in [
          'pubspec.yaml',
          'pubspec.lock',
          'pubspec_overrides.yaml',
        ])
          '$root/$n',
      ]),
      SourceSet('$root/lib'),
      SourceSet('$root/app_reels', endings: const ['.dart']),
      SourceSet('$root/assets'),
      SourceSet(
        '$buildRoot/macos',
        skip: const ['Pods', 'ephemeral', 'xcuserdata', 'build'],
      ),
      if (buildRoot != root)
        SourceSet.files([
          for (final n in [
            'pubspec.yaml',
            'pubspec.lock',
            'pubspec_overrides.yaml',
          ])
            '$buildRoot/$n',
        ]),
    ];
    final workspace = _workspaceRoot();
    if (workspace != null && workspace != root) {
      sets.add(
        SourceSet.files([
          for (final n in [
            'pubspec.yaml',
            'pubspec.lock',
            'pubspec_overrides.yaml',
          ])
            '$workspace/$n',
        ]),
      );
    }
    for (final pkg in pathPackages()) {
      if (pkg == root || pkg == buildRoot) continue;
      sets
        ..add(SourceSet.files(['$pkg/pubspec.yaml']))
        ..add(SourceSet('$pkg/lib'))
        ..add(SourceSet('$pkg/assets'));
    }
    return sets;
  }

  /// Brings the editor package's BlaqReel to the git revision the app's
  /// own lock names, when both take it from git and the two differ. The
  /// editor package has a lock of its own, which `flutter pub upgrade` in
  /// the app never touches: without this the render app goes on being
  /// built with the BlaqReel it was first given, whatever the app moves
  /// to. Runs `flutter pub upgrade blaq_reel` in it and says so through
  /// [log]; the changed lock then makes the build stale. Returns the
  /// revision the editor package takes after, or null when there was
  /// nothing to do.
  Future<String?> matchBlaqReel({void Function(String message)? log}) async {
    if (buildRoot == root) return null;
    final appLock = File('${_workspaceRoot() ?? root}/pubspec.lock');
    final editorLock = File('$buildRoot/pubspec.lock');
    if (!appLock.existsSync() || !editorLock.existsSync()) return null;
    final want = lockedBlaqReelRevision(appLock.readAsStringSync());
    final have = lockedBlaqReelRevision(editorLock.readAsStringSync());
    if (want == null || have == null || want == have) return null;
    String short(String r) => r.length > 7 ? r.substring(0, 7) : r;
    log?.call(
      'the render app takes BlaqReel ${short(have)} and the app '
      '${short(want)}: flutter pub upgrade blaq_reel in '
      '$editorPackageFolder',
    );
    final r = await Process.run('flutter', [
      'pub',
      'upgrade',
      'blaq_reel',
    ], workingDirectory: buildRoot);
    if (r.exitCode != 0) {
      log?.call(
        '  it failed, so the render app keeps ${short(have)}: '
        '${'${r.stderr}'.trim().split('\n').last}',
      );
      return have;
    }
    final now = lockedBlaqReelRevision(editorLock.readAsStringSync()) ?? have;
    if (now != want) {
      log?.call(
        '  the render app now takes ${short(now)}, the newest on its '
        'branch; the app takes ${short(want)}: flutter pub upgrade '
        'blaq_reel in the app too, so the two match',
      );
    }
    return now;
  }

  /// The folder holding the workspace's pubspec (`workspace:`), when the
  /// app is a workspace member.
  String? _workspaceRoot() {
    var d = Directory(root).absolute.parent;
    for (var i = 0; i < 4; i++) {
      final p = File('${d.path}/pubspec.yaml');
      if (p.existsSync() &&
          RegExp(
            r'^workspace:',
            multiLine: true,
          ).hasMatch(p.readAsStringSync())) {
        return d.path;
      }
      if (d.parent.path == d.path) break;
      d = d.parent;
    }
    return null;
  }

  /// The packages the app takes from folders of their own (path
  /// dependencies, overrides, workspace members), as their folders: what
  /// `package_config.json` names outside the pub cache and the Flutter
  /// SDK.
  List<String> pathPackages() {
    final f = packageConfig;
    return f == null ? const [] : packageFolders(f.readAsStringSync(), f.uri);
  }

  /// The `package_config.json` the build's packages are found with: the
  /// editor package's, else the app's, else the workspace's; null before a
  /// `pub get`.
  File? get packageConfig {
    for (final c in [
      if (buildRoot != root) '$buildRoot/.dart_tool/package_config.json',
      '$root/.dart_tool/package_config.json',
      if (_workspaceRoot() case final w?) '$w/.dart_tool/package_config.json',
    ]) {
      final f = File(c);
      if (f.existsSync()) return f;
    }
    return null;
  }

  /// The folders [json] (a `package_config.json` at [at]) names outside
  /// the pub cache and the Flutter SDK.
  static List<String> packageFolders(String json, Uri at) {
    final j = jsonDecode(json) as Map<String, Object?>;
    final packages = [
      for (final p in (j['packages'] as List? ?? const []))
        (p as Map).cast<String, Object?>(),
    ];
    String folderOf(Map<String, Object?> p) {
      var uri = '${p['rootUri']}';
      if (!uri.endsWith('/')) uri = '$uri/';
      final path = at.resolve(uri).toFilePath();
      return path.endsWith('/') ? path.substring(0, path.length - 1) : path;
    }

    String? sdk;
    for (final p in packages) {
      if (p['name'] == 'flutter') {
        final f = folderOf(p); // <sdk>/packages/flutter
        sdk = Directory(f).parent.parent.path;
      }
    }
    return [
      for (final p in packages)
        if (folderOf(p) case final f
            when !f.contains('/.pub-cache/') &&
                !f.contains('/pub-cache/') &&
                (sdk == null || !f.startsWith('$sdk/')))
          f,
    ];
  }

  /// The newest file the build is made from.
  ({String path, DateTime modified})? newestSource() {
    ({String path, DateTime modified})? newest;
    for (final set in sources()) {
      for (final f in set.files()) {
        final t = f.lastModifiedSync();
        if (newest == null || t.isAfter(newest.modified)) {
          newest = (path: f.path, modified: t);
        }
      }
    }
    return newest;
  }

  /// A source changed after [started] (when a build began), so the build
  /// that has just ended may not hold it: its path, or null. A build is
  /// newer than a file edited while it ran, so [staleBecause] would call it
  /// current.
  String? changedSince(DateTime started) {
    for (final set in sources()) {
      for (final f in set.files()) {
        if (writtenByBuild(f.path)) continue;
        if (f.lastModifiedSync().isAfter(started)) return _rel(f.path);
      }
    }
    return null;
  }

  /// Whether the build writes [path] itself (Swift packages resolved, the
  /// plugins' registrant, the generated Flutter files, the locks a `pub
  /// get` inside the build touches): a change to it during a build is the
  /// build's own, not an edit.
  static bool writtenByBuild(String path) =>
      path.endsWith('/Package.resolved') ||
      path.endsWith('/Podfile.lock') ||
      path.endsWith('/pubspec.lock') ||
      path.endsWith('/package_config.json') ||
      path.contains('/ephemeral/') ||
      path.contains('GeneratedPluginRegistrant') ||
      path.contains('/.flutter-plugins');

  /// Why the build must be made again, or null when it is current.
  String? staleBecause() {
    if (File(unfinishedMark).existsSync()) {
      return 'the last build did not finish';
    }
    final app = bundle;
    if (app == null) {
      return Directory(products).existsSync()
          ? 'no single .app in $products'
          : 'not built yet';
    }
    final built = builtAt(app);
    if (built == null) return 'the build in ${app.path} is incomplete';
    final src = newestSource();
    if (src != null && src.modified.isAfter(built)) {
      return '${_rel(src.path)} changed since the build '
          '(${_when(src.modified)} against ${_when(built)})';
    }
    return null;
  }

  String _rel(String p) =>
      p.startsWith('$root/') ? p.substring(root.length + 1) : p;

  static String _when(DateTime t) => t.toIso8601String().substring(0, 19);

  /// A file that stands while a build runs and stays when one fails: the
  /// bundle it leaves can be newer than every source, yet half made.
  String get unfinishedMark => '$root/app_reels/out/build/.unfinished-$mode';

  /// The `flutter build` arguments.
  List<String> get buildArguments => [
    'build',
    'macos',
    '--$mode',
    // The render app has no use for a smaller icon font, and the step that
    // makes it (font-subset) once hung a build for 45 minutes.
    '--no-tree-shake-icons',
    '-t',
    buildTarget,
  ];
}

/// The git revision [lock] (a `pubspec.lock`'s text) takes `blaq_reel`
/// at; null when it takes it some other way (a path, a version) or not at
/// all.
String? lockedBlaqReelRevision(String lock) {
  final m = RegExp(
    r'^  blaq_reel:\n((?:    .*(?:\n|$))+)',
    multiLine: true,
  ).firstMatch(lock);
  if (m == null) return null;
  final block = m.group(1)!;
  if (!RegExp(r'^    source: git\s*$', multiLine: true).hasMatch(block)) {
    return null;
  }
  return RegExp(
    r'^\s+resolved-ref: "?([0-9a-f]+)"?\s*$',
    multiLine: true,
  ).firstMatch(block)?.group(1);
}

/// Files a build is made from: a folder walked (skipping hidden folders,
/// `build` and the names in [skip]), keeping files with one of [endings]
/// (all, when empty); or a list of single files.
class SourceSet {
  /// The folder [folder].
  const SourceSet(this.folder, {this.endings = const [], this.skip = const []})
    : single = const [];

  /// Single files.
  const SourceSet.files(this.single)
    : folder = null,
      endings = const [],
      skip = const [];

  /// The folder walked; null for single files.
  final String? folder;

  /// The file endings that count.
  final List<String> endings;

  /// Folder names not walked.
  final List<String> skip;

  /// The single files.
  final List<String> single;

  /// The files there now.
  Iterable<File> files() sync* {
    for (final s in single) {
      final f = File(s);
      if (f.existsSync()) yield f;
    }
    final d = folder == null ? null : Directory(folder!);
    if (d == null || !d.existsSync()) return;
    yield* _walk(d);
  }

  Iterable<File> _walk(Directory d) sync* {
    List<FileSystemEntity> entries;
    try {
      entries = d.listSync(followLinks: false);
    } on FileSystemException {
      return;
    }
    for (final e in entries) {
      final name = e.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (e is Directory) {
        if (name.startsWith('.') || name == 'build' || skip.contains(name)) {
          continue;
        }
        yield* _walk(e);
      } else if (e is File) {
        if (name.startsWith('.')) continue;
        if (endings.isEmpty || endings.any(name.endsWith)) yield e;
      }
    }
  }
}

/// Finds the app's Mac build for a render, building it first when it is
/// missing or stale (unless [build] is false). Returns the executable.
/// [log] hears what it does; a failed build throws [StateError] with the
/// end of its output. A build that does nothing for [stall] (no CPU, no
/// output: [BuildWatch]) is stopped and made once more; stuck twice, it
/// throws. A null [stall] watches nothing.
Future<String> ensureMacApp({
  required String root,
  String mode = defaultBuildMode,
  String target = MacAppBuild.defaultTarget,
  bool build = true,
  Duration? stall = BuildWatch.defaultStall,
  void Function(String message)? log,
}) async {
  final b = MacAppBuild(root, mode: mode, target: target);
  // A build of this app running now rewrites the bundle: never launch it
  // half made, nor judge it, until that build is done.
  await BuildLock.waitWhileHeld(BuildLock.pathFor(root, mode), waiting: log);
  if (build) await b.matchBlaqReel(log: log);
  final why = b.staleBecause();
  if (why != null) {
    if (!build) {
      if (b.bundle == null) {
        throw StateError(
          'No Mac build of the app in ${b.products} ($why). Build it '
          '(cd ${b.buildRoot} && flutter build macos --$mode -t '
          '${b.buildTarget}), or leave out --no-build.',
        );
      }
      log?.call('the build is stale ($why); using it anyway (--no-build)');
    } else {
      if (!Directory('${b.buildRoot}/macos').existsSync()) {
        throw StateError(
          'No macOS target to build the editor from (${b.buildRoot}/macos): '
          'run `dart run blaq_reel init`, which makes app_reels/editor/.',
        );
      }
      // One build of this app at a time: a second waits for the first,
      // then builds only if the first left something out.
      final lock = await BuildLock.take(
        BuildLock.pathFor(root, mode),
        waiting: log,
      );
      try {
        final still = b.staleBecause();
        if (still == null) {
          log?.call('the build that was running made it current');
        } else {
          await runFlutterBuild(
            what: 'the Mac app',
            name: 'Mac build',
            arguments: b.buildArguments,
            workingDirectory: b.buildRoot,
            unfinishedMark: b.unfinishedMark,
            logFile: File('$root/app_reels/out/build/macos-$mode.log'),
            why: still,
            changedSince: b.changedSince,
            lock: lock,
            stall: stall,
            log: log,
            stuckAdvice: 'Close Xcode and other builds, then run it again',
          );
        }
      } finally {
        lock.release();
      }
    }
  }
  final app = b.bundle;
  if (app == null) {
    throw StateError('No .app in ${b.products} after the build.');
  }
  return executableOf(app);
}

/// One `flutter build` ([arguments], run in [workingDirectory]) under
/// [lock]: [what] it makes (`the Mac app`) and its [name] (`Mac build`)
/// word the messages, [why] says what made it stale, and its output goes
/// to [logFile]. It is built again while [changedSince] names a source
/// changed during it (three rounds at most), stopped and made once more
/// when it does nothing for [stall], and [after] runs once it is made
/// (what the build leaves to do). [unfinishedMark] stands until all of it
/// is done. A failed build throws [StateError] with the end of its output.
Future<void> runFlutterBuild({
  required String what,
  required String name,
  required List<String> arguments,
  required String workingDirectory,
  required String unfinishedMark,
  required File logFile,
  required String why,
  required String? Function(DateTime started) changedSince,
  required BuildLock lock,
  Duration? stall,
  void Function(String message)? log,
  Future<void> Function()? after,
  String stuckAdvice = 'Stop other builds, then run it again',
}) async {
  logFile.createSync(recursive: true);
  File(unfinishedMark)
    ..createSync(recursive: true)
    ..writeAsStringSync('$pid\n');
  log?.call(
    'building $what ($why): flutter ${arguments.join(' ')}; '
    'log ${logFile.path}',
  );
  final watch = Stopwatch()..start();
  final sink = logFile.openWrite();
  // A file edited while the build runs may not be in it, yet the build
  // ends newer than the file: build again, at most twice, until nothing
  // changed during one.
  for (var round = 1; ; round++) {
    final started = DateTime.now();
    for (var attempt = 1; ; attempt++) {
      // At the Mac's ordinary priority: every render, still and board
      // waits on this build, and at a low one it gave way to everything
      // else on a busy Mac (a 60 s build took 4 to 15 minutes).
      final p = await Process.start(
        'flutter',
        arguments,
        workingDirectory: workingDirectory,
      );
      lock.build = p;
      final watchdog = stall == null ? null : BuildWatch(p, stall: stall);
      // A build says little for minutes: say it is still going.
      final heartbeat = Timer.periodic(
        const Duration(seconds: 30),
        (_) => log?.call(
          'still building: ${clock(watch.elapsedMilliseconds / 1000)} so far',
        ),
      );
      final tail = <String>[];
      void keep(String l) {
        sink.writeln(l);
        watchdog?.heard(l);
        tail.add(l);
        if (tail.length > 30) tail.removeAt(0);
      }

      final a = p.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(keep)
          .asFuture<void>();
      final c = p.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(keep)
          .asFuture<void>();
      final stuck = await Future.any<String?>([
        p.exitCode.then((_) => null),
        if (watchdog != null) watchdog.hung,
      ]);
      heartbeat.cancel();
      if (stuck != null) {
        final minutes = stall!.inSeconds / 60;
        final where = stuck.isEmpty ? '' : ' (its last line: "$stuck")';
        sink.writeln(
          'blaq_reel: the build did nothing for '
          '${minutes.toStringAsFixed(minutes == minutes.roundToDouble() ? 0 : 1)} '
          'min$where: stopped',
        );
        await watchdog!.stop();
        await p.exitCode.timeout(
          const Duration(seconds: 10),
          onTimeout: () => -1,
        );
        await a.catchError((Object _) {});
        await c.catchError((Object _) {});
        if (attempt == 1) {
          log?.call(
            'the build was stuck: nothing happened for '
            '${stall.inSeconds} s$where; stopped it, building once more',
          );
          continue;
        }
        await sink.close();
        throw StateError(
          'The $name got stuck twice: nothing happened for '
          '${stall.inSeconds} s$where (${logFile.path}). $stuckAdvice; '
          '--build-stall off waits forever.',
        );
      }
      watchdog?.done();
      final code = await p.exitCode;
      // Taken as futures when listened to: one taken after its stream
      // ended would never complete, and the command would just stop.
      await a.catchError((Object _) {});
      await c.catchError((Object _) {});
      if (code != 0) {
        await sink.close();
        throw StateError(
          'The $name failed (exit $code; ${logFile.path}):\n'
          '${tail.join('\n')}',
        );
      }
      break;
    }
    final during = changedSince(started);
    if (during == null || round == 3) break;
    log?.call('$during changed during the build: building again');
  }
  await sink.close();
  lock.build = null;
  await after?.call();
  File(unfinishedMark).deleteSync();
  log?.call(
    'built in ${(watch.elapsedMilliseconds / 1000).toStringAsFixed(0)} s',
  );
}

/// The executable inside the bundle [app], as its Info.plist names it.
String executableOf(Directory app) {
  final plist = File('${app.path}/Contents/Info.plist');
  final name = plist.existsSync()
      ? RegExp(
          r'<key>CFBundleExecutable</key>\s*<string>([^<]+)</string>',
        ).firstMatch(plist.readAsStringSync())?.group(1)
      : null;
  final bin = File('${app.path}/Contents/MacOS/$name');
  if (name == null || !bin.existsSync()) {
    throw StateError('No executable in ${app.path}.');
  }
  return bin.path;
}

/// The app's folder for [script]: the nearest folder above it holding a
/// `pubspec.yaml` and an `app_reels` folder; else [fallback].
String appRootOf(String script, String fallback) {
  var d = File(script).absolute.parent;
  for (var i = 0; i < 8; i++) {
    if (File('${d.path}/pubspec.yaml').existsSync() &&
        Directory('${d.path}/app_reels').existsSync()) {
      return d.path;
    }
    if (d.parent.path == d.path) break;
    d = d.parent;
  }
  return fallback;
}
