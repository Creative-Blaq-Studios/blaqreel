/// Hero 3D, worn by a narrated reel.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../backdrop.dart';
import '../packs/brand.dart';
import 'look.dart';

/// Hero 3D: the world the hero renderer's orbit and macro moods stand in,
/// so a reel that opens on a hero clip (`"open": {"hero": …}`) or plays one
/// on a word (the `hero` action) keeps that world between them: near black
/// with a low wash of the accent, the phone in a dark glossy body, a thin
/// ring of the accent orbiting behind it, deep depth blur.
///
/// The clips themselves are rendered by `blaq_reel hero render` and placed
/// by the spec; this look is everything around them.
Look heroLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF), black = Color(0xFF000000);
  Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  final ground = mix(brand.ink, black, 0.6);
  final look = Look(
    info: lookInfo('hero')!,
    tokens: LookTokens(
      ground: Backdrop(
        top: mix(ground, black, 0.25),
        bottom: ground,
        vignette: 0.3,
        light: false,
        glows: [
          Glow(
            brand.accent.withValues(alpha: 0.26),
            center: const Alignment(0.45, 0.62),
            radius: 0.7,
            drift: const Offset(0.04, 0.02),
            period: 16,
          ),
          Glow(
            brand.accent.withValues(alpha: 0.1),
            center: const Alignment(-0.7, -0.6),
            radius: 0.45,
            period: 19,
          ),
        ],
      ),
      ink: brand.paper,
      accent: brand.accent,
      secondary: mix(brand.accent, white, 0.3),
      plate: mix(brand.ink, black, 0.5).withValues(alpha: 0.9),
      typeBox: mix(brand.ink, black, 0.45),
      typeInk: mix(brand.paper, white, 0.7),
      marker: brand.accent.withValues(alpha: 0.35),
    ),
    type: const LookType(weight: 800, tracking: -0.03, height: 1.08),
    device: LookDevice(
      body: mix(brand.ink, const Color(0xFF2A2A30), 0.6),
      shadow: 0.45,
      tilt: 4,
      turn: -16,
      roll: -3,
      sway: 2.5,
      period: 10,
    ),
    camera: const LookCamera(
      driftFrom: 0.98,
      driftTo: 1.04,
      focusZoom: 1.5,
      dim: 0.42,
      aperture: 1.2,
      depth: 34,
    ),
    props: const LookProps(behind: _orbit),
  );
  // A spec's own ground dresses it, as it does Clean Studio.
  final own = ctx.ground;
  return own == null ? look : look.onGround(own, brand);
}

/// A thin ring of the accent tilted round the phone, a brighter arc
/// travelling along it, as the hero renderer's glowing ring.
void _orbit(Canvas canvas, Size stage, LookFrame f) {
  final c = f.phone.center;
  final w = f.phone.height * 1.25, h = f.phone.height * 0.24;
  final accent = f.look.tokens.accent;
  canvas.save();
  canvas.translate(c.dx, c.dy + f.phone.height * 0.06);
  canvas.rotate(-0.1);
  final rect = Rect.fromCenter(center: Offset.zero, width: w, height: h);
  final thin = stage.shortestSide * 0.0024;
  canvas.drawOval(
    rect,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thin * 4
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, thin * 4)
      ..color = accent.withValues(alpha: 0.22 * f.strength),
  );
  canvas.drawOval(
    rect,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thin
      ..color = accent.withValues(alpha: 0.55 * f.strength),
  );
  // The bright arc, once round every eight seconds.
  final start = -f.t * 2 * math.pi / 8;
  canvas.drawArc(
    rect,
    start,
    0.9,
    false,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thin * 2.2
      ..strokeCap = StrokeCap.round
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, thin)
      ..color = accent.withValues(alpha: 0.95 * f.strength),
  );
  canvas.restore();
}
