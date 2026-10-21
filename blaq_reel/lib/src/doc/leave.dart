// What a lifted part leaves in its slot (decision Q3): a look picked per
// lift, Ghost by default, with smart defaults by the kind of widget, and
// the rest of the screen unchanged unless a "Focus" is added.
import 'dart:ui' show Color;

/// The look a part leaves in its old spot as it lifts.
enum LeaveBehind {
  /// The part stays on the screen underneath; the copy floats above it.
  original('original', 'Original stays'),

  /// A faded, softened trace of the part stays in the spot.
  ghost('ghost', 'Ghost'),

  /// The spot is empty: the colour the part sat on.
  gap('gap', 'Gap'),

  /// An empty spot with a slight inner shadow, as if pressed in.
  softWell('softWell', 'Soft well'),

  /// Grey placeholder shapes, like the app's loading state.
  skeleton('skeleton', 'Skeleton');

  const LeaveBehind(this.key, this.label);

  /// How a scene file writes it.
  final String key;

  /// How the editor shows it.
  final String label;

  /// The look a scene file calls [key], or null.
  static LeaveBehind? tryParse(String? key) {
    for (final l in values) {
      if (l.key == key) return l;
    }
    return null;
  }
}

/// The kind of widget a part is, which picks its default [LeaveBehind].
enum PartKind {
  /// A list row: a transaction, a record.
  row('row', 'list row'),

  /// A card: a wallet card, a goal, an invite code.
  card('card', 'card'),

  /// A button or a chip.
  button('button', 'button'),

  /// Words on their own.
  text('text', 'text'),

  /// A field typed into.
  field('field', 'field'),

  /// A photo: a scanned slip.
  photo('photo', 'photo');

  const PartKind(this.key, this.label);

  /// How a scene file writes it.
  final String key;

  /// How the editor names it.
  final String label;

  /// The kind a scene file calls [key], or null.
  static PartKind? tryParse(String? key) {
    for (final k in values) {
      if (k.key == key) return k;
    }
    return null;
  }

  /// What this kind leaves when nothing is chosen: rows and cards a Ghost
  /// (where it sat still reads), buttons, text and fields stay (a press
  /// shouldn't leave a hole), photos a Gap (a ghosted photo looks muddy).
  LeaveBehind get leaves => switch (this) {
    row || card => LeaveBehind.ghost,
    button || text || field => LeaveBehind.original,
    photo => LeaveBehind.gap,
  };
}

/// What the rest of the screen does while parts are lifted.
enum ScreenFocus {
  /// Nothing: the screen stays as it is.
  unchanged('unchanged', 'Unchanged'),

  /// The screen dims behind what is lifted.
  dim('dim', 'Dim'),

  /// The screen blurs behind what is lifted: a focus pull.
  blur('blur', 'Focus blur');

  const ScreenFocus(this.key, this.label);

  /// How a scene file writes it.
  final String key;

  /// How the editor shows it.
  final String label;

  /// The setting a scene file calls [key]; [unchanged] for anything else.
  static ScreenFocus parse(String? key) =>
      values.firstWhere((f) => f.key == key, orElse: () => unchanged);
}

/// How a Ghost looks: how much of the part shows, how soft, how much
/// colour it keeps, over a patch of what it sat on.
class GhostLook {
  /// How much of the part shows, 0 to 1.
  double opacity;

  /// How soft it is, as a blur's sigma in points.
  double blur;

  /// How much colour it keeps, 0 (grey) to 1.
  double saturation;

  /// The patch's colour; null reads it off the screen beside the part.
  Color? patch;

  /// A ghost.
  GhostLook({
    this.opacity = 0.28,
    this.blur = 1.5,
    this.saturation = 0.15,
    this.patch,
  });

  /// A copy.
  GhostLook copy() => GhostLook(
    opacity: opacity,
    blur: blur,
    saturation: saturation,
    patch: patch,
  );
}
