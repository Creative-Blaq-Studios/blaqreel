import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:blaq_reel/cli/browser_app.dart';
import 'package:blaq_reel/cli/browser_host.dart';
import 'package:blaq_reel/cli/doctor.dart';
import 'package:blaq_reel/cli/mac_render.dart';
import 'package:blaq_reel/cli/setup_check.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every file of this package that [start] imports, directly or not, and
/// every other library they name.
({Set<String> files, Set<String> others}) importsOf(String start) {
  final files = <String>{}, others = <String>{};
  final queue = [File(start).absolute.path];
  final directive = RegExp(r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''');
  while (queue.isNotEmpty) {
    final f = queue.removeLast();
    if (!File(f).existsSync() || !files.add(f)) continue;
    for (final line in File(f).readAsLinesSync()) {
      final uri = directive.firstMatch(line)?.group(1);
      if (uri == null) continue;
      if (uri.startsWith('package:blaq_reel/')) {
        queue.add(
          File(
            'lib/${uri.substring('package:blaq_reel/'.length)}',
          ).absolute.path,
        );
      } else if (uri.startsWith('dart:') || uri.startsWith('package:')) {
        others.add(uri);
      } else {
        queue.add(File(f).parent.uri.resolve(uri).toFilePath());
      }
    }
  }
  return (files: files, others: others);
}

void main() {
  late Directory app;

  setUp(() => app = Directory.systemTemp.createTempSync('browser_lane'));
  tearDown(() => app.deleteSync(recursive: true));

  group('the lane', () {
    String lane(List<String> args, {Map<String, String> env = const {}}) {
      final p = ArgParser();
      addBuildOptions(p);
      return laneOf(p.parse(args), 'usage', root: app.path, environment: env);
    }

    test('Given --lane browser, BLAQ_REEL_LANE or reel.yaml naming it, then '
        'the browser lane', () {
      // Given
      File('${app.path}/app_reels/reel.yaml')
        ..createSync(recursive: true)
        ..writeAsStringSync('lane: browser\n');

      // Then
      expect(lane(['--lane', 'browser']), browserLane);
      expect(lane([], env: {'BLAQ_REEL_LANE': 'browser'}), browserLane);
      expect(lane([]), browserLane);
    });

    test('Given --lane browser with --mode, then it is refused: a mode '
        'names a Mac build', () {
      expect(
        () => lane(['--lane', 'browser', '--mode', 'debug']),
        throwsA(isA<UsageException>()),
      );
    });
  });

  group('the web build', () {
    test('Given an app with a film package, when prepared, then the web '
        'launcher and the page are written once', () {
      // Given
      File('${app.path}/pubspec.yaml').writeAsStringSync('name: my_app\n');
      File('${app.path}/app_reels/editor/pubspec.yaml')
        ..createSync(recursive: true)
        ..writeAsStringSync('name: my_app_reels\n');
      final build = BrowserBuild(app.path);

      // When
      final wrote = build.prepare();
      final again = build.prepare();

      // Then
      expect(wrote, [
        'app_reels/web_main.dart',
        'app_reels/editor/web/index.html',
      ]);
      expect(again, isEmpty);
      final launcher = File(
        '${app.path}/app_reels/web_main.dart',
      ).readAsStringSync();
      expect(launcher, contains("import 'package:blaq_reel/web.dart';"));
      expect(launcher, contains('blaqReelWeb(host: host, kit: kit)'));
      expect(launcher, contains('my_app'));
      expect(
        File('${app.path}/app_reels/editor/web/index.html').readAsStringSync(),
        contains('flutter_bootstrap.js'),
      );
    });

    test('Given the build, then it keeps class names (profile), skips the '
        'trial WebAssembly compile, and is not built yet', () {
      // Given
      File('${app.path}/app_reels/editor/pubspec.yaml')
        ..createSync(recursive: true)
        ..writeAsStringSync('name: my_app_reels\n');
      final build = BrowserBuild(app.path);

      // Then
      expect(
        build.buildArguments,
        containsAll(['web', '--profile', '--no-wasm-dry-run']),
      );
      expect(build.buildArguments.last, '../web_main.dart');
      expect(build.folder, '${app.path}/app_reels/editor/build/web_reel');
      expect(build.staleBecause(), 'not built yet');
    });

    test('Given a build log that names a native-only library, then the '
        'reason says which and through which packages', () {
      // Given
      const log = '''
Target dart2js failed: ProcessException: Process exited abnormally with exit code 1:
/pub/drift-2.31.0/lib/src/sqlite3/database_tracker.dart:1:8:
Error: Dart library 'dart:ffi' is not available on this platform.
import 'dart:ffi';
Info: The unavailable library 'dart:ffi' is imported through these packages:

    ../../host.dart => package:my_app => package:drift => package:sqlite3 => dart:ffi
    ../../host.dart => package:my_app => package:drift => dart:ffi
''';

      // When
      final said = webBuildBlocker(log)!;

      // Then
      expect(said, contains('dart:ffi'));
      expect(
        said,
        contains('package:my_app => package:drift => package:sqlite3'),
      );
      expect(said, contains('--lane headless'));
      expect(webBuildBlocker('Error: a type error'), isNull);
    });
  });

  group('the host', () {
    test('Given a browser\'s GPU line, then a software one is told apart', () {
      expect(
        softwareGpu('ANGLE (Apple, ANGLE Metal Renderer: Apple M4)'),
        false,
      );
      expect(
        softwareGpu('ANGLE (Google, Vulkan 1.3 (SwiftShader Device))'),
        true,
      );
      expect(softwareGpu('llvmpipe (LLVM 15.0.6, 128 bits)'), true);
      expect(softwareGpu('none: this browser has no WebGL2'), true);
    });

    test('Given a URL path, then only a file inside the folder is served', () {
      // Given
      File('${app.path}/web/index.html')
        ..createSync(recursive: true)
        ..writeAsStringSync('page');
      File('${app.path}/web/assets/a.bin')
        ..createSync(recursive: true)
        ..writeAsStringSync('a');
      File('${app.path}/secret.txt').writeAsStringSync('no');
      final folder = '${app.path}/web';

      // Then
      expect(servedFile(folder, '/')!.path, '$folder/index.html');
      expect(servedFile(folder, '/assets/a.bin')!.path, '$folder/assets/a.bin');
      expect(servedFile(folder, '/../secret.txt'), isNull);
      expect(servedFile(folder, '/assets/../../secret.txt'), isNull);
      expect(servedFile(folder, '/missing.js'), isNull);
    });

    test('Given a file\'s name, then its MIME type', () {
      expect(mimeOf('main.dart.js'), startsWith('text/javascript'));
      expect(mimeOf('main.dart.wasm'), 'application/wasm');
      expect(mimeOf('index.html'), startsWith('text/html'));
      expect(mimeOf('shader.frag'), 'application/octet-stream');
    });

    test('Given a render, then Chrome is started headless, on a profile of '
        'its own, with the GPU asked for and the extra arguments kept', () {
      // When
      final args = chromeArguments(
        url: 'http://127.0.0.1:4000/',
        profile: '/tmp/p',
        width: 1080,
        height: 1920,
        extra: ['--use-angle=vulkan'],
      );

      // Then
      expect(args, containsAll(['--headless=new', '--user-data-dir=/tmp/p']));
      expect(
        args,
        containsAll(['--ignore-gpu-blocklist', '--use-angle=vulkan']),
      );
      expect(args.last, 'http://127.0.0.1:4000/');
    });

    test('Given the sound host, then its bundle is built for this '
        'machine, not for Flutter\'s default platform', () {
      // When
      final args = SoundHostBuild(app.path).buildArguments;

      // Then
      final at = args.indexOf('--target-platform');
      expect(at, greaterThan(0));
      expect(args[at + 1], SoundHostBuild.target);
      expect(args[at + 1], isNot(startsWith('android')));
    });

    test('Given a sound host built after a change it does not read, when '
        'its kernel is older than that change, then it is current; and a '
        'change to a file it read makes it stale', () {
      // Given a built host whose depfile names one file (with a space)
      final b = SoundHostBuild(app.path);
      final read = File('${app.path}/my lib/sound.dart')
        ..createSync(recursive: true)
        ..writeAsStringSync('// read');
      final other = File('${app.path}/stage.dart')..writeAsStringSync('// not');
      File(b.kernel)
        ..createSync(recursive: true)
        ..writeAsStringSync('kernel');
      File(
        '${b.folder}/bundle.d',
      ).writeAsStringSync('${b.kernel}: ${read.path.replaceAll(' ', r'\ ')}\n');
      final stamp = File('${b.folder}/build.json')
        ..writeAsStringSync(jsonEncode({'version': b.flutter?.version}));
      final t = DateTime.now();
      File(b.kernel).setLastModifiedSync(t.subtract(const Duration(hours: 2)));
      other.setLastModifiedSync(t.subtract(const Duration(hours: 1)));
      read.setLastModifiedSync(t.subtract(const Duration(hours: 1)));
      stamp.setLastModifiedSync(t);

      // When, Then: the kernel's age alone does not make it stale
      expect(depfileInputs('${b.folder}/bundle.d'), [read.path]);
      expect(b.staleBecause(), isNull);

      // When the file it read changes, Then it is stale
      read.setLastModifiedSync(t.add(const Duration(minutes: 1)));
      expect(b.staleBecause(), 'sound.dart changed');
    });

    test('Given a film taken from the canvas, then Chrome\'s window is its '
        'stage at the job\'s pixels a point, and frames are not capped', () {
      // Given a tall film, a wide one, and a script with no size line
      const tall = 'film launch\n  size 1080×1920\n';
      const wide = 'film launch\n  size 1920×1080\n';
      const bare = 'film launch\n';

      // When
      final film = canvasWindow(tall, draft: false);
      final draft = canvasWindow(tall, draft: true);
      final wideFilm = canvasWindow(wide, draft: false);
      final args = chromeArguments(
        url: 'http://127.0.0.1:4000/',
        profile: '/tmp/p',
        width: film.width,
        height: film.height,
        scale: film.scale,
        uncapped: true,
      );

      // Then the stage's points (and room for the window's own frame), at
      // 2 pixels a point for the film and 1 for a draft at half its size
      expect(film.width, 540);
      expect(film.height, greaterThanOrEqualTo(960 + 100));
      expect(film.scale, 2);
      expect(draft.width, 540);
      expect(draft.scale, 1);
      expect(wideFilm.width, 960);
      expect(canvasWindow(bare, draft: false).width, 540);
      expect(
        args,
        containsAll([
          '--window-size=540,${film.height}',
          '--force-device-scale-factor=2',
          '--disable-frame-rate-limit',
          '--disable-gpu-vsync',
        ]),
      );
    });

    test('Given BLAQ_REEL_CHROME_ARGS, then its arguments are added; as '
        'root on Linux, --no-sandbox too, once', () {
      // When
      final plain = chromeExtraArguments({
        'BLAQ_REEL_CHROME_ARGS': '--use-angle=vulkan  --mute-audio',
      }, asRoot: false);
      final root = chromeExtraArguments(const {}, asRoot: true);
      final both = chromeExtraArguments({
        'BLAQ_REEL_CHROME_ARGS': '--no-sandbox',
      }, asRoot: true);

      // Then
      expect(plain, ['--use-angle=vulkan', '--mute-audio']);
      expect(root, ['--no-sandbox']);
      expect(both, ['--no-sandbox']);
    });

    test('Given the host and the build, then neither reaches Flutter: the '
        'command line runs with plain Dart', () {
      for (final file in [
        'lib/cli/browser_host.dart',
        'lib/cli/browser_app.dart',
      ]) {
        // When
        final uses = importsOf(file).others;

        // Then
        expect(
          uses.where((u) => u.startsWith('package:flutter') || u == 'dart:ui'),
          isEmpty,
          reason: file,
        );
      }
    });

    test('Given the page\'s runner and the frame stepper, then neither '
        'reaches a native-only library: they compile for the web', () {
      // When
      final uses = importsOf('lib/src/shot/film_frames.dart').others;

      // Then
      expect(uses, isNot(contains('dart:ffi')));
    });
  });

  group('stills', () {
    test('Given the page\'s word on a sheet, when stills.json is written, '
        'then the script, Chrome\'s start and the PNGs\' time are added, '
        'and an earlier sheet\'s stills that are not this one\'s go', () {
      // Given
      final out = Directory('${app.path}/stills')..createSync();
      final stale = File('${out.path}/f0010-0.33s.png')..writeAsStringSync('');
      final kept = File('${out.path}/f0020-0.67s.png')..writeAsStringSync('');
      final other = File('${out.path}/notes.txt')..writeAsStringSync('');

      // When
      writeStillsJson(
        out.path,
        {
          'film': 'launch',
          'framesDrawn': 21,
          'stills': [
            {'frame': 20, 'seconds': 0.67, 'file': kept.path},
          ],
          'timings': {
            'ms': {'draw': 900.0, 'contactSheet': 40.0},
          },
        },
        script: '/app/app_reels/shots/launch.reel',
        pngMs: 12,
        chromeMs: 1500000,
        pageLoadMs: 700000,
      );

      // Then
      final j =
          jsonDecode(File('${out.path}/stills.json').readAsStringSync())
              as Map<String, Object?>;
      expect(j['script'], '/app/app_reels/shots/launch.reel');
      expect(j['framesDrawn'], 21);
      final ms = (j['timings']! as Map)['ms'] as Map;
      expect(ms['chrome'], 1500.0);
      expect(ms['pageLoad'], 700.0);
      expect(ms['draw'], 900.0);
      expect(ms['png'], 12);
      expect(stale.existsSync(), isFalse);
      expect(kept.existsSync(), isTrue);
      expect(other.existsSync(), isTrue);
    });

    test(
      'Given a still\'s pixels, when written, then a PNG of that size',
      () async {
        // Given
        final ffmpeg = Platform.environment['BLAQ_REEL_FFMPEG'] ?? 'ffmpeg';
        final file = '${app.path}/f0001-0.03s.png';
        final rgba = Uint8List(4 * 3 * 2)..fillRange(0, 24, 200);

        // When
        try {
          await writePng(ffmpeg, rgba, 3, 2, file);
        } on ProcessException {
          markTestSkipped('no FFmpeg here');
          return;
        }

        // Then
        final png = File(file).readAsBytesSync();
        expect(png.sublist(1, 4), 'PNG'.codeUnits);
        // The IHDR chunk: width and height, big-endian, after the signature.
        expect(png[19], 3);
        expect(png[23], 2);
      },
    );

    test('Given the stills command, when its lane is the browser, then the '
        'web build is what it launches (no error that only a film may)', () {
      // Given
      final p = ArgParser();
      addBuildOptions(p);
      File('${app.path}/app_reels/reel.yaml')
        ..createSync(recursive: true)
        ..writeAsStringSync('lane: browser\n');

      // Then: a command that says it can draw in a browser takes it.
      expect(
        laneOf(p.parse([]), 'usage', root: app.path, film: true),
        browserLane,
      );
    });
  });

  group('setup', () {
    test('Given Linux with Chrome, then the browser lane is offered; given a '
        'Mac, it is not (its own lane is on the GPU)', () {
      // When
      final linux = drawingFor(
        const SetupFacts(os: 'linux', cores: 8, chrome: true),
        const <DoctorCheck>[],
      );
      final mac = drawingFor(
        const SetupFacts(os: 'macos', chrome: true),
        const <DoctorCheck>[],
      );

      // Then
      expect(linux.browser, contains('--lane auto'));
      expect(linux.toJson()['browserLane'], isNotNull);
      expect(mac.browser, isNull);
    });

    test('Given Windows, then the browser lane is named as the way to a '
        'film there, and as untried', () {
      // When
      final d = drawingFor(
        const SetupFacts(os: 'windows', chrome: true),
        const <DoctorCheck>[],
      );

      // Then
      expect(d.browser, contains('--lane auto'));
      expect(d.browser, contains('Not yet tried on Windows'));
    });
  });
}
