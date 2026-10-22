// What a lifted part leaves in its slot (decision Q3): a look picked per
// lift, Ghost by default, with smart defaults by the kind of widget, and
// the rest of the screen unchanged unless a "Focus" is added.
//
// Pure Dart: the scene script's words come from here too. How a Ghost
// looks is in ghost.dart.

/// The look a part leaves in its old spot as it lifts.
enum LeaveBehind {
  /// The part stays on the screen underneath; the copy floats above it.
  original(
    'original',
    'Original stays',
    'the widget stays; the copy floats above',
  ),

  /// A faded, softened trace of the part stays in the spot.
  ghost('ghost', 'Ghost', 'a faded trace stays in the spot'),

  /// The spot is empty: the colour the part sat on.
  gap('gap', 'Gap', 'the spot is left empty'),

  /// An empty spot with a slight inner shadow, as if pressed in.
  softWell('softWell', 'Soft well', 'an empty slot with a soft inner shadow'),

  /// Grey placeholder shapes, like the app's loading state.
  skeleton('skeleton', 'Skeleton', 'grey placeholder shapes');

  const LeaveBehind(this.key, this.label, this.about);

  /// How a scene file writes it.
  final String key;

  /// How the editor shows it.
  final String label;

  /// What it is, in a few words (the script's hover help).
  final String about;

  /// How the scene script writes it: its [key], but `well` for [softWell].
  String get word => this == softWell ? 'well' : key;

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
  row('row', 'list row', 'a list row: a transaction, a record'),

  /// A card: a wallet card, a goal, an invite code.
  card('card', 'card', 'a card: a wallet card, a goal, an invite code'),

  /// A button or a chip.
  button('button', 'button', 'a button or a chip'),

  /// Words on their own.
  text('text', 'text', 'words on their own'),

  /// A field typed into.
  field('field', 'field', 'a field typed into'),

  /// A photo: a scanned slip.
  photo('photo', 'photo', 'a photo: a scanned slip');

  const PartKind(this.key, this.label, this.about);

  /// How a scene file writes it.
  final String key;

  /// How the editor names it.
  final String label;

  /// What it is, in a few words (the script's hover help).
  final String about;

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

  /// What this kind leaves when nothing is chosen and it moves off its
  /// slot: never the original, which would show the part twice (a lifted
  /// field over its own field). Photos a Gap, everything else a Ghost.
  LeaveBehind get leavesMoving => switch (this) {
    photo => LeaveBehind.gap,
    _ => LeaveBehind.ghost,
  };
}

/// What the rest of the screen does while parts are lifted.
enum ScreenFocus {
  /// Nothing: the screen stays as it is.
  unchanged('unchanged', 'Unchanged', 'the screen stays as it is'),

  /// The screen dims behind what is lifted.
  dim('dim', 'Dim', 'the screen dims behind what is lifted'),

  /// The screen blurs behind what is lifted: a focus pull.
  blur('blur', 'Focus blur', 'the screen blurs behind what is lifted');

  const ScreenFocus(this.key, this.label, this.about);

  /// How a scene file writes it.
  final String key;

  /// How the editor shows it.
  final String label;

  /// What it is, in a few words (the script's hover help).
  final String about;

  /// The setting a scene file calls [key]; [unchanged] for anything else.
  static ScreenFocus parse(String? key) =>
      values.firstWhere((f) => f.key == key, orElse: () => unchanged);
}
