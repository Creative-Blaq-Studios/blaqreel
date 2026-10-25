import 'dart:io';

import 'package:blaq_reel/cli/build_watch.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('reading ps', () {
    test('given ps\'s CPU times in every form it writes, then each is in '
        'seconds', () {
      expect(cpuSeconds('12.34'), closeTo(12.34, 1e-9));
      expect(cpuSeconds('3:12.50'), closeTo(192.5, 1e-9));
      expect(cpuSeconds('1:03:12'), 3792);
      expect(cpuSeconds('2-01:00:00'), 2 * 86400 + 3600);
      expect(cpuSeconds('soon'), isNull);
    });

    test('given a build with a child and a grandchild, then its tree is '
        'all three and its CPU is theirs together', () {
      final ps = parseProcesses('''
  100     1   0:01.00
  200   100   2:00.00
  300   200   0:30.00
  400     1   9:00.00
  bad lines are skipped
''');
      expect(treeOf(ps, 100), {100, 200, 300});
      expect(treeCpu(ps, 100), closeTo(151, 1e-9));
    });
  });

  group('the watchdog', () {
    test('given a build that does nothing at all, then it is taken as '
        'stuck after the stall, with its last line, and stopping it ends '
        'it', () async {
      final p = await Process.start('sleep', ['30']);
      final watch = BuildWatch(
        p,
        stall: const Duration(milliseconds: 600),
        every: const Duration(milliseconds: 150),
      )..heard('Running font-subset…');
      final last = await watch.hung.timeout(const Duration(seconds: 10));
      expect(last, 'Running font-subset…');
      await watch.stop();
      final code = await p.exitCode.timeout(const Duration(seconds: 10));
      expect(code, isNot(0));
    });
  });
}
