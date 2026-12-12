// How far a render, stills or an export has got, said as it goes: the
// stage, frames done of all, the share, the speed, the time left and the
// time so far. On a terminal one line is kept up to date; otherwise (an
// agent running it out of sight) a line every [RenderProgress.every] and
// at every change of stage. The same is written to `progress.json` beside
// the output, for anyone to read at any moment.
import 'dart:convert';
import 'dart:io';

/// The stages a render goes through, in order.
enum RenderStage {
  /// Launching the app, up to its first frame.
  starting('starting'),

  /// Playing the frames through once before drawing them.
  warmingUp('warming up'),

  /// Drawing and capturing the frames.
  drawing('drawing'),

  /// Closing the video and mixing its sound.
  finishing('finishing'),

  /// Written.
  done('done');

  const RenderStage(this.words);

  /// How the line says it.
  final String words;
}

/// The progress of one render (or the frames of a whole export).
class RenderProgress {
  /// Progress for [what] (the film, or a job), written to [file] when
  /// given, told through [out] (stdout's, by default).
  RenderProgress(
    this.what, {
    this.file,
    bool? live,
    this.every = const Duration(seconds: 15),
    void Function(String text)? out,
    DateTime Function()? clock,
  }) : live = live ?? stdout.hasTerminal,
       _out = out ?? stdout.write,
       _clock = clock ?? DateTime.now {
    _started = _clock();
    _shownAt = _started;
  }

  /// What is being made.
  final String what;

  /// Where the progress is kept, as JSON; null for nowhere.
  final String? file;

  /// Whether one line is kept up to date in place (a terminal).
  final bool live;

  /// How often a line is said when not [live].
  final Duration every;

  final void Function(String) _out;
  final DateTime Function() _clock;
  late final DateTime _started;
  late DateTime _shownAt;
  var _onLine = false;

  /// The stage now.
  RenderStage stage = RenderStage.starting;

  /// Frames done and all of them, in this stage.
  int done = 0, total = 0;

  /// Seconds after the start when the drawing ended (the stage moved on
  /// from [RenderStage.drawing]); null until then.
  double? drawnAt;

  /// What the stage is about, said after it (`file 2 of 6: 9x16`).
  String detail = '';

  final _samples = <(DateTime, int)>[];

  static final _frame = RegExp(r'frame (\d+) of (\d+)');
  static final _warm = RegExp(r'warming up: (\d+)/(\d+)');
  static final _planned = RegExp(r'(\d+) frames');

  /// A line the app printed: progress moves the line on; anything else is
  /// said as it is (true: it was progress).
  bool feed(String text) {
    if (_warm.firstMatch(text) case final m?) {
      update(RenderStage.warmingUp, int.parse(m[1]!), int.parse(m[2]!));
      return true;
    }
    if (_frame.firstMatch(text) case final m?) {
      update(RenderStage.drawing, int.parse(m[1]!), int.parse(m[2]!));
      return true;
    }
    if (text.startsWith('warm-up pass')) {
      update(RenderStage.drawing, 0, total);
      return true;
    }
    if (text.startsWith('closing the clip')) {
      update(RenderStage.finishing, total, total);
      return true;
    }
    if (text.startsWith('rendering ')) {
      final m = _planned.firstMatch(text);
      if (m != null) total = int.parse(m[1]!);
    }
    say(text);
    return false;
  }

  /// Where it stands now: [stage], [done] of [total].
  void update(RenderStage stage, int done, int total) {
    final now = _clock();
    final changed = stage != this.stage;
    if (changed) _samples.clear();
    if (changed && this.stage == RenderStage.drawing) drawnAt = elapsed;
    this.stage = stage;
    this.done = done;
    this.total = total;
    _samples
      ..add((now, done))
      ..removeWhere((s) => now.difference(s.$1) > const Duration(seconds: 20));
    if (changed || live || now.difference(_shownAt) >= every) _show(now);
  }

  /// Frames a second, over the last twenty seconds of this stage; null
  /// before there are two samples apart.
  double? get rate {
    if (_samples.length < 2) return null;
    final (t0, n0) = _samples.first;
    final (t1, n1) = _samples.last;
    final s = t1.difference(t0).inMilliseconds / 1000;
    return s <= 0.2 || n1 <= n0 ? null : (n1 - n0) / s;
  }

  /// Seconds left in this stage at [rate]; null when not known.
  double? get left {
    final r = rate;
    return r == null || total <= done ? null : (total - done) / r;
  }

  /// Seconds since it started.
  double get elapsed => _clock().difference(_started).inMilliseconds / 1000;

  /// The progress as one line.
  String get line {
    final pct = total == 0 ? '' : '  ${(done / total * 100).floor()}%';
    final r = rate, l = left;
    return [
      '  ${stage.words}${detail.isEmpty ? '' : ' ($detail)'}'
          '${total == 0 ? '' : '  $done/$total frames$pct'}',
      if (r != null) '${r.toStringAsFixed(r < 10 ? 1 : 0)} frames/s',
      if (l != null) '${clock(l)} left',
      '${clock(elapsed)} so far',
    ].join('  ·  ');
  }

  /// The progress as `progress.json` holds it.
  Map<String, Object?> toJson() => {
    'what': what,
    'stage': stage.words,
    if (detail.isNotEmpty) 'detail': detail,
    'done': done,
    'total': total,
    if (total > 0) 'percent': (done / total * 100).floor(),
    if (rate != null) 'framesPerSecond': double.parse(rate!.toStringAsFixed(2)),
    if (left != null) 'secondsLeft': left!.round(),
    'secondsSoFar': elapsed.round(),
    'updated': _clock().toIso8601String(),
  };

  /// Says [text] on a line of its own, keeping the progress line below it.
  void say(String text) {
    if (_onLine) {
      _out('\r\x1b[K');
      _onLine = false;
    }
    _out('  $text\n');
  }

  void _show(DateTime now) {
    _shownAt = now;
    if (live) {
      _out('\r\x1b[K$line');
      _onLine = true;
    } else {
      _out('$line\n');
    }
    _write();
  }

  void _write() {
    final f = file;
    if (f == null) return;
    try {
      File(f)
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          const JsonEncoder.withIndent('  ').convert(toJson()),
        );
    } on FileSystemException {
      // Progress is a courtesy: never the reason a render fails.
    }
  }

  /// It is over: [RenderStage.done] (or [failed]), its line ended.
  void finish({bool failed = false}) {
    stage = failed ? RenderStage.finishing : RenderStage.done;
    if (!failed) done = total;
    if (_onLine) _out('\n');
    _onLine = false;
    if (failed) {
      detail = 'failed';
    }
    _write();
  }
}

/// Seconds as `m:ss`, or `h:mm:ss`.
String clock(double seconds) {
  final s = seconds.round();
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, ss = s % 60;
  final two = ss.toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$two' : '$m:$two';
}
