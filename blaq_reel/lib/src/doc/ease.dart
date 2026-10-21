// The four eases a keyframe can arrive by. They are the editor's only
// eases (decision Q4), each written in a scene by its plain name.
//
// Pure Dart: the scene script's words come from here too. The curves
// themselves are in ease_curve.dart.

/// How a value travels into a keyframe from the one before it.
enum DocEase {
  /// Slow in, slow out (an ease-in-out cubic): most moves.
  smooth('smooth', 'Smooth', 'slow in, slow out: most moves'),

  /// A camera operator's move: speed and acceleration both ease from and to
  /// nothing (smootherstep), so there is no jolt at either end.
  cinematic(
    'cinematic',
    'Cinematic',
    'a camera operator\'s move: no jolt at either end',
  ),

  /// Past the mark and back, settling like a spring.
  spring('spring', 'Spring', 'past the mark and back, settling like a spring'),

  /// A constant speed.
  linear('linear', 'Linear', 'a constant speed');

  const DocEase(this.key, this.label, this.about);

  /// How a scene file writes it.
  final String key;

  /// How the editor shows it.
  final String label;

  /// What it does, in a few words (the script's hover help).
  final String about;

  /// The ease a scene file names: one of the four, or an older name from
  /// the shot format mapped to the nearest of them (`pop` to [spring],
  /// every other to [smooth]). Null for null.
  static DocEase? tryParse(String? name) {
    if (name == null) return null;
    for (final e in values) {
      if (e.key == name) return e;
    }
    return name == 'pop' ? spring : smooth;
  }

  /// [tryParse], with [fallback] for null.
  static DocEase parse(String? name, [DocEase fallback = DocEase.smooth]) =>
      tryParse(name) ?? fallback;
}
