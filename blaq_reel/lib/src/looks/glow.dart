/// Dark Glow, worn by a narrated reel.
library;

import 'package:flutter/widgets.dart';

import '../camera.dart';
import '../layer.dart';
import '../motion.dart';
import '../packs/brand.dart';
import '../packs/dark_glow.dart';
import '../scene.dart';
import '../time.dart';
import '../words.dart';
import 'look.dart';

/// Dark Glow: the pack's near-black ground with one slow glow of the
/// accent, the phone in a dark body glowing at its edges, the camera
/// gliding at an angle.
Look glowLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF), black = Color(0xFF000000);
  Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  return Look(
    info: lookInfo('glow')!,
    tokens: LookTokens(
      ground: withLight(DarkGlow.groundOf(brand), false),
      ink: brand.paper,
      accent: brand.accent,
      secondary: mix(brand.accent, white, 0.3),
      plate: mix(brand.ink, black, 0.55).withValues(alpha: 0.9),
      typeBox: mix(brand.ink, black, 0.5),
      typeInk: mix(brand.paper, white, 0.7),
      marker: brand.accent.withValues(alpha: 0.35),
    ),
    type: LookType(
      weight: 800,
      tracking: -0.03,
      height: 1.08,
      glow: brand.accent.withValues(alpha: 0.18),
    ),
    device: LookDevice(
      body: mix(brand.ink, black, 0.55),
      shadow: 0.5,
      glow: brand.accent,
      tilt: 5,
      turn: -11,
      sway: 2,
      period: 11,
    ),
    camera: const LookCamera(
      driftFrom: 0.985,
      driftTo: 1.04,
      focusZoom: 1.5,
      dim: 0.4,
      aperture: 1.1,
      depth: 36,
    ),
    end: glowEndCard,
  );
}

/// Dark Glow's last card: the logo sharpening out of a blur, the address
/// under it in the accent.
Scene glowEndCard(LookEndCard c) {
  final l = c.length;
  final stage = c.format.logical;
  final wide = !c.format.isTall;
  final logo = c.logo;
  return Scene(
    name: 'end',
    length: l,
    camera: Camera.tracks(zoom: Track.from(0.96).to(l, 1.02)),
    layers: [
      if (logo != null)
        Layer.timed(
          logo,
          size: c.logoSize * c.logoScale,
          position: Offset(
            stage.width * c.logoOffset.dx,
            stage.height * (c.logoOffset.dy - 0.05),
          ),
          motion: Motion(
            blur: Track.from(10).to(900.ms, 0, Ease.out),
            opacity: Track.from(0).to(700.ms, 1, Ease.out),
          ),
        ),
    ],
    words: [
      if (c.line != null)
        Words(
          c.line!,
          at: 600.ms,
          reveal: Reveal.letters,
          stagger: 30.ms,
          align: Alignment(0, wide ? 0.3 : 0.2),
          textAlign: TextAlign.center,
          maxWidth: 0.9,
          accent: c.look.tokens.accent,
          style: c.look.type.line(c.brand, wide ? 30 : 28, c.look.tokens.ink),
        ),
      if (c.url != null)
        Words(
          c.url!,
          at: 900.ms,
          reveal: Reveal.fade,
          align: Alignment(0, wide ? 0.5 : 0.35),
          textAlign: TextAlign.center,
          style: c.brand.small(16, c.look.tokens.accent, weight: 600),
        ),
    ],
  );
}
