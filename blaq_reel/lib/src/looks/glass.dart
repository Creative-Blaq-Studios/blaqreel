/// Glass Layers, worn by a narrated reel.
library;

import 'package:flutter/widgets.dart';

import '../packs/brand.dart';
import '../packs/glass_layers.dart';
import 'look.dart';

/// Glass Layers: the brand ink with the accent glowing (the pack's `ink`
/// ground), the phone leaning back and swinging slowly, lifted parts rising
/// high and sharp while the screen behind them softens, the next screen
/// coming up through the last.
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
      plate: mix(brand.ink, black, 0.25).withValues(alpha: 0.88),
      typeBox: mix(brand.ink, black, 0.3),
      typeInk: mix(brand.paper, white, 0.7),
      marker: brand.accent.withValues(alpha: 0.42),
    ),
    type: LookType(
      weight: 800,
      tracking: -0.03,
      height: 1.06,
      size: const LookSizes(wide: 1.06, vertical: 1.04),
      glow: brand.ink.withValues(alpha: 0.6),
    ),
    device: LookDevice(
      body: mix(brand.ink, white, 0.1),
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
      aperture: 2.4,
      depth: 26,
    ),
  );
}
