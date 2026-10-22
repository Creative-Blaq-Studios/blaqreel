import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/src/export/launch.dart';
import 'package:flutter_test/flutter_test.dart';

/// A process that does what a test scripts: prints lines, goes quiet,
/// exits, or never does until it is killed.
class FakeProcess implements Process {
  FakeProcess();

  final _out = StreamController<List<int>>();
  final _err = StreamController<List<int>>();
  final _exit = Completer<int>();
  final signals = <ProcessSignal>[];

  /// Whether it ignores a polite kill (a wedged app).
  bool deaf = false;

  void say(String line) => _out.add(utf8.encode('$line\n'));

  void end(int code) {
    if (_exit.isCompleted) return;
    unawaited(_out.close());
    unawaited(_err.close());
    _exit.complete(code);
  }

  @override
  Stream<List<int>> get stdout => _out.stream;

  @override
  Stream<List<int>> get stderr => _err.stream;

  @override
  IOSink get stdin => IOSink(StreamController<List<int>>().sink);

  @override
  Future<int> get exitCode => _exit.future;

  @override
  int get pid => 4242;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    signals.add(signal);
    if (deaf && signal != ProcessSignal.sigkill) return true;
    end(-signal.signalNumber);
    return true;
  }
}

/// A starter handing out [processes] in turn, each scripted by [script].
ProcessStarter starterOf(
  List<FakeProcess> processes,
  void Function(int attempt, FakeProcess p) script,
) {
  var n = 0;
  return (exe, args, {environment}) async {
    final p = processes[n];
    script(++n, p);
    return p;
  };
}

AppLaunch launchOf(ProcessStarter starter, Watchdog w) => AppLaunch(
  app: '/fake/app',
  environment: const {},
  watchdog: w,
  starter: starter,
  tick: const Duration(milliseconds: 10),
  killGrace: const Duration(milliseconds: 50),
);

const _ms = Duration(milliseconds: 1);

void main() {
  group('AppLaunch watchdog', () {
    test('a launch that draws and exits is left alone', () async {
      // Given an app that prints its first line soon and exits 0
      final p = FakeProcess();
      final launch = launchOf(
        starterOf([p], (_, p) {
          Timer(_ms * 20, () => p.say('[t] blaq_reel shot: first frame drawn'));
          Timer(_ms * 60, () => p.end(0));
        }),
        Watchdog(start: _ms * 300, stall: _ms * 300),
      );

      // When it runs
      final r = await launch.run();

      // Then it ran once, to the end, and nothing was killed
      expect(r.ok, isTrue);
      expect(r.attempts, 1);
      expect(r.timeout, isNull);
      expect(p.signals, isEmpty);
      expect(r.output, contains('first frame drawn'));
    });

    test('no first frame: killed, launched once more, then fine', () async {
      // Given an app that hangs at start the first time only
      final first = FakeProcess(), second = FakeProcess();
      final launch = launchOf(
        starterOf([first, second], (n, p) {
          if (n == 2) {
            Timer(_ms * 10, () => p.say('blaq_reel shot: started'));
            Timer(_ms * 40, () => p.end(0));
          }
        }),
        Watchdog(start: _ms * 100, stall: _ms * 300),
      );

      // When it runs
      final r = await launch.run();

      // Then the first launch was killed for its start, the second ran
      expect(first.signals, [ProcessSignal.sigterm]);
      expect(r.ok, isTrue);
      expect(r.attempts, 2);
    });

    test('a start missed twice fails, with the reason', () async {
      // Given an app that never prints anything
      final a = FakeProcess(), b = FakeProcess();
      final launch = launchOf(
        starterOf([a, b], (_, _) {}),
        Watchdog(start: _ms * 60, stall: _ms * 300),
      );

      // When it runs
      final r = await launch.run();

      // Then both launches were killed and it says why
      expect(r.ok, isFalse);
      expect(r.timeout, LaunchTimeout.start);
      expect(r.attempts, 2);
      expect(a.signals, isNotEmpty);
      expect(b.signals, isNotEmpty);
      expect(r.problem, contains('no first frame'));
    });

    test('progress that stops is a stall: killed, not retried', () async {
      // Given an app that starts, prints twice, then goes quiet
      final p = FakeProcess(), spare = FakeProcess();
      final launch = launchOf(
        starterOf([p, spare], (_, p) {
          Timer(_ms * 10, () => p.say('blaq_reel shot: first frame drawn'));
          Timer(_ms * 30, () => p.say('blaq_reel shot: frame 1 of 900'));
        }),
        Watchdog(start: _ms * 200, stall: _ms * 120),
      );

      // When it runs
      final r = await launch.run();

      // Then it was killed for the stall, once
      expect(r.timeout, LaunchTimeout.stall);
      expect(r.attempts, 1);
      expect(r.problem, contains('no progress'));
      expect(spare.signals, isEmpty);
    });

    test('lines keep a slow launch alive', () async {
      // Given an app that prints every 50 ms for 400 ms, then exits
      final p = FakeProcess();
      final launch = launchOf(
        starterOf([p], (_, p) {
          for (var k = 1; k <= 8; k++) {
            Timer(_ms * (50 * k), () => p.say('blaq_reel shot: frame $k of 8'));
          }
          Timer(_ms * 450, () => p.end(0));
        }),
        Watchdog(start: _ms * 100, stall: _ms * 120),
      );

      // When it runs
      final r = await launch.run();

      // Then the watchdog never fired, though the run outlasted both limits
      expect(r.ok, isTrue);
      expect(r.timeout, isNull);
    });

    test('a wedged app that ignores a kill is killed hard', () async {
      // Given an app that never starts and shrugs off SIGTERM
      final p = FakeProcess()..deaf = true;
      final launch = launchOf(
        starterOf([p], (_, _) {}),
        Watchdog(start: _ms * 40, stall: null, startRetries: 0),
      );

      // When it runs
      final r = await launch.run();

      // Then it got a SIGTERM, then a SIGKILL
      expect(p.signals, [ProcessSignal.sigterm, ProcessSignal.sigkill]);
      expect(r.timeout, LaunchTimeout.start);
    });

    test('a launch that only plans must be done within its start', () async {
      // Given a plan launch (no lines) that takes too long
      final a = FakeProcess(), b = FakeProcess();
      final launch = launchOf(
        starterOf([a, b], (n, p) {
          if (n == 2) Timer(_ms * 20, () => p.end(0));
        }),
        Watchdog(start: _ms * 80, stall: null, framesExpected: false),
      );

      // When it runs
      final r = await launch.run();

      // Then the slow one was killed and the second, quick one stood
      expect(a.signals, isNotEmpty);
      expect(r.ok, isTrue);
      expect(r.attempts, 2);
    });

    test('stop ends the launch and any retry', () async {
      // Given a hanging app, stopped from outside
      final p = FakeProcess(), spare = FakeProcess();
      final launch = launchOf(
        starterOf([p, spare], (_, _) {}),
        Watchdog(start: Duration(seconds: 30)),
      );
      final running = launch.run();
      await Future<void>.delayed(_ms * 30);

      // When it is stopped
      launch.stop();
      final r = await running;

      // Then it ended, stopped, with no second launch
      expect(r.stopped, isTrue);
      expect(r.ok, isFalse);
      expect(r.attempts, 1);
      expect(spare.signals, isEmpty);
    });

    test('timeouts read as seconds, or off', () {
      expect(Watchdog.parseSeconds('90', null), const Duration(seconds: 90));
      expect(Watchdog.parseSeconds('2.5s', null), _ms * 2500);
      expect(Watchdog.parseSeconds('off', _ms), isNull);
      expect(Watchdog.parseSeconds(null, _ms), _ms);
      expect(() => Watchdog.parseSeconds('soon', null), throwsFormatException);
    });
  });

  group('RenderLock', () {
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('lock_test'));
    tearDown(() => tmp.deleteSync(recursive: true));

    test('waits while another holds it, and lets go after', () async {
      // Given a lock someone else holds
      final path = '${tmp.path}/render-lock';
      Directory(path).createSync();
      final lock = RenderLock(path, poll: _ms * 20);
      final told = <String>[];

      // When this render asks for it, and the other lets go a little later
      final taking = lock.take(waiting: told.add);
      await Future<void>.delayed(_ms * 80);
      expect(lock.held, isFalse);
      Directory(path).deleteSync();
      await taking;

      // Then it waited (and said so), then took it; release removes it
      expect(told.single, contains('waiting for the render lock'));
      expect(lock.held, isTrue);
      expect(Directory(path).existsSync(), isTrue);
      lock.release();
      expect(Directory(path).existsSync(), isFalse);
    });

    test('around lets the lock go when the body throws', () async {
      final path = '${tmp.path}/lock';
      await expectLater(
        RenderLock.around(path, () async {
          expect(Directory(path).existsSync(), isTrue);
          throw StateError('render failed');
        }),
        throwsStateError,
      );
      expect(Directory(path).existsSync(), isFalse);
    });

    test('the machine default: the variable, the named folder, the home', () {
      final home = '${tmp.path}/home';
      expect(
        RenderLock.machineDefault({'BLAQ_REEL_RENDER_LOCK': '/x/lock'}),
        '/x/lock',
      );
      expect(
        RenderLock.machineDefault({'BLAQREEL_HOME': home}),
        '$home/rendering',
      );
      Directory(home).createSync();
      File('$home/render-lock').writeAsStringSync('/shared/.render-lock\n');
      expect(
        RenderLock.machineDefault({'BLAQREEL_HOME': home}),
        '/shared/.render-lock',
      );
      expect(RenderLock.fromOption('none', {'BLAQREEL_HOME': home}), isNull);
      expect(RenderLock.fromOption('/mine', {}), '/mine');
    });
  });
}
