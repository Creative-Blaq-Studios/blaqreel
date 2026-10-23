// One part becoming another within a scene (step 5 of the techniques plan:
// one continuous take). The part flies onto the other's place and takes its
// size as the two crossfade, so a button becomes a bar, a card becomes a
// row; several parts becoming one is a collapse into a total.
//
// Pure Dart, as the script's words come from here: evaluate eases it, and
// the stage, which knows where each part is, lays them on each other.

/// Part [into] taking this part's place from [at], over [length].
class BecomeClip {
  /// A part becoming [into].
  const BecomeClip({
    required this.into,
    required this.at,
    this.length = defaultLength,
  });

  /// How long it takes when a scene does not say: 0.8 s.
  static const defaultLength = 0.8;

  /// The id of the part it becomes.
  final String into;

  /// When it starts, and how long it takes, in seconds.
  final double at, length;

  /// As a scene file holds it.
  Map<String, Object?> toJson() => {
    'into': into,
    'at': at,
    if (length != defaultLength) 'for': length,
  };

  /// Reads [toJson]'s form; null for null.
  static BecomeClip? fromJson(Object? j) => j is! Map
      ? null
      : BecomeClip(
          into: j['into'] as String? ?? '',
          at: (j['at'] as num?)?.toDouble() ?? 0,
          length: (j['for'] as num?)?.toDouble() ?? defaultLength,
        );
}
