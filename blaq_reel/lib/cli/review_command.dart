// `blaq_reel review <film>.reel`: the page the person watches a render of
// the film on and leaves notes pinned to moments of it, in
// `app_reels/out/review/<film>.html`. `render` writes it again by itself
// each time a draft or the film is done, so it always plays the newest.
// It also runs the script's check, for the agent, before anything renders.
import 'dart:io';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';

import '../src/board/board.dart';
import '../src/review/review_page.dart';
import 'board_command.dart' show appName, appScreens, realFrames, relativeWay;
import 'brief.dart';
import 'files.dart';
import 'mac_app.dart' show appRootOf;

/// Checks the `.reel` named in [r], writes its review page and says where;
/// opens it with `--open`. Exits 1 while the check has something to fix.
Future<int> reviewSceneScript(ArgResults r, String usage) async {
  if (r.rest.isEmpty) throw UsageException('Name a .reel.', usage);
  final script = File(r.rest.first).absolute;
  if (!script.existsSync()) {
    throw UsageException('No script at ${script.path}.', usage);
  }
  final root = appRootOf(script.path, Directory.current.path);
  final Board board;
  try {
    board = boardOf(script.readAsStringSync(), screens: appScreens(root));
  } on FormatException catch (e) {
    stderr.writeln('${script.path}: ${e.message}');
    return 1;
  }
  final w = await writeReview(root, script, board, out: r['out'] as String?);
  stdout
    ..writeln(
      'Review of ${board.film}: ${w.video == null
          ? 'no render newer than the script yet (render --draft makes one)'
          : w.isFinal
          ? 'it plays the film'
          : 'it plays the draft'}, '
      '${board.scenes.length} scenes, ${board.duration.toStringAsFixed(1)} s.',
    )
    ..writeln(w.page.path);
  // The film's shape against the brief's pace and style: beats, what fills
  // the frame, what carries, what parks, the grounds.
  final brief = File('$root/app_reels/brief.md');
  final b = brief.existsSync() ? Brief.parse(brief.readAsStringSync()) : null;
  final shape = filmShapeOf(script.readAsStringSync());
  final problems = [
    ...board.problems,
    ...shapeProblems(shape, pace: b?['pace'], style: b?['style']),
  ];
  stdout.writeln(shapeLine(shape));
  final fix = problems.where((p) => p.fix).toList();
  final look = problems.where((p) => !p.fix).toList();
  if (problems.isEmpty) {
    stdout.writeln('The check found nothing.');
  } else {
    stdout.writeln(
      'The check: ${fix.length} to fix, ${look.length} to look at'
      '${fix.isEmpty ? '' : ' (fix them before the person sees the film)'}.',
    );
    for (final p in [...fix, ...look]) {
      stdout.writeln('  ${problemLine(board, p)}');
    }
  }
  if (r['open'] as bool) await openFile(w.page.path);
  return fix.isEmpty ? 0 : 1;
}

/// Writes the review page of [board] (of [script], in the app at [root])
/// with the newest render of it, to [out] or
/// `app_reels/out/review/<film>.html`.
Future<({File page, String? video, bool isFinal})> writeReview(
  String root,
  File script,
  Board board, {
  String? out,
}) async {
  final page = File(out ?? '$root/app_reels/out/review/${board.film}.html');
  final up = relativeWay(page.parent.absolute.path, root);
  final real = realFrames(root, board.film, script);
  final video = real.draft == null ? null : File('$root/${real.draft}');
  final made = video?.lastModifiedSync();
  final rel = script.path.startsWith('${Directory(root).absolute.path}/')
      ? script.path.substring(Directory(root).absolute.path.length + 1)
      : script.path;
  page
    ..createSync(recursive: true)
    ..writeAsStringSync(
      reviewPage(
        film: board.film,
        app: appName(root),
        duration: board.duration,
        width: board.width,
        height: board.height,
        scenes: reviewScenes(board.scenes, board.starts, board.duration),
        video: real.draft == null ? null : '$up${real.draft}',
        isFinal: real.isFinal,
        version: made?.millisecondsSinceEpoch ?? 0,
        made: made == null ? '' : _when(made),
        fps: real.isFinal ? 30 : 15,
        stills: [
          for (final s in real.stills)
            if (!s.join) {'t': s.t, 'src': '$up${s.src}'},
        ],
        peaks: video == null ? const [] : await _peaks(video.path),
        command: 'dart run blaq_reel render $rel --draft',
        plan: reviewPlanOf(script.readAsStringSync()),
      ),
    );
  return (page: page, video: real.draft, isFinal: real.isFinal);
}

/// Writes the review page of the film at [scriptPath] again with its
/// newest render (what `render` does when a draft or the film is done),
/// and says so in a line; nothing when the script cannot be read.
Future<void> refreshReview(String root, String scriptPath) async {
  try {
    final script = File(scriptPath).absolute;
    final board = boardOf(script.readAsStringSync());
    final w = await writeReview(root, script, board);
    stdout.writeln(
      '  review: ${w.page.path} '
      '(it plays the ${w.isFinal ? 'film' : 'draft'}: show it to the person)',
    );
  } on Object catch (e) {
    stdout.writeln('  review: not written ($e)');
  }
}

/// The sound's waveform in [mp4], read with FFmpeg; empty when it has no
/// sound or FFmpeg cannot read it.
Future<List<double>> _peaks(String mp4) async {
  try {
    final r = await Process.run('ffmpeg', [
      '-v',
      'error',
      '-i',
      mp4,
      '-map',
      '0:a:0',
      '-ac',
      '1',
      '-ar',
      '2000',
      '-f',
      's16le',
      '-',
    ], stdoutEncoding: null);
    if (r.exitCode != 0) return const [];
    return waveformPeaks(r.stdout as List<int>);
  } on ProcessException {
    return const [];
  }
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _when(DateTime t) =>
    '${t.day} ${_months[t.month - 1]}, '
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// [p] as a line for the agent: where it is as the review page shows it
/// (the stretch of the film's clock and its scene), not a shot's number.
String problemLine(Board board, BoardProblem p) {
  final i = p.shot;
  if (i == null || i < 0 || i >= board.shots.length) return '$p';
  final shot = board.shots[i];
  return '${p.fix ? 'fix' : 'look'} · ${_clock(shot.from)}–${_clock(shot.to)} '
      '(${shot.sceneName}, ${shot.from - board.starts[shot.scene] < 0.05 ? 'from its start' : '${(shot.from - board.starts[shot.scene]).toStringAsFixed(1)} s in'}): '
      '${p.message}';
}

String _clock(double t) {
  final m = t ~/ 60;
  final s = t - m * 60;
  return '$m:${s < 10 ? '0' : ''}${s.toStringAsFixed(1)}';
}

/// [shape] in one line for the agent: the numbers the check works from.
String shapeLine(FilmShape shape) {
  String pc(double v) => '${(v * 100).round()} %';
  final grounds = shape.grounds.map((g) => g.gap.round()).toSet().toList()
    ..sort();
  return 'Shape: ${shape.beats} beats of '
      '${shape.meanBeat.toStringAsFixed(1)} s · words or parts alone '
      '${pc(shape.alone)} · a phone ${pc(shape.phone)} · words over a phone '
      '${pc(shape.captionOverPhone)} · ${shape.carried} of '
      '${shape.boundaries} changes carry · ${shape.wholeFrameJoins} '
      'whole-frame joins · '
      '${grounds.isEmpty ? 'no moving ground' : 'grounds ${grounds.join('/')} L* apart'}.';
}
