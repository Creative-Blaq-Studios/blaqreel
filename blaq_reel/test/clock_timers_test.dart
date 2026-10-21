import 'dart:async';

import 'package:blaq_reel/clock.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pause() => Future<void>.delayed(Duration.zero);

  test('timers made while capturing wait for clock time, in order', () async {
    final timers = ClockTimers()..capture();
    final fired = <String>[];
    runZoned(() {
      Timer(const Duration(milliseconds: 300), () => fired.add('b'));
      Timer(const Duration(milliseconds: 100), () => fired.add('a'));
      // Made second at the same deadline as 'b': fires after it.
      Timer(const Duration(milliseconds: 300), () => fired.add('c'));
    }, zoneSpecification: timers.zone);

    await timers.fireDue(const Duration(milliseconds: 99), pause);
    expect(fired, isEmpty);
    await timers.fireDue(const Duration(milliseconds: 300), pause);
    expect(fired, ['a', 'b', 'c']);
    expect(timers.waiting, 0);
  });

  test('a periodic timer ticks once per period of clock time', () async {
    final timers = ClockTimers()..capture();
    var ticks = 0;
    late Timer t;
    runZoned(() {
      t = Timer.periodic(const Duration(milliseconds: 500), (_) => ticks++);
    }, zoneSpecification: timers.zone);

    await timers.fireDue(const Duration(milliseconds: 1600), pause);
    expect(ticks, 3);
    expect(t.tick, 3);
    t.cancel();
    await timers.fireDue(const Duration(seconds: 5), pause);
    expect(ticks, 3);
    expect(t.isActive, isFalse);
  });

  test('a timer made while one fires is due from that deadline', () async {
    final timers = ClockTimers()..capture();
    final at = <Duration>[];
    runZoned(() {
      Timer(const Duration(milliseconds: 100), () {
        at.add(timers.now);
        Timer(const Duration(milliseconds: 50), () => at.add(timers.now));
      });
    }, zoneSpecification: timers.zone);

    await timers.fireDue(const Duration(milliseconds: 200), pause);
    expect(at, [
      const Duration(milliseconds: 100),
      const Duration(milliseconds: 150),
    ]);
  });

  test('released, waiting timers become real ones', () async {
    final timers = ClockTimers()..capture();
    final done = Completer<void>();
    runZoned(() {
      Timer(const Duration(milliseconds: 20), done.complete);
    }, zoneSpecification: timers.zone);
    timers.release();
    expect(timers.waiting, 0);
    await done.future.timeout(const Duration(seconds: 2));
  });

  test('not capturing, timers are real', () async {
    final timers = ClockTimers();
    final done = Completer<void>();
    runZoned(() {
      Timer(const Duration(milliseconds: 5), done.complete);
    }, zoneSpecification: timers.zone);
    expect(timers.waiting, 0);
    await done.future.timeout(const Duration(seconds: 2));
  });
}
