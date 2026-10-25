// One part becoming another within a scene (step 5 of the techniques plan:
// one continuous take). The part flies onto the other's place and takes its
// size as the two crossfade, so a button becomes a bar, a card becomes a
// row; several parts becoming one is a collapse into a total.
//
// Pure Dart, as the script's words come from here: evaluate eases it, and
// the stage, which knows where each part is, lays them on each other.

/// How one part becomes another.
enum BecomeStyle {
  /// It flies onto the other's place and the two change shape into one.
  morph('morph', 'it flies onto the other and they change shape into one'),

  /// It turns over where it is, and the other is on its back.
  flip('flip', 'it turns over where it is, and the other is on its back'),

  /// The pointer grabs it and carries it onto the other (a hand-off between
  /// phones, dragged): it travels as a morph does, a closed hand on it.
  drag('drag', 'the pointer grabs it and carries it onto the other');

  const BecomeStyle(this.key, this.about);

  /// How a scene file writes it.
  final String key;

  /// What it does.
  final String about;

  /// The style called [key]; [morph] for anything else.
  static BecomeStyle parse(String? key) =>
      values.firstWhere((s) => s.key == key, orElse: () => morph);
}

/// Part [into] taking this part's place from [at], over [length].
class BecomeClip {
  /// A part becoming [into].
  const BecomeClip({
    required this.into,
    required this.at,
    this.length = defaultLength,
    this.style = BecomeStyle.morph,
  });

  /// How: flying onto it, or turning over into it.
  final BecomeStyle style;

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
    if (style != BecomeStyle.morph) 'as': style.key,
  };

  /// Reads [toJson]'s form; null for null.
  static BecomeClip? fromJson(Object? j) => j is! Map
      ? null
      : BecomeClip(
          into: j['into'] as String? ?? '',
          at: (j['at'] as num?)?.toDouble() ?? 0,
          length: (j['for'] as num?)?.toDouble() ?? defaultLength,
          style: BecomeStyle.parse(j['as'] as String?),
        );
}
