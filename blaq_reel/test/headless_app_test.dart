import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:blaq_reel/cli/headless_app.dart';
import 'package:blaq_reel/cli/mac_render.dart';
import 'package:blaq_reel/src/export/warm.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tmp;
  late String root;
  late String sdk;
  final t0 = DateTime(2026, 11, 30, 12);
  const mac = HeadlessHost(
    engine: 'darwin-x64',
    target: 'darwin',
    backend: 'metal',
  );

  void file(String path, DateTime at, [String text = '']) {
    File(path)
      ..createSync(recursive: true)
      ..writeAsStringSync(text)
      ..setLastModifiedSync(at);
  }

  String config({String version = '3.47.2'}) => jsonEncode({
    'configVersion': 2,
    'flutterRoot': Uri.directory(sdk).toString(),
    'flutterVersion': version,
    'packages': [
      {'name': 'app', 'rootUri': '../', 'packageUri': 'lib/'},
      {
        'name': 'flutter',
        'rootUri': Uri.directory('$sdk/packages/flutter').toString(),
        'packageUri': 'lib/',
      },
      {
        'name': 'flutter_scene',
        'rootUri': Uri.directory('${tmp.path}/cache/flutter_scene').toString(),
        'packageUri': 'lib/',
      },
      {
        'name': 'fx',
        'rootUri': Uri.directory('${tmp.path}/cache/fx').toString(),
        'packageUri': 'lib/',
      },
    ],
  });

  setUp(() {
    // Resolved: on a Mac the temp folder is a link, and a package's folder
    // read back from package_config.json is the real one.
    tmp = Directory(
      Directory.systemTemp
          .createTempSync('headless_app_test')
          .resolveSymbolicLinksSync(),
    );
    root = '${tmp.path}/app';
    sdk = '${tmp.path}/flutter';
    file('$root/pubspec.yaml', t0, 'name: app\n');
    file('$root/lib/main.dart', t0);
    file('$root/app_reels/editor_main.dart', t0);
    file('$root/.dart_tool/package_config.json', t0, config());
    file(
      '$sdk/bin/cache/artifacts/engine/darwin-x64/flutter_tester',
      t0,
      'runner',
    );
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  /// A build made at [at] with the Flutter in [version].
  void built(DateTime at, {String version = '3.47.2'}) {
    final b = HeadlessBuild(root, host: mac);
    file('${b.assets}/kernel_blob.bin', at, 'kernel');
    file('${b.assets}/AssetManifest.bin', at);
    file(b.madeWith, at, jsonEncode({'flutter': sdk, 'version': version}));
    file(b.launcher, at, '#!/bin/sh\n');
  }

  group('the headless host', () {
    test('Given a Mac of either chip, then the runner is the one folder '
        'that holds both, the bundle is built for darwin, and it draws '
        'with Metal', () {
      for (final abi in ['macos_arm64', 'macos_x64']) {
        final h = HeadlessHost.of(abi)!;
        expect(h.engine, 'darwin-x64');
        expect(h.target, 'darwin');
        expect(h.metal, isTrue);
      }
    });

    test('Given Linux, then the runner and the bundle are that chip\'s and '
        'it draws with the software GPU; Given Windows, then there is no '
        'host', () {
      expect(HeadlessHost.of('linux_arm64')!.engine, 'linux-arm64');
      expect(HeadlessHost.of('linux_x64')!.target, 'linux-x64');
      expect(HeadlessHost.of('linux_x64')!.metal, isFalse);
      expect(HeadlessHost.of('windows_x64'), isNull);
    });
  });

  group('the headless build', () {
    test('Given an app that was never built, then it is stale, and the '
        'build is a debug bundle for the host into its own folder, named '
        'whole', () {
      final b = HeadlessBuild(root, host: mac);
      expect(b.staleBecause(), 'not built yet');
      expect(b.buildArguments, [
        'build',
        'bundle',
        '--debug',
        '--target-platform',
        'darwin',
        '--asset-dir',
        '$root/build/headless/flutter_assets',
        '--depfile',
        '$root/build/headless/bundle.d',
        '-t',
        'app_reels/editor_main.dart',
      ]);
    });

    test('Given an editor package, then the bundle is built there, from '
        'the entry point beside it', () {
      file('$root/app_reels/editor/pubspec.yaml', t0, 'name: app_reels\n');
      final b = HeadlessBuild(root, host: mac);
      expect(b.folder, '$root/app_reels/editor/build/headless');
      expect(b.buildArguments.last, '../editor_main.dart');
    });

    test('Given a build newer than everything it is made from, then it is '
        'current; When a source changes, then it is stale and says which', () {
      built(t0.add(const Duration(minutes: 5)));
      final b = HeadlessBuild(root, host: mac);
      expect(b.staleBecause(), isNull);

      file('$root/lib/main.dart', t0.add(const Duration(minutes: 9)));
      expect(b.staleBecause(), 'lib/main.dart changed since the build');
    });

    test('Given a build that did not finish, then it is stale though newer '
        'than every source', () {
      built(t0.add(const Duration(minutes: 5)));
      final b = HeadlessBuild(root, host: mac);
      file(b.unfinishedMark, t0);
      expect(b.staleBecause(), 'the last build did not finish');
    });

    test('Given a build made with another Flutter, then it is stale: its '
        'launcher names that Flutter\'s runner', () {
      built(t0.add(const Duration(minutes: 5)), version: '3.47.0');
      expect(
        HeadlessBuild(root, host: mac).staleBecause(),
        'Flutter changed since the build (3.47.0 then, 3.47.2 now)',
      );
    });

    test('Given a bundle Flutter has built, When it is finished, then the '
        'launcher starts this Flutter\'s runner on it with Impeller, Metal '
        'and Flutter GPU on, and names its build', () async {
      final b = HeadlessBuild(root, host: mac);
      file('${b.assets}/kernel_blob.bin', t0, 'kernel');
      file('${b.assets}/AssetManifest.bin', t0);

      await b.finish();

      final script = File(b.launcher).readAsStringSync();
      expect(script, startsWith('#!/bin/sh\n'));
      expect(
        script,
        contains(
          "exec '$sdk/bin/cache/artifacts/engine/darwin-x64/flutter_tester' "
          '--enable-impeller --impeller-backend=metal --enable-flutter-gpu '
          '--non-interactive --run-forever --disable-vm-service',
        ),
      );
      expect(script, contains("'${b.assets}/kernel_blob.bin'"));
      expect(File(b.launcher).statSync().modeString(), 'rwxr-xr-x');
      expect(buildIdentityOf(b.launcher), startsWith('headless:6:'));
      expect(b.staleBecause(), isNull);
    });

    test('Given a build that left no asset manifest (Flutter cleared the '
        'folder), When it is finished, then it stops and says so rather '
        'than writing a launcher', () async {
      final b = HeadlessBuild(root, host: mac);
      file('${b.assets}/kernel_blob.bin', t0, 'kernel');
      await expectLater(
        b.finish(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('no AssetManifest.bin'),
          ),
        ),
      );
      expect(File(b.launcher).existsSync(), isFalse);
    });

    test('Given a Flutter with no runner, When the build is finished, then '
        'it says how to fetch one', () async {
      File(
        '$sdk/bin/cache/artifacts/engine/darwin-x64/flutter_tester',
      ).deleteSync();
      final b = HeadlessBuild(root, host: mac);
      file('${b.assets}/kernel_blob.bin', t0, 'kernel');
      file('${b.assets}/AssetManifest.bin', t0);
      await expectLater(
        b.finish(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('flutter precache --universal'),
          ),
        ),
      );
    });
  });

  group('the launcher', () {
    test('Given paths with spaces and a quote, then each is one word to '
        'the shell', () {
      final s = launcherScript(
        runner: "/opt/it's me/flutter/flutter_tester",
        backend: 'vulkan',
        assets: '/my app/build/flutter_assets',
        packageConfig: '/my app/.dart_tool/package_config.json',
        buildId: 'headless:1:2',
      );
      expect(s, contains("exec '/opt/it'\\''s me/flutter/flutter_tester' "));
      expect(
        s,
        contains("'--flutter-assets-dir=/my app/build/flutter_assets'"),
      );
      expect(s, contains('--impeller-backend=vulkan'));
      expect(s, contains("export BLAQ_REEL_BUILD_ID='headless:1:2'\n"));
    });

    test('Given a launcher, then its build is the one it names; Given a '
        'process it started, then that process is the same build', () {
      final path = '${tmp.path}/render';
      File(path).writeAsStringSync(
        launcherScript(
          runner: '/f/flutter_tester',
          backend: 'metal',
          assets: '/a',
          packageConfig: '/p.json',
          buildId: 'headless:9:8',
        ),
      );
      expect(buildIdentityOf(path), 'headless:9:8');
      expect(
        ownBuildIdentity({'BLAQ_REEL_BUILD_ID': 'headless:9:8'}),
        'headless:9:8',
      );
    });

    test('Given a Mac app\'s executable, then its build is still its own '
        'files\' paths, sizes and times', () {
      final exe = '${tmp.path}/a.app/Contents/MacOS/a';
      file(exe, t0, 'not a script');
      expect(buildIdentityOf(exe), startsWith('$exe:12:'));
    });
  });

  group('a package config', () {
    test('Given one that names the Flutter SDK, then its folder and version '
        'are read; Given an older one, then the SDK is two folders above '
        'the flutter package', () {
      final at = File('$root/.dart_tool/package_config.json').uri;
      expect(flutterOf(config(), at), (root: sdk, version: '3.47.2'));

      File('$sdk/version').writeAsStringSync('3.40.1\n');
      final old = jsonEncode({
        'packages': [
          {
            'name': 'flutter',
            'rootUri': Uri.directory('$sdk/packages/flutter').toString(),
          },
        ],
      });
      expect(flutterOf(old, at), (root: sdk, version: '3.40.1'));
    });

    test('Given a package named by a path beside the config, then its '
        'folder is found from the config\'s own', () {
      final roots = packageRoots(
        config(),
        File('$root/.dart_tool/package_config.json').uri,
      );
      expect(roots['app'], root);
      expect(roots['fx'], '${tmp.path}/cache/fx');
    });
  });

  group('shaders for Metal', () {
    Map<String, String> packages() => packageRoots(
      config(),
      File('$root/.dart_tool/package_config.json').uri,
    );

    test('Given a package\'s shader, then its source is in the package, in '
        'the folder named or under lib/', () {
      file('${tmp.path}/cache/fx/lib/src/shaders/silk.frag', t0);
      file('${tmp.path}/cache/fx/lib/shaders/ink.frag', t0);
      String? find(String key) => shaderSource(
        key,
        packages: packages(),
        appFolders: [root],
        flutterRoot: sdk,
      );
      expect(
        find('packages/fx/lib/src/shaders/silk.frag'),
        '${tmp.path}/cache/fx/lib/src/shaders/silk.frag',
      );
      expect(
        find('packages/fx/shaders/ink.frag'),
        '${tmp.path}/cache/fx/lib/shaders/ink.frag',
      );
      expect(find('packages/nobody/shaders/ink.frag'), isNull);
    });

    test('Given the app\'s own shader and one Flutter adds itself, then '
        'the app\'s is found in the app and Flutter\'s in its libraries', () {
      file('$root/shaders/wave.frag', t0);
      file(
        '$sdk/packages/flutter/lib/src/material/shaders/ink_sparkle.frag',
        t0,
      );
      String? find(String key) => shaderSource(
        key,
        packages: packages(),
        appFolders: [root],
        flutterRoot: sdk,
      );
      expect(find('shaders/wave.frag'), '$root/shaders/wave.frag');
      expect(
        find('shaders/ink_sparkle.frag'),
        '$sdk/packages/flutter/lib/src/material/shaders/ink_sparkle.frag',
      );
    });

    test('Given a bundle with no shader compiler to hand, then every shader '
        'is kept as built and the reason is said', () async {
      final assets = '$root/build/headless/flutter_assets';
      file('$assets/shaders/wave.frag', t0, 'android');
      final r = await shadersForMetal(
        assets: assets,
        impellerc: '$sdk/no/impellerc',
        packages: packages(),
        appFolders: [root],
        flutterRoot: sdk,
      );
      expect(r.done, 0);
      expect(r.kept.single, contains('no shader compiler'));
      expect(File('$assets/shaders/wave.frag').readAsStringSync(), 'android');
    });

    test('Given a bundle with flutter_scene\'s shaders but not Metal\'s, '
        'then Metal\'s are copied in from the package; Given a bundle '
        'without flutter_scene, then nothing is done', () {
      final assets = '$root/build/headless/flutter_assets';
      expect(addMetalPack(assets, packages()['flutter_scene']), isNull);

      const generated = 'flutter_scene_generated';
      file(
        '$assets/packages/flutter_scene/$generated/opengl_es_vulkan/a.bundle',
        t0,
      );
      file(
        '${tmp.path}/cache/flutter_scene/$generated/metal_desktop/a.bundle',
        t0,
        'metal',
      );
      expect(
        addMetalPack(assets, packages()['flutter_scene']),
        "flutter_scene's Metal shaders added (1 files)",
      );
      expect(
        File(
          '$assets/packages/flutter_scene/$generated/metal_desktop/a.bundle',
        ).readAsStringSync(),
        'metal',
      );
      // Once there, it is left alone.
      expect(addMetalPack(assets, packages()['flutter_scene']), isNull);
    });

    test('Given a flutter_scene with no Metal shaders, then the build '
        'stops and says which version has them', () {
      final assets = '$root/build/headless/flutter_assets';
      file(
        '$assets/packages/flutter_scene/flutter_scene_generated/x/a.bundle',
        t0,
      );
      expect(
        () => addMetalPack(assets, packages()['flutter_scene']),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('flutter_scene 0.24'),
          ),
        ),
      );
    });
  });

  group('the lane', () {
    ArgParser parser({bool lanes = true}) {
      final p = ArgParser();
      addBuildOptions(p, lanes: lanes);
      return p;
    }

    String lane(
      List<String> args, {
      Map<String, String> env = const {},
      bool lanes = true,
    }) => laneOf(
      parser(lanes: lanes).parse(args),
      'usage',
      root: root,
      environment: env,
    );

    test('Given nothing that names one, then a film is drawn headless', () {
      expect(lane([]), headlessLane);
    });

    test('Given --lane, then that lane, whatever else is set', () {
      file('$root/app_reels/reel.yaml', t0, 'lane: headless\n');
      expect(
        lane(['--lane', 'app'], env: {'BLAQ_REEL_LANE': 'headless'}),
        appLane,
      );
    });

    test('Given --mode alone, then the Mac app: a mode names one of its '
        'builds', () {
      expect(lane(['--mode', 'debug']), appLane);
      expect(lane(['--mode', 'debug', '--lane', 'app']), appLane);
    });

    test('Given --mode with --lane headless, then it is refused: the '
        'headless lane has one build', () {
      expect(
        () => lane(['--mode', 'debug', '--lane', 'headless']),
        throwsA(isA<UsageException>()),
      );
    });

    test('Given BLAQ_REEL_LANE, then it wins over reel.yaml; Given only '
        'reel.yaml\'s lane, then that', () {
      file('$root/app_reels/reel.yaml', t0, 'ffmpeg: ffmpeg\nlane: app\n');
      expect(lane([]), appLane);
      expect(lane([], env: {'BLAQ_REEL_LANE': 'headless'}), headlessLane);
    });

    test('Given a lane that is neither, then it is refused with where it '
        'was named', () {
      expect(
        () => lane([], env: {'BLAQ_REEL_LANE': 'gpu'}),
        throwsA(
          isA<UsageException>().having(
            (e) => e.message,
            'message',
            contains('BLAQ_REEL_LANE names the lane "gpu"'),
          ),
        ),
      );
    });

    test('Given a command with no --lane (the editor needs a window), then '
        'the Mac app', () {
      expect(
        lane([], env: {'BLAQ_REEL_LANE': 'headless'}, lanes: false),
        appLane,
      );
    });
  });
}
