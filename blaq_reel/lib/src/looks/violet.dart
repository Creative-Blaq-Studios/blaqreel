/// Night Glow (id `violet`), worn by a narrated reel.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../backdrop.dart';
import '../camera.dart';
import '../layer.dart';
import '../motion.dart';
import '../moves/cta.dart';
import '../moves/morph.dart';
import '../packs/brand.dart';
import '../palette.dart';
import '../scene.dart';
import '../time.dart';
import '../words.dart';
import 'look.dart';

/// Night Glow (id `violet`): the app's own palette taken deep, a night of
/// its neutrals warmed by the accent's tint, with a low glow of the accent
/// rising from its foot, each line typed behind a caret in glowing type,
/// small stars twinkling round a dark phone that glows at its edges,
/// screens passing through a four-pointed star, and a switch to white for
/// the end card. From the launch films of finance and team apps.
Look violetLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF);
  final p = brand.palette.dark, l = brand.palette.light;
  // The accent deepened until it reads on white: the end card's marks.
  final deepAccent = ReelPalette.atTone(brand.accent, 42);
  return Look(
    info: lookInfo('violet')!,
    tokens: LookTokens(
      ground: Backdrop(
        top: ReelPalette.mix(p.base, p.tint, 0.55),
        bottom: p.baseDeep,
        vignette: 0.4,
        light: false,
        glows: [
          Glow(
            p.glow.withValues(alpha: 0.34),
            center: const Alignment(0, 1.1),
            radius: 0.62,
            drift: const Offset(0.05, 0.02),
            period: 12,
          ),
          Glow(
            p.companions[0].withValues(alpha: 0.4),
            center: const Alignment(0.7, -0.75),
            radius: 0.45,
            period: 17,
          ),
        ],
      ),
      ink: p.ink,
      accent: brand.accent,
      secondary: p.glow,
      plate: ReelPalette.mix(p.surface, p.tint, 0.3).withValues(alpha: 0.9),
      typeBox: ReelPalette.mix(p.surface, p.tint, 0.5),
      typeInk: white,
      marker: p.glow.withValues(alpha: 0.45),
      onAccent: p.onAccent,
    ),
    // The end card on white: the same accent, deepened to read on it.
    endTokens: LookTokens(
      ground: Backdrop(
        top: white,
        bottom: l.base,
        vignette: 0,
        light: true,
        glows: [
          Glow(
            l.glow.withValues(alpha: 0.45),
            center: const Alignment(0, 1.05),
            radius: 0.6,
            period: 13,
          ),
        ],
      ),
      ink: brand.ink,
      accent: deepAccent,
      secondary: l.glow,
      plate: white,
      typeBox: brand.ink,
      typeInk: white,
      marker: l.glow.withValues(alpha: 0.7),
      onAccent: white,
    ),
    type: LookType(
      weight: 800,
      tracking: -0.03,
      height: 1.08,
      glow: p.glow.withValues(alpha: 0.4),
    ),
    device: LookDevice(
      body: ReelPalette.mix(p.baseDeep, p.surface, 0.6),
      shadow: 0.4,
      glow: p.glow,
      tilt: 3,
      turn: -9,
      sway: 1.5,
      period: 12,
      morph: MorphForm.star,
    ),
    camera: const LookCamera(
      driftFrom: 0.98,
      driftTo: 1.04,
      focusZoom: 1.5,
      dim: 0.45,
      aperture: 0.8,
      depth: 34,
    ),
    props: const LookProps(behind: violetStars),
    end: violetEndCard,
  );
}

/// A soft pool of the look's glow under the phone, and small four-pointed
/// stars in its accent twinkling around it, each on its own clock.
void violetStars(Canvas canvas, Size stage, LookFrame frame) {
  final p = frame.phone;
  final s = frame.strength;
  final violet = frame.look.tokens.secondary;
  final lilac = frame.look.tokens.accent;
  // The pool, flat under the phone's foot.
  final pool = Rect.fromCenter(
    center: p.bottomCenter + Offset(0, p.height * 0.04),
    width: p.width * 2.2,
    height: p.height * 0.22,
  );
  canvas.drawOval(
    pool,
    Paint()
      ..shader = RadialGradient(
        colors: [
          violet.withValues(alpha: 0.32 * s),
          violet.withValues(alpha: 0),
        ],
      ).createShader(pool),
  );
  // Where the stars sit, in the phone's heights from its centre, and how
  // large each is at its brightest.
  const stars = [
    (Offset(-0.62, -0.38), 0.05),
    (Offset(0.58, -0.44), 0.035),
    (Offset(0.66, 0.18), 0.045),
    (Offset(-0.7, 0.26), 0.03),
    (Offset(-0.42, -0.62), 0.025),
    (Offset(0.4, 0.52), 0.028),
  ];
  for (final (i, (at, size)) in stars.indexed) {
    final phase = frame.t * 2 * math.pi / (2.6 + i * 0.7) + i * 1.3;
    final twinkle = math.pow(0.5 + 0.5 * math.sin(phase), 3).toDouble();
    final a = s * (0.25 + 0.75 * twinkle);
    if (a <= 0.01) continue;
    final c = p.center + Offset(at.dx * p.height, at.dy * p.height);
    final r = p.height * size * (0.7 + 0.3 * twinkle);
    final star = MorphPainter.starPath(c, r, turn: phase * 0.05);
    canvas
      ..drawCircle(
        c,
        r * 1.6,
        Paint()
          ..color = violet.withValues(alpha: 0.35 * a)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.9),
      )
      ..drawPath(star, Paint()..color = lilac.withValues(alpha: a));
  }
}

/// Night Glow's last card, on white: a star in the accent blooms and turns
/// behind the logo, the logo rising into place before it, the line typed
/// under it, the address in the accent under that.
Scene violetEndCard(LookEndCard c) {
  final l = c.length;
  final stage = c.format.logical;
  final tall = c.format.isTall;
  final t = c.look.tokens;
  final brand = c.brand;
  final logo = c.logo;
  final box = c.logoBox(-(tall ? 0.08 : 0.1) - c.lift);
  final logoAt = box.center - stage.center(Offset.zero);
  final starSize = box.shortestSide * 2.6;
  final line = c.line == null
      ? null
      : Words(
          c.line!,
          at: 900.ms,
          reveal: Reveal.typewriter,
          align: Alignment.topCenter,
          textAlign: TextAlign.center,
          maxWidth: 0.9,
          offset: c.under(box, gap: 0.035),
          accent: t.accent,
          style: c.look.type
              .line(brand, tall ? 30 : 28, t.ink)
              .copyWith(shadows: const []),
        );
  return Scene(
    name: 'end',
    length: l,
    camera: Camera.tracks(zoom: Track.from(0.985).to(l, 1.02, Ease.linear)),
    layers: [
      Layer.timed(
        (time) => CustomPaint(painter: _Bloom(t.accent, secondsOf(time))),
        size: Size.square(starSize),
        position: logoAt,
      ),
      if (logo != null)
        Layer.timed(
          logo,
          size: box.size,
          position: logoAt,
          motion: Motion(
            y: Track.from(18).hold(250.ms).to(950.ms, 0, Ease.out),
            opacity: Track.from(0).hold(250.ms).to(800.ms, 1, Ease.out),
          ),
        ),
    ],
    words: [
      ?line,
      if (c.url != null)
        Words(
          c.url!,
          at: 1.5.s,
          reveal: Reveal.fade,
          align: Alignment.topCenter,
          textAlign: TextAlign.center,
          offset: c.under(
            line == null ? box : wordsRect(line, c.format),
            gap: 0.025,
          ),
          style: brand.small(tall ? 15 : 16, t.accent, weight: 600),
        ),
    ],
  );
}

/// A star in the accent behind the end card's logo: it blooms from nothing,
/// turns an eighth and settles soft, its glow spreading.
class _Bloom extends CustomPainter {
  final Color color;
  final double t;

  const _Bloom(this.color, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final grow = Ease.out.transform((t / 1.1).clamp(0.0, 1.0));
    if (grow <= 0) return;
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 * grow;
    final settle = 1 - 0.55 * Ease.inOut.transform(((t - 1) / 1.2).clamp(0, 1));
    canvas
      ..drawCircle(
        c,
        r * 0.9,
        Paint()
          ..color = color.withValues(alpha: 0.16 * grow)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.4),
      )
      ..drawPath(
        MorphPainter.starPath(c, r, turn: (1 - grow) * -math.pi / 4),
        Paint()..color = color.withValues(alpha: 0.22 * settle),
      );
  }

  @override
  bool shouldRepaint(_Bloom old) => old.t != t || old.color != color;
}
