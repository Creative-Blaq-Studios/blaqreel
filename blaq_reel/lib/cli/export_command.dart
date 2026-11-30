// `blaq_reel export`: makes what a film's `export` block lists (every
// shape of the film, the scene clips with handles, see-through films, the
// layers apart), each file in a fresh launch of the built Mac app, one
// after another, then checks every file with ffprobe.
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';

import '../src/export/launch.dart';
import '../src/export/queue.dart';
import '../src/ffmpeg_path.dart';
import 'categories.dart';
import 'mac_app.dart';
import 'mac_render.dart';
import 'render_progress.dart';

/// `blaq_reel export <film.reel>`.
class ExportCommand extends Command<int> {
  @override
  String get category => filmCategory;

  /// The command and its options.
  ExportCommand() {
    addBuildOptions(argParser);
    argParser
      ..addFlag('list', negatable: false, help: 'List the files; make none.')
      ..addOption(
        'only',
        help: 'Only these jobs, by id (as --list shows them), comma between.',
      )
      ..addOption(
        'out',
        help:
            "Where the files go. Default: the app's app_reels/out/export/<film>.",
      );
    addWatchOptions(argParser, lockByDefault: false);
  }

  @override
  String get name => 'export';

  @override
  String get description =>
      'Make what the film\'s export block lists, each file in its own '
      'launch of the built Mac app, then check each with ffprobe.';

  @override
  String get invocation =>
      'blaq_reel export <film.reel> [--list] [--only id,id] [--mode debug | --app <app>]';

  @override
  Future<int> run() async {
    final r = argResults!;
    if (r.rest.isEmpty) throw UsageException('Name a film file.', usage);
    final script = File(r.rest.first).absolute;
    if (!script.existsSync()) {
      throw UsageException('No film at ${script.path}.', usage);
    }
    if (await stopsWhenBusy(r)) return 3;
    // The app is the film's (as render and stills find it), and its build
    // is made again first when anything it is made from has changed.
    final root = appRootOf(script.path, Directory.current.path);
    final app = await renderAppOf(
      r,
      usage,
      root: root,
      log: (m) => stdout.writeln('  $m'),
    );
    final out = r['out'] == null
        ? null
        : Directory(r['out'] as String).absolute.path;
    final lock = lockOf(r, byDefault: false);
    final watchdog = watchdogOf(r, usage);
    // Even the launch that only plans takes its turn.
    var jobs = await RenderLock.around(
      lock,
      () => planWithApp(app: app, root: root, script: script.path, out: out),
      waiting: stdout.writeln,
    );
    final only = (r['only'] as String?)
        ?.split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toSet();
    if (only != null) {
      final unknown = only.difference({for (final j in jobs) j.id});
      if (unknown.isNotEmpty) {
        throw UsageException('No job ${unknown.join(', ')}.', usage);
      }
      jobs = [
        for (final j in jobs)
          if (only.contains(j.id)) j,
      ];
    }
    stdout.writeln('${jobs.length} file${jobs.length == 1 ? '' : 's'}:');
    for (final j in jobs) {
      stdout.writeln(
        '  ${j.id.padRight(24)} ${j.frames.toString().padLeft(5)} frames  '
        '${_rel(j.file)}',
      );
    }
    if (r['list'] == true) return 0;

    final queue = ExportQueue(
      app: app,
      root: root,
      script: script.path,
      ffmpeg: reelFfmpeg(root: root),
      lock: lock,
      watchdog: watchdog,
      extraEnvironment: {
        'BLAQ_REEL_FFMPEG': reelFfmpeg(root: root),
        if (r['visible'] as bool) 'BLAQ_REEL_VISIBLE': '1',
      },
    );
    // One line for the whole export: the file being made, the frames of
    // all of them, the speed and the time left.
    final all = jobs.fold(0, (n, j) => n + j.frames);
    final progress = RenderProgress(
      'export',
      file: '${File(jobs.first.file).parent.path}/progress.json',
    );
    queue.changes.stream.listen((_) {
      var done = 0;
      String? now;
      var k = 0;
      for (final (i, run) in queue.runs.indexed) {
        if (run.state == JobState.done) done += run.job.frames;
        if (run.state == JobState.running) {
          done += run.written;
          now = run.job.id;
          k = i + 1;
        }
      }
      if (now != null) progress.detail = 'file $k of ${jobs.length}: $now';
      progress.update(RenderStage.drawing, done, all);
    });
    final watch = Stopwatch()..start();
    final runs = await queue.run(jobs);
    progress.finish(failed: runs.any((r) => r.state != JobState.done));
    stdout.writeln('');
    var failed = 0;
    for (final run in runs) {
      final ok = run.state == JobState.done;
      if (!ok) failed++;
      stdout.writeln(
        '${ok ? 'ok  ' : 'FAIL'} ${run.job.id.padRight(24)} '
        '${(run.took.inMilliseconds / 1000).toStringAsFixed(0).padLeft(4)} s  '
        '${run.message}',
      );
    }
    // The folder every file is in (the film's export folder).
    var dir = out ?? File(jobs.first.file).parent.path;
    while (!jobs.every((j) => j.file.startsWith('$dir/')) &&
        dir.contains('/')) {
      dir = dir.substring(0, dir.lastIndexOf('/'));
    }
    final report = File('$dir/export.json')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert({
          'film': script.path,
          'app': app,
          'seconds': watch.elapsed.inSeconds,
          'jobs': [
            for (final run in runs)
              {
                'job': run.job.toJson(),
                'state': run.state.name,
                'message': run.message,
                'seconds': run.took.inMilliseconds / 1000,
                'probe': ?run.probe?.toJson(),
              },
          ],
        }),
      );
    stdout.writeln(
      '${runs.length - failed} of ${runs.length} made in '
      '${(watch.elapsed.inSeconds / 60).toStringAsFixed(1)} min; '
      '${_rel(report.path)}',
    );
    return failed == 0 ? 0 : 1;
  }

  static String _rel(String p) {
    final here = '${Directory.current.path}/';
    return p.startsWith(here) ? p.substring(here.length) : p;
  }
}
