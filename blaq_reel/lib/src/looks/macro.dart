/// Macro Dark, worn by a narrated reel.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../backdrop.dart';
import '../camera.dart';
import '../lens.dart';
import '../packs/brand.dart';
import '../palette.dart';
import '../scene.dart';
import '../time.dart';
import 'art.dart';
import 'endcard.dart';
import 'look.dart';

/// Macro Dark: a close camera that never rests skims tilted panels in the
/// dark, the one in focus sharp and the rest falling away in an optical blur
/// that blooms where the light is, one line of quiet type, no cuts (the
/// screens wait side by side and the camera glides to each). From Linear's
/// close, soft product films.
Look macroLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF), black = Color(0xFF000000);
  Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  // The app's neutrals taken nearly to black, its words on them.
  final p = brand.palette.dark;
  final night = ReelPalette.mix(p.baseDeep, black, 0.35);
  final panel = ReelPalette.mix(p.base, p.surface, 0.4);
  final cool = p.ink;
  final look = Look(
    info: lookInfo('macro')!,
    tokens: LookTokens(
      ground: Backdrop(
        top: p.base,
        bottom: night,
        vignette: 0.6,
        light: false,
        glows: [
          Glow(
            p.glow.withValues(alpha: 0.12),
            center: const Alignment(0.78, -0.7),
            radius: 0.8,
            drift: const Offset(0.06, 0.05),
            period: 17,
          ),
          Glow(
            p.companions[0].withValues(alpha: 0.3),
            center: const Alignment(-0.9, 0.8),
            radius: 0.7,
            drift: const Offset(0.05, 0.04),
            period: 21,
          ),
        ],
      ),
      ink: cool,
      accent: brand.accent,
      secondary: mix(brand.accent, white, 0.4),
      plate: panel.withValues(alpha: 0.9),
      typeBox: panel,
      typeInk: cool,
      marker: brand.accent.withValues(alpha: 0.3),
    ),
    type: const LookType(
      weight: 520,
      tracking: -0.025,
      height: 1.12,
      size: LookSizes(wide: 0.96),
      label: false,
    ),
    device: LookDevice(
      body: mix(panel, black, 0.3),
      shadow: 0.3,
      tilt: 20,
      turn: -30,
      roll: 5,
      sway: 2.5,
      period: 13,
    ),
    camera: const LookCamera(
      driftFrom: 1.4,
      driftTo: 1.85,
      focusZoom: 1.18,
      liftZoom: 1.08,
      liftHeight: 90,
      dim: 0.5,
      aperture: 1.2,
      depth: 30,
      lens: Lens(
        blur: 13,
        band: 0.1,
        reach: 0.62,
        stretch: 2.8,
        angle: -24,
        bloom: 0.35,
      ),
      skimFrom: Offset(0.0, -0.08),
      skimTo: Offset(0.14, 0.08),
      path: LookPath(
        across: 470,
        down: 30,
        depth: 90,
        wind: false,
        ahead: 1,
        flight: 1.5,
        lead: 0.35,
        bank: 1.2,
        surge: 0.03,
        speedBlur: 1,
      ),
    ),
    props: const LookProps(front: _falloff),
    end: (c) => macroEndCard(c, brand),
  );
  final ground = ctx.ground;
  return ground == null ? look : look.onGround(ground, brand);
}

/// The light fall-off: what the lens holds in focus is lit, and the rest
/// sinks into the dark the further it lies, in the same ellipse as the
/// blur, so the two read as one lens.
void _falloff(Canvas canvas, Size stage, LookFrame f) {
  final lens = f.look.camera.lens, at = f.lensAt;
  if (lens == null || at == null || f.strength <= 0) return;
  final reach = lens.reach * math.min(stage.width, stage.height) * 1.25;
  final night = Color.lerp(
    f.look.tokens.ground.bottom,
    const Color(0xFF000000),
    0.4,
  )!;
  canvas.drawRect(
    Offset.zero & stage,
    Paint()
      ..shader = ui.Gradient.radial(
        at,
        reach,
        [
          night.withValues(alpha: 0),
          night.withValues(alpha: 0.18 * f.strength),
          night.withValues(alpha: 0.82 * f.strength),
        ],
        const [0, 0.4, 1],
        TileMode.clamp,
        lensEllipse(lens, at),
      ),
  );
}

/// Macro Dark's last card: the logo coming into focus out of a deep blur
/// among soft discs of light drifting in the dark, the line and the address
/// under it.
Scene macroEndCard(LookEndCard c, Brand brand) => artEndCard(
  c,
  blur: 16,
  zoomFrom: 1.06,
  zoomTo: 1,
  art: [
    FrameArt((canvas, stage, t) {
      final s = secondsOf(t);
      final k = smooth(s / 1.2);
      final short = math.min(stage.width, stage.height);
      for (var i = 0; i < 11; i++) {
        final r = short * (0.05 + 0.12 * scatter(i * 7 + 2));
        final at = Offset(
          stage.width * scatter(i * 3 + 1) + math.sin(s * 0.3 + i) * 10,
          stage.height * scatter(i * 5 + 4) + math.cos(s * 0.25 + i * 1.3) * 8,
        );
        final tint = i % 3 == 0 ? brand.accent : brand.palette.dark.ink;
        final a = (0.06 + 0.1 * scatter(i * 11 + 5)) * k;
        // A disc of light, brighter at its rim, as a lens draws one.
        canvas.drawCircle(
          at,
          r,
          Paint()
            ..shader = RadialGradient(
              colors: [
                tint.withValues(alpha: a * 0.5),
                tint.withValues(alpha: a * 0.8),
                tint.withValues(alpha: a * 1.6),
                tint.withValues(alpha: 0),
              ],
              stops: const [0, 0.7, 0.93, 1],
            ).createShader(Rect.fromCircle(center: at, radius: r)),
        );
      }
    }),
  ],
);
