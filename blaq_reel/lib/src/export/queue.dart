// Runs an export's jobs one at a time, each in a fresh launch of the built
// app (renders freeze their isolate, and never two run at once), reading
// each launch's progress, then checks every file written with ffprobe.
// Pure Dart (dart:io), so the command line and the editor share it.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../clock/frame_encoder.dart';
import 'job.dart';
import 'launch.dart';

/// Where a job is in the queue.
enum JobState {
  /// Not started yet.
  waiting,

  /// Rendering now.
  running,

  /// Written, and its check passed.
  done,

  /// The render failed, or the file did not check out.
  failed,

  /// Left out: the queue was stopped first.
  skipped,
}

/// One job's run: its state, its progress, what came out.
class JobRun {
  /// The run of [job].
  JobRun(this.job);

  /// The job.
  final ExportJob job;

  /// Where it is.
  JobState state = JobState.waiting;

  /// Frames written so far.
  int written = 0;

  /// What happened, in words (the failure, or the check).
  String message = '';

  /// What ffprobe read of the file.
  ClipProbe? probe;

  /// How long it took.
  Duration took = Duration.zero;

  /// How far through, 0 to 1.
  double get progress =>
      job.frames == 0 ? 0 : (written / job.frames).clamp(0, 1).toDouble();
}

/// Runs jobs in order, one launch each.
class ExportQueue {
  /// A queue launching [app] (the built app's executable) on [script] from
  /// the app's folder [root].
  ExportQueue({
    required this.app,
    required this.root,
    required this.script,
    this.ffmpeg,
    this.lock,
    this.passEnvironment = const [
      'BLAQ_REEL_FFMPEG',
      'BLAQ_REEL_GROUNDS',
      'BLAQ_REEL_SCREEN',
      'BLAQ_REEL_FRAMES',
      'BLAQ_REEL_SOUND',
      'BLAQ_REEL_VISIBLE',
    ],
    this.extraEnvironment = const {},
    this.watchdog = const Watchdog(),
    this.starter,
  });

  /// The built app's executable.
  final String app;

  /// The app's folder.
  final String root;

  /// The film's script.
  final String script;

  /// FFmpeg (ffprobe is looked for beside it).
  final String? ffmpeg;

  /// A folder made while a job renders and removed after: a lock other
  /// renderers on the machine take too, so renders take turns. Null takes
  /// none.
  final String? lock;

  /// Environment variables handed on to each launch when set.
  final List<String> passEnvironment;

  /// More environment for each launch.
  final Map<String, String> extraEnvironment;

  /// When a launch is given up on (no first frame, no progress).
  final Watchdog watchdog;

  /// Starts each launch (tests pass a fake); null is `Process.start`.
  final ProcessStarter? starter;

  /// The runs, in order, once [run] is called.
  final runs = <JobRun>[];

  /// Rings whenever a run changes.
  final changes = StreamController<void>.broadcast();

  AppLaunch? _launch;
  bool _stopped = false;

  /// Whether a job is rendering now.
  bool get busy => _launch != null;

  /// Stops after the job rendering now (which is ended too).
  void stop() {
    _stopped = true;
    _launch?.stop();
  }

  /// Renders [jobs], one after another; completes when all have run.
  Future<List<JobRun>> run(List<ExportJob> jobs) async {
    runs
      ..clear()
      ..addAll([for (final j in jobs) JobRun(j)]);
    changes.add(null);
    for (final r in runs) {
      if (_stopped) {
        r.state = JobState.skipped;
        continue;
      }
      await _one(r);
      changes.add(null);
    }
    changes.add(null);
    return runs;
  }

  RenderLock? _held;

  // mkdir, not Directory.create: that succeeds on a folder already there,
  // so it would never wait.
  Future<void> _takeLock() async {
    final l = lock;
    if (l == null) return;
    _held = RenderLock(l);
    await _held!.take();
  }

  void _dropLock() {
    _held?.release();
    _held = null;
  }

  Future<void> _one(JobRun r) async {
    final job = r.job;
    final file = File(job.file);
    file.parent.createSync(recursive: true);
    final stem = _stemOf(job.file);
    final jobFile = File('$stem.job.json')
      ..writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(job.toJson()),
      );
    for (final f in [file, File('$stem.error.txt')]) {
      if (f.existsSync()) f.deleteSync();
    }
    r
      ..state = JobState.running
      ..written = 0
      ..message = 'waiting for its turn';
    changes.add(null);
    await _takeLock();
    final watch = Stopwatch()..start();
    try {
      r.message = 'starting';
      changes.add(null);
      final progress = RegExp(r'frame (\d+) of (\d+)');
      final launch = _launch = AppLaunch(
        app: app,
        environment: {
          for (final k in passEnvironment)
            if (Platform.environment[k] != null) k: Platform.environment[k]!,
          'BLAQ_REEL_ROOT': root,
          'BLAQ_REEL_SHOT': script,
          'BLAQ_REEL_JOB': jobFile.path,
          'BLAQ_REEL_HASH': '1',
          ...extraEnvironment,
        },
        watchdog: watchdog,
        starter: starter ?? Process.start,
        diagnose: (n) => '$stem.hang-$n.txt',
        onAttempt: (n) {
          if (n == 1) return;
          r
            ..written = 0
            ..message = 'no first frame: launching again';
          changes.add(null);
        },
        onLine: (line) {
          final m = progress.firstMatch(line);
          if (m != null) {
            r.written = int.parse(m.group(1)!);
            r.message = 'rendering';
            changes.add(null);
          } else if (line.contains('warm-up pass')) {
            r.message = 'warmed up';
            changes.add(null);
          } else if (line.contains('warming up')) {
            r.message = 'warming up';
            changes.add(null);
          }
        },
      );
      final result = await launch.run();
      _launch = null;
      File('$stem.stdout.txt').writeAsStringSync(result.output);
      r.took = watch.elapsed;
      if (!result.ok || !file.existsSync()) {
        final e = File('$stem.error.txt');
        r
          ..state = JobState.failed
          ..message =
              'render failed (${result.problem ?? 'no file written'})'
              '${e.existsSync() ? ': ${e.readAsLinesSync().first}' : ''}';
        return;
      }
    } finally {
      _launch = null;
      _dropLock();
    }
    r.message = 'checking';
    changes.add(null);
    final probe = await ClipProbe.read(
      job.file,
      ffprobe: ffprobeBeside(ffmpeg),
    );
    r.probe = probe;
    final problems = probe.problems(job);
    r
      ..state = problems.isEmpty ? JobState.done : JobState.failed
      ..written = job.frames
      ..message = problems.isEmpty ? probe.words : problems.join('; ');
  }
}

String _stemOf(String path) {
  final slash = path.lastIndexOf('/');
  final dot = path.lastIndexOf('.');
  return dot > slash ? path.substring(0, dot) : path;
}

/// ffprobe beside [ffmpeg] (or Homebrew's, or on the path).
String ffprobeBeside(String? ffmpeg) {
  if (ffmpeg != null && ffmpeg.contains('/')) {
    final p = '${File(ffmpeg).parent.path}/ffprobe';
    if (File(p).existsSync()) return p;
  }
  const brew = '/opt/homebrew/bin/ffprobe';
  return File(brew).existsSync() ? brew : 'ffprobe';
}

/// What ffprobe reads of a clip.
class ClipProbe {
  /// A clip's facts.
  const ClipProbe({
    required this.path,
    required this.codec,
    required this.width,
    required this.height,
    required this.frames,
    required this.seconds,
    required this.pixelFormat,
    required this.alpha,
    required this.bytes,
    this.error,
  });

  /// The file.
  final String path;

  /// The video codec's name (`h264`, `prores`, `vp9`).
  final String codec;

  /// The frame, in pixels.
  final int width, height;

  /// Frames counted.
  final int frames;

  /// How long it runs.
  final double seconds;

  /// The pixel format (`yuv420p`, `yuva444p12le`, …).
  final String pixelFormat;

  /// Whether it carries an alpha channel.
  final bool alpha;

  /// The file's size.
  final int bytes;

  /// What went wrong reading it.
  final String? error;

  /// Reads [path] with [ffprobe], counting its frames.
  static Future<ClipProbe> read(
    String path, {
    String ffprobe = 'ffprobe',
  }) async {
    final bytes = File(path).existsSync() ? File(path).lengthSync() : 0;
    ProcessResult r;
    try {
      r = await Process.run(ffprobe, [
        '-v', 'error', //
        '-count_frames',
        '-select_streams', 'v:0',
        '-show_entries',
        'stream=codec_name,width,height,pix_fmt,nb_read_frames:'
            'stream_tags=alpha_mode:format=duration',
        '-of', 'json',
        path,
      ]);
    } on ProcessException catch (e) {
      return ClipProbe._failed(path, bytes, '$e');
    }
    if (r.exitCode != 0) return ClipProbe._failed(path, bytes, '${r.stderr}');
    final j = (jsonDecode('${r.stdout}') as Map).cast<String, Object?>();
    final streams = (j['streams'] as List? ?? const []);
    if (streams.isEmpty) return ClipProbe._failed(path, bytes, 'no video');
    final s = (streams.first as Map).cast<String, Object?>();
    final tags = (s['tags'] as Map?)?.cast<String, Object?>() ?? const {};
    final pix = '${s['pix_fmt'] ?? ''}';
    final codec = '${s['codec_name'] ?? ''}';
    final format = (j['format'] as Map?)?.cast<String, Object?>() ?? const {};
    return ClipProbe(
      path: path,
      codec: codec,
      width: (s['width'] as num? ?? 0).toInt(),
      height: (s['height'] as num? ?? 0).toInt(),
      frames: int.tryParse('${s['nb_read_frames']}') ?? 0,
      seconds: double.tryParse('${format['duration']}') ?? 0,
      pixelFormat: pix,
      // ProRes 4444 says so in its pixel format; VP9 keeps its alpha in a
      // side stream WebM marks with alpha_mode (ffprobe's own decoder
      // reports yuv420p for it).
      alpha: pix.startsWith('yuva') || '${tags['alpha_mode']}' == '1',
      bytes: bytes,
    );
  }

  factory ClipProbe._failed(String path, int bytes, String error) => ClipProbe(
    path: path,
    codec: '',
    width: 0,
    height: 0,
    frames: 0,
    seconds: 0,
    pixelFormat: '',
    alpha: false,
    bytes: bytes,
    error: error.trim(),
  );

  /// What is wrong with it as [job]'s file; empty when nothing is.
  List<String> problems(ExportJob job) => [
    if (error != null) 'ffprobe: $error',
    if (error == null && (width != job.fit.width || height != job.fit.height))
      '$width×$height, not ${job.fit.width}×${job.fit.height}',
    if (error == null && frames != job.frames)
      '$frames frames, not ${job.frames}',
    if (error == null && (seconds - job.seconds).abs() > 1.5 / job.fps)
      '${seconds.toStringAsFixed(3)} s, not ${job.seconds.toStringAsFixed(3)} s',
    if (error == null && alpha != (job.codec != ClipFormat.h264))
      alpha ? 'has alpha, should not' : 'no alpha channel',
  ];

  /// The facts, in words.
  String get words =>
      '$codec $width×$height, $frames frames, ${seconds.toStringAsFixed(2)} s, '
      '$pixelFormat${alpha ? ' (alpha)' : ''}, ${_size(bytes)}';

  /// The facts as a report holds them.
  Map<String, Object?> toJson() => {
    'path': path,
    'codec': codec,
    'size': [width, height],
    'frames': frames,
    'seconds': seconds,
    'pixelFormat': pixelFormat,
    'alpha': alpha,
    'bytes': bytes,
    'error': ?error,
  };
}

String _size(int b) => b > 1 << 20
    ? '${(b / (1 << 20)).toStringAsFixed(1)} MB'
    : '${(b / 1024).toStringAsFixed(0)} KB';

/// The jobs [script]'s export makes, as the built [app] plans them (the
/// film is read by the app itself): a launch that writes the plan and
/// quits. [out] names the folder they write to (the app's
/// `app_reels/out/export/<film>` when null).
Future<List<ExportJob>> planWithApp({
  required String app,
  required String root,
  required String script,
  String? out,
  Watchdog watchdog = const Watchdog(framesExpected: false),
}) async {
  final dir = Directory.systemTemp.createTempSync('blaq_reel_plan');
  try {
    final plan = '${dir.path}/plan.json';
    // The plan launch draws nothing: it must be done within the start-up
    // time, and gets a second launch if not.
    final r = await AppLaunch(
      app: app,
      environment: {
        'BLAQ_REEL_ROOT': root,
        'BLAQ_REEL_SHOT': script,
        'BLAQ_REEL_RENDER': dir.path,
        'BLAQ_REEL_PLAN': plan,
        'BLAQ_REEL_EXPORT_OUT': ?out,
      },
      watchdog: Watchdog(
        start: watchdog.start,
        stall: null,
        startRetries: watchdog.startRetries,
        framesExpected: false,
      ),
    ).run();
    if (!File(plan).existsSync()) {
      throw StateError(
        'the app wrote no plan (${r.problem ?? 'exit ${r.exitCode}'}): '
        '${r.output}',
      );
    }
    return [
      for (final j in jsonDecode(File(plan).readAsStringSync()) as List)
        ExportJob.fromJson((j as Map).cast<String, Object?>()),
    ];
  } finally {
    dir.deleteSync(recursive: true);
  }
}
