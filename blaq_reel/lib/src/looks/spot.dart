/// Spotlight Guide, worn by a narrated reel.
library;

import 'package:flutter/widgets.dart';

import '../backdrop.dart';
import '../packs/brand.dart';
import 'look.dart';

/// Spotlight Guide: a calm how-to. The frame is dimmed to near black and
/// only the phone is lit, standing in a pool of light; a focus lights only
/// its part, and a tooltip with an arrow names every tap as the fingertip
/// arrives. From Coinbase's guides.
Look spotLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF), black = Color(0xFF000000);
  Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  return Look(
    info: lookInfo('spot')!,
    tokens: LookTokens(
      ground: Backdrop(
        top: mix(brand.ink, black, 0.35),
        bottom: mix(brand.ink, black, 0.72),
        vignette: 0.5,
        light: false,
      ),
      ink: brand.paper,
      accent: brand.accent,
      secondary: mix(brand.paper, brand.ink, 0.45),
      plate: mix(brand.ink, white, 0.07).withValues(alpha: 0.94),
      plateRadius: 0.3,
      typeBox: mix(brand.ink, white, 0.1),
      typeInk: brand.paper,
      marker: brand.accent.withValues(alpha: 0.3),
      onAccent: brand.ink,
    ),
    type: const LookType(
      weight: 600,
      tracking: -0.02,
      height: 1.16,
      size: LookSizes(wide: 0.96, vertical: 1.02),
    ),
    device: LookDevice(
      body: mix(brand.ink, white, 0.2),
      shadow: 0,
      scale: 0.97,
      turn: -5,
      sway: 1.5,
      period: 12,
    ),
    camera: LookCamera(
      driftFrom: 0.99,
      driftTo: 1.015,
      focusZoom: 1.5,
      liftZoom: 1.2,
      liftHeight: 70,
      dim: 0.55,
      // A true scrim: the screen outside what is lit goes dark.
      scrim: mix(brand.ink, black, 0.45),
    ),
    props: LookProps(behind: (c, s, f) => _stage(c, s, f, brand)),
  );
}

/// The pool of light the phone stands in, in the accent: soft all round, so
/// it holds when the camera closes in on a part.
void _stage(Canvas canvas, Size stage, LookFrame f, Brand brand) {
  final p = f.phone;
  final pool = Rect.fromCenter(
    center: p.center,
    width: p.width * 3.4,
    height: p.height * 1.8,
  );
  canvas.drawOval(
    pool,
    Paint()
      ..shader = RadialGradient(
        colors: [
          brand.accent.withValues(alpha: 0.22 * f.strength),
          brand.accent.withValues(alpha: 0),
        ],
      ).createShader(pool),
  );
}
