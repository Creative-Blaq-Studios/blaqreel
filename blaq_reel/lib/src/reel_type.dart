// The app's own type for the words BlaqReel sets over the frame (titles
// and a scene's text): a face for headlines and one for body copy, from
// the kit, so a reel speaks in the app's voice rather than BlaqReel's.
// A text layer picks one (`font headline`, the default, or `font body`) or
// names a family of its own (`font "packages/my_app/Serif"`).
import 'package:flutter/widgets.dart';

import 'fonts.dart';

/// One face: a font [family] (as a `TextStyle` names it), its line
/// [height], its [tracking] in ems (plus [spacing] in points), and whether
/// it is a [variable] font (its weight then set through the `wght` axis
/// too).
class ReelFace {
  /// A face.
  const ReelFace(
    this.family, {
    this.height = 1.1,
    this.tracking = 0,
    this.spacing = 0,
    this.variable = false,
  });

  /// The family, as a `TextStyle` names it (`packages/<package>/<Family>`
  /// for a package's font).
  final String family;

  /// The line height, as a multiple of the size.
  final double height;

  /// The letter spacing, in ems: -0.03 is three hundredths of the size
  /// tighter.
  final double tracking;

  /// Letter spacing added in points, whatever the size.
  final double spacing;

  /// Whether the font is variable, its weight set on the `wght` axis.
  final bool variable;

  /// The style for words of [size] points at [weight] (100 to 900) in
  /// [color].
  TextStyle style({
    required double size,
    required int weight,
    required Color color,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size,
    height: height,
    letterSpacing: tracking == 0 ? spacing : tracking * size + spacing,
    fontWeight: FontWeight.values[((weight / 100).round() - 1).clamp(0, 8)],
    fontVariations: variable
        ? [FontVariation('wght', weight.clamp(100, 900).toDouble())]
        : null,
    color: color,
  );
}

/// The app's type: its [headline] face (titles and words over the frame)
/// and its [body] face (the headline's when null).
class ReelType {
  /// A type.
  const ReelType({required this.headline, this.body});

  /// What a kit without type of its own gets: BlaqReel's bundled Anton,
  /// condensed and heavy, set as it always was.
  static const bundled = ReelType(
    headline: ReelFace(antonFamily, height: 1.02, spacing: -0.2),
  );

  /// The face for headlines.
  final ReelFace headline;

  /// The face for body copy; null uses [headline].
  final ReelFace? body;

  /// The face a text layer's `font` names: `headline`, `body`, or a font
  /// family of its own (set with the headline's height and tracking).
  ReelFace face(String font) => switch (font) {
    'headline' => headline,
    'body' => body ?? headline,
    _ => ReelFace(
      font,
      height: headline.height,
      tracking: headline.tracking,
      spacing: headline.spacing,
      variable: headline.variable,
    ),
  };
}
