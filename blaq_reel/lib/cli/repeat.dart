// `blaq_reel repeat`: renders a scene several times, each in a fresh launch
// of the built Mac app (as the editor's Render button does), and fails if
// any frame differs by a single byte between launches. The guard step 1
// asked for: a difference means something outside the frame clock reached
// a frame (docs/step3/determinism.md has the case that made it necessary).
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';

import '../src/export/job.dart';
import '../src/export/launch.dart';
import '../src/export/queue.dart';
import 'mac_render.dart';

/// How a set of renders of one scene compare, frame by frame.
class RepeatResult {
  /// The runs, grouped by their frames' SHA-256: runs in one group match
  /// on every frame. In the order each group was first seen.
  final List<List<String>> groups;

  /// For each group after the first, the first frame where it differs from
  /// the first group, and how many frames differ.
  final List<({int first, int count})> differences;

  /// Groups runs by their frames.
  const RepeatResult(this.groups, this.differences);

  /// Whether every run matched every other on every frame.
  bool get same => groups.length <= 1;

  /// Compares [runs]: each run's name and the SHA-256 of each of its
  /// frames, in order. Runs of different lengths never match.
  factory RepeatResult.of(Map<String, List<String>> runs) {
    final byFrames = <String, List<String>>{};
    final firstOf = <String, List<String>>{};
    for (final MapEntry(key: name, value: frames) in runs.entries) {
      final key = frames.join(',');
      (byFrames[key] ??= []).add(name);
      firstOf[key] ??= frames;
    }
    final keys = byFrames.keys.toList();
    final base = keys.isEmpty ? const <String>[] : firstOf[keys.first]!;
    final differences = <({int first, int count})>[];
    for (final key in keys.skip(1)) {
      final other = firstOf[key]!;
      final n = base.length > other.length ? base.length : other.length;
      var first = -1, count = 0;
      for (var i = 0; i < n; i++) {
        final a = i < base.length ? base[i] : null;
        final b = i < other.length ? other[i] : null;
        if (a == b) continue;
        if (first < 0) first = i;
        count++;
      }
      differences.add((first: first, count: count));
    }
    return RepeatResult([for (final k in keys) byFrames[k]!], differences);
  }

  /// The comparison in words, a line each.
  List<String> describe(int frames) => [
    if (same)
      'All ${groups.isEmpty ? 0 : groups.first.length} renders match on '
          'every one of $frames frames, byte for byte.'
    else ...[
      '${groups.length} different results:',
      for (var i = 0; i < groups.length; i++)
        '  ${String.fromCharCode(65 + i)}: ${groups[i].join(', ')}'
            '${i == 0 ? '' : ' (from frame ${differences[i - 1].first}, '
                      '${differences[i - 1].count} of $frames frames differ '
                      'from A)'}',
    ],
  ];
}

/// `blaq_reel repeat <scene>`.
class RepeatCommand extends Command<int> {
  /// The command and its options.
  RepeatCommand() {
    argParser
      ..addOption(
        'app',
        help:
            'The built Mac app to launch (a .app or its executable). '
            'Default: the one build/macos/Build/Products/<mode> holds.',
      )
      ..addOption(
        'mode',
        allowed: ['debug', 'profile', 'release'],
        defaultsTo: 'debug',
        help:
            'Which build to find when --app is not given. The editor run '
            'with `flutter run` is a debug build, and its Render button '
            'launches that same build.',
      )
      ..addOption('runs', defaultsTo: '6', help: 'How many launches.')
      ..addOption(
        'job',
        help:
            'One file of the film\'s export, by its id (as '
            '`blaq_reel export --list` shows them), in place of the film\'s '
            'own MP4.',
      )
      ..addOption(
        'out',
        help:
            'Where the renders go. Default: app_reels/out/repeat/<scene>, '
            'or …/<scene>-<job> for a job.',
      )
      ..addOption(
        'preset',
        defaultsTo: 'ultrafast',
        help:
            "libx264's preset for the clips. Only the frames are compared, "
            'so the fastest will do.',
      );
    addWatchOptions(argParser, lockByDefault: false);
  }

  @override
  String get name => 'repeat';

  @override
  String get description =>
      'Render a scene several times, each in a fresh launch of the built '
      'Mac app, and fail if any frame differs between them.';

  @override
  String get invocation =>
      'blaq_reel repeat <scene.reel> [--runs 6] [--mode debug | --app <app>] '
      '[--lock machine] [--visible]';

  @override
  Future<int> run() async {
    final r = argResults!;
    if (r.rest.isEmpty) throw UsageException('Name a scene file.', usage);
    final scene = File(r.rest.first).absolute;
    if (!scene.existsSync()) {
      throw UsageException('No scene at ${scene.path}.', usage);
    }
    final runs =
        int.tryParse(r['runs'] as String) ??
        (throw UsageException('--runs takes a whole number.', usage));
    if (runs < 2) throw UsageException('--runs needs 2 or more.', usage);
    final app = _executable(r['app'] as String?, r['mode'] as String);
    final base = scene.uri.pathSegments.last.split('.').first;
    final jobId = r['job'] as String?;
    final out = Directory(
      r['out'] as String? ??
          'app_reels/out/repeat/$base${jobId == null ? '' : '-$jobId'}',
    ).absolute;
    ExportJob? job;
    if (jobId != null) {
      final jobs = await planWithApp(
        app: app,
        root: Directory.current.path,
        script: scene.path,
      );
      job = jobs.where((j) => j.id == jobId).firstOrNull;
      if (job == null) {
        throw UsageException(
          'No job $jobId; the export makes ${jobs.map((j) => j.id).join(', ')}.',
          usage,
        );
      }
    }
    stdout.writeln(
      'Rendering ${scene.path}${job == null ? '' : ' (${job.id})'} '
      '$runs times with $app',
    );

    final watchdog = watchdogOf(r, usage);
    final lock = lockOf(r, byDefault: false);
    final hashes = <String, List<String>>{};
    // The sound of each run (step 5): the SHA-256 of the PCM decoded back
    // from its MP4, or null for a film with nothing to hear.
    final sounds = <String, String?>{};
    for (var i = 1; i <= runs; i++) {
      final dir = Directory('${out.path}/run$i');
      if (dir.existsSync()) dir.deleteSync(recursive: true);
      dir.createSync(recursive: true);
      final watch = Stopwatch()..start();
      String? jobFile;
      if (job != null) {
        final name = job.file.substring(job.file.lastIndexOf('/') + 1);
        jobFile = '${dir.path}/job.json';
        File(jobFile).writeAsStringSync(
          jsonEncode(job.writingTo('${dir.path}/$name').toJson()),
        );
      }
      // Each run takes its turn (when --lock is given) and is watched: a
      // launch that never draws, or stops, is killed, not waited on.
      final p = await RenderLock.around(
        lock,
        () => AppLaunch(
          app: app,
          environment: {
            for (final k in const [
              'BLAQ_REEL_FFMPEG',
              'BLAQ_REEL_GROUNDS',
              'BLAQ_REEL_VISIBLE',
            ])
              if (Platform.environment[k] != null) k: Platform.environment[k]!,
            if (r['visible'] as bool) 'BLAQ_REEL_VISIBLE': '1',
            'BLAQ_REEL_ROOT': Directory.current.path,
            'BLAQ_REEL_RENDER': dir.path,
            'BLAQ_REEL_SHOT': scene.path,
            'BLAQ_REEL_JOB': ?jobFile,
            'BLAQ_REEL_PRESET': r['preset'] as String,
            'BLAQ_REEL_FRAMES': '0',
            'BLAQ_REEL_HASH': '1',
          },
          watchdog: watchdog,
          log: (m) => stdout.writeln('  run $i: watchdog: $m'),
          diagnose: (n) => '${dir.path}/hang-$n.txt',
        ).run(),
        waiting: (m) => stdout.writeln('  $m'),
      );
      File('${dir.path}/stdout.txt').writeAsStringSync(p.output);
      final reports = dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.report.json'))
          .toList();
      if (!p.ok || reports.isEmpty) {
        stderr.writeln(
          'Run $i failed (${p.problem ?? 'no report'}): see ${dir.path}/stdout.txt'
          '${File('${dir.path}/error.txt').existsSync() ? ' and error.txt' : ''}',
        );
        return 1;
      }
      final report =
          jsonDecode(reports.first.readAsStringSync()) as Map<String, Object?>;
      final frames = [
        for (final h in report['frameSha256']! as List<Object?>) h! as String,
      ];
      if (frames.isEmpty) {
        stderr.writeln('Run $i hashed no frames (BLAQ_REEL_HASH=0?).');
        return 1;
      }
      hashes['run$i'] = frames;
      final sound = report['sound'];
      sounds['run$i'] = sound is Map ? sound['pcmSha256'] as String? : null;
      if (p.attempts > 1) {
        stdout.writeln(
          '  run $i: took ${p.attempts} launches (no first frame)',
        );
      }
      stdout.writeln(
        '  run $i: ${frames.length} frames in '
        '${(watch.elapsedMilliseconds / 1000).toStringAsFixed(1)} s, '
        'frame 0 ${frames.first.substring(0, 12)}'
        '${sounds['run$i'] == null ? '' : ', sound ${sounds['run$i']!.substring(0, 12)}'}',
      );
    }

    final result = RepeatResult.of(hashes);
    final frames = hashes.values.first.length;
    final lines = result.describe(frames);
    lines.forEach(stdout.writeln);
    final heard = sounds.values.toSet();
    final soundSame = heard.length <= 1;
    if (heard.any((h) => h != null) || !soundSame) {
      stdout.writeln(
        soundSame
            ? 'All ${sounds.length} renders sound the same: the decoded PCM '
                  'matches, sample for sample.'
            : 'The sound differs between renders: '
                  '${[for (final e in sounds.entries) '${e.key} ${e.value?.substring(0, 12)}'].join(', ')}.',
      );
    }
    File('${out.path}/repeat.json').writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'scene': scene.path,
        'app': app,
        'runs': runs,
        'frames': frames,
        'same': result.same && soundSame,
        'framesSame': result.same,
        'soundSame': soundSame,
        'soundPcmSha256': sounds,
        'groups': result.groups,
        'differences': [
          for (final d in result.differences)
            {'firstFrame': d.first, 'frames': d.count},
        ],
        'frameSha256': hashes,
      }),
    );
    return result.same && soundSame ? 0 : 1;
  }

  String _executable(String? given, String mode) =>
      builtAppExecutable(given, mode, usage);
}

/// The executable to launch: [given] (a .app is opened to its binary), or
/// the one app in the [mode]'s build folder.
String builtAppExecutable(String? given, String mode, String usage) {
  // The bundle's executable, as its Info.plist names it (a debug build
  // keeps dylibs beside it).
  String inside(Directory app) {
    final plist = File('${app.path}/Contents/Info.plist');
    final name = plist.existsSync()
        ? RegExp(
            r'<key>CFBundleExecutable</key>\s*<string>([^<]+)</string>',
          ).firstMatch(plist.readAsStringSync())?.group(1)
        : null;
    final bin = File('${app.path}/Contents/MacOS/$name');
    if (name == null || !bin.existsSync()) {
      throw UsageException('No executable in ${app.path}.', usage);
    }
    return bin.path;
  }

  if (given != null) {
    if (given.endsWith('.app') || Directory(given).existsSync()) {
      return inside(Directory(given).absolute);
    }
    if (!File(given).existsSync()) {
      throw UsageException('No app at $given.', usage);
    }
    return File(given).absolute.path;
  }
  final folder = mode[0].toUpperCase() + mode.substring(1);
  // The editor's own package (`blaq_reel init` makes it), else the app's
  // own macOS build (an app that depends on blaq_reel directly).
  for (final base in ['$editorPackage/build', 'build']) {
    final products = Directory('$base/macos/Build/Products/$folder');
    final apps = products.existsSync()
        ? products
              .listSync()
              .whereType<Directory>()
              .where((d) => d.path.endsWith('.app'))
              .toList()
        : <Directory>[];
    if (apps.length == 1) return inside(apps.single);
  }
  throw UsageException(
    'Build the editor first (cd $editorPackage && flutter build macos '
    '--$mode -t ../editor_main.dart), or name it with --app.',
    usage,
  );
}

/// Where `blaq_reel init` puts the package the Mac editor is built from,
/// against the app's folder.
const editorPackage = 'app_reels/editor';
