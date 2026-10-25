// What a layer over the frame can draw besides words and a logo: the kit's
// icons (one, or a row), a clock face and a curve through labelled points;
// how each plays (a ring working round an icon, the icons lighting in turn,
// the clock running, the curve drawing); a ribbon; and the moves toward
// another layer (a callout's dashed line, a convergence, a flow, a dock).
//
// Pure Dart: the scene script, the editor and the renderer read the same
// timing from here.
import 'dart:math' as math;

import 'words.dart' show easeOutBack, easeOutCubic, smoothStep;

/// What a layer over the frame draws in place of words.
enum FigureKind {
  /// One of the kit's icons, or several in a row (`icon mic users`).
  icon('icon', 'one of the kit\'s icons, or several in a row'),

  /// A clock face (`clock`).
  clock('clock', 'a clock face'),

  /// A rising line through a point a label (`curve "Spend|Say it|Done"`).
  curve('curve', 'a rising line through a point a label'),

  /// A thick ribbon of the accent weaving through the frame (`ribbon`).
  ribbon('ribbon', 'a ribbon of the accent weaving through the frame');

  const FigureKind(this.key, this.about);

  /// How a scene file writes it.
  final String key;

  /// What it draws.
  final String about;

  /// The kind called [key], or null.
  static FigureKind? tryParse(String? key) {
    for (final k in values) {
      if (k.key == key) return k;
    }
    return null;
  }
}

/// One way a figure plays, from [at] for [length]: a ring working round an
/// icon, icons lighting [each] apart, a clock's hands making [turns], a
/// curve drawing.
class FigurePlay {
  /// A play.
  const FigurePlay({
    required this.at,
    this.length = 1,
    this.each = 0,
    this.turns = defaultTurns,
  });

  /// How many turns a clock's minute hand makes when a line does not say.
  static const defaultTurns = 12.0;

  /// When it starts, in seconds.
  final double at;

  /// How long it plays, in seconds.
  final double length;

  /// For icons lighting: the time between one and the next.
  final double each;

  /// For a clock: how many times its minute hand goes round.
  final double turns;

  /// As a scene file holds it.
  Map<String, Object?> toJson() => {
    'at': at,
    if (length != 1) 'for': length,
    if (each != 0) 'each': each,
    if (turns != defaultTurns) 'turns': turns,
  };

  /// Reads [toJson]'s form; null for null.
  static FigurePlay? fromJson(Object? j) {
    if (j is! Map) return null;
    double? n(String k) => (j[k] as num?)?.toDouble();
    return FigurePlay(
      at: n('at') ?? 0,
      length: n('for') ?? 1,
      each: n('each') ?? 0,
      turns: n('turns') ?? defaultTurns,
    );
  }

  /// How far through it [t] is, 0 to 1.
  double progress(double t) =>
      length <= 0 ? (t >= at ? 1.0 : 0.0) : ((t - at) / length).clamp(0.0, 1.0);
}

/// How a working ring stands at [t]: how much shows (in over 0.2 s, out
/// over the last 0.2 s) and where its arc's head is, in turns.
({double shows, double turn}) workingAt(FigurePlay p, double t) {
  if (t < p.at || t > p.at + p.length) return (shows: 0, turn: 0);
  final age = t - p.at;
  final shows = math.min(
    smoothStep((age / 0.2).clamp(0.0, 1.0)),
    smoothStep(((p.length - age) / 0.2).clamp(0.0, 1.0)),
  );
  // About a turn and a half a second, steady: a loader.
  return (shows: shows, turn: age * 1.4);
}

/// How icon [i] of a row stands at [t] while they light in turn: before
/// its turn dim, at its turn lit in the accent (with a small pop), after it
/// back to its own colour; the last one stays lit. [lit] is 0 to 1 (the
/// accent), [dim] 0 to 1 (how faint), [scale] its pop.
({double lit, double dim, double scale}) lightAt(
  FigurePlay p,
  int i,
  int count,
  double t,
) {
  final start = p.at + i * p.each;
  final age = t - start;
  if (age < 0) return (lit: 0, dim: 1, scale: 1);
  final into = smoothStep((age / 0.25).clamp(0.0, 1.0));
  final last = i == count - 1;
  final out = last || p.each <= 0
      ? 0.0
      : smoothStep(((age - p.each) / 0.25).clamp(0.0, 1.0));
  final pop = age < 0.35 ? easeOutBack((age / 0.35).clamp(0.0, 1.0), 1.2) : 1.0;
  return (lit: into * (1 - out), dim: 1 - into, scale: 0.88 + 0.12 * pop);
}

/// How a clock stands at [t] while it runs: how many turns its minute hand
/// has made (easing in and out), and how much of the ring round it has
/// filled, 0 to 1.
({double turns, double ring}) runAt(FigurePlay p, double t) {
  final k = p.progress(t);
  final e = k * k * (3 - 2 * k);
  return (turns: p.turns * e, ring: e);
}

/// How far a curve has drawn at [t], 0 to 1, on an ease with no jolt at
/// either end.
double drawAt(FigurePlay p, double t) => smoothStep(p.progress(t));

/// How a label of a curve stands once the line reaches it: from 0 (not
/// reached) to 1 (in place), springing a little as it lands.
double pointAt(double drawn, double place) {
  final k = ((drawn - place) / 0.12).clamp(0.0, 1.0);
  return easeOutBack(k, 1.4);
}

/// Where the points of a curve with [n] labels sit along it, 0 to 1 of
/// the way: spread evenly, a little in from each end.
List<double> curvePlaces(int n) => [
  for (var i = 0; i < n; i++) n == 1 ? 0.5 : 0.12 + 0.76 * i / (n - 1),
];

/// The labels a curve's words hold: `Spend|Say it|Done`.
List<String> curveLabels(String raw) => [
  for (final s in raw.split('|'))
    if (s.trim().isNotEmpty) s.trim(),
];

/// A move toward another layer of the scene ([target], by id), from [at]
/// over [length]: a callout's dashed line from words to what they name, a
/// part converging on a hub or flowing into the mark and out of it, a
/// ribbon straightening into a part, a logo docking into one.
class TargetClip {
  /// A clip.
  const TargetClip({
    required this.target,
    required this.at,
    this.length = defaultLength,
  });

  /// How long a callout takes to draw when a line does not say: 0.5 s.
  static const defaultLength = 0.5;

  /// How long a convergence, a flow, a ribbon going into a part or a logo
  /// docking takes when a line does not say: 0.8 s.
  static const moveLength = 0.8;

  /// The layer it goes to, by id.
  final String target;

  /// When it starts, and how long it takes, in seconds.
  final double at, length;

  /// As a scene file holds it.
  Map<String, Object?> toJson() => {'target': target, 'at': at, 'for': length};

  /// Reads [toJson]'s form; null for null.
  static TargetClip? fromJson(Object? j) {
    if (j is! Map) return null;
    return TargetClip(
      target: '${j['target'] ?? ''}',
      at: (j['at'] as num? ?? 0).toDouble(),
      length: (j['for'] as num? ?? defaultLength).toDouble(),
    );
  }

  /// How far it has gone at [t], 0 to 1, fast away and settling.
  double drawnAt(double t) => length <= 0
      ? (t >= at ? 1.0 : 0.0)
      : easeOutCubic(((t - at) / length).clamp(0.0, 1.0));

  /// How far it has gone at [t], 0 to 1, on an ease with no jolt at either
  /// end (a move that starts and lands in view).
  double movedAt(double t) => length <= 0
      ? (t >= at ? 1.0 : 0.0)
      : smoothStep(((t - at) / length).clamp(0.0, 1.0));

  /// Once there, how far it has faded into its target at [t], 0 to 1: it
  /// lies on it for [handRest], then fades over [handOff], so the target
  /// is seen to take over from it.
  double goneAt(double t) =>
      smoothStep(((t - at - length - handRest) / handOff).clamp(0.0, 1.0));

  /// How long a ribbon lies on its part before it fades, in seconds.
  static const handRest = 0.2;

  /// How long it takes to fade into its part, in seconds.
  static const handOff = 0.4;
}
