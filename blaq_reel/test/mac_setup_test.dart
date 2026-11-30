// `blaq_reel init`'s Mac half and `blaq_reel doctor`, on scratch apps in
// temporary folders, with `flutter create` and `pub get` faked: the editor
// package it makes, the links to the app's assets, the macOS target's
// Flutter GPU switch, entitlements and window, the launcher and the starter
// scene; that a second run changes nothing and nothing of the person's is
// written over; and each line the doctor gives, from the files alone and
// from what the machine's tools say.
import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/cli/doctor.dart';
import 'package:blaq_reel/cli/headless_app.dart';
import 'package:blaq_reel/cli/init.dart';
import 'package:blaq_reel/cli/mac_setup.dart';
import 'package:blaq_reel/cli/project.dart';
import 'package:blaq_reel/blaq_reel.dart' show ReelKit, ReelScreen;
import 'package:blaq_reel/doc.dart';
import 'package:blaq_reel/editor.dart' show writeStarter;
import 'package:blaq_reel/reel_script.dart';
import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// What `flutter create --platforms=macos` writes that the setup reads.
const _stockPlist = '''
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key>
	<string>\$(EXECUTABLE_NAME)</string>
	<key>NSPrincipalClass</key>
	<string>NSApplication</string>
</dict>
</plist>
''';

const _stockDebug = '''
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
	<key>com.apple.security.app-sandbox</key>
	<true/>
	<key>com.apple.security.cs.allow-jit</key>
	<true/>
	<key>com.apple.security.network.server</key>
	<true/>
</dict>
</plist>
''';

const _stockRelease = '''
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
	<key>com.apple.security.app-sandbox</key>
	<true/>
</dict>
</plist>
''';

const _stockWindow = '''
import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
''';

/// The programs the setup and the doctor run, faked: `flutter create`
/// writes a stock macos/ folder, `pub get` makes a package config, and
/// every other program answers from [answers] (a command line to its
/// output and exit code), or is not there.
class _Fake {
  _Fake([this.answers = const {}]);

  final Map<String, (String, int)> answers;
  final calls = <String>[];

  Future<ProcessResult> call(
    String exe,
    List<String> args, {
    String? workingDirectory,
  }) async {
    final line = [exe.split('/').last, ...args].join(' ');
    calls.add(line);
    if (args.isNotEmpty && args.first == 'create') {
      final made = args.last;
      for (final (path, text) in [
        ('macos/Runner/Info.plist', _stockPlist),
        ('macos/Runner/DebugProfile.entitlements', _stockDebug),
        ('macos/Runner/Release.entitlements', _stockRelease),
        ('macos/Runner/MainFlutterWindow.swift', _stockWindow),
        ('macos/Runner.xcodeproj/project.pbxproj', '// project'),
      ]) {
        File('$made/$path')
          ..createSync(recursive: true)
          ..writeAsStringSync(text);
      }
      return ProcessResult(0, 0, 'created', '');
    }
    if (args.length == 2 && args[0] == 'pub' && args[1] == 'get') {
      File('$workingDirectory/.dart_tool/package_config.json')
        ..createSync(recursive: true)
        ..writeAsStringSync('{}');
      return ProcessResult(0, 0, 'Got dependencies!', '');
    }
    for (final MapEntry(:key, :value) in answers.entries) {
      if (line == key) return ProcessResult(0, value.$2, value.$1, '');
    }
    throw ProcessException(exe, args, 'not found', 2);
  }
}

/// What a Mac with Xcode, a Metal GPU, Flutter 3.47.2 and Homebrew's
/// FFmpeg answers.
Map<String, (String, int)> _goodMac() => {
  'sw_vers -productVersion': ('26.6.2\n', 0),
  'uname -m': ('arm64\n', 0),
  'system_profiler SPDisplaysDataType -json': (
    jsonEncode({
      'SPDisplaysDataType': [
        {
          '_name': 'Apple M4',
          'spdisplays_mtlgpufamilysupport': 'spdisplays_metal4',
        },
      ],
    }),
    0,
  ),
  'xcodebuild -version': ('Xcode 26.3\nBuild version 17C529\n', 0),
  'xcodebuild -checkFirstLaunchStatus': ('', 0),
  'xcode-select -p': ('/Applications/Xcode.app/Contents/Developer\n', 0),
  'pod --version': ('1.16.2\n', 0),
  'flutter --version --machine': (
    jsonEncode({'frameworkVersion': '3.47.2', 'channel': 'stable'}),
    0,
  ),
  'ffmpeg -hide_banner -version': ('ffmpeg version 8.1.2\n', 0),
  'ffmpeg -hide_banner -encoders': (' V....D libx264  H.264\n', 0),
  'ffmpeg -hide_banner -filters': (
    ' ... tmix  V->V\n ... noise  V->V\n ... loudnorm  A->A\n'
        ' ... sidechaincompress  AA->A\n',
    0,
  ),
};

void main() {
  late Directory tmp;
  late Directory app;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('blaq_reel_mac');
    app = Directory('${tmp.path}/shop')..createSync();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  /// A fresh `flutter create` app with a picture and a face of its own,
  /// blaq_reel as a dev dependency by [blaqReelPath], and app_reels/ made
  /// by the first half of init.
  Project scratch({
    String blaqReelPath = '../blaqreel/blaq_reel',
    String extraDev = '',
    String resolution = '',
  }) {
    File('${app.path}/pubspec.yaml').writeAsStringSync('''
name: shop
publish_to: none
${resolution.isEmpty ? '' : 'resolution: $resolution\n'}environment:
  sdk: ^3.13.0
dependencies:
  flutter:
    sdk: flutter
dev_dependencies:
  flutter_test:
    sdk: flutter
  blaq_reel:
    path: $blaqReelPath
$extraDev
flutter:
  uses-material-design: true
  assets:
    - assets/images/
    - path: lib/pictures/badge.png
      flavors: [demo]
  fonts:
    - family: Anton
      fonts:
        - asset: assets/fonts/Anton-Regular.ttf
''');
    File('${app.path}/pubspec.lock').writeAsStringSync('packages: {}\n');
    for (final f in [
      'assets/images/badge.png',
      'assets/fonts/Anton-Regular.ttf',
      'lib/pictures/badge.png',
    ]) {
      File('${app.path}/$f')
        ..createSync(recursive: true)
        ..writeAsStringSync('x');
    }
    File('${app.path}/lib/main.dart').writeAsStringSync('''
import 'package:flutter/material.dart';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) => const MaterialApp(
    // The home.
    home: MyHomePage(title: 'Flutter Demo (home)'),
  );
}

class MyHomePage extends StatelessWidget {
  const MyHomePage({super.key, required this.title});
  final String title;
}
''');
    final project = Project(app);
    initReels(project);
    return project;
  }

  String read(String path) => File('${app.path}/$path').readAsStringSync();

  /// Every file under app_reels/ with its contents (links by their
  /// target), to compare two runs.
  Map<String, String> snapshot() => {
    for (final e in Directory(
      '${app.path}/app_reels',
    ).listSync(recursive: true, followLinks: false))
      if (!e.path.contains('/.dart_tool/'))
        e.path: e is Link
            ? 'link ${e.targetSync()}'
            : e is File
            ? e.readAsStringSync()
            : 'dir',
  };

  group('init on a Mac', () {
    test('Given a fresh app, when set up, then the editor package depends on '
        'the app and blaq_reel and lists its assets and fonts', () async {
      final project = scratch();
      final fake = _Fake();
      final s = await setUpMac(project, run: fake.call);

      final pubspec =
          loadYaml(read('app_reels/editor/pubspec.yaml')) as YamlMap;
      expect(pubspec['name'], 'shop_reels');
      final deps = pubspec['dependencies'] as YamlMap;
      expect((deps['shop'] as YamlMap)['path'], '../..');
      // Moved from the app's folder to the editor's.
      expect(
        (deps['blaq_reel'] as YamlMap)['path'],
        '../../../blaqreel/blaq_reel',
      );
      expect(pubspec['dev_dependencies'], isNull);
      final flutter = pubspec['flutter'] as YamlMap;
      final assets = flutter['assets'] as YamlList;
      expect(assets[0], 'assets/images/');
      expect((assets[1] as YamlMap)['flavors'], ['demo']);
      expect(((flutter['fonts'] as YamlList)[0] as YamlMap)['family'], 'Anton');
      // The app's folders, linked, so the names are the same.
      expect(
        Link('${app.path}/app_reels/editor/assets').targetSync(),
        '../../assets',
      );
      expect(
        Link('${app.path}/app_reels/editor/lib/pictures').targetSync(),
        '../../../lib/pictures',
      );
      expect(
        File(
          '${app.path}/app_reels/editor/assets/fonts/Anton-Regular.ttf',
        ).existsSync(),
        isTrue,
      );
      // The versions the app resolved.
      expect(read('app_reels/editor/pubspec.lock'), 'packages: {}\n');
      expect(fake.calls.where((c) => c.contains('create')), hasLength(1));
      expect(fake.calls.last, 'flutter pub get');
      expect(s.notes, isEmpty);
    });

    test('Given a fresh app, when set up, then its macOS target has Flutter '
        'GPU on, no sandbox, and BlaqReel\'s window', () async {
      final project = scratch();
      await setUpMac(project, run: _Fake().call);
      final plist = read('app_reels/editor/macos/Runner/Info.plist');
      expect(plistBool(plist, 'FLTEnableFlutterGPU'), isTrue);
      expect(plist, contains('<key>NSPrincipalClass</key>'));
      for (final f in entitlementFiles) {
        final text = read('app_reels/editor/$f');
        expect(plistBool(text, 'com.apple.security.app-sandbox'), isFalse);
        expect(plistBool(text, 'com.apple.security.network.client'), isTrue);
      }
      // The debug build keeps what Flutter needs to hot reload.
      expect(
        plistBool(
          read('app_reels/editor/macos/Runner/DebugProfile.entitlements'),
          'com.apple.security.cs.allow-jit',
        ),
        isTrue,
      );
      expect(
        read('app_reels/editor/macos/Runner/MainFlutterWindow.swift'),
        mainFlutterWindow,
      );
      // Nothing of the app's own platforms.
      expect(Directory('${app.path}/macos').existsSync(), isFalse);
    });

    test(
      'Given a fresh app, when set up, then a render\'s window is kept '
      'out of sight and out of App Nap, and opens on the first display',
      () async {
        final project = scratch();
        await setUpMac(project, run: _Fake().call);
        final w = read('app_reels/editor/macos/Runner/MainFlutterWindow.swift');
        expect(w, contains('NSApp.setActivationPolicy(.prohibited)'));
        expect(w, contains('self.alphaValue = 0'));
        expect(w, contains('env["BLAQ_REEL_VISIBLE"] != "1"'));
        expect(w, contains('beginActivity('));
        expect(w, contains('} else if rendering, let first = screens.first {'));
        for (final kind in [
          'BLAQ_REEL_RENDER',
          'BLAQ_REEL_JOB',
          'BLAQ_REEL_PLAN',
        ]) {
          expect(w, contains('"$kind"'));
        }
      },
    );

    test(
      'Given the window an earlier init wrote, when set up again, then it '
      'is brought up to date; a window of the person\'s own is kept',
      () async {
        final project = scratch();
        await setUpMac(project, run: _Fake().call);
        final path =
            '${app.path}/app_reels/editor/macos/Runner/MainFlutterWindow.swift';
        File(path).writeAsStringSync(earlierMainFlutterWindows.single);
        await setUpMac(project, run: _Fake().call);
        expect(File(path).readAsStringSync(), mainFlutterWindow);

        final own = '${earlierMainFlutterWindows.single}// mine\n';
        File(path).writeAsStringSync(own);
        await setUpMac(project, run: _Fake().call);
        expect(File(path).readAsStringSync(), own);
      },
    );

    test(
      'Given a fresh app, when set up, then the launcher opens the '
      'starter, which shows the app\'s home and reads with no problems',
      () async {
        final project = scratch();
        await setUpMac(project, run: _Fake().call);
        expect(read('app_reels/kit.dart'), contains('show MyHomePage;'));
        // The launcher names no film: the editor opens the one it is
        // launched on (`blaq_reel edit`), else the newest, the starter.
        expect(
          read(editorLauncher),
          contains('blaqReelStudio(host: host, kit: kit);'),
        );
        expect(read(editorLauncher), isNot(contains('shot:')));
        final starter = read(starterShot);
        final doc = parseScript(starter);
        expect(doc.diagnostics, isEmpty);
        final scene = SceneDoc.fromScript(starter);
        expect(scene.name, 'first');
        expect(scene.duration, 5);
        expect(scene.phone.screen, 'home');
        expect(scene.camera.tracks, isNotEmpty);
        for (final t in scene.camera.tracks.values) {
          expect([for (final k in t.keys) k.t], [0, 5]);
        }
        // Written as the editor writes it: saving changes nothing but the
        // remark, which the editor keeps.
        expect(scene.toScript(), starter.substring(starter.indexOf('\n') + 1));
      },
    );

    test('Given a set-up app, when set up again, then nothing changes and '
        'nothing runs', () async {
      final project = scratch();
      await setUpMac(project, run: _Fake().call);
      final before = snapshot();
      final fake = _Fake();
      final again = await setUpMac(project, run: fake.call);
      expect(again.done, isEmpty);
      expect(fake.calls, isEmpty);
      expect(snapshot(), before);
    });

    test('Given the person\'s own launcher, scene, window and pubspec, when '
        'set up, then each is kept as it is', () async {
      final project = scratch();
      await setUpMac(project, run: _Fake().call);
      final mine = {
        editorLauncher: '// mine\n',
        starterShot: 'scene "mine" 2s\n  phone home\n',
        'app_reels/editor/macos/Runner/MainFlutterWindow.swift':
            '// my window\n',
        'app_reels/editor/pubspec_overrides.yaml': '# mine\n',
      };
      for (final MapEntry(:key, :value) in mine.entries) {
        File('${app.path}/$key').writeAsStringSync(value);
      }
      final pubspec = read('app_reels/editor/pubspec.yaml');
      File('${app.path}/app_reels/editor/pubspec.yaml').writeAsStringSync(
        pubspec.replaceFirst('description:', '# my note\ndescription:'),
      );
      await setUpMac(project, run: _Fake().call);
      for (final MapEntry(:key, :value) in mine.entries) {
        expect(read(key), value, reason: key);
      }
      expect(read('app_reels/editor/pubspec.yaml'), contains('# my note'));
    });

    test('Given a host that imports the app\'s test fakes, when set up again, '
        'then the dev dependencies they import are added, and nothing else '
        'changes', () async {
      final project = scratch(
        extraDev: '  mocktail: ^1.0.5\n  build_runner: ^2.7.1\n',
      );
      await setUpMac(project, run: _Fake().call);
      File('${app.path}/test/support/fakes.dart')
        ..createSync(recursive: true)
        ..writeAsStringSync("import 'package:mocktail/mocktail.dart';\n");
      File('${app.path}/app_reels/host.dart').writeAsStringSync(
        "import 'package:blaq_reel/blaq_reel.dart';\n"
        "import '../test/support/fakes.dart';\n",
      );
      final s = await setUpMac(project, run: _Fake().call);
      expect(s.done.first, contains('added what app_reels/ now needs'));
      final text = read('app_reels/editor/pubspec.yaml');
      final deps = (loadYaml(text) as YamlMap)['dependencies'] as YamlMap;
      expect(deps['mocktail'], '^1.0.5');
      expect(deps.containsKey('build_runner'), isFalse);
      // The header and the order of what was there are kept.
      expect(text, startsWith("# BlaqReel's Mac editor"));
      expect(neededDevDependencies(project, AppPubspec(app)).keys, [
        'mocktail',
      ]);
    });

    test('Given an app whose test fakes use flutter_test and mocktail, when '
        'first set up (no host yet), then the editor already depends on both, '
        'and not on a UI test driver they also import', () async {
      // Given fakes that the host will be written from
      final project = scratch(extraDev: '  mocktail: ^1.0.5\n  patrol: ^3.0.0');
      File('${app.path}/test/support/fakes.dart')
        ..createSync(recursive: true)
        ..writeAsStringSync(
          "import 'package:flutter_test/flutter_test.dart';\n"
          "import 'package:mocktail/mocktail.dart';\n"
          "import 'package:patrol/patrol.dart';\n"
          'class FakeWallets extends Fake {}\n'
          'final w = MaterialApp(home: ProviderScope(overrides: []));\n',
        );

      // When init runs, before any host exists
      await setUpMac(project, run: _Fake().call);

      // Then the editor depends on the test packages, not the driver
      final deps =
          (loadYaml(read('app_reels/editor/pubspec.yaml'))
                  as YamlMap)['dependencies']
              as YamlMap;
      expect(deps.containsKey('flutter_test'), isTrue);
      expect(deps['mocktail'], '^1.0.5');
      expect(deps.containsKey('patrol'), isFalse);
    });

    test('Given an app that adds a picture folder and a face, when set up '
        'again, then the editor lists and links them too', () async {
      final project = scratch();
      await setUpMac(project, run: _Fake().call);
      final pubspec = read('pubspec.yaml')
          .replaceFirst(
            '    - assets/images/\n',
            '    - assets/images/\n    - art/\n',
          )
          .replaceFirst(
            '  fonts:\n',
            '  fonts:\n    - family: Inter\n      fonts:\n        - asset: art/Inter.ttf\n',
          );
      File('${app.path}/pubspec.yaml').writeAsStringSync(pubspec);
      File('${app.path}/art/Inter.ttf')
        ..createSync(recursive: true)
        ..writeAsStringSync('x');
      await setUpMac(project, run: _Fake().call);
      final flutter =
          (loadYaml(read('app_reels/editor/pubspec.yaml'))
                  as YamlMap)['flutter']
              as YamlMap;
      expect(flutter['assets'], contains('art/'));
      expect(
        [
          for (final f in flutter['fonts'] as YamlList)
            (f as YamlMap)['family'],
        ],
        ['Anton', 'Inter'],
      );
      expect(
        Link('${app.path}/app_reels/editor/art').targetSync(),
        '../../art',
      );
    });

    test('Given a workspace member, when set up, then the workspace\'s lock '
        'and overrides come across, moved, and the app\'s own override does '
        'not', () async {
      File('${tmp.path}/pubspec.yaml').writeAsStringSync('''
name: ws
workspace:
  - shop
dependency_overrides:
  shared_ui:
    path: shared_ui
''');
      File('${tmp.path}/pubspec_overrides.yaml').writeAsStringSync('''
dependency_overrides:
  blaq_reel:
    path: /src/blaqreel/blaq_reel
  shop:
    path: shop
''');
      File('${tmp.path}/pubspec.lock').writeAsStringSync('# the root lock\n');
      final project = scratch(resolution: 'workspace');
      File('${app.path}/pubspec.lock').deleteSync();
      await setUpMac(project, run: _Fake().call);
      expect(read('app_reels/editor/pubspec.lock'), '# the root lock\n');
      final pubspec =
          loadYaml(read('app_reels/editor/pubspec.yaml')) as YamlMap;
      expect(pubspec['resolution'], isNull);
      expect(
        ((pubspec['dependency_overrides'] as YamlMap)['shared_ui']
            as YamlMap)['path'],
        '../../../shared_ui',
      );
      final local =
          loadYaml(read('app_reels/editor/pubspec_overrides.yaml')) as YamlMap;
      final o = local['dependency_overrides'] as YamlMap;
      expect((o['blaq_reel'] as YamlMap)['path'], '/src/blaqreel/blaq_reel');
      expect(o.containsKey('shop'), isFalse);
    });

    test('Given a workspace member with its own local override, when set '
        "up, then the editor takes it over the root's", () async {
      File(
        '${tmp.path}/pubspec.yaml',
      ).writeAsStringSync('name: ws\nworkspace:\n  - shop\n');
      File('${tmp.path}/pubspec_overrides.yaml').writeAsStringSync(
        'dependency_overrides:\n  blaq_reel:\n    path: /src/old/blaq_reel\n'
        '  extra_one:\n    path: /src/extra\n',
      );
      final project = scratch(resolution: 'workspace');
      File('${app.path}/pubspec_overrides.yaml').writeAsStringSync(
        'dependency_overrides:\n  blaq_reel:\n    path: /src/new/blaq_reel\n',
      );
      await setUpMac(project, run: _Fake().call);
      final o =
          (loadYaml(read('app_reels/editor/pubspec_overrides.yaml'))
                  as YamlMap)['dependency_overrides']
              as YamlMap;
      expect((o['blaq_reel'] as YamlMap)['path'], '/src/new/blaq_reel');
      expect((o['extra_one'] as YamlMap)['path'], '/src/extra');
    });

    test('Given the launcher an earlier init wrote, when set up again, then '
        'it opens the film named at launch, not first.reel', () async {
      final project = scratch();
      await setUpMac(project, run: _Fake().call);
      File(
        '${app.path}/$editorLauncher',
      ).writeAsStringSync(earlierLaunchers('shop').single);
      final s = await setUpMac(project, run: _Fake().call);
      expect(s.done.single, contains('no longer pinned'));
      expect(read(editorLauncher), launcherSource('shop'));
      expect(read(editorLauncher), contains('blaq_reel edit'));
    });

    test('Given the app takes blaq_reel another way, when set up again, then '
        "the editor's follows, and the doctor flags it until then", () async {
      final project = scratch();
      await setUpMac(project, run: _Fake().call);
      final pubspec = File('${app.path}/pubspec.yaml');
      pubspec.writeAsStringSync(
        pubspec.readAsStringSync().replaceFirst(
          '    path: ../blaqreel/blaq_reel',
          '    git:\n      url: git@github.com:Creative-Blaq-Studios/blaqreel.git\n'
              '      path: blaq_reel',
        ),
      );
      final before = editorChecks(project);
      expect(before.firstWhere((c) => c.id == 'blaq-reel-source').ok, isFalse);
      expect(doctorOk(before), isFalse);
      final s = await setUpMac(project, run: _Fake().call);
      expect(s.done.first, contains('added what app_reels/ now needs'));
      final deps =
          (loadYaml(read('app_reels/editor/pubspec.yaml'))
                  as YamlMap)['dependencies']
              as YamlMap;
      expect(
        ((deps['blaq_reel'] as YamlMap)['git'] as YamlMap)['url'],
        'git@github.com:Creative-Blaq-Studios/blaqreel.git',
      );
      expect((deps['shop'] as YamlMap)['path'], '../..');
      expect(
        editorChecks(project).firstWhere((c) => c.id == 'blaq-reel-source').ok,
        isTrue,
      );
    });

    test("Given the app's local overrides change, when set up again, then "
        "the editor's are brought up to date and its own are kept", () async {
      File('${app.path}/pubspec_overrides.yaml').writeAsStringSync(
        'dependency_overrides:\n  blaq_reel:\n    path: /src/one/blaq_reel\n',
      );
      final project = scratch();
      await setUpMac(project, run: _Fake().call);
      final editor = File(
        '${app.path}/app_reels/editor/pubspec_overrides.yaml',
      );
      editor.writeAsStringSync(
        '${editor.readAsStringSync()}  extra_one:\n    path: /src/extra\n',
      );
      File('${app.path}/pubspec_overrides.yaml').writeAsStringSync(
        'dependency_overrides:\n  blaq_reel:\n    path: /src/two/blaq_reel\n',
      );
      final s = await setUpMac(project, run: _Fake().call);
      expect(s.done.first, contains('brought up to date'));
      final o =
          (loadYaml(editor.readAsStringSync())
                  as YamlMap)['dependency_overrides']
              as YamlMap;
      expect((o['blaq_reel'] as YamlMap)['path'], '/src/two/blaq_reel');
      expect((o['extra_one'] as YamlMap)['path'], '/src/extra');
      expect(
        await setUpMac(project, run: _Fake().call),
        isA<MacSetup>().having((m) => m.done, 'done', isEmpty),
      );
    });

    test('Given an app whose kit stages nothing, when set up, then the '
        'starter shows “home”, with no note (staging the kit is the next '
        'step anyway)', () async {
      final project = scratch();
      File(
        '${app.path}/app_reels/kit.dart',
      ).writeAsStringSync('final kit = ReelKit(screens: {});\n');
      final s = await setUpMac(project, run: _Fake().call);
      expect(SceneDoc.fromScript(read(starterShot)).phone.screen, 'home');
      expect(s.notes.where((n) => n.contains('home')), isEmpty);
    });
  });

  group('What init reads', () {
    test('Given kits, when read, then their screens come in order with '
        'their labels, and components and remarks are left out', () {
      final project = scratch();
      File('${app.path}/app_reels/kit.dart').writeAsStringSync('''
final kit = ReelKit(
  screens: {
    // 'old': ReelScreen(Old(), label: 'Old'),
    'splash': const ReelScreen(SplashScreen(), label: 'Splash · Shop'),
    "say-it-live": ReelScreen(
      sayIt,
      label: "Say it",
      scrolls: [],
    ),
    'button': ReelScreen.component(Button(), label: 'Button', size: Size(1, 1)),
    'plain': ReelScreen(Plain(), label: 'Plain'),
  },
);
''');
      expect(kitScreens(project), [
        ('splash', 'Splash · Shop'),
        ('say-it-live', 'Say it'),
        ('plain', 'Plain'),
      ]);
    });

    test('Given main.dart homes, when surveyed, then only one made from '
        'literals is staged as written', () {
      Directory('${app.path}/lib').createSync(recursive: true);
      AppHome? home(String main) {
        File('${app.path}/lib/main.dart').writeAsStringSync(main);
        File(
          '${app.path}/lib/home.dart',
        ).writeAsStringSync('class HomePage {}\nclass _Gate {}');
        return AppHome.find(Directory('${app.path}/lib'), 'shop');
      }

      final found = home(
        "x = MaterialApp(home: const HomePage(title: 'A (b)', n: 3, on: true));",
      )!;
      expect(found.type, 'HomePage');
      expect(found.expression, "HomePage(title: 'A (b)', n: 3, on: true)");
      expect(found.isConst, isTrue);
      expect(found.import, 'package:shop/home.dart');
      expect(home('x = MaterialApp(home: HomePage(repo: repo));'), isNull);
      expect(home('x = MaterialApp(home: _Gate());'), isNull);
      expect(home('x = MaterialApp.router(routerConfig: r);'), isNull);
    });

    test('Given paths, then relative paths and moved dependencies are as '
        'pub reads them', () {
      expect(relativePath('/a/b/app_reels/editor', '/a/b'), '../..');
      expect(relativePath('/a/b', '/a/b'), '.');
      expect(relativePath('/a/b/c', '/a/x/y'), '../../x/y');
      expect(
        rebaseDependency(
          {'path': '../pkg'},
          '/w/app',
          '/w/app/app_reels/editor',
        ),
        {'path': '../../../pkg'},
      );
      expect(rebaseDependency({'path': '/abs'}, '/w', '/w/x'), {
        'path': '/abs',
      });
      expect(rebaseDependency('^1.0.0', '/w', '/w/x'), '^1.0.0');
      expect(
        rebaseDependency(
          {
            'git': {'url': 'u', 'path': 'blaq_reel'},
          },
          '/w',
          '/w/x',
        ),
        {
          'git': {'url': 'u', 'path': 'blaq_reel'},
        },
      );
    });

    test(
      'Given plists, then a switch is set where it is or added at the end',
      () {
        final on = setPlistBool(_stockPlist, 'FLTEnableFlutterGPU', true);
        expect(plistBool(on, 'FLTEnableFlutterGPU'), isTrue);
        expect(setPlistBool(on, 'FLTEnableFlutterGPU', true), on);
        final off = setPlistBool(on, 'FLTEnableFlutterGPU', false);
        expect(plistBool(off, 'FLTEnableFlutterGPU'), isFalse);
        expect(plistBool(_stockPlist, 'FLTEnableFlutterGPU'), isNull);
        expect(
          off.indexOf('FLTEnableFlutterGPU'),
          on.indexOf('FLTEnableFlutterGPU'),
        );
      },
    );

    test('Given values, then the YAML written reads back the same', () {
      final doc = {
        'name': 'a_reels',
        'description': "It's: here",
        'environment': {'sdk': '^3.13.0'},
        'dependencies': {
          'flutter': {'sdk': 'flutter'},
          'x': '^1.0.0',
          'y': 'any',
          'z': {
            'git': {'url': 'https://e.org/r.git', 'ref': 'main'},
          },
        },
        'flutter': {
          'uses-material-design': true,
          'assets': [
            'assets/',
            {
              'path': 'a.png',
              'flavors': ['x', 'y'],
            },
          ],
          'fonts': [
            {
              'family': 'Anton',
              'fonts': [
                {'asset': 'f/A.ttf', 'weight': 700},
              ],
            },
          ],
          'shaders': <Object?>[],
        },
      };
      expect(
        jsonDecode(jsonEncode(loadYaml(writeYaml(doc)))),
        jsonDecode(jsonEncode(doc)),
      );
    });

    test('Given starters, then each reads with no problems and quotes what '
        'it must', () {
      for (final screen in ['home', 'say-it-live', 'with space', 'a"b']) {
        final text = starterScript(name: 'a b', screen: screen);
        expect(parseScript(text).diagnostics, isEmpty, reason: screen);
        final scene = SceneDoc.fromScript(text);
        expect(scene.phone.screen, screen);
        expect(scene.name, 'a b');
      }
    });
  });

  group('doctor', () {
    test(
      'Given a Mac with everything, then every machine line is ok',
      () async {
        final checks = await machineChecks(
          run: _Fake(_goodMac()).call,
          isMac: true,
        );
        expect(
          [for (final c in checks) c.id],
          [
            'macos',
            'gpu',
            'command-line-tools',
            'xcode',
            'xcode-setup',
            'cocoapods',
          ],
        );
        expect(checks.every((c) => c.ok), isTrue);
        expect(checks[1].name, 'GPU with Metal: Apple M4 (Metal 4)');
        expect(checks[3].name, 'Xcode 26.3 (xcodebuild)');
        // What a film needs, then what only the Mac app is built with.
        expect(
          [for (final c in checks) c.group],
          ['mac', 'mac', 'mac', 'mac-app', 'mac-app', 'mac-app'],
        );
      },
    );

    test(
      'Given a Mac with the command line tools and no Xcode, then a '
      'film still renders: Xcode is optional, named with what it is for',
      () async {
        final answers = _goodMac()
          ..['xcodebuild -version'] = ('xcode-select: error: requires Xcode', 1)
          ..['xcode-select -p'] = ('/Library/Developer/CommandLineTools\n', 0)
          ..remove('pod --version');
        final checks = await machineChecks(
          run: _Fake(answers).call,
          isMac: true,
        );
        final byId = {for (final c in checks) c.id: c};
        expect(byId['xcode']!.ok, isFalse);
        expect(byId['xcode']!.required, isFalse);
        expect(byId['xcode']!.name, contains('--lane app'));
        expect(byId['command-line-tools']!.ok, isTrue);
        expect(doctorOk(checks), isTrue);
        final report = doctorReport(checks);
        expect(report, contains('Rendering a film on this Mac'));
        expect(report.any((l) => l.startsWith('  ○ Xcode')), isTrue);
        expect(report.last, startsWith('Everything required is there.'));
      },
    );

    test('Given a Mac with only the command line tools and no GPU, then '
        'Xcode and the GPU are missing, each with its fix', () async {
      final answers = _goodMac()
        ..['xcodebuild -version'] = ('xcode-select: error: requires Xcode', 1)
        ..['system_profiler SPDisplaysDataType -json'] = (
          jsonEncode({
            'SPDisplaysDataType': [
              {'_name': 'Display'},
            ],
          }),
          0,
        )
        ..remove('pod --version');
      final checks = await machineChecks(run: _Fake(answers).call, isMac: true);
      final byId = {for (final c in checks) c.id: c};
      expect(byId['xcode']!.ok, isFalse);
      expect(byId['xcode']!.fix, contains('xcode-select -s'));
      expect(byId.containsKey('xcode-setup'), isFalse);
      expect(byId['gpu']!.ok, isFalse);
      expect(byId['cocoapods']!.ok, isFalse);
      expect(byId['cocoapods']!.required, isFalse);
      expect(doctorOk(checks), isFalse);
    });

    test('Given a Flutter that says where it is, then the headless runner '
        'films render in is checked there, with the shader compiler on a '
        'Mac; missing, it is required and its fix fetches it', () async {
      const mac = HeadlessHost(
        engine: 'darwin-x64',
        target: 'darwin',
        backend: 'metal',
      );
      final answers = _goodMac()
        ..['flutter --version --machine'] = (
          jsonEncode({'frameworkVersion': '3.47.2', 'flutterRoot': '/sdk'}),
          0,
        );
      const engine = '/sdk/bin/cache/artifacts/engine/darwin-x64';
      final asked = <String>[];
      final all = await toolChecks(
        run: _Fake(answers).call,
        ffmpeg: 'ffmpeg',
        host: mac,
        exists: (p) {
          asked.add(p);
          return true;
        },
      );
      final runner = all.firstWhere((c) => c.id == 'headless-runner');
      expect(runner.ok, isTrue);
      expect(asked, ['$engine/flutter_tester', '$engine/impellerc']);

      final none = await toolChecks(
        run: _Fake(answers).call,
        ffmpeg: 'ffmpeg',
        host: mac,
        exists: (p) => !p.endsWith('flutter_tester'),
      );
      final missing = none.firstWhere((c) => c.id == 'headless-runner');
      expect(missing.ok, isFalse);
      expect(missing.required, isTrue);
      expect(missing.name, contains('flutter_tester missing from $engine'));
      expect(missing.fix, 'flutter precache --universal');

      // A Flutter too old to say where it is: no line, never a false miss.
      final old = await toolChecks(
        run: _Fake(_goodMac()).call,
        ffmpeg: 'ffmpeg',
        host: mac,
      );
      expect(old.any((c) => c.id == 'headless-runner'), isFalse);
    });

    test('Given Linux, then films render there headless, the editor is '
        'the Mac\'s, and missing fonts are a note, not a failure', () async {
      final checks = await machineChecks(
        run: _Fake().call,
        isMac: false,
        isLinux: true,
        hasFonts: () => false,
      );
      expect(checks.map((c) => c.group).toSet(), {'linux'});
      expect(checks.first.name, contains('films render headless'));
      expect(checks.first.name, contains('need a Mac'));
      final fonts = checks.singleWhere((c) => c.id == 'fonts');
      expect(fonts.ok, isFalse);
      expect(fonts.fix, contains('fonts-roboto'));
      expect(doctorOk(checks), isTrue);
      final withFonts = await machineChecks(
        run: _Fake().call,
        isMac: false,
        isLinux: true,
        hasFonts: () => true,
      );
      expect(withFonts.every((c) => c.ok), isTrue);
    });

    test('Given Windows, then it says 3D rendering needs a Mac, and that is '
        'not a failure', () async {
      final checks = await machineChecks(
        run: _Fake().call,
        isMac: false,
        os: 'windows',
      );
      expect(checks.single.name, contains('3D rendering needs a Mac'));
      expect(checks.single.name, contains('this is windows'));
      expect(doctorOk(checks), isTrue);
    });

    test('Given Flutter versions, then only flutter_scene\'s floor or newer '
        'passes', () async {
      expect(atLeast('3.47.0', flutterFloor), isTrue);
      expect(atLeast('3.47.2', flutterFloor), isTrue);
      expect(atLeast('3.50.0-0.1.pre', flutterFloor), isTrue);
      expect(atLeast('4.0.0', flutterFloor), isTrue);
      expect(atLeast('3.47.0-1.0.pre.12', flutterFloor), isFalse);
      expect(atLeast('3.44.3', flutterFloor), isFalse);
      final old = _goodMac()
        ..['flutter --version --machine'] = (
          jsonEncode({'frameworkVersion': '3.44.3'}),
          0,
        )
        ..['ffmpeg -hide_banner -encoders'] = (' V..... libx265\n', 0);
      final checks = await toolChecks(run: _Fake(old).call, ffmpeg: 'ffmpeg');
      final byId = {for (final c in checks) c.id: c};
      expect(byId['flutter']!.ok, isFalse);
      expect(byId['flutter']!.fix, contains('flutter upgrade'));
      expect(byId['libx264']!.ok, isFalse);
      expect(byId['filter-loudnorm']!.ok, isTrue);
    });

    test('Given no FFmpeg, then it says so and how to get it', () async {
      final checks = await toolChecks(
        run: _Fake(
          _goodMac()..removeWhere((k, _) => k.startsWith('ffmpeg')),
        ).call,
        ffmpeg: '/nowhere/ffmpeg',
      );
      final ffmpeg = checks.firstWhere((c) => c.id == 'ffmpeg');
      expect(ffmpeg.ok, isFalse);
      expect(ffmpeg.name, contains('/nowhere/ffmpeg'));
    });

    test('Given an app before init, then the editor package is missing, with '
        'init as the fix, and does not fail doctor (init makes it)', () {
      final project = Project(app);
      File('${app.path}/pubspec.yaml').writeAsStringSync('name: shop\n');
      final checks = editorChecks(project);
      expect(checks.single.ok, isFalse);
      expect(checks.single.fix, 'dart run blaq_reel init');
      expect(checks.single.required, isFalse);
      expect(doctorOk(checks), isTrue);
      expect(doctorReport(checks), contains(startsWith('  ○ the editor')));
    });

    test('Given an app after init with its editor package gone, then doctor '
        'fails', () {
      final project = Project(app);
      File('${app.path}/pubspec.yaml').writeAsStringSync('name: shop\n');
      File('${app.path}/app_reels/reel.yaml')
        ..createSync(recursive: true)
        ..writeAsStringSync('format: wide\n');
      final checks = editorChecks(project);
      expect(checks.single.ok, isFalse);
      expect(doctorOk(checks), isFalse);
    });

    test('Given an app after init, then every editor line is ok but the '
        'build', () async {
      final project = scratch();
      await setUpMac(project, run: _Fake().call);
      final checks = editorChecks(project);
      final failing = [
        for (final c in checks)
          if (!c.ok) c.id,
      ];
      expect(failing, ['built']);
      expect(doctorOk(checks), isTrue);
      expect(
        checks.firstWhere((c) => c.id == 'scene:first.reel').name,
        'app_reels/shots/first.reel (home on the phone)',
      );
    });

    test('Given what breaks a render, then each is a required line with its '
        'fix', () async {
      final project = scratch();
      await setUpMac(project, run: _Fake().call);
      final dir = '${app.path}/app_reels/editor';
      // blaq_reel as a dev dependency of the editor.
      final pubspec = File('$dir/pubspec.yaml');
      final yaml = pubspec.readAsStringSync();
      final at = yaml.indexOf('  blaq_reel:');
      final end = yaml.indexOf('flutter:\n  uses');
      pubspec.writeAsStringSync(
        '${yaml.substring(0, at)}${yaml.substring(end)}'
        'dev_dependencies:\n${yaml.substring(at, end)}',
      );
      // The sandbox back on, Flutter GPU off.
      final debug = File('$dir/macos/Runner/DebugProfile.entitlements');
      debug.writeAsStringSync(
        setPlistBool(
          debug.readAsStringSync(),
          'com.apple.security.app-sandbox',
          true,
        ),
      );
      final plist = File('$dir/macos/Runner/Info.plist');
      plist.writeAsStringSync(
        setPlistBool(plist.readAsStringSync(), 'FLTEnableFlutterGPU', false),
      );
      // A scene with a typo, and one on a screen the kit does not stage.
      File(
        '${app.path}/app_reels/shots/typo.reel',
      ).writeAsStringSync('scene "typo" 5s\n  phone home\n    focus blurr\n');
      File(
        '${app.path}/app_reels/shots/other.reel',
      ).writeAsStringSync('scene "other" 5s\n  phone checkout\n');
      // An asset link gone.
      Link('$dir/assets').deleteSync();
      final byId = {for (final c in editorChecks(project)) c.id: c};
      expect(byId['blaq-reel-dependency']!.ok, isFalse);
      expect(byId['blaq-reel-dependency']!.name, contains('dev dependency'));
      expect(byId['entitlements']!.ok, isFalse);
      expect(byId['entitlements']!.name, contains('DebugProfile.entitlements'));
      expect(byId['flutter-gpu']!.ok, isFalse);
      expect(byId['scene:typo.reel']!.ok, isFalse);
      expect(byId['scene:typo.reel']!.name, contains('line 3'));
      expect(byId['scene:other.reel']!.ok, isFalse);
      expect(byId['scene:other.reel']!.required, isTrue);
      // The starter on a screen the kit does not stage: a note, not a stop.
      File(
        '${app.path}/app_reels/shots/first.reel',
      ).writeAsStringSync('scene "first" 5s\n  phone checkout\n');
      final starter = {
        for (final c in editorChecks(project)) c.id: c,
      }['scene:first.reel']!;
      expect(starter.ok, isFalse);
      expect(starter.required, isFalse);
      expect(byId['scene:other.reel']!.name, contains('“checkout”'));
      expect(
        byId['scene:other.reel']!.fix,
        contains("'checkout': ReelScreen("),
      );
      expect(byId['app-assets']!.ok, isFalse);
      expect(byId['app-assets']!.name, contains('app_reels/editor/assets'));
      expect(byId['packages']!.ok, isFalse);
      for (final c in byId.values) {
        if (!c.ok && c.required) expect(c.fix, isNotNull, reason: c.id);
      }
    });

    test('Given checks, then the report prints ✓, ✗ and (for an optional '
        'one) ○ with the fixes, and the JSON names each', () {
      const checks = [
        DoctorCheck('mac', 'gpu', 'GPU with Metal: M4', ok: true),
        DoctorCheck(
          'editor',
          'flutter-gpu',
          'Flutter GPU off',
          ok: false,
          fix: 'set it',
        ),
        DoctorCheck(
          'hero',
          'chrome',
          'Chrome',
          ok: false,
          required: false,
          fix: 'install it',
        ),
      ];
      final report = doctorReport(checks);
      expect(report, [
        'Rendering a film on this Mac',
        '  ✓ GPU with Metal: M4',
        "The app's film package (app_reels/editor/)",
        '  ✗ Flutter GPU off',
        '      set it',
        'Hero clips (optional)',
        '  ○ Chrome',
        '      install it',
        '1 required thing is missing. ○ is optional, or made later by itself.',
      ]);
      expect(checks[1].toJson(), {
        'group': 'editor',
        'id': 'flutter-gpu',
        'name': 'Flutter GPU off',
        'ok': false,
        'required': true,
        'fix': 'set it',
      });
      expect(checks[0].toJson().containsKey('fix'), isFalse);
    });
  });

  group('The editor', () {
    test('Given a scene file that is not there, when the editor opens it, '
        'then it writes the starter, on the kit\'s first screen', () {
      final path = '${tmp.path}/app_reels/shots/promo.reel';
      final said = writeStarter(
        path,
        const ReelKit(
          screens: {
            'checkout': ReelScreen(SizedBox(), label: 'Checkout'),
            'home': ReelScreen(SizedBox(), label: 'Home'),
          },
        ),
      );
      final scene = SceneDoc.load(path);
      expect(scene.name, 'promo');
      expect(scene.phone.screen, 'checkout');
      expect(said, 'Made promo.reel: Checkout on the phone.');
    });

    test('Given a kit with nothing staged, when the editor opens a new '
        'scene, then it shows “home” and says how to stage it', () {
      final path = '${tmp.path}/first.reel';
      final said = writeStarter(path, const ReelKit(screens: {}));
      expect(SceneDoc.load(path).phone.screen, 'home');
      expect(said, contains('Stage a screen as “home”'));
    });
  });
}
