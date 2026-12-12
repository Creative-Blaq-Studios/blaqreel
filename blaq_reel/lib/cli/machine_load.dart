// Before a render, stills, an export or a repeat: is this Mac free? A
// render once crawled for half an hour while an editor's Dart tools held
// seven of the Mac's ten cores. The check names what else is using the
// CPU, in plain words with what to do about each, and the command stops
// until the person frees the Mac or says to go on (`--busy go`). It never
// stops anything itself: those are the person's programs.
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

/// A process as `ps` lists it.
class LoadProcess {
  /// A process.
  const LoadProcess(this.pid, this.parent, this.cpu, this.running, this.args);

  /// Its id and its parent's.
  final int pid, parent;

  /// The CPU it uses, in percent of one core (`ps`'s `pcpu`).
  final double cpu;

  /// How long it has run, as `ps` writes it (`06-01:29:02`, `35:17`).
  final String running;

  /// Its command line.
  final String args;
}

/// `ps -A -o pid=,ppid=,pcpu=,etime=,args=`, read.
List<LoadProcess> parseLoad(String ps) => [
  for (final line in ps.split('\n'))
    if (RegExp(r'^\s*(\d+)\s+(\d+)\s+([\d.]+)\s+(\S+)\s+(.*)$').firstMatch(line)
        case final m?)
      LoadProcess(
        int.parse(m[1]!),
        int.parse(m[2]!),
        double.parse(m[3]!),
        m[4]!,
        m[5]!,
      ),
];

/// What a process is, in plain words, and what to do about it; null for
/// the system's own (the window server, the kernel), always busy a little.
({String name, String fix})? describeProcess(String args) {
  final a = args.toLowerCase();
  const editor =
      'restart the editor\'s Dart tools (VS Code: "Dart: Restart Analysis '
      'Server"), or close editor windows not in use';
  if (a.contains('windowserver') || a.contains('kernel_task')) return null;
  if (a.contains('language-server') || a.contains('analysis_server')) {
    return (name: 'Dart language server (an editor\'s)', fix: editor);
  }
  if (a.contains('flutter_tools.snapshot daemon') ||
      a.contains('flutter daemon')) {
    return (name: 'Flutter daemon (an editor\'s)', fix: editor);
  }
  if (a.contains('tooling-daemon')) {
    return (name: 'Dart tooling daemon (an editor\'s)', fix: editor);
  }
  if (a.contains(' devtools')) {
    return (
      name: 'Dart DevTools',
      fix: 'close DevTools, or stop the editor\'s Flutter session',
    );
  }
  if (a.contains('/app_reels/editor/build/') && a.contains('_app_reels.app')) {
    final app = RegExp(r'/([^/]+)_app_reels\.app').firstMatch(args)?[1];
    return (
      name: 'another BlaqReel render app${app == null ? '' : ' ($app)'}',
      fix: 'another film is drawing: let it finish',
    );
  }
  if (a.contains('xcodebuild') ||
      a.contains('swift-frontend') ||
      a.contains('flutter_tools.snapshot assemble') ||
      a.contains('/clang')) {
    return (
      name: 'a build (Xcode or Flutter)',
      fix: 'let it finish, or stop it',
    );
  }
  if (RegExp(r'/(mds|mds_stores|mdworker\w*)( |$)').hasMatch(a)) {
    return (
      name: 'Spotlight indexing',
      fix:
          'it settles by itself; leaving the app\'s build folders out of '
          'Spotlight helps',
    );
  }
  if (a.contains('webkit.webcontent') || a.contains('helper (renderer)')) {
    return (name: 'a web page in a browser', fix: 'close busy tabs');
  }
  final app = RegExp(r'/([^/]+)\.app/').firstMatch(args)?[1];
  final bin = args.split(' ').first.split('/').last;
  return (name: app ?? bin, fix: 'quit it if it is not needed now');
}

/// How long `ps`'s `etime` is, in words: `6 days`, `2 h`, `35 min`.
String runningFor(String etime) {
  final days = etime.contains('-') ? int.parse(etime.split('-').first) : 0;
  final parts = etime.split('-').last.split(':').map(int.parse).toList();
  final h = parts.length == 3 ? parts[0] : 0;
  final m = parts.length >= 2 ? parts[parts.length - 2] : 0;
  if (days > 0) return '$days day${days == 1 ? '' : 's'}';
  if (h > 0) return '$h h';
  return '${math.max(m, 1)} min';
}

/// What the check found: how much CPU the rest of the Mac uses, in cores,
/// the line past which it is busy, and the processes using the most.
class MachineLoad {
  /// A finding.
  const MachineLoad(this.others, this.limit, this.cores, this.top);

  /// The cores the other processes use together.
  final double others;

  /// How many cores' worth makes the Mac busy.
  final double limit;

  /// The Mac's cores.
  final int cores;

  /// The busiest other processes, most first: what each is, its CPU in
  /// cores, how long it has run, what to do.
  final List<({String name, double cores, String running, String fix})> top;

  /// Whether a render now would be starved.
  bool get busy => others >= limit;

  /// The finding in plain words, for the person: each kind of program
  /// once (with how many there are), then what frees the Mac, each fix
  /// once.
  String get report {
    final b = StringBuffer(
      'This Mac is busy: other programs are using about '
      '${others.toStringAsFixed(1)} of its $cores cores, so a render now '
      'would crawl.\n',
    );
    final kinds = <String, ({int n, double cores, String running})>{};
    for (final p in top) {
      final k = kinds[p.name];
      kinds[p.name] = (
        n: (k?.n ?? 0) + 1,
        cores: (k?.cores ?? 0) + p.cores,
        running: k?.running ?? p.running,
      );
    }
    for (final e in kinds.entries) {
      b.writeln(
        '  ${e.key}${e.value.n > 1 ? ' ×${e.value.n}' : ''}: '
        '${e.value.cores.toStringAsFixed(1)} cores, running '
        '${e.value.running}',
      );
    }
    // The rest, so the lines add up to the total: many small programs
    // can be most of it.
    final named = top.fold(0.0, (a, p) => a + p.cores);
    if (others - named >= 0.1) {
      b.writeln(
        '  everything else together: '
        '${(others - named).toStringAsFixed(1)} cores',
      );
    }
    b.writeln('To free it:');
    for (final fix in {for (final p in top) p.fix}) {
      b.writeln('  - $fix');
    }
    b.write('Free the Mac and run it again, or go on anyway with --busy go.');
    return b.toString();
  }
}

/// How busy this Mac is, from [processes] (all of them, as `ps` lists
/// them), leaving out [self] and its parents and children (this command,
/// the agent that ran it). Busy is other processes using half the
/// [cores] or three cores, whichever is more: a render draws mostly on the
/// GPU now, and renders under a 1-minute load above the core count came
/// out as fast as on a quiet Mac, so only a Mac that is truly full stops.
MachineLoad machineLoad(
  List<LoadProcess> processes, {
  required int self,
  required int cores,
}) {
  final byPid = {for (final p in processes) p.pid: p};
  final mine = <int>{self};
  // Its parents, up to the top.
  for (var p = byPid[self]; p != null && p.parent > 1;) {
    mine.add(p.parent);
    p = byPid[p.parent];
  }
  // Its children, all the way down.
  var grew = true;
  while (grew) {
    grew = false;
    for (final p in processes) {
      if (!mine.contains(p.pid) && mine.contains(p.parent)) {
        mine.add(p.pid);
        grew = true;
      }
    }
  }
  var others = 0.0;
  final top = <({String name, double cores, String running, String fix})>[];
  for (final p in processes) {
    if (mine.contains(p.pid)) continue;
    final what = describeProcess(p.args);
    if (what == null) continue;
    others += p.cpu / 100;
    if (p.cpu >= 10) {
      top.add((
        name: what.name,
        cores: p.cpu / 100,
        running: runningFor(p.running),
        fix: what.fix,
      ));
    }
  }
  top.sort((a, b) => b.cores.compareTo(a.cores));
  return MachineLoad(
    others,
    math.max(3.0, cores * 0.5),
    cores,
    top.take(6).toList(),
  );
}

/// How busy this Mac is now (macOS and Linux: `ps`), or null when it
/// cannot tell.
Future<MachineLoad?> checkMachine() async {
  try {
    final ps = await Process.run('ps', [
      '-A',
      '-o',
      'pid=,ppid=,pcpu=,etime=,args=',
    ]);
    if (ps.exitCode != 0) return null;
    return machineLoad(
      parseLoad('${ps.stdout}'),
      self: pid,
      cores: Platform.numberOfProcessors,
    );
  } on ProcessException {
    return null;
  }
}

/// What macOS's memory pressure [level] means for a build or a render, or
/// null when it is normal (1, or unknown): at 2 (warning) or 4 (critical)
/// the Mac is swapping, and in two timed runs a one-minute build took 4 to
/// 15 minutes. The CPU check above does not see it.
String? memoryNote(int? level) {
  if (level == null || level < 2) return null;
  return 'note: this Mac is short of memory (macOS says '
      '${level >= 4 ? 'critical' : 'warning'}): it is swapping, so a build '
      'or render can take several times as long. Quitting programs that '
      'hold a lot of memory (other dev servers, simulators, browser tabs) '
      'frees it.';
}

/// macOS's memory pressure now (`kern.memorystatus_vm_pressure_level`: 1
/// normal, 2 warning, 4 critical), or null where it cannot tell.
int? memoryPressure() {
  if (!Platform.isMacOS) return null;
  try {
    final r = Process.runSync('sysctl', [
      '-n',
      'kern.memorystatus_vm_pressure_level',
    ]);
    return r.exitCode == 0 ? int.tryParse('${r.stdout}'.trim()) : null;
  } on ProcessException {
    return null;
  }
}

/// Watches macOS's memory pressure while frames are drawn. A check before
/// a render cannot see memory run short halfway: in a timed trial a final
/// drew 526 frames at 34 a second, then the Mac began swapping and the
/// last 398 took 77 s. Every [every] it reads the pressure; the first time
/// it is short it says [memoryNote] through [say] (unless it was short
/// before the frames began, which the start already said) and keeps when,
/// and how many frames were done, so [summary] can say what it cost.
class MemoryWatch {
  /// A watch reading the pressure with [read] (`memoryPressure`), the
  /// frames done with [frames], saying a note with [say].
  MemoryWatch({
    required this.frames,
    required this.say,
    this.rate,
    int? Function()? read,
    this.every = const Duration(seconds: 5),
    DateTime Function()? clock,
  }) : _read = read ?? memoryPressure,
       _clock = clock ?? DateTime.now;

  /// The frames drawn so far.
  final int Function() frames;

  /// Says a line beside the progress.
  final void Function(String text) say;

  /// The frames a second lately (the progress line's), or null.
  final double? Function()? rate;

  /// How often the pressure is read.
  final Duration every;

  final int? Function() _read;
  final DateTime Function() _clock;
  Timer? _timer;
  late DateTime _started;

  /// The worst pressure seen; null while it has never been short.
  int? worst;

  /// The seconds after the start when it was first short.
  double? shortAt;

  /// The frames done when it was first short.
  int framesAt = 0;

  /// The frames a second just before it was short, when known.
  double? rateBefore;

  /// Starts watching; the first reading is taken now.
  void start() {
    _started = _clock();
    final first = _read();
    if (first != null && first >= 2) {
      // Already short: the start said so.
      worst = first;
      shortAt = 0;
    }
    _timer = Timer.periodic(every, (_) => check());
  }

  /// Reads the pressure once (the timer's work; public for tests).
  void check() {
    final level = _read();
    if (level == null || level < 2) return;
    if (worst == null) {
      shortAt = _clock().difference(_started).inMilliseconds / 1000;
      framesAt = frames();
      rateBefore = rate?.call();
      if (memoryNote(level) case final note?) say(note);
    }
    worst = math.max(worst ?? 0, level);
  }

  /// Stops watching.
  void stop() => _timer?.cancel();

  /// What being short of memory cost a render of [total] frames that drew
  /// for [seconds], as a line, or null when it never was.
  String? summary(int total, double seconds) => memorySummary(
    level: worst,
    atSeconds: shortAt,
    framesAt: framesAt,
    frames: total,
    seconds: seconds,
    rateBefore: rateBefore,
  );
}

/// The line after a render that was short of memory: from when, at which
/// [level], and (when it began part-way, at [atSeconds] with [framesAt]
/// drawn) how much slower the [frames] after it drew, the drawing ending
/// [seconds] after the start. The speed before is [rateBefore] (the
/// progress line's, over its last seconds) when known, else the average
/// up to then. Null when the Mac was never short ([level] null).
String? memorySummary({
  required int? level,
  required double? atSeconds,
  required int framesAt,
  required int frames,
  required double seconds,
  double? rateBefore,
}) {
  if (level == null || atSeconds == null) return null;
  final said = level >= 4 ? 'critical' : 'warning';
  const fix =
      'Quit programs that hold a lot of memory (other dev servers, '
      'simulators, browser tabs) and render again for this Mac\'s real speed.';
  final after = frames - framesAt, rest = seconds - atSeconds;
  if (atSeconds < 1 || framesAt <= 0 || after <= 0 || rest <= 0) {
    return '  memory: this Mac was short of memory all through (macOS said '
        '$said), so the speed above is a swapping Mac\'s. $fix';
  }
  final before = rateBefore ?? framesAt / atSeconds, slow = after / rest;
  final m = atSeconds.round();
  final when = '${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')}';
  return '  memory: this Mac ran short of memory $when in (macOS said $said) '
      'with $framesAt of $frames frames drawn; '
      '${slow < before * 0.8 ? 'the rest drew ${(before / slow).toStringAsFixed(1)}× slower '
                '(${_rate(slow)} frames a second against ${_rate(before)})' : 'the rest drew at about the same speed'}. $fix';
}

String _rate(double r) => r.toStringAsFixed(r < 10 ? 1 : 0);
