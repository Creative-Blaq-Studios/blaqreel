/// Story Ad, worn by a narrated reel.
library;

import 'package:flutter/widgets.dart';

import '../backdrop.dart';
import '../packs/brand.dart';
import 'look.dart';

/// Story Ad: the brand ink, deep at the foot, the voice a few words at a
/// time on big cards (light ones, the key words on the accent), screens
/// cutting straight to the next, the camera punching in on each part.
Look storyLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF), black = Color(0xFF000000);
  Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  return Look(
    info: lookInfo('story')!,
    tokens: LookTokens(
      ground: Backdrop(
        top: mix(brand.ink, white, 0.06),
        bottom: mix(brand.ink, black, 0.6),
        vignette: 0.45,
        light: false,
        glows: [
          Glow(
            brand.accent.withValues(alpha: 0.16),
            center: const Alignment(0, 0.9),
            radius: 0.6,
            period: 13,
          ),
        ],
      ),
      ink: brand.paper,
      accent: brand.accent,
      secondary: mix(brand.paper, white, 0.6),
      plate: mix(brand.paper, white, 0.5),
      typeBox: brand.ink,
      typeInk: mix(brand.paper, white, 0.7),
      onAccent: brand.ink,
    ),
    type: const LookType(
      weight: 900,
      tracking: -0.035,
      height: 1.0,
      size: LookSizes(wide: 1.15, vertical: 1.3, square: 1.2, portrait: 1.25),
    ),
    device: LookDevice(
      body: mix(brand.ink, white, 0.14),
      scale: 0.92,
      shadow: 1.2,
    ),
    camera: const LookCamera(
      driftFrom: 1,
      driftTo: 1.04,
      focusZoom: 1.7,
      liftZoom: 1.34,
      liftHeight: 80,
      dim: 0.36,
    ),
  );
}
