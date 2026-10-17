/// Glass Layers, worn by a narrated reel.
library;

import 'package:flutter/widgets.dart';

import '../packs/brand.dart';
import '../packs/glass_layers.dart';
import 'look.dart';

/// Glass Layers: the brand ink with the accent glowing (the pack's `ink`
/// ground), the spoken line on a pane of frosted glass, the phone leaning
/// back and swinging slowly, lifted parts rising high and sharp while the
/// screen behind them softens, the next screen coming up through the last.
Look glassLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF), black = Color(0xFF000000);
  Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  final ground = GlassLayers(
    brand: brand,
    beats: const [],
  ).backdropOf(GlassLook.ink);
  return Look(
    info: lookInfo('glass')!,
    tokens: LookTokens(
      ground: withLight(ground, false),
      ink: brand.paper,
      accent: brand.accent,
      secondary: mix(brand.accent, white, 0.4),
      // Frosted glass: a pale veil that blurs the ground behind the line.
      plate: white.withValues(alpha: 0.08),
      plateBlur: 22,
      plateRadius: 0.32,
      typeBox: mix(brand.ink, black, 0.3),
      typeInk: mix(brand.paper, white, 0.7),
      marker: brand.accent.withValues(alpha: 0.42),
    ),
    type: const LookType(
      weight: 800,
      tracking: -0.03,
      height: 1.06,
      size: LookSizes(wide: 1.06, vertical: 1.04),
    ),
    device: LookDevice(
      body: mix(brand.ink, white, 0.22),
      shadow: 1.5,
      scale: 0.96,
      tilt: 9,
      turn: -13,
      roll: -2,
      sway: 3,
      period: 10,
    ),
    camera: const LookCamera(
      driftFrom: 0.97,
      driftTo: 1.03,
      focusZoom: 1.45,
      liftZoom: 1.18,
      liftHeight: 150,
      dim: 0.34,
      aperture: 1.6,
      depth: 26,
    ),
  );
}
