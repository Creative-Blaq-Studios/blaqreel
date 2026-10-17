/// Kinetic Launch, worn by a narrated reel.
library;

import 'package:flutter/widgets.dart';

import '../camera.dart';
import '../layer.dart';
import '../motion.dart';
import '../packs/brand.dart';
import '../packs/kinetic_launch.dart';
import '../scene.dart';
import '../time.dart';
import '../words.dart';
import 'look.dart';

/// Kinetic Launch: the pack's light ground of slow accent blobs, bold tight
/// words with the key one marked in the accent, the phone swung toward
/// them, the screen behind a lifted part softening.
Look kineticLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF);
  Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  return Look(
    info: lookInfo('kinetic')!,
    tokens: LookTokens(
      ground: withLight(KineticLaunch.groundOf(brand), true),
      ink: brand.ink,
      accent: brand.accent,
      secondary: mix(brand.accent, white, 0.5),
      plate: mix(brand.paper, white, 0.55).withValues(alpha: 0.94),
      typeBox: brand.ink,
      typeInk: mix(brand.paper, white, 0.7),
      marker: brand.accent.withValues(alpha: 0.85),
    ),
    type: const LookType(
      weight: 800,
      tracking: -0.03,
      height: 1.04,
      size: LookSizes(wide: 1.14, vertical: 1.08, square: 1.1, portrait: 1.08),
    ),
    device: const LookDevice(
      scale: 0.98,
      tilt: 4,
      turn: -14,
      sway: 2.5,
      period: 8,
    ),
    camera: const LookCamera(
      driftFrom: 0.97,
      driftTo: 1.03,
      liftZoom: 1.22,
      liftHeight: 140,
      aperture: 1.4,
      depth: 34,
    ),
    end: kineticEndCard,
  );
}

/// Kinetic Launch's last card: the logo growing in, its line arriving word
/// by word with the key part marked, the address fading up.
Scene kineticEndCard(LookEndCard c) {
  final l = c.length;
  final stage = c.format.logical;
  final wide = !c.format.isTall;
  final t = c.look.tokens;
  final brand = c.brand;
  final logo = c.logo;
  return Scene(
    name: 'end',
    length: l,
    camera: Camera.tracks(zoom: Track.from(0.98).to(l, 1.03, Ease.linear)),
    layers: [
      if (logo != null)
        Layer.timed(
          logo,
          size: c.logoSize * c.logoScale,
          position: Offset(
            stage.width * c.logoOffset.dx,
            stage.height * (c.logoOffset.dy - 0.08 - c.lift),
          ),
          motion: Motion(
            scale: Track.from(0.85).to(900.ms, 1, Ease.out),
            opacity: Track.from(0).to(500.ms, 1, Ease.out),
          ),
        ),
    ],
    words: [
      if (c.line != null)
        Words(
          c.line!,
          at: 700.ms,
          reveal: Reveal.words,
          stagger: 80.ms,
          align: Alignment(0, wide ? 0.42 : 0.3),
          textAlign: TextAlign.center,
          maxWidth: 0.9,
          offset: Offset(0, -c.lift),
          accent: t.ink,
          marker: true,
          markerColor: t.marker ?? t.accent,
          style: c.look.type.line(brand, wide ? 30 : 28, t.ink),
        ),
      if (c.url != null)
        Words(
          c.url!,
          at: 1.3.s,
          reveal: Reveal.fade,
          align: Alignment(0, wide ? 0.68 : 0.48),
          textAlign: TextAlign.center,
          style: brand.small(wide ? 15 : 14, t.ink.withValues(alpha: 0.7)),
        ),
    ],
  );
}
