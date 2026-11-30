// What a fresh install's rehearsal found in setting up, on scratch apps in
// temporary folders: init reads a theme, fonts and an accent from a
// package the app takes by path and from main.dart, writes a Mac-path host
// (prepare, a transparent Material, package:material_ui when the app draws
// with it) and points at the .reel flow; the editor opens the film it is
// launched on; render and stills say which JSON-reel options a .reel does
// not take; lsp --check catches a phone whose screen is not staged; and the
// Mac app takes reel.yaml's FFmpeg.
import 'dart:io';

import 'package:args/args.dart';
import 'package:blaq_reel/cli/edit_command.dart';
import 'package:blaq_reel/cli/init.dart';
import 'package:blaq_reel/cli/lsp_command.dart';
import 'package:blaq_reel/cli/mac_render.dart';
import 'package:blaq_reel/cli/project.dart';
import 'package:blaq_reel/editor.dart' show editorShot, starterShotPath;
import 'package:blaq_reel/reel_script.dart';
import 'package:blaq_reel/src/ffmpeg_path.dart';
import 'package:flutter_test/flutter_test.dart';

final _hasDart = () {
  try {
    return Process.runSync('dart', ['--version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}();

void main() {
  late Directory tmp;
  late Directory app;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('blaq_reel_setup');
    app = Directory('${tmp.path}/app')..createSync();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  void write(String path, String text) => File('${tmp.path}/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  /// An app drawn with material_ui, its theme, fonts and accent in a shared
  /// package it takes by path (as a pub workspace keeps them), and more of
  /// another, brighter colour in its own features than of the accent.
  Project shared() {
    write('app/pubspec.yaml', '''
name: wallet
dependencies:
  flutter:
    sdk: flutter
  material_ui: ^1.1.1
  hooks_riverpod: ^2.6.1
  flutter_riverpod: ^2.6.1
  wallet_shared:
    path: ../wallet_shared
''');
    write('wallet_shared/pubspec.yaml', '''
name: wallet_shared
flutter:
  fonts:
    - family: Gabarito
    - family: PlusJakartaSans
''');
    write('wallet_shared/lib/theme/theme_config.dart', '''
class AppColors {
  static const light = AppColors(
    accent: Color(0xFFFFD97A),
    bg: Color(0xFFF1F1F3),
    ink: Color(0xFF17181A),
  );
  static const dark = AppColors(
    accent: Color(0xFFFFD97A),
    bg: Color(0xFF15171A),
    ink: Color(0xFFF1F2F4),
  );
}

class AppTheme {
  static ThemeData get dark => _build();
  static ThemeData get light => _build();
}
''');
    write('app/lib/main.dart', '''
import 'package:material_ui/material_ui.dart';

void main() {}
''');
    write('app/lib/features/home/home_screen.dart', '''
import 'package:material_ui/material_ui.dart';

class HomeScreen extends StatelessWidget {}
const a = Color(0xFFE07A52);
const b = Color(0xFFE07A52);
const c = Color(0xFFE07A52);
const d = Color(0xFF4A8BA8);
''');
    return Project(app);
  }

  group('What init reads', () {
    test('Given an accent named in a shared package, when surveyed, then it '
        'wins over the brighter colour the features use most', () {
      final s = AppSurvey.of(shared());
      expect(s.accent, '#FFD97A');
      expect(s.ink, '#17181A');
      expect(s.paper, '#F1F1F3');
      expect(s.isNamed('accent'), isTrue);
      expect(s.fonts, [
        'packages/wallet_shared/Gabarito',
        'packages/wallet_shared/PlusJakartaSans',
      ]);
      expect(s.materialUi, isTrue);
      expect(s.riverpod, 'hooks_riverpod');
      expect(s.theme!.expression, 'AppTheme.light');
      expect(s.theme!.import, 'package:wallet_shared/theme/theme_config.dart');
    });

    test('Given flutter create\'s main.dart, when surveyed, then its theme '
        'and its seed colour are read', () {
      write('app/pubspec.yaml', 'name: fresh\n');
      write('app/lib/main.dart', '''
import 'package:flutter/material.dart';

class MyApp extends StatelessWidget {
  Widget build(BuildContext context) => MaterialApp(
    theme: ThemeData(
      // This is the theme of your application.
      colorScheme: .fromSeed(seedColor: Colors.deepPurple),
    ),
    home: const MyHomePage(title: 'Home'),
  );
}

class MyHomePage extends StatelessWidget {
  const MyHomePage({super.key, required this.title});
  final String title;
}
''');
      final s = AppSurvey.of(Project(app));
      expect(
        s.theme!.expression,
        'ThemeData(colorScheme: .fromSeed(seedColor: Colors.deepPurple))',
      );
      expect(s.theme!.import, isNull);
      expect(s.accent, '#673AB7');
      expect(s.materialUi, isFalse);
    });

    test('Given a theme main.dart builds from the app\'s own names, then it '
        'is not copied', () {
      write('app/pubspec.yaml', 'name: fresh\n');
      write('app/lib/main.dart', '''
final app = MaterialApp(theme: ThemeData(colorScheme: myScheme));
''');
      expect(AppSurvey.of(Project(app)).theme, isNull);
    });
  });

  group('What init writes', () {
    test('Given a material_ui app, then the host is the Mac path\'s, drawn '
        'with material_ui and its bridge on a transparent Material', () {
      final s = AppSurvey.of(shared());
      final host = hostTemplate(s);
      expect(host, contains("import 'package:material_ui/material_ui.dart';"));
      expect(host, isNot(contains('package:flutter/material.dart')));
      expect(host, contains('MaterialUiCompatibilityBridge('));
      expect(host, contains('Material(type: MaterialType.transparency'));
      expect(host, contains("import 'package:hooks_riverpod/"));
      // material_ui's own sparkle ink, made steady so a render repeats.
      expect(host, contains('theme: steadyInk(AppTheme.light),'));
      expect(host, contains('ThemeData steadyInk(ThemeData theme)'));
      expect(host, contains('InkSparkle.constantTurbulenceSeedSplashFactory'));
      expect(
        host,
        contains(
          "import 'package:wallet_shared/theme/theme_config.dart' "
          'show AppTheme;',
        ),
      );
      expect(host, contains('prepare: () async {}'));
      expect(host, isNot(contains('ready:')));
      expect(host, isNot(contains('FontLoader')));
      expect(host, isNot(contains('services.dart')));
    });

    test(
      'Given a material_ui app, then the kit sets its type from the '
      'shared fonts and its palette from the theme\'s colours one by one',
      () {
        final kit = kitTemplate(AppSurvey.of(shared()));
        expect(
          kit,
          contains("headline: ReelFace('packages/wallet_shared/Gabarito')"),
        );
        expect(kit, contains('ReelPalette.fromTokens('));
        expect(kit, contains('_theme.colorScheme.primary'));
        expect(kit, isNot(contains('fromTheme(')));
        expect(kit, contains('final _theme = AppTheme.light;'));
        expect(kit, isNot(contains('studio')));
      },
    );

    test('Given apps of every kind, then the host and kit parse', () {
      final cases = <String, Project Function()>{
        'material_ui': shared,
        'flutter create': () {
          write('app/pubspec.yaml', 'name: fresh\n');
          write('app/lib/main.dart', '''
final a = MaterialApp(
  theme: ThemeData(colorScheme: .fromSeed(seedColor: Colors.teal)),
  home: const MyHomePage(title: 'Home'),
);
class MyHomePage {}
''');
          return Project(app);
        },
      };
      for (final MapEntry(:key, :value) in cases.entries) {
        final s = AppSurvey.of(value());
        for (final (name, text) in [
          ('host', hostTemplate(s)),
          ('kit', kitTemplate(s)),
        ]) {
          final f = File('${tmp.path}/$key-$name.dart')
            ..writeAsStringSync(text);
          final r = Process.runSync('dart', [
            'format',
            '--output=none',
            f.path,
          ]);
          expect(r.exitCode, 0, reason: '$key $name\n${r.stderr}\n$text');
        }
      }
    }, skip: !_hasDart);

    test('Given init on a Mac, then its next steps are the .reel flow, not '
        'the browser studio', () {
      final s = AppSurvey.of(shared());
      final lines = nextSteps(s, mac: true, staged: false).join('\n');
      for (final step in [
        'kit.dart',
        'blaq_reel doctor',
        'blaq_reel stills app_reels/shots/first.reel',
        'blaq_reel render',
        'blaq_reel edit',
      ]) {
        expect(lines, contains(step));
      }
      expect(lines, isNot(contains('studio')));
      expect(
        nextSteps(s, mac: false, staged: false).join('\n'),
        contains('lsp --check'),
      );
    });

    test('Given init on Linux, then its next steps are the .reel flow, with '
        'the editor left to a Mac', () {
      final s = AppSurvey.of(shared());
      final lines = nextSteps(
        s,
        mac: true,
        editor: false,
        staged: false,
      ).join('\n');
      expect(lines, contains('blaq_reel stills app_reels/shots/first.reel'));
      expect(lines, contains('blaq_reel render'));
      expect(lines, isNot(contains('blaq_reel edit')));
      expect(lines, contains('opens on a Mac'));
    });

    test('Given init, then REELS.md walks the .reel flow, and names the '
        'browser studio only among the older JSON reels', () {
      final project = shared();
      initReels(project);
      final guide = File('${app.path}/app_reels/REELS.md').readAsStringSync();
      final older = guide.indexOf('## Older JSON reels');
      expect(older, greaterThan(0));
      expect(guide.substring(0, older), isNot(contains('blaq_reel studio')));
      for (final c in ['doctor', 'stills', 'render', 'export', 'edit']) {
        expect(guide, contains('dart run blaq_reel $c'));
      }
      final yaml = File('${app.path}/app_reels/reel.yaml').readAsStringSync();
      expect(yaml, contains('accent: "#FFD97A" # named accent in the source'));
      expect(yaml, contains('display: packages/wallet_shared/Gabarito'));
    });
  });

  group('The editor', () {
    test('Given no film named, then it opens the newest in shots/, else the '
        'starter', () {
      final shots = Directory('${tmp.path}/shots')..createSync();
      expect(editorShot(null, shots: shots.path), starterShotPath);
      File('${shots.path}/first.reel').writeAsStringSync('scene "a" 1s\n');
      final promo = File('${shots.path}/promo.reel')
        ..writeAsStringSync('scene "b" 1s\n');
      promo.setLastModifiedSync(DateTime.now().add(const Duration(minutes: 1)));
      expect(editorShot(null, shots: shots.path), '${shots.path}/promo.reel');
      expect(
        editorShot('app_reels/shots/other.reel', shots: shots.path),
        'app_reels/shots/other.reel',
      );
    }, skip: Platform.environment['BLAQ_REEL_SHOT'] != null);

    test('Given `edit`, then the editor is told the film and the app, and '
        'never told to render', () {
      final env = editorEnvironment('/apps/wallet', '/apps/wallet/x.reel');
      expect(env['BLAQ_REEL_SHOT'], '/apps/wallet/x.reel');
      expect(env['BLAQ_REEL_ROOT'], '/apps/wallet');
      for (final k in ['BLAQ_REEL_RENDER', 'BLAQ_REEL_JOB', 'BLAQ_REEL_PLAN']) {
        expect(env[k], '', reason: k);
      }
    });
  });

  group('A .reel and the JSON reels\' options', () {
    ArgParser parser() {
      final p = ArgParser()
        ..addOption('format')
        ..addOption('fps')
        ..addFlag('4k', negatable: false)
        ..addFlag('audio', defaultsTo: true)
        ..addOption('jobs')
        ..addOption('lang');
      addMacOptions(p);
      return p;
    }

    test('Given --format and --4k on a .reel, then render says each does '
        'nothing and why; --no-audio is taken', () {
      final r = parser().parse([
        'app_reels/shots/promo.reel',
        '--format',
        'wide',
        '--4k',
        '--no-audio',
      ]);
      final lines = ignoredForScript(r, render: true);
      expect(lines, hasLength(2));
      expect(lines.first, contains('--format does nothing for a .reel'));
      expect(lines.first, contains('export'));
      expect(lines.last, contains('--4k'));
      expect(
        ignoredForScript(parser().parse(['x.reel']), render: true),
        isEmpty,
      );
    });

    test('Given --jobs on stills of a .reel, then nothing is said: stills '
        'take no --jobs', () {
      final r = parser().parse(['x.reel', '--jobs', '2', '--fps', '15']);
      expect(ignoredForScript(r, render: false).single, contains('--fps'));
    });
  });

  group('lsp --check', () {
    test('Given a phone on a screen the kit does not stage, then it is an '
        'error at the phone line; a staged one is not', () {
      write('app/pubspec.yaml', 'name: wallet\n');
      write('app/app_reels/kit.dart', '''
final kit = ReelKit(screens: {
  'home': const ReelScreen(HomeScreen(), label: 'Home'),
});
''');
      final text = starterScript(name: 'promo', screen: 'nope');
      write('app/app_reels/shots/promo.reel', text);
      final path = '${app.path}/app_reels/shots/promo.reel';
      final unstaged = unstagedPhones(path, parseScript(text));
      expect(unstaged.single.$2, 'nope');
      expect(text.substring(unstaged.single.$1), startsWith('nope'));
      final fine = starterScript(name: 'promo', screen: 'home');
      expect(unstagedPhones(path, parseScript(fine)), isEmpty);
      // A script in no app is only read.
      expect(
        unstagedPhones('${tmp.path}/loose.reel', parseScript(text)),
        isEmpty,
      );
    });
  });

  group("reel.yaml's FFmpeg", () {
    test('Given the environment, reel.yaml or neither, then the Mac app '
        'runs the FFmpeg each names, in that order', () {
      write('app/app_reels/reel.yaml', 'name: wallet\nffmpeg: /bin/ls\n');
      expect(reelFfmpeg(root: app.path, environment: {}), '/bin/ls');
      expect(
        reelFfmpeg(
          root: app.path,
          environment: {'BLAQ_REEL_FFMPEG': '/opt/ff/ffmpeg'},
        ),
        '/opt/ff/ffmpeg',
      );
      write('app/app_reels/reel.yaml', 'ffmpeg: /no/such/ffmpeg\n');
      expect(
        reelFfmpeg(root: app.path, environment: {}),
        anyOf('ffmpeg', '/opt/homebrew/bin/ffmpeg'),
      );
    });

    test('Given a reel.yaml written on a Mac, on a machine without that '
        'FFmpeg (Linux, a CI runner), then the command line passes the path '
        'over too', () {
      write('app/pubspec.yaml', 'name: wallet\n');
      write('app/app_reels/reel.yaml', 'ffmpeg: /no/such/ffmpeg\n');
      final ffmpeg = Project(app).ffmpeg;
      expect(ffmpeg, isNot('/no/such/ffmpeg'));
      write('app/app_reels/reel.yaml', 'ffmpeg: /bin/ls\n');
      if (Platform.environment['BLAQ_REEL_FFMPEG'] == null) {
        expect(Project(app).ffmpeg, '/bin/ls');
      }
    });
  });
}
