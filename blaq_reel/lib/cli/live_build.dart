import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'project.dart';

/// What an app's `app_reels/live.dart` holds: the live preview's whole entry.
String liveEntry({required bool kit}) =>
    '''
// The studio's live preview of this app's reels: `dart run blaq_reel studio`
// builds this for the web and draws it in the editor. Outside test/ and
// lib/, so neither the app nor `flutter test` picks it up.
import 'package:blaq_reel/live.dart';

import 'host.dart';
${kit ? "import 'kit.dart';\n" : ''}
void main() => blaqReelLive(host: host${kit ? ', kit: kit' : ''});
''';

/// The studio's live preview: the app's `app_reels/live.dart` built for the
/// web into `<out>/studio/live/`, which the studio serves at `/live/` and
/// the editor shows in place of rendered frames. The real reel, drawn by
/// the browser at the speed the editor plays it.
///
/// It is built in profile mode: a release build renames the app's widget
/// classes, and a lift finds its part by the widget's name. A build goes to
/// a folder of its own and replaces the last one only once it is whole, so
/// the editor keeps the last build while the next is made.
class LiveBuild {
  /// The app.
  final Project project;

  /// A build of [project]'s live preview.
  LiveBuild(this.project);

  /// `off` (the app cannot have one: [error] says why), `building`, `ready`
  /// or `failed`.
  String state = 'off';

  /// Why it is off, or what the last build said when it failed.
  String? error;

  /// Counts the builds made: the editor reloads the preview when it moves.
  int build = 0;

  /// How long the last build took.
  double? seconds;

  Process? _process;
  var _again = false;

  /// Where the build is served from.
  String get dir => '${project.out}/studio/live';

  String get _entry => '${project.reels}/live.dart';

  /// Whether a build is there to show (the last one, while the next is made).
  bool get ready => build > 0 || Directory(dir).existsSync();

  /// Why the app cannot have a live preview, or null when it can: it needs
  /// the web platform and a host, and gets `app_reels/live.dart` written
  /// for it when it has none.
  String? prepare() {
    if (!Directory('${project.root.path}/web').existsSync()) {
      return 'The app has no web platform. Add it with '
          '`flutter create --platforms web .` for the live preview.';
    }
    if (!File('${project.reels}/host.dart').existsSync()) {
      return 'There is no app_reels/host.dart.';
    }
    final entry = File(_entry);
    if (!entry.existsSync()) {
      entry.writeAsStringSync(
        liveEntry(kit: File('${project.reels}/kit.dart').existsSync()),
      );
    }
    return null;
  }

  /// Builds it, or builds it again once the build under way is done. At
  /// the studio's start ([ifStale]) a build newer than every source it was
  /// made from is kept as it is.
  Future<void> start({bool ifStale = false}) async {
    if (_process != null) {
      _again = true;
      return;
    }
    final why = prepare();
    if (why != null) {
      state = 'off';
      error = why;
      return;
    }
    if (ifStale && _fresh()) {
      state = 'ready';
      build++;
      stdout.writeln('studio: live preview is up to date');
      return;
    }
    do {
      _again = false;
      await _once();
    } while (_again);
  }

  Future<void> _once() async {
    state = 'building';
    final next = '$dir-next';
    final watch = Stopwatch()..start();
    final log = StringBuffer();
    try {
      final p = _process =
          await Process.start(Platform.environment['FLUTTER'] ?? 'flutter', [
            'build',
            'web',
            '--profile',
            '-t',
            'app_reels/live.dart',
            '-o',
            next,
            '--base-href',
            '/live/',
            '--no-web-resources-cdn',
            '--no-tree-shake-icons',
          ], workingDirectory: project.root.path);
      await Future.wait([
        p.stdout.transform(utf8.decoder).forEach(log.write),
        p.stderr.transform(utf8.decoder).forEach(log.write),
      ]);
      final code = await p.exitCode;
      if (code != 0) {
        state = 'failed';
        error = _why(log.toString());
        stdout.writeln('studio: the live preview did not build:\n$error');
        return;
      }
      final old = Directory(dir);
      if (old.existsSync()) old.deleteSync(recursive: true);
      Directory(next).renameSync(dir);
      File('$dir/.built').writeAsStringSync(DateTime.now().toIso8601String());
      build++;
      seconds = watch.elapsedMilliseconds / 1000;
      state = 'ready';
      error = null;
      stdout.writeln(
        'studio: live preview built in ${seconds!.toStringAsFixed(0)} s',
      );
    } on Object catch (e) {
      state = 'failed';
      error = '$e';
    } finally {
      _process = null;
    }
  }

  /// Whether the last build is newer than every Dart file it was made from:
  /// the app's `lib/` and `app_reels/`, the packages it resolves from local
  /// folders (BlaqReel's own, by path), and its lockfile.
  bool _fresh() {
    final stamp = File('$dir/.built');
    if (!stamp.existsSync()) return false;
    final built = stamp.lastModifiedSync();
    bool newer(FileSystemEntity f) => f.statSync().modified.isAfter(built);
    final lock = File('${project.root.path}/pubspec.lock');
    if (lock.existsSync() && newer(lock)) return false;
    for (final root in _sources()) {
      final d = Directory(root);
      if (!d.existsSync()) continue;
      for (final f in d.listSync(recursive: true, followLinks: false)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        // Not built into the preview: the build's own output, and the
        // studio's command-line code.
        if (f.path.contains('/out/') ||
            f.path.contains('/build/') ||
            f.path.contains('/app_reels/editor/') ||
            f.path.contains('/lib/cli/')) {
          continue;
        }
        if (newer(f)) return false;
      }
    }
    return true;
  }

  /// Where the preview's Dart comes from, beside the pub cache's packages,
  /// which do not change under it.
  List<String> _sources() {
    final out = ['${project.root.path}/lib', project.reels];
    for (final root in LiveFiles(project).roots) {
      // Pub's cache and the Flutter SDK's own packages never change under it.
      if (root.contains('/.pub-cache/') ||
          File('$root/../../bin/flutter').existsSync()) {
        continue;
      }
      if (Directory('$root/lib').existsSync() &&
          File('$root/pubspec.yaml').existsSync()) {
        out.add('$root/lib');
      }
    }
    return out;
  }

  /// The compiler's errors from a failed build's log, or its last lines.
  static String _why(String log) {
    final lines = log
        .split('\n')
        .where((l) => l.trim().isNotEmpty && !l.startsWith('#'))
        .toList();
    final errors = [
      for (var i = 0; i < lines.length; i++)
        if (lines[i].contains('Error:') ||
            lines[i].contains('error:') ||
            lines[i].contains(' - dart:'))
          lines[i].trim(),
    ];
    final shown = errors.isNotEmpty
        ? errors
        : lines.sublist(lines.length > 12 ? lines.length - 12 : 0);
    return shown.take(16).join('\n');
  }

  /// Stops a build under way.
  void stop() => _process?.kill();

  /// For the editor: whether there is a preview to show, and which build.
  Map<String, Object?> toJson() => {
    'state': state,
    'ready': ready,
    'build': build,
    'error': error,
    'seconds': seconds,
    'root': project.root.path,
  };
}

/// What `/api/fs` may read: the app's workspace (the folder whose
/// `.dart_tool/package_config.json` the app resolves with) and every
/// package it resolves, so the live preview reads the files a test would.
/// Read-only, and the studio listens only on this machine.
class LiveFiles {
  /// The roots for [project].
  LiveFiles(Project project) : roots = _roots(project.root);

  /// The folders a path must be inside.
  final List<String> roots;

  static List<String> _roots(Directory app) {
    var dir = app.absolute;
    for (var up = 0; up < 8; up++) {
      final config = File('${dir.path}/.dart_tool/package_config.json');
      if (config.existsSync()) {
        final out = <String>{_real(dir.path)};
        try {
          final json = jsonDecode(config.readAsStringSync());
          for (final p in (json as Map)['packages'] as List) {
            final uri = config.uri.resolve('${(p as Map)['rootUri']}/');
            if (uri.scheme == 'file') out.add(_real(uri.toFilePath()));
          }
        } on Object {
          // The workspace alone.
        }
        return out.toList();
      }
      if (dir.parent.path == dir.path) break;
      dir = dir.parent;
    }
    return [_real(app.path)];
  }

  static String _real(String path) {
    try {
      return Directory(path).resolveSymbolicLinksSync();
    } on FileSystemException {
      return Directory(path).absolute.path;
    }
  }

  /// [path] resolved, when it is inside a root; null when it may not be read.
  String? allowed(String path) {
    if (!path.startsWith('/')) return null;
    String real;
    try {
      real = FileSystemEntity.isDirectorySync(path)
          ? Directory(path).resolveSymbolicLinksSync()
          : File(path).resolveSymbolicLinksSync();
    } on FileSystemException {
      // Not there: allowed to say so when its folder is inside a root.
      real = File(path).absolute.path;
    }
    for (final r in roots) {
      if (real == r || real.startsWith(r.endsWith('/') ? r : '$r/')) {
        return real;
      }
    }
    return null;
  }

  /// Answers `/api/fs?p=…` (the file's bytes), `&type=1` (`file`,
  /// `directory` or `missing`) or `&list=1` (a folder's entries).
  Future<void> handle(HttpRequest req) async {
    final q = req.uri.queryParameters;
    final res = req.response;
    res.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
    final path = allowed(q['p'] ?? '');
    if (path == null) {
      res.statusCode = HttpStatus.forbidden;
      await res.close();
      return;
    }
    if (q['type'] != null) {
      res.headers.contentType = ContentType.text;
      res.write(switch (FileSystemEntity.typeSync(path)) {
        FileSystemEntityType.directory => 'directory',
        FileSystemEntityType.file => 'file',
        _ => 'missing',
      });
    } else if (q['list'] != null) {
      final d = Directory(path);
      if (!d.existsSync()) {
        // Not there: an answer, not an error, so the page's console stays quiet.
        res.statusCode = HttpStatus.noContent;
      } else {
        res.headers.contentType = ContentType.json;
        final names = [
          for (final e in d.listSync())
            {
              'name': e.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
              'dir': e is Directory,
            },
        ]..sort((a, b) => '${a['name']}'.compareTo('${b['name']}'));
        res.write(jsonEncode(names));
      }
    } else {
      final f = File(path);
      if (!f.existsSync()) {
        // Not there: an answer, not an error, so the page's console stays quiet.
        res.statusCode = HttpStatus.noContent;
      } else {
        res.headers.contentType = ContentType.binary;
        res.contentLength = f.lengthSync();
        await res.addStream(f.openRead());
      }
    }
    await res.close();
  }
}
