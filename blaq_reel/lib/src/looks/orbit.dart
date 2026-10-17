/// Orbit Rings, worn by a narrated reel.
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

/// Orbit Rings: a dark phone in a pool of the brand's light, a hand of
/// cards fanned beside it and rings turning round it, coins stamped with the
/// app's mark riding them, in front of the phone and behind it. A part lifted
/// off the screen fans out beside the phone as one more card. A money-app
/// hero shot, drawn flat and fast; the look that is 3D is `hero`.
Look orbitLook(Brand brand, LookContext ctx) {
  const black = Color(0xFF000000), white = Color(0xFFFFFFFF);
  final tall = ctx.tall;
  final mark = _markOf(ctx.app);
  final look = Look(
    info: lookInfo('orbit')!,
    tokens: LookTokens(
      ground: Backdrop(
        top: mixed(brand.ink, black, 0.35),
        bottom: mixed(brand.ink, black, 0.82),
        vignette: 0.5,
        light: false,
        glows: [
          Glow(
            brand.accent.withValues(alpha: 0.26),
            center: Alignment(tall ? 0 : 0.36, tall ? -0.28 : 0.1),
            radius: 0.6,
            drift: const Offset(0.03, 0.03),
            period: 16,
          ),
          Glow(
            lighter(brand.accent, 0.4).withValues(alpha: 0.07),
            center: const Alignment(-0.8, -0.8),
            radius: 0.7,
            period: 23,
          ),
        ],
      ),
      ink: mixed(brand.paper, white, 0.4),
      accent: brand.accent,
      secondary: lighter(brand.accent, 0.35),
      plate: mixed(brand.ink, black, 0.45).withValues(alpha: 0.9),
      typeBox: mixed(brand.ink, black, 0.4),
      typeInk: mixed(brand.paper, white, 0.6),
      marker: brand.accent.withValues(alpha: 0.34),
    ),
    type: const LookType(weight: 800, tracking: -0.03, height: 1.06),
    device: LookDevice(
      body: mixed(brand.ink, black, 0.55),
      shadow: 1,
      tilt: 4,
      turn: -10,
      sway: 2,
      period: 12,
    ),
    camera: LookCamera(
      driftFrom: 0.985,
      driftTo: 1.04,
      focusZoom: 1.5,
      liftZoom: 1,
      liftHeight: 110,
      dim: 0.4,
      aperture: 1,
      depth: 40,
      lift: LiftStyle.fan,
      liftEdge: lighter(brand.accent, 0.3).withValues(alpha: 0.6),
    ),
    props: LookProps(
      behind: (canvas, stage, f) =>
          _behind(canvas, stage, f, brand, mark, tall),
      front: (canvas, stage, f) => _front(canvas, stage, f, brand, mark, tall),
    ),
    end: (card) => orbitEndCard(card, mark),
  );
  final ground = ctx.ground;
  return ground == null ? look : look.onGround(ground, brand);
}

/// The letter the app's mark is stamped with: the first of its name.
String _markOf(String? app) {
  final m = RegExp(r'[A-Za-z0-9]').firstMatch(app ?? '');
  return m == null ? '' : m.group(0)!.toUpperCase();
}

/// The rings: the middle of the phone, then size across, size down, and lean
/// in degrees.
const _rings = [(0.58, 0.17, -24.0), (0.7, 0.21, 20.0), (0.86, 0.26, -58.0)];

void _behind(
  Canvas canvas,
  Size stage,
  LookFrame f,
  Brand brand,
  String mark,
  bool tall,
) {
  final k = f.strength;
  if (k <= 0) return;
  final phone = f.phone, c = phone.center, h = phone.height;
  _pool(canvas, f, brand);
  // The hand of cards, behind the phone: to the right in a wide frame, to
  // both sides in a tall one.
  final hand = tall
      ? const [
          (0.47, -0.16, 0.2, 0.44, 0.42),
          (0.5, 0.16, 0.14, 0.4, 0.34),
          (-0.47, -0.02, -0.2, 0.44, 0.42),
          (-0.5, 0.26, -0.14, 0.4, 0.34),
        ]
      : const [
          (0.46, -0.2, 0.15, 0.44, 0.42),
          (0.56, 0.04, 0.17, 0.4, 0.36),
          (0.5, 0.3, 0.12, 0.36, 0.3),
        ];
  for (final (i, s) in hand.indexed) {
    final bob = math.sin(f.t * 0.7 + i * 1.9) * h * 0.008;
    _card(
      canvas,
      c + Offset(s.$1 * h, s.$2 * h + bob),
      h * s.$4,
      s.$3,
      i,
      brand,
      mark,
      k * 0.92,
    );
  }
  _orbits(canvas, stage, f, brand, mark, front: false, tall: tall);
}

void _front(
  Canvas canvas,
  Size stage,
  LookFrame f,
  Brand brand,
  String mark,
  bool tall,
) {
  if (f.strength <= 0) return;
  _orbits(canvas, stage, f, brand, mark, front: true, tall: tall);
  _sparks(canvas, f, brand);
}

/// A pool of the brand's light on the floor under the phone.
void _pool(Canvas canvas, LookFrame f, Brand brand) {
  final phone = f.phone, h = phone.height;
  canvas.save();
  canvas.translate(phone.center.dx, phone.bottom - h * 0.03);
  canvas.scale(1, 0.16);
  bloom(
    canvas,
    Offset.zero,
    h * 0.62,
    brand.accent.withValues(alpha: 0.5),
    alpha: f.strength,
  );
  canvas.restore();
}

/// A few sparks about the phone, coming and going.
void _sparks(Canvas canvas, LookFrame f, Brand brand) {
  final h = f.phone.height, c = f.phone.center;
  for (var i = 0; i < 14; i++) {
    final life = (f.t * 0.35 + scatter(i * 3)) % 1;
    final a = scatter(i * 5 + 1) * math.pi * 2;
    final r = h * (0.4 + 0.55 * scatter(i * 7 + 2));
    final at = c + Offset(math.cos(a) * r * 1.1, math.sin(a) * r * 0.8);
    final glint = math.sin(life * math.pi);
    final s = h * 0.012 * (0.5 + scatter(i));
    final star = Path()
      ..moveTo(at.dx, at.dy - s * 2.4)
      ..lineTo(at.dx + s * 0.4, at.dy - s * 0.4)
      ..lineTo(at.dx + s * 2.4, at.dy)
      ..lineTo(at.dx + s * 0.4, at.dy + s * 0.4)
      ..lineTo(at.dx, at.dy + s * 2.4)
      ..lineTo(at.dx - s * 0.4, at.dy + s * 0.4)
      ..lineTo(at.dx - s * 2.4, at.dy)
      ..lineTo(at.dx - s * 0.4, at.dy - s * 0.4)
      ..close();
    canvas.drawPath(
      star,
      Paint()
        ..color = lighter(
          brand.accent,
          0.7,
        ).withValues(alpha: 0.85 * glint * f.strength),
    );
  }
}

/// Orbit Rings' last card: the logo at the middle of its rings, coins
/// riding them, sparks about it, a pool of light under it.
Scene orbitEndCard(LookEndCard c, String mark) {
  final stage = c.format.logical;
  final tall = c.format.isTall;
  return artEndCard(
    c,
    art: [
      FrameArt((canvas, size, t) {
        final s = secondsOf(t);
        final f = LookFrame(
          look: c.look,
          t: s,
          strength: smooth(s / 0.8),
          phone: Rect.fromCenter(
            center: Offset(
              stage.width * (0.5 + c.logoOffset.dx),
              stage.height * (0.5 + c.logoOffset.dy - 0.05 - c.lift),
            ),
            width: stage.height * 0.3,
            height: stage.height * (tall ? 0.36 : 0.66),
          ),
        );
        _pool(canvas, f, c.brand);
        _orbits(canvas, size, f, c.brand, mark, front: false, tall: true);
        _orbits(canvas, size, f, c.brand, mark, front: true, tall: true);
        _sparks(canvas, f, c.brand);
      }),
    ],
  );
}

/// The rings with what rides them: the half behind the phone ([front] false)
/// or the half in front of it. Each ring is a circle tilted away at the
/// top, so its near side runs low across the phone and its far side high
/// behind it.
void _orbits(
  Canvas canvas,
  Size stage,
  LookFrame f,
  Brand brand,
  String mark, {
  required bool front,
  required bool tall,
}) {
  final k = f.strength;
  final c = f.phone.center, h = f.phone.height;
  // In a wide frame the rings fade out toward the line of type on the left.
  final all = Offset.zero & stage;
  if (!tall) canvas.saveLayer(all, Paint());
  for (final (i, r) in _rings.indexed) {
    final rx = h * r.$1, ry = h * r.$2, lean = r.$3 * math.pi / 180;
    // The near half runs from 0 to pi (below the ring's middle).
    final from = front ? 0.0 : math.pi, to = front ? math.pi : math.pi * 2;
    final base = lighter(brand.accent, 0.2 + 0.1 * i);
    neon(
      canvas,
      ellipseArc(c, rx, ry, lean, from, to),
      base,
      width: front ? 1.4 : 0.9,
      halo: front ? 6 : 4,
      glow: front ? 0.55 : 0.3,
      alpha: (front ? 0.95 : 0.4) * k,
    );
    // What rides the ring: a coin on the first two, a bead on each.
    final speed = (i.isEven ? 0.34 : -0.27) * (1 - 0.1 * i);
    for (var n = 0; n < 2; n++) {
      final a = (f.t * speed + i * 1.7 + n * math.pi) % (math.pi * 2);
      final near = math.sin(a) > 0;
      if (near != front) continue;
      final p = onEllipse(c, rx, ry, lean, a);
      if (n == 0 && i < 2) {
        _coin(
          canvas,
          p,
          h * (i == 0 ? 0.052 : 0.04),
          f.t * 2.1 + i,
          brand,
          mark,
          k,
        );
      } else {
        bloom(canvas, p, h * 0.034, base.withValues(alpha: 0.9), alpha: k);
        canvas.drawCircle(
          p,
          h * 0.008,
          Paint()..color = lighter(base, 0.8).withValues(alpha: k),
        );
      }
    }
  }
  if (!tall) {
    final fade = f.phone.left - h * 0.3;
    canvas.drawRect(
      all,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = LinearGradient(
          colors: const [Color(0x00000000), Color(0xFF000000)],
        ).createShader(Rect.fromLTRB(fade, 0, f.phone.left + h * 0.05, 0)),
    );
    canvas.restore();
  }
}

/// A coin with the app's mark on it, flat-shaded: a rim and a face with a
/// light from the top left, a darker edge showing as it turns, a bright
/// glint, and a soft glow round it. [spin] turns it about its upright axis.
void _coin(
  Canvas canvas,
  Offset at,
  double r,
  double spin,
  Brand brand,
  String mark,
  double k,
) {
  // The coin in the accent, a little warmer and brighter than it.
  final base = ReelPalette.mix(brand.accent, brand.palette.light.glow, 0.25);
  bloom(canvas, at, r * 2.6, base.withValues(alpha: 0.5), alpha: k);
  final face = math.cos(spin);
  final sx = math.max(0.16, face.abs());
  canvas.save();
  canvas.translate(at.dx, at.dy);
  canvas.scale(sx, 1);
  // The edge, a little below the face.
  canvas.drawCircle(
    Offset(0, r * 0.14),
    r,
    Paint()..color = darker(base, 0.5).withValues(alpha: k),
  );
  canvas.drawCircle(
    Offset.zero,
    r,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          lighter(base, 0.6).withValues(alpha: k),
          base.withValues(alpha: k),
          darker(base, 0.32).withValues(alpha: k),
        ],
        stops: const [0, 0.5, 1],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: r)),
  );
  final inner = r * 0.77;
  canvas.drawCircle(
    Offset.zero,
    inner,
    Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.35, -0.4),
        radius: 1.15,
        colors: [
          lighter(base, 0.38).withValues(alpha: k),
          base.withValues(alpha: k),
          darker(base, 0.2).withValues(alpha: k),
        ],
        stops: const [0, 0.55, 1],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: inner)),
  );
  canvas.drawCircle(
    Offset.zero,
    inner,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.05
      ..color = darker(base, 0.35).withValues(alpha: 0.7 * k),
  );
  if (face > 0 && mark.isNotEmpty) {
    write(
      canvas,
      mark,
      Offset(0, r * 0.03),
      r * 1.02,
      darker(base, 0.55).withValues(alpha: k),
      family: brand.display,
      weight: FontWeight.w900,
    );
  } else {
    // The back: a ring and a dot.
    canvas.drawCircle(
      Offset.zero,
      inner * 0.45,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.07
        ..color = darker(base, 0.4).withValues(alpha: 0.7 * k),
    );
  }
  canvas.drawArc(
    Rect.fromCircle(center: Offset.zero, radius: r * 0.9),
    math.pi * 1.08,
    math.pi * 0.42,
    false,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = r * 0.07
      ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.6 * k),
  );
  canvas.restore();
}

/// A card [width] wide, its middle at [at], turned by [turn] radians, one of
/// three kinds by [seed]: the brand's accent, dark glass, or paper.
void _card(
  Canvas canvas,
  Offset at,
  double width,
  double turn,
  int seed,
  Brand brand,
  String mark,
  double k,
) {
  final w = width, h = width / 1.586;
  final kind = seed % 3;
  final top = switch (kind) {
    0 => lighter(brand.accent, 0.12),
    1 => mixed(brand.ink, const Color(0xFFFFFFFF), 0.16),
    _ => mixed(brand.paper, const Color(0xFFFFFFFF), 0.5),
  };
  final bottom = switch (kind) {
    0 => darker(brand.accent, 0.3),
    1 => mixed(brand.ink, const Color(0xFF000000), 0.35),
    _ => mixed(brand.paper, const Color(0xFF000000), 0.1),
  };
  final ink = kind == 0
      ? darker(brand.accent, 0.72)
      : (kind == 1 ? lighter(brand.accent, 0.5) : brand.ink);
  canvas.save();
  canvas.translate(at.dx, at.dy);
  canvas.rotate(turn);
  final shell = RRect.fromRectAndRadius(
    Rect.fromCenter(center: Offset.zero, width: w, height: h),
    Radius.circular(h * 0.09),
  );
  // Its shadow, and a rim of the brand's light.
  canvas.drawRRect(
    shell.shift(Offset(0, h * 0.07)),
    Paint()
      ..color = const Color(0xFF000000).withValues(alpha: 0.5 * k)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.1),
  );
  canvas.drawRRect(
    shell.inflate(1),
    Paint()
      ..color = brand.accent.withValues(alpha: 0.22 * k)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.05),
  );
  canvas.drawRRect(
    shell,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          top.withValues(alpha: k),
          bottom.withValues(alpha: k),
        ],
      ).createShader(shell.outerRect),
  );
  // A sheen across it, and a bright edge along the top.
  canvas.save();
  canvas.clipRRect(shell);
  final sheen = Path()
    ..moveTo(-w * 0.1, -h)
    ..lineTo(w * 0.18, -h)
    ..lineTo(-w * 0.3, h)
    ..lineTo(-w * 0.58, h)
    ..close();
  canvas.drawPath(
    sheen,
    Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.1 * k),
  );
  canvas.restore();
  canvas.drawRRect(
    shell,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          const Color(0xFFFFFFFF).withValues(alpha: 0.55 * k),
          const Color(0xFFFFFFFF).withValues(alpha: 0.05 * k),
        ],
      ).createShader(shell.outerRect),
  );
  // The chip, the mark, and a few lines where the number would be.
  final pad = h * 0.14;
  final chip = Rect.fromLTWH(
    -w / 2 + pad,
    -h / 2 + pad * 1.2,
    w * 0.13,
    h * 0.17,
  );
  canvas.drawRRect(
    RRect.fromRectAndRadius(chip, Radius.circular(h * 0.03)),
    Paint()
      ..color = ReelPalette.atTone(
        brand.accent,
        84,
      ).withValues(alpha: 0.95 * k),
  );
  canvas.drawLine(
    chip.centerLeft,
    chip.centerRight,
    Paint()
      ..strokeWidth = 0.7
      ..color = ReelPalette.atTone(brand.accent, 48).withValues(alpha: 0.8 * k),
  );
  if (mark.isNotEmpty) {
    write(
      canvas,
      mark,
      Offset(w / 2 - pad * 1.5, -h / 2 + pad * 1.5),
      h * 0.26,
      ink.withValues(alpha: k),
      family: brand.display,
      weight: FontWeight.w900,
    );
  }
  final dot = Paint()..color = ink.withValues(alpha: 0.75 * k);
  for (var g = 0; g < 4; g++) {
    for (var d = 0; d < 4; d++) {
      canvas.drawCircle(
        Offset(-w / 2 + pad + g * w * 0.2 + d * w * 0.035, h * 0.1),
        h * 0.016,
        dot,
      );
    }
  }
  canvas.drawLine(
    Offset(-w / 2 + pad, h / 2 - pad * 1.2),
    Offset(-w / 2 + pad + w * 0.3, h / 2 - pad * 1.2),
    Paint()
      ..strokeWidth = h * 0.03
      ..strokeCap = StrokeCap.round
      ..color = ink.withValues(alpha: 0.5 * k),
  );
  canvas.restore();
}
