// A phone moving its parts together (step 6 of the techniques plan): the
// parts fanned out like a hand of cards and settled back, dealt into their
// slots one after another, or the screen exploded into depth and put back
// together. Each part keeps its own path; these add to it.
//
// Pure Dart, as the script's words come from here.
import 'dart:math' as math;

/// How a phone moves its parts together.
enum GroupKind {
  /// They rise and fan out in depth like a hand of cards, then settle back.
  fan('fan', 'they rise and fan out like a hand of cards, then settle back'),

  /// They arrive from above the glass and land in their slots in turn.
  deal('deal', 'they land in their slots one after another, from above'),

  /// They separate into depth, one above the other, then come back together.
  explode('explode', 'they separate into depth, then come back together'),

  /// They circle round the phone on a ring, once, then settle back.
  carousel('carousel', 'they circle round the phone on a ring, then settle');

  const GroupKind(this.key, this.about);

  /// How a scene file writes it.
  final String key;

  /// The word its size is written after: `fan … spread 30°`, `deal in …
  /// each 0.2s`, `explode … depth 120`.
  String get amountWord => switch (this) {
    fan => 'spread',
    deal => 'each',
    explode => 'depth',
    carousel => 'radius',
  };

  /// What it does.
  final String about;

  /// The kind called [key]; [fan] for anything else.
  static GroupKind parse(String? key) =>
      values.firstWhere((k) => k.key == key, orElse: () => fan);
}

/// A phone moving its parts together from [at] over [length] seconds by
/// [amount]: a fan's spread in degrees (24), a deal's time between parts
/// in seconds (0.18), an explode's depth between layers in points (90).
class GroupMove {
  /// A group move.
  const GroupMove({
    required this.kind,
    required this.at,
    this.length = 1.6,
    double? amount,
  }) : amount = amount ?? 0;

  /// What they do.
  final GroupKind kind;

  /// When it starts, and how long it lasts (a deal: how long each part
  /// takes to land), in seconds.
  final double at, length;

  /// Its size; 0 for the kind's own.
  final double amount;

  /// The kind's own size.
  double get size => amount != 0
      ? amount
      : switch (kind) {
          GroupKind.fan => 24,
          GroupKind.deal => 0.18,
          GroupKind.explode => 90,
          GroupKind.carousel => 300,
        };

  /// How long it lasts when a scene does not say, for [kind].
  static double defaultLength(GroupKind kind) => switch (kind) {
    GroupKind.deal => 0.6,
    GroupKind.carousel => 4,
    _ => 1.6,
  };

  /// As a scene file holds it.
  Map<String, Object?> toJson() => {
    'kind': kind.key,
    'at': at,
    if (length != defaultLength(kind)) 'for': length,
    if (amount != 0) 'amount': amount,
  };

  /// Reads [toJson]'s form.
  static GroupMove fromJson(Map<String, Object?> j) {
    final kind = GroupKind.parse(j['kind'] as String?);
    return GroupMove(
      kind: kind,
      at: (j['at'] as num?)?.toDouble() ?? 0,
      length: (j['for'] as num?)?.toDouble() ?? defaultLength(kind),
      amount: (j['amount'] as num?)?.toDouble(),
    );
  }

  /// What it adds to part [i] of [n] at [t]: a move (points: right, down,
  /// toward the viewer), a turn about z (degrees), and how much of the part
  /// shows (a dealt part shows nothing before its turn). [ease] is the
  /// smooth curve and [spring] the spring, from 0 to 1.
  ({double x, double y, double z, double turn, double opacity}) offsetAt(
    int i,
    int n,
    double t,
    double Function(double) ease,
    double Function(double) spring,
  ) {
    const none = (x: 0.0, y: 0.0, z: 0.0, turn: 0.0, opacity: 1.0);
    switch (kind) {
      // Round the phone's middle: where, the stage works out (it knows the
      // slots); see [carouselAt].
      case GroupKind.carousel:
        return none;
      case GroupKind.deal:
        // Each lands in turn, from high above its slot, with a small bounce.
        final start = at + i * size;
        if (t < start) return (x: 0, y: -60, z: 420, turn: 0, opacity: 0);
        final p = length <= 0 ? 1.0 : ((t - start) / length).clamp(0.0, 1.0);
        final fall = 1 - spring(p);
        return (
          x: 0,
          y: -60 * fall,
          z: 420 * fall,
          turn: 0,
          opacity: (p / 0.3).clamp(0.0, 1.0),
        );
      case GroupKind.fan || GroupKind.explode:
        // Out over the first 35%, held, back over the last 35%; a fan's
        // parts a little after one another.
        final lag = kind == GroupKind.fan && n > 1 ? 0.06 * length : 0.0;
        final span = length - lag * (n - 1);
        if (span <= 0) return none;
        final p = ((t - at - i * lag) / span).clamp(0.0, 1.0);
        final env = math.min(ease(p / 0.35), ease((1 - p) / 0.35));
        if (env <= 0) return none;
        if (kind == GroupKind.explode) {
          return (x: 0, y: 0, z: size * (i + 1) * env, turn: 0, opacity: 1);
        }
        // A hand of cards: each turned about a pivot far below the middle
        // of the hand, spread by the fan's angle across them all.
        final a = n <= 1 ? 0.0 : (i / (n - 1) - 0.5) * size * math.pi / 180;
        const radius = 520.0;
        return (
          x: radius * math.sin(a) * env,
          y: radius * (1 - math.cos(a)) * env,
          z: (90 + 26 * i) * env,
          turn: a * 180 / math.pi * env,
          opacity: 1,
        );
    }
  }
}

/// Where part [i] of [n] is on [move]'s ring at [t] (a carousel): its
/// place from the middle of the phone's screen (points: right, down,
/// toward the viewer) and how far it has gone onto the ring (0 in its slot,
/// 1 on the ring); null when it is not on it. [ease] is the smooth curve.
({double x, double y, double z, double weight})? carouselAt(
  GroupMove move,
  int i,
  int n,
  double t,
  double Function(double) ease,
) {
  if (move.kind != GroupKind.carousel || move.length <= 0) return null;
  final p = (t - move.at) / move.length;
  if (p <= 0 || p >= 1) return null;
  final weight = math.min(ease(p / 0.15), ease((1 - p) / 0.15));
  final a = 2 * math.pi * (i / math.max(1, n) + p);
  final r = move.size;
  return (
    x: r * math.sin(a),
    // A little rise and fall round the ring, so it reads tilted.
    y: -0.18 * r * math.cos(a),
    z: r * math.cos(a),
    weight: weight,
  );
}

/// A part copying itself [count] times from [at] over [length], the copies
/// scattered through the frame and its depth (by [seed]) until they are a
/// wall: many of one thing, made visible.
class CopiesClip {
  /// Copies.
  const CopiesClip({
    required this.count,
    required this.at,
    this.length = defaultLength,
    this.seed = 7,
  });

  /// How long they take to all arrive, when a scene does not say: 1.2 s.
  static const defaultLength = 1.2;

  /// How many copies.
  final int count;

  /// When the first arrives, and by when the last has, in seconds.
  final double at, length;

  /// Which scatter.
  final int seed;

  /// Each copy at [t]: where it is from the part (points: right, down,
  /// toward the viewer), its turn about z (degrees), its size and how
  /// much shows; far ones first. [spring] is the spring from 0 to 1.
  List<
    ({double x, double y, double z, double turn, double scale, double opacity})
  >
  copiesAt(double t, double Function(double) spring) {
    var state = seed * 2654435761 % 4294967296;
    double next() {
      state = (state * 1103515245 + 12345) % 2147483648;
      return state / 2147483648;
    }

    final out =
        <
          ({
            double x,
            double y,
            double z,
            double turn,
            double scale,
            double opacity,
          })
        >[];
    for (var k = 0; k < count; k++) {
      final x = (next() - 0.5) * 920, y = (next() - 0.5) * 1700;
      final z = -420 + next() * 680, turn = (next() - 0.5) * 22;
      final start = at + (count <= 1 ? 0 : k * length / (count - 1));
      final p = ((t - start) / 0.4).clamp(0.0, 1.0);
      out.add((
        x: x,
        y: y,
        z: z,
        turn: turn,
        scale: 0.6 + 0.4 * spring(p),
        opacity: (p / 0.35).clamp(0.0, 1.0),
      ));
    }
    out.sort((a, b) => a.z.compareTo(b.z));
    return out;
  }

  /// As a scene file holds it.
  Map<String, Object?> toJson() => {
    'count': count,
    'at': at,
    if (length != defaultLength) 'for': length,
    if (seed != 7) 'seed': seed,
  };

  /// Reads [toJson]'s form; null for null.
  static CopiesClip? fromJson(Object? j) => j is! Map
      ? null
      : CopiesClip(
          count: (j['count'] as num?)?.toInt() ?? 8,
          at: (j['at'] as num?)?.toDouble() ?? 0,
          length: (j['for'] as num?)?.toDouble() ?? defaultLength,
          seed: (j['seed'] as num?)?.toInt() ?? 7,
        );
}

/// A phone's screen wiped in from one side (`wipe in`): over a phone
/// showing the screen before, it is before and after.
class WipeIn {
  /// A wipe in.
  const WipeIn({required this.at, this.length = 1.2, this.fromRight = false});

  /// When it starts, and how long it takes, in seconds.
  final double at, length;

  /// Whether the edge moves from the right (the left when false).
  final bool fromRight;

  /// As a scene file holds it.
  Map<String, Object?> toJson() => {
    'at': at,
    if (length != 1.2) 'for': length,
    if (fromRight) 'from': 'right',
  };

  /// Reads [toJson]'s form; null for null.
  static WipeIn? fromJson(Object? j) => j is! Map
      ? null
      : WipeIn(
          at: (j['at'] as num?)?.toDouble() ?? 0,
          length: (j['for'] as num?)?.toDouble() ?? 1.2,
          fromRight: j['from'] == 'right',
        );
}
