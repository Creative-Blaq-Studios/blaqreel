import 'package:blaq_reel/cli/fakes.dart';
import 'package:flutter_test/flutter_test.dart';

/// A plugin's pubspec, as a federated plugin's app-facing package has it.
const _plugin = '''
name: thing
version: 1.2.3
flutter:
  plugin:
    platforms:
      android:
        default_package: thing_android
dependencies:
  flutter:
    sdk: flutter
''';

void main() {
  FakeContext context(Map<String, String> versions) => FakeContext(
    versions: versions,
    appName: 'my_app',
    appVersion: '2.1.0',
    appBuild: '7',
    appId: 'com.example.mine',
  );

  /// Every plugin BlaqReel knows, at a version its stand-in fits.
  final all = {
    'connectivity_plus': '6.1.5',
    'connectivity_plus_platform_interface': '2.1.0',
    'flutter_secure_storage': '10.3.4',
    'image_picker': '1.2.4',
    'image_picker_platform_interface': '2.11.2',
    'local_auth': '3.0.2',
    'local_auth_platform_interface': '1.1.0',
    'package_info_plus': '8.3.1',
    'permission_handler': '13.0.2',
    'permission_handler_platform_interface': '4.5.0',
    'share_plus': '12.0.2',
    'share_plus_platform_interface': '6.1.0',
    'shared_preferences': '2.5.6',
    'shared_preferences_platform_interface': '2.4.2',
    'url_launcher': '6.3.3',
    'url_launcher_platform_interface': '2.3.2',
  };

  List<PluginLine> lines(
    Map<String, String> versions, {
    Map<String, String> pubspecs = const {},
    Set<String>? direct,
  }) => pluginLines(
    {for (final n in versions.keys) n: n},
    context(versions),
    direct: direct,
    read: (folder) => pubspecs[folder],
  );

  group('versions', () {
    test('Given versions with build and pre-release parts, then they compare '
        'by their numbers', () {
      expect(versionParts('2.4.1+3'), [2, 4, 1]);
      expect(versionParts('3.0.0-dev.2'), [3, 0, 0]);
      expect(versionAtLeast('2.10.0', '2.9.0'), true);
      expect(versionAtLeast('2.9.0', '2.9.0'), true);
      expect(versionAtLeast('1.9.9', '2.0.0'), false);
    });
  });

  group('pluginLines', () {
    test('Given every plugin BlaqReel knows, then each has its stand-in, and '
        'a platform package is not listed as a plugin of its own', () {
      // When
      final found = lines(all);

      // Then
      expect(found.map((l) => l.plugin), pluginFakes.map((f) => f.plugin));
      expect(found.every((l) => l.fake != null && l.note == null), true);
    });

    test('Given a version older than a stand-in is written for, then there '
        'is none, and the line says which version it needs', () {
      // When
      final l = lines({
        'share_plus': '10.1.4',
        'share_plus_platform_interface': '5.0.2',
      }).single;

      // Then
      expect(l.fake, isNull);
      expect(l.note, contains('share_plus_platform_interface 6.0.0'));
      expect(l.note, contains('the app has 5.0.2'));
    });

    test('Given a major version newer than a stand-in was compiled against, '
        'then it is still written, with a note to check it', () {
      // When
      final l = lines({
        'connectivity_plus': '9.0.0',
        'connectivity_plus_platform_interface': '3.0.0',
      }).single;

      // Then
      expect(l.fake, isNotNull);
      expect(l.note, contains('newer than the stand-in'));
    });

    test('Given a plugin BlaqReel has no stand-in for, then it is listed '
        'without one; a package that is no plugin, or that only carries a '
        'native library, is not listed', () {
      // When
      final found = lines(
        {
          'thing': '1.2.3',
          'thing_android': '1.0.0',
          'plain': '1.0.0',
          'native_lib': '1.0.0',
          'jni': '1.2.1',
          'brought': '1.0.0',
        },
        pubspecs: {
          'thing': _plugin,
          'thing_android': _plugin,
          'plain': 'name: plain\nflutter:\n  uses-material-design: true\n',
          'native_lib':
              'name: native_lib\nflutter:\n  plugin:\n    platforms:\n'
              '      macos:\n        ffiPlugin: true\n',
          'jni': _plugin,
          'brought': _plugin.replaceAll('thing', 'brought'),
        },
        direct: {'thing', 'plain', 'native_lib'},
      );

      // Then
      expect(found.map((l) => '${l.plugin} ${l.direct}'), [
        'brought false',
        'thing true',
      ]);
      expect(found.every((l) => l.fake == null), true);
      expect(found.last.toJson(), {
        'plugin': 'thing',
        'version': '1.2.3',
        'fake': false,
        'direct': true,
        'note': 'no ready-made stand-in',
      });
    });
  });

  group('directDependencies', () {
    test('Given a pubspec, then its dependencies are read, not its dev '
        'dependencies', () {
      // When
      final d = directDependencies('''
name: app
dependencies:
  flutter:
    sdk: flutter
  url_launcher: ^6.0.0
  shared:
    path: ../shared

dev_dependencies:
  mocktail: ^1.0.0
''');

      // Then
      expect(d, {'flutter', 'url_launcher', 'shared'});
    });
  });

  group('fakesText', () {
    test('Given every stand-in, then the file imports each library once, '
        'sets each in reelFakes and declares each class', () {
      // When
      final text = fakesText(pluginFakes, context(all));

      // Then
      final imports = RegExp(
        r"^import '([^']+)';",
        multiLine: true,
      ).allMatches(text).map((m) => m[1]!).toList();
      expect(imports.toSet().length, imports.length);
      expect(imports, [...imports]..sort());
      expect(text, contains('void reelFakes() {'));
      for (final f in pluginFakes) {
        expect(
          text,
          contains('  // ${f.plugin}: ${f.says}.'),
          reason: f.plugin,
        );
      }
      for (final c in [
        '_Connectivity',
        '_ImagePicker',
        '_LocalAuth',
        '_Permissions',
        '_Share',
        '_UrlLauncher',
      ]) {
        expect(text, contains('= $c();'), reason: c);
        expect(text, contains('class $c extends '), reason: c);
      }
      expect(text, contains("appName: 'My App'"));
      expect(text, contains("packageName: 'com.example.mine'"));
      expect(text, contains("version: '2.1.0'"));
      expect(text, contains("buildNumber: '7'"));
      // Braces and brackets balance: the file is whole.
      for (final (open, close) in [('{', '}'), ('(', ')'), ('[', ']')]) {
        expect(
          open.allMatches(text).length,
          close.allMatches(text).length,
          reason: open,
        );
      }
    });

    test('Given older versions, then what they lack is left out: the newer '
        'preferences store, picking several videos', () {
      // When
      final older = fakesText(
        pluginFakes,
        context({
          ...all,
          'shared_preferences_platform_interface': '2.3.2',
          'image_picker_platform_interface': '2.9.0',
        }),
      );
      final newer = fakesText(pluginFakes, context(all));

      // Then
      expect(older, isNot(contains('SharedPreferencesAsyncPlatform')));
      expect(older, isNot(contains('getMultiVideoWithOptions')));
      expect(newer, contains('InMemorySharedPreferencesAsync.empty()'));
      expect(newer, contains('getMultiVideoWithOptions'));
    });

    test('Given an app name with a quote, then it is written as a Dart '
        'string that holds', () {
      // When
      final text = fakesText(
        [pluginFakes.firstWhere((f) => f.plugin == 'package_info_plus')],
        const FakeContext(
          versions: {'package_info_plus': '8.3.1'},
          appName: 'app',
          appId: r"it's$here",
        ),
      );

      // Then
      expect(text, contains(r"packageName: 'it\'s\$here'"));
    });
  });

  group('pluginHint', () {
    test('Given a log line where a plugin had nothing behind it, then the '
        'plugin is named, with the stand-in when BlaqReel has one', () {
      // When
      final known = pluginHint(
        'error: MissingPluginException(No implementation found for method '
        'check on channel dev.fluttercommunity.plus/connectivity)',
      );
      final pigeon = pluginHint(
        'PlatformException(channel-error, Unable to establish connection on '
        'channel: "dev.flutter.pigeon.shared_preferences_foundation.'
        'LegacyUserDefaultsApi.getAll"., null, null)',
      );
      final unknown = pluginHint(
        'MissingPluginException(No implementation found for method x on '
        'channel dev.flutter.pigeon.camera_avfoundation.CameraApi.list)',
      );
      final own = pluginHint(
        'MissingPluginException(No implementation found for method region '
        'on channel app/device)',
      );

      // Then
      expect(known, contains('connectivity_plus'));
      expect(known, contains('dart run blaq_reel fakes'));
      expect(pigeon, contains('the plugin shared_preferences,'));
      expect(unknown, contains('the plugin camera,'));
      expect(unknown, contains('no ready-made stand-in'));
      expect(own, contains('on app/device'));
      expect(own, contains('replace what calls it in the host'));
      expect(pluginHint('rendered 498 frames'), isNull);
    });
  });
}
