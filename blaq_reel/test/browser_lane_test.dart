import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:blaq_reel/cli/browser_app.dart';
import 'package:blaq_reel/cli/browser_host.dart';
import 'package:blaq_reel/cli/build_inputs.dart';
import 'package:blaq_reel/cli/doctor.dart';
import 'package:blaq_reel/cli/mac_render.dart';
import 'package:blaq_reel/cli/setup_check.dart';
import 'package:crypto/crypto.dart';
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
        containsAll(['web', '--profile', '--no-wasm-dry-run', '-O1']),
      );
      expect(build.buildArguments.last, '../web_main.dart');
      expect(build.folder, '${app.path}/app_reels/editor/build/web_reel');
      expect(build.staleBecause(), 'not built yet');
    });

    test('Given a web build that has finished, then what it read is kept; '
        'a change to BlaqReel\'s command line leaves it current, and a '
        'change to a file it read makes it stale', () {
      // Given an editor package taking BlaqReel by path
      final editor = '${app.path}/app_reels/editor';
      final blaq = '${app.path}/blaq_reel';
      File('${app.path}/pubspec.yaml').writeAsStringSync('name: my_app\n');
      File('$editor/pubspec.yaml')
        ..createSync(recursive: true)
        ..writeAsStringSync('name: my_app_reels\n');
      final stage = File('$blaq/lib/src/stage.dart')
        ..createSync(recursive: true)
        ..writeAsStringSync('// stage');
      final cli = File('$blaq/lib/cli/cli.dart')
        ..createSync(recursive: true)
        ..writeAsStringSync('// cli');
      File('$blaq/pubspec.yaml').writeAsStringSync('name: blaq_reel\n');
      File('$editor/.dart_tool/package_config.json')
        ..createSync(recursive: true)
        ..writeAsStringSync(
          jsonEncode({
            'configVersion': 2,
            'packages': [
              {'name': 'my_app_reels', 'rootUri': '../'},
              {'name': 'my_app', 'rootUri': '../../../'},
              {'name': 'blaq_reel', 'rootUri': '../../../blaq_reel/'},
            ],
          }),
        );
      // and a build that read the stage, not the command line
      final b = BrowserBuild(app.path);
      File('${b.folder}/main.dart.js')
        ..createSync(recursive: true)
        ..writeAsStringSync('// js');
      File(b.index).writeAsStringSync('<html>');
      File('$editor/.dart_tool/flutter_build/abc/dart2js.d')
        ..createSync(recursive: true)
        ..writeAsStringSync('main.dart.js: ${stage.path}\n');
      final t = DateTime.now();
      for (final f in Directory(app.path).listSync(recursive: true)) {
        if (f is File) {
          f.setLastModifiedSync(t.subtract(const Duration(hours: 1)));
        }
      }

      // When
      b.finish();
      File(b.madeWith).setLastModifiedSync(t);

      // Then
      final kept = BuildInputs.load(b.inputsFile)!;
      expect(kept.files['blaq_reel']!.keys, [
        'lib/src/stage.dart',
        'pubspec.yaml',
      ]);
      expect(b.staleBecause(), isNull);

      // When the command line changes, Then it is still current
      cli
        ..writeAsStringSync('// cli, changed')
        ..setLastModifiedSync(t.add(const Duration(minutes: 1)));
      expect(b.staleBecause(), isNull);

      // When the stage changes, Then it is stale
      stage
        ..writeAsStringSync('// stage, changed')
        ..setLastModifiedSync(t.add(const Duration(minutes: 1)));
      expect(
        b.staleBecause(),
        'blaq_reel: lib/src/stage.dart changed since the build',
      );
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

    test('Given a sound host whose BlaqReel came from git, when an update '
        'puts BlaqReel in a new folder, then it is current while the files '
        'it read hold the same, and stale when one differs', () {
      // Given BlaqReel at one revision, and a build that read one file
      String at(String rev) => '${app.path}/git/blaq_reel-$rev';
      void config(String rev) =>
          File('${app.path}/.dart_tool/package_config.json')
            ..createSync(recursive: true)
            ..writeAsStringSync(
              jsonEncode({
                'configVersion': 2,
                'packages': [
                  {'name': 'blaq_reel', 'rootUri': at(rev)},
                ],
              }),
            );
      File('${at('a1')}/lib/src/sound/mix.dart')
        ..createSync(recursive: true)
        ..writeAsStringSync('// mix');
      config('a1');
      final b = SoundHostBuild(app.path);
      File(b.kernel)
        ..createSync(recursive: true)
        ..writeAsStringSync('kernel');
      File(
        '${b.folder}/bundle.d',
      ).writeAsStringSync('${b.kernel}: ${at('a1')}/lib/src/sound/mix.dart\n');
      File(
        '${b.folder}/build.json',
      ).writeAsStringSync(jsonEncode({'version': b.flutter?.version}));
      BuildInputs.record(
        depfiles: ['${b.folder}/bundle.d'],
        packages: {'blaq_reel': at('a1')},
      )!.save(b.inputsFile);
      expect(b.staleBecause(), isNull);

      // When an update brings the same file in a new folder, Then current
      File('${at('b2')}/lib/src/sound/mix.dart')
        ..createSync(recursive: true)
        ..writeAsStringSync('// mix');
      config('b2');
      expect(b.staleBecause(), isNull);

      // When the next one changes it, Then stale
      File('${at('c3')}/lib/src/sound/mix.dart')
        ..createSync(recursive: true)
        ..writeAsStringSync('// mix, louder');
      config('c3');
      expect(b.staleBecause(), 'blaq_reel: lib/src/sound/mix.dart changed');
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

    test('Given the page, then it reaches none of the command line\'s '
        'files: a change to them leaves its web build current', () {
      // When
      final files = importsOf('lib/web.dart').files;

      // Then
      final cli = Directory('lib/cli').absolute.path;
      expect(files.where((f) => f.startsWith('$cli/')), isEmpty);
      expect(files.length, greaterThan(50));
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

    test('Given the last sheet, when stills are kept (`--changed`), then '
        'only the stills whose PNG still hashes to what was drawn are '
        'offered, with the words that ran onto a screen', () async {
      // Given: two stills drawn, one PNG changed since.
      final ffmpeg = Platform.environment['BLAQ_REEL_FFMPEG'] ?? 'ffmpeg';
      final out = Directory('${app.path}/keep')..createSync();
      final a = Uint8List(4 * 3 * 2)..fillRange(0, 24, 200);
      final b = Uint8List(4 * 3 * 2)..fillRange(0, 24, 90);
      final fa = '${out.path}/f0001-0.03s.png';
      final fb = '${out.path}/f0002-0.07s.png';
      try {
        await writePng(ffmpeg, a, 3, 2, fa);
        await writePng(ffmpeg, a, 3, 2, fb);
      } on ProcessException {
        markTestSkipped('no FFmpeg here');
        return;
      }
      String sha(Uint8List x) => sha256.convert(x).toString();
      File('${out.path}/stills.json').writeAsStringSync(
        jsonEncode({
          'size': [3, 2],
          'stills': [
            {
              'file': fa,
              'key': 'ka',
              'sha256': sha(a),
              'wordsOverScreen': ['"Save" runs onto budgets'],
            },
            // Drawn as b, but the file now holds a.
            {'file': fb, 'key': 'kb', 'sha256': sha(b)},
            // A still with no key is never kept.
            {'file': fa, 'key': null, 'sha256': sha(a)},
          ],
        }),
      );

      // When
      final kept = await keptStills('${out.path}/stills.json', ffmpeg);

      // Then
      expect(kept.keys, ['ka']);
      expect(kept['ka']!.rgba, a);
      expect(kept['ka']!.words, ['"Save" runs onto budgets']);
      expect((kept['ka']!.width, kept['ka']!.height), (3, 2));
      expect(await keptStills('${out.path}/none.json', ffmpeg), isEmpty);
    });

    test('Given the page\'s word on a sheet, when the hashes are put in, '
        'then a drawn still has the hash of its pixels, a kept one its old '
        'hash, and one with no hash loses its key', () {
      // Given
      final out = Directory('${app.path}/hash')..createSync();
      final old = File('${out.path}/f0001-0.03s.png')..writeAsStringSync('a');
      final page = <String, Object?>{
        'stills': [
          <String, Object?>{
            'file': '${out.path}/f0002-0.07s.png',
            'key': 'k2',
            'kept': false,
          },
          // Kept, at a new name: the PNG is copied there.
          <String, Object?>{
            'file': '${out.path}/f0003-0.10s.png',
            'key': 'k1',
            'kept': true,
          },
          <String, Object?>{
            'file': '${out.path}/f0004-0.13s.png',
            'key': 'k4',
            'kept': false,
          },
        ],
      };

      // When
      hashStills(
        page,
        drawn: {'f0002-0.07s.png': 'drawn-sha'},
        kept: {
          'k1': KeptStill(
            file: old.path,
            sha: 'old-sha',
            rgba: Uint8List(0),
            width: 1,
            height: 1,
          ),
        },
      );

      // Then
      final s = (page['stills']! as List).cast<Map<String, Object?>>();
      expect(s[0]['sha256'], 'drawn-sha');
      expect(s[0]['key'], 'k2');
      expect(s[1]['sha256'], 'old-sha');
      expect(File('${out.path}/f0003-0.10s.png').readAsStringSync(), 'a');
      expect(s[2]['sha256'], isNull);
      expect(s[2]['key'], isNull);
    });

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
