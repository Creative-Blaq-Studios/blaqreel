/// The colours a reel's grounds are painted from, taken from the app's own
/// theme: see `palette/derive.dart` for the maths, which is pure Dart.
library;

import 'package:flutter/material.dart' show ThemeData;
import 'package:flutter/widgets.dart';

import 'package:material_color_utilities/material_color_utilities.dart'
    show Hct;

import 'palette/derive.dart';

export 'palette/derive.dart'
    show GroundMood, PaletteRoles, PaletteSource, oklabMix, paletteJson;

/// A reel's ground colours as roles, from the app's theme: what every look
/// and every moving ground paints with. A look supplies structure and
/// motion; the palette supplies colour.
///
/// Make one from the app's real tokens ([ReelPalette.fromTokens]), from a
/// Flutter [ThemeData] ([ReelPalette.fromTheme]), or from the accent alone
/// ([ReelPalette.fromSeed]); without any, a [Brand]'s reel.yaml colours make
/// one. [light] and [dark] give the same app's palette on a light or a dark
/// ground (a dark look on a light-themed app), and [inMood] another mood.
class ReelPalette {
  /// The app's tokens this palette was worked out from.
  final PaletteSource source;

  /// The roles, as ARGB ints.
  final PaletteRoles roles;

  const ReelPalette._(this.source, this.roles);

  /// A palette from [source]'s tokens in [mood].
  factory ReelPalette.of(
    PaletteSource source, {
    GroundMood mood = GroundMood.match,
  }) => ReelPalette._(source, source.roles(mood: mood));

  /// From the app's own theme tokens: its [page] (scaffold) colour, its
  /// [card] colour, its text [ink] and quieter [inkSoft], its [accent] and
  /// what reads on it. [brightness] is the screens' (worked out from the
  /// page when not given).
  factory ReelPalette.fromTokens({
    required Color page,
    Color? card,
    required Color ink,
    Color? inkSoft,
    required Color accent,
    Color? onAccent,
    Brightness? brightness,
    GroundMood mood = GroundMood.match,
  }) {
    final dark = brightness == null
        ? page.computeLuminance() < 0.18
        : brightness == Brightness.dark;
    final p = page.toARGB32(), i = ink.toARGB32(), a = accent.toARGB32();
    return ReelPalette.of(
      PaletteSource(
        page: p,
        card: card?.toARGB32() ?? p,
        ink: i,
        inkSoft: inkSoft?.toARGB32() ?? oklabMix(i, p, 0.42),
        accent: a,
        onAccent: onAccent?.toARGB32() ?? _readable(a, i, p),
        dark: dark,
      ),
      mood: mood,
    );
  }

  /// From a Flutter [theme]'s colour scheme: its surface is the page, its
  /// lowest container the card, on-surface the ink, primary the accent.
  /// For an app whose theme has no tokens of its own to pass.
  factory ReelPalette.fromTheme(
    ThemeData theme, {
    GroundMood mood = GroundMood.match,
  }) {
    final s = theme.colorScheme;
    return ReelPalette.fromTokens(
      page: theme.scaffoldBackgroundColor,
      card: s.surfaceContainerLowest,
      ink: s.onSurface,
      inkSoft: s.onSurfaceVariant,
      accent: s.primary,
      onAccent: s.onPrimary,
      brightness: s.brightness,
      mood: mood,
    );
  }

  /// From [accent] alone, as Material's tonal-spot scheme makes a theme:
  /// the last fallback.
  factory ReelPalette.fromSeed(
    Color accent, {
    Brightness brightness = Brightness.light,
    GroundMood mood = GroundMood.match,
  }) => ReelPalette.of(
    PaletteSource.fromSeed(
      accent.toARGB32(),
      dark: brightness == Brightness.dark,
    ),
    mood: mood,
  );

  /// The same app's palette in [mood], on [dark] ground if given.
  ReelPalette inMood(GroundMood mood, {bool? dark}) =>
      ReelPalette._(source, source.roles(mood: mood, dark: dark));

  /// This palette on a light ground: the screens' own when they are light.
  ReelPalette get light => !roles.dark && roles.mood != GroundMood.bold
      ? this
      : ReelPalette._(source, source.roles(dark: false));

  /// This palette on a dark ground: the screens' own when they are dark.
  ReelPalette get dark => roles.dark && roles.mood != GroundMood.bold
      ? this
      : ReelPalette._(source, source.roles(dark: true));

  /// Whether the ground is light, so words on it go dark.
  bool get isLight => !roles.dark;

  /// The ground's brightness.
  Brightness get brightness => roles.dark ? Brightness.dark : Brightness.light;

  /// The mood.
  GroundMood get mood => roles.mood;

  /// The ground's gradient: [base] at the top, [baseDeep] at the foot.
  Color get base => Color(roles.base);

  /// See [base].
  Color get baseDeep => Color(roles.baseDeep);

  /// Plates, cards and panels on the ground.
  Color get surface => Color(roles.surface);

  /// The accent's hue at low chroma: a wash.
  Color get tint => Color(roles.tint);

  /// The accent at a soft tone, for glows; draw it at [glowAlpha].
  Color get glow => Color(roles.glow);

  /// How strong a [glow] is drawn: 0.5 on a light ground, 0.2 on a dark one.
  double get glowAlpha => roles.glowAlpha;

  /// Two analogous colours either side of the accent, at this side's tone.
  List<Color> get companions => [for (final c in roles.companions) Color(c)];

  /// The accent, sparingly.
  Color get accent => Color(roles.accent);

  /// What reads on [accent].
  Color get onAccent => Color(roles.onAccent);

  /// Words on the ground.
  Color get ink => Color(roles.ink);

  /// Quieter words on the ground.
  Color get inkSoft => Color(roles.inkSoft);

  /// The screens' page colour.
  Color get page => Color(source.page);

  /// [a] and [b] mixed [t] of the way in OKLab: a colour at the middle, not
  /// a grey.
  static Color mix(Color a, Color b, double t) =>
      Color(oklabMix(a.toARGB32(), b.toARGB32(), t));

  /// [c] with its tone set to [tone] (0 black to 100 white), hue kept.
  static Color atTone(Color c, double tone) =>
      Color(toneOf(c.toARGB32(), tone));

  /// [c]'s tone, 0 black to 100 white.
  static double tone(Color c) => Hct.fromInt(c.toARGB32()).tone;

  /// As the studio reads it.
  Map<String, Object?> toJson() => paletteJson(source);
}

int _readable(int on, int a, int b) =>
    contrastRatio(a, on) >= contrastRatio(b, on) ? a : b;
