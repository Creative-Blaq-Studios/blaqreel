import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/cli/browser_app.dart';
import 'package:blaq_reel/cli/doctor.dart';
import 'package:blaq_reel/cli/setup_check.dart';
import 'package:blaq_reel/cli/web_scan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tmp;
  late String root;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('web_scan');
    // Resolved, as the scan resolves it (/var is /private/var on a Mac).
    root = '${tmp.resolveSymbolicLinksSync()}/app';
    Directory(root).createSync();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  /// Writes [text] at [path], against the temporary folder.
  void write(String path, String text) => File('${tmp.path}/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  /// An app named `app` whose film starts at `app_reels/web_main.dart`,
  /// with a package from the pub cache (`native_db`, which reaches
  /// `dart:ffi`) and one from a folder of its own (`shared`).
  void app({String db = "import 'package:native_db/native_db.dart';\n"}) {
    write('app/app_reels/web_main.dart', '''
// The launcher.
import 'package:blaq_reel/web.dart';

import 'host.dart';
import 'kit.dart';

void main() {}
''');
    write('app/app_reels/host.dart', "import 'package:app/db.dart';\n");
    write('app/app_reels/kit.dart', "import 'package:app/screen.dart';\n");
    write('app/lib/screen.dart', "import 'db.dart';\nclass Screen {}\n");
    write('app/lib/db.dart', '// The database.\n\n$db\nclass Db {}\n');
    write(
      '.pub-cache/hosted/pub.dev/native_db-1.0.0/lib/native_db.dart',
      "export 'src/open.dart';\n",
    );
    write(
      '.pub-cache/hosted/pub.dev/native_db-1.0.0/lib/src/open.dart',
      "import 'dart:ffi';\nimport 'dart:io';\n",
    );
    write('.pub-cache/hosted/pub.dev/blaq_reel-1.0.0/lib/web.dart', '');
    write('shared/lib/shared.dart', 'class Shared {}\n');
  }

  String config() => jsonEncode({
    'packages': [
      {'name': 'app', 'rootUri': '../', 'packageUri': 'lib/'},
      {'name': 'shared', 'rootUri': '../../shared', 'packageUri': 'lib/'},
      for (final p in ['native_db', 'blaq_reel'])
        {
          'name': p,
          'rootUri':
              '${Directory(root).parent.uri}.pub-cache/hosted/pub.dev/$p-1.0.0',
          'packageUri': 'lib/',
        },
    ],
  });

  WebScan scan() => scanForWeb(
    root: root,
    entries: ['$root/app_reels/web_main.dart'],
    packageConfig: config(),
    packageConfigAt: Uri.file('$root/.dart_tool/package_config.json'),
  );

  group('directivesOf', () {
    test('Given imports, exports and parts among comments and annotations, '
        'then each is read with its line, and `part of` is not one', () {
      // When
      final d = directivesOf('''
#!/usr/bin/env dart
// import 'dart:ffi';
/* import 'dart:mirrors'; /* nested */ still a comment */
@Deprecated('import "dart:cli";')
library thing;

import 'dart:io' as io show File;
export "src/a.dart" hide B;
part 'thing.g.dart';
''');

      // Then
      expect(d.map((x) => '${x.kind} ${x.uri} ${x.line}'), [
        'import dart:io 7',
        'export src/a.dart 8',
        'part thing.g.dart 9',
      ]);
      expect(directivesOf("part of 'thing.dart';\nfinal x = 1;"), isEmpty);
    });

    test('Given a conditional import, then its conditions are read in '
        'order, a bare one compared with true', () {
      // When
      final d = directivesOf('''
import 'stub.dart'
    if (dart.library.io) 'native.dart'
    if (dart.library.js_interop == "true") 'web.dart' as impl;
''').single;

      // Then
      expect(d.uri, 'stub.dart');
      expect(d.when.map((c) => '${c.key}=${c.equals}:${c.uri}'), [
        'dart.library.io=true:native.dart',
        'dart.library.js_interop=true:web.dart',
      ]);
    });

    test('Given a line of code or a string that looks like an import, after '
        'the first declaration, then it is not taken for one', () {
      // When
      final d = directivesOf('''
import 'a.dart';

const text = """
import 'dart:ffi';
""";
String launcher() => "import 'dart:ffi';";
''');

      // Then
      expect(d.map((x) => x.uri), ['a.dart']);
    });
  });

  group('scanForWeb', () {
    test('Given a film that reaches dart:ffi through a package, then the '
        'app\'s own line that leaves for the package is named, with the '
        'way there', () {
      // Given
      app();

      // When
      final s = scan();

      // Then
      expect(s.ready, false);
      final b = s.blockers.single;
      expect(b.library, 'dart:ffi');
      expect(b.file, 'lib/db.dart');
      expect(b.line, 3);
      expect(b.imports, 'package:native_db/native_db.dart');
      expect(b.chain, [
        'app_reels/web_main.dart',
        'app_reels/host.dart',
        'lib/db.dart',
        'package:native_db/native_db.dart',
        'package:native_db/src/open.dart',
        'dart:ffi',
      ]);
      final said = s.blockedLines().join('\n');
      expect(said, contains('lib/db.dart:3 imports package:native_db/'));
      expect(said, contains('--lane headless'));
    });

    test('Given a conditional import with a web side, then the web side is '
        'followed and nothing blocks', () {
      for (final db in [
        "import 'package:native_db/native_db.dart'\n"
            "    if (dart.library.js_interop) 'db_web.dart';\n",
        "import 'db_web.dart'\n"
            "    if (dart.library.io) 'package:native_db/native_db.dart';\n",
        "import 'db_web.dart'\n"
            "    if (dart.library.ffi) 'package:native_db/native_db.dart';\n",
      ]) {
        // Given
        app(db: db);
        write('app/lib/db_web.dart', 'class Open {}\n');

        // When / Then
        expect(scan().ready, true, reason: db);
      }
    });

    test('Given native code the film does not reach, then nothing blocks: '
        'only what the launcher imports counts', () {
      // Given
      app(db: '');
      write('app/lib/main.dart', "import 'package:native_db/native_db.dart';");

      // When
      final s = scan();

      // Then
      expect(s.ready, true);
      expect(s.headline, contains('compiles for the web'));
    });

    test('Given the app\'s own code importing dart:ffi, in a package it '
        'takes from a folder, then that line is the place', () {
      // Given
      app(db: "import 'package:shared/shared.dart';\n");
      write('shared/lib/shared.dart', "import 'src/native.dart';\n");
      write('shared/lib/src/native.dart', "\nimport 'dart:ffi';\n");

      // When
      final b = scan().blockers.single;

      // Then
      expect(b.file, 'package:shared/src/native.dart');
      expect(b.line, 2);
      expect(b.imports, 'dart:ffi');
    });

    test('Given two places that leave for native code, then both are named, '
        'the nearer to the launcher first', () {
      // Given
      app();
      write(
        'app/lib/screen.dart',
        "import 'db.dart';\nimport 'deep.dart';\nclass Screen {}\n",
      );
      write('app/lib/deep.dart', "import 'deeper.dart';\n");
      write('app/lib/deeper.dart', "import 'dart:mirrors';\n");

      // When
      final s = scan();

      // Then
      expect(s.blockers.map((b) => '${b.file} ${b.library}'), [
        'lib/db.dart dart:ffi',
        'lib/deeper.dart dart:mirrors',
      ]);
      expect(s.headline, contains('2 places'));
    });

    test('Given the app\'s own lines that read dart:io\'s Platform, then '
        'they are listed; a guarded line, a comment, a package\'s line and '
        'a file without dart:io are not', () {
      // Given
      app(db: '');
      write('app/lib/screen.dart', '''
import 'dart:io';
import 'db.dart';
import 'other.dart';
part 'screen.part.dart';

// Platform.isIOS in a comment
final a = Platform.isIOS ? 1 : 2;
final b = kIsWeb || Platform.isAndroid;
''');
      write(
        'app/lib/screen.part.dart',
        "part of 'screen.dart';\nfinal c = Platform.operatingSystem;\n",
      );
      write('app/lib/other.dart', 'final d = Platform.isIOS;\n');

      // When
      final s = scan();

      // Then
      expect(s.ready, true);
      expect(s.platformReads.map((p) => '${p.file}:${p.line}'), [
        'lib/screen.dart:7',
        'lib/screen.part.dart:2',
      ]);
      expect(s.platformLines().first, contains('2 lines read'));
    });
  });

  group('what a web side has to give', () {
    test('Given an import with a prefix, a show list and a hide list, then '
        'the directive carries them', () {
      // When
      final d = directivesOf('''
import 'a.dart' as a;
import 'b.dart' show One, Two;
export 'c.dart' hide Three;
''');

      // Then
      expect(d[0].prefix, 'a');
      expect(d[1].show, ['One', 'Two']);
      expect(d[2].hide, ['Three']);
    });

    test('Given a Dart file, then its public top-level names are read: '
        'classes, enums, typedefs, functions, getters and values', () {
      // When
      final names = declaredNames('''
abstract class Store {}
final class _Hidden {}
mixin Loud {}
enum Kind { a, b }
typedef Open = Store Function();
extension type Id(int value) {}
const limit = 3;
final Store shared = open();
Store open({bool memory = false}) => throw 0;
Future<List<Store>> all() async => [];
String get label => '';
void _private() {}
class Inner {
  void method() {}
}
''');

      // Then
      expect(names, {
        'Store', 'Loud', 'Kind', 'Open', 'Id', 'limit', 'shared', 'open', //
        'all', 'label', 'Inner',
      });
    });

    test('Given a blocked import, then the names the file takes from it are '
        'listed with their lines, through the library\'s exports', () {
      // Given
      app(
        db:
            "import 'package:native_db/native_db.dart';\n"
            '\n'
            '// NativeStore in a comment\n'
            'class Db {\n'
            '  final store = NativeStore.memory();\n'
            '  void again() => openNative(NativeStore.memory());\n'
            '}\n',
      );
      write(
        '.pub-cache/hosted/pub.dev/native_db-1.0.0/lib/src/open.dart',
        "import 'dart:ffi';\n"
            'class NativeStore {\n  NativeStore.memory();\n}\n'
            'void openNative(NativeStore s) {}\n'
            'class Unused {}\n',
      );

      // When
      final b = scan().blockers.single;

      // Then
      expect(b.uses.map((u) => '${u.name} ${u.lines}'), [
        'NativeStore [7, 8]',
        'openNative [8]',
      ]);
      expect(b.toJson()['uses'], [
        {
          'name': 'NativeStore',
          'lines': [7, 8],
        },
        {
          'name': 'openNative',
          'lines': [8],
        },
      ]);
      expect(
        scan().blockedLines().join('\n'),
        contains('it uses: NativeStore (lines 7, 8), openNative (line 8)'),
      );
    });

    test('Given a blocked import with a prefix, then the names used through '
        'the prefix are listed', () {
      // Given
      app(
        db:
            "import 'package:native_db/native_db.dart' as native;\n"
            'final a = native.NativeStore.memory();\n'
            'final b = other.Thing();\n',
      );

      // When
      final b = scan().blockers.single;

      // Then
      expect(b.uses.map((u) => '${u.name} ${u.lines}'), ['NativeStore [4]']);
    });

    test('Given an import BlaqReel knows a web side for, then the hint names '
        'it; for any other, it says what a web side needs', () {
      expect(
        webSideHint('package:drift/native.dart'),
        contains('package:drift/wasm.dart'),
      );
      expect(
        webSideHint('package:sqlite3/sqlite3.dart'),
        contains('package:sqlite3/wasm.dart'),
      );
      expect(webSideHint('dart:ffi'), contains('native code itself'));
      expect(
        webSideHint('package:native_db/native_db.dart'),
        contains('UnsupportedError'),
      );
    });
  });

  group('what a scan keeps', () {
    test('Given what an earlier scan kept, then a package from the pub cache '
        'is not opened again, the app\'s own files are, and the answer is '
        'the same', () {
      // Given
      app();
      final kept = <String, Object?>{};
      final opened = <String>[];
      WebScan again() => scanForWeb(
        root: root,
        entries: ['$root/app_reels/web_main.dart'],
        packageConfig: config(),
        packageConfigAt: Uri.file('$root/.dart_tool/package_config.json'),
        kept: kept,
        read: (f) {
          opened.add(f.path);
          final file = File.fromUri(f);
          return file.existsSync() ? file.readAsStringSync() : null;
        },
      );

      // When
      final first = again();
      final firstOpened = [...opened];
      opened.clear();
      final second = again();

      // Then
      expect(firstOpened.any((p) => p.contains('/.pub-cache/')), true);
      expect(
        opened.where((p) => p.endsWith('.dart') && p.contains('/.pub-cache/')),
        // Only to say what the blocked import gives: its names.
        everyElement(contains('native_db-1.0.0')),
      );
      expect(second.filesRead, lessThan(first.filesRead));
      expect(second.files, first.files);
      expect(second.toJson()['blockers'], first.toJson()['blockers']);
      expect(kept.keys.every((k) => k.contains('/.pub-cache/')), true);
    });

    test('Given the app\'s own file changed after a scan, then the change '
        'is seen: only what does not change is kept', () {
      // Given
      app();
      final kept = <String, Object?>{};
      WebScan again() => scanForWeb(
        root: root,
        entries: ['$root/app_reels/web_main.dart'],
        packageConfig: config(),
        packageConfigAt: Uri.file('$root/.dart_tool/package_config.json'),
        kept: kept,
      );
      expect(again().ready, false);

      // When
      write('app/lib/db.dart', 'class Db {}\n');

      // Then
      expect(again().ready, true);
    });
  });

  group('WebLibraries', () {
    test('Given the SDK\'s list, then what a web build has is read from it, '
        'includes followed; dart:io is there but not for a condition', () {
      // Given
      write(
        'sdk/bin/cache/flutter_web_sdk/libraries.json',
        jsonEncode({
          'dart2js': {
            'include': [
              {'path': '../dart-sdk/lib/libraries.json', 'target': 'dart2js'},
            ],
            'libraries': {
              'ui': {'uri': 'lib/ui/ui.dart'},
            },
          },
        }),
      );
      write(
        'sdk/bin/cache/dart-sdk/lib/libraries.json',
        jsonEncode({
          'dart2js': {
            'include': [
              {'target': 'common'},
            ],
            'libraries': {'html': <String, Object?>{}},
          },
          'common': {
            'libraries': {
              'core': <String, Object?>{},
              'io': {'support_conditional_import': false},
              'gone': {'supported': false},
            },
          },
          'vm': {
            'libraries': {'ffi': <String, Object?>{}},
          },
        }),
      );

      // When
      final libs = WebLibraries.read('${tmp.path}/sdk');

      // Then
      expect(libs.known, {'ui', 'html', 'core', 'io'});
      expect(libs.conditional, {'ui', 'html', 'core'});
    });

    test('Given no list to read, then the built-in one stands in: no '
        'dart:ffi, dart:io importable', () {
      // When
      final libs = WebLibraries.read('${tmp.path}/nowhere');

      // Then
      expect(libs.known, contains('io'));
      expect(libs.known, isNot(contains('ffi')));
      expect(libs.conditional, isNot(contains('io')));
      expect(libs.conditional, contains('js_interop'));
    });
  });

  group('scanAppForWeb', () {
    test('Given no packages fetched, or neither a host nor a kit, then '
        'there is nothing to read', () {
      // Given
      app();

      // When / Then
      expect(scanAppForWeb(root), isNull);

      // Given
      write('app/.dart_tool/package_config.json', config());
      for (final f in ['web_main', 'host', 'kit']) {
        File('$root/app_reels/$f.dart').deleteSync();
      }

      // When / Then
      expect(scanAppForWeb(root), isNull);
    });

    test('Given a host and a kit but no launcher yet, then the scan starts '
        'from them', () {
      // Given
      app();
      write('app/.dart_tool/package_config.json', config());
      File('$root/app_reels/web_main.dart').deleteSync();

      // When
      final s = scanAppForWeb(root)!;

      // Then
      expect(s.blockers.single.chain.first, 'app_reels/host.dart');
    });
  });

  group('setup', () {
    test('Given what the scan found, then the browser lane\'s line says '
        'whether this app compiles for the web, and where it stops', () {
      // Given
      app();
      final blocked = scan();
      app(db: '');
      final ready = scan();

      // When
      Drawing linux(WebScan? web) => drawingFor(
        SetupFacts(
          os: 'linux',
          cores: 8,
          chrome: true,
          chromeGpu: 'ANGLE (NVIDIA, Vulkan 1.3)',
          web: web,
        ),
        const <DoctorCheck>[],
      );

      // Then
      expect(linux(null).browser, contains('is not known yet'));
      expect(linux(null).toJson().containsKey('webCheck'), false);
      expect(linux(ready).browser, contains('this app compiles for the web'));
      expect(
        linux(blocked).browser,
        contains('lib/db.dart:3 imports package:native_db/native_db.dart'),
      );
      final json = linux(blocked).toJson()['webCheck']! as Map;
      expect(json['ready'], false);
      expect(((json['blockers'] as List).single as Map)['file'], 'lib/db.dart');
    });
  });
}
