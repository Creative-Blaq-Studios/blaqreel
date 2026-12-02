/// Faces that ship with BlaqReel, for looks that want a voice of their own.
///
/// A look names one in its type (`LookType(display: antonFamily)`); the
/// renderer loads every bundled face before it draws a frame, because a
/// widget test only draws the app's own fonts the host loaded. Each face is
/// under the SIL Open Font License, 1.1, and its licence is registered with
/// Flutter's `LicenseRegistry` the first time it is loaded.
///
/// The files sit under `lib/src/fonts/` and are read from disk, found through
/// the app's `.dart_tool/package_config.json`, and not declared in
/// `pubspec.yaml`: an app that lists `blaq_reel` as a dev dependency never
/// bundles them. (`flutter test` cannot resolve a `package:` URI itself.)
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Anton, a heavy condensed display face by Vernon Adams (SIL OFL 1.1),
/// bundled for Colour Blocks. One weight only: set it at 400, and in capitals.
const antonFamily = 'packages/blaq_reel/Anton';

/// One face that ships with the package.
class BundledFont {
  /// The family name a `TextStyle` uses.
  final String family;

  /// The font files, as paths under the package's `lib/`, one per weight or
  /// style.
  final List<String> files;

  /// The licence's text, as a path under the package's `lib/`.
  final String licence;

  /// Who holds the copyright, as the licence names them.
  final String credit;

  /// A bundled face.
  const BundledFont({
    required this.family,
    required this.files,
    required this.licence,
    required this.credit,
  });
}

/// Every face the package ships.
const bundledFonts = <BundledFont>[
  BundledFont(
    family: antonFamily,
    files: ['src/fonts/Anton-Regular.ttf'],
    licence: 'src/fonts/Anton-OFL.txt',
    credit: 'Copyright 2020 The Anton Project Authors',
  ),
];

final _loaded = <String, Future<void>>{};

/// Loads the bundled face [family] once per process, and registers its
/// licence. A face that cannot be read fails loudly: its text would
/// otherwise draw in the test font, as boxes.
Future<void> loadBundledFont(String family) {
  final font = bundledFonts.firstWhere(
    (f) => f.family == family,
    orElse: () => throw ArgumentError.value(family, 'family', 'not bundled'),
  );
  return _loaded[family] ??= _load(font);
}

/// Loads every bundled face that is not loaded yet.
Future<void> loadBundledFonts() =>
    Future.wait([for (final f in bundledFonts) loadBundledFont(f.family)]);

Future<void> _load(BundledFont font) async {
  final loader = FontLoader(font.family);
  for (final file in font.files) {
    final bytes = await _bytes(file);
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
  final text = String.fromCharCodes(await _bytes(font.licence));
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([font.family], text);
  });
}

/// Reads a bundled file by its path under the package's `lib/`, in place
/// of the file system: a browser has none, so the page fetches it from the
/// command that serves it. Null reads the package's own folder.
Future<Uint8List> Function(String path)? bundledFileReader;

/// The bytes of [path] under the package's `lib/`.
Future<Uint8List> _bytes(String path) async {
  if (bundledFileReader case final read?) return read(path);
  final root = _libFolder();
  return File.fromUri(root.resolve(path)).readAsBytes();
}

/// Where this package's `lib/` is, from the nearest `package_config.json`
/// above the working directory (a test runs in its app's folder).
Uri _libFolder() {
  var dir = Directory.current;
  for (var up = 0; up < 8; up++) {
    final config = File('${dir.path}/.dart_tool/package_config.json');
    if (config.existsSync()) {
      final json = jsonDecode(config.readAsStringSync());
      final packages = json is Map ? json['packages'] : null;
      for (final p in packages is List ? packages : const <Object?>[]) {
        if (p is Map && p['name'] == 'blaq_reel') {
          var root = '${p['rootUri']}';
          if (!root.endsWith('/')) root = '$root/';
          var lib = '${p['packageUri'] ?? 'lib/'}';
          if (!lib.endsWith('/')) lib = '$lib/';
          return config.uri.resolve(root).resolve(lib);
        }
      }
    }
    if (dir.parent.path == dir.path) break;
    dir = dir.parent;
  }
  throw StateError(
    'BlaqReel cannot find its own folder: no .dart_tool/package_config.json '
    'above ${Directory.current.path} lists blaq_reel',
  );
}
