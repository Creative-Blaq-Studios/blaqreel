/// Violet Glow, worn by a narrated reel.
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
import '../scene.dart';
import '../time.dart';
import '../words.dart';
import 'look.dart';

/// Violet Glow: a deep violet ground with a low glow rising from its foot,
/// each line typed behind a caret in glowing type, small stars twinkling
/// round a dark phone that glows at its edges, screens passing through a
/// four-pointed star, and a switch to white for the end card. From the
/// launch films of finance and team apps.
Look violetLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF);
  const violet = Color(0xFF8B5CF6), lilac = Color(0xFFC4B5FD);
  const deep = Color(0xFF150C2A), night = Color(0xFF07040F);
  const ink = Color(0xFFF5F1FF), plum = Color(0xFF1C1035);
  return Look(
    info: lookInfo('violet')!,
    tokens: LookTokens(
      ground: Backdrop(
        top: const Color(0xFF1B1036),
        bottom: night,
        vignette: 0.4,
        light: false,
        glows: [
          Glow(
            violet.withValues(alpha: 0.5),
            center: const Alignment(0, 1.1),
            radius: 0.62,
            drift: const Offset(0.05, 0.02),
            period: 12,
          ),
          Glow(
            const Color(0xFF5B3BB5).withValues(alpha: 0.24),
            center: const Alignment(0.7, -0.75),
            radius: 0.45,
            period: 17,
          ),
        ],
      ),
      ink: ink,
      accent: lilac,
      secondary: violet,
      plate: deep.withValues(alpha: 0.9),
      typeBox: const Color(0xFF2A1A52),
      typeInk: white,
      marker: violet.withValues(alpha: 0.55),
      onAccent: plum,
    ),
    // The end card on white: the same violet, deepened to read on it.
    endTokens: LookTokens(
      ground: Backdrop(
        top: white,
        bottom: const Color(0xFFF1ECFF),
        vignette: 0,
        light: true,
        glows: [
          Glow(
            lilac.withValues(alpha: 0.45),
            center: const Alignment(0, 1.05),
            radius: 0.6,
            period: 13,
          ),
        ],
      ),
      ink: plum,
      accent: const Color(0xFF7C3AED),
      secondary: lilac,
      plate: white,
      typeBox: plum,
      typeInk: white,
      marker: lilac.withValues(alpha: 0.7),
      onAccent: white,
    ),
    type: LookType(
      weight: 800,
      tracking: -0.03,
      height: 1.08,
      glow: violet.withValues(alpha: 0.5),
    ),
    device: const LookDevice(
      body: Color(0xFF140B28),
      shadow: 0.4,
      glow: violet,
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

/// A soft pool of violet light under the phone, and small four-pointed
/// stars twinkling around it, each on its own clock.
void violetStars(Canvas canvas, Size stage, LookFrame frame) {
  final p = frame.phone;
  final s = frame.strength;
  const violet = Color(0xFF8B5CF6), lilac = Color(0xFFC4B5FD);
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

/// Violet Glow's last card, on white: a violet star blooms and turns
/// behind the logo, the logo rising into place before it, the line typed
/// under it, the address in the violet under that.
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

/// A violet star behind the end card's logo: it blooms from nothing,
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
