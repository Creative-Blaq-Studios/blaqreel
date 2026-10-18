import 'dart:ui';

import '../backdrop.dart';
import '../packs/brand.dart';
import 'look.dart';

/// A reel's own colours over every look it wears: a spec's `colors`.
///
/// ```json
/// "colors": {
///   "ground": {"colors": ["#1E3A8A", "#7C3AED", "#0B1220"],
///              "stops": [0, 0.55, 1], "angle": 160},
///   "ink": "#FFFFFF",
///   "accent": "#FFD97A",
///   "marker": "#FFD97A",
///   "plate": "#000000CC",
///   "label": "#FFD97A"
/// }
/// ```
///
/// `ground` is the background: one colour, a list of colours run evenly top
/// to bottom, or a gradient of `colors` at `stops` (fractions along it) at
/// `angle` (degrees as CSS writes them: 180 top to bottom, 90 left to
/// right). It is drawn as given, under the look's vignette: the look's own
/// moving pattern, glows and picture stand aside (`glow` keeps its glows,
/// in that colour). `ink` is the type, `accent` the anchors' marks and the
/// step label's number, `marker` the band under anchor words, `plate` the
/// box behind the spoken line (and cards), `label` the step label's box.
/// Each is `#RRGGBB`, or `#RRGGBBAA` with its opacity. A background that
/// turns a light look dark (or a dark one light) turns its type and plate
/// to read on it, unless `ink` and `plate` say otherwise.
class ReelColors {
  /// Colours; any left null keep the look's.
  const ReelColors({
    this.ground,
    this.groundStops,
    this.groundAngle = 180,
    this.glow,
    this.ink,
    this.accent,
    this.marker,
    this.plate,
    this.label,
  });

  /// The background's colours, in order along it; null keeps the look's.
  final List<Color>? ground;

  /// Where each of [ground] sits, 0 to 1; null spaces them evenly.
  final List<double>? groundStops;

  /// The background's direction, in degrees as CSS writes it.
  final double groundAngle;

  /// The soft lights' colour.
  final Color? glow;

  /// The type.
  final Color? ink;

  /// Anchors' marks, the step label's number, the typing caret.
  final Color? accent;

  /// The band under anchor words.
  final Color? marker;

  /// The box behind the spoken line, and behind cards.
  final Color? plate;

  /// The step label's box.
  final Color? label;

  /// The background's first colour.
  Color? get top => ground?.first;

  /// The background's last colour.
  Color? get bottom => ground?.last;

  /// A colour as a spec writes it: `#RRGGBB` or `#RRGGBBAA`; null otherwise.
  static Color? color(Object? v) {
    if (v is! String) return null;
    final m = RegExp(r'^#([0-9a-fA-F]{6})([0-9a-fA-F]{2})?$').firstMatch(v);
    if (m == null) return null;
    final rgb = int.parse(m.group(1)!, radix: 16);
    final a = m.group(2) == null ? 0xFF : int.parse(m.group(2)!, radix: 16);
    return Color((a << 24) | rgb);
  }

  /// The colours a spec's `colors` gives; null when it gives none.
  static ReelColors? of(Object? v) {
    if (v is! Map) return null;
    final g = v['ground'];
    List<Color>? ground;
    List<double>? stops;
    var angle = 180.0;
    if (g is String) {
      final c = color(g);
      if (c != null) ground = [c];
    } else if (g is List) {
      ground = [for (final x in g) ?color(x)];
    } else if (g is Map) {
      ground = [for (final x in (g['colors'] as List?) ?? const []) ?color(x)];
      final at = g['stops'];
      if (at is List &&
          at.length == ground.length &&
          at.every((x) => x is num)) {
        stops = [for (final x in at) (x as num).toDouble().clamp(0.0, 1.0)];
      }
      if (g['angle'] is num) angle = (g['angle']! as num).toDouble() % 360;
    }
    if (ground != null && ground.isEmpty) ground = null;
    final out = ReelColors(
      ground: ground,
      groundStops: stops,
      groundAngle: angle,
      glow: color(v['glow']),
      ink: color(v['ink']),
      accent: color(v['accent']),
      marker: color(v['marker']),
      plate: color(v['plate']),
      label: color(v['label']),
    );
    return [
          out.top,
          out.glow,
          out.ink,
          out.accent,
          out.marker,
          out.plate,
          out.label,
        ].every((c) => c == null)
        ? null
        : out;
  }

  /// Whether a ground of [colors] is light, so type on it goes dark: their
  /// average is.
  static bool isLight(List<Color> colors) =>
      Backdrop(
        top: colors.first,
        bottom: colors.last,
        colors: colors,
      ).mid.computeLuminance() >
      0.4;

  /// The background as a backdrop, keeping [was]'s vignette; null when this
  /// gives none.
  Backdrop? backdrop([Backdrop? was]) {
    final cs = ground;
    if (cs == null) return null;
    final light = isLight(cs);
    final vignette = was?.vignette ?? 0.35;
    return Backdrop(
      top: cs.first,
      bottom: cs.last,
      colors: cs.length > 1 ? cs : null,
      stops: cs.length > 1 ? groundStops : null,
      angle: groundAngle,
      glows: glow == null || was == null
          ? const []
          : [
              for (final g in was.glows)
                Glow(
                  glow!.withValues(alpha: g.color.a),
                  center: g.center,
                  radius: g.radius,
                  drift: g.drift,
                  period: g.period,
                  strength: g.strength,
                ),
            ],
      vignette: light ? vignette.clamp(0, 0.15) : vignette,
      light: light,
    );
  }

  /// [look] in these colours, its end card too. The phone keeps the body the
  /// look gives it on this ground: [ink] colours the type, not the phone.
  Look on(Look look, Brand brand) {
    final end = look.endTokens;
    final tokens = _dress(look.tokens, brand);
    final keep = ink != null && look.device.body == null;
    return look.copyWith(
      tokens: tokens,
      endTokens: end == null ? null : _dress(end, brand),
      device: keep
          ? look.device.copyWith(
              body: _dress(look.tokens, brand, ownInk: false).ink,
            )
          : null,
    );
  }

  LookTokens _dress(LookTokens t, Brand brand, {bool ownInk = true}) {
    var ground = t.ground, ink = t.ink, plate = t.plate;
    final mine = backdrop(t.ground);
    if (mine != null) {
      ground = mine;
      // Turned light or dark: the type and plate turned to read on it.
      if ((t.ground.light ?? true) != mine.light) {
        const white = Color(0xFFFFFFFF), black = Color(0xFF000000);
        final light = mine.light!;
        ink = light ? brand.ink : brand.paper;
        plate = light
            ? Color.lerp(brand.paper, white, 0.6)!.withValues(alpha: 0.94)
            : Color.lerp(brand.ink, black, 0.2)!.withValues(alpha: 0.9);
      }
    }
    return LookTokens(
      ground: ground,
      ink: (ownInk ? this.ink : null) ?? ink,
      accent: accent ?? t.accent,
      secondary: label ?? t.secondary,
      plate: this.plate ?? plate,
      typeBox: t.typeBox,
      typeInk: t.typeInk,
      marker: marker ?? t.marker,
      onAccent: t.onAccent,
      plateBlur: t.plateBlur,
      plateRadius: t.plateRadius,
    );
  }
}
