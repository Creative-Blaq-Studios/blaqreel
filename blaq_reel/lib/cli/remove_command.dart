// `blaq_reel remove`: everything BlaqReel added to an app, taken back out.
// app_reels/ (films, sketches, music, renders, the editor package), the
// blaq_reel dependency in the app's pubspec, its overrides, BlaqReel's
// lines in .gitignore, and the render app still running for it. The app is
// left as it was before BlaqReel; ~/.blaqreel, which every app shares, is
// not touched.
import 'dart:io';

import 'package:args/command_runner.dart';

import '../src/export/warm.dart';
import 'build_lock.dart' show killTree;
import 'categories.dart';
import 'files.dart' show readableSize;
import 'project.dart';

/// [pubspec] without its [name] entry (in `dependencies`,
/// `dev_dependencies` or `dependency_overrides`, with any lines indented
/// under it), or null when it has none.
String? withoutDependency(String pubspec, String name) {
  final lines = pubspec.split('\n');
  final out = <String>[];
  var section = '';
  var removed = false;
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final top = RegExp(r'^([A-Za-z_][\w-]*):').firstMatch(line);
    if (top != null) section = top.group(1)!;
    final m = RegExp('^(\\s+)$name:').firstMatch(line);
    if (m != null &&
        const {
          'dependencies',
          'dev_dependencies',
          'dependency_overrides',
        }.contains(section)) {
      final indent = m.group(1)!.length;
      // Its own lines go with it: everything indented further, up to the
      // next line that is not.
      while (i + 1 < lines.length) {
        final next = lines[i + 1];
        final lead = next.length - next.trimLeft().length;
        if (next.trim().isEmpty || lead <= indent) break;
        i++;
      }
      removed = true;
      continue;
    }
    out.add(line);
  }
  return removed ? out.join('\n') : null;
}

/// Whether [yaml] holds nothing but empty sections and remarks once
/// BlaqReel's entry is out: an overrides file BlaqReel alone needed.
bool isEmptyYaml(String yaml) {
  for (final line in yaml.split('\n')) {
    final t = line.trim();
    if (t.isEmpty || t.startsWith('#')) continue;
    if (RegExp(r'^[A-Za-z_][\w-]*:\s*$').hasMatch(line)) continue;
    return false;
  }
  return true;
}

/// [gitignore] without BlaqReel's lines (its `# BlaqReel` remark and every
/// `app_reels/` path), or null when it has none.
String? withoutIgnores(String gitignore) {
  final lines = gitignore.split('\n');
  final out = <String>[];
  var removed = false;
  for (final line in lines) {
    final t = line.trim();
    if (t.toLowerCase().startsWith('# blaqreel') ||
        t.startsWith('app_reels/') ||
        t.startsWith('/app_reels/')) {
      removed = true;
      continue;
    }
    out.add(line);
  }
  if (!removed) return null;
  // No run of blank lines left where the block was.
  final text = out.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return text.endsWith('\n\n') ? '${text.trimRight()}\n' : text;
}

/// What a film's own files are, kept by `--keep-films`: the brief, the
/// scripts, the screen sketches, the copy and the music.
bool isFilmFile(String relative) =>
    RegExp(r'^brief[^/]*\.md$').hasMatch(relative) ||
    relative.startsWith('shots/') ||
    relative.startsWith('music/') ||
    relative == 'screens.json' ||
    relative == 'copy.md';

/// `blaq_reel remove`.
class RemoveCommand extends Command<int> {
  /// The command.
  RemoveCommand() {
    argParser
      ..addFlag(
        'dry-run',
        negatable: false,
        help: 'List what would go; remove nothing.',
      )
      ..addFlag(
        'yes',
        abbr: 'y',
        negatable: false,
        help: 'Remove it without asking.',
      )
      ..addFlag(
        'keep-films',
        negatable: false,
        help:
            'Keep the films\' own files in app_reels/ (the brief, the '
            'scripts, the screen sketches, the copy, the music); remove the '
            'rest.',
      )
      ..addFlag(
        'pub',
        defaultsTo: true,
        help: 'Run `flutter pub get` after (--no-pub leaves it to you).',
      );
  }

  @override
  String get category => tidyCategory;

  @override
  String get name => 'remove';

  @override
  String get description =>
      'Take BlaqReel back out of the app: app_reels/ (films, sketches, '
      'music, renders, the editor package), the blaq_reel dependency and '
      'its overrides, BlaqReel\'s .gitignore lines, and the render app still '
      'running for it. Lists it all and asks first.';

  @override
  Future<int> run() async {
    final r = argResults!;
    final project = Project.find();
    final root = project.root.path;
    final reels = Directory(project.reels);
    final keepFilms = r['keep-films'] as bool;

    // What goes.
    final files = <String>[];
    var bytes = 0;
    if (reels.existsSync()) {
      for (final e in reels.listSync(recursive: true, followLinks: false)) {
        if (e is! File) continue;
        final rel = e.path.substring(reels.path.length + 1);
        if (keepFilms && isFilmFile(rel)) continue;
        files.add(e.path);
        bytes += e.lengthSync();
      }
    }
    final edits = <String, String?>{};
    final pubspec = File('$root/pubspec.yaml');
    if (pubspec.existsSync()) {
      final w = withoutDependency(pubspec.readAsStringSync(), 'blaq_reel');
      if (w != null) edits[pubspec.path] = w;
    }
    for (final dir in {root, ?_workspaceRoot(root)}) {
      final o = File('$dir/pubspec_overrides.yaml');
      if (!o.existsSync()) continue;
      final w = withoutDependency(o.readAsStringSync(), 'blaq_reel');
      if (w != null) edits[o.path] = isEmptyYaml(w) ? null : w;
    }
    final ignore = File('$root/.gitignore');
    if (ignore.existsSync()) {
      final w = withoutIgnores(ignore.readAsStringSync());
      if (w != null) edits[ignore.path] = w;
    }
    final warm = Directory('${project.reels}/out/warm');
    final states = warm.existsSync()
        ? [
            for (final f in warm.listSync())
              if (f is File && f.path.endsWith('.json')) f.path,
          ]
        : const <String>[];

    if (files.isEmpty && edits.isEmpty && !reels.existsSync()) {
      stdout.writeln('BlaqReel is not in $root: nothing to remove.');
      return 0;
    }
    String rel(String p) =>
        p.startsWith('$root/') ? p.substring(root.length + 1) : p;
    stdout.writeln('In $root, BlaqReel would take out:');
    if (reels.existsSync()) {
      stdout.writeln(
        keepFilms
            ? '  app_reels/ but the films\' own files: ${files.length} files, '
                  '${readableSize(bytes)}'
            : '  app_reels/: ${files.length} files, ${readableSize(bytes)} '
                  '(its films, sketches, music, renders and the editor package)',
      );
    }
    for (final e in edits.entries) {
      stdout.writeln(
        e.value == null
            ? '  ${rel(e.key)}: the whole file (it held BlaqReel\'s override '
                  'alone)'
            : '  ${rel(e.key)}: ${e.key.endsWith('.gitignore') ? 'BlaqReel\'s lines' : 'the blaq_reel dependency'}',
      );
    }
    if (states.isNotEmpty) {
      stdout.writeln('  the render app still running for it');
    }
    stdout.writeln(
      'Not touched: ~/.blaqreel (BlaqReel\'s skill and tools, shared by '
      'every app). Files git tracks come back with `git checkout`; files it '
      'does not are gone for good.',
    );
    if (r['dry-run'] as bool) return 0;
    if (!(r['yes'] as bool)) {
      if (!stdin.hasTerminal) {
        stdout.writeln('Run it again with --yes to remove it.');
        return 1;
      }
      stdout.write('Remove all of that? Type yes: ');
      if (stdin.readLineSync()?.trim().toLowerCase() != 'yes') {
        stdout.writeln('Nothing removed.');
        return 1;
      }
    }

    for (final s in states) {
      WarmApp.stop(s);
    }
    // A build or a render of this app still running would write on into
    // the folder about to go: stop each, with what it started.
    final stopped = stopRunningFrom(
      '${Directory(root).absolute.path}/app_reels/',
    );
    if (stopped > 0) {
      stdout.writeln(
        'Stopped $stopped BlaqReel build or render '
        'process${stopped == 1 ? '' : 'es'} of this app.',
      );
    }
    if (keepFilms) {
      for (final f in files) {
        File(f).deleteSync();
      }
      _pruneEmpty(reels);
    } else if (reels.existsSync()) {
      reels.deleteSync(recursive: true);
    }
    for (final e in edits.entries) {
      if (e.value == null) {
        File(e.key).deleteSync();
      } else {
        File(e.key).writeAsStringSync(e.value!);
      }
    }
    stdout.writeln('Removed.');
    if (r['pub'] as bool && edits.keys.any((k) => k.endsWith('.yaml'))) {
      final at = _workspaceRoot(root) ?? root;
      stdout.writeln('flutter pub get (in ${rel(at).isEmpty ? '.' : at})…');
      final p = await Process.run('flutter', [
        'pub',
        'get',
      ], workingDirectory: at);
      if (p.exitCode != 0) {
        stderr.writeln('${p.stdout}${p.stderr}'.trim());
        stdout.writeln('Run `flutter pub get` yourself to finish.');
        return 1;
      }
    }
    return 0;
  }
}

/// The pub workspace's root above [app], when the app is in one.
String? _workspaceRoot(String app) {
  var d = Directory(app).parent;
  for (var i = 0; i < 6; i++) {
    final p = File('${d.path}/pubspec.yaml');
    if (p.existsSync() &&
        RegExp(
          r'^workspace:',
          multiLine: true,
        ).hasMatch(p.readAsStringSync())) {
      return d.path;
    }
    if (d.parent.path == d.path) break;
    d = d.parent;
  }
  return null;
}

/// Removes the empty folders under [dir], and [dir] itself if empty.
void _pruneEmpty(Directory dir) {
  if (!dir.existsSync()) return;
  for (final e in dir.listSync()) {
    if (e is Directory) _pruneEmpty(e);
  }
  if (dir.listSync().isEmpty) dir.deleteSync();
}

/// Stops every process whose command line holds [path] (a build's
/// `flutter` and `xcodebuild`, a render app), with what each started; this
/// command's own process is left. Returns how many it stopped.
int stopRunningFrom(String path) {
  final r = Process.runSync('pgrep', ['-f', path]);
  var n = 0;
  for (final l in '${r.stdout}'.split('\n')) {
    final id = int.tryParse(l.trim());
    if (id == null || id == pid) continue;
    killTree(id);
    n++;
  }
  return n;
}
