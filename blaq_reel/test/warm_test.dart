import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:blaq_reel/cli/mac_render.dart' show warmOf;
import 'package:blaq_reel/src/export/launch.dart';
import 'package:blaq_reel/src/export/warm.dart';
import 'package:flutter_test/flutter_test.dart';

/// A stand-in for a warm app: a socket that answers one job as [answer]
/// says, with a real process (a `sleep`) as its pid, so killing it kills
/// nothing that matters.
class FakeWarm {
  FakeWarm._(this.server, this.sleeper, this.exe);

  final ServerSocket server;
  final Process sleeper;
  final String exe;
  final asked = <Map<String, Object?>>[];

  static Future<FakeWarm> start(Directory dir) async {
    final exe = File('${dir.path}/App.app/Contents/MacOS/App')
      ..createSync(recursive: true)
      ..writeAsStringSync('#!/bin/sh\nexit 0\n');
    await Process.run('chmod', ['+x', exe.path]);
    return FakeWarm._(
      await ServerSocket.bind(InternetAddress.loopbackIPv4, 0),
      await Process.start('sleep', ['100']),
      exe.path,
    );
  }

  WarmState state({String? build}) => WarmState(
    pid: sleeper.pid,
    port: server.port,
    token: 'tok',
    build: build ?? buildIdentityOf(exe),
    protocol: warmProtocol,
  );

  /// Answers the next job: [lines] (each after [gap]), then the exit
  /// [code], or nothing more when [code] is null (it hangs, or with
  /// [close], goes away).
  void answer(
    List<String> lines, {
    int? code = 0,
    Duration gap = Duration.zero,
    bool close = false,
  }) {
    server.first.then((s) async {
      final line = await s
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .first;
      asked.add(jsonDecode(line) as Map<String, Object?>);
      for (final l in lines) {
        await Future<void>.delayed(gap);
        s.writeln('[2026-10-22T19:00:00.000] blaq_reel shot: $l');
      }
      if (code != null) s.writeln(jsonEncode({'exit': code}));
      await s.flush();
      if (code != null || close) {
        await s.close();
        s.destroy();
      }
    });
  }

  Future<void> stop() async {
    await server.close();
    sleeper.kill(ProcessSignal.sigkill);
  }
}

void main() {
  late Directory dir;
  late String statePath;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('warm_test');
    statePath = '${dir.path}/out/warm/stills-profile.json';
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('the state file goes round whole, and a missing one reads as none', () {
    const s = WarmState(
      pid: 42,
      port: 5000,
      token: 'abc',
      build: 'x',
      protocol: warmProtocol,
    );
    s.write(statePath);
    final back = WarmState.read(statePath)!;
    expect(back.toJson(), s.toJson());
    File(statePath).writeAsStringSync('{"pid": 1');
    expect(WarmState.read(statePath), isNull);
    expect(WarmState.read('${dir.path}/none.json'), isNull);
    expect(WarmState.newToken(), hasLength(32));
    expect(WarmState.newToken(), isNot(WarmState.newToken()));
  });

  test('a rebuilt app is another build', () async {
    final exe = File('${dir.path}/A.app/Contents/MacOS/A')
      ..createSync(recursive: true)
      ..writeAsStringSync('one');
    final kernel = File(
      '${dir.path}/A.app/Contents/Frameworks/App.framework/Resources/flutter_assets/kernel_blob.bin',
    )..createSync(recursive: true);
    final before = buildIdentityOf(exe.path);
    expect(buildIdentityOf(exe.path), before);
    kernel.writeAsStringSync('changed code');
    expect(buildIdentityOf(exe.path), isNot(before));
  });

  test('whether a process runs', () async {
    final p = await Process.start('sleep', ['100']);
    expect(processAlive(p.pid), isTrue);
    p.kill(ProcessSignal.sigkill);
    await p.exitCode;
    expect(processAlive(p.pid), isFalse);
    expect(processAlive(0), isFalse);
  });

  test(
    'a job goes to the warm app up, and its lines and exit come back',
    () async {
      final fake = await FakeWarm.start(dir);
      addTearDown(fake.stop);
      fake.state().write(statePath);
      fake.answer([warmLockTaken, 'stills of promo: 1 moments', warmLockLetGo]);
      final warm = WarmApp(
        app: fake.exe,
        statePath: statePath,
        environment: const {},
      );
      final lines = <String>[];
      final r = await warm.run(
        {'BLAQ_REEL_STILLS': 'at:1s'},
        lock: '${dir.path}/lock',
        onLine: lines.add,
      );
      expect(r, isNotNull);
      expect(r!.ok, isTrue);
      expect(warm.wasWarm, isTrue);
      expect(lines, hasLength(3));
      expect(r.output, contains('stills of promo'));
      expect(fake.asked.single['token'], 'tok');
      expect(fake.asked.single['lock'], '${dir.path}/lock');
      expect(fake.asked.single['env'], {'BLAQ_REEL_STILLS': 'at:1s'});
      expect(fake.asked.single['protocol'], warmProtocol);
      // It stays up.
      expect(processAlive(fake.sleeper.pid), isTrue);
    },
  );

  test('a failed job comes back as its exit code', () async {
    final fake = await FakeWarm.start(dir);
    addTearDown(fake.stop);
    fake.state().write(statePath);
    fake.answer([warmLockTaken, 'failed: no stills to draw'], code: 1);
    final r = await WarmApp(
      app: fake.exe,
      statePath: statePath,
      environment: const {},
    ).run(const {});
    expect(r!.ok, isFalse);
    expect(r.problem, 'the app exited with 1');
  });

  test('waiting for the lock is not a stall; silence after it is', () async {
    final fake = await FakeWarm.start(dir);
    addTearDown(fake.stop);
    fake.state().write(statePath);
    final lock = Directory('${dir.path}/lock')..createSync();
    // Two quiet seconds waiting for the lock, then the lock, then nothing.
    fake.answer(
      ['waiting for the render lock', warmLockTaken],
      code: null,
      gap: const Duration(milliseconds: 1500),
    );
    final logs = <String>[];
    final r = await WarmApp(
      app: fake.exe,
      statePath: statePath,
      environment: const {},
      watchdog: const Watchdog(stall: Duration(seconds: 1)),
      tick: const Duration(milliseconds: 100),
      killGrace: const Duration(milliseconds: 300),
      log: logs.add,
    ).run(const {}, lock: lock.path);
    expect(r!.timeout, LaunchTimeout.stall);
    expect(r.ok, isFalse);
    expect(logs.single, contains('printed nothing'));
    // Killed, its state file gone, and the lock it held let go.
    await fake.sleeper.exitCode.timeout(const Duration(seconds: 5));
    expect(File(statePath).existsSync(), isFalse);
    expect(lock.existsSync(), isFalse);
  });

  test('an app gone mid-job lets its lock go, unless it had already', () async {
    for (final letGo in [false, true]) {
      final fake = await FakeWarm.start(dir);
      fake.state().write(statePath);
      final lock = Directory('${dir.path}/lock')..createSync();
      fake.answer(
        [warmLockTaken, if (letGo) warmLockLetGo],
        code: null,
        close: true,
      );
      final r = await WarmApp(
        app: fake.exe,
        statePath: statePath,
        environment: const {},
        killGrace: const Duration(milliseconds: 300),
      ).run(const {}, lock: lock.path);
      expect(r!.exitCode, -1);
      expect(File(statePath).existsSync(), isFalse);
      // Let go already: the lock may be another render's by now.
      expect(lock.existsSync(), letGo, reason: 'let go: $letGo');
      if (lock.existsSync()) lock.deleteSync();
      await fake.stop();
    }
  });

  test('a warm app of another build is ended, and a new one tried', () async {
    final fake = await FakeWarm.start(dir);
    addTearDown(fake.stop);
    fake.state(build: 'an older build').write(statePath);
    final logs = <String>[];
    // The new "app" exits at once without coming up: launch cold.
    final r = await WarmApp(
      app: fake.exe,
      statePath: statePath,
      environment: const {},
      watchdog: const Watchdog(start: Duration(seconds: 5)),
      killGrace: const Duration(milliseconds: 300),
      log: logs.add,
    ).run(const {});
    expect(r, isNull);
    expect(logs.single, contains('launching cold'));
    await fake.sleeper.exitCode.timeout(const Duration(seconds: 5));
    expect(File(statePath).existsSync(), isFalse);
  });

  test('stop removes the state file, which the app quits on', () {
    expect(WarmApp.stop(statePath), isFalse);
    const WarmState(
      pid: 1,
      port: 1,
      token: 't',
      build: 'b',
      protocol: warmProtocol,
    ).write(statePath);
    expect(WarmApp.stop(statePath), isTrue);
    expect(File(statePath).existsSync(), isFalse);
  });

  test('--warm reads minutes or off', () {
    final p = ArgParser()..addOption('warm', defaultsTo: '10');
    expect(warmOf(p.parse([]), ''), const Duration(minutes: 10));
    expect(
      warmOf(p.parse(['--warm', '2.5']), ''),
      const Duration(seconds: 150),
    );
    expect(warmOf(p.parse(['--warm', '3m']), ''), const Duration(minutes: 3));
    expect(warmOf(p.parse(['--warm', 'off']), ''), isNull);
    expect(() => warmOf(p.parse(['--warm', 'soon']), ''), throwsA(anything));
    // A command without the option launches cold.
    expect(warmOf(ArgParser().parse([]), ''), isNull);
  });
}
