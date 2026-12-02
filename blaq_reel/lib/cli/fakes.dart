// `blaq_reel fakes`: stand-ins for the plugins an app uses, written into
// `app_reels/fakes.dart`. A film has no phone behind it: in Flutter's
// headless runner and in a browser a plugin's native side is not there, so
// a call to it fails (a `MissingPluginException`), and in a Mac build it
// would open a real dialog. Each stand-in answers from the file instead:
// permissions granted, the device online, biometrics passing, preferences
// kept in memory.
//
// A stand-in replaces the plugin's own platform instance (the seam every
// federated plugin gives its tests), not a channel, so it holds in every
// lane, a browser's included, and whichever platform the plugin was built
// for. BlaqReel cannot do that from its own code without depending on
// every plugin, so the file is written into the app, against the versions
// the app has, and is the app's to edit: change an answer to draw another
// state of a screen (a permission denied, the device offline).
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';

import 'categories.dart';
import 'headless_app.dart' show packageRoots;
import 'mac_app.dart';

/// Where the stand-ins are written, against the app's folder.
const fakesFile = 'app_reels/fakes.dart';

/// A version as numbers: `2.4.1+3` is `[2, 4, 1]`. A part that is not a
/// number counts as zero.
List<int> versionParts(String version) {
  final core = version.split(RegExp('[-+]')).first.split('.');
  return [
    for (var i = 0; i < 3; i++)
      i < core.length ? int.tryParse(core[i]) ?? 0 : 0,
  ];
}

/// Whether version [a] is [b] or newer.
bool versionAtLeast(String a, String b) {
  final x = versionParts(a), y = versionParts(b);
  for (var i = 0; i < 3; i++) {
    if (x[i] != y[i]) return x[i] > y[i];
  }
  return true;
}

/// What a stand-in is written from: the app's packages with their
/// versions, and the app's own name and version.
class FakeContext {
  /// The facts.
  const FakeContext({
    required this.versions,
    this.appName = 'app',
    this.appVersion = '1.0.0',
    this.appBuild = '1',
    this.appId,
  });

  /// Every package the app resolves, with its version.
  final Map<String, String> versions;

  /// The app's package name, its version, its build number and its
  /// identifier on a phone (null when not found).
  final String appName, appVersion, appBuild;

  /// The app's identifier (`com.example.app`), when its Android or iOS
  /// project names one.
  final String? appId;

  /// Whether the app has [package] at [version] or newer.
  bool atLeast(String package, String version) =>
      versions[package] != null && versionAtLeast(versions[package]!, version);

  /// The app's name as words: `my_app` is `My App`.
  String get appTitle => [
    for (final w in appName.split('_'))
      if (w.isNotEmpty) '${w[0].toUpperCase()}${w.substring(1)}',
  ].join(' ');
}

/// A ready-made stand-in for one plugin.
class PluginFake {
  /// A stand-in.
  const PluginFake({
    required this.plugin,
    required this.versionOf,
    required this.min,
    required this.testedMajor,
    required this.says,
    required this.imports,
    required this.install,
    this.classes,
  });

  /// The plugin's package, as an app depends on it.
  final String plugin;

  /// The package whose version decides whether the stand-in fits: the one
  /// whose classes it is written against.
  final String versionOf;

  /// The oldest version of [versionOf] it compiles against.
  final String min;

  /// The newest major version of [versionOf] it was compiled against.
  final int testedMajor;

  /// What a film gets: `every permission granted`.
  final String says;

  /// The libraries it imports.
  final List<String> Function(FakeContext c) imports;

  /// Its lines inside `reelFakes()`.
  final String Function(FakeContext c) install;

  /// Its classes, after `reelFakes()`; null when it needs none.
  final String Function(FakeContext c)? classes;
}

String _q(String s) =>
    "'${s.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll(r'$', r'\$')}'";

/// The stand-ins BlaqReel knows, by plugin.
final pluginFakes = <PluginFake>[
  PluginFake(
    plugin: 'connectivity_plus',
    versionOf: 'connectivity_plus_platform_interface',
    min: '2.0.0',
    testedMajor: 2,
    says: 'online, on Wi-Fi',
    imports: (_) => [
      'package:connectivity_plus_platform_interface/connectivity_plus_platform_interface.dart',
    ],
    install: (_) => '  ConnectivityPlatform.instance = _Connectivity();\n',
    classes: (_) => '''
/// connectivity_plus: the device is online. For an offline screen, answer
/// `[ConnectivityResult.none]`.
class _Connectivity extends ConnectivityPlatform {
  static const _now = [ConnectivityResult.wifi];

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => _now;

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      Stream.multi((listener) => listener.add(_now));
}
''',
  ),
  PluginFake(
    plugin: 'flutter_secure_storage',
    versionOf: 'flutter_secure_storage',
    min: '9.0.0',
    testedMajor: 11,
    says: 'kept in memory, empty at the start',
    imports: (_) => [
      'package:flutter_secure_storage/flutter_secure_storage.dart',
    ],
    install: (_) =>
        '  // What the app finds stored at the start: a token, say.\n'
        '  FlutterSecureStorage.setMockInitialValues(<String, String>{});\n',
  ),
  PluginFake(
    plugin: 'image_picker',
    versionOf: 'image_picker_platform_interface',
    min: '2.9.0',
    testedMajor: 2,
    says: 'nothing picked: the person closed the picker',
    imports: (_) => [
      'package:image_picker_platform_interface/image_picker_platform_interface.dart',
    ],
    install: (_) => '  ImagePickerPlatform.instance = _ImagePicker();\n',
    classes: (c) =>
        '''
/// image_picker: the person closes the picker without choosing. To draw a
/// screen with a picture chosen, return an `XFile` of one of the app's own.
class _ImagePicker extends ImagePickerPlatform {
  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async => null;

  @override
  Future<List<XFile>> getMultiImageWithOptions({
    MultiImagePickerOptions options = const MultiImagePickerOptions(),
  }) async => const [];

  @override
  Future<List<XFile>> getMedia({required MediaOptions options}) async =>
      const [];

  @override
  Future<XFile?> getVideo({
    required ImageSource source,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    Duration? maxDuration,
  }) async => null;
${c.atLeast('image_picker_platform_interface', '2.11.0') ? '''

  @override
  Future<List<XFile>> getMultiVideoWithOptions({
    MultiVideoPickerOptions options = const MultiVideoPickerOptions(),
  }) async => const [];
''' : ''}
  @override
  Future<LostDataResponse> getLostData() async => LostDataResponse.empty();
}
''',
  ),
  PluginFake(
    plugin: 'local_auth',
    versionOf: 'local_auth_platform_interface',
    min: '1.0.0',
    testedMajor: 1,
    says: 'biometrics are there, and they pass',
    imports: (_) => [
      'package:local_auth_platform_interface/local_auth_platform_interface.dart',
    ],
    install: (_) => '  LocalAuthPlatform.instance = _LocalAuth();\n',
    classes: (_) => '''
/// local_auth: the device has biometrics and the person passes. Return
/// false from `authenticate` to draw the screen after a failed try.
class _LocalAuth extends LocalAuthPlatform {
  @override
  Future<bool> authenticate({
    required String localizedReason,
    required Iterable<AuthMessages> authMessages,
    AuthenticationOptions options = const AuthenticationOptions(),
  }) async => true;

  @override
  Future<bool> deviceSupportsBiometrics() async => true;

  @override
  Future<List<BiometricType>> getEnrolledBiometrics() async => const [
    BiometricType.face,
    BiometricType.strong,
  ];

  @override
  Future<bool> isDeviceSupported() async => true;

  @override
  Future<bool> stopAuthentication() async => true;
}
''',
  ),
  PluginFake(
    plugin: 'package_info_plus',
    versionOf: 'package_info_plus',
    min: '4.0.0',
    testedMajor: 10,
    says: "the app's name and version, from its pubspec",
    imports: (_) => ['package:package_info_plus/package_info_plus.dart'],
    install: (c) =>
        '  // The name as the stores show it, when it is not this.\n'
        '  PackageInfo.setMockInitialValues(\n'
        '    appName: ${_q(c.appTitle)},\n'
        '    packageName: ${_q(c.appId ?? c.appName)},\n'
        '    version: ${_q(c.appVersion)},\n'
        '    buildNumber: ${_q(c.appBuild)},\n'
        "    buildSignature: '',\n"
        '  );\n',
  ),
  PluginFake(
    plugin: 'permission_handler',
    versionOf: 'permission_handler_platform_interface',
    min: '3.7.0',
    testedMajor: 4,
    says: 'every permission granted, every service on',
    imports: (_) => [
      'package:permission_handler_platform_interface/permission_handler_platform_interface.dart',
    ],
    install: (_) => '  PermissionHandlerPlatform.instance = _Permissions();\n',
    classes: (_) => '''
/// permission_handler: every permission is granted and every service is on.
/// To draw the screen that asks for one, answer another status for it in
/// [_status] (`PermissionStatus.denied`, `permanentlyDenied`).
class _Permissions extends PermissionHandlerPlatform {
  PermissionStatus _status(Permission permission) => PermissionStatus.granted;

  @override
  Future<PermissionStatus> checkPermissionStatus(Permission permission) async =>
      _status(permission);

  @override
  Future<Map<Permission, PermissionStatus>> requestPermissions(
    List<Permission> permissions,
  ) async => {for (final p in permissions) p: _status(p)};

  @override
  Future<ServiceStatus> checkServiceStatus(Permission permission) async =>
      ServiceStatus.enabled;

  @override
  Future<bool> shouldShowRequestPermissionRationale(
    Permission permission,
  ) async => false;

  @override
  Future<bool> openAppSettings() async => true;
}
''',
  ),
  PluginFake(
    plugin: 'share_plus',
    versionOf: 'share_plus_platform_interface',
    min: '6.0.0',
    testedMajor: 7,
    says: 'the share sheet does not open; the share counts as done',
    imports: (_) => [
      'package:share_plus_platform_interface/share_plus_platform_interface.dart',
    ],
    install: (_) => '  SharePlatform.instance = _Share();\n',
    classes: (_) => '''
/// share_plus: no share sheet opens, and the share counts as done.
class _Share extends SharePlatform {
  @override
  Future<ShareResult> share(ShareParams params) async =>
      const ShareResult('', ShareResultStatus.success);
}
''',
  ),
  PluginFake(
    plugin: 'shared_preferences',
    versionOf: 'shared_preferences',
    min: '2.0.0',
    testedMajor: 2,
    says: 'kept in memory, empty at the start',
    imports: (c) => [
      'package:shared_preferences/shared_preferences.dart',
      if (c.atLeast('shared_preferences_platform_interface', '2.4.0')) ...[
        'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart',
        'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart',
      ],
    ],
    install: (c) =>
        '  // What the app finds saved at the start: a flag that the tour was\n'
        '  // seen, say.\n'
        '  SharedPreferences.setMockInitialValues(<String, Object>{});\n'
        '${c.atLeast('shared_preferences_platform_interface', '2.4.0') ? '  SharedPreferencesAsyncPlatform.instance =\n'
                  '      InMemorySharedPreferencesAsync.empty();\n' : ''}',
  ),
  PluginFake(
    plugin: 'url_launcher',
    versionOf: 'url_launcher_platform_interface',
    min: '2.2.0',
    testedMajor: 2,
    says: 'a link counts as opened; nothing leaves the film',
    imports: (_) => [
      'package:url_launcher_platform_interface/link.dart',
      'package:url_launcher_platform_interface/url_launcher_platform_interface.dart',
    ],
    install: (_) => '  UrlLauncherPlatform.instance = _UrlLauncher();\n',
    classes: (_) => '''
/// url_launcher: every link can be opened and counts as opened; no browser,
/// mail or phone app starts.
class _UrlLauncher extends UrlLauncherPlatform {
  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> launch(
    String url, {
    required bool useSafariVC,
    required bool useWebView,
    required bool enableJavaScript,
    required bool enableDomStorage,
    required bool universalLinksOnly,
    required Map<String, String> headers,
    String? webOnlyWindowName,
  }) async => true;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async => true;

  @override
  Future<void> closeWebView() async {}

  @override
  Future<bool> supportsMode(PreferredLaunchMode mode) async => true;

  @override
  Future<bool> supportsCloseForMode(PreferredLaunchMode mode) async => false;
}
''',
  ),
];

/// A plugin the app has, and what a film gets from it.
class PluginLine {
  /// The line.
  const PluginLine({
    required this.plugin,
    required this.version,
    this.fake,
    this.note,
    this.direct = true,
  });

  /// Whether the app depends on it by name; false when another package
  /// brings it in.
  final bool direct;

  /// The plugin's package.
  final String plugin;

  /// Its version in the app.
  final String version;

  /// Its stand-in, when BlaqReel has one that fits this version.
  final PluginFake? fake;

  /// Why there is none, or what to check.
  final String? note;

  /// As JSON.
  Map<String, Object?> toJson() => {
    'plugin': plugin,
    'version': version,
    'fake': fake != null,
    'direct': direct,
    'says': ?fake?.says,
    'note': ?note,
  };
}

/// Endings of a federated plugin's platform packages: not what an app
/// depends on by name.
const _platformEndings = [
  '_platform_interface', '_android', '_ios', '_macos', '_linux', '_windows', //
  '_web', '_darwin', '_foundation', '_apple', '_html', '_avfoundation',
  '_wkwebview', '_tizen', '_ohos', '_storekit',
];

/// Plugins with nothing an app calls: they carry a native library or
/// Android glue for other plugins.
const _noDartSide = {
  'flutter_plugin_android_lifecycle', 'jni', 'jni_flutter', 'objective_c', //
  'sqlite3_flutter_libs', 'sqlcipher_flutter_libs',
};

/// The packages the pubspec [text] depends on by name (not its dev
/// dependencies).
Set<String> directDependencies(String text) {
  final at = RegExp(r'^dependencies:\s*$', multiLine: true).firstMatch(text);
  if (at == null) return {};
  final rest = text.substring(at.end);
  final next = RegExp(r'^\S', multiLine: true).firstMatch(rest);
  final block = next == null ? rest : rest.substring(0, next.start);
  return {
    for (final m in RegExp(
      r'^  ([A-Za-z0-9_]+):',
      multiLine: true,
    ).allMatches(block))
      m.group(1)!,
  };
}

/// Whether the pubspec [text] is a plugin's that Dart code calls through
/// the platform (not one that only bundles a native library).
bool isChannelPlugin(String text) {
  final flutter = RegExp(r'^flutter:\s*$', multiLine: true).firstMatch(text);
  if (flutter == null) return false;
  final rest = text.substring(flutter.end);
  final next = RegExp(r'^\S', multiLine: true).firstMatch(rest);
  final block = next == null ? rest : rest.substring(0, next.start);
  if (!RegExp(r'^\s+plugin:', multiLine: true).hasMatch(block)) return false;
  return RegExp(
    r'pluginClass:|dartPluginClass:|default_package:',
  ).hasMatch(block);
}

/// The plugins among [packages] (each with its folder), by the name an app
/// depends on, with what a film gets from each. [versions] has every
/// package's version; [read] reads a package's pubspec (null when it is
/// not there).
List<PluginLine> pluginLines(
  Map<String, String> packages,
  FakeContext c, {
  Set<String>? direct,
  String? Function(String folder)? read,
}) {
  read ??= (folder) {
    final f = File('$folder/pubspec.yaml');
    return f.existsSync() ? f.readAsStringSync() : null;
  };
  final out = <PluginLine>[];
  final names = packages.keys.toList()..sort();
  for (final name in names) {
    if (_platformEndings.any(name.endsWith) || _noDartSide.contains(name)) {
      continue;
    }
    final mine = direct == null || direct.contains(name);
    final known = pluginFakes.where((f) => f.plugin == name).firstOrNull;
    if (known == null) {
      final text = read(packages[name]!);
      if (text == null || !isChannelPlugin(text)) continue;
      out.add(
        PluginLine(
          plugin: name,
          version: c.versions[name] ?? '',
          note: 'no ready-made stand-in',
          direct: mine,
        ),
      );
      continue;
    }
    final at = c.versions[known.versionOf];
    final version = c.versions[name] ?? '';
    if (at == null) {
      out.add(
        PluginLine(
          plugin: name,
          version: version,
          note: 'no stand-in: ${known.versionOf} is not among the packages',
          direct: mine,
        ),
      );
    } else if (!versionAtLeast(at, known.min)) {
      out.add(
        PluginLine(
          plugin: name,
          version: version,
          note:
              'no stand-in for this version: it is written for '
              '${known.versionOf} ${known.min} and newer (the app has $at)',
          direct: mine,
        ),
      );
    } else {
      out.add(
        PluginLine(
          plugin: name,
          version: version,
          fake: known,
          direct: mine,
          note: versionParts(at).first > known.testedMajor
              ? '${known.versionOf} $at is newer than the stand-in was '
                    'compiled against (${known.testedMajor}.x): check that '
                    'it compiles'
              : null,
        ),
      );
    }
  }
  return out;
}

/// The text of `app_reels/fakes.dart` for [fakes], in an app named as [c]
/// has it.
String fakesText(List<PluginFake> fakes, FakeContext c) {
  final imports = <String>{for (final f in fakes) ...f.imports(c)}.toList()
    ..sort();
  final b = StringBuffer()
    ..write('''
// Stand-ins for the plugins ${c.appName} uses, written by `dart run blaq_reel
// fakes`. A film has no phone behind it, so each plugin here answers from
// this file instead of the platform, in every lane: nothing asks the person
// for a permission, opens a share sheet or leaves the film.
//
// Yours to edit: change an answer to draw another state of a screen (a
// permission denied, the device offline). The host calls [reelFakes] in
// its `prepare`, before anything is drawn.
//
// ignore_for_file: depend_on_referenced_packages, invalid_use_of_visible_for_testing_member
''');
  for (final i in imports) {
    b.writeln("import '$i';");
  }
  b
    ..writeln()
    ..writeln('bool _inPlace = false;')
    ..writeln()
    ..writeln(
      '/// Puts a stand-in behind each plugin. Calling it again does nothing.',
    )
    ..writeln('void reelFakes() {')
    ..writeln('  if (_inPlace) return;')
    ..writeln('  _inPlace = true;');
  for (final f in fakes) {
    b
      ..writeln()
      ..writeln('  // ${f.plugin}: ${f.says}.')
      ..write(f.install(c));
  }
  b.writeln('}');
  for (final f in fakes) {
    if (f.classes case final classes?) {
      b
        ..writeln()
        ..write(classes(c));
    }
  }
  return b.toString();
}

/// The app's facts a stand-in is written from: every package's version
/// (from its own pubspec) and the app's name, version and identifier.
FakeContext fakeContextOf(String root, Map<String, String> packages) {
  String? field(String text, String key) => RegExp(
    '^$key:\\s*["\']?([^"\'\\s#]+)',
    multiLine: true,
  ).firstMatch(text)?.group(1);
  final versions = <String, String>{};
  for (final e in packages.entries) {
    final f = File('${e.value}/pubspec.yaml');
    if (!f.existsSync()) continue;
    versions[e.key] = field(f.readAsStringSync(), 'version') ?? '0.0.0';
  }
  final pubspec = File('$root/pubspec.yaml');
  final text = pubspec.existsSync() ? pubspec.readAsStringSync() : '';
  final version = (field(text, 'version') ?? '1.0.0').split('+');
  String? id;
  for (final (path, pattern) in [
    ('android/app/build.gradle.kts', r'applicationId\s*=\s*"([^"$]+)"'),
    ('android/app/build.gradle', r'''applicationId\s+["']([^"'$]+)["']'''),
    (
      'ios/Runner.xcodeproj/project.pbxproj',
      r'PRODUCT_BUNDLE_IDENTIFIER = ([\w.-]+);',
    ),
  ]) {
    final f = File('$root/$path');
    if (!f.existsSync()) continue;
    id = RegExp(pattern).firstMatch(f.readAsStringSync())?.group(1);
    if (id != null) break;
  }
  return FakeContext(
    versions: versions,
    appName: field(text, 'name') ?? 'app',
    appVersion: version.first,
    appBuild: version.length > 1 ? version[1] : '1',
    appId: id,
  );
}

final _missingPlugin = RegExp(
  r'MissingPluginException\(No implementation found for method (\S+) on '
  r'channel ([^)\s]+)\)',
);
final _pigeonChannel = RegExp(
  r'Unable to establish connection on channel:? "?(dev\.flutter\.pigeon\.[\w.]+)',
);

/// The plugin a platform channel named [channel] belongs to, when its name
/// says: a Pigeon channel carries its package, and the common plugins'
/// channels are known. Null for a channel of the app's own.
String? pluginOfChannel(String channel) {
  final pigeon = RegExp(
    r'^dev\.flutter\.pigeon\.([a-z0-9_]+)\.',
  ).firstMatch(channel);
  if (pigeon != null) {
    var name = pigeon.group(1)!;
    for (final end in _platformEndings) {
      if (name.endsWith(end)) {
        name = name.substring(0, name.length - end.length);
      }
    }
    return name;
  }
  const known = {
    'flutter.baseflow.com/permissions': 'permission_handler',
    'flutter.baseflow.com/geolocator': 'geolocator',
    'dev.fluttercommunity.plus/connectivity': 'connectivity_plus',
    'dev.fluttercommunity.plus/package_info': 'package_info_plus',
    'dev.fluttercommunity.plus/share': 'share_plus',
    'dev.fluttercommunity.plus/device_info': 'device_info_plus',
    'plugins.it_nomads.com/flutter_secure_storage': 'flutter_secure_storage',
    'plugins.flutter.io/url_launcher': 'url_launcher',
    'plugins.flutter.io/shared_preferences': 'shared_preferences',
    'plugins.flutter.io/image_picker': 'image_picker',
    'plugins.flutter.io/local_auth': 'local_auth',
    'plugins.flutter.io/path_provider': 'path_provider',
  };
  for (final e in known.entries) {
    if (channel.startsWith(e.key)) return e.value;
  }
  return null;
}

/// What to do about a line of a render's log that says a plugin had
/// nothing behind it; null for any other line.
String? pluginHint(String line) {
  final channel =
      _missingPlugin.firstMatch(line)?.group(2) ??
      _pigeonChannel.firstMatch(line)?.group(1);
  if (channel == null) return null;
  final plugin = pluginOfChannel(channel);
  if (plugin == null) {
    return 'a screen called the platform on $channel, and a film has nothing '
        'there: replace what calls it in the host';
  }
  return pluginFakes.any((f) => f.plugin == plugin)
      ? 'a screen called the plugin $plugin, and a film has nothing behind '
            'it: `dart run blaq_reel fakes` writes a stand-in '
            '($fakesFile), which the host calls in `prepare`'
      : 'a screen called the plugin $plugin, and a film has nothing behind '
            'it: replace what calls it in the host (BlaqReel has no '
            'ready-made stand-in for it)';
}

/// The plugins of the app at [root] with what a film gets from each, and
/// the facts a stand-in is written from; null before a `pub get`.
(FakeContext, List<PluginLine>)? appPlugins(String root) {
  final config = MacAppBuild(root).packageConfig;
  if (config == null) return null;
  final packages = packageRoots(config.readAsStringSync(), config.uri);
  final c = fakeContextOf(root, packages);
  final pubspec = File('$root/pubspec.yaml');
  return (
    c,
    pluginLines(
      packages,
      c,
      direct: pubspec.existsSync()
          ? directDependencies(pubspec.readAsStringSync())
          : null,
    ),
  );
}

/// `blaq_reel fakes`.
class FakesCommand extends Command<int> {
  @override
  String get category => setUpCategory;

  /// The command.
  FakesCommand() {
    argParser
      ..addFlag(
        'force',
        negatable: false,
        help: 'Write $fakesFile again, over the one that is there.',
      )
      ..addFlag(
        'json',
        negatable: false,
        help:
            'Print the app\'s plugins as JSON (`plugins`: `plugin`, '
            '`version`, `fake`, `says`, `note`; `file`; `wrote`).',
      );
  }

  @override
  String get name => 'fakes';

  @override
  String get description =>
      'List the plugins the app uses and write stand-ins for the ones '
      'BlaqReel knows into $fakesFile (permissions granted, online, '
      'biometrics passing, preferences in memory), for the host to call in '
      '`prepare`: a film has no phone behind it.';

  @override
  Future<int> run() async {
    final here = Directory.current.path;
    final root = appRootOf('$here/app_reels/x', '');
    if (root.isEmpty) {
      throw UsageException(
        'No app here with app_reels/: run it from the app\'s folder, after '
        '`dart run blaq_reel init`.',
        usage,
      );
    }
    final found = appPlugins(root);
    if (found == null) {
      throw UsageException(
        'The app\'s packages are not fetched yet: run `flutter pub get`.',
        usage,
      );
    }
    final (c, lines) = found;
    final fakes = [for (final l in lines) ?l.fake];
    final file = File('$root/$fakesFile');
    final was = file.existsSync() ? file.readAsStringSync() : null;
    final force = argResults!['force'] as bool;
    final write = fakes.isNotEmpty && (was == null || force);
    if (write) file.writeAsStringSync(fakesText(fakes, c));
    // What a file kept as it is does not cover.
    final absent = [
      if (!write && was != null)
        for (final f in fakes)
          if (!was.contains('// ${f.plugin}:')) f.plugin,
    ];

    if (argResults!['json'] as bool) {
      stdout.writeln(
        const JsonEncoder.withIndent('  ').convert({
          'plugins': [for (final l in lines) l.toJson()],
          'file': fakesFile,
          'wrote': write,
          if (absent.isNotEmpty) 'notInFile': absent,
        }),
      );
      return 0;
    }
    if (lines.isEmpty) {
      stdout.writeln('${c.appName} uses no plugins: nothing to stand in for.');
      return 0;
    }
    // The app's own plugins and every one with a stand-in, a line each;
    // the rest, which other packages bring in, in one line after.
    final shown = [
      for (final l in lines)
        if (l.direct || l.fake != null) l,
    ];
    final brought = [
      for (final l in lines)
        if (!l.direct && l.fake == null) l.plugin,
    ];
    final width = shown.isEmpty
        ? 0
        : shown
              .map((l) => '${l.plugin} ${l.version}'.length)
              .reduce((a, b) => a > b ? a : b);
    stdout.writeln(
      'Plugins in ${c.appName} (${lines.length}), and what a film gets '
      'from each:',
    );
    stdout.writeln('');
    for (final l in shown) {
      final name = '${l.plugin} ${l.version}'.padRight(width + 2);
      if (l.fake case final f?) {
        stdout.writeln('  ✓ $name${f.says}');
        if (l.note != null) stdout.writeln('    ${' ' * width}  (${l.note})');
      } else {
        stdout.writeln('  ○ $name${l.note}');
      }
    }
    if (brought.isNotEmpty) {
      stdout.writeln(
        '  ○ brought in by other packages, no stand-in: '
        '${brought.join(', ')}',
      );
    }
    if (lines.any((l) => l.fake == null)) {
      stdout.writeln('');
      stdout.writeln(
        'With no stand-in, a call to the plugin fails in a film: the host '
        'replaces what calls it (the provider or service the screen reads).',
      );
    }
    stdout.writeln('');
    if (fakes.isEmpty) {
      stdout.writeln(
        'BlaqReel has no ready-made stand-in for any of these: nothing '
        'written.',
      );
    } else if (write) {
      stdout.writeln(
        '${was == null ? 'Wrote' : 'Wrote again'} $fakesFile '
        '(${fakes.length} ${fakes.length == 1 ? 'plugin' : 'plugins'}). '
        'In app_reels/host.dart:',
      );
      stdout.writeln("  import 'fakes.dart';");
      stdout.writeln('  …');
      stdout.writeln('  prepare: () async => reelFakes(),');
    } else {
      stdout.writeln(
        '$fakesFile is there already: left as it is (--force writes it '
        'again).',
      );
      if (absent.isNotEmpty) {
        stdout.writeln('It has nothing for: ${absent.join(', ')}.');
      }
    }
    return 0;
  }
}
