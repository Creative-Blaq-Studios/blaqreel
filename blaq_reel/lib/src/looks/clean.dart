/// Clean Studio: the narrated default.
library;

import 'package:flutter/widgets.dart';

import '../backdrop.dart';
import '../packs/brand.dart';
import 'look.dart';

/// Clean Studio: a pale paper ground with soft fields of the accent and a
/// lilac, ink type, the phone in an ink body, the camera closing in on each
/// part as it is named. From Apple's support films.
Look cleanLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF);
  Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  final paper = brand.paper;
  const lilac = Color(0xFFC9B8F0);
  final look = Look(
    info: lookInfo('clean')!,
    tokens: LookTokens(
      ground: Backdrop(
        top: mix(paper, white, 0.35),
        bottom: mix(paper, const Color(0xFFE4E0F0), 0.55),
        vignette: 0.05,
        light: true,
        glows: [
          Glow(
            brand.accent.withValues(alpha: 0.62),
            center: const Alignment(0.66, -0.66),
            radius: 0.55,
            drift: const Offset(0.05, 0.04),
            period: 14,
          ),
          Glow(
            lilac.withValues(alpha: 0.5),
            center: const Alignment(-0.78, 0.86),
            radius: 0.5,
            drift: const Offset(0.05, 0.03),
            period: 17,
          ),
          Glow(
            const Color(0xFFF2A65A).withValues(alpha: 0.14),
            center: const Alignment(0.1, 0.2),
            radius: 0.4,
            period: 12,
          ),
        ],
      ),
      ink: brand.ink,
      accent: brand.accent,
      secondary: lilac,
      plate: mix(paper, white, 0.6).withValues(alpha: 0.94),
      typeBox: brand.ink,
      typeInk: mix(paper, white, 0.7),
    ),
  );
  final ground = ctx.ground;
  return ground == null ? look : look.onGround(ground, brand);
}
