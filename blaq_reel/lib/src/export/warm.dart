// A warm render app: the Mac build launched once, out of sight, that stays
// up between `blaq_reel stills` calls and takes each call's stills as a
// job, so a call after the first skips the launch, the engine's start and
// the first frames' cold work (shaders, pipelines, compiling). It re-reads
// the film every time, takes the render lock only while it draws, quits
// after a stretch idle, when its build changes, or when its state file
// goes, and is watched like any launch: a job that stops making progress
// gets the app killed. Pure Dart (dart:io).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'launch.dart';

/// What a warm app and the command line say to each other: bumped when
/// either side's words change, so an older app is replaced, not asked.
const warmProtocol = 1;

/// The warm app's line when it holds the render lock for a job (or starts
/// one that takes none): the watchdog's clock starts here (waiting for the
/// lock is not a stall).
const warmLockTaken = 'holding the render lock';

/// The warm app's line when it lets the lock go after a job.
const warmLockLetGo = 'let go of the render lock';

/// Where a warm app says it is listening: the state file, written by the
/// app once it is up, removed when it quits.
class WarmState {
  /// A warm app's state.
  const WarmState({
    required this.pid,
    required this.port,
    required this.token,
    required this.build,
    required this.protocol,
  });

  /// Its process.
  final int pid;

  /// Its port on 127.0.0.1.
  final int port;

  /// What a job must carry for it to be taken.
  final String token;

  /// Which build it is ([buildIdentityOf]).
  final String build;

  /// The [warmProtocol] it speaks.
  final int protocol;

  /// The state's JSON.
  Map<String, Object?> toJson() => {
    'pid': pid,
    'port': port,
    'token': token,
    'build': build,
    'protocol': protocol,
  };

  /// Reads the state file at [path]; null when it is not there or not
  /// whole.
  static WarmState? read(String path) {
    final f = File(path);
    if (!f.existsSync()) return null;
    try {
      final j = jsonDecode(f.readAsStringSync()) as Map<String, Object?>;
      return WarmState(
        pid: (j['pid']! as num).toInt(),
        port: (j['port']! as num).toInt(),
        token: j['token']! as String,
        build: j['build']! as String,
        protocol: (j['protocol'] as num?)?.toInt() ?? 0,
      );
    } on Object {
      return null;
    }
  }

  /// Writes it to [path] whole (through a file beside it).
  void write(String path) {
    final tmp = File('$path.$pid.tmp')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(toJson()));
    tmp.renameSync(path);
  }

  /// A fresh token.
  static String newToken() {
    final r = Random.secure();
    return [
      for (var i = 0; i < 16; i++)
        r.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }
}

/// The environment variable a headless build's launcher names its build
/// in, with the `=` that follows it: the launcher's line is
/// `export BLAQ_REEL_BUILD_ID='…'`.
const buildIdMark = 'BLAQ_REEL_BUILD_ID=';

/// Which build the executable [exe] is: its own and its compiled Dart's
/// paths, sizes and times; or, for a headless build's launcher (a small
/// script), the build it names ([buildIdMark]). The app works out the
/// same for itself ([ownBuildIdentity]), so a warm app of another build
/// (rebuilt since) is never asked.
String buildIdentityOf(String exe) {
  final f = File(exe).absolute;
  if (_launcherBuild(f) case final named?) return named;
  final contents = f.parent.parent.path;
  return [
        f.path,
        '$contents/Frameworks/App.framework/Resources/flutter_assets/kernel_blob.bin',
        '$contents/Frameworks/App.framework/Versions/A/App',
      ]
      .map((path) {
        final f = File(path);
        if (!f.existsSync()) return '$path:-';
        final st = f.statSync();
        return '$path:${st.size}:${st.modified.millisecondsSinceEpoch}';
      })
      .join(';');
}

/// The build a headless launcher [f] names, or null when [f] is not one
/// (a Mac app's executable is no short script).
String? _launcherBuild(File f) {
  try {
    if (!f.existsSync() || f.lengthSync() > 16 * 1024) return null;
    final text = f.readAsStringSync();
    if (!text.startsWith('#!')) return null;
    final m = RegExp(
      "^export ${RegExp.escape(buildIdMark)}'([^']*)'\\s*\$",
      multiLine: true,
    ).firstMatch(text);
    return m?.group(1);
  } on Object {
    // Not text: an executable.
    return null;
  }
}

/// Which build this process is: the one its launcher named (a headless
/// build, whose executable is Flutter's runner, the same for every app),
/// else [buildIdentityOf] its own executable.
String ownBuildIdentity([Map<String, String>? environment]) {
  final key = buildIdMark.substring(0, buildIdMark.length - 1);
  final named = (environment ?? Platform.environment)[key];
  return named != null && named.isNotEmpty
      ? named
      : buildIdentityOf(Platform.resolvedExecutable);
}

/// Whether process [pid] is running: its folder in `/proc` on Linux (a
/// slim container has no `kill` program), else `kill -0`.
bool processAlive(int pid) {
  if (pid <= 0) return false;
  if (Platform.isLinux) return Directory('/proc/$pid').existsSync();
  try {
    // Signal 0: no signal, only the check.
    return Process.runSync('kill', ['-0', '$pid']).exitCode == 0;
  } on Object {
    return false;
  }
}

/// The command line's side of a warm app: finds it (or starts it), hands it
/// a job, and watches the job's lines as [AppLaunch] watches a launch's.
class WarmApp {
  /// The warm app of the build [app] for the folder whose state file is
  /// [statePath].
  WarmApp({
    required this.app,
    required this.statePath,
    required this.environment,
    this.idle = const Duration(minutes: 10),
    this.watchdog = const Watchdog(),
    this.log,
    this.diagnose,
    this.killGrace = const Duration(seconds: 3),
    this.tick = const Duration(seconds: 1),
  });

  /// The executable.
  final String app;

  /// Where the warm app keeps its state.
  final String statePath;

  /// The environment a new warm app starts with (the job's own settings go
  /// with each job).
  final Map<String, String> environment;

  /// How long it stays up with nothing to do.
  final Duration idle;

  /// When to give up on a job (and on a new app coming up).
  final Watchdog watchdog;

  /// What happens, in words.
  final void Function(String message)? log;

  /// Where a hung app's stacks are written (macOS `sample`) before it is
  /// killed; null writes none.
  final String Function()? diagnose;

  /// How long a killed app gets to quit before it is killed hard.
  final Duration killGrace;

  /// How often the watchdog looks.
  final Duration tick;

  /// Whether the last [run] found the app up already (else it started it).
  bool wasWarm = false;

  /// How long the last [run] waited for a new app to come up.
  Duration startedIn = Duration.zero;

  /// The warm app of this build, up and listening: the one running, else
  /// a new one (whose start is watched). Null when none comes up in the
  /// start time; the caller launches cold then.
  Future<WarmState?> _up() async {
    final build = buildIdentityOf(app);
    final s = WarmState.read(statePath);
    if (s != null) {
      if (s.build == build &&
          s.protocol == warmProtocol &&
          processAlive(s.pid)) {
        wasWarm = true;
        return s;
      }
      // Another build, or gone: let it go.
      await _end(s.pid, removeState: true);
    }
    wasWarm = false;
    final watch = Stopwatch()..start();
    final p = await Process.start(
      app,
      const [],
      environment: {
        ...environment,
        'BLAQ_REEL_SERVE': statePath,
        'BLAQ_REEL_SERVE_IDLE': '${idle.inSeconds}',
      },
      mode: ProcessStartMode.detached,
    );
    final limit = watchdog.start ?? const Duration(seconds: 120);
    while (watch.elapsed < limit) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final up = WarmState.read(statePath);
      if (up != null && up.pid == p.pid) {
        startedIn = watch.elapsed;
        return up;
      }
      if (!processAlive(p.pid)) break;
    }
    log?.call(
      'the warm app did not come up in ${watch.elapsed.inSeconds} s; '
      'launching cold',
    );
    await _end(p.pid, removeState: false);
    return null;
  }

  /// Hands the job [jobEnvironment] (holding [lock] while it draws) to the
  /// warm app and waits for it. Each line it prints goes to [onLine]. Null
  /// when no warm app could be had: launch cold.
  Future<LaunchResult?> run(
    Map<String, String> jobEnvironment, {
    String? lock,
    void Function(String line)? onLine,
  }) async {
    final s = await _up();
    if (s == null) return null;
    final Socket socket;
    try {
      socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        s.port,
        timeout: const Duration(seconds: 5),
      );
    } on Object {
      await _end(s.pid, removeState: true);
      return null;
    }
    final out = StringBuffer();
    final watch = Stopwatch()..start();
    // Whether the job has begun (the lock taken), and whether the lock is
    // the app's now (so it is let go here if the app dies holding it).
    var holding = false;
    var held = false;
    var lastLine = Duration.zero;
    int? exit;
    LaunchTimeout? fired;
    var waited = Duration.zero;
    final done = Completer<void>();
    socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (l) {
            if (l.startsWith('{')) {
              try {
                final j = jsonDecode(l) as Map<String, Object?>;
                if (j['exit'] is num) {
                  exit = (j['exit']! as num).toInt();
                  return;
                }
              } on FormatException {
                // A line of its own after all.
              }
            }
            out.writeln(l);
            lastLine = watch.elapsed;
            if (l.contains(warmLockTaken)) {
              holding = true;
              held = true;
            }
            if (l.contains(warmLockLetGo)) held = false;
            onLine?.call(l);
          },
          onDone: () {
            if (!done.isCompleted) done.complete();
          },
          onError: (Object _) {
            if (!done.isCompleted) done.complete();
          },
        );
    socket.writeln(
      jsonEncode({
        'token': s.token,
        'protocol': warmProtocol,
        'lock': lock,
        'env': jobEnvironment,
      }),
    );
    await socket.flush();
    // The job's watchdog: waiting for the lock is not a stall; once the
    // app holds it, it must print within the stall time, as a launch must.
    var heldAt = Duration.zero;
    final timer = Timer.periodic(tick, (t) {
      if (fired != null || done.isCompleted) return;
      final now = watch.elapsed;
      if (!holding) {
        heldAt = now;
        return;
      }
      final stall = watchdog.stall;
      if (stall != null &&
          now - (lastLine > heldAt ? lastLine : heldAt) > stall) {
        fired = LaunchTimeout.stall;
        waited = now - lastLine;
        t.cancel();
        log?.call('the warm app has printed nothing for ${waited.inSeconds} s');
        // Once it is killed the job is over, whether or not its socket
        // has said so.
        unawaited(
          _hang(s.pid, lock: held ? lock : null).then((_) {
            if (!done.isCompleted) done.complete();
          }),
        );
      }
    });
    await done.future;
    timer.cancel();
    socket.destroy();
    if (exit == null && fired == null) {
      // It went away mid-job: whatever it held is let go (a job the
      // watchdog ended has been seen to already).
      await _end(s.pid, removeState: true, lock: held ? lock : null);
    }
    return LaunchResult(
      exitCode: exit ?? -1,
      output: '$out',
      attempts: 1,
      timeout: fired,
      waited: waited,
    );
  }

  Future<void> _hang(int pid, {String? lock}) async {
    final where = diagnose?.call();
    if (where != null && File('/usr/bin/sample').existsSync()) {
      try {
        await Process.run('/usr/bin/sample', [
          '$pid',
          '1',
          '-file',
          where,
        ]).timeout(const Duration(seconds: 15));
        log?.call('its stacks: $where');
      } on Object {
        // No stacks; kill it all the same.
      }
    }
    await _end(pid, removeState: true, lock: lock);
  }

  /// Ends warm app [pid] (SIGTERM, then SIGKILL), removes its state file
  /// when [removeState], and the render lock [lock] it held when it is
  /// gone without letting it go.
  Future<void> _end(int pid, {required bool removeState, String? lock}) async {
    if (removeState) {
      final s = WarmState.read(statePath);
      if (s == null || s.pid == pid) _delete(statePath);
    }
    if (processAlive(pid)) {
      Process.killPid(pid);
      final w = Stopwatch()..start();
      while (processAlive(pid) && w.elapsed < killGrace) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      if (processAlive(pid)) Process.killPid(pid, ProcessSignal.sigkill);
    }
    if (lock != null && Directory(lock).existsSync()) {
      try {
        Directory(lock).deleteSync();
      } on FileSystemException {
        // Gone already.
      }
    }
  }

  /// Tells the warm app of [statePath], if one is up, to quit: its state
  /// file goes, which it notices within two seconds, or once the job it is
  /// drawing for another command is done.
  static bool stop(String statePath) {
    if (WarmState.read(statePath) == null) return false;
    _delete(statePath);
    return true;
  }
}

void _delete(String path) {
  try {
    File(path).deleteSync();
  } on FileSystemException {
    // Gone already.
  }
}
