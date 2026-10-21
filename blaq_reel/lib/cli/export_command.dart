// `blaq_reel export`: makes what a film's `export` block lists (every
// shape of the film, the scene clips with handles, see-through films, the
// layers apart), each file in a fresh launch of the built Mac app, one
// after another, then checks every file with ffprobe.
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';

import '../src/export/job.dart';
import '../src/export/queue.dart';
import 'repeat.dart';

/// `blaq_reel export <film.reel>`.
class ExportCommand extends Command<int> {
  /// The command and its options.
  ExportCommand() {
    argParser
      ..addOption('app', help: 'The built Mac app (a .app or its executable).')
      ..addOption(
        'mode',
        allowed: ['debug', 'profile', 'release'],
        defaultsTo: 'debug',
        help: 'Which build to find when --app is not given.',
      )
      ..addFlag('list', negatable: false, help: 'List the files; make none.')
      ..addOption(
        'only',
        help: 'Only these jobs, by id (as --list shows them), comma between.',
      )
      ..addOption(
        'out',
        help: 'Where the files go. Default: app_reels/out/export/<film>.',
      )
      ..addOption(
        'lock',
        help:
            'A folder each render makes while it runs and removes after, so '
            'renders on this machine take turns.',
      );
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
    final app = builtAppExecutable(
      r['app'] as String?,
      r['mode'] as String,
      usage,
    );
    final out = r['out'] == null
        ? null
        : Directory(r['out'] as String).absolute.path;
    final lock = r['lock'] as String?;
    // Even the launch that only plans takes its turn.
    if (lock != null) {
      while ((await Process.run('mkdir', [lock])).exitCode != 0) {
        await Future<void>.delayed(const Duration(seconds: 15));
      }
    }
    List<ExportJob> jobs;
    try {
      jobs = await planWithApp(
        app: app,
        root: Directory.current.path,
        script: script.path,
        out: out,
      );
    } finally {
      if (lock != null) Directory(lock).deleteSync();
    }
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
      root: Directory.current.path,
      script: script.path,
      ffmpeg: Platform.environment['BLAQ_REEL_FFMPEG'],
      lock: lock,
    );
    var last = '';
    queue.changes.stream.listen((_) {
      for (final run in queue.runs) {
        if (run.state != JobState.running) continue;
        final line =
            '  ${run.job.id}: ${run.message} ${run.written}/${run.job.frames}';
        if (line != last && (run.written % 60 == 0 || run.written == 0)) {
          stdout.writeln(line);
          last = line;
        }
      }
    });
    final watch = Stopwatch()..start();
    final runs = await queue.run(jobs);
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
