// Chrome's profile for the browser lane, kept between renders so Chrome
// starts warm: what it compiled last time (the page's JavaScript, CanvasKit's
// WebAssembly, the 3D shaders on the GPU) is still there.
import 'dart:async';
import 'dart:io';

/// The folder Chrome keeps its profile in for one render, and the hold on
/// it.
///
/// A fresh profile is a new temporary folder every time, so Chrome
/// compiles the page and the GPU's shaders again on every render. A kept
/// one lives beside the web build (`<editor>/build/chrome_profile`) and is
/// used again by the next render of the same app, together with the port
/// the page was served on, since Chrome files what it compiled by the
/// page's address.
///
/// Two Chromes cannot share a profile: the second hands its work to the
/// first and quits. So a kept profile is held with a lock file for the
/// whole render, and released only once its Chrome has gone. A render that
/// finds it held (another render of the same app), or still open in a
/// Chrome an earlier render left running, uses a fresh one and says why.
class ChromeProfile {
  ChromeProfile._(this.path, {this.lock, this.why});

  /// A profile for a render of the app whose web build is under
  /// [editorFolder] (`app_reels/editor`): the kept one unless [fresh], or
  /// unless it is in use.
  factory ChromeProfile.open(String editorFolder, {bool fresh = false}) {
    if (fresh) return ChromeProfile._temp('asked for a fresh profile');
    final dir = Directory('$editorFolder/build/chrome_profile');
    RandomAccessFile? held;
    try {
      dir.createSync(recursive: true);
      held = File('${dir.path}.lock').openSync(mode: FileMode.write);
      held.lockSync(FileLock.exclusive);
    } on FileSystemException {
      held?.closeSync();
      return ChromeProfile._temp('another render of this app is using it');
    }
    if (chromeHolding(dir.path) case final pid?) {
      held
        ..unlockSync()
        ..closeSync();
      return ChromeProfile._temp(
        'a Chrome an earlier render left running (pid $pid) still has it',
      );
    }
    return ChromeProfile._(dir.path, lock: held);
  }

  factory ChromeProfile._temp(String why) => ChromeProfile._(
    Directory.systemTemp.createTempSync('blaq_reel_chrome').path,
    why: why,
  );

  /// The profile's folder, for Chrome's `--user-data-dir`.
  final String path;

  /// The lock file held while a kept profile is in use; null for a fresh
  /// one.
  final RandomAccessFile? lock;

  /// Why the profile is a fresh one; null when it is the kept one.
  final String? why;

  /// Whether this is the kept profile.
  bool get kept => lock != null;

  File get _portFile => File('$path/blaq_reel_port');

  /// The port the page was last served on with this profile, to serve it
  /// on again; null for a fresh profile or a first render.
  int? get port {
    if (!kept) return null;
    try {
      return int.tryParse(_portFile.readAsStringSync().trim());
    } on FileSystemException {
      return null;
    }
  }

  /// Notes [port] for the next render.
  set port(int? port) {
    if (!kept || port == null) return;
    try {
      _portFile.writeAsStringSync('$port');
    } on FileSystemException {
      // Next time takes any port: Chrome compiles again, nothing breaks.
    }
  }

  /// Lets the profile go once [chrome] has quit (forced after [wait]): a
  /// kept one is unlocked for the next render, a fresh one deleted.
  Future<void> release(
    Process? chrome, {
    Duration wait = const Duration(seconds: 5),
  }) async {
    if (chrome != null) {
      final gone = await chrome.exitCode
          .then((_) => true)
          .timeout(wait, onTimeout: () => false);
      if (!gone) {
        chrome.kill(ProcessSignal.sigkill);
        await chrome.exitCode.timeout(wait, onTimeout: () => -1);
      }
    }
    final held = lock;
    if (held != null) {
      try {
        held
          ..unlockSync()
          ..closeSync();
      } on FileSystemException {
        // Closed with the process anyway.
      }
      return;
    }
    try {
      Directory(path).deleteSync(recursive: true);
    } on FileSystemException {
      // Chrome still letting go of it: the system's temp folder clears.
    }
  }
}

/// The process id of a Chrome that still has the profile in [folder] open,
/// read from Chrome's own `SingletonLock` (a link to `<host>-<pid>`), or
/// null when none does: no lock, one left by a Chrome that has gone, or a
/// system (Windows) where Chrome keeps no such link.
int? chromeHolding(String folder) {
  final String target;
  try {
    target = Link('$folder/SingletonLock').targetSync();
  } on FileSystemException {
    return null;
  }
  final pid = int.tryParse(target.split('-').last);
  if (pid == null || pid <= 0 || Platform.isWindows) return null;
  final probe = Process.runSync('kill', ['-0', '$pid']);
  return probe.exitCode == 0 ? pid : null;
}
