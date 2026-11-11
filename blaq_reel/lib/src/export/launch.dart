// One launch of the built Mac app that renders (a film, an export file,
// stills, a plan), watched: a launch that never draws its first frame, or
// stops making progress, is killed rather than left holding the render
// lock (on 22 Oct one sat 56 minutes with an idle main thread and no
// frames). And the render lock itself: a folder made while a render runs,
// so renders on one machine take turns. Pure Dart (dart:io), shared by the
// command line and the editor.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// What the render app prints on its way: every line of its own starts
/// with this (`[time] blaq_reel shot: …`), and the first is printed once
/// the engine has drawn its first frame.
const appLineMark = 'blaq_reel shot: ';

/// How long a launch may take before it is given up on.
class Watchdog {
  /// A watchdog: [start] for the app's first frame (its first line), then
  /// [stall] between lines; a launch that misses its start is tried again
  /// [startRetries] times. Null turns either check off.
  const Watchdog({
    this.start = defaultStart,
    this.stall = defaultStall,
    this.startRetries = 1,
    this.framesExpected = true,
  });

  /// No watchdog at all.
  static const off = Watchdog(start: null, stall: null, startRetries: 0);

  /// The default wait for the first frame. A debug build on a loaded
  /// machine takes 10–40 s.
  static const defaultStart = Duration(seconds: 120);

  /// The default wait between progress lines. The app prints one a second
  /// while it draws; the longest quiet stretch is voicing a line or
  /// mixing the sound.
  static const defaultStall = Duration(seconds: 180);

  /// The time the app has to draw its first frame (to print its first
  /// line); with [framesExpected] false, to finish altogether.
  final Duration? start;

  /// The time the app may go without printing a line once started.
  final Duration? stall;

  /// How many more launches a launch that missed its start gets.
  final int startRetries;

  /// Whether the launch draws frames (and prints as it goes). A launch
  /// that only plans prints nothing: it must be done within [start].
  final bool framesExpected;

  /// Reads `--start-timeout` / `--stall-timeout` style words: seconds, or
  /// `off`.
  static Duration? parseSeconds(String? s, Duration? fallback) {
    if (s == null) return fallback;
    final w = s.trim().toLowerCase();
    if (w == 'off' || w == '0' || w == 'none') return null;
    final n = double.tryParse(
      w.endsWith('s') ? w.substring(0, w.length - 1) : w,
    );
    if (n == null || n < 0) {
      throw FormatException('a number of seconds, or off: $s');
    }
    return Duration(milliseconds: (n * 1000).round());
  }
}

/// Why a launch was killed.
enum LaunchTimeout {
  /// It drew no first frame in time.
  start,

  /// It stopped printing progress.
  stall,
}

/// How a watched launch ended.
class LaunchResult {
  /// A launch's end.
  const LaunchResult({
    required this.exitCode,
    required this.output,
    required this.attempts,
    this.timeout,
    this.stopped = false,
    this.waited = Duration.zero,
  });

  /// The app's exit code (a killed app's is negative or non-zero).
  final int exitCode;

  /// Everything it printed, stdout and stderr, of the last attempt.
  final String output;

  /// How many launches it took (2 when the first missed its start).
  final int attempts;

  /// Why the watchdog killed it; null when it ended on its own.
  final LaunchTimeout? timeout;

  /// Whether it was stopped from outside ([AppLaunch.stop]).
  final bool stopped;

  /// How long the watchdog had waited when it fired.
  final Duration waited;

  /// Whether it ran to the end and exited 0.
  bool get ok => exitCode == 0 && timeout == null && !stopped;

  /// What went wrong, in words; null when nothing did.
  String? get problem => switch (timeout) {
    LaunchTimeout.start =>
      'the app drew no first frame in ${waited.inSeconds} s '
          '(${attempts == 1 ? 'one launch' : '$attempts launches'}); killed',
    LaunchTimeout.stall =>
      'the app made no progress for ${waited.inSeconds} s; killed',
    null when stopped => 'stopped',
    null when exitCode != 0 => 'the app exited with $exitCode',
    null => null,
  };
}

/// Starts a process (a seam: tests pass a fake).
typedef ProcessStarter =
    Future<Process> Function(
      String executable,
      List<String> arguments, {
      Map<String, String>? environment,
    });

Future<Process> _start(
  String executable,
  List<String> arguments, {
  Map<String, String>? environment,
}) => Process.start(executable, arguments, environment: environment);

/// One watched launch of the render app.
class AppLaunch {
  /// A launch of [app] with [environment], watched by [watchdog]. Each
  /// line it prints goes to [onLine]; [onAttempt] hears of a new attempt
  /// (after a missed start) and [log] what the watchdog does.
  AppLaunch({
    required this.app,
    required this.environment,
    this.arguments = const [],
    this.watchdog = const Watchdog(),
    this.onLine,
    this.onAttempt,
    this.log,
    this.diagnose,
    this.starter = _start,
    this.killGrace = const Duration(seconds: 3),
    this.tick = const Duration(seconds: 1),
  });

  /// The executable.
  final String app;

  /// Its arguments.
  final List<String> arguments;

  /// Its environment.
  final Map<String, String> environment;

  /// When to give up on it.
  final Watchdog watchdog;

  /// Each line it prints, as it comes.
  final void Function(String line)? onLine;

  /// A new attempt begins (its number, from 1).
  final void Function(int attempt)? onAttempt;

  /// What the watchdog does, in words.
  final void Function(String message)? log;

  /// Where a hung app's stacks are written (macOS `sample`) before it is
  /// killed, by attempt; null writes none.
  final String Function(int attempt)? diagnose;

  /// Starts the process.
  final ProcessStarter starter;

  /// How long a killed app gets to quit before it is killed hard.
  final Duration killGrace;

  /// How often the watchdog looks.
  final Duration tick;

  Process? _process;
  bool _stopped = false;

  /// The render apps this command has running now: stopped with it when
  /// it is stopped (Ctrl-C, a kill, `render --cancel`), so none keeps
  /// drawing once the render lock has gone.
  static final live = <Process>{};

  /// Whether the app is running now.
  bool get running => _process != null;

  /// Ends the launch (and any retry).
  void stop() {
    _stopped = true;
    final p = _process;
    if (p != null) unawaited(_kill(p));
  }

  /// Launches the app, retrying once a launch misses its start; completes
  /// when the last attempt has ended.
  Future<LaunchResult> run() async {
    var attempt = 0;
    while (true) {
      attempt++;
      onAttempt?.call(attempt);
      final r = await _once(attempt);
      if (r.timeout == LaunchTimeout.start &&
          attempt <= watchdog.startRetries &&
          !_stopped) {
        log?.call(
          'no first frame after ${r.waited.inSeconds} s: killed it; '
          'launching again (${attempt + 1} of ${watchdog.startRetries + 1})',
        );
        continue;
      }
      return r;
    }
  }

  Future<LaunchResult> _once(int attempt) async {
    final p = await starter(app, arguments, environment: environment);
    _process = p;
    live.add(p);
    final out = StringBuffer();
    final watch = Stopwatch()..start();
    var started = false;
    var lastLine = Duration.zero;
    LaunchTimeout? fired;
    var waited = Duration.zero;
    void line(String l) {
      out.writeln(l);
      if (l.contains(appLineMark)) {
        started = true;
        lastLine = watch.elapsed;
      }
      onLine?.call(l);
    }

    final done = Completer<void>();
    var open = 2;
    void closed() {
      if (--open == 0 && !done.isCompleted) done.complete();
    }

    p.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(line, onDone: closed, onError: (Object _) => closed());
    p.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(line, onDone: closed, onError: (Object _) => closed());

    final timer = Timer.periodic(tick, (t) {
      if (fired != null) return;
      final now = watch.elapsed;
      final start = watchdog.start, stall = watchdog.stall;
      if ((!started || !watchdog.framesExpected) &&
          start != null &&
          now > start) {
        fired = LaunchTimeout.start;
        waited = now;
      } else if (started &&
          watchdog.framesExpected &&
          stall != null &&
          now - lastLine > stall) {
        fired = LaunchTimeout.stall;
        waited = now - lastLine;
      }
      if (fired != null) {
        t.cancel();
        log?.call(
          fired == LaunchTimeout.start
              ? 'the app has drawn no first frame in ${waited.inSeconds} s'
              : 'the app has printed nothing for ${waited.inSeconds} s',
        );
        unawaited(_hang(p, attempt));
      }
    });
    final code = await p.exitCode;
    live.remove(p);
    timer.cancel();
    await done.future.timeout(const Duration(seconds: 5), onTimeout: () {});
    _process = null;
    return LaunchResult(
      exitCode: code,
      output: '$out',
      attempts: attempt,
      timeout: fired,
      stopped: _stopped,
      waited: waited,
    );
  }

  Future<void> _hang(Process p, int attempt) async {
    final where = diagnose?.call(attempt);
    if (where != null && File('/usr/bin/sample').existsSync()) {
      try {
        await Process.run('/usr/bin/sample', [
          '${p.pid}',
          '1',
          '-file',
          where,
        ]).timeout(const Duration(seconds: 15));
        log?.call('its stacks: $where');
      } on Object {
        // No stacks; kill it all the same.
      }
    }
    await _kill(p);
  }

  Future<void> _kill(Process p) async {
    p.kill();
    final quit = await p.exitCode
        .then((_) => true)
        .timeout(killGrace, onTimeout: () => false);
    if (!quit) p.kill(ProcessSignal.sigkill);
  }
}

/// The render lock: a folder that exists while a render runs. `mkdir`
/// makes it or fails when it is there, so renders on one machine take
/// turns, whatever started them (this, the editor, a script doing the
/// same by hand: `until mkdir <lock>; do sleep 30; done … rmdir <lock>`).
class RenderLock {
  /// The lock at [path], polled every [poll] while another holds it.
  RenderLock(this.path, {this.poll = const Duration(seconds: 15)});

  /// The folder.
  final String path;

  /// How often a waiting render tries again.
  final Duration poll;

  bool _held = false;
  StreamSubscription<ProcessSignal>? _sigint, _sigterm;

  /// Whether this holds it now.
  bool get held => _held;

  /// The lock this machine's renders share, by default: `--lock` aside,
  /// `BLAQ_REEL_RENDER_LOCK`, else the folder named in
  /// `<home>/render-lock` (one line, where several checkouts' renders on
  /// one machine must meet), else `<home>/rendering`, `<home>` being
  /// BlaqReel's folder for the machine (`BLAQREEL_HOME`, else
  /// `~/.blaqreel`).
  static String machineDefault([Map<String, String>? env]) {
    final e = env ?? Platform.environment;
    final given = e['BLAQ_REEL_RENDER_LOCK'];
    if (given != null && given.trim().isNotEmpty) return given.trim();
    final home =
        e['BLAQREEL_HOME'] ??
        '${e['HOME'] ?? Directory.systemTemp.path}/.blaqreel';
    final named = File('$home/render-lock');
    if (named.existsSync()) {
      final p = named.readAsStringSync().trim();
      if (p.isNotEmpty) return p;
    }
    return '$home/rendering';
  }

  /// Reads `--lock`: a folder, `none` for no lock, or null for
  /// [machineDefault].
  static String? fromOption(String? option, [Map<String, String>? env]) {
    if (option == null) return machineDefault(env);
    final w = option.trim();
    if (w == 'none' || w == 'off' || w.isEmpty) return null;
    return w;
  }

  /// Takes the lock, waiting for its turn; [waiting] hears (once, then
  /// every ten minutes) that another render holds it.
  Future<void> take({void Function(String message)? waiting}) async {
    if (_held) return;
    Directory(path).parent.createSync(recursive: true);
    var told = -1;
    final watch = Stopwatch()..start();
    while ((await Process.run('mkdir', [path])).exitCode != 0) {
      final minutes = watch.elapsed.inMinutes;
      if (told < 0 || minutes - told >= 10) {
        told = minutes;
        String since = '';
        try {
          final t = Directory(path).statSync().modified;
          since = ' since ${t.toIso8601String().substring(11, 16)}';
        } on FileSystemException {
          // Just let go of.
        }
        waiting?.call(
          'waiting for the render lock $path (held$since'
          '${told > 0 ? ', $told min so far' : ''}; '
          'if you took it yourself, pass --lock none)',
        );
      }
      await Future<void>.delayed(poll);
    }
    _held = true;
    // Ctrl-C (or a kill) mid-render still lets the lock go, and stops the
    // render app it launched: left running, it would draw on beside the
    // next render.
    if (!Platform.isWindows) {
      void bail(ProcessSignal s) {
        for (final p in AppLaunch.live) {
          p.kill(ProcessSignal.sigkill);
        }
        release();
        exit(s == ProcessSignal.sigint ? 130 : 143);
      }

      _sigint = ProcessSignal.sigint.watch().listen(bail);
      _sigterm = ProcessSignal.sigterm.watch().listen(bail);
    }
  }

  /// Lets the lock go (safe to call when not held).
  void release() {
    if (!_held) return;
    _held = false;
    unawaited(_sigint?.cancel());
    unawaited(_sigterm?.cancel());
    _sigint = _sigterm = null;
    try {
      Directory(path).deleteSync();
    } on FileSystemException {
      // Already gone.
    }
  }

  /// Runs [body] holding the lock (none when [path] is null), and lets it
  /// go however [body] ends.
  static Future<T> around<T>(
    String? path,
    Future<T> Function() body, {
    void Function(String message)? waiting,
  }) async {
    if (path == null) return body();
    final lock = RenderLock(path);
    await lock.take(waiting: waiting);
    try {
      return await body();
    } finally {
      lock.release();
    }
  }
}
