// How a Ghost looks: what a lifted part leaves when it leaves a Ghost.
import 'dart:ui' show Color;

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
