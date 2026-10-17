/// UI Tunnel, worn by a narrated reel.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../backdrop.dart';
import '../packs/brand.dart';
import '../palette.dart';
import '../scene.dart';
import '../time.dart';
import 'art.dart';
import 'endcard.dart';
import 'look.dart';

/// UI Tunnel: one continuous camera, in the app's neutrals taken to night. The screens wait one behind another
/// down a corridor of light, dim and soft in the distance, and the camera
/// flies down it to the next at each change of screen, banking a little,
/// gates of light streaming past and lines racing out of the far end. From
/// language-app launch films.
Look tunnelLook(Brand brand, LookContext ctx) {
  const black = Color(0xFF000000), white = Color(0xFFFFFFFF);
  final tall = ctx.tall;
  final p = brand.palette.dark;
  final deep = ReelPalette.mix(p.baseDeep, p.surface, 0.45);
  final look = Look(
    info: lookInfo('tunnel')!,
    tokens: LookTokens(
      ground: Backdrop(
        top: ReelPalette.mix(p.base, p.tint, 0.4),
        bottom: p.baseDeep,
        vignette: 0.55,
        light: false,
        glows: [
          Glow(
            brand.accent.withValues(alpha: 0.2),
            center: Alignment(tall ? 0.0 : 0.38, tall ? -0.3 : -0.05),
            radius: 0.55,
            drift: const Offset(0.03, 0.03),
            period: 16,
          ),
          Glow(
            p.companions[0].withValues(alpha: 0.45),
            center: Alignment(tall ? 0.0 : 0.38, tall ? -0.3 : -0.05),
            radius: 0.95,
            period: 22,
          ),
        ],
      ),
      ink: p.ink,
      accent: brand.accent,
      secondary: mixed(brand.accent, white, 0.35),
      plate: deep.withValues(alpha: 0.88),
      typeBox: deep,
      typeInk: p.ink,
      marker: brand.accent.withValues(alpha: 0.34),
    ),
    type: const LookType(
      weight: 800,
      tracking: -0.03,
      height: 1.06,
      size: LookSizes(wide: 1.04),
    ),
    device: LookDevice(
      body: mixed(deep, black, 0.25),
      shadow: 0.5,
      glow: brand.accent.withValues(alpha: 0.7),
      tilt: 2,
      turn: -7,
      sway: 1.6,
      period: 12,
    ),
    camera: const LookCamera(
      driftFrom: 0.98,
      driftTo: 1.03,
      focusZoom: 1.5,
      liftZoom: 1.2,
      liftHeight: 100,
      dim: 0.4,
      aperture: 0.5,
      depth: 40,
      path: LookPath(
        across: 430,
        down: 70,
        depth: 760,
        wind: true,
        ahead: 2,
        flight: 1.25,
        lead: 0.3,
        bank: 2.6,
        surge: 0.07,
        speedBlur: 3,
      ),
    ),
    props: LookProps(
      behind: (canvas, stage, f) => _corridor(canvas, stage, f, brand),
    ),
    end: tunnelEndCard,
  );
  final ground = ctx.ground;
  return ground == null ? look : look.onGround(ground, brand);
}

/// The corridor: gates of light along it, four rails to the far end, and
/// lines racing out of the far end as the camera flies.
void _corridor(Canvas canvas, Size stage, LookFrame f, Brand brand) {
  // The gates' light: a companion of the accent, bright.
  final light = ReelPalette.atTone(brand.palette.dark.companions[1], 72);
  final k = f.strength;
  if (k <= 0) return;
  final path = f.look.camera.path;
  // Where the far end of the corridor is in the frame.
  final (far, _) = f.project(0, 0, toward: -9000, stage: stage);

  // The rails.
  const w = 1500.0, h = 1750.0;
  for (final (x, y) in const [
    (-w / 2, -h / 2),
    (w / 2, -h / 2),
    (-w / 2, h / 2),
    (w / 2, h / 2),
  ]) {
    final (a, _) = f.project(x, y, toward: 260, stage: stage);
    final (b, _) = f.project(x, y, toward: -9000, stage: stage);
    canvas.drawLine(
      a,
      b,
      Paint()
        ..strokeWidth = 1
        ..shader = LinearGradient(
          colors: [
            light.withValues(alpha: 0.0),
            light.withValues(alpha: 0.24 * k),
          ],
        ).createShader(Rect.fromPoints(a, b)),
    );
  }

  // The gates, streaming toward the camera as it flies (and a little as it
  // rests).
  const gap = 520.0, count = 12;
  final shift = (f.travel * path.depth + f.t * 26) % gap;
  final size = const Size(w, h);
  for (var g = count; g >= 0; g--) {
    final z = 240 + shift - g * gap;
    final far = (-z / (count * gap)).clamp(0.0, 1.0);
    final near = z > 60 ? ((380 - z) / 320).clamp(0.0, 1.0) : 1.0;
    final alpha = math.pow(1 - far, 1.7).toDouble() * near * k;
    if (alpha <= 0.01) continue;
    final milestone = (g + (f.travel * path.depth / gap).floor()) % 4 == 0;
    final m = f.plane(size, toward: z, stage: stage);
    canvas.save();
    canvas.transform(m.storage);
    final gate = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(70),
    );
    final color = milestone ? brand.accent : light;
    // The glow only on the gates near enough to show it.
    if (alpha > 0.25) {
      canvas.drawRRect(
        gate,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 16
          ..color = color.withValues(alpha: 0.28 * alpha)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
      );
    }
    canvas.drawRRect(
      gate,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = milestone ? 5 : 3
        ..color = color.withValues(alpha: (milestone ? 0.9 : 0.55) * alpha),
    );
    canvas.restore();
  }

  // Lines racing out of the far end while the camera flies.
  final speed = f.speed.abs();
  if (speed > 0.02) {
    final reach = stage.longestSide * 0.9;
    final lit = (speed * 1.1).clamp(0.0, 1.0);
    for (var i = 0; i < 46; i++) {
      final a = scatter(i * 7 + 1) * math.pi * 2;
      final r0 = reach * (0.06 + 0.5 * scatter(i * 11 + 3));
      final r1 = r0 + reach * (0.12 + 0.3 * scatter(i * 5 + 2)) * lit;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        far + dir * r0,
        far + dir * r1,
        Paint()
          ..strokeWidth = 0.8 + scatter(i) * 1.1
          ..strokeCap = StrokeCap.round
          ..shader = LinearGradient(
            colors: [
              const Color(0x00FFFFFF),
              (i % 5 == 0 ? brand.accent : brand.palette.dark.glow).withValues(
                alpha: 0.5 * lit * k,
              ),
            ],
          ).createShader(Rect.fromPoints(far + dir * r0, far + dir * r1)),
      );
    }
  }
}

/// The corridor's last stretch: the camera has come out into the open, the
/// logo hanging in the dark, gates of light still streaming past behind it
/// but slowing, then still; the line and the address under it.
Scene tunnelEndCard(LookEndCard c) => artEndCard(
  c,
  zoomFrom: 1.1,
  zoomTo: 1,
  art: [
    FrameArt((canvas, stage, t) {
      final s = secondsOf(t);
      // Fast as it comes out, then slower to nothing: a speed that falls
      // away, and how far that has carried it.
      final run = math.max(0.0, 1.5 - s * 1.2);
      final carried = s < 1.25 ? 1.5 * s - 0.6 * s * s : 0.9375;
      final f = LookFrame(
        look: c.look,
        t: s,
        strength: smooth(s / 0.5),
        phone: Rect.fromCenter(
          center: stage.center(Offset.zero),
          width: stage.width * 0.4,
          height: stage.height * 0.8,
        ),
        travel: 3 + carried,
        speed: run,
      );
      _corridor(canvas, stage, f, c.brand);
    }),
  ],
);
