// `blaq_reel build`: makes the app's build in its lane (the headless
// bundle, or the Mac app) when it is missing or stale, and nothing else,
// so it can start in the background straight after `init`, while the
// host, the kit and the film are written. The build after the host and
// kit is then an incremental one.
import 'dart:io';

import 'package:args/command_runner.dart';

import 'categories.dart';
import 'machine_load.dart' show memoryNote, memoryPressure;
import 'mac_app.dart';
import 'mac_render.dart';

/// `blaq_reel build`.
class BuildCommand extends Command<int> {
  @override
  String get category => filmCategory;

  /// The command and its options.
  BuildCommand() {
    addBuildOptions(argParser);
  }

  @override
  String get name => 'build';

  @override
  String get description =>
      'Make the build a film renders in (when it is missing or stale) and '
      'nothing else: start it in the background straight after init.';

  @override
  String get invocation => 'blaq_reel build [--lane app [--mode debug]]';

  @override
  Future<int> run() async {
    final r = argResults!;
    final here = Directory.current.path;
    final root = appRootOf('$here/app_reels/x', '');
    if (root.isEmpty) {
      throw UsageException(
        'No app here with app_reels/: run it from the app\'s folder, after '
        '`dart run blaq_reel init`.',
        usage,
      );
    }
    if (memoryNote(memoryPressure()) case final note?) stderr.writeln(note);
    final watch = Stopwatch()..start();
    // With `auto`, the build a film's draft takes here.
    final lane = laneOf(r, usage, root: root, film: true, draft: true);
    final app = await renderAppOf(
      r,
      usage,
      root: root,
      browser: true,
      lane: lane,
      log: (m) => stdout.writeln('  $m'),
    );
    final secs = (watch.elapsedMilliseconds / 1000).toStringAsFixed(1);
    final what = r['app'] != null
        ? 'build'
        : switch (lane) {
            headlessLane => 'headless build',
            browserLane => 'web build',
            _ => 'Mac build',
          };
    stdout.writeln('The $what is ready ($secs s): $app');
    return 0;
  }
}
