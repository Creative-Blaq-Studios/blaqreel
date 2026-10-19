import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

/// The studio's editor, built: `lib/editor/` in the blaq_reel package (from
/// `blaq_reel/editor/`, a React app, by `npm run build`), or
/// `BLAQ_REEL_EDITOR_DIR`. Found through the package config, from the
/// isolate (under `dart run`) or the nearest `.dart_tool/package_config.json`
/// (under `flutter test`, which cannot resolve package URIs). Null when it
/// is not there: the studio serves the hand-written page instead.
String? editorAppDir() {
  bool built(String dir) => File('$dir/index.html').existsSync();
  String trim(String p) => p.endsWith('/') ? p.substring(0, p.length - 1) : p;
  final env = Platform.environment['BLAQ_REEL_EDITOR_DIR'];
  if (env != null && env.isNotEmpty) return built(env) ? trim(env) : null;
  try {
    final uri = Isolate.resolvePackageUriSync(
      Uri.parse('package:blaq_reel/editor/index.html'),
    );
    if (uri != null) {
      final dir = File.fromUri(uri).parent.path;
      return built(dir) ? dir : null;
    }
  } on UnsupportedError {
    // Read the package config below.
  }
  for (
    Directory? d = Directory.current.absolute;
    d != null;
    d = d.parent.path == d.path ? null : d.parent
  ) {
    final config = File('${d.path}/.dart_tool/package_config.json');
    if (!config.existsSync()) continue;
    final json = jsonDecode(config.readAsStringSync());
    for (final p
        in (json is Map ? json['packages'] as List? : null) ?? const []) {
      if (p is! Map || p['name'] != 'blaq_reel') continue;
      final root = config.uri.resolve('${p['rootUri']}/');
      final lib = root.resolve('${p['packageUri'] ?? 'lib/'}');
      final dir = Directory.fromUri(lib.resolve('editor/')).path;
      return built(dir) ? trim(dir) : null;
    }
    break;
  }
  return null;
}
