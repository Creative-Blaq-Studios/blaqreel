// The fast way into the command line: `app_reels/blaq_reel` (and
// `blaq_reel.cmd` on Windows), written by `init`.
//
// `dart run blaq_reel` compiles BlaqReel again on every call when it is a
// path dependency (as INSTALL sets it up), which takes 1.5 to 2.5 s before
// the command does anything, and more on a slow disk. The launcher runs
// what that compiled last time straight from pub's own snapshot, and hands
// over to `dart run blaq_reel` whenever the snapshot may be out of date:
// the program checks that first ([launchedStale]) and exits with
// [staleExit].
import 'dart:io';
import 'dart:isolate';

/// The first argument the launcher passes, so the program knows it was
/// started from a snapshot that may be out of date. A process the program
/// starts of itself (the browser host) never gets it.
const launcherFlag = '--blaq-reel-launcher';

/// The exit code that tells the launcher to hand over to `dart run`:
/// something the snapshot is made from changed, so nothing was run.
const staleExit = 75;

/// Why the snapshot this program runs from may be out of date, or null
/// when it is current: it was compiled by the Dart running it, and nothing
/// it is made from is newer (BlaqReel's own files, and the package files
/// `dart run` would have resolved again: the pubspecs, the lock and the
/// package config of the workspace and of [app]).
String? launchedStale({required String app}) {
  final snapshot = File(Platform.script.toFilePath());
  final String? lib;
  try {
    lib = Isolate.resolvePackageUriSync(
      Uri.parse('package:blaq_reel/'),
    )?.toFilePath();
  } on Object {
    return 'no package config';
  }
  if (lib == null) return 'no package config';
  return snapshotStale(
    snapshot: snapshot.path,
    dartVersion: Platform.version,
    package: Directory(lib).parent.path,
    app: app,
  );
}

/// Why [snapshot] (pub's
/// `<root>/.dart_tool/pub/bin/blaq_reel/blaq_reel.dart-<version>.snapshot`)
/// may not be what `dart run` would
/// compile now, or null when it is: made by [dartVersion]'s Dart, and newer
/// than every file under [package]'s `lib` and `bin`, its pubspec, and the
/// pubspecs, lock and package config of the workspace root and of [app].
String? snapshotStale({
  required String snapshot,
  required String dartVersion,
  required String package,
  required String app,
}) {
  final file = File(snapshot);
  if (!file.existsSync()) return 'no snapshot';
  final made = file.lastModifiedSync();
  final name = file.uri.pathSegments.last;
  final version = dartVersion.split(' ').first;
  if (name != 'blaq_reel.dart-$version.snapshot') {
    return 'compiled by another Dart ($name, running $version)';
  }
  final root = file.parent.parent.parent.parent.parent.path;
  final files = <String>[
    for (final dir in {root, app}) ...[
      '$dir/pubspec.yaml',
      '$dir/pubspec.lock',
      '$dir/pubspec_overrides.yaml',
    ],
    '$root/.dart_tool/package_config.json',
    '$package/pubspec.yaml',
  ];
  for (final f in files) {
    final stat = FileStat.statSync(f);
    if (stat.type != FileSystemEntityType.notFound &&
        stat.modified.isAfter(made)) {
      return '$f changed';
    }
  }
  for (final dir in ['$package/lib', '$package/bin']) {
    final d = Directory(dir);
    if (!d.existsSync()) continue;
    for (final e in d.listSync(recursive: true, followLinks: false)) {
      if (e is File && e.statSync().modified.isAfter(made)) {
        return '${e.path} changed';
      }
    }
  }
  return null;
}

/// The launcher for macOS and Linux, `app_reels/blaq_reel`: runs pub's
/// snapshot of BlaqReel straight while it is current, else `dart run
/// blaq_reel`. Run from the app's folder, as `dart run blaq_reel` is.
const launcherScript = r'''#!/bin/sh
# BlaqReel's command line, started fast (written by `dart run blaq_reel init`).
# `dart run blaq_reel` compiles BlaqReel again on every call; this runs what
# it compiled last time, straight, while nothing it is made from has changed,
# and otherwise hands over to `dart run blaq_reel`. Same commands, same
# arguments, from the app's folder: app_reels/blaq_reel <command> ...
root=$(cd "$(dirname "$0")" && pwd)
while [ "$root" != "/" ] && [ ! -d "$root/.dart_tool/pub/bin/blaq_reel" ]; do
  root=$(dirname "$root")
done
snap=$(ls -t "$root"/.dart_tool/pub/bin/blaq_reel/blaq_reel.dart-*.snapshot 2>/dev/null | head -n 1)
if [ -n "$snap" ]; then
  dart --packages="$root/.dart_tool/package_config.json" "$snap" --blaq-reel-launcher "$@"
  code=$?
  # 75: out of date, nothing was run.
  [ "$code" -ne 75 ] && exit "$code"
fi
exec dart run blaq_reel "$@"
''';

/// The launcher for Windows, `app_reels\blaq_reel.cmd`: the same as
/// [launcherScript].
const launcherCmd = r'''@echo off
rem BlaqReel's command line, started fast (written by `dart run blaq_reel init`).
rem Runs what `dart run blaq_reel` compiled last time, straight, while nothing
rem it is made from has changed; otherwise hands over to `dart run blaq_reel`.
setlocal
set "root=%~dp0."
:up
if exist "%root%\.dart_tool\pub\bin\blaq_reel\" goto found
for %%I in ("%root%\..") do set "parent=%%~fI"
if /i "%parent%"=="%root%" goto run
set "root=%parent%"
goto up
:found
set "snap="
for /f "delims=" %%F in ('dir /b /o-d "%root%\.dart_tool\pub\bin\blaq_reel\blaq_reel.dart-*.snapshot" 2^>nul') do if not defined snap set "snap=%root%\.dart_tool\pub\bin\blaq_reel\%%F"
if not defined snap goto run
call dart --packages="%root%\.dart_tool\package_config.json" "%snap%" --blaq-reel-launcher %*
if not errorlevel 75 exit /b %errorlevel%
if errorlevel 76 exit /b %errorlevel%
:run
dart run blaq_reel %*
''';

/// Writes the launchers into [appReels] (`app_reels/`), the shell one
/// executable, each only when missing or out of date; the names written.
List<String> writeLaunchers(String appReels) {
  final wrote = <String>[];
  for (final (name, body) in [
    ('blaq_reel', launcherScript),
    ('blaq_reel.cmd', launcherCmd.replaceAll('\n', '\r\n')),
  ]) {
    final f = File('$appReels/$name');
    if (f.existsSync() && f.readAsStringSync() == body) continue;
    f
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(body);
    wrote.add(name);
    if (name == 'blaq_reel' && !Platform.isWindows) {
      Process.runSync('chmod', ['+x', f.path]);
    }
  }
  return wrote;
}
