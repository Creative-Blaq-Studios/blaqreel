// What a part does on its own: it steps in over its screen from off the
// frame's edge (a card arriving as an alert would), carries a small label
// naming it, or converges on a hub; and a phone's screen turning into its
// wireframe.
//
// Pure Dart: evaluate eases them; the stage draws them.
import 'dart:math' as math;

import 'words.dart' show smoothStep;

/// The frame's edge a part steps in from.
enum StepSide {
  /// From above the frame.
  top('top', 'from above the frame'),

  /// From below the frame.
  bottom('bottom', 'from below the frame'),

  /// From the frame's left.
  left('left', 'from the frame\'s left'),

  /// From the frame's right.
  right('right', 'from the frame\'s right');

  const StepSide(this.key, this.about);

  /// How a scene file writes it.
  final String key;

  /// Where it comes from.
  final String about;

  /// The side called [key]; [top] for anything else.
  static StepSide parse(String? key) =>
      values.firstWhere((s) => s.key == key, orElse: () => top);
}

/// A part stepping in: away off the frame's [side] until [at], it arrives
/// in its slot over [length], standing a little over the screen; from
/// [until] (if given) it goes back the way it came.
class StepIn {
  /// A step in.
  const StepIn({
    required this.side,
    required this.at,
    this.length = defaultLength,
    this.until,
  });

  /// How long it takes when a line does not say: 0.6 s.
  static const defaultLength = 0.6;

  /// How far off its slot it waits, in points: past the frame's edge
  /// whatever the camera does.
  static const away = 1200.0;

  /// How far over the screen it stands once in, in points.
  static const over = 24.0;

  /// Where it comes from.
  final StepSide side;

  /// When it starts, in seconds.
  final double at;

  /// How long it takes to arrive (and to go), in seconds.
  final double length;

  /// When it goes back, or null for never.
  final double? until;

  /// As a scene file holds it.
  Map<String, Object?> toJson() => {
    'from': side.key,
    'at': at,
    if (length != defaultLength) 'for': length,
    'until': ?until,
  };

  /// Reads [toJson]'s form; null for null.
  static StepIn? fromJson(Object? j) {
    if (j is! Map) return null;
    double? n(String k) => (j[k] as num?)?.toDouble();
    return StepIn(
      side: StepSide.parse(j['from'] as String?),
      at: n('at') ?? 0,
      length: n('for') ?? defaultLength,
      until: n('until'),
    );
  }

  /// How far in it is at [t]: 0 away, 1 in its slot (arriving on an ease
  /// with no jolt at either end, leaving on the same).
  double inAt(double t) {
    double k(double from) => length <= 0
        ? (t >= from ? 1.0 : 0.0)
        : ((t - from) / length).clamp(0.0, 1.0);
    final go = smoothStep(k(at));
    final back = until == null ? 0.0 : smoothStep(k(until!));
    return go * (1 - back);
  }

  /// Its move from its slot at [t], in points: x, y and z.
  ({double x, double y, double z}) offsetAt(double t) {
    final k = inAt(t);
    final off = (1 - k) * away;
    return switch (side) {
      StepSide.top => (x: 0, y: -off, z: over),
      StepSide.bottom => (x: 0, y: off, z: over),
      StepSide.left => (x: -off, y: 0, z: over),
      StepSide.right => (x: off, y: 0, z: over),
    };
  }
}

/// A small label on a part, naming it: it pops on at [at] and moves with
/// the part from then on, [place] it (above, below, left or right; above
/// when empty).
class PartLabel {
  /// A label.
  const PartLabel({required this.text, required this.at, this.place = ''});

  /// The words on it.
  final String text;

  /// When it pops on, in seconds.
  final double at;

  /// Where it sits on the part: `above` (left out), `below`, `left`,
  /// `right`.
  final String place;

  /// As a scene file holds it.
  Map<String, Object?> toJson() => {
    'text': text,
    'at': at,
    if (place.isNotEmpty) 'place': place,
  };

  /// Reads [toJson]'s form; null for null.
  static PartLabel? fromJson(Object? j) {
    if (j is! Map) return null;
    return PartLabel(
      text: '${j['text'] ?? ''}',
      at: (j['at'] as num? ?? 0).toDouble(),
      place: j['place'] as String? ?? '',
    );
  }
}

/// A phone's screen becoming its wireframe: from [at] over [length] the
/// screen dissolves into glowing outlines of its own shapes; from [until]
/// (if given) it comes back over the same length.
class WireClip {
  /// A wireframe.
  const WireClip({required this.at, this.length = defaultLength, this.until});

  /// How long it takes when a line does not say: 0.8 s.
  static const defaultLength = 0.8;

  /// When it starts, in seconds.
  final double at;

  /// How long it takes to go (and to come back), in seconds.
  final double length;

  /// When it comes back, or null for never.
  final double? until;

  /// As a scene file holds it.
  Map<String, Object?> toJson() => {
    'at': at,
    if (length != defaultLength) 'for': length,
    'until': ?until,
  };

  /// Reads [toJson]'s form; null for null.
  static WireClip? fromJson(Object? j) {
    if (j is! Map) return null;
    double? n(String k) => (j[k] as num?)?.toDouble();
    return WireClip(
      at: n('at') ?? 0,
      length: n('for') ?? defaultLength,
      until: n('until'),
    );
  }

  /// How far the screen is its wireframe at [t]: 0 the screen, 1 the
  /// outlines.
  double amountAt(double t) {
    double k(double from) => length <= 0
        ? (t >= from ? 1.0 : 0.0)
        : ((t - from) / length).clamp(0.0, 1.0);
    final go = smoothStep(k(at));
    return until == null ? go : go * (1 - smoothStep(k(until!)));
  }
}

/// Where a part converging on a hub settles: [i] of the [n] parts
/// converging on it, round a hub [hub] points across (its larger side),
/// the part itself [size] across. Its place from the hub's middle, in
/// points: a ring, the first above, going round clockwise.
({double x, double y}) convergePlace(int i, int n, double hub, double size) {
  final a = -math.pi / 2 + 2 * math.pi * i / math.max(1, n) + math.pi / 4;
  final r = hub / 2 + size * convergeScale / 2 + 24;
  return (x: r * math.cos(a), y: r * 0.8 * math.sin(a));
}

/// How large a part is once it has converged on a hub.
const double convergeScale = 0.55;
