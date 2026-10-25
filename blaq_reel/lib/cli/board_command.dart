// `blaq_reel storyboard <film>.reel`: the film's storyboard, written from
// its script alone into one page in `app_reels/out/board/`. Nothing is
// built or launched, so it takes a moment: write it, show it to the
// person, change the script from their notes, write it again.
import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';

import '../src/board/board.dart';
import '../src/board/board_page.dart';
import 'files.dart';
import 'mac_app.dart' show appRootOf;

/// Writes the storyboard of the `.reel` named in [r] and says where;
/// opens it with `--open`.
Future<int> storyboardSceneScript(ArgResults r, String usage) async {
  if (r.rest.isEmpty) throw UsageException('Name a .reel.', usage);
  final script = File(r.rest.first).absolute;
  if (!script.existsSync()) {
    throw UsageException('No script at ${script.path}.', usage);
  }
  final root = appRootOf(script.path, Directory.current.path);
  final Map<String, Object?>? screens;
  try {
    screens = _screens(root);
  } on FormatException catch (e) {
    stderr.writeln('app_reels/screens.json: ${e.message}');
    return 1;
  }
  final Board board;
  try {
    board = boardOf(script.readAsStringSync(), screens: screens);
  } on FormatException catch (e) {
    stderr.writeln('${script.path}: ${e.message}');
    return 1;
  }
  final out = r['out'] as String?;
  final page = File(out ?? '$root/app_reels/out/board/${board.film}.html')
    ..createSync(recursive: true)
    ..writeAsStringSync(
      boardPage(
        board,
        app: _appName(root),
        screens: screens,
        root: _up(File(out ?? '$root/app_reels/out/board/x').parent.path, root),
      ),
    );
  stdout
    ..writeln(
      'Storyboard of ${board.film}: ${board.shots.length} shots in '
      '${board.scenes.length} scenes, ${board.duration.toStringAsFixed(1)} s'
      '${board.shapes.length > 1 ? ', ${board.shapes.map((s) => s.name).join(' · ')}' : ''}.',
    )
    ..writeln(page.path);
  final fix = board.problems.where((p) => p.fix).toList();
  final look = board.problems.where((p) => !p.fix).toList();
  if (board.problems.isEmpty) {
    stdout.writeln('The check found nothing: ready to show.');
  } else {
    stdout.writeln(
      'The check: ${fix.length} to fix, ${look.length} to look at'
      '${fix.isEmpty ? '' : ' (fix them before showing the board)'}.',
    );
    for (final p in [...fix, ...look]) {
      stdout.writeln('  $p');
    }
  }
  if (r['open'] as bool) await openFile(page.path);
  return fix.isEmpty ? 0 : 1;
}

/// The sketches of the app's screens the page draws, from
/// `app_reels/screens.json`, or null when there is none.
Map<String, Object?>? _screens(String root) {
  final f = File('$root/app_reels/screens.json');
  if (!f.existsSync()) return null;
  final Object? json;
  try {
    json = jsonDecode(f.readAsStringSync());
  } on FormatException catch (e) {
    throw FormatException('not JSON: ${e.message}');
  }
  if (json is! Map<String, Object?> || json['screens'] is! Map) {
    throw const FormatException(
      'expected {"palette": {…}, "screens": {"<screen id>": {"blocks": […]}}}',
    );
  }
  return json;
}

/// The way from folder [from] to folder [to], both absolute, as a
/// relative URL ending in `/` (`../../../`).
String _up(String from, String to) {
  List<String> parts(String p) => Directory(
    p,
  ).absolute.uri.pathSegments.where((s) => s.isNotEmpty).toList();
  final a = parts(from), b = parts(to);
  var same = 0;
  while (same < a.length && same < b.length && a[same] == b[same]) {
    same++;
  }
  return [
    for (var i = same; i < a.length; i++) '..',
    ...b.skip(same),
    '',
  ].join('/');
}

/// The app's name: its pubspec's `name`, else its folder's.
String _appName(String root) {
  final pubspec = File('$root/pubspec.yaml');
  final name = pubspec.existsSync()
      ? RegExp(
          r'^name:\s*(\S+)',
          multiLine: true,
        ).firstMatch(pubspec.readAsStringSync())?.group(1)
      : null;
  final raw =
      name ?? Directory(root).uri.pathSegments.where((s) => s.isNotEmpty).last;
  return raw.isEmpty ? raw : '${raw[0].toUpperCase()}${raw.substring(1)}';
}
