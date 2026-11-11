// Stills of a film: which frames (moments given, one every so often, or a
// handful per scene), how few frames must be drawn to reach them (a scene
// is replayed from the frame it mounts on, never from the film's start
// unless it must be), and how they are laid out on one contact sheet an
// agent can read. Pure Dart, so the command line checks what it is asked
// and the app plans what it draws with the same code.
import 'dart:math' as math;

/// Which moments of a film to draw as stills.
class StillsPick {
  const StillsPick._(
    this.kind, {
    this.moments = const [],
    this.step,
    this.perScene = 4,
  });

  /// A handful per scene ([perScene] each), and the middle of each join;
  /// with [also], those moments too, in the same run (`--also`: the sheet
  /// and the action moments for one warm-up).
  const StillsPick.auto({int perScene = 4, List<Moment> also = const []})
    : this._('auto', perScene: perScene, moments: also);

  /// These moments.
  const StillsPick.at(List<Moment> moments) : this._('at', moments: moments);

  /// One every [step], from the film's start.
  const StillsPick.every(Moment step) : this._('every', step: step);

  /// `auto`, `at` or `every`.
  final String kind;

  /// The moments, for `at`; for `auto`, the ones drawn as well.
  final List<Moment> moments;

  /// The step, for `every`.
  final Moment? step;

  /// How many a scene, for `auto`.
  final int perScene;

  /// Reads `--at` (a comma list of moments) or `--every` (one); with
  /// neither, [StillsPick.auto], with `--also`'s moments (a comma list)
  /// added to it.
  static StillsPick parse({String? at, String? every, String? also}) {
    if (at != null && every != null) {
      throw const FormatException('give --at or --every, not both');
    }
    if (also != null && (at != null || every != null)) {
      throw const FormatException(
        '--also adds moments to the sheet; with --at or --every, list them '
        'there',
      );
    }
    if (every != null) {
      final m = Moment.parse(every);
      if (m.value <= 0) {
        throw FormatException('--every needs a step above 0: $every');
      }
      return StillsPick.every(m);
    }
    if (at != null) {
      final ms = [
        for (final w in at.split(','))
          if (w.trim().isNotEmpty) Moment.parse(w),
      ];
      if (ms.isEmpty) throw FormatException('no moments in --at $at');
      return StillsPick.at(ms);
    }
    if (also != null) {
      return StillsPick.auto(
        also: [
          for (final w in also.split(','))
            if (w.trim().isNotEmpty) Moment.parse(w),
        ],
      );
    }
    return const StillsPick.auto();
  }

  /// The pick as one word for the app's environment (`BLAQ_REEL_STILLS`).
  String get words => switch (kind) {
    'at' => 'at:${moments.map((m) => m.words).join(',')}',
    'every' => 'every:${step!.words}',
    _ =>
      'auto:$perScene'
          '${moments.isEmpty ? '' : ':${moments.map((m) => m.words).join(',')}'}',
  };

  /// Reads [words] back.
  static StillsPick fromWords(String words) {
    final i = words.indexOf(':');
    final kind = i < 0 ? words : words.substring(0, i);
    final rest = i < 0 ? '' : words.substring(i + 1);
    return switch (kind) {
      'at' => parse(at: rest),
      'every' => parse(every: rest),
      _ => () {
        final j = rest.indexOf(':');
        final also = j < 0 ? null : rest.substring(j + 1);
        return StillsPick.auto(
          perScene: int.tryParse(j < 0 ? rest : rest.substring(0, j)) ?? 4,
          also: also == null
              ? const []
              : [
                  for (final w in also.split(','))
                    if (w.trim().isNotEmpty) Moment.parse(w),
                ],
        );
      }(),
    };
  }
}

/// A moment of a film: seconds (`2s`, `2.5`, `1500ms`) or a frame (`45f`).
class Moment {
  /// A moment [value] in seconds, or in frames when [frames].
  const Moment(this.value, {this.frames = false});

  /// The number.
  final double value;

  /// Whether [value] counts frames.
  final bool frames;

  /// Reads one moment.
  static Moment parse(String s) {
    final w = s.trim().toLowerCase();
    double? n(String t) => double.tryParse(t.trim());
    final Moment? m;
    if (w.endsWith('ms')) {
      final v = n(w.substring(0, w.length - 2));
      m = v == null ? null : Moment(v / 1000);
    } else if (w.endsWith('f')) {
      final v = n(w.substring(0, w.length - 1));
      m = v == null || v != v.roundToDouble() ? null : Moment(v, frames: true);
    } else if (w.endsWith('s')) {
      final v = n(w.substring(0, w.length - 1));
      m = v == null ? null : Moment(v);
    } else {
      final v = n(w);
      m = v == null ? null : Moment(v);
    }
    if (m == null || m.value < 0) {
      throw FormatException('not a moment (2s, 1.5, 500ms or 45f): $s');
    }
    return m;
  }

  /// The frame it falls on at [fps].
  int frameAt(int fps) => frames ? value.round() : (value * fps).round();

  /// As written.
  String get words => frames ? '${value.round()}f' : '${_trim(value)}s';
}

String _trim(double v) {
  final s = v.toStringAsFixed(3);
  return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
}

/// A scene's place in a film: the film frames it shows on, from [start]
/// up to (not including) [end].
class SceneSpan {
  /// Scene [name] on frames [start] to [end].
  const SceneSpan(this.name, this.start, this.end);

  /// Its name.
  final String name;

  /// Its first film frame.
  final int start;

  /// The film frame after its last.
  final int end;

  /// Whether it shows on film frame [n].
  bool shows(int n) => n >= start && n < end;
}

/// One still: a film frame, its time, and what shows on it.
class Still {
  /// Frame [frame] at [seconds], showing [scenes].
  const Still(this.frame, this.seconds, this.scenes);

  /// The film frame.
  final int frame;

  /// When it is drawn.
  final double seconds;

  /// The scenes showing (two through a join).
  final List<String> scenes;

  /// Its label on the contact sheet: `invite → say-it · 9.50s · f285`.
  String get label =>
      '${scenes.join(' → ')} · ${seconds.toStringAsFixed(2)}s · f$frame';

  /// Its file's name: `f0285-9.50s.png`.
  String get fileName =>
      'f${'$frame'.padLeft(4, '0')}-${seconds.toStringAsFixed(2)}s.png';
}

/// The stills [pick] asks of a film of [spans] at [fps], in frame order,
/// each frame once. Moments past the end are drawn at the last frame.
List<Still> stillsOf(StillsPick pick, List<SceneSpan> spans, int fps) {
  if (spans.isEmpty) return const [];
  final total = spans.map((s) => s.end).reduce(math.max);
  final frames = <int>{};
  switch (pick.kind) {
    case 'at':
      for (final m in pick.moments) {
        frames.add(m.frameAt(fps).clamp(0, total - 1));
      }
    case 'every':
      final step = pick.step!.frames
          ? pick.step!.value
          : pick.step!.value * fps;
      for (var k = 0; ; k++) {
        final n = (k * step).round();
        if (n >= total) break;
        frames.add(n);
      }
    default:
      final per = math.max(1, pick.perScene);
      for (var i = 0; i < spans.length; i++) {
        final s = spans[i];
        // Spread over the part of the scene that shows alone: a join is
        // drawn once, at its middle, not again by both scenes' own stills.
        final first = i > 0 ? math.max(s.start, spans[i - 1].end) : s.start;
        final last = i + 1 < spans.length
            ? math.min(s.end, spans[i + 1].start) - 1
            : s.end - 1;
        if (last < first) continue;
        for (var k = 0; k < per; k++) {
          // A little in from each end.
          final f = per == 1 ? 0.5 : 0.06 + 0.88 * k / (per - 1);
          frames.add((first + f * (last - first)).round());
        }
      }
      // Through each join: its middle frame, once.
      for (var i = 0; i + 1 < spans.length; i++) {
        final from = spans[i + 1].start, to = spans[i].end;
        if (to > from) frames.add((from + to - 1) ~/ 2);
      }
      // And the moments asked for as well (`--also`).
      for (final m in pick.moments) {
        frames.add(m.frameAt(fps).clamp(0, total - 1));
      }
  }
  return [
    for (final n in frames.toList()..sort())
      Still(n, n / fps, [
        for (final s in spans)
          if (s.shows(n)) s.name,
      ]),
  ];
}

/// The film frame drawing must start on for frame [n] to come out as it
/// does in a full render: the first frame of the earliest scene showing
/// on it (a scene is mounted on the frame it first shows on).
int replayFrom(int n, List<SceneSpan> spans) {
  var from = n;
  for (final s in spans) {
    if (s.shows(n) && s.start < from) from = s.start;
  }
  return from;
}

/// A stretch of film frames drawn in one go: from [from] to the last of
/// [capture], capturing those.
class StillRun {
  /// Frames [from] on, capturing [capture].
  const StillRun(this.from, this.capture);

  /// The first frame drawn (a scene's mount).
  final int from;

  /// The frames captured, in order.
  final List<int> capture;

  /// The frame after the last drawn.
  int get to => capture.last + 1;

  /// How many frames it draws.
  int get frames => to - from;
}

/// The fewest frames to draw for [frames] (in order): each run starts at
/// the frame its first still must replay from, and carries on to later
/// stills unless jumping ahead to their replay start draws fewer.
List<StillRun> stillRuns(List<int> frames, List<SceneSpan> spans) {
  final runs = <StillRun>[];
  int? from;
  var capture = <int>[];
  for (final n in frames) {
    final start = replayFrom(n, spans);
    if (from != null && start <= capture.last + 1) {
      capture.add(n);
      continue;
    }
    if (from != null) runs.add(StillRun(from, capture));
    from = start;
    capture = [n];
  }
  if (from != null) runs.add(StillRun(from, capture));
  return runs;
}

/// A rectangle in pixels.
class SheetRect {
  /// At ([x], [y]), [w] by [h].
  const SheetRect(this.x, this.y, this.w, this.h);

  /// The left and top.
  final int x, y;

  /// The size.
  final int w, h;

  @override
  String toString() => 'SheetRect($x, $y, $w, $h)';
}

/// Where each still goes on the contact sheet: a grid of cells, each a
/// still scaled down whole with its label under it, the sheet kept within
/// [maxWidth] and as near [aspect] (width over height) as the count
/// allows.
class ContactSheetLayout {
  ContactSheetLayout._(
    this.width,
    this.height,
    this.columns,
    this.rows,
    this.cells,
    this.labels,
  );

  /// Lays out [count] stills of a [frameWidth] × [frameHeight] frame.
  factory ContactSheetLayout(
    int count, {
    required int frameWidth,
    required int frameHeight,
    int cellLong = 400,
    int maxWidth = 2000,
    int label = 30,
    int gap = 10,
    double aspect = 1.6,
  }) {
    final scale = cellLong / math.max(frameWidth, frameHeight);
    final cw = math.max(1, (frameWidth * scale).round());
    final ch = math.max(1, (frameHeight * scale).round());
    final n = math.max(1, count);
    var best = 1;
    var bestScore = double.infinity;
    for (var c = 1; c <= n; c++) {
      final w = gap + c * (cw + gap);
      if (w > maxWidth && c > 1) break;
      final r = (n / c).ceil();
      final h = gap + r * (ch + label + gap);
      final score = (math.log(w / h) - math.log(aspect)).abs();
      if (score < bestScore - 1e-9) {
        best = c;
        bestScore = score;
      }
    }
    final rows = (n / best).ceil();
    final cells = <SheetRect>[], labels = <SheetRect>[];
    for (var i = 0; i < count; i++) {
      final x = gap + (i % best) * (cw + gap);
      final y = gap + (i ~/ best) * (ch + label + gap);
      cells.add(SheetRect(x, y, cw, ch));
      labels.add(SheetRect(x, y + ch, cw, label));
    }
    return ContactSheetLayout._(
      gap + best * (cw + gap),
      gap + rows * (ch + label + gap),
      best,
      rows,
      cells,
      labels,
    );
  }

  /// The sheet's size in pixels.
  final int width, height;

  /// The grid.
  final int columns, rows;

  /// Each still's place, in order.
  final List<SheetRect> cells;

  /// Each still's label strip, under its cell.
  final List<SheetRect> labels;
}
