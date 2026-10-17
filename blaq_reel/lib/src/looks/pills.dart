/// Caption Pills, worn by a narrated reel.
library;

import 'package:flutter/widgets.dart';

import '../backdrop.dart';
import '../packs/brand.dart';
import 'look.dart';

/// Caption Pills: screens slide over a soft gradient of the accent, the
/// phone a little smaller and centred, and each line of the voice rides on
/// a rounded pill in the accent under it, its words lighting as they are
/// said, a new pill for every line. From Todoist's feature films.
Look pillsLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF);
  Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  final tall = ctx.tall;
  // A blush for the far corner: it sits well beside any accent.
  const blush = Color(0xFFFFC7D4);
  return Look(
    info: lookInfo('pills')!,
    tokens: LookTokens(
      // A near-white tint of the accent, with the accent and a blush
      // glowing at two corners: no grey where the colours meet.
      ground: Backdrop(
        top: mix(brand.accent, white, 0.86),
        bottom: mix(brand.accent, white, 0.9),
        vignette: 0.03,
        light: true,
        glows: [
          Glow(
            brand.accent.withValues(alpha: 0.7),
            center: const Alignment(-0.85, -0.8),
            radius: 0.75,
            drift: const Offset(0.05, 0.04),
            period: 15,
          ),
          Glow(
            blush.withValues(alpha: 0.95),
            center: const Alignment(0.9, 0.85),
            radius: 0.8,
            drift: const Offset(0.04, 0.05),
            period: 18,
          ),
        ],
      ),
      ink: brand.ink,
      accent: brand.accent,
      secondary: blush,
      plate: white.withValues(alpha: 0.9),
      typeBox: brand.ink,
      typeInk: mix(brand.paper, white, 0.7),
      onAccent: readableOn(brand.accent, brand),
    ),
    type: LookType(
      weight: 700,
      tracking: -0.015,
      height: 1.14,
      size: const LookSizes(wide: 1.12, vertical: 1.24),
      label: false,
      // Under the phone, lifted a little off the foot of the frame.
      place: LookPlace(
        offset: Offset(0, tall ? -0.03 : -0.01),
        width: tall ? 0.9 : 0.5,
        textAlign: TextAlign.center,
      ),
    ),
    device: LookDevice(
      shadow: 0.9,
      scale: tall ? 0.86 : 0.7,
      // Centred over its pill, and high enough that three rows of words
      // (a long line) still clear it.
      at: Offset(0.5, tall ? 0.345 : (ctx.format.isWide ? 0.39 : 0.38)),
    ),
    camera: const LookCamera(
      driftFrom: 0.99,
      driftTo: 1.02,
      // Gentle closes-in: the phone must not grow into the pill.
      focusZoom: 1.12,
      liftZoom: 1.06,
      liftHeight: 90,
    ),
    moves: const LookMoves(captions: CaptionMove.pill),
  );
}
