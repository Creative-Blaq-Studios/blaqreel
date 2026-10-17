import 'package:flutter/painting.dart';

import '../format.dart';
import '../palette.dart';

/// An app's look, as a style pack needs it: reel.yaml's colours and faces.
class Brand {
  /// The darkest colour: text on light grounds, the ground of dark reels.
  final Color ink;

  /// The one bright colour.
  final Color accent;

  /// The lightest colour: text on dark grounds, the ground of light reels.
  final Color paper;

  /// The face for words on screen.
  final String display;

  /// The face for small type.
  final String text;

  /// The weight words are set in.
  final double weight;

  /// The app's own theme, when its kit passes it (`ReelKit.palette`); null
  /// works one out from [ink], [accent] and [paper]. See [palette].
  final ReelPalette? theme;

  /// A brand.
  const Brand({
    required this.ink,
    required this.accent,
    required this.paper,
    required this.display,
    required this.text,
    this.weight = 800,
    this.theme,
  });

  /// The brand reel.yaml describes: `ink`, `accent` and `paper` colours,
  /// `display` and `text` faces, and the app's [theme] when its kit passes
  /// one. reel.yaml may also name the screens' `page`, `card`, `inkSoft`
  /// and `onAccent` colours, which the palette then reads.
  factory Brand.from(ReelConfig config, {ReelPalette? theme}) => Brand(
    ink: config.color('ink'),
    accent: config.color('accent'),
    paper: config.color('paper'),
    display: config.font('display'),
    text: config.fonts['text'] ?? config.font('display'),
    theme:
        theme ??
        ReelPalette.of(
          PaletteSource.fromBrand(
            ink: config.color('ink').toARGB32(),
            accent: config.color('accent').toARGB32(),
            paper: config.color('paper').toARGB32(),
            page: config.colors['page']?.toARGB32(),
            card: config.colors['card']?.toARGB32(),
            inkSoft: config.colors['inkSoft']?.toARGB32(),
            onAccent: config.colors['onAccent']?.toARGB32(),
          ),
        ),
  );

  /// The colours every ground is painted from: the app's [theme], else one
  /// worked out from [ink], [accent] and [paper] (the screens taken to be
  /// light on a page of [paper]). Looks read roles from it (`base`, `glow`,
  /// `companions`…), never hues of their own.
  ReelPalette get palette =>
      theme ??
      (_palettes[this] ??= ReelPalette.of(
        PaletteSource.fromBrand(
          ink: ink.toARGB32(),
          accent: accent.toARGB32(),
          paper: paper.toARGB32(),
        ),
      ));

  static final _palettes = Expando<ReelPalette>('palette');

  /// The display face at [size], in [color].
  TextStyle words(double size, Color color, {double tracking = -0.035}) =>
      TextStyle(
        fontFamily: display,
        fontSize: size,
        fontWeight: FontWeight.w800,
        fontVariations: [FontVariation('wght', weight)],
        letterSpacing: size * tracking,
        height: 1.02,
        color: color,
      );

  /// The text face at [size], in [color].
  TextStyle small(double size, Color color, {double weight = 500}) => TextStyle(
    fontFamily: text,
    fontSize: size,
    fontWeight: FontWeight.values[(weight ~/ 100 - 1).clamp(0, 8)],
    letterSpacing: size * 0.01,
    height: 1.3,
    color: color,
  );
}
