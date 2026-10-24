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
  final Board board;
  try {
    board = boardOf(script.readAsStringSync());
  } on FormatException catch (e) {
    stderr.writeln('${script.path}: ${e.message}');
    return 1;
  }
  final root = appRootOf(script.path, Directory.current.path);
  final Map<String, Object?>? screens;
  try {
    screens = _screens(root);
  } on FormatException catch (e) {
    stderr.writeln('app_reels/screens.json: ${e.message}');
    return 1;
  }
  final out = r['out'] as String?;
  final page = File(out ?? '$root/app_reels/out/board/${board.film}.html')
    ..createSync(recursive: true)
    ..writeAsStringSync(
      boardPage(board, app: _appName(root), screens: screens),
    );
  final still = board.shots.where((s) => s.actions.isEmpty).length;
  stdout
    ..writeln(
      'Storyboard of ${board.film}: ${board.shots.length} shots in '
      '${board.scenes.length} scenes, ${board.duration.toStringAsFixed(1)} s'
      '${board.shapes.length > 1 ? ', ${board.shapes.map((s) => s.name).join(' · ')}' : ''}.',
    )
    ..writeln(page.path);
  final drawn = (screens?['screens'] as Map?)?.keys.toSet() ?? const {};
  final sketchless = {
    for (final s in board.shots)
      for (final p in s.phones)
        if (!drawn.contains(p.screen)) p.screen,
  };
  if (sketchless.isNotEmpty) {
    stdout.writeln(
      '  No sketch in app_reels/screens.json for ${sketchless.join(', ')}: '
      'drawn as placeholders.',
    );
  }
  if (still > 0) {
    stdout.writeln(
      '  $still shot${still == 1 ? '' : 's'} where nothing happens in the '
      'app: marked on the board.',
    );
  }
  if (r['open'] as bool) await openFile(page.path);
  return 0;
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
