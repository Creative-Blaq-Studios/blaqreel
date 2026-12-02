import 'dart:io';

import 'package:args/args.dart';
import 'package:blaq_reel/cli/lane_choice.dart';
import 'package:blaq_reel/cli/mac_render.dart';
import 'package:blaq_reel/cli/web_scan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const gpu = 'ANGLE (NVIDIA, NVIDIA GeForce RTX 3060 Direct3D11)';
  const cpu = 'ANGLE (Google, Vulkan 1.3.0 (SwiftShader Device), SwiftShader)';
  const ready = WebScan(blockers: [], platformReads: [], files: 10, ms: 1);
  const blocked = WebScan(
    blockers: [
      WebBlocker(
        library: 'dart:ffi',
        file: 'lib/db.dart',
        line: 3,
        imports: 'package:native_db/native_db.dart',
        chain: ['app_reels/host.dart', 'lib/db.dart', 'dart:ffi'],
      ),
    ],
    platformReads: [],
    files: 10,
    ms: 1,
  );

  LaneFacts linux({
    bool chrome = true,
    String? chromeGpu = gpu,
    WebScan? web = ready,
  }) => LaneFacts(os: 'linux', chrome: chrome, chromeGpu: chromeGpu, web: web);

  group('chooseLane', () {
    test('Given a Mac, then Flutter\'s runner, whatever else is there: it is '
        'on the GPU', () {
      // When
      final c = chooseLane(
        const LaneFacts(os: 'macos', chrome: true, chromeGpu: gpu, web: ready),
        film: true,
      );

      // Then
      expect(c.lane, 'headless');
      expect(c.instead, isEmpty);
    });

    test('Given Linux where Chrome draws on a GPU and the app compiles for '
        'the web, then the browser', () {
      // When
      final c = chooseLane(linux(), film: true);

      // Then
      expect(c.lane, 'browser');
      expect(c.why, contains(gpu));
      expect(c.instead, isEmpty);
    });

    test('Given no Chrome, a Chrome on the CPU, or an app that does not '
        'compile for the web, then the runner, with the reason and what '
        'would change it', () {
      // When
      final none = chooseLane(
        linux(chrome: false, chromeGpu: null),
        film: true,
      );
      final soft = chooseLane(linux(chromeGpu: cpu), film: true);
      final app = chooseLane(linux(web: blocked), film: true);
      final unread = chooseLane(linux(web: null), film: true);

      // Then
      for (final c in [none, soft, app, unread]) {
        expect(c.lane, 'headless');
        expect(c.why, contains('on the CPU here'));
        expect(c.instead, hasLength(1));
      }
      expect(none.instead.single, contains('install Google Chrome'));
      expect(soft.instead.single, contains('Chrome draws on the CPU here'));
      expect(soft.instead.single, contains('SwiftShader'));
      expect(app.instead.single, contains('lib/db.dart:3 imports'));
      expect(app.instead.single, contains('web-check'));
      expect(unread.instead.single, contains('not known yet'));
    });

    test('Given a command a browser cannot draw (stills, export, repeat), '
        'then the runner', () {
      expect(chooseLane(linux(), film: false).lane, 'headless');
    });

    test('Given a film that asks for motion blur, then its final is drawn '
        'in the runner and its draft in the browser', () {
      // When
      final finalFilm = chooseLane(linux(), film: true, motionBlur: true);
      final draft = chooseLane(
        linux(),
        film: true,
        draft: true,
        motionBlur: true,
      );

      // Then
      expect(finalFilm.lane, 'headless');
      expect(finalFilm.why, contains('motion blur'));
      expect(finalFilm.instead.single, contains('--draft'));
      expect(draft.lane, 'browser');
      expect(draft.instead, isEmpty);
    });

    test('Given Windows, where a browser is the one lane, then the browser '
        'even on the CPU or with motion blur asked for, and not when the '
        'app does not compile or Chrome is missing', () {
      LaneFacts windows({
        bool chrome = true,
        String? chromeGpu = gpu,
        WebScan? web = ready,
      }) => LaneFacts(
        os: 'windows',
        chrome: chrome,
        chromeGpu: chromeGpu,
        web: web,
      );

      // When
      final fast = chooseLane(windows(), film: true);
      final soft = chooseLane(windows(chromeGpu: cpu), film: true);
      final blur = chooseLane(windows(), film: true, motionBlur: true);
      final app = chooseLane(windows(web: blocked), film: true);
      final none = chooseLane(
        windows(chrome: false, chromeGpu: null),
        film: true,
      );

      // Then
      expect(fast.lane, 'browser');
      expect(soft.lane, 'browser');
      expect(soft.why, contains('on the CPU here'));
      expect(blur.lane, 'browser');
      expect(blur.instead.single, contains('drawn without'));
      expect(app.lane, 'headless');
      expect(app.why, contains('cannot be here yet'));
      expect(none.instead.single, contains('install Google Chrome'));
    });
  });

  group('the probe', () {
    test('Given the page Chrome printed, then what it draws with is read '
        'from it', () {
      expect(
        gpuOfProbe(
          '<html><body data-gpu="ANGLE (Apple, ANGLE Metal Renderer: '
          'Apple M4, Unspecified Version)"><script></script></body></html>',
        ),
        'ANGLE (Apple, ANGLE Metal Renderer: Apple M4, Unspecified Version)',
      );
      expect(gpuOfProbe('<body data-gpu="a &amp; b"></body>'), 'a & b');
      expect(gpuOfProbe('<html><body></body></html>'), isNull);
    });
  });

  group('the script', () {
    test('Given a script, then whether it asks for motion blur is read from '
        'its lines', () {
      expect(asksForMotionBlur('export\n  motion blur shutter 180\n'), true);
      expect(asksForMotionBlur('scene one\n  blur 4\n'), false);
      expect(asksForMotionBlur('  title "no motion blur here"\n'), false);
    });
  });

  group('the note', () {
    test('Given a machine, then the note says a browser is the fast lane, '
        'or what stands in its way; nothing on a Mac', () {
      expect(browserLaneNote(const LaneFacts(os: 'macos')), isNull);
      expect(browserLaneNote(linux()), contains('is the fast lane here'));
      expect(browserLaneNote(linux()), contains('--lane auto'));
      expect(
        browserLaneNote(linux(chromeGpu: cpu)),
        contains('but not here yet. Chrome draws on the CPU here'),
      );
      expect(
        browserLaneNote(
          const LaneFacts(
            os: 'windows',
            chrome: true,
            chromeGpu: gpu,
            web: ready,
          ),
        ),
        endsWith('Not yet tried on Windows.'),
      );
    });
  });

  group('the lane word', () {
    late Directory app;
    setUp(() => app = Directory.systemTemp.createTempSync('lane_word'));
    tearDown(() => app.deleteSync(recursive: true));

    String word(List<String> args, {Map<String, String> env = const {}}) {
      final p = ArgParser();
      addBuildOptions(p);
      return laneWordOf(
        p.parse(args),
        'usage',
        root: app.path,
        environment: env,
      );
    }

    test('Given --lane auto, BLAQ_REEL_LANE or reel.yaml naming it, then '
        'the word is auto; a named lane is itself', () {
      // Given
      File('${app.path}/app_reels/reel.yaml')
        ..createSync(recursive: true)
        ..writeAsStringSync('lane: auto\n');

      // When / Then
      expect(word(['--lane', 'auto']), autoLane);
      expect(word([], env: {'BLAQ_REEL_LANE': 'auto'}), autoLane);
      expect(word([]), autoLane);
      expect(word(['--lane', 'headless']), headlessLane);
    });

    test('Given a named lane, then nothing is chosen for it', () {
      // Given
      final p = ArgParser();
      addBuildOptions(p);

      // When
      final choice = autoChoiceOf(
        p.parse(['--lane', 'headless']),
        'usage',
        root: app.path,
        film: true,
      );

      // Then
      expect(choice, isNull);
    });
  });
}
