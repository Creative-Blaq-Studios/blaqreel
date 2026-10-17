/// What a finished video comes with besides its captions: chapters for
/// YouTube and for players, a poster image, and a short silent loop. This is
/// the thinking part, in plain Dart: which chapters, which frame, which
/// stretch, and the names of the files. The FFmpeg work is in
/// `deliver_ffmpeg.dart`, and the drawing in the engine.
///
/// Times are seconds on the video's clock, as everywhere in the plan.
library;

import 'dart:math' as math;

// ── Names ────────────────────────────────────────────────────────────────

/// [video] without its extension: `out/promo-wide.mp4` is `out/promo-wide`.
String videoStem(String video) =>
    video.replaceFirst(RegExp(r'\.[^./\\]+$'), '');

/// Where the YouTube chapters of the final at [video] are written.
String chaptersPath(String video) => '${videoStem(video)}.chapters.txt';

/// Where the poster image of the final at [video] is written.
String thumbnailPath(String video) => '${videoStem(video)}.jpg';

/// Where the loop of the final at [video] is written, as `webp`, `gif` or
/// `mp4`. A loop is the same at any size of final, so `promo-wide-4k.mp4`
/// shares `promo-wide-loop.gif` with `promo-wide.mp4`. A language stays
/// last: `promo-wide-4k.fr.mp4` has `promo-wide-loop.fr.gif`.
String loopPath(String video, String ext) {
  final m = RegExp(
    r'^(.*?)(-4k)?(\.[a-z]{2,3}(?:-[a-z0-9]{2,8})?)?$',
  ).firstMatch(videoStem(video))!;
  return '${m[1]}-loop${m[3] ?? ''}.$ext';
}

// ── Chapters ─────────────────────────────────────────────────────────────

/// YouTube shows chapters only for a video with at least this many.
const youtubeMinChapters = 3;

/// YouTube wants each chapter at least this long, in seconds.
const youtubeMinChapterLength = 10;

/// A chapter: where it starts and what it is called.
class Chapter {
  /// When it starts, in seconds.
  final double t;

  /// Its name.
  final String name;

  /// A chapter.
  const Chapter(this.t, this.name);

  @override
  String toString() => 'Chapter($t, $name)';
}

/// The chapters in [plan] (its `chapters`), in order. The first starts at
/// 0: the intro and anything before the first labelled line belong to it,
/// because a list of chapters has to begin at the start of the video.
/// Chapters past [length], or with no name, are left out.
List<Chapter> chaptersOf(Map<String, Object?> plan, {double? length}) {
  final end = length ?? (plan['length'] as num?)?.toDouble();
  final found = <Chapter>[
    for (final c in (plan['chapters'] as List? ?? const []))
      if (c is Map && '${c['name'] ?? ''}'.trim().isNotEmpty)
        Chapter(
          math.max(0, (c['t'] as num?)?.toDouble() ?? 0),
          '${c['name']}'.trim(),
        ),
  ]..sort((a, b) => a.t.compareTo(b.t));
  final inside = [
    for (final c in found)
      if (end == null || c.t < end) c,
  ];
  if (inside.isEmpty) return const [];
  return [Chapter(0, inside.first.name), ...inside.skip(1)];
}

/// A time as YouTube reads it in a description: `0:00`, `1:05`, `1:02:03`,
/// to the nearest second.
String chapterTime(double seconds) {
  final total = math.max(0, seconds.round());
  final h = total ~/ 3600, m = total ~/ 60 % 60, s = total % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
}

/// Why YouTube would not show [chapters] for a video of [length] seconds:
/// it needs at least three, the first at 0:00, each at least ten seconds
/// long. Null when it would. Measured on the times as the list writes them,
/// to the whole second.
String? youtubeChaptersProblem(List<Chapter> chapters, double length) {
  if (chapters.isEmpty) {
    return 'no line has a chapter; put "chapter": "Name" on the lines that '
        'start one';
  }
  if (chapters.length < youtubeMinChapters) {
    return 'YouTube needs at least $youtubeMinChapters chapters, and there '
        '${chapters.length == 1 ? 'is 1' : 'are ${chapters.length}'}';
  }
  final starts = [for (final c in chapters) c.t.round()];
  final end = length.floor();
  for (var i = 0; i < chapters.length; i++) {
    final next = i + 1 < chapters.length ? starts[i + 1] : end;
    final long = next - starts[i];
    if (long < youtubeMinChapterLength) {
      return 'the chapter "${chapters[i].name}" is $long s long, and YouTube '
          'needs each to be at least $youtubeMinChapterLength s';
    }
  }
  return null;
}

/// [chapters] as a YouTube description lists them: one `0:00 Name` a line.
String chaptersText(List<Chapter> chapters) => [
  for (final c in chapters) '${chapterTime(c.t)} ${c.name}',
].map((l) => '$l\n').join();

/// FFmpeg's metadata file for [chapters] in a video of [length] seconds,
/// with the times in milliseconds. Each chapter ends where the next begins,
/// the last at the end of the video.
String chaptersFfmetadata(List<Chapter> chapters, double length) {
  String esc(String s) => s.replaceAllMapped(
    RegExp(r'[=;#\\\n]'),
    (m) => m[0] == '\n' ? '\\\n' : '\\${m[0]}',
  );
  int ms(double s) => (s * 1000).round();
  final out = StringBuffer(';FFMETADATA1\n');
  for (var i = 0; i < chapters.length; i++) {
    final start = ms(chapters[i].t);
    final end = i + 1 < chapters.length
        ? ms(chapters[i + 1].t)
        : math.max(ms(length), start + 1);
    out.write(
      '[CHAPTER]\nTIMEBASE=1/1000\nSTART=$start\nEND=$end\n'
      'title=${esc(chapters[i].name)}\n',
    );
  }
  return '$out';
}

// ── The poster image ─────────────────────────────────────────────────────

/// The frame chosen for the poster image, and the title to set over it.
class ThumbnailPick {
  /// When, in seconds on the video's clock.
  final double at;

  /// A title to set large over the frame, or null for the bare frame.
  final String? title;

  /// How it was chosen, for the log: `at 12.4 s`, `line 3`, `first focus`.
  final String how;

  /// A pick.
  const ThumbnailPick(this.at, this.title, this.how);
}

/// How long after a `focus` or `lift` starts the poster frame is taken:
/// the camera has closed in and the part stands out.
const thumbnailSettle = 0.6;

/// The size of the poster image for a format of [width] x [height] pixels:
/// 1280x720 for 16:9, which is YouTube's size, and the format's own for the
/// others.
(int, int) thumbnailSize(int width, int height) =>
    width * 9 == height * 16 ? (1280, 720) : (width, height);

/// Which side of a poster image a title takes in a narrated reel, the
/// phone taking the rest.
enum PosterSide {
  /// The title down the left, the phone on the right: wide and square.
  left,

  /// The title across the top, the phone below: tall and portrait.
  top,
}

/// The side a title takes in a poster image of a format [width] x [height]
/// pixels: the top of a tall frame, the left of any other.
PosterSide posterSide(int width, int height) =>
    height > width * 1.1 ? PosterSide.top : PosterSide.left;

/// How a narrated reel is drawn as a poster image rather than as a video: the
/// spoken line never (a frame caught mid-sentence reads as a caption), and,
/// with a title, no step label either, and the phone laid out to leave one
/// side to the title ([posterSide]) and drawn a little larger.
class PosterStyle {
  /// Whether a title is to be set over the frame.
  final bool titled;

  /// A style.
  const PosterStyle({required this.titled});
}

double? _number(Object? v) => v is num ? v.toDouble() : double.tryParse('$v');

/// The moment a `lines` action has landed, [offset] seconds after it
/// starts: a tap has pressed, a focus has closed in, a screen has arrived.
double _landed(Map<String, Object?> action) {
  final t = (action['t']! as num).toDouble();
  final e = (action['e'] as num?)?.toDouble();
  final after = switch (action['kind']) {
    'focus' || 'lift' => thumbnailSettle,
    'tap' => 0.25,
    'type' => 0.5,
    'go' => 0.42,
    'scroll' => 0.8,
    _ => 0.3,
  };
  return e == null ? t + after : math.min(t + after, e - 0.05);
}

/// Which frame is the poster image, from the spec's `thumbnail`:
///
/// - a number: that time, in seconds;
/// - `{"line": n}`: the moment line `n` (counted from 1) lands its first
///   action, or the middle of the line when it has none;
/// - `{"at": 12.4}`, the same as a number, and either with a `"title"` to
///   set over the frame;
/// - nothing: the first `focus` or `lift` a moment after it starts, else 40%
///   of the way in;
/// - `false`: no poster image.
///
/// [plan] is the narrated plan (null for a reel with no `lines`, which can
/// only be asked for by time). [length] is the video's. Throws a
/// [FormatException] saying what is wrong with the key.
ThumbnailPick? pickThumbnail(
  Object? key, {
  Map<String, Object?>? plan,
  required double length,
}) {
  if (key == false) return null;
  List<Map<String, Object?>> actions() => [
    for (final a in (plan?['actions'] as List? ?? const []))
      if (a is Map<String, Object?> && a['implicit'] != true) a,
  ];
  double bound(double t, String what) {
    if (t < 0 || t > length) {
      throw FormatException(
        'thumbnail: $what is outside the video, which runs '
        '${length.toStringAsFixed(1)} s',
      );
    }
    return t;
  }

  String? title;
  Object? time = key;
  if (key is Map) {
    final t = '${key['title'] ?? ''}'.trim();
    title = t.isEmpty ? null : t;
    if (key['at'] != null && key['line'] != null) {
      throw const FormatException('thumbnail: give "at" or "line", not both');
    }
    if (key['line'] != null) {
      final n = key['line'];
      final lines = (plan?['lines'] as List?)?.cast<Map<String, Object?>>();
      if (lines == null) {
        throw const FormatException(
          'thumbnail: "line" needs a narrated reel (one with lines)',
        );
      }
      if (n is! int || n < 1 || n > lines.length) {
        throw FormatException(
          'thumbnail: there is no line $n; the reel has ${lines.length}',
        );
      }
      final mine = [
        for (final a in actions())
          if (a['line'] == n - 1) a,
      ];
      final line = lines[n - 1];
      final s = (line['s']! as num).toDouble();
      final e = (line['e']! as num).toDouble();
      final at = mine.isEmpty ? (s + e) / 2 : _landed(mine.first);
      return ThumbnailPick(
        at.clamp(0, math.max(0, length - 0.05)).toDouble(),
        title,
        'line $n',
      );
    }
    time = key['at'];
    if (time == null && title == null && key.isNotEmpty) {
      throw const FormatException(
        'thumbnail: give a time, {"at": seconds}, or {"line": n}',
      );
    }
  }
  if (time != null) {
    final t = _number(time);
    if (t == null) {
      throw FormatException('thumbnail: "$time" is not a time in seconds');
    }
    return ThumbnailPick(
      bound(t, '$t s'),
      title,
      'at ${t == t.roundToDouble() ? t.round() : t} s',
    );
  }
  for (final a in actions()) {
    if (a['kind'] == 'focus' || a['kind'] == 'lift') {
      return ThumbnailPick(
        math.min(_landed(a), math.max(0, length - 0.05)),
        title,
        'first ${a['kind']}',
      );
    }
  }
  return ThumbnailPick(length * 0.4, title, '40% in');
}

// ── Loops ────────────────────────────────────────────────────────────────

/// The shortest a loop can be, in seconds.
const loopMinLength = 1.0;

/// How long the end of a loop is blended into its start so it does not
/// jump, in seconds.
const loopCrossfade = 0.3;

/// A GIF larger than this, in bytes, is reported as too big: a loop of five
/// seconds at 800 pixels comes out far under it, and a busier or longer one
/// can pass it.
const loopGifBudget = 8 * 1024 * 1024;

/// A stretch of a video, in seconds, to cut as a loop.
class LoopSpan {
  /// Where it starts.
  final double from;

  /// Where it ends.
  final double to;

  /// A span.
  const LoopSpan(this.from, this.to);

  /// How long it is.
  double get length => to - from;

  @override
  String toString() => '$from-$to';

  @override
  bool operator ==(Object other) =>
      other is LoopSpan && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);
}

double? _clockSeconds(String text) {
  final parts = text.split(':');
  if (parts.length > 3) return null;
  var total = 0.0;
  for (final p in parts) {
    final v = double.tryParse(p);
    if (v == null || v < 0) return null;
    total = total * 60 + v;
  }
  return total;
}

/// The stretch a `--loop` flag or a spec's `loop` names: `"4.5-9.2"` (or
/// `"0:04.5-0:09"`) or `{"from": 4.5, "to": 9.2}`. With [length], the
/// stretch must lie inside the video. It must be at least [loopMinLength]
/// long. Throws a [FormatException] saying what is wrong.
LoopSpan parseLoopSpan(Object? value, {double? length}) {
  double? from, to;
  if (value is Map) {
    from = _number(value['from']);
    to = _number(value['to']);
    if (from == null || to == null) {
      throw const FormatException(
        'loop: give "from" and "to" in seconds, like {"from": 4.5, "to": 9.2}',
      );
    }
  } else {
    final m = RegExp(
      r'^\s*([\d:.]+)\s*s?\s*[-–—]\s*([\d:.]+)\s*s?\s*$',
    ).firstMatch('$value');
    if (m != null) {
      from = _clockSeconds(m[1]!);
      to = _clockSeconds(m[2]!);
    }
    if (from == null || to == null) {
      throw FormatException(
        'loop: could not read "$value"; give the start and end in seconds, '
        'like 4.5-9.2',
      );
    }
  }
  if (to <= from) {
    throw FormatException('loop: $to s ends before it starts at $from s');
  }
  if (to - from < loopMinLength) {
    throw FormatException(
      'loop: ${(to - from).toStringAsFixed(1)} s is too short; a loop needs '
      'at least ${loopMinLength.round()} s',
    );
  }
  if (length != null && to > length + 0.001) {
    throw FormatException(
      'loop: $to s is past the end of the video, which runs '
      '${length.toStringAsFixed(1)} s',
    );
  }
  return LoopSpan(from, to);
}

/// The frames of a loop, worked out once. The span is drawn as [total]
/// frames, and the last [fade] of them are blended into the first [fade],
/// so the loop has [length] frames and its last frame is followed by what
/// comes just before the blend begins.
class LoopFrames {
  /// How many frames are drawn.
  final int total;

  /// How many of them are blended.
  final int fade;

  /// The frames per second.
  final int fps;

  /// The span they come from.
  final LoopSpan span;

  const LoopFrames._(this.span, this.fps, this.total, this.fade);

  /// The frames of [span] at [fps] frames a second, blending the last
  /// [loopCrossfade] seconds (a third of the span at most).
  factory LoopFrames.of(LoopSpan span, int fps) {
    final total = math.max(2, (span.length * fps).round());
    final fade = math.min((loopCrossfade * fps).round(), total ~/ 3);
    return LoopFrames._(span, fps, total, fade);
  }

  /// The frames in the loop itself.
  int get length => total - fade;

  /// The video time frame [k] of those drawn is taken at.
  double timeOf(int k) => span.from + k / fps;

  /// Where drawn frame [k] goes in the loop: the first [fade] frames and
  /// the last [fade] are one frame each, blended, at the same place.
  int slot(int k) => k < length ? k : k - length;

  /// How much of the start's frame is in the blended frame [j] (0 to
  /// [fade] - 1): none in the first, so the loop carries on from the frame
  /// before it, and more each frame, until the start stands alone.
  double headWeight(int j) => fade == 0 ? 1 : j / fade;
}

/// The size of a loop's frames for a format of [width] x [height] pixels
/// with [longSide] pixels on the long side, each rounded to an even number
/// as H.264 needs.
(int, int) loopSize(int width, int height, int longSide) {
  final scale = longSide / math.max(width, height);
  int even(int v) => math.max(2, (v * scale / 2).round() * 2);
  return (even(width), even(height));
}

// ── What a render is asked to deliver ────────────────────────────────────

/// What a render makes beside the final video, as the command line, the
/// studio and a render job each ask for it.
class DeliverOptions {
  /// Write the chapters.
  final bool chapters;

  /// Write the poster image.
  final bool thumbnail;

  /// The loop: null follows the spec's `loop` (none if it has none), `off`
  /// makes none, anything else is the stretch, like `4.5-9.2`.
  final String? loop;

  /// The pixels on a loop's long side.
  final int loopWidth;

  /// The frames a second of a loop.
  final int loopFps;

  /// The loop's default width.
  static const defaultLoopWidth = 800;

  /// The loop's default frame rate.
  static const defaultLoopFps = 20;

  /// Options; the defaults make chapters and the poster image, and the
  /// loop the spec asks for.
  const DeliverOptions({
    this.chapters = true,
    this.thumbnail = true,
    this.loop,
    this.loopWidth = defaultLoopWidth,
    this.loopFps = defaultLoopFps,
  });

  /// Reads the `BLAQ_REEL_*` defines (empty strings for the ones not
  /// given): `off` turns chapters and the poster image off.
  factory DeliverOptions.fromDefines({
    String chapters = '',
    String thumbnail = '',
    String loop = '',
    int loopWidth = 0,
    int loopFps = 0,
  }) => DeliverOptions(
    chapters: chapters != 'off',
    thumbnail: thumbnail != 'off',
    loop: loop.isEmpty ? null : loop,
    loopWidth: loopWidth == 0 ? defaultLoopWidth : loopWidth,
    loopFps: loopFps == 0 ? defaultLoopFps : loopFps,
  );

  /// Reads a render job the studio left for the worker (see [toJob]).
  factory DeliverOptions.fromJob(Map<String, Object?> job) => DeliverOptions(
    chapters: job['chapters'] != false,
    thumbnail: job['thumbnail'] != false,
    loop: job['loop'] is String ? job['loop']! as String : null,
    loopWidth: (job['loopWidth'] as num?)?.toInt() ?? defaultLoopWidth,
    loopFps: (job['loopFps'] as num?)?.toInt() ?? defaultLoopFps,
  );

  /// Reads the studio's query (`chapters=0`, `thumbnail=0`,
  /// `loop=4.5-9.2` or `loop=off`, `loopWidth`, `loopFps`).
  factory DeliverOptions.fromQuery(Map<String, String> q) => DeliverOptions(
    chapters: q['chapters'] != '0',
    thumbnail: q['thumbnail'] != '0',
    loop: (q['loop'] ?? '').isEmpty ? null : q['loop'],
    loopWidth: int.tryParse(q['loopWidth'] ?? '') ?? defaultLoopWidth,
    loopFps: int.tryParse(q['loopFps'] ?? '') ?? defaultLoopFps,
  );

  /// The `BLAQ_REEL_*` defines for what differs from the defaults.
  Map<String, String> toDefines() => {
    if (!chapters) 'BLAQ_REEL_CHAPTERS': 'off',
    if (!thumbnail) 'BLAQ_REEL_THUMBNAIL': 'off',
    'BLAQ_REEL_LOOP': ?loop,
    if (loopWidth != defaultLoopWidth) 'BLAQ_REEL_LOOP_WIDTH': '$loopWidth',
    if (loopFps != defaultLoopFps) 'BLAQ_REEL_LOOP_FPS': '$loopFps',
  };

  /// The same as keys of a render job for the worker.
  Map<String, Object?> toJob() => {
    'chapters': chapters,
    'thumbnail': thumbnail,
    'loop': ?loop,
    'loopWidth': loopWidth,
    'loopFps': loopFps,
  };

  /// Throws a [FormatException] saying what is wrong with the loop's
  /// stretch, width or frame rate. [length], when known, is the video's.
  void validate({double? length}) {
    if (loop != null && loop != 'off') parseLoopSpan(loop, length: length);
    if (loopWidth < 160 || loopWidth > 3840) {
      throw FormatException(
        'loop width: $loopWidth is out of range; use 160 to 3840 pixels',
      );
    }
    if (loopFps < 5 || loopFps > 60) {
      throw FormatException(
        'loop frame rate: $loopFps is out of range; use 5 to 60',
      );
    }
  }
}
