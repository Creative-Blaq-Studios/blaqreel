/// Neon Tech, worn by a narrated reel.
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

/// Neon Tech: the app's neutrals taken to night, the phone edged in light,
/// rings turning round it with glowing icons riding them, and dense little
/// dashboards behind it, lit from within and edged in neon. The neon is the
/// app's own: its accent's glow, and a companion of it. A part lifted off
/// the screen carries a lit edge of its own. From night-time tech promos.
Look neonLook(Brand brand, LookContext ctx) {
  const black = Color(0xFF000000);
  final p = brand.palette.dark;
  // The two lights: the glow, and a companion as bright as it.
  final aqua = p.glow;
  final blue = ReelPalette.atTone(p.companions[1], 74);
  final deep = ReelPalette.mix(p.baseDeep, p.surface, 0.35);
  final tall = ctx.tall;
  final look = Look(
    info: lookInfo('neon')!,
    tokens: LookTokens(
      ground: Backdrop(
        top: ReelPalette.mix(p.base, p.tint, 0.35),
        bottom: p.baseDeep,
        vignette: 0.5,
        light: false,
        glows: [
          Glow(
            aqua.withValues(alpha: 0.15),
            center: const Alignment(0.62, -0.25),
            radius: 0.62,
            drift: const Offset(0.06, 0.05),
            period: 15,
          ),
          Glow(
            blue.withValues(alpha: 0.12),
            center: const Alignment(-0.85, 0.75),
            radius: 0.8,
            drift: const Offset(0.05, 0.05),
            period: 19,
          ),
        ],
      ),
      ink: p.ink,
      accent: aqua,
      secondary: blue,
      plate: deep.withValues(alpha: 0.9),
      typeBox: deep,
      typeInk: p.ink,
      marker: aqua.withValues(alpha: 0.32),
    ),
    type: const LookType(weight: 700, tracking: -0.015, height: 1.1),
    device: LookDevice(
      body: mixed(deep, black, 0.2),
      shadow: 0.35,
      glow: aqua,
      tilt: 6,
      turn: -12,
      sway: 2,
      period: 12,
    ),
    camera: LookCamera(
      driftFrom: 0.99,
      driftTo: 1.05,
      focusZoom: 1.5,
      liftZoom: 1.2,
      liftHeight: 110,
      dim: 0.42,
      aperture: 1.1,
      depth: 34,
      liftEdge: aqua.withValues(alpha: 0.75),
    ),
    props: LookProps(
      behind: (canvas, stage, f) => _behind(canvas, stage, f, tall, brand),
      front: (canvas, stage, f) => _front(canvas, stage, f, tall),
    ),
    end: neonEndCard,
  );
  final ground = ctx.ground;
  return ground == null ? look : look.onGround(ground, brand);
}

/// How the dashboards are laid round the phone: centre across and down in
/// phone heights, and size, for a wide frame (all to the right, off the line
/// of type) and a tall one (both sides, behind the phone).
const _wideSites = [
  (0.5, -0.3, 0.46, 0.3),
  (0.54, 0.1, 0.4, 0.34),
  (0.3, 0.46, 0.44, 0.26),
  (0.42, -0.62, 0.4, 0.24),
];
const _tallSites = [
  (-0.42, -0.22, 0.36, 0.26),
  (0.43, -0.3, 0.36, 0.28),
  (0.46, 0.14, 0.34, 0.3),
  (-0.45, 0.24, 0.34, 0.24),
  (0.0, 0.56, 0.62, 0.22),
];

void _behind(Canvas canvas, Size stage, LookFrame f, bool tall, Brand brand) {
  if (f.strength <= 0) return;
  _grid(canvas, stage, f);
  _dashboards(canvas, f, tall, brand);
  _rings(canvas, f, tall);
}

/// A faint blueprint grid, brightest near the phone.
void _grid(Canvas canvas, Size stage, LookFrame f) {
  final aqua = f.look.tokens.accent;
  final k = f.strength;
  final phone = f.phone, c = phone.center, h = phone.height;
  final grid = Path();
  final step = h / 9;
  for (var x = (stage.width % step) / 2; x < stage.width; x += step) {
    grid
      ..moveTo(x, 0)
      ..lineTo(x, stage.height);
  }
  for (var y = (stage.height % step) / 2; y < stage.height; y += step) {
    grid
      ..moveTo(0, y)
      ..lineTo(stage.width, y);
  }
  canvas.drawPath(
    grid,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5
      ..shader = RadialGradient(
        colors: [
          aqua.withValues(alpha: 0.13 * k),
          aqua.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: c, radius: h * 0.95)),
  );
}

/// The dashboards: lit from within, edged in neon.
void _dashboards(Canvas canvas, LookFrame f, bool tall, Brand brand) {
  final aqua = f.look.tokens.accent, blue = f.look.tokens.secondary;
  final k = f.strength;
  final phone = f.phone, c = phone.center, h = phone.height;
  final sites = tall ? _tallSites : _wideSites;
  final edges = Path();
  for (final (i, s) in sites.indexed) {
    final drift = Offset(
      math.sin(f.t * 0.5 + i * 1.7) * h * 0.012,
      math.cos(f.t * 0.43 + i * 2.3) * h * 0.012,
    );
    final rect = Rect.fromCenter(
      center: c + Offset(s.$1 * h, s.$2 * h) + drift,
      width: s.$3 * h,
      height: s.$4 * h,
    );
    _dashboard(
      canvas,
      rect,
      i,
      f.t,
      k,
      brand.accent,
      aqua,
      blue,
      f.look.tokens.typeBox,
    );
    edges.addRRect(RRect.fromRectAndRadius(rect, Radius.circular(h * 0.018)));
  }
  neon(canvas, edges, aqua, width: 1, halo: 4, glow: 0.4, alpha: 0.7 * k);
}

/// Rings about the phone, with icons riding them.
void _rings(Canvas canvas, LookFrame f, bool tall) {
  final aqua = f.look.tokens.accent, blue = f.look.tokens.secondary;
  final k = f.strength;
  final phone = f.phone, c = phone.center, h = phone.height;
  final angles = tall ? (0.0, math.pi * 2) : (-math.pi * 0.46, math.pi * 0.46);
  for (final (i, r) in const [0.62, 0.8, 0.98].indexed) {
    final radius = h * r * (tall ? 0.92 : 1);
    final spin = f.t * (i.isEven ? 0.18 : -0.12);
    final ring = ellipseArc(c, radius, radius, 0, angles.$1, angles.$2);
    neon(
      canvas,
      ring,
      i == 1 ? blue : aqua,
      width: 0.8,
      halo: 3,
      glow: 0.25,
      alpha: (0.5 - i * 0.08) * k,
    );
    // A bright run that travels the ring.
    final start = angles.$1 + (spin * 2 + i) % (angles.$2 - angles.$1);
    final run = ellipseArc(
      c,
      radius,
      radius,
      0,
      start,
      math.min(angles.$2, start + 0.5),
    );
    neon(
      canvas,
      run,
      i == 1 ? blue : aqua,
      width: 1.8,
      halo: 5,
      glow: 0.7,
      alpha: 0.9 * k,
    );
    // Icons on the ring.
    for (var n = 0; n < 2; n++) {
      final a =
          angles.$1 +
          ((n * 0.5 + 0.18 * i + 0.07 * i * n + spin * 0.12) % 1) *
              (angles.$2 - angles.$1);
      final at = c + Offset(math.cos(a), math.sin(a)) * radius;
      _icon(
        canvas,
        at,
        h * 0.026,
        (i * 2 + n) % 6,
        k,
        i == 1 ? blue : aqua,
        f.look.tokens.typeBox,
      );
    }
  }
}

/// Neon Tech's last card: the logo lit in the middle of its rings on the
/// blueprint grid, the line and address under it.
Scene neonEndCard(LookEndCard c) {
  final stage = c.format.logical;
  final tall = c.format.isTall;
  return artEndCard(
    c,
    art: [
      FrameArt((canvas, size, t) {
        final k = smooth(secondsOf(t) / 0.8);
        final f = LookFrame(
          look: c.look,
          t: secondsOf(t),
          strength: k,
          phone: Rect.fromCenter(
            center: Offset(
              stage.width * (0.5 + c.logoOffset.dx),
              stage.height * (0.5 + c.logoOffset.dy - 0.05 - c.lift),
            ),
            width: stage.height * 0.3,
            height: stage.height * (tall ? 0.34 : 0.5),
          ),
        );
        _grid(canvas, size, f);
        _rings(canvas, f, true);
      }),
    ],
  );
}

void _front(Canvas canvas, Size stage, LookFrame f, bool tall) {
  final aqua = f.look.tokens.accent;
  final k = f.strength;
  if (k <= 0) return;
  final phone = f.phone, h = phone.height;
  // Four corner marks about the phone, like a viewfinder.
  final box = phone.inflate(h * 0.035);
  final m = h * 0.045;
  final corners = Path();
  for (final (x, y, dx, dy) in [
    (box.left, box.top, 1.0, 1.0),
    (box.right, box.top, -1.0, 1.0),
    (box.left, box.bottom, 1.0, -1.0),
    (box.right, box.bottom, -1.0, -1.0),
  ]) {
    corners
      ..moveTo(x, y + dy * m)
      ..lineTo(x, y)
      ..lineTo(x + dx * m, y);
  }
  neon(canvas, corners, aqua, width: 1.1, halo: 3, glow: 0.4, alpha: 0.75 * k);
  // A scan line passing down the screen, now and then.
  final cycle = (f.t % 6.5) / 6.5;
  if (cycle < 0.5) {
    final p = smooth(cycle / 0.5);
    final y = phone.top + phone.height * p;
    final fade = math.sin(math.pi * p);
    canvas.drawRect(
      Rect.fromLTRB(phone.left, y - h * 0.08, phone.right, y),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            aqua.withValues(alpha: 0),
            aqua.withValues(alpha: 0.16 * fade * k),
          ],
        ).createShader(Rect.fromLTRB(phone.left, y - h * 0.08, phone.right, y)),
    );
    canvas.drawRect(
      Rect.fromLTRB(phone.left, y - 0.6, phone.right, y + 0.6),
      Paint()..color = aqua.withValues(alpha: 0.7 * fade * k),
    );
  }
}

/// One small dashboard in [rect]: a panel of dark glass lit from within, one
/// of four kinds by [seed], its figures moving a little with [t].
void _dashboard(
  Canvas canvas,
  Rect rect,
  int seed,
  double t,
  double k,
  Color extra,
  Color aqua,
  Color blue,
  Color deep,
) {
  final r = rect.height * 0.08;
  final shell = RRect.fromRectAndRadius(rect, Radius.circular(r));
  canvas.drawRRect(
    shell,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(deep, aqua, 0.22)!.withValues(alpha: 0.62 * k),
          Color.lerp(deep, aqua, 0.1)!.withValues(alpha: 0.5 * k),
        ],
      ).createShader(rect),
  );
  final pad = rect.shortestSide * 0.1;
  final inner = rect.deflate(pad);
  final line = Paint()
    ..color = aqua.withValues(alpha: 0.4 * k)
    ..strokeWidth = math.max(0.8, rect.height * 0.018)
    ..strokeCap = StrokeCap.round;
  // A title and a small figure at the top.
  canvas.drawLine(
    inner.topLeft + Offset(0, inner.height * 0.04),
    inner.topLeft + Offset(inner.width * 0.34, inner.height * 0.04),
    line,
  );
  canvas.drawLine(
    inner.topRight + Offset(0, inner.height * 0.04),
    inner.topRight + Offset(-inner.width * 0.14, inner.height * 0.04),
    line..color = extra.withValues(alpha: 0.7 * k),
  );
  final body = Rect.fromLTRB(
    inner.left,
    inner.top + inner.height * 0.2,
    inner.right,
    inner.bottom,
  );
  switch (seed % 4) {
    case 0:
      // Bars, breathing.
      const n = 9;
      final w = body.width / (n * 1.5);
      for (var i = 0; i < n; i++) {
        final v =
            0.35 +
            0.55 * scatter(seed * 31 + i) +
            0.08 * math.sin(t * 1.1 + i * 0.9);
        final bar = Rect.fromLTWH(
          body.left + i * body.width / n + w * 0.2,
          body.bottom - body.height * v.clamp(0.1, 1.0),
          w,
          body.height * v.clamp(0.1, 1.0),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(bar, Radius.circular(w * 0.3)),
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                (i == 6 ? extra : aqua).withValues(alpha: 0.95 * k),
                aqua.withValues(alpha: 0.12 * k),
              ],
            ).createShader(bar),
        );
      }
    case 1:
      // A line with its area, a dot riding its end.
      final pts = <Offset>[];
      for (var i = 0; i <= 12; i++) {
        final v =
            0.3 +
            0.5 * scatter(seed * 17 + i) +
            0.05 * math.sin(t * 0.9 + i * 0.6);
        pts.add(
          Offset(
            body.left + body.width * i / 12,
            body.bottom - body.height * v.clamp(0.1, 0.95),
          ),
        );
      }
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var i = 1; i < pts.length; i++) {
        final mid = (pts[i - 1].dx + pts[i].dx) / 2;
        path.cubicTo(mid, pts[i - 1].dy, mid, pts[i].dy, pts[i].dx, pts[i].dy);
      }
      final area = Path.from(path)
        ..lineTo(body.right, body.bottom)
        ..lineTo(body.left, body.bottom)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              aqua.withValues(alpha: 0.4 * k),
              aqua.withValues(alpha: 0),
            ],
          ).createShader(body),
      );
      neon(canvas, path, aqua, width: 1.2, halo: 3, glow: 0.4, alpha: k);
      bloom(canvas, pts.last, rect.height * 0.12, aqua, alpha: 0.9 * k);
    case 2:
      // A ring split in three, a figure in its hole.
      final d = math.min(body.width, body.height) * 0.92;
      final ring = Rect.fromCenter(
        center: body.center + Offset(-body.width * 0.12, 0),
        width: d,
        height: d,
      );
      var a = -math.pi / 2 + t * 0.15;
      for (final (share, color) in [(0.46, aqua), (0.3, blue), (0.24, extra)]) {
        final sweep = math.pi * 2 * share;
        canvas.drawArc(
          ring.deflate(d * 0.07),
          a + 0.06,
          sweep - 0.12,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = d * 0.1
            ..strokeCap = StrokeCap.round
            ..color = color.withValues(alpha: 0.9 * k),
        );
        a += sweep;
      }
      for (var i = 0; i < 3; i++) {
        final y = body.top + body.height * (0.25 + 0.25 * i);
        canvas.drawLine(
          Offset(body.center.dx + body.width * 0.2, y),
          Offset(body.right - body.width * 0.05 * (i + 1), y),
          line..color = aqua.withValues(alpha: (0.5 - 0.1 * i) * k),
        );
      }
    default:
      // Three figures and a progress bar.
      final w = body.width / 3.3;
      for (var i = 0; i < 3; i++) {
        final tile = Rect.fromLTWH(
          body.left + i * (w + body.width * 0.05),
          body.top,
          w,
          body.height * 0.5,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(tile, Radius.circular(r * 0.6)),
          Paint()..color = aqua.withValues(alpha: (0.16 + 0.05 * i) * k),
        );
        canvas.drawLine(
          tile.center - Offset(tile.width * 0.28, 0),
          tile.center + Offset(tile.width * 0.28, 0),
          line..color = aqua.withValues(alpha: 0.7 * k),
        );
      }
      final bar = Rect.fromLTWH(
        body.left,
        body.bottom - body.height * 0.16,
        body.width,
        body.height * 0.1,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(bar, Radius.circular(bar.height / 2)),
        Paint()..color = aqua.withValues(alpha: 0.14 * k),
      );
      final done = 0.55 + 0.1 * math.sin(t * 0.7 + seed);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(bar.left, bar.top, bar.width * done, bar.height),
          Radius.circular(bar.height / 2),
        ),
        Paint()..color = extra.withValues(alpha: 0.9 * k),
      );
  }
}

/// A glowing icon in a small disc: one of six, by [kind].
void _icon(
  Canvas canvas,
  Offset at,
  double r,
  int kind,
  double k,
  Color c,
  Color fill,
) {
  canvas.drawCircle(at, r, Paint()..color = fill);
  neon(
    canvas,
    Path()..addOval(Rect.fromCircle(center: at, radius: r)),
    c,
    width: 1,
    halo: 3,
    glow: 0.5,
    alpha: 0.9 * k,
  );
  final g = Path();
  final s = r * 0.5;
  switch (kind) {
    case 0:
      // A hexagon.
      for (var i = 0; i < 6; i++) {
        final a = math.pi / 3 * i - math.pi / 2;
        final p = at + Offset(math.cos(a), math.sin(a)) * s;
        i == 0 ? g.moveTo(p.dx, p.dy) : g.lineTo(p.dx, p.dy);
      }
      g.close();
    case 1:
      // A shield.
      g
        ..moveTo(at.dx, at.dy - s)
        ..lineTo(at.dx + s * 0.85, at.dy - s * 0.5)
        ..lineTo(at.dx + s * 0.7, at.dy + s * 0.35)
        ..lineTo(at.dx, at.dy + s)
        ..lineTo(at.dx - s * 0.7, at.dy + s * 0.35)
        ..lineTo(at.dx - s * 0.85, at.dy - s * 0.5)
        ..close();
    case 2:
      // A bolt.
      g
        ..moveTo(at.dx + s * 0.2, at.dy - s)
        ..lineTo(at.dx - s * 0.5, at.dy + s * 0.1)
        ..lineTo(at.dx, at.dy + s * 0.1)
        ..lineTo(at.dx - s * 0.2, at.dy + s)
        ..lineTo(at.dx + s * 0.5, at.dy - s * 0.15)
        ..lineTo(at.dx, at.dy - s * 0.15)
        ..close();
    case 3:
      // Three bars.
      for (var i = 0; i < 3; i++) {
        final x = at.dx + (i - 1) * s * 0.7;
        g
          ..moveTo(x, at.dy + s)
          ..lineTo(x, at.dy + s - s * (0.8 + 0.5 * i));
      }
    case 4:
      // A padlock.
      g
        ..addRect(
          Rect.fromCenter(
            center: at + Offset(0, s * 0.3),
            width: s * 1.5,
            height: s * 1.1,
          ),
        )
        ..moveTo(at.dx - s * 0.45, at.dy - s * 0.2)
        ..arcToPoint(
          Offset(at.dx + s * 0.45, at.dy - s * 0.2),
          radius: Radius.circular(s * 0.45),
        );
    default:
      // A coin: a disc with a bar through it.
      g
        ..addOval(Rect.fromCircle(center: at, radius: s))
        ..moveTo(at.dx - s * 0.5, at.dy)
        ..lineTo(at.dx + s * 0.5, at.dy);
  }
  neon(canvas, g, c, width: 0.9, halo: 2, glow: 0.4, alpha: k);
}
