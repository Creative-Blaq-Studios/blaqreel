// `blaq_reel review <film>.reel`: the page the person watches a render of
// the film on and leaves notes pinned to moments of it, in
// `app_reels/out/review/<film>.html`. `render` writes it again by itself
// each time a draft or the film is done, so it always plays the newest.
// It also runs the script's check, for the agent, before anything renders.
import 'dart:io';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';

import '../reel_script.dart' show parseScript;
import '../src/board/board.dart';
import '../src/review/review_page.dart';
import 'board_command.dart' show appName, appScreens, realFrames, relativeWay;
import 'brief.dart';
import 'files.dart';
import 'mac_app.dart' show appRootOf;
import 'part_check.dart';
import 'project.dart' show CliError;
import 'review_serve.dart';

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
  if (r['notes'] case final String notes) {
    return drawNotes(root, script, board, notes);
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
  // A part its screen's code never builds would be left out of the film:
  // surely so when another screen builds it.
  final problems = [
    for (final m in unbuiltParts(root, parseScript(script.readAsStringSync())))
      BoardProblem(m.message, fix: m.elsewhere),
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
  if (r['serve'] as bool) {
    final port = int.tryParse(r['port'] as String);
    if (port == null || port < 0 || port > 65535) {
      throw UsageException('--port takes a number, 0 to 65535.', usage);
    }
    await serveReview(root, w.page, port: port);
  }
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
  page.parent.createSync(recursive: true);
  final version = made?.millisecondsSinceEpoch ?? 0;
  final strip = video == null
      ? null
      : await _strip(
          video.path,
          File('${page.parent.path}/${board.film}.strip.jpg'),
          board.duration,
          board.width,
          board.height,
        );
  // The film's exports newer than its script: each shape plays its own.
  final shapes = <String, String>{};
  for (final (shape, tag) in _shapes) {
    final way = 'app_reels/out/export/${board.film}/${board.film}-$tag.mp4';
    final f = File('$root/$way');
    if (f.existsSync() &&
        f.lastModifiedSync().isAfter(script.lastModifiedSync())) {
      shapes[shape] = '$up$way';
    }
  }
  page.writeAsStringSync(
    reviewPage(
      film: board.film,
      app: appName(root),
      duration: board.duration,
      width: board.width,
      height: board.height,
      scenes: reviewScenes(board.scenes, board.starts, board.duration),
      video: real.draft == null ? null : '$up${real.draft}',
      isFinal: real.isFinal,
      version: version,
      made: made == null ? '' : _when(made),
      fps: real.isFinal ? 30 : 15,
      stills: [
        for (final s in real.stills)
          if (!s.join) {'t': s.t, 'src': '$up${s.src}'},
      ],
      peaks: video == null ? const [] : await _peaks(video.path),
      command: 'dart run blaq_reel render $rel --draft',
      plan: reviewPlanOf(script.readAsStringSync()),
      strip: strip == null
          ? null
          : {...strip, 'src': '${board.film}.strip.jpg?v=$version'},
      shapes: shapes,
      script: rel,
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

/// The shapes a film is exported in, and the tag in each export's name.
const _shapes = [
  ('16:9', '16x9'),
  ('9:16', '9x16'),
  ('4:5', '4x5'),
  ('1:1', '1x1'),
];

/// A strip of small frames of [mp4] (a film [duration] seconds long,
/// [width] by [height]), 160 pixels tall, ten to a row, written to [out] as
/// a JPEG with FFmpeg: one a second, at least 12 and at most 120, the first
/// at 0. Its size and spacing; null when FFmpeg cannot draw it.
Future<Map<String, Object?>?> _strip(
  String mp4,
  File out,
  double duration,
  int width,
  int height,
) async {
  if (duration <= 0 || width <= 0 || height <= 0) return null;
  final count = duration.round().clamp(12, 120);
  const cols = 10, h = 160;
  final rows = (count + cols - 1) ~/ cols;
  final w = (h * width / height / 2).round() * 2;
  try {
    if (out.existsSync()) out.deleteSync();
    final r = await Process.run('ffmpeg', [
      '-v',
      'error',
      '-y',
      '-i',
      mp4,
      '-vf',
      'fps=${(count / duration).toStringAsFixed(6)},scale=$w:$h,'
          'tile=${cols}x$rows',
      '-frames:v',
      '1',
      '-q:v',
      '5',
      out.path,
    ]);
    if (r.exitCode != 0 || !out.existsSync()) return null;
  } on ProcessException {
    return null;
  }
  return {
    'count': count,
    'cols': cols,
    'w': w,
    'h': h,
    'every': (duration / count * 1000).round() / 1000,
  };
}

/// Draws the moment of each note in the notes at [from] (a file, or `-`
/// for what is typed in), as Copy notes on the review page wrote them,
/// from the render the page plays, with the spot or box it was made on
/// marked: a stretch as its first, middle and last frames side by side.
/// Into `app_reels/out/review/<film>-notes/`; prints each one's path.
Future<int> drawNotes(
  String root,
  File script,
  Board board,
  String from,
) async {
  final text = from == '-'
      ? await stdin.transform(const SystemEncoding().decoder).join()
      : File(from).existsSync()
      ? File(from).readAsStringSync()
      : throw CliError('No notes at $from.');
  final notes = reviewNotesOf(text);
  if (notes.isEmpty) {
    stderr.writeln(
      'No numbered notes in $from: paste what Copy notes on the review '
      'page gives (lines like "1. 0:15.5 (…): …").',
    );
    return 1;
  }
  final real = realFrames(root, board.film, script);
  if (real.draft == null) {
    stderr.writeln(
      'No render of ${board.film} newer than its script to draw the notes '
      'from: render --draft makes one.',
    );
    return 1;
  }
  final video = '$root/${real.draft}';
  final dir = Directory('$root/app_reels/out/review/${board.film}-notes');
  if (dir.existsSync()) dir.deleteSync(recursive: true);
  dir.createSync(recursive: true);
  stdout.writeln(
    'The notes on ${board.film}, drawn from ${real.draft} '
    '(the spot or box each was made on is marked in orange):',
  );
  var failed = 0;
  for (final n in notes) {
    final out = File('${dir.path}/${n.n}.png');
    final ok = await _noteFrame(video, n, out);
    final when = n.to == null
        ? _clock(n.from)
        : '${_clock(n.from)}–${_clock(n.to!)}';
    if (ok) {
      stdout.writeln('  ${n.n}. $when: ${out.path}');
    } else {
      failed++;
      stdout.writeln('  ${n.n}. $when: not drawn (FFmpeg could not read it)');
    }
  }
  return failed == 0 ? 0 : 1;
}

/// The frame of [note] in [video], its spot or box marked, written to
/// [out]: a stretch as three frames side by side. False when FFmpeg fails.
Future<bool> _noteFrame(String video, ReviewNote note, File out) async {
  // Drawn at most 960 pixels tall, the mark in orange round a white edge.
  final marks = <String>['scale=-2:min(ih\\,960)'];
  final x = note.x, y = note.y;
  if (x != null && y != null) {
    final (bx, by, bw, bh) = note.x2 != null && note.y2 != null
        ? ('iw*$x', 'ih*$y', 'iw*${note.x2! - x}', 'ih*${note.y2! - y}')
        : ('iw*$x-ih*0.03', 'ih*$y-ih*0.03', 'ih*0.06', 'ih*0.06');
    marks
      ..add('drawbox=x=$bx-3:y=$by-3:w=$bw+6:h=$bh+6:color=white:t=ih/120+4')
      ..add('drawbox=x=$bx:y=$by:w=$bw:h=$bh:color=0xFF6B00:t=ih/120');
  }
  final mark = marks.join(',');
  final times = note.to == null
      ? [note.from]
      : [note.from, (note.from + note.to!) / 2, note.to!];
  final args = [
    '-v',
    'error',
    '-y',
    for (final t in times) ...[
      '-ss',
      (t - (note.to != null && t == note.to ? 0.05 : 0))
          .clamp(0, double.infinity)
          .toStringAsFixed(3),
      '-i',
      video,
    ],
    if (times.length == 1) ...[
      '-vf',
      mark,
    ] else ...[
      '-filter_complex',
      [
        for (var i = 0; i < times.length; i++) '[$i:v]$mark[f$i]',
        '${[for (var i = 0; i < times.length; i++) '[f$i]'].join()}'
            'hstack=inputs=${times.length}',
      ].join(';'),
    ],
    '-frames:v',
    '1',
    out.path,
  ];
  try {
    final r = await Process.run('ffmpeg', args);
    return r.exitCode == 0 && out.existsSync();
  } on ProcessException {
    return false;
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
