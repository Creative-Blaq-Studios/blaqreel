import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:blaq_reel/cli/remove_command.dart';
import 'package:flutter_test/flutter_test.dart';

const _pubspec = '''
name: khumio
environment:
  sdk: ^3.9.0

dependencies:
  flutter:
    sdk: flutter

dev_dependencies:
  flutter_test:
    sdk: flutter
  patrol: ^4.9.0
  blaq_reel:
    git:
      url: https://github.com/Creative-Blaq-Studios/blaqreel.git
      path: blaq_reel
      ref: main

flutter:
  uses-material-design: true
''';

void main() {
  group('taking the dependency out', () {
    test('given blaq_reel from git in dev_dependencies, then it goes with '
        'its lines, and the rest stays as it was', () {
      final out = withoutDependency(_pubspec, 'blaq_reel')!;
      expect(out, isNot(contains('blaq_reel')));
      expect(out, isNot(contains('github.com')));
      expect(out, contains('  patrol: ^4.9.0\n\nflutter:'));
      expect(out, contains('uses-material-design: true'));
    });

    test('given a pubspec without it, then there is nothing to take out', () {
      expect(
        withoutDependency('name: x\ndependencies:\n  a: ^1.0.0\n', 'blaq_reel'),
        isNull,
      );
    });

    test('given an overrides file BlaqReel alone needed, then it is empty '
        'once its entry is out; one with others is not', () {
      final alone = withoutDependency(
        '# Local testing only.\ndependency_overrides:\n  blaq_reel:\n    path: ../BlaqReel/blaq_reel\n',
        'blaq_reel',
      )!;
      expect(isEmptyYaml(alone), isTrue);
      final shared = withoutDependency(
        'dependency_overrides:\n  blaq_reel:\n    path: x\n  intl: 0.19.0\n',
        'blaq_reel',
      )!;
      expect(isEmptyYaml(shared), isFalse);
      expect(shared, contains('intl: 0.19.0'));
    });

    test('given .gitignore with BlaqReel\'s block, then the block goes and '
        'no gap is left', () {
      const ignore =
          '/releases/\n\n# BlaqReel output\napp_reels/out/\napp_reels/sound/\n';
      expect(withoutIgnores(ignore), '/releases/\n');
      expect(withoutIgnores('/build/\n'), isNull);
    });

    test('given a film\'s own files, then they are told from the rest', () {
      expect(isFilmFile('brief.md'), isTrue);
      expect(isFilmFile('brief.launch.md'), isTrue);
      expect(isFilmFile('shots/promo.reel'), isTrue);
      expect(isFilmFile('music/CREDITS.md'), isTrue);
      expect(isFilmFile('screens.json'), isTrue);
      expect(isFilmFile('out/render/promo/promo.mp4'), isFalse);
      expect(isFilmFile('editor/pubspec.yaml'), isFalse);
      expect(isFilmFile('kit.dart'), isFalse);
    });
  });

  group('remove', () {
    late Directory app;
    late Directory before;

    setUp(() {
      before = Directory.current;
      app = Directory.systemTemp.createTempSync('remove_');
      File('${app.path}/pubspec.yaml').writeAsStringSync(_pubspec);
      File(
        '${app.path}/.gitignore',
      ).writeAsStringSync('/build/\n\n# BlaqReel output\napp_reels/out/\n');
      File('${app.path}/pubspec_overrides.yaml').writeAsStringSync(
        'dependency_overrides:\n  blaq_reel:\n    path: /somewhere/blaq_reel\n',
      );
      for (final f in [
        'brief.md',
        'shots/promo.reel',
        'kit.dart',
        'out/render/promo/promo.mp4',
        'editor/pubspec.yaml',
      ]) {
        File('${app.path}/app_reels/$f')
          ..createSync(recursive: true)
          ..writeAsStringSync('x');
      }
      Directory.current = app;
    });

    tearDown(() {
      Directory.current = before;
      app.deleteSync(recursive: true);
    });

    Future<int?> run(List<String> args) {
      final runner = CommandRunner<int>('blaq_reel', '')
        ..addCommand(RemoveCommand());
      return runner.run(['remove', ...args]);
    }

    test('given --dry-run, then nothing is removed', () async {
      expect(await run(['--dry-run']), 0);
      expect(Directory('${app.path}/app_reels').existsSync(), isTrue);
      expect(
        File('${app.path}/pubspec.yaml').readAsStringSync(),
        contains('blaq_reel'),
      );
    });

    test(
      'given --yes, then app_reels, the dependency, the overrides file '
      'and the ignore lines are all gone, and the app is as it was',
      () async {
        expect(await run(['--yes', '--no-pub']), 0);
        expect(Directory('${app.path}/app_reels').existsSync(), isFalse);
        expect(
          File('${app.path}/pubspec.yaml').readAsStringSync(),
          isNot(contains('blaq_reel')),
        );
        expect(
          File('${app.path}/pubspec_overrides.yaml').existsSync(),
          isFalse,
        );
        expect(File('${app.path}/.gitignore').readAsStringSync(), '/build/\n');
      },
    );

    test('given --keep-films, then the brief and the scripts stay and the '
        'rest of app_reels goes', () async {
      expect(await run(['--yes', '--no-pub', '--keep-films']), 0);
      expect(File('${app.path}/app_reels/brief.md').existsSync(), isTrue);
      expect(
        File('${app.path}/app_reels/shots/promo.reel').existsSync(),
        isTrue,
      );
      expect(File('${app.path}/app_reels/kit.dart').existsSync(), isFalse);
      expect(Directory('${app.path}/app_reels/out').existsSync(), isFalse);
      expect(Directory('${app.path}/app_reels/editor').existsSync(), isFalse);
    });
  });

  test('given a build or render of the app still running, then remove stops '
      'it, and only it', () async {
    // Given a process whose command line holds the app's app_reels/
    final marker = '/tmp/blaq-reel-remove-test-$pid/app_reels/';
    final running = await Process.start('sh', ['-c', 'sleep 30; true', marker]);
    final other = await Process.start('sleep', ['30']);
    addTearDown(() => other.kill());

    // When remove stops what runs from there
    final stopped = stopRunningFrom(marker);

    // Then that one ends, and the other runs on
    expect(stopped, 1);
    expect(
      await running.exitCode.timeout(const Duration(seconds: 5)),
      isNot(0),
    );
    expect(Process.runSync('kill', ['-0', '${other.pid}']).exitCode, 0);
  });
}
