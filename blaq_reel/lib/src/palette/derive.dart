/// A reel's ground colours, worked out from an app's own theme. **Pure
/// Dart**: the command line and the studio use the same maths as the
/// engine, so a palette means the same thing everywhere.
///
/// The rule: a look supplies structure and motion, the app supplies colour.
/// Neutrals take their hue and chroma from the app's page colour (never the
/// accent), the ground sits a few tones off the page so a screen reads on
/// it, the accent is a light rather than a floor, and the only other hues
/// are two companions within about 20° of the accent. Colours are mixed in
/// OKLab, which keeps midpoints from going grey.
library;

import 'dart:math' as math;

import 'package:material_color_utilities/material_color_utilities.dart';

/// How a ground sits against the app's screens.
enum GroundMood {
  /// The screens' own brightness, a few tones off their page: the default.
  match,

  /// The screens' brightness, lifted toward the accent's hue: airier on a
  /// light theme, a raised slate on a dark one.
  lifted,

  /// Dark, whatever the screens are: a light theme's screens glow on it.
  deep,

  /// The accent itself as the field.
  bold;

  /// The mood [v] names (`"match"`, `"lifted"`, `"deep"`, `"bold"`); null
  /// for anything else.
  static GroundMood? parse(Object? v) {
    for (final m in values) {
      if (m.name == v) return m;
    }
    return null;
  }
}

/// An app's theme tokens, as ARGB ints: what a palette is derived from.
class PaletteSource {
  /// The screens' page (scaffold) colour.
  final int page;

  /// The colour of cards on that page.
  final int card;

  /// Text on the page, and quieter text.
  final int ink, inkSoft;

  /// The one bright colour, and what reads on it.
  final int accent, onAccent;

  /// Whether the screens are dark.
  final bool dark;

  /// Tokens.
  const PaletteSource({
    required this.page,
    required this.card,
    required this.ink,
    required this.inkSoft,
    required this.accent,
    required this.onAccent,
    required this.dark,
  });

  /// Tokens from what reel.yaml gives: [ink], [accent] and [paper], with
  /// the optional [page], [card], [inkSoft] and [onAccent] when it names
  /// them. The page is [paper] unless given; the screens are dark when the
  /// page is.
  factory PaletteSource.fromBrand({
    required int ink,
    required int accent,
    required int paper,
    int? page,
    int? card,
    int? inkSoft,
    int? onAccent,
  }) {
    final p = page ?? paper;
    final dark = Hct.fromInt(p).tone < 50;
    final text = dark ? paper : ink;
    return PaletteSource(
      page: p,
      card:
          card ??
          (dark
              ? toneOf(p, Hct.fromInt(p).tone + 5)
              : oklabMix(paper, 0xFFFFFFFF, 0.75)),
      ink: text,
      inkSoft: inkSoft ?? oklabMix(text, p, 0.42),
      accent: accent,
      onAccent:
          onAccent ??
          (contrastRatio(ink, accent) >= contrastRatio(paper, accent)
              ? ink
              : paper),
      dark: dark,
    );
  }

  /// Tokens from [accent] alone, as Material's tonal-spot scheme would make
  /// them: the last fallback, when an app gives no theme. Its neutrals lean
  /// toward the accent's hue.
  factory PaletteSource.fromSeed(int accent, {bool dark = false}) {
    final s = SchemeTonalSpot(
      sourceColorHct: Hct.fromInt(accent),
      isDark: dark,
      contrastLevel: 0,
    );
    const black = 0xFF000000, white = 0xFFFFFFFF;
    return PaletteSource(
      page: s.surface,
      card: dark ? s.surfaceContainer : s.surfaceContainerLowest,
      ink: s.onSurface,
      inkSoft: s.onSurfaceVariant,
      accent: accent,
      onAccent: contrastRatio(black, accent) >= contrastRatio(white, accent)
          ? s.onPrimaryContainer
          : white,
      dark: dark,
    );
  }

  /// The ground roles for [mood], on the [dark] side (the screens' own
  /// brightness unless given; [GroundMood.deep] is always dark).
  PaletteRoles roles({GroundMood mood = GroundMood.match, bool? dark}) =>
      _derive(this, mood, dark);

  /// As the studio reads it.
  Map<String, Object?> toJson() => {
    'page': hexOf(page),
    'card': hexOf(card),
    'ink': hexOf(ink),
    'inkSoft': hexOf(inkSoft),
    'accent': hexOf(accent),
    'onAccent': hexOf(onAccent),
    'dark': dark,
  };

  /// Tokens read back from [toJson].
  static PaletteSource? fromJson(Object? v) {
    if (v is! Map) return null;
    final m = v.cast<String, Object?>();
    int? c(String k) => parseHex(m[k]);
    final page = c('page'), ink = c('ink'), accent = c('accent');
    if (page == null || ink == null || accent == null) return null;
    final dark = m['dark'] == true;
    return PaletteSource(
      page: page,
      card: c('card') ?? page,
      ink: ink,
      inkSoft: c('inkSoft') ?? oklabMix(ink, page, 0.42),
      accent: accent,
      onAccent: c('onAccent') ?? ink,
      dark: dark,
    );
  }
}

/// The colours a ground is painted from, each a role rather than a hue.
class PaletteRoles {
  /// The ground's gradient, top to foot.
  final int base, baseDeep;

  /// Plates, cards and panels on the ground.
  final int surface;

  /// The accent's hue at low chroma: a wash.
  final int tint;

  /// The accent at a soft tone, for glows: used at [glowAlpha].
  final int glow;

  /// Two analogous colours, about 20° either side of the accent and
  /// harmonised to it, at the ground's side's tone: second and third
  /// colours for blobs, shapes and fields.
  final List<int> companions;

  /// The accent, used sparingly, and what reads on it.
  final int accent, onAccent;

  /// Words on the ground, and quieter words.
  final int ink, inkSoft;

  /// Whether the ground is dark.
  final bool dark;

  /// The mood these were made for.
  final GroundMood mood;

  /// Roles.
  const PaletteRoles({
    required this.base,
    required this.baseDeep,
    required this.surface,
    required this.tint,
    required this.glow,
    required this.companions,
    required this.accent,
    required this.onAccent,
    required this.ink,
    required this.inkSoft,
    required this.dark,
    required this.mood,
  });

  /// How strong a [glow] is drawn: 0.5 on a light ground, 0.2 on a dark one.
  double get glowAlpha => dark ? 0.2 : 0.5;

  /// As the studio reads it: hex strings, and whether it is dark.
  Map<String, Object?> toJson() => {
    'base': hexOf(base),
    'baseDeep': hexOf(baseDeep),
    'surface': hexOf(surface),
    'tint': hexOf(tint),
    'glow': hexOf(glow),
    'companions': [for (final c in companions) hexOf(c)],
    'accent': hexOf(accent),
    'onAccent': hexOf(onAccent),
    'ink': hexOf(ink),
    'inkSoft': hexOf(inkSoft),
    'dark': dark,
    'mood': mood.name,
  };
}

PaletteRoles _derive(PaletteSource s, GroundMood mood, bool? side) {
  final a = Hct.fromInt(s.accent);
  final ah = a.hue, ac = a.chroma;
  final page = Hct.fromInt(s.page);
  // The neutrals' hue and chroma: the page's, kept low.
  final nh = page.hue, nc = math.min(page.chroma, 8.0);
  int neutral(double tone) => Hct.from(nh, nc, tone.clamp(0, 100)).toInt();
  int accentAt(double tone, [double? chroma]) =>
      Hct.from(ah, chroma ?? ac, tone.clamp(0, 100)).toInt();

  final dark = mood == GroundMood.deep ? true : (side ?? s.dark);
  final own = dark == s.dark;
  // The page's tone on this side: the screens' own, or a standard one.
  final pt = own ? page.tone : (dark ? 8.0 : 95.0);

  int base, baseDeep;
  switch (mood) {
    case GroundMood.match || GroundMood.deep:
      if (!dark) {
        base = neutral(pt - 2);
        baseDeep = neutral(pt - 7);
      } else if (pt >= 6.5) {
        base = neutral(pt - 3);
        baseDeep = neutral(math.max(pt - 6.5, 1));
      } else {
        // A page already near black: the ground lifts above it instead.
        base = neutral(pt + 8);
        baseDeep = neutral(pt + 4);
      }
    case GroundMood.lifted:
      final c = math.min(ac, 10.0);
      base = dark ? accentAt(pt + 7, c) : accentAt(math.min(pt + 2, 99), c);
      baseDeep = dark ? accentAt(pt + 2, c) : accentAt(pt - 6, c);
    case GroundMood.bold:
      base = s.accent;
      baseDeep = accentAt(a.tone - 8);
  }

  final glowTone = dark ? 80.0 : 90.0;
  final companionTone = dark ? 26.0 : 92.0;
  final cc = math.min(ac, dark ? 22.0 : 30.0);
  // Designed 35° off, then harmonised toward the accent (up to 15°): 20°.
  final companions = [
    for (final d in [-35.0, 35.0])
      () {
        final design = Hct.from((ah + d) % 360, math.max(cc, 1), 70).toInt();
        final h = Hct.fromInt(Blend.harmonize(design, s.accent)).hue;
        return Hct.from(h, cc, companionTone).toInt();
      }(),
  ];

  final bold = mood == GroundMood.bold;
  final ink = bold
      ? s.onAccent
      : own
      ? s.ink
      : neutral(dark ? 94 : 10);
  final inkSoft = bold
      ? oklabMix(s.onAccent, s.accent, 0.3)
      : own
      ? s.inkSoft
      : neutral(dark ? 72 : 42);
  return PaletteRoles(
    base: base,
    baseDeep: baseDeep,
    surface: own ? s.card : neutral(dark ? pt + 5 : 99),
    tint: accentAt(dark ? 20 : 95, math.min(ac, 24)),
    glow: accentAt(glowTone, math.max(ac, 16)),
    companions: companions,
    accent: s.accent,
    onAccent: s.onAccent,
    ink: ink,
    inkSoft: inkSoft,
    dark: bold ? a.tone < 60 : dark,
    mood: mood,
  );
}

/// [argb] at [tone], its hue and chroma kept (as far as the gamut allows).
int toneOf(int argb, double tone) {
  final h = Hct.fromInt(argb);
  return Hct.from(h.hue, h.chroma, tone.clamp(0, 100)).toInt();
}

/// [argb] with its hue moved to [hue] degrees, its chroma and tone kept.
int hueOf(int argb, double hue) {
  final h = Hct.fromInt(argb);
  return Hct.from(hue % 360, h.chroma, h.tone).toInt();
}

/// The WCAG contrast ratio of two colours, 1 to 21.
double contrastRatio(int a, int b) {
  final x = _luminance(a), y = _luminance(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

double _luminance(int argb) {
  final r = _lin(((argb >> 16) & 0xFF) / 255);
  final g = _lin(((argb >> 8) & 0xFF) / 255);
  final b = _lin((argb & 0xFF) / 255);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

double _lin(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _gamma(double c) => c <= 0.0031308
    ? c * 12.92
    : 1.055 * math.pow(c, 1 / 2.4).toDouble() - 0.055;

double _cbrt(double x) =>
    x < 0 ? -math.pow(-x, 1 / 3).toDouble() : math.pow(x, 1 / 3).toDouble();

/// [argb] in OKLab: lightness, a and b.
(double, double, double) oklabOf(int argb) {
  final r = _lin(((argb >> 16) & 0xFF) / 255);
  final g = _lin(((argb >> 8) & 0xFF) / 255);
  final b = _lin((argb & 0xFF) / 255);
  final l = _cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  final m = _cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  final s = _cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  return (
    0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
  );
}

/// The colour at OKLab [l], [a], [b], fully opaque, clipped to sRGB.
int fromOklab(double l, double a, double b) {
  final l_ = l + 0.3963377774 * a + 0.2158037573 * b;
  final m_ = l - 0.1055613458 * a - 0.0638541728 * b;
  final s_ = l - 0.0894841775 * a - 1.2914855480 * b;
  final ll = l_ * l_ * l_, mm = m_ * m_ * m_, ss = s_ * s_ * s_;
  int ch(double v) => (_gamma(v.clamp(0, 1)) * 255).round().clamp(0, 255);
  final r = ch(4.0767416621 * ll - 3.3077115913 * mm + 0.2309699292 * ss);
  final g = ch(-1.2684380046 * ll + 2.6097574011 * mm - 0.3413193965 * ss);
  final bl = ch(-0.0041960863 * ll - 0.7034186147 * mm + 1.7076147010 * ss);
  return 0xFF000000 | (r << 16) | (g << 8) | bl;
}

/// [a] and [b] mixed [t] of the way, in OKLab (alpha mixed straight), so
/// the middle of two colours is a colour and not a grey.
int oklabMix(int a, int b, double t) {
  if (t <= 0) return a;
  if (t >= 1) return b;
  final (l1, a1, b1) = oklabOf(a);
  final (l2, a2, b2) = oklabOf(b);
  final rgb = fromOklab(
    l1 + (l2 - l1) * t,
    a1 + (a2 - a1) * t,
    b1 + (b2 - b1) * t,
  );
  final al1 = (a >> 24) & 0xFF, al2 = (b >> 24) & 0xFF;
  final al = (al1 + (al2 - al1) * t).round();
  return (al << 24) | (rgb & 0xFFFFFF);
}

/// `#RRGGBB` for [argb].
String hexOf(int argb) =>
    '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

/// The colour a `#RRGGBB` (or `#AARRGGBB`) string names; null for anything
/// else.
int? parseHex(Object? v) {
  if (v is! String || !v.startsWith('#')) return null;
  final h = v.substring(1);
  final n = int.tryParse(h, radix: 16);
  if (n == null) return null;
  return switch (h.length) {
    6 => 0xFF000000 | n,
    8 => n,
    _ => null,
  };
}

/// The four moods' roles for [s] on both sides, as the studio reads them:
/// `{"light": {"match": {...}, ...}, "dark": {...}, "source": {...}}`.
Map<String, Object?> paletteJson(PaletteSource s) => {
  'source': s.toJson(),
  'screens': s.dark ? 'dark' : 'light',
  for (final dark in [false, true])
    dark ? 'dark' : 'light': {
      for (final m in GroundMood.values)
        m.name: s.roles(mood: m, dark: dark).toJson(),
    },
};

/// The named palettes the studio's ground editor offers for [s], each a
/// moving ground's `{"top", "bottom", "colours", "light", "ink", "mood"}`: the
/// app's palette in each mood (a dark ground's glow already softened over
/// its base). The editor draws and saves these; it never turns a hue.
Map<String, Map<String, Object?>> groundPalettes(PaletteSource s) {
  Map<String, Object?> of(PaletteRoles r) => {
    'top': hexOf(r.base),
    'bottom': hexOf(r.baseDeep),
    'colours': [
      hexOf(r.dark ? oklabMix(r.base, r.glow, 0.6) : r.glow),
      for (final c in r.companions) hexOf(c),
    ],
    'light': !r.dark,
    'ink': hexOf(r.ink),
    'mood': r.mood.name,
  };
  return {
    'Match': of(s.roles()),
    'Lifted': of(s.roles(mood: GroundMood.lifted)),
    'Deep': of(s.roles(mood: GroundMood.deep)),
    s.dark ? 'Light' : 'Deep lifted': of(
      s.roles(mood: GroundMood.lifted, dark: !s.dark),
    ),
    'Bold': of(s.roles(mood: GroundMood.bold)),
  };
}
