// One Mac build of an app at a time. A first film starts `build` while the
// questions are asked and again after the host and kit; on a busy Mac the
// first was still running when the second began, two builds fought over
// one package, and each took minutes longer. The second now waits for the
// first and builds only if the first left something out.
import 'dart:async';
import 'dart:io';

import '../src/export/warm.dart' show processAlive;

/// A lock on one app's Mac build, in [path]: a folder made with `mkdir`
/// (which fails when it is there), holding the builder's process id so a
/// build that was stopped does not hold it for ever.
class BuildLock {
  BuildLock._(this.path);

  /// The lock's folder.
  final String path;

  StreamSubscription<ProcessSignal>? _sigint, _sigterm;
  Process? _build;
  bool _held = true;

  /// The lock for the app at [root]'s build in [mode]:
  /// `app_reels/out/build/.building-<mode>`.
  static String pathFor(String root, String mode) =>
      '$root/app_reels/out/build/.building-$mode';

  /// Takes the lock at [path], waiting while a live build holds it; a
  /// holder that is gone (stopped by a signal, or crashed) is taken over.
  /// [waiting] hears at once, then every 30 s, that it waits.
  static Future<BuildLock> take(
    String path, {
    void Function(String message)? waiting,
    Duration poll = const Duration(milliseconds: 500),
  }) async {
    Directory(path).parent.createSync(recursive: true);
    final watch = Stopwatch()..start();
    Duration? told;
    while ((await Process.run('mkdir', [path])).exitCode != 0) {
      final holder = holderOf(path);
      if (holder == null ? _ageOf(path) > _settle : !_alive(holder)) {
        try {
          Directory(path).deleteSync(recursive: true);
        } on FileSystemException {
          // Taken over by another.
        }
        continue;
      }
      if (told == null || watch.elapsed - told >= const Duration(seconds: 30)) {
        told = watch.elapsed;
        final secs = watch.elapsed.inSeconds;
        waiting?.call(
          'waiting for the build already running'
          '${holder == null ? '' : ' (process $holder)'}'
          '${secs > 0 ? ': ${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')} so far' : ''}',
        );
      }
      await Future<void>.delayed(poll);
    }
    File('$path/pid').writeAsStringSync('$pid\n');
    final lock = BuildLock._(path);
    if (!Platform.isWindows) {
      lock._sigint = ProcessSignal.sigint.watch().listen(lock._bail);
      lock._sigterm = ProcessSignal.sigterm.watch().listen(lock._bail);
    }
    return lock;
  }

  /// Waits while a live build holds the lock at [path] (one that is gone
  /// does not count), without taking it: what uses a build waits for the
  /// one being made. [waiting] hears at once, then every 30 s.
  static Future<void> waitWhileHeld(
    String path, {
    void Function(String message)? waiting,
    Duration poll = const Duration(milliseconds: 500),
  }) async {
    final watch = Stopwatch()..start();
    Duration? told;
    while (Directory(path).existsSync()) {
      final holder = holderOf(path);
      if (holder == pid) return;
      if (holder == null ? _ageOf(path) > _settle : !_alive(holder)) return;
      if (told == null || watch.elapsed - told >= const Duration(seconds: 30)) {
        told = watch.elapsed;
        final secs = watch.elapsed.inSeconds;
        waiting?.call(
          'waiting for the build already running'
          '${holder == null ? '' : ' (process $holder)'}'
          '${secs > 0 ? ': ${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')} so far' : ''}',
        );
      }
      await Future<void>.delayed(poll);
    }
  }

  /// A lock with no process id yet is a builder between `mkdir` and its
  /// write: given this long before it counts as left behind.
  static const _settle = Duration(seconds: 5);

  /// The process id in the lock at [path], or null.
  static int? holderOf(String path) {
    try {
      return int.tryParse(File('$path/pid').readAsStringSync().trim());
    } on FileSystemException {
      return null;
    }
  }

  static Duration _ageOf(String path) {
    try {
      return DateTime.now().difference(Directory(path).statSync().modified);
    } on FileSystemException {
      return Duration.zero;
    }
  }

  static bool _alive(int id) => processAlive(id);

  /// The build process this lock's holder runs now: stopped, with its
  /// children (`xcodebuild` and the rest), when the holder is.
  set build(Process? p) => _build = p;

  void _bail(ProcessSignal s) {
    final b = _build;
    if (b != null) killTree(b.pid);
    release();
    exit(s == ProcessSignal.sigint ? 130 : 143);
  }

  /// Lets the lock go (safe to call twice).
  void release() {
    if (!_held) return;
    _held = false;
    unawaited(_sigint?.cancel());
    unawaited(_sigterm?.cancel());
    try {
      Directory(path).deleteSync(recursive: true);
    } on FileSystemException {
      // Already gone.
    }
  }
}

/// Stops [id] and every process under it, children first: a `flutter
/// build` left running after its command was stopped kept `xcodebuild`
/// building beside the next build.
void killTree(int id) {
  for (final child in _childrenOf(id)) {
    killTree(child);
  }
  Process.killPid(id, ProcessSignal.sigterm);
}

/// The processes [id] started: from `pgrep`, or on Linux with none (a slim
/// container) from each process's parent in `/proc`.
List<int> _childrenOf(int id) {
  try {
    final kids = Process.runSync('pgrep', ['-P', '$id']).stdout as String;
    return [for (final k in kids.split('\n')) ?int.tryParse(k.trim())];
  } on ProcessException {
    if (!Platform.isLinux) return const [];
    final out = <int>[];
    for (final e in Directory('/proc').listSync()) {
      final pid = int.tryParse(
        e.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
      );
      if (pid == null) continue;
      try {
        final stat = File('/proc/$pid/stat').readAsStringSync();
        // pid (name) state ppid ...: the name may hold spaces, so read
        // after its closing bracket.
        final rest = stat.substring(stat.lastIndexOf(')') + 2).split(' ');
        if (int.tryParse(rest[1]) == id) out.add(pid);
      } on FileSystemException {
        // Gone since the listing.
      }
    }
    return out;
  }
}
