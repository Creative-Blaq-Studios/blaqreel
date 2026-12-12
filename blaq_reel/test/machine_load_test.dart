import 'package:blaq_reel/cli/machine_load.dart';
import 'package:flutter_test/flutter_test.dart';

const _sdk = '/sdk/bin/cache/dart-sdk/bin';

/// `ps` on a Mac whose editor's Dart tools hold seven cores, with this
/// command (300) run by an agent (200) and a child of its own (301).
const _busy =
    '''
    1     0   0.0 10-08:00:18 /sbin/launchd
  425     1  22.1 10-08:00:17 /System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer
15605     1 237.0 06-01:29:02 $_sdk/dartvm --packages=x /flutter/bin/cache/flutter_tools.snapshot daemon
15607     1 151.3 06-01:29:02 $_sdk/dart language-server --protocol=lsp --client-id=VS-Code
16666     1 145.0 06-01:28:57 $_sdk/dart language-server --protocol lsp
15609     1 144.1 06-01:29:02 $_sdk/dart tooling-daemon --machine
16199     1  72.3 06-01:29:01 $_sdk/dart devtools --machine --allow-embedding
  200     1  95.0       02:00 /Users/x/.vscode/extensions/claude/native-binary/claude
  300   200  99.0       00:01 $_sdk/dart run blaq_reel render app_reels/shots/promo.reel
  301   300  80.0       00:01 /usr/bin/nice -n 10 flutter build macos
''';

void main() {
  test('given ps\'s lines, then each is read', () {
    final ps = parseLoad(_busy);
    expect(ps.length, 10);
    expect(ps.firstWhere((p) => p.pid == 15605).cpu, 237);
    expect(ps.firstWhere((p) => p.pid == 301).parent, 300);
  });

  test('given the editor\'s Dart tools, then each is named in plain words '
      'with what frees it; the window server is the system\'s', () {
    expect(
      describeProcess('$_sdk/dart language-server --protocol=lsp')!.name,
      'Dart language server (an editor\'s)',
    );
    expect(
      describeProcess('$_sdk/dartvm /flutter_tools.snapshot daemon')!.name,
      'Flutter daemon (an editor\'s)',
    );
    expect(
      describeProcess(
        '/Users/x/app_reels/editor/build/macos/Build/Products/Profile/'
        'music_toys_app_reels.app/Contents/MacOS/music_toys_app_reels',
      )!.name,
      'another BlaqReel render app (music_toys)',
    );
    expect(
      describeProcess('/Applications/Blaq Camview Server.app/Contents/x')!.name,
      'Blaq Camview Server',
    );
    expect(describeProcess('/System/x/WindowServer'), isNull);
  });

  test('given ps\'s running times, then they are in words', () {
    expect(runningFor('06-01:29:02'), '6 days');
    expect(runningFor('1-00:00:01'), '1 day');
    expect(runningFor('02:35:17'), '2 h');
    expect(runningFor('35:17'), '35 min');
    expect(runningFor('00:20'), '1 min');
  });

  test('given the editor\'s tools holding seven of ten cores, then the Mac '
      'is busy; this command, the agent that ran it and its own build are '
      'not counted, and the report names the tools once each', () {
    final load = machineLoad(parseLoad(_busy), self: 300, cores: 10);
    expect(load.others, closeTo(7.5, 0.01));
    expect(load.busy, isTrue);
    final report = load.report;
    expect(
      report,
      startsWith(
        'This Mac is busy: other programs are using '
        'about 7.5 of its 10 cores',
      ),
    );
    expect(
      report,
      contains(
        'Dart language server (an editor\'s) ×2: 3.0 cores, running 6 days',
      ),
    );
    expect(report, isNot(contains('claude')));
    expect(report, isNot(contains('flutter build')));
    expect(
      'Restart Analysis Server'.allMatches(report).length,
      1,
      reason: 'each fix is said once',
    );
    expect(report, endsWith('--busy go.'));
  });

  test('given many small programs beside the named ones, then the report '
      'adds them up so its lines match its total', () {
    final small = [
      for (var i = 0; i < 40; i++) '  ${600 + i} 1 9.0 01:00 /bin/tiny$i',
    ].join('\n');
    final load = machineLoad(
      parseLoad('  50 1 120.0 01:00 /bin/big\n$small\n'),
      self: 999,
      cores: 10,
    );
    expect(load.others, closeTo(4.8, 0.01));
    expect(load.report, contains('big: 1.2 cores'));
    expect(load.report, contains('everything else together: 3.6 cores'));
  });

  test('given a quiet Mac, then it is not busy', () {
    final load = machineLoad(
      parseLoad(
        '    1 0 0.0 10-00:00:00 /sbin/launchd\n  50 1 40.0 01:00 /bin/thing\n',
      ),
      self: 999,
      cores: 10,
    );
    expect(load.busy, isFalse);
    expect(load.limit, 5);
  });

  test('given macOS\'s memory pressure, then a note is said at warning and '
      'critical, and nothing when it is normal or unknown', () {
    expect(memoryNote(null), isNull);
    expect(memoryNote(1), isNull);
    expect(memoryNote(2), contains('short of memory (macOS says warning)'));
    expect(memoryNote(4), contains('(macOS says critical)'));
  });

  test('given memory running short part-way through a render, then the '
      'note is said once and the summary says how much slower the rest '
      'drew', () {
    var level = 1, done = 0;
    var now = DateTime(2026, 12, 13, 22);
    final said = <String>[];
    final watch = MemoryWatch(
      frames: () => done,
      rate: () => 34,
      say: said.add,
      read: () => level,
      clock: () => now,
    )..start();
    // When: 526 frames in at 27 s the Mac starts swapping.
    now = now.add(const Duration(seconds: 27));
    done = 526;
    level = 2;
    watch.check();
    // And it goes on being short.
    now = now.add(const Duration(seconds: 5));
    level = 4;
    watch.check();
    watch.stop();
    expect(said, hasLength(1));
    expect(said.single, contains('short of memory (macOS says warning)'));
    // The last 398 frames took 77 s: about 5 a second against 34.
    final line = watch.summary(924, 104)!;
    expect(line, contains('ran short of memory 0:27 in (macOS said critical)'));
    expect(line, contains('526 of 924 frames drawn'));
    expect(line, contains('6.6× slower (5.2 frames a second against 34)'));
  });

  test(
    'given memory short before the frames began, then nothing more is '
    'said as it draws and the summary says the speed is a swapping Mac\'s',
    () {
      final said = <String>[];
      final watch = MemoryWatch(frames: () => 0, say: said.add, read: () => 2)
        ..start();
      watch.check();
      watch.stop();
      expect(said, isEmpty);
      expect(watch.summary(924, 104), contains('short of memory all through'));
    },
  );

  test('given memory never short, then there is no summary', () {
    final watch = MemoryWatch(frames: () => 0, say: (_) {}, read: () => 1)
      ..start();
    watch.check();
    watch.stop();
    expect(watch.summary(924, 104), isNull);
  });
}
