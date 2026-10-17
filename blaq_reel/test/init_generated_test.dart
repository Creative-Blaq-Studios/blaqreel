import 'dart:io';

import 'package:blaq_reel/cli/init.dart';
import 'package:blaq_reel/cli/project.dart';
import 'package:flutter_test/flutter_test.dart';

/// What `init` writes must be Dart that parses, whatever the app has: a
/// `// TODO` after an argument once swallowed the comma that ends it, and the
/// first cut did not compile. Each file is read by `dart format`, which
/// stops at the first syntax error. Skipped where `dart` is not on the PATH.
final _hasDart = () {
  try {
    return Process.runSync('dart', ['--version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}();

void main() {
  late Directory app;
  setUp(() => app = Directory.systemTemp.createTempSync('blaq_reel_init'));
  tearDown(() => app.deleteSync(recursive: true));

  /// A scratch app with [deps], and a screen in lib/ when [screen] is true.
  Project scratch(List<String> deps, {required bool screen}) {
    File('${app.path}/pubspec.yaml').writeAsStringSync(
      'name: scratch\ndependencies:\n${[for (final d in deps) '  $d: any'].join('\n')}\n',
    );
    Directory('${app.path}/lib').createSync();
    if (screen) {
      File(
        '${app.path}/lib/home_screen.dart',
      ).writeAsStringSync('class HomeScreen extends StatelessWidget {}');
    }
    return Project(app);
  }

  /// What `dart format` says of [file]: its exit code, 0 when it parses.
  ProcessResult read(String file) =>
      Process.runSync('dart', ['format', '--output=none', file]);

  final cases = {
    'riverpod, with a screen': (['flutter_riverpod'], true),
    'bloc, with a screen': (['flutter_bloc'], true),
    'get_it, with a screen': (['get_it'], true),
    'no state management, with a screen': (<String>[], true),
    'riverpod, with no screen found': (['flutter_riverpod'], false),
    'no state management, with no screen found': (<String>[], false),
  };

  for (final MapEntry(:key, value: (deps, screen)) in cases.entries) {
    test('Given an app with $key, when initialized, then every Dart file '
        'it writes parses', () {
      final project = scratch(deps, screen: screen);
      final written = initReels(project);
      final dart = [
        for (final f in written)
          if (f.endsWith('.dart')) '${app.path}/$f',
      ];
      expect(dart, isNotEmpty);
      for (final file in dart) {
        final r = read(file);
        expect(r.exitCode, 0, reason: '$file\n${r.stderr}');
      }
    }, skip: !_hasDart);
  }

  test('Given a screen, then the first cut names it and its note is on a line '
      'of its own', () {
    final project = scratch(['flutter_riverpod'], screen: true);
    initReels(project);
    final first = File(
      '${app.path}/app_reels/cuts/first.dart',
    ).readAsStringSync();
    expect(first, contains('      screen: const HomeScreen(),\n'));
    // No line has code and then a note: a note ends its line.
    for (final line in first.split('\n')) {
      if (line.contains('// TODO')) {
        expect(line.trimLeft(), startsWith('//'), reason: line);
      }
    }
  });

  test('Given no screen, then the first cut has a placeholder to replace', () {
    final project = scratch(<String>[], screen: false);
    initReels(project);
    final first = File(
      '${app.path}/app_reels/cuts/first.dart',
    ).readAsStringSync();
    expect(first, contains('      screen: const Placeholder(),\n'));
    expect(first, contains('// TODO: a screen of the app.'));
  });
}
