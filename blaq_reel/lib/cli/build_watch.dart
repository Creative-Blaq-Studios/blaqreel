// The build's watchdog: a Mac build that does nothing (no CPU spent by any
// of its processes, Xcode's and Flutter's tools included, and no line
// printed) for [BuildWatch.defaultStall] is stuck, not slow. It is stopped,
// whole, and the caller builds once more. A build of the app once sat 45
// minutes in Flutter's icon-font step at no CPU at all.
import 'dart:async';
import 'dart:io';

/// What `ps -A -o pid=,ppid=,time=` lists, read: each process's parent
/// and the CPU time it has used, in seconds.
Map<int, ({int parent, double cpu})> parseProcesses(String ps) {
  final out = <int, ({int parent, double cpu})>{};
  for (final line in ps.split('\n')) {
    final parts = line.trim().split(RegExp(r'\s+'));
    if (parts.length < 3) continue;
    final pid = int.tryParse(parts[0]), parent = int.tryParse(parts[1]);
    final cpu = cpuSeconds(parts[2]);
    if (pid == null || parent == null || cpu == null) continue;
    out[pid] = (parent: parent, cpu: cpu);
  }
  return out;
}

/// `ps`'s CPU time (`12.34`, `3:12.34`, `1:03:12`, `2-01:03:12`) in
/// seconds, or null.
double? cpuSeconds(String time) {
  var days = 0;
  var t = time;
  if (t.contains('-')) {
    days = int.tryParse(t.substring(0, t.indexOf('-'))) ?? 0;
    t = t.substring(t.indexOf('-') + 1);
  }
  final parts = t.split(':').reversed.toList();
  var seconds = 0.0;
  var scale = 1.0;
  for (final p in parts) {
    final v = double.tryParse(p);
    if (v == null) return null;
    seconds += v * scale;
    scale *= 60;
  }
  return seconds + days * 86400;
}

/// [root] and every process below it in [processes].
Set<int> treeOf(Map<int, ({int parent, double cpu})> processes, int root) {
  final tree = <int>{root};
  var grew = true;
  while (grew) {
    grew = false;
    for (final e in processes.entries) {
      if (!tree.contains(e.key) && tree.contains(e.value.parent)) {
        tree.add(e.key);
        grew = true;
      }
    }
  }
  return tree;
}

/// The CPU time [root]'s whole tree has used, in seconds.
double treeCpu(Map<int, ({int parent, double cpu})> processes, int root) {
  var sum = 0.0;
  for (final pid in treeOf(processes, root)) {
    sum += processes[pid]?.cpu ?? 0;
  }
  return sum;
}

/// Watches the build process [process] for a hang: every [every], the CPU
/// its tree has used; a line of its output (told by [heard]) counts too.
/// When neither has moved for [stall], [hung] completes with a line on
/// where it stood.
class BuildWatch {
  /// Starts watching [process].
  BuildWatch(
    this.process, {
    this.stall = defaultStall,
    this.every = const Duration(seconds: 20),
  }) {
    _timer = Timer.periodic(every, (_) => _look());
  }

  /// How long a build may do nothing before it is taken as stuck.
  static const defaultStall = Duration(minutes: 5);

  /// The build.
  final Process process;

  /// How long it may do nothing.
  final Duration stall;

  /// How often it is looked at.
  final Duration every;

  late final Timer _timer;
  final _hung = Completer<String>();
  var _cpu = -1.0;
  var _moved = DateTime.now();
  var _last = '';

  /// Completes, with the last thing the build said, when it is stuck.
  Future<String> get hung => _hung.future;

  /// A line the build printed: it is doing something.
  void heard(String line) {
    _moved = DateTime.now();
    if (line.trim().isNotEmpty) _last = line.trim();
  }

  /// Every process now, from `ps`; null where there is no `ps` (a slim
  /// Linux container) or it fails. Then only the build's output says it is
  /// moving, and stopping it stops the build alone.
  static Future<Map<int, ({int parent, double cpu})>?> _processes() async {
    try {
      final ps = await Process.run('ps', ['-A', '-o', 'pid=,ppid=,time=']);
      if (ps.exitCode != 0) return null;
      return parseProcesses('${ps.stdout}');
    } on ProcessException {
      return null;
    }
  }

  Future<void> _look() async {
    if (_hung.isCompleted) return;
    final processes = await _processes();
    final cpu = processes == null ? _cpu : treeCpu(processes, process.pid);
    if (cpu > _cpu + 0.5) {
      _cpu = cpu;
      _moved = DateTime.now();
    }
    if (DateTime.now().difference(_moved) >= stall && !_hung.isCompleted) {
      _hung.complete(_last);
    }
  }

  /// Stops the build and everything it started: asked first, then made.
  Future<void> stop() async {
    _timer.cancel();
    final processes = await _processes();
    final tree = processes == null
        ? [process.pid]
        : treeOf(processes, process.pid);
    for (final pid in tree) {
      Process.killPid(pid);
    }
    await Future<void>.delayed(const Duration(seconds: 3));
    for (final pid in tree) {
      Process.killPid(pid, ProcessSignal.sigkill);
    }
  }

  /// Stops watching (the build ended by itself).
  void done() => _timer.cancel();
}
