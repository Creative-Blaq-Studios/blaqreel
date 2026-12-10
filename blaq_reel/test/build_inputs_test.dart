import 'dart:io';

import 'package:blaq_reel/cli/build_inputs.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tmp;
  late String pkg, app, sdk;
  late DateTime built;

  File write(String path, String text) => File(path)
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  /// A depfile naming [inputs], a space in a path escaped.
  String depfile(List<String> inputs) => write(
    '${tmp.path}/out/dart2js.d',
    '${tmp.path}/out/main.dart.js: '
        '${inputs.map((p) => p.replaceAll(' ', r'\ ')).join(' ')}\n',
  ).path;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('build_inputs');
    pkg = '${tmp.path}/blaq_reel';
    app = '${tmp.path}/my app';
    sdk = '${tmp.path}/flutter';
    write('$pkg/lib/src/stage.dart', '// stage');
    write('$pkg/lib/cli/cli.dart', '// cli');
    write('$app/lib/main.dart', '// app');
    write('$sdk/packages/flutter/lib/widgets.dart', '// sdk');
    write('${tmp.path}/loose/index.html', '<html>');
    built = DateTime.now();
    // Every file was there before the build.
    for (final f in tmp.listSync(recursive: true).whereType<File>()) {
      f.setLastModifiedSync(built.subtract(const Duration(hours: 1)));
    }
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  BuildInputs recordNow({Map<String, String>? packages}) => BuildInputs.record(
    depfiles: [
      depfile([
        '$pkg/lib/src/stage.dart',
        '$app/lib/main.dart',
        '$sdk/packages/flutter/lib/widgets.dart',
        '${tmp.path}/loose/index.html',
      ]),
    ],
    packages: packages ?? {'blaq_reel': pkg, 'my_app': app},
    skip: [sdk],
  )!;

  test('Given a depfile, when recorded, then each file is kept by its '
      'package and its path within it, a file in no package by its full '
      'path, and the SDK is left out', () {
    // When
    final read = recordNow();

    // Then
    expect(read.roots, {'blaq_reel': pkg, 'my_app': app});
    expect(read.files['blaq_reel']!.keys, ['lib/src/stage.dart']);
    expect(read.files['my_app']!.keys, ['lib/main.dart']);
    expect(read.files['']!.keys, ['${tmp.path}/loose/index.html']);
    expect(read.count, 3);
    expect(read.names, ['blaq_reel', 'my_app']);
  });

  test('Given no depfile that reads, then nothing is recorded', () {
    expect(
      BuildInputs.record(
        depfiles: ['${tmp.path}/none.d'],
        packages: {'blaq_reel': pkg},
      ),
      isNull,
    );
  });

  test('Given a build, when a file it did not read changes, then it is '
      'current; when a file it read is touched but holds the same, then '
      'it is current', () {
    // Given
    final read = recordNow();
    final later = built.add(const Duration(minutes: 1));

    // When the command line's own file changes
    write('$pkg/lib/cli/cli.dart', '// cli, changed');
    // and a file it read is saved again unchanged
    File('$pkg/lib/src/stage.dart').setLastModifiedSync(later);

    // Then
    expect(
      read.changed(packages: {'blaq_reel': pkg, 'my_app': app}, builtAt: built),
      isNull,
    );
  });

  test('Given a build, when a file it read changes, then it is stale and '
      'the file is named', () {
    // Given
    final read = recordNow();

    // When
    write(
      '$pkg/lib/src/stage.dart',
      '// stage, changed',
    ).setLastModifiedSync(built.add(const Duration(minutes: 1)));

    // Then
    expect(
      read.changed(packages: {'blaq_reel': pkg, 'my_app': app}, builtAt: built),
      'blaq_reel: lib/src/stage.dart changed',
    );
  });

  test('Given a file it read whose time is older than the build, then it '
      'is not read again', () {
    // Given
    final read = recordNow();

    // When its words change but its time is put back
    write('$app/lib/main.dart', '// app, changed');
    File(
      '$app/lib/main.dart',
    ).setLastModifiedSync(built.subtract(const Duration(minutes: 5)));

    // Then: taken as unchanged, as make would
    expect(
      read.changed(packages: {'blaq_reel': pkg, 'my_app': app}, builtAt: built),
      isNull,
    );
  });

  test('Given a package that moved (a new git revision), when its files '
      'hold the same, then it is current; when one differs, it is stale', () {
    // Given
    final read = recordNow();
    final moved = '${tmp.path}/git/blaq_reel-abc123';
    write('$moved/lib/src/stage.dart', '// stage');

    // Then
    expect(
      read.changed(
        packages: {'blaq_reel': moved, 'my_app': app},
        builtAt: built,
      ),
      isNull,
    );

    // When
    write('$moved/lib/src/stage.dart', '// stage, newer');

    // Then
    expect(
      read.changed(
        packages: {'blaq_reel': moved, 'my_app': app},
        builtAt: built,
      ),
      'blaq_reel: lib/src/stage.dart changed',
    );
  });

  test('Given a package taken away, added, or a file it read gone, then it '
      'is stale', () {
    // Given
    final read = recordNow();

    // Then
    expect(
      read.changed(packages: {'my_app': app}, builtAt: built),
      'the package blaq_reel is gone',
    );
    expect(
      read.changed(
        packages: {'blaq_reel': pkg, 'my_app': app, 'web_plugin': pkg},
        builtAt: built,
      ),
      'the package web_plugin was added',
    );
    File('$app/lib/main.dart').deleteSync();
    expect(
      read.changed(packages: {'blaq_reel': pkg, 'my_app': app}, builtAt: built),
      'my_app: lib/main.dart is gone',
    );
  });

  test('Given a package from a registry still in its folder, then its '
      'files are not looked at', () {
    // Given
    final hosted = '${tmp.path}/cache/hosted/pub.dev/gap-3.0.1';
    write('$hosted/lib/gap.dart', '// gap');
    final read = BuildInputs.record(
      depfiles: [
        depfile(['$hosted/lib/gap.dart']),
      ],
      packages: {'gap': hosted},
    )!;

    // When it is taken away from under the build
    File('$hosted/lib/gap.dart').deleteSync();

    // Then
    expect(read.changed(packages: {'gap': hosted}, builtAt: built), isNull);
  });

  test('Given inputs saved, when loaded, then they are the same; and '
      'anything else does not load', () {
    // Given
    final read = recordNow();
    final path = '${tmp.path}/build/inputs.json';

    // When
    read.save(path);
    final back = BuildInputs.load(path)!;

    // Then
    expect(back.roots, read.roots);
    expect(back.files, read.files);
    expect(back.names, read.names);
    write(path, '{"roots": 3}');
    expect(BuildInputs.load(path), isNull);
    expect(BuildInputs.load('${tmp.path}/none.json'), isNull);
  });
}
