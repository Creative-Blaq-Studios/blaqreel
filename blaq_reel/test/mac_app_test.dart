import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/cli/mac_app.dart';
import 'package:blaq_reel/cli/mac_render.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tmp;
  late String root;
  final t0 = DateTime(2026, 10, 22, 12);

  void file(String path, DateTime at, [String text = '']) {
    File('$root/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync(text)
      ..setLastModifiedSync(at);
  }

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('mac_app_test');
    root = '${tmp.path}/app';
    file('pubspec.yaml', t0, 'name: app\n');
    file('lib/main.dart', t0);
    file('app_reels/editor_main.dart', t0);
    file('app_reels/shots/promo.reel', t0, 'film "promo"\n');
    file('macos/Runner/MainFlutterWindow.swift', t0);
    const app = 'build/macos/Build/Products/Profile/app.app/Contents';
    file(
      '$app/Info.plist',
      t0.add(const Duration(minutes: 5)),
      '<key>CFBundleExecutable</key>\n<string>app</string>',
    );
    file('$app/MacOS/app', t0.add(const Duration(minutes: 5)));
    file(
      '$app/Frameworks/App.framework/Resources/flutter_assets/kernel_blob.bin',
      t0.add(const Duration(minutes: 5)),
    );
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  group('the Mac build', () {
    test('is current when nothing changed since it was made', () {
      final b = MacAppBuild(root);
      expect(b.staleBecause(), isNull);
      expect(executableOf(b.bundle!), endsWith('Contents/MacOS/app'));
    });

    test('given a build that did not finish (stopped, or failed after its '
        'bundle was written), then it is stale, though newer than every '
        'source', () {
      // Given a current build, and the mark a build leaves until it ends
      final b = MacAppBuild(root);
      expect(b.staleBecause(), isNull);
      File(b.unfinishedMark)
        ..createSync(recursive: true)
        ..writeAsStringSync('1\n');

      // Then it is stale
      expect(b.staleBecause(), 'the last build did not finish');
    });

    test('is stale when the app\'s Dart, runner or pubspec changed', () {
      for (final changed in [
        'lib/main.dart',
        'app_reels/editor_main.dart',
        'macos/Runner/MainFlutterWindow.swift',
        'pubspec.yaml',
      ]) {
        file(changed, t0.add(const Duration(minutes: 9)));
        expect(MacAppBuild(root).staleBecause(), contains(changed));
        file(changed, t0);
      }
    });

    test('given a source edited while the build ran, then the finished '
        'build counts as current, but the edit is seen as made during it', () {
      // The build began at minute 1 and ended at minute 5; the host was
      // edited at minute 3, in between.
      file('app_reels/host.dart', t0.add(const Duration(minutes: 3)));
      final b = MacAppBuild(root);
      expect(b.staleBecause(), isNull);
      expect(
        b.changedSince(t0.add(const Duration(minutes: 1))),
        'app_reels/host.dart',
      );
      expect(b.changedSince(t0.add(const Duration(minutes: 4))), isNull);
    });

    test('given only files the build writes itself changed during it, '
        'then nothing changed', () {
      file(
        'macos/Runner.xcworkspace/xcshareddata/swiftpm/Package.resolved',
        t0.add(const Duration(minutes: 3)),
      );
      file(
        'macos/Flutter/GeneratedPluginRegistrant.swift',
        t0.add(const Duration(minutes: 3)),
      );
      expect(
        MacAppBuild(root).changedSince(t0.add(const Duration(minutes: 1))),
        isNull,
      );
    });

    test('is not stale for what the render reads at run time', () {
      // A script, an output and the runner's ephemeral files change all the
      // time; none goes into the build.
      final later = t0.add(const Duration(minutes: 9));
      file('app_reels/shots/promo.reel', later);
      file('app_reels/out/render/promo/promo.mp4', later);
      file('macos/Flutter/ephemeral/flutter_export_environment.sh', later);
      file('macos/Pods/Manifest.lock', later);
      expect(MacAppBuild(root).staleBecause(), isNull);
    });

    test('is stale when a package the app takes by path changed', () {
      // Given a path package (BlaqReel, say) in the package config
      final pkg = '${tmp.path}/blaq_reel';
      File('$pkg/lib/x.dart')
        ..createSync(recursive: true)
        ..setLastModifiedSync(t0.add(const Duration(minutes: 9)));
      file(
        '.dart_tool/package_config.json',
        t0,
        jsonEncode({
          'configVersion': 2,
          'packages': [
            {'name': 'app', 'rootUri': '../'},
            {'name': 'blaq_reel', 'rootUri': 'file://$pkg'},
          ],
        }),
      );

      // Then its change makes the build stale
      expect(
        MacAppBuild(root).staleBecause(),
        contains('blaq_reel/lib/x.dart'),
      );
    });

    test('is the editor package\'s, built there, when init made one', () {
      // Given an editor package (app_reels/editor/) beside the app's build
      file('app_reels/editor/pubspec.yaml', t0, 'name: app_reels_editor\n');
      file('app_reels/editor/macos/Runner/MainFlutterWindow.swift', t0);
      final b = MacAppBuild(root);

      // Then the build is looked for and made there, from the launcher
      expect(b.buildRoot, '$root/app_reels/editor');
      expect(
        b.products,
        '$root/app_reels/editor/build/macos/Build/Products/Profile',
      );
      expect(b.buildArguments, [
        'build',
        'macos',
        '--profile',
        '--no-tree-shake-icons',
        '-t',
        '../editor_main.dart',
      ]);
      expect(b.staleBecause(), 'not built yet');
      // A profile build unless asked for another, found in its own folder.
      expect(defaultBuildMode, 'profile');
      expect(
        MacAppBuild(root, mode: 'debug').products,
        '$root/app_reels/editor/build/macos/Build/Products/Debug',
      );

      // And once built, the editor package's runner and pubspec count
      const app =
          'app_reels/editor/build/macos/Build/Products/Profile/a.app/Contents';
      file(
        '$app/Info.plist',
        t0.add(const Duration(minutes: 5)),
        '<key>CFBundleExecutable</key>\n<string>a</string>',
      );
      file('$app/MacOS/a', t0.add(const Duration(minutes: 5)));
      expect(b.staleBecause(), isNull);
      file('app_reels/editor/pubspec.yaml', t0.add(const Duration(minutes: 9)));
      expect(b.staleBecause(), contains('app_reels/editor/pubspec.yaml'));
    });

    test('is the app\'s own without an editor package', () {
      final b = MacAppBuild(root);
      expect(b.buildRoot, root);
      expect(b.buildArguments.last, 'app_reels/editor_main.dart');
    });

    test('is missing when never built', () {
      Directory('$root/build').deleteSync(recursive: true);
      expect(MacAppBuild(root).staleBecause(), 'not built yet');
    });

    test('path packages leave out the pub cache and the Flutter SDK', () {
      final json = jsonEncode({
        'configVersion': 2,
        'packages': [
          {
            'name': 'flutter',
            'rootUri': 'file:///sdk/flutter/packages/flutter',
          },
          {
            'name': 'sky_engine',
            'rootUri': 'file:///sdk/flutter/bin/cache/pkg/sky_engine',
          },
          {
            'name': 'args',
            'rootUri': 'file:///home/me/.pub-cache/hosted/pub.dev/args-2.4.2',
          },
          {'name': 'blaq_reel', 'rootUri': 'file:///code/blaq_reel'},
          {'name': 'app', 'rootUri': '../'},
        ],
      });
      final folders = MacAppBuild.packageFolders(
        json,
        Uri.file('/code/app/.dart_tool/package_config.json'),
      );
      expect(folders, ['/code/blaq_reel', '/code/app']);
    });
  });

  group('a scene script', () {
    test('is found in the app that holds it, by its first line', () {
      expect(appRootOf('$root/app_reels/shots/promo.reel', '/else'), root);
      expect(appRootOf('${tmp.path}/loose.reel', '/else'), '/else');
      expect(filmNameOf('$root/app_reels/shots/promo.reel'), 'promo');
      file('app_reels/shots/one.reel', t0, '// a note\nscene "say-it" 5s\n');
      expect(filmNameOf('$root/app_reels/shots/one.reel'), 'say-it');
      expect(isSceneScript('promo.reel'), isTrue);
      expect(isSceneScript('promo'), isFalse);
    });
  });

  group('the render app\'s BlaqReel', () {
    String lock(String blaqReel) =>
        '''
packages:
  args:
    dependency: transitive
    description:
      name: args
      sha256: "abc"
      url: "https://pub.dev"
    source: hosted
    version: "2.7.0"
$blaqReel  boolean_selector:
    dependency: transitive
    source: hosted
    version: "2.1.2"
''';
    const git = '''
  blaq_reel:
    dependency: "direct main"
    description:
      path: blaq_reel
      ref: main
      resolved-ref: "9a5556693f43f2c8ac6d5da9c55106fb1c741d7c"
      url: "https://github.com/Creative-Blaq-Studios/blaqreel.git"
    source: git
    version: "0.6.0"
''';

    test('given a lock that takes BlaqReel from git, then its revision is '
        'read', () {
      expect(
        lockedBlaqReelRevision(lock(git)),
        '9a5556693f43f2c8ac6d5da9c55106fb1c741d7c',
      );
    });

    test('given a lock that takes BlaqReel from a path or by version, or '
        'not at all, then there is no revision to match', () {
      expect(
        lockedBlaqReelRevision(
          lock('''
  blaq_reel:
    dependency: "direct main"
    description:
      path: "../../BlaqReel/blaq_reel"
      relative: true
    source: path
    version: "0.6.0"
'''),
        ),
        isNull,
      );
      expect(lockedBlaqReelRevision(lock('')), isNull);
    });

    test('given an editor package whose lock names the app\'s revision, '
        'then nothing is upgraded', () async {
      Directory('$root/app_reels/editor').createSync(recursive: true);
      File('$root/app_reels/editor/pubspec.yaml').writeAsStringSync('name: e');
      File('$root/pubspec.lock').writeAsStringSync(lock(git));
      File('$root/app_reels/editor/pubspec.lock').writeAsStringSync(lock(git));
      final said = <String>[];

      final did = await MacAppBuild(root).matchBlaqReel(log: said.add);

      expect(did, isNull);
      expect(said, isEmpty);
    });
  });
}
