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
    this.opacity = defaultOpacity,
    this.blur = defaultBlur,
    this.saturation = defaultSaturation,
    this.patch,
  });

  /// How much shows when a scene does not say: 30%.
  static const defaultOpacity = 0.3;

  /// How soft, when a scene does not say: a sigma of 9 points, enough that
  /// nothing in it can be read. A ghost says only that something was
  /// there; a sharper one reads as the part shown twice.
  static const defaultBlur = 9.0;

  /// How much colour it keeps when a scene does not say: 10%.
  static const defaultSaturation = 0.1;

  /// A copy.
  GhostLook copy() => GhostLook(
    opacity: opacity,
    blur: blur,
    saturation: saturation,
    patch: patch,
  );
}
