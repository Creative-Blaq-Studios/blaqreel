/// The moments of a narrated reel a look's props can move with: where the
/// chapters start, when the screens change, which line is up and when each
/// word, and each anchor, is said. Worked out from the plan, in seconds on
/// the reel's clock, and pure Dart so the plan's numbers and the engine's
/// agree.
library;

import 'dart:math' as math;

/// A chapter of the walkthrough: the `STEP 01` of the step label.
class LookStep {
  /// Its number, from 1.
  final int n;

  /// Its name.
  final String name;

  /// When it starts, and when the next starts (the end of the voice for
  /// the last).
  final double s, e;

  /// A step.
  const LookStep(this.n, this.name, this.s, this.e);
}

/// One word of the spoken line.
class LookWord {
  /// The word.
  final String w;

  /// When it starts and ends being said.
  final double s, e;

  /// Whether it belongs to an anchor (a `[bracketed]` part of the script).
  final bool anchor;

  /// A word.
  const LookWord(this.w, this.s, this.e, {this.anchor = false});
}

/// One line of the script, with when it is on screen.
class LookLine {
  /// The line's text, as said.
  final String text;

  /// When it comes on screen and when the next takes its place.
  final double s, e;

  /// Its words with their times.
  final List<LookWord> words;

  /// A line.
  const LookLine(this.text, this.s, this.e, this.words);
}

/// The beats of a reel.
class LookBeats {
  /// How long the intro runs before the voice starts.
  final double intro;

  /// When the end card starts (the reel's length when there is none).
  final double end;

  /// The reel's length, the end card included.
  final double length;

  /// When the payoff begins: the last chapter's start when the script has
  /// two or more, else the last couple of lines. A look that holds the
  /// product back brings it in here.
  final double payoff;

  /// The chapters, in order. Empty when the script names none.
  final List<LookStep> steps;

  /// When the screen changes (not counting the first screen or the end
  /// card), in order. A look cuts or moves on these.
  final List<double> cuts;

  /// The lines, in order.
  final List<LookLine> lines;

  /// When each anchor is first said, in order.
  final List<double> anchors;

  /// A reel's beats.
  const LookBeats({
    this.intro = 0,
    this.end = 0,
    this.length = 0,
    this.payoff = 0,
    this.steps = const [],
    this.cuts = const [],
    this.lines = const [],
    this.anchors = const [],
  });

  /// No beats: a painter drawn without a plan.
  static const none = LookBeats();

  /// The beats in [plan], the map `narrationPlan` returns.
  factory LookBeats.fromPlan(Map<String, Object?> plan) {
    double n(Object? x) => (x! as num).toDouble();
    List<Map<String, Object?>> list(String key) =>
        ((plan[key] as List?) ?? const []).cast<Map<String, Object?>>();

    final length = n(plan['length']);
    final scenes = list('scenes');
    final endAt = scenes
        .where((s) => s['screen'] == 'end')
        .map((s) => n(s['s']));
    final end = endAt.isEmpty ? length : endAt.first;
    final cuts = <double>[
      for (var i = 1; i < scenes.length; i++)
        if (scenes[i]['screen'] != 'end') n(scenes[i]['s']),
    ];

    final lines = <LookLine>[];
    final anchors = <double>[];
    for (final l in list('lines')) {
      final show = (l['show'] as Map?)?.cast<String, Object?>();
      final words = [
        for (final w in (l['words']! as List).cast<Map<String, Object?>>())
          LookWord(
            '${w['w']}',
            n(w['s']),
            n(w['e']),
            anchor: w['anchor'] != null,
          ),
      ];
      if (words.isEmpty) continue;
      lines.add(
        LookLine(
          '${l['text']}',
          show == null ? words.first.s : n(show['s']),
          show == null ? words.last.e : n(show['e']),
          words,
        ),
      );
      for (final a in (l['anchors']! as List).cast<Map<String, Object?>>()) {
        anchors.add(n(a['s']));
      }
    }

    final chapters = list('chapters');
    final steps = <LookStep>[
      for (var i = 0; i < chapters.length; i++)
        LookStep(
          (chapters[i]['n']! as num).toInt(),
          '${chapters[i]['name']}',
          n(chapters[i]['t']),
          i + 1 < chapters.length ? n(chapters[i + 1]['t']) : end,
        ),
    ];

    // The payoff: the last chapter when there are two or more, else the
    // last couple of lines.
    final double payoff;
    if (steps.length >= 2) {
      payoff = steps.last.s;
    } else if (lines.length >= 3) {
      payoff = lines[lines.length - 2].s;
    } else {
      payoff = lines.isEmpty ? 0 : lines.first.s;
    }

    return LookBeats(
      intro: n(plan['intro']),
      end: end,
      length: length,
      payoff: payoff,
      steps: steps,
      cuts: cuts,
      lines: lines,
      anchors: anchors..sort(),
    );
  }

  /// The chapter in force at [t]; null before the first.
  LookStep? stepAt(double t) {
    LookStep? found;
    for (final s in steps) {
      if (t >= s.s) found = s;
    }
    return found;
  }

  /// The index in [lines] of the line on screen at [t]; the last one that
  /// has started, or -1 before the first.
  int lineIndexAt(double t) {
    var found = -1;
    for (var i = 0; i < lines.length; i++) {
      if (t >= lines[i].s) found = i;
    }
    return found;
  }

  /// The line on screen at [t], or null.
  LookLine? lineAt(double t) {
    final i = lineIndexAt(t);
    return i < 0 ? null : lines[i];
  }

  /// Seconds since the last cut at or before [t]; infinity before the
  /// first.
  double sinceCut(double t) => _since(cuts, t);

  /// Seconds until the next cut after [t]; infinity after the last.
  double untilCut(double t) {
    for (final c in cuts) {
      if (c > t) return c - t;
    }
    return double.infinity;
  }

  /// How many cuts have happened by [t].
  int cutsBy(double t) => cuts.where((c) => c <= t).length;

  /// Seconds since an anchor was last started being said; infinity before
  /// the first.
  double sinceAnchor(double t) => _since(anchors, t);

  /// How many anchors have started by [t].
  int anchorsBy(double t) => anchors.where((a) => a <= t).length;

  /// Every word's start, in order.
  List<double> get wordStarts => [
    for (final l in lines)
      for (final w in l.words) w.s,
  ];

  /// Seconds since a word was last started being said; infinity before the
  /// first.
  double sinceWord(double t) => _since(wordStarts, t);

  /// How many words have started by [t].
  int wordsBy(double t) => wordStarts.where((w) => w <= t).length;

  /// How far through the reel's voice [t] is, 0 to 1.
  double progress(double t) {
    final span = end - intro;
    return span <= 0 ? 0 : ((t - intro) / span).clamp(0.0, 1.0);
  }

  static double _since(List<double> times, double t) {
    var found = double.infinity;
    for (final x in times) {
      if (x <= t) found = math.min(found, t - x);
    }
    return found;
  }
}
