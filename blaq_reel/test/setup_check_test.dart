import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/cli/doctor.dart';
import 'package:blaq_reel/cli/lane_choice.dart';
import 'package:blaq_reel/cli/setup_check.dart';
import 'package:flutter_test/flutter_test.dart';

DoctorCheck ok(String id, [String name = '']) =>
    DoctorCheck('machine', id, name.isEmpty ? id : name, ok: true);
DoctorCheck gone(String id, [String name = '']) =>
    DoctorCheck('machine', id, name.isEmpty ? id : name, ok: false);

/// What a Mac with everything has.
List<DoctorCheck> macAll({bool clt = true, bool ffmpeg = true}) => [
  ok('macos'),
  ok('gpu', 'GPU with Metal: Apple M4 (Metal 4)'),
  clt ? ok('command-line-tools') : gone('command-line-tools'),
  ok('flutter'),
  ok('headless-runner'),
  ffmpeg ? ok('ffmpeg') : gone('ffmpeg'),
];

void main() {
  group('how a film draws', () {
    test('Given a Mac with a Metal GPU and no render yet, then the GPU at '
        'the measured estimate', () {
      // Given
      const facts = SetupFacts(os: 'macos', cores: 10);

      // When
      final d = drawingFor(facts, macAll());

      // Then
      expect(d.on, DrawsOn.gpu);
      expect(d.says, contains('Apple M4 (Metal 4)'));
      expect(d.fullMs, frameTimes.gpuFullMs);
      expect(d.film30s, closeTo(22.5, 0.01));
      expect(d.measured, isNull);
    });

    test('Given a Mac with no Metal GPU, then films draw nowhere', () {
      // Given
      final checks = [gone('gpu', 'a GPU with Metal')];

      // When
      final d = drawingFor(const SetupFacts(os: 'macos'), checks);

      // Then
      expect(d.on, DrawsOn.none);
      expect(d.fullMs, isNull);
    });

    test('Given Linux with 4 cores, then the CPU, slower than the 10-core '
        'measure in proportion, and it says why not the GPU', () {
      // Given
      const facts = SetupFacts(os: 'linux', cores: 4);

      // When
      final d = drawingFor(facts, const []);

      // Then
      expect(d.on, DrawsOn.cpu);
      expect(d.fullMs, closeTo(frameTimes.cpuFullMs * 10 / 4, 0.01));
      expect(d.says, contains('SwiftShader'));
    });

    test('Given Windows, then not yet, and it says it will be the CPU', () {
      // When
      final d = drawingFor(const SetupFacts(os: 'windows'), const []);

      // Then
      expect(d.on, DrawsOn.none);
      expect(d.says, contains('Windows'));
      expect(d.says, contains('CPU'));
    });

    test('Given a draft rendered here, then its time is the draft figure and '
        'the full one follows in the measured proportion', () {
      // Given
      final facts = SetupFacts(
        os: 'macos',
        lastRender: LastRender(
          film: 'launch',
          msPerFrame: 100,
          width: 540,
          height: 960,
          when: DateTime(2026, 12),
        ),
      );

      // When
      final d = drawingFor(facts, macAll());

      // Then
      expect(d.draftMs, 100);
      expect(
        d.fullMs,
        closeTo(100 * frameTimes.gpuFullMs / frameTimes.gpuDraftMs, 0.01),
      );
      expect(d.toJson()['basis'], 'measured: launch, 540x960');
    });

    test('Given a Mac whose reel.yaml names the browser lane, then setup '
        'reports the browser, as render takes it, and what auto would '
        'take', () {
      // Given
      const facts = SetupFacts(
        os: 'macos',
        namedLane: (word: 'browser', where: 'app_reels/reel.yaml'),
      );

      // When
      final d = drawingFor(facts, macAll());

      // Then
      expect(d.lane!.lane, 'browser');
      expect(d.lane!.why, 'app_reels/reel.yaml names it (lane: browser).');
      expect(d.lane!.instead.single, contains('would take headless'));
      expect(
        (d.toJson()['lane'] as Map)['lane'],
        'browser',
        reason: 'what `setup --json` says',
      );
    });

    test('Given lane: auto, or no lane named, then the lane auto picks, '
        'with nothing instead', () {
      // Given
      const auto = SetupFacts(
        os: 'macos',
        namedLane: (word: 'auto', where: 'app_reels/reel.yaml'),
      );

      // When
      final named = drawingFor(auto, macAll()).lane!;
      final none = drawingFor(const SetupFacts(os: 'macos'), macAll()).lane!;

      // Then
      expect(named.lane, 'headless');
      expect(none.lane, 'headless');
      expect(named.instead, isEmpty);
    });

    test('Given reel.yaml naming a lane, then namedLaneOf reads it, and '
        'BLAQ_REEL_LANE comes first', () {
      // Given
      final app = Directory.systemTemp.createTempSync('named_lane');
      addTearDown(() => app.deleteSync(recursive: true));
      File('${app.path}/app_reels/reel.yaml')
        ..createSync(recursive: true)
        ..writeAsStringSync('ink: "#111111"\nlane: browser\n');

      // When
      final yaml = namedLaneOf(app.path, environment: const {});
      final env = namedLaneOf(
        app.path,
        environment: const {'BLAQ_REEL_LANE': 'headless'},
      );
      final bare = namedLaneOf(
        Directory.systemTemp.path,
        environment: const {},
      );

      // Then
      expect(yaml, (word: 'browser', where: 'app_reels/reel.yaml'));
      expect(env, (word: 'headless', where: 'BLAQ_REEL_LANE'));
      expect(bare, isNull);
    });
  });

  group('what is missing', () {
    test('Given a Mac with nothing missing, then an empty list and a report '
        'that says so', () {
      // Given
      const facts = SetupFacts(os: 'macos', brew: true, cores: 10);

      // When
      final plan = setupPlan(facts, macAll());

      // Then
      expect(plan.missing, isEmpty);
      expect(
        setupReport(plan),
        contains('Nothing to install: everything a film needs is here.'),
      );
    });

    test('Given a Mac with Homebrew missing the command line tools and '
        'FFmpeg, then the tools first, each with its sizes and step', () {
      // Given
      const facts = SetupFacts(os: 'macos', brew: true);

      // When
      final plan = setupPlan(facts, macAll(clt: false, ffmpeg: false));

      // Then
      expect(
        [for (final i in plan.missing) i.id],
        ['command-line-tools', 'ffmpeg'],
      );
      expect(plan.missing[0].install!.window, isTrue);
      expect(plan.missing[1].install!.line, 'brew install ffmpeg');
      expect(
        plan.downloadMb,
        setupSizes.commandLineTools.download + setupSizes.ffmpegBrew.download,
      );
      expect(plan.upTo, isTrue);
      expect(plan.installable(terminal: false), hasLength(2));
    });

    test('Given a Mac without Homebrew missing FFmpeg, then the person '
        'installs it: no step, a plain instruction', () {
      // When
      final plan = setupPlan(
        const SetupFacts(os: 'macos'),
        macAll(ffmpeg: false),
      );

      // Then
      expect(plan.missing.single.install, isNull);
      expect(plan.missing.single.manual, contains('brew.sh'));
      expect(plan.installable(terminal: true), isEmpty);
    });

    test('Given an FFmpeg without libx264 on a Mac with Homebrew, then it is '
        'reinstalled', () {
      // Given
      final checks = [...macAll(), gone('libx264')];

      // When
      final plan = setupPlan(const SetupFacts(os: 'macos', brew: true), checks);

      // Then
      expect(plan.missing.single.install!.line, 'brew reinstall ffmpeg');
    });

    test('Given Linux with apt, not root, missing FFmpeg and fonts, then '
        'sudo steps that run only from a terminal', () {
      // Given
      const facts = SetupFacts(os: 'linux', apt: true);
      final checks = [ok('flutter'), gone('ffmpeg'), gone('fonts')];

      // When
      final plan = setupPlan(facts, checks);

      // Then
      expect(plan.missing[0].install!.line, 'sudo apt-get install -y ffmpeg');
      expect(plan.missing[0].install!.password, isTrue);
      expect(plan.installable(terminal: false), isEmpty);
      expect(plan.installable(terminal: true), hasLength(2));
    });

    test('Given Linux as root (a container), then apt with no sudo, which '
        'an agent can run', () {
      // When
      final plan = setupPlan(
        const SetupFacts(os: 'linux', apt: true, root: true),
        [gone('ffmpeg')],
      );

      // Then
      expect(plan.missing.single.install!.line, 'apt-get install -y ffmpeg');
      expect(plan.installable(terminal: false), hasLength(1));
    });

    test('Given Windows with winget missing FFmpeg, then the Essentials '
        'build, with its measured sizes', () {
      // When
      final plan = setupPlan(const SetupFacts(os: 'windows', winget: true), [
        gone('ffmpeg'),
      ]);

      // Then
      final i = plan.missing.single;
      expect(i.install!.line, contains('Gyan.FFmpeg.Essentials'));
      expect(i.downloadMb, setupSizes.ffmpegWinget.download);
      expect(i.upTo, isFalse);
    });

    test('Given no Flutter, then the person installs it, with its sizes; '
        'given an old one, flutter upgrade', () {
      // When
      final absent = missingItems(const SetupFacts(os: 'macos'), [
        gone('flutter', 'flutter not on PATH (or set FLUTTER)'),
      ]);
      final old = missingItems(const SetupFacts(os: 'macos'), [
        gone('flutter', 'Flutter 3.41.0 (flutter_scene needs 3.47.0)'),
      ]);

      // Then
      expect(absent.single.install, isNull);
      expect(absent.single.downloadMb, setupSizes.flutter.download);
      expect(old.single.install!.line, 'flutter upgrade');
      expect(old.single.downloadMb, isNull);
    });

    test('Given a brief that wants a voice-over and no Kokoro, then the '
        'voice is listed last', () {
      // When
      final items = missingItems(
        const SetupFacts(os: 'macos', brew: true),
        macAll(ffmpeg: false),
        voice: true,
      );

      // Then
      expect(items.last.id, 'voice');
      expect(items.last.install!.line, 'dart run blaq_reel voice setup');
    });
  });

  group('the wait and the report', () {
    test('Given a measured speed, then one figure; given none, a range '
        'from 100 to 10 Mbit/s', () {
      // Given
      final checks = macAll(clt: false, ffmpeg: false); // 899 MB

      // When
      final measured = setupPlan(
        const SetupFacts(os: 'macos', brew: true, mbps: 50),
        checks,
      );
      final guessed = setupPlan(
        const SetupFacts(os: 'macos', brew: true),
        checks,
      );

      // Then
      expect(measured.minutes, (low: 3, high: 3));
      expect(guessed.minutes, (low: 2, high: 12));
      expect(
        setupReport(measured).join('\n'),
        contains('at 50 Mbit/s (measured just now)'),
      );
    });

    test('Given less free space than the installs take, then the report '
        'says to clear some first', () {
      // When
      final plan = setupPlan(
        const SetupFacts(os: 'macos', brew: true, freeMb: 500),
        macAll(clt: false),
      );

      // Then
      expect(plan.shortOfDisk, isTrue);
      expect(setupReport(plan).join('\n'), contains('clear some space'));
    });

    test('Given the film package not set up, then the report points at init '
        'and the JSON counts it', () {
      // Given
      final checks = [
        ...macAll(),
        const DoctorCheck('editor', 'launcher', 'launcher', ok: false),
      ];

      // When
      final plan = setupPlan(const SetupFacts(os: 'macos'), checks);

      // Then
      expect(plan.appSteps, 1);
      expect(setupReport(plan).join('\n'), contains('dart run blaq_reel init'));
      expect(plan.toJson()['appSteps'], 1);
    });
  });

  test('Given a render report in the app, when the last render is found, '
      'then its frame time and size', () {
    // Given
    final dir = Directory.systemTemp.createTempSync('setup_check');
    addTearDown(() => dir.deleteSync(recursive: true));
    final film = Directory('${dir.path}/render/launch')
      ..createSync(recursive: true);
    File('${film.path}/launch.report.json').writeAsStringSync(
      jsonEncode({
        'shot': 'launch',
        'frames': 996,
        'size': [1080, 1920],
        'timings': {
          'ms': {'frames': 24900.0},
        },
      }),
    );

    // When
    final last = LastRender.find(dir.path);

    // Then
    expect(last!.film, 'launch');
    expect(last.msPerFrame, closeTo(25, 0.01));
    expect(last.draft, isFalse);
  });
}
