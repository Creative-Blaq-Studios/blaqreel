// The patterns a moving ground draws, by name. Pure Dart: the scene
// script, its language server and the JSON reels read the names from here;
// ground.dart draws them.

/// How a ground moves: one of twenty-two patterns, drawn over the ground's
/// gradient. Each is a pure function of the film's time and a seed, and
/// moves slower than the screens do (cycles of 12 to 30 seconds at speed 1).
/// `silk` and `mesh` are shaders.
enum GroundPattern {
  /// Soft fields of colour wandering slowly.
  drift('soft fields of colour wandering slowly'),

  /// Wide bands of light sweeping across.
  aurora('wide bands of light sweeping across'),

  /// The glows swell and settle.
  breathe('glows that swell and settle, like a breath'),

  /// Three glows circling the middle, each at its own pace.
  orbit('three glows circling the middle, each at its own pace'),

  /// A band of light crossing every few seconds.
  sweep('a band of light crossing every few seconds'),

  /// Soft discs rising in depth.
  bokeh('soft discs of light rising in depth'),

  /// A floor of lines in perspective, flowing toward the eye.
  grid('a floor of lines in perspective, flowing toward the eye'),

  /// Four colours melting into each other, their centres moving: a mesh
  /// gradient (a shader; a coarser CPU grid when shaders cannot load).
  mesh('four colours melting into each other (a shader)'),

  /// Slow silk: domain-warped noise folding the colours over the gradient
  /// (a shader; a coarse CPU field when shaders cannot load).
  silk('slow folds of colour, like light through silk (a shader)'),

  /// Silk ribbons waving through the frame.
  ribbons('silk ribbons waving through the frame'),

  /// Beams fanning down from above, turning slowly.
  rays('beams fanning down from above, turning slowly'),

  /// A seamless studio sweep: the wall curving into the floor, a key light
  /// drifting across it, the corners falling off.
  studio('a studio sweep: wall into floor, a key light drifting across'),

  /// The lit edge of a planet curving across a dark frame, its glow
  /// breathing.
  horizon('the lit edge of a planet curving across the frame'),

  /// A fine dot grid with one edge of the frame glowing, as if lit from off
  /// frame.
  edge('a fine dot grid, one edge glowing as if lit from off frame'),

  /// The brand's colours glowing softly in two corners, the middle clean.
  corners('two corners glowing softly, the middle clean'),

  /// A grid of faint glass tiles, a few lighting in a slow wave.
  tiles('faint glass tiles, a few lighting in a slow wave'),

  /// The frame split: a block of colour down one side, the rest the
  /// gradient, a soft light sliding down the block.
  split('a block of colour down one side, the rest the gradient'),

  /// A small glowing orb on the dark gradient that blooms, at its time,
  /// until its own gradient fills the frame: from a dark act into a light
  /// one.
  bloom('a glowing orb on dark that blooms until it fills the frame'),

  /// A saturated sky with soft, slow clouds of lighter tone in it.
  sky('a saturated sky with soft, slow clouds of lighter tone'),

  /// Pale colours blurred under frosted glass, barely moving.
  frost('pale colours blurred under frosted glass, barely moving'),

  /// A small built set in the brand's colours, lit softly: a floor, an
  /// arch behind, a sphere and a plinth, each shaded as a solid.
  set('a small built set: a floor, an arch, a sphere and a plinth, lit softly'),

  /// A bright edge of light across the lower frame that glows up into the
  /// colour behind it: a stage the phone stands on.
  stage('a bright edge of light the phone stands on, glowing up');

  /// Whether a ground of this pattern takes a time and a length (`at`,
  /// `for`): when it plays its one change.
  bool get timed => this == bloom;

  const GroundPattern(this.about);

  /// What it looks like, in a few words (the script's hover help).
  final String about;

  /// How a scene file writes it.
  String get key => name;

  /// The pattern a scene file calls [key], or null.
  static GroundPattern? tryParse(String? key) {
    for (final p in values) {
      if (p.key == key) return p;
    }
    return null;
  }
}
