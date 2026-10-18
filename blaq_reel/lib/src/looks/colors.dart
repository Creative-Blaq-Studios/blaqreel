import 'dart:ui';

import '../backdrop.dart';
import '../ground.dart';
import '../packs/brand.dart';
import 'look.dart';

/// A reel's own colours over every look it wears: a spec's `colors`.
///
/// ```json
/// "colors": {
///   "ground": ["#0F1A2B", "#05080F"],
///   "glow": "#FFD97A",
///   "ink": "#FFFFFF",
///   "accent": "#FFD97A",
///   "marker": "#FFD97A",
///   "plate": "#000000CC",
///   "label": "#FFD97A"
/// }
/// ```
///
/// `ground` is the background, one colour or a top and a bottom; a look's
/// own movement, glows and vignette stay, in these colours. `glow` tints the
/// look's soft lights. `ink` is the type, `accent` the anchors' marks and
/// the step label's number, `marker` the band under anchor words, `plate`
/// the box behind the spoken line (and cards), `label` the step label's
/// box. Each is `#RRGGBB`, or `#RRGGBBAA` with its opacity. A background
/// that turns a light look dark (or a dark one light) turns its type and
/// plate to read on it, unless `ink` and `plate` say otherwise.
class ReelColors {
  /// Colours; any left null keep the look's.
  const ReelColors({
    this.top,
    this.bottom,
    this.glow,
    this.ink,
    this.accent,
    this.marker,
    this.plate,
    this.label,
  });

  /// The background's top and bottom.
  final Color? top, bottom;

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
    Color? top, bottom;
    if (g is List && g.isNotEmpty) {
      top = color(g.first);
      bottom = color(g.length > 1 ? g[1] : g.first) ?? top;
    } else {
      top = bottom = color(g);
    }
    final out = ReelColors(
      top: top,
      bottom: bottom,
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

  /// Whether a ground from [top] to [bottom] is light, so type on it goes
  /// dark.
  static bool isLight(Color top, Color bottom) {
    final mid = Color.lerp(top, bottom, 0.5)!;
    return mid.computeLuminance() > 0.4;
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
    final top = this.top, bottom = this.bottom ?? this.top;
    if (top != null && bottom != null) {
      final light = isLight(top, bottom);
      final was = t.ground;
      final glows = [
        for (final g in was.glows)
          glow == null
              ? g
              : Glow(
                  glow!.withValues(alpha: g.color.a),
                  center: g.center,
                  radius: g.radius,
                  drift: g.drift,
                  period: g.period,
                  strength: g.strength,
                ),
      ];
      final motion = was.motion;
      ground = Backdrop(
        top: top,
        bottom: bottom,
        glows: glows,
        vignette: light ? was.vignette.clamp(0, 0.15) : was.vignette,
        floor: was.floor == null ? null : Color.lerp(bottom, top, 0.15),
        motion: motion == null
            ? null
            : GroundMotion(
                pattern: motion.pattern,
                colours: [glow ?? Color.lerp(top, bottom, 0.5)!, top, bottom],
                speed: motion.speed,
                seed: motion.seed,
                bpm: motion.bpm,
                light: light,
                grain: motion.grain,
                ink: motion.ink,
              ),
        light: light,
        image: was.image,
        imageDim: was.imageDim,
      );
      // Turned light or dark: the type and plate turned to read on it.
      if ((was.light ?? true) != light) {
        const white = Color(0xFFFFFFFF), black = Color(0xFF000000);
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
