import 'dart:io';

import 'package:blaq_reel/cli/launcher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tmp;
  late String root, app, package, snapshot;
  const version = '3.99.0 (stable) on "macos_arm64"';
  final past = DateTime.now().subtract(const Duration(hours: 1));

  /// A file at [path], last changed at [at] (an hour ago by default).
  void file(String path, {DateTime? at}) {
    File(path)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('x')
      ..setLastModifiedSync(at ?? past);
  }

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('blaq_reel_launcher_test');
    root = '${tmp.path}/workspace';
    app = '$root/app';
    package = '${tmp.path}/blaq_reel';
    for (final f in [
      '$root/pubspec.yaml',
      '$root/pubspec.lock',
      '$root/.dart_tool/package_config.json',
      '$app/pubspec.yaml',
      '$package/pubspec.yaml',
      '$package/lib/cli/cli.dart',
      '$package/bin/blaq_reel.dart',
    ]) {
      file(f);
    }
    snapshot =
        '$root/.dart_tool/pub/bin/blaq_reel/blaq_reel.dart-3.99.0.snapshot';
    file(snapshot, at: DateTime.now().subtract(const Duration(minutes: 1)));
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  String? stale() => snapshotStale(
    snapshot: snapshot,
    dartVersion: version,
    package: package,
    app: app,
  );

  group('snapshotStale', () {
    test('a snapshot newer than everything it is made from is current', () {
      // Given a snapshot compiled after every source and package file
      // Then it is current
      expect(stale(), isNull);
    });

    test('a changed BlaqReel file makes it stale', () {
      // Given a file of the command line changed after the snapshot
      file('$package/lib/cli/cli.dart', at: DateTime.now());

      // Then it is stale, naming the file
      expect(stale(), contains('cli.dart'));
    });

    test('a changed lock or app pubspec makes it stale', () {
      // Given the workspace's lock changed after the snapshot
      file('$root/pubspec.lock', at: DateTime.now());
      expect(stale(), contains('pubspec.lock'));

      // Given instead the app's own overrides appear
      file('$root/pubspec.lock');
      file('$app/pubspec_overrides.yaml', at: DateTime.now());
      expect(stale(), contains('pubspec_overrides.yaml'));
    });

    test('a snapshot from another Dart is stale', () {
      // Given the running Dart is another version than the snapshot's name
      final other = snapshotStale(
        snapshot: snapshot,
        dartVersion: '3.98.1 (stable)',
        package: package,
        app: app,
      );

      // Then it is stale, naming both
      expect(other, contains('another Dart'));
    });

    test('no snapshot is stale', () {
      File(snapshot).deleteSync();
      expect(stale(), 'no snapshot');
    });
  });

  group('writeLaunchers', () {
    test('writes both launchers once, the shell one executable', () {
      // Given an app_reels folder
      final reels = '${tmp.path}/app_reels';

      // When the launchers are written twice
      final first = writeLaunchers(reels);
      final second = writeLaunchers(reels);

      // Then both are written the first time and left alone the second
      expect(first, ['blaq_reel', 'blaq_reel.cmd']);
      expect(second, isEmpty);
      expect(File('$reels/blaq_reel.cmd').readAsStringSync(), contains('\r\n'));
      if (!Platform.isWindows) {
        final mode = File('$reels/blaq_reel').statSync().modeString();
        expect(mode[2], 'x');
      }
    });
  });

  group(
    'the shell launcher',
    () {
      late String launcher, log;

      /// Runs the launcher with a stand-in `dart` that logs its arguments
      /// and exits with [fast] when run on the snapshot, 0 for `dart run`.
      Future<(int, List<String>)> launch(List<String> args, int fast) async {
        final bin = '${tmp.path}/bin';
        Directory(bin).createSync(recursive: true);
        File('$bin/dart')
          ..writeAsStringSync(
            '#!/bin/sh\n'
            'echo "\$*" >> "$log"\n'
            '[ "\$1" = run ] && exit 0\n'
            'exit $fast\n',
          )
          ..setLastModifiedSync(past);
        Process.runSync('chmod', ['+x', '$bin/dart']);
        final r = await Process.run(
          launcher,
          args,
          workingDirectory: app,
          environment: {'PATH': '$bin:/usr/bin:/bin'},
        );
        final lines = File(log).existsSync()
            ? File(log).readAsLinesSync()
            : <String>[];
        return (r.exitCode, lines);
      }

      setUp(() {
        writeLaunchers('$app/app_reels');
        launcher = '$app/app_reels/blaq_reel';
        log = '${tmp.path}/dart.log';
      });

      test('runs the snapshot straight, passing the arguments', () async {
        // Given a current snapshot (the program exits 0)
        final (code, calls) = await launch(['render', 'a b.reel'], 0);

        // Then the snapshot is run once, with the package config and the flag
        expect(code, 0);
        expect(calls, hasLength(1));
        expect(calls.single, contains('--packages=$root/.dart_tool/'));
        expect(calls.single, contains(snapshot));
        expect(calls.single, endsWith('$launcherFlag render a b.reel'));
      });

      test('hands over to dart run when the snapshot is stale', () async {
        // Given the program says the snapshot is out of date
        final (code, calls) = await launch(['doctor'], staleExit);

        // Then `dart run blaq_reel` runs the command instead
        expect(code, 0);
        expect(calls.last, 'run blaq_reel doctor');
      });

      test('a failing command is not run again', () async {
        // Given the command itself fails
        final (code, calls) = await launch(['render'], 1);

        // Then its code is the launcher's, and nothing else runs
        expect(code, 1);
        expect(calls, hasLength(1));
      });

      test('with no snapshot yet, dart run makes one', () async {
        File(snapshot).deleteSync();
        final (code, calls) = await launch(['init'], 0);
        expect(code, 0);
        expect(calls, ['run blaq_reel init']);
      });
    },
    skip: Platform.isWindows
        ? 'the shell launcher is for macOS and Linux'
        : false,
  );
}
