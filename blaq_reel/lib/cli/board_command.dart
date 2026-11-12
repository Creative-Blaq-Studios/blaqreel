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
    screens = appScreens(root);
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
  final written = writeBoard(root, script, board, screens: screens, out: out);
  final page = written.page;
  final real = written.real;
  stdout
    ..writeln(
      'Storyboard of ${board.film}: ${board.shots.length} shots in '
      '${board.scenes.length} scenes, ${board.duration.toStringAsFixed(1)} s'
      '${board.shapes.length > 1 ? ', ${board.shapes.map((s) => s.name).join(' · ')}' : ''}.',
    )
    ..writeln(page.path);
  final fix = board.problems.where((p) => p.fix).toList();
  final look = board.problems.where((p) => !p.fix).toList();
  if (real.draft != null || real.stills.isNotEmpty) {
    stdout.writeln(
      'Real frames: ${real.draft == null
          ? 'no film yet'
          : real.isFinal
          ? 'the film'
          : 'the draft'}'
      '${real.stills.isEmpty ? '' : ', ${real.stills.length} stills'}.',
    );
  }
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

/// Writes [board] (of [script], in the app at [root]) as its page, with
/// the real frames there are now, to [out] or
/// `app_reels/out/board/<film>.html`.
({
  File page,
  ({
    String? draft,
    bool isFinal,
    List<({double t, String src, bool join})> stills,
  })
  real,
})
writeBoard(
  String root,
  File script,
  Board board, {
  Map<String, Object?>? screens,
  String? out,
}) {
  final up = relativeWay(
    File(out ?? '$root/app_reels/out/board/x').parent.path,
    root,
  );
  final real = realFrames(root, board.film, script);
  final page = File(out ?? '$root/app_reels/out/board/${board.film}.html')
    ..createSync(recursive: true)
    ..writeAsStringSync(
      boardPage(
        board,
        app: appName(root),
        screens: screens,
        root: up,
        draft: real.draft == null ? null : '$up${real.draft}',
        isFinal: real.isFinal,
        stills: [
          for (final s in real.stills)
            {'t': s.t, 'src': '$up${s.src}', 'join': s.join},
        ],
      ),
    );
  return (page: page, real: real);
}

/// Writes the board of the film at [scriptPath] again with its real frames
/// now (what `render --stills` does when its sheet is drawn and when its
/// film is done), and says so in a line; nothing when the script cannot
/// be read, or when the film has no board yet (`storyboard` was never
/// run for it: the review page is how a render is shown now).
void refreshBoard(String root, String scriptPath, {required String when}) {
  try {
    final script = File(scriptPath).absolute;
    final board = boardOf(script.readAsStringSync(), screens: appScreens(root));
    if (!File('$root/app_reels/out/board/${board.film}.html').existsSync()) {
      return;
    }
    final w = writeBoard(root, script, board, screens: appScreens(root));
    stdout.writeln(
      '  board: ${w.page.path} ($when: '
      '${w.real.isFinal ? 'it plays the film' : 'real frames'}'
      '${w.real.stills.isEmpty ? '' : ', ${w.real.stills.length} stills'})',
    );
  } on Object catch (e) {
    stdout.writeln('  board: not written again ($e)');
  }
}

/// The film's real frames, when they are newer than its [script]: a video
/// (the final render once one is done and none is running, as `render
/// --stills` makes it; else the draft, `render --draft`) and the stills
/// sheet, as paths from the app's folder; [final] when the video is the
/// film itself. A video or a sheet older than the script shows a film
/// that has since changed, so it is left out.
({
  String? draft,
  bool isFinal,
  List<({double t, String src, bool join})> stills,
})
realFrames(String root, String film, File script) {
  final since = script.lastModifiedSync();
  final abs = Directory(root).absolute.path;
  bool fresh(File f) => f.existsSync() && !f.lastModifiedSync().isBefore(since);
  final draft = File('$root/app_reels/out/drafts/$film/$film.mp4');
  final sheet = File('$root/app_reels/out/stills/$film/stills.json');
  final stills = <({double t, String src, bool join})>[];
  if (fresh(sheet)) {
    try {
      final j = jsonDecode(sheet.readAsStringSync());
      for (final s in (j is Map ? j['stills'] : null) as List? ?? const []) {
        if (s is! Map) continue;
        final file = '${s['file']}';
        final t = s['seconds'];
        if (t is! num ||
            !file.startsWith('$abs/') ||
            !File(file).existsSync()) {
          continue;
        }
        final scenes = s['scenes'];
        stills.add((
          t: t.toDouble(),
          src: file.substring(abs.length + 1),
          // A still in a join shows two scenes mid-move: a panel takes it
          // only when its shot has no other.
          join: scenes is List && scenes.length > 1,
        ));
      }
    } on FormatException {
      // A sheet being written: no stills this time.
    }
  }
  // The film's own render, finished (its report written, no render of it
  // running now: the MP4 is written in place while one runs).
  final render = '$root/app_reels/out/render/$film';
  final finished =
      fresh(File('$render/$film.report.json')) &&
      File('$render/$film.mp4').existsSync() &&
      !File('$render/render.pid').existsSync();
  final draftNewer =
      fresh(draft) &&
      (!finished ||
          draft.lastModifiedSync().isAfter(
            File('$render/$film.mp4').lastModifiedSync(),
          ));
  return (
    draft: draftNewer
        ? 'app_reels/out/drafts/$film/$film.mp4'
        : finished
        ? 'app_reels/out/render/$film/$film.mp4'
        : null,
    isFinal: finished && !draftNewer,
    stills: stills,
  );
}

/// The sketches of the app's screens the page draws, from
/// `app_reels/screens.json`, or null when there is none.
Map<String, Object?>? appScreens(String root) {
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
String relativeWay(String from, String to) {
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
String appName(String root) {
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
