/// Full-bleed UI, worn by a narrated reel.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../backdrop.dart';
import '../packs/brand.dart';
import '../time.dart';
import 'look.dart';

/// Full-bleed UI: the app's screen fills the frame with no phone round it,
/// cutting hard to the next as the story moves on, the camera kicking in as
/// each one lands and following the part being talked about; one big phrase
/// over the foot of the frame on a dark scrim, the key words in the accent.
/// From Arc Search's iPhone films.
///
/// The screen is scaled until it covers the frame. A tall frame shows most
/// of it; a wide one shows a band, which follows the part named. Every cut
/// is a time in the reel's beats (`LookBeats.cuts`), so a beat-synced cut
/// has one list to move.
Look bleedLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF), black = Color(0xFF000000);
  Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  final deep = mix(brand.ink, black, 0.55);
  return Look(
    info: lookInfo('bleed')!,
    tokens: LookTokens(
      // Never seen behind the screen; it is what the look fades to and from.
      ground: Backdrop(top: deep, bottom: deep, vignette: 0, light: false),
      ink: mix(brand.paper, white, 0.85),
      accent: brand.accent,
      secondary: mix(brand.accent, white, 0.4),
      plate: deep.withValues(alpha: 0),
      typeBox: deep,
      typeInk: mix(brand.paper, white, 0.7),
      onAccent: brand.ink,
    ),
    type: LookType(
      weight: 900,
      tracking: -0.04,
      height: 0.98,
      size: const LookSizes(
        wide: 1.5,
        vertical: 1.7,
        square: 1.9,
        portrait: 1.8,
      ),
      label: false,
      glow: black.withValues(alpha: 0.55),
    ),
    device: LookDevice(
      bare: true,
      fill: true,
      // A tall frame rests on the top of the screen, its status bar and
      // header; a wide one on the body under it.
      fillAlign: ctx.tall ? -1 : -0.35,
      radius: 0,
      shadow: 0,
    ),
    camera: const LookCamera(
      driftFrom: 1,
      driftTo: 1.05,
      focusZoom: 1.12,
      liftZoom: 1.08,
      liftHeight: 50,
      dim: 0.2,
      pull: 1,
      rest: Offset(0, -0.16),
      kick: 0.045,
    ),
    props: LookProps(front: _scrim),
  );
}

/// The dark foot the phrase sits on, reaching above it by half its height
/// and easing from one phrase's place to the next, and a flash as each
/// screen cuts in.
void _scrim(Canvas canvas, Size stage, LookFrame f) {
  final beats = f.beats, boxes = f.lineBoxes;
  Rect box(int i) => i >= 0 && i < boxes.length && !boxes[i].isEmpty
      ? boxes[i]
      : Rect.fromLTWH(0, stage.height * 0.72, stage.width, stage.height * 0.2);
  final i = beats.lineIndexAt(f.t);
  final since = i < 0 ? 1.0 : (f.t - beats.lines[i].s) / 0.35;
  final k = Ease.out.transform(since.clamp(0.0, 1.0));
  final now = box(i);
  final then = i <= 0 ? now : box(i - 1);
  final top = _lerp(then.top, now.top, k);
  final height = _lerp(then.height, now.height, k);
  // From above the phrase's first line, down to the frame's foot.
  final reach = math.min(height * 0.5, stage.height * 0.1);
  final start = math.max(0.0, top - math.max(stage.height * 0.05, reach));
  final rect = Rect.fromLTRB(0, start, stage.width, stage.height);
  const night = Color(0xFF050506);
  final a = f.strength;
  final text = ((top - start) / rect.height).clamp(0.05, 0.9);
  canvas.drawRect(
    rect,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          night.withValues(alpha: 0),
          night.withValues(alpha: 0.7 * a),
          night.withValues(alpha: 0.9 * a),
        ],
        stops: [0, text, 1],
      ).createShader(rect),
  );
  // A frame of light as a screen cuts in.
  final flash = beats.sinceCut(f.t);
  if (flash < 0.14) {
    canvas.drawRect(
      Offset.zero & stage,
      Paint()
        ..color = const Color(
          0xFFFFFFFF,
        ).withValues(alpha: 0.22 * math.pow(1 - flash / 0.14, 2) * a),
    );
  }
}

double _lerp(double a, double b, double t) => a + (b - a) * t;
