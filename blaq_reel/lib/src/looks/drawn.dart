/// Drawn World, worn by a narrated reel.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:material_color_utilities/material_color_utilities.dart'
    show Hct;

import '../backdrop.dart';
import '../camera.dart';
import '../layer.dart';
import '../motion.dart';
import '../packs/brand.dart';
import '../palette.dart';
import '../scene.dart';
import '../time.dart';
import '../words.dart';
import 'look.dart';

/// Drawn World: the real app standing in an illustrated country, drawn in
/// code as vector paths with one wobbly ink line and flat fills in tints of
/// the brand's accent. A sun crosses the sky over the reel, clouds drift,
/// three ranges of hills roll behind, plants sway along their crests, a
/// signpost beside the phone names the chapter and flips as it turns, and a
/// star pops in the sky at every anchor. No characters, no faces. From
/// Pixar's Up films.
Look drawnLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF);
  Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  final p = _Palette(brand);
  final look = Look(
    info: lookInfo('drawn')!,
    tokens: LookTokens(
      ground: Backdrop(
        top: p.skyTop,
        bottom: p.skyBottom,
        vignette: 0,
        light: true,
      ),
      ink: brand.ink,
      accent: mix(brand.paper, white, 0.7),
      secondary: p.hillMid,
      plate: mix(brand.paper, white, 0.75).withValues(alpha: 0.96),
      typeBox: brand.ink,
      typeInk: mix(brand.paper, white, 0.7),
      marker: p.sun.withValues(alpha: 0.85),
      plateRadius: 0.3,
    ),
    type: const LookType(
      weight: 900,
      tracking: -0.035,
      height: 1.03,
      size: LookSizes(wide: 1.1, vertical: 1.06, square: 1.08, portrait: 1.06),
      // Clear of the hills: their nearest crests rise to about 70% down.
      floor: 0.3,
    ),
    device: LookDevice(
      body: mix(brand.ink, const Color(0xFF000000), 0.15),
      shadow: 1.3,
      tilt: 4,
      turn: -8,
      sway: 2,
      period: 11,
    ),
    camera: const LookCamera(
      driftFrom: 0.985,
      driftTo: 1.03,
      focusZoom: 1.4,
      liftZoom: 1.2,
      liftHeight: 100,
    ),
    props: LookProps(
      behind: (canvas, stage, f) => _world(
        canvas,
        stage,
        p,
        f.look.tokens.ink,
        brand.display,
        t: f.t,
        a: f.strength,
        phone: f.phone,
        beats: f.beats,
      ),
      front: (canvas, stage, f) =>
          _foreground(canvas, stage, p, f.look.tokens.ink, f.t, f.strength),
    ),
    end: (c) => _endCard(c, p),
  );
  final ground = ctx.ground;
  return ground == null ? look : look.onGround(ground, brand);
}

/// The scene's colours, every one from the app's palette: the sky and
/// hills in tones of the accent's hue, the flowers and the wood in its
/// companions, the sun its glow.
class _Palette {
  final Color skyTop, skyBottom, cloud, sun, hillBack, hillMid, hillFront;
  final Color leaf, flower, flowerHeart, wood, board;

  factory _Palette(Brand brand) {
    final pal = brand.palette.light;
    final a = Hct.fromInt(brand.accent.toARGB32());
    // The accent's hue at [tone], its chroma held to [chroma] at most.
    Color tint(double chroma, double tone) =>
        Color(Hct.from(a.hue, math.min(a.chroma, chroma), tone).toInt());
    Color companion(int i, double chroma, double tone) => Color(
      Hct.from(
        Hct.fromInt(pal.companions[i].toARGB32()).hue,
        math.min(a.chroma, chroma),
        tone,
      ).toInt(),
    );
    return _Palette._(
      skyTop: tint(22, 88),
      skyBottom: pal.base,
      cloud: const Color(0xFFFFFFFF),
      sun: tint(60, 84),
      hillBack: tint(30, 80),
      hillMid: tint(36, 70),
      hillFront: tint(40, 58),
      leaf: tint(40, 42),
      flower: companion(1, 44, 72),
      flowerHeart: pal.glow,
      wood: companion(0, 28, 52),
      board: ReelPalette.mix(pal.surface, pal.tint, 0.6),
    );
  }

  const _Palette._({
    required this.skyTop,
    required this.skyBottom,
    required this.cloud,
    required this.sun,
    required this.hillBack,
    required this.hillMid,
    required this.hillFront,
    required this.leaf,
    required this.flower,
    required this.flowerHeart,
    required this.wood,
    required this.board,
  });
}

// ── Drawing with one wobbly line ─────────────────────────────────────────

double _noise(int seed, int k) =>
    (math.sin(seed * 12.9898 + k * 78.233) * 43758.5453).abs() % 1 - 0.5;

/// A smooth path through [pts] (a Catmull-Rom spline as Béziers), closed or
/// open.
Path _smooth(List<Offset> pts, {bool closed = true}) {
  final n = pts.length;
  final path = Path()..moveTo(pts[0].dx, pts[0].dy);
  final last = closed ? n : n - 1;
  for (var i = 0; i < last; i++) {
    final p0 = pts[closed ? (i - 1 + n) % n : math.max(i - 1, 0)];
    final p1 = pts[i], p2 = pts[(i + 1) % n];
    final p3 = pts[closed ? (i + 2) % n : math.min(i + 2, n - 1)];
    final c1 = p1 + (p2 - p0) / 6, c2 = p2 - (p3 - p1) / 6;
    path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
  }
  return closed ? (path..close()) : path;
}

/// A hand-drawn circle: [r] give or take a couple of percent.
Path _ring(Offset c, double r, int seed, {int n = 16}) => _smooth([
  for (var i = 0; i < n; i++)
    c +
        Offset(math.cos(i / n * 2 * math.pi), math.sin(i / n * 2 * math.pi)) *
            r *
            (1 + _noise(seed, i) * 0.05),
]);

/// [path] filled flat and outlined in [ink].
void _flat(
  Canvas canvas,
  Path path,
  Color fill,
  Color ink,
  double line,
  double a,
) {
  canvas.drawPath(path, Paint()..color = fill.withValues(alpha: a));
  canvas.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = line
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = ink.withValues(alpha: 0.92 * a),
  );
}

/// The height of the crest of range [layer] (0 the furthest) at [x].
double _crest(int layer, double x, Size s) {
  final tall = s.height > s.width;
  final base = [
    tall ? 0.6 : 0.74,
    tall ? 0.69 : 0.83,
    tall ? 0.79 : 0.92,
  ][layer];
  final k = [0.9, 1.3, 1.7][layer], ph = [0.5, 2.0, 4.0][layer];
  return s.height *
      (base +
          math.sin(x / s.width * 2 * math.pi * k + ph) *
              [0.035, 0.03, 0.022][layer]);
}

// ── The world ────────────────────────────────────────────────────────────

/// The whole scene behind the phone at [t]: sky, sun, clouds, three ranges
/// of hills with their plants, the signpost, the stars.
void _world(
  Canvas canvas,
  Size stage,
  _Palette p,
  Color ink,
  String face, {
  required double t,
  required double a,
  required Rect phone,
  required LookBeats beats,
  double? progress,
  bool sign = true,
}) {
  final line = math.min(stage.width, stage.height) * 0.0046;
  final tall = stage.height > stage.width;
  final prog = progress ?? beats.progress(t);

  // The sun crosses over the phone's top, from the left to the right.
  final theta = math.pi * (0.96 - 0.92 * prog);
  final sunAt = Offset(
    phone.center.dx +
        math.cos(theta) * (tall ? stage.width * 0.4 : phone.width * 1.0),
    phone.center.dy -
        math.sin(theta) * phone.height * (tall ? 0.52 : 0.6) -
        phone.height * 0.02,
  );
  final r = math.min(stage.width, stage.height) * 0.07;
  // Rays turning slowly, drawn first so the disc sits on them.
  final rays = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = line * 1.4
    ..strokeCap = StrokeCap.round
    ..color = p.sun.withValues(alpha: a);
  for (var i = 0; i < 12; i++) {
    final ang = i / 12 * 2 * math.pi + t * 0.15;
    final dir = Offset(math.cos(ang), math.sin(ang));
    final inner = r * (1.28 + 0.05 * math.sin(t * 2 + i));
    canvas.drawLine(
      sunAt + dir * inner,
      sunAt + dir * (inner + r * (i.isEven ? 0.42 : 0.26)),
      rays,
    );
  }
  _flat(canvas, _ring(sunAt, r, 1, n: 20), p.sun, ink, line, a);

  // Clouds drifting across, each at its own pace, some in front of the sun.
  for (var k = 0; k < 4; k++) {
    final w = stage.width * (0.13 + 0.03 * (k % 3));
    final span = stage.width + w * 2.4;
    final x =
        ((stage.width * [0.2, 0.55, 0.85, 0.4][k] + t * (5 + 2.5 * k)) % span) -
        w * 1.2;
    final y =
        stage.height *
        (tall ? [0.07, 0.17, 0.1, 0.26][k] : [0.1, 0.2, 0.08, 0.3][k]);
    _cloud(canvas, Offset(x, y), w, k, p, ink, line, a);
  }

  // Three ranges of hills, their plants on the crests.
  final fills = [p.hillBack, p.hillMid, p.hillFront];
  for (var layer = 0; layer < 3; layer++) {
    const steps = 14;
    final crest = [
      for (var i = -1; i <= steps + 1; i++)
        Offset(
          stage.width * i / steps,
          _crest(layer, stage.width * i / steps, stage) +
              _noise(layer + 7, i) * 2,
        ),
    ];
    final top = _smooth(crest, closed: false);
    final body = Path.from(top)
      ..lineTo(stage.width * (1 + 1 / steps), stage.height + 4)
      ..lineTo(-stage.width / steps, stage.height + 4)
      ..close();
    canvas.drawPath(body, Paint()..color = fills[layer].withValues(alpha: a));
    canvas.drawPath(
      top,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = line
        ..strokeCap = StrokeCap.round
        ..color = ink.withValues(alpha: 0.9 * a),
    );
    _plants(canvas, stage, layer, p, ink, line, t, a, phone);
  }

  if (sign) _signpost(canvas, stage, p, ink, face, line, t, a, phone, beats);

  // A star pops in the sky at each anchor.
  for (var i = 0; i < beats.anchors.length; i++) {
    final d = t - beats.anchors[i];
    if (d < 0 || d > 3.2) continue;
    final pop = Curves.easeOutBack.transform((d / 0.4).clamp(0.0, 1.0));
    final fade = d < 2.4 ? 1.0 : 1 - (d - 2.4) / 0.8;
    // From a few places in the sky, none over the phone.
    const spots = [
      Offset(0.62, 0.1),
      Offset(0.9, 0.3),
      Offset(0.34, 0.12),
      Offset(0.12, 0.2),
      Offset(0.95, 0.1),
      Offset(0.07, 0.08),
    ];
    var spot = spots[i % spots.length];
    if (!tall && spot.dx > 0.5 && spot.dx < 0.8) spot = Offset(0.88, spot.dy);
    final at = Offset(
      stage.width * spot.dx,
      stage.height * (tall ? spot.dy * 0.8 : spot.dy),
    );
    _star(
      canvas,
      at,
      line * 4.2 * pop,
      p,
      ink,
      line,
      a * fade.clamp(0.0, 1.0),
      d * 0.8,
    );
  }
}

void _cloud(
  Canvas canvas,
  Offset c,
  double w,
  int k,
  _Palette p,
  Color ink,
  double line,
  double a,
) {
  // Puffs along a flat base, joined into one outline.
  final puffs = <(Offset, double)>[
    (Offset(-w * 0.28, 0), w * 0.2),
    (Offset(-w * 0.06, -w * 0.12), w * 0.26),
    (Offset(w * 0.2, -w * 0.04), w * 0.22),
    (Offset(w * 0.4, w * 0.02), w * 0.15),
  ];
  var path = Path();
  for (var i = 0; i < puffs.length; i++) {
    path = Path.combine(
      PathOperation.union,
      path,
      _ring(c + puffs[i].$1, puffs[i].$2, k * 5 + i, n: 12),
    );
  }
  path = Path.combine(
    PathOperation.union,
    path,
    Path()..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(c.dx - w * 0.44, c.dy, w * 0.98, w * 0.17),
        Radius.circular(w * 0.08),
      ),
    ),
  );
  _flat(canvas, path, p.cloud, ink, line, a);
}

/// A five-pointed star of radius [r], turning a little as it twinkles.
void _star(
  Canvas canvas,
  Offset c,
  double r,
  _Palette p,
  Color ink,
  double line,
  double a,
  double turn,
) {
  if (r <= 0) return;
  final pts = <Offset>[
    for (var i = 0; i < 10; i++)
      c +
          Offset(
                math.cos(-math.pi / 2 + turn * 0.3 + i * math.pi / 5),
                math.sin(-math.pi / 2 + turn * 0.3 + i * math.pi / 5),
              ) *
              (i.isEven ? r : r * 0.45),
  ];
  final path = Path()..addPolygon(pts, true);
  canvas.drawPath(path, Paint()..color = p.sun.withValues(alpha: a));
  canvas.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = line
      ..strokeJoin = StrokeJoin.round
      ..color = ink.withValues(alpha: 0.92 * a),
  );
}

/// The plants of range [layer]: tufts on all, flowers and bushes on the
/// nearer, a tree on the middle, swaying; none over the phone.
void _plants(
  Canvas canvas,
  Size s,
  int layer,
  _Palette p,
  Color ink,
  double line,
  double t,
  double a,
  Rect phone,
) {
  final tall = s.height > s.width;
  // Places along the crest, as fractions of the width, and what grows.
  final list = switch (layer) {
    0 => const [(0.08, 0), (0.47, 0), (0.93, 0)],
    1 => const [(0.04, 3), (0.2, 0), (0.58, 0), (0.97, 3), (0.9, 0)],
    _ => const [
      (0.05, 1),
      (0.15, 2),
      (0.3, 0),
      (0.64, 1),
      (0.74, 2),
      (0.9, 1),
      (0.99, 2),
    ],
  };
  var i = 0;
  for (final (fx, kind) in list) {
    i++;
    final x = s.width * fx;
    final y = _crest(layer, x, s);
    // Not behind the phone, and not up in the spoken line on a wide frame.
    if (x > phone.left - 4 && x < phone.right + 4 && layer == 2) continue;
    final sway = math.sin(t * 1.3 + i * 1.7) * 0.05;
    final size = s.height * (tall ? 0.05 : 0.065) * (1 + layer * 0.35);
    canvas
      ..save()
      ..translate(x, y + line)
      ..rotate(sway);
    switch (kind) {
      case 0:
        _tuft(canvas, size, p, ink, line, a);
      case 1:
        _flower(canvas, size, p, ink, line, a, i);
      case 2:
        _bush(canvas, size, p, ink, line, a, i);
      default:
        _tree(canvas, size * 1.9, p, ink, line, a, i);
    }
    canvas.restore();
  }
}

void _tuft(
  Canvas canvas,
  double size,
  _Palette p,
  Color ink,
  double line,
  double a,
) {
  for (var i = -2; i <= 2; i++) {
    final lean = i * 0.28;
    final blade = Path()
      ..moveTo(i * size * 0.14 - size * 0.06, 0)
      ..quadraticBezierTo(
        i * size * 0.14 + lean * size * 0.2,
        -size * 0.5,
        i * size * 0.22 + lean * size * 0.5,
        -size * (0.85 - i.abs() * 0.12),
      )
      ..quadraticBezierTo(
        i * size * 0.14 + size * 0.02,
        -size * 0.4,
        i * size * 0.14 + size * 0.06,
        0,
      )
      ..close();
    _flat(canvas, blade, p.leaf, ink, line * 0.75, a);
  }
}

void _flower(
  Canvas canvas,
  double size,
  _Palette p,
  Color ink,
  double line,
  double a,
  int seed,
) {
  final h = size * (1.2 + _noise(seed, 3) * 0.3);
  final stem = Path()
    ..moveTo(0, 0)
    ..quadraticBezierTo(size * 0.12, -h * 0.5, 0, -h);
  canvas.drawPath(
    stem,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = line * 1.2
      ..strokeCap = StrokeCap.round
      ..color = ink.withValues(alpha: 0.92 * a),
  );
  final leaf = Path()
    ..moveTo(0, -h * 0.35)
    ..quadraticBezierTo(size * 0.45, -h * 0.45, size * 0.5, -h * 0.7)
    ..quadraticBezierTo(size * 0.1, -h * 0.65, 0, -h * 0.35)
    ..close();
  _flat(canvas, leaf, p.leaf, ink, line * 0.75, a);
  final head = Offset(0, -h);
  for (var k = 0; k < 5; k++) {
    final ang = k / 5 * 2 * math.pi - math.pi / 2;
    _flat(
      canvas,
      _ring(
        head + Offset(math.cos(ang), math.sin(ang)) * size * 0.22,
        size * 0.17,
        seed * 3 + k,
        n: 8,
      ),
      p.flower,
      ink,
      line * 0.75,
      a,
    );
  }
  _flat(
    canvas,
    _ring(head, size * 0.13, seed, n: 8),
    p.flowerHeart,
    ink,
    line * 0.75,
    a,
  );
}

void _bush(
  Canvas canvas,
  double size,
  _Palette p,
  Color ink,
  double line,
  double a,
  int seed,
) {
  var path = Path();
  for (final (dx, dy, r) in [
    (-0.45, -0.3, 0.38),
    (0.0, -0.5, 0.5),
    (0.5, -0.28, 0.4),
  ]) {
    path = Path.combine(
      PathOperation.union,
      path,
      _ring(
        Offset(dx * size, dy * size),
        r * size,
        seed + (dx * 10).round(),
        n: 12,
      ),
    );
  }
  _flat(canvas, path, p.leaf, ink, line, a);
  // A few berries.
  for (final (dx, dy) in [(-0.35, -0.35), (0.12, -0.62), (0.45, -0.3)]) {
    _flat(
      canvas,
      _ring(Offset(dx * size, dy * size), size * 0.07, seed, n: 8),
      p.flower,
      ink,
      line * 0.6,
      a,
    );
  }
}

void _tree(
  Canvas canvas,
  double size,
  _Palette p,
  Color ink,
  double line,
  double a,
  int seed,
) {
  final trunk = Path()
    ..moveTo(-size * 0.07, 0)
    ..lineTo(-size * 0.05, -size * 0.55)
    ..lineTo(size * 0.05, -size * 0.55)
    ..lineTo(size * 0.07, 0)
    ..close();
  _flat(canvas, trunk, p.wood, ink, line, a);
  var crown = Path();
  for (final (dx, dy, r) in [
    (-0.2, -0.78, 0.26),
    (0.0, -0.95, 0.3),
    (0.22, -0.74, 0.25),
    (0.0, -0.7, 0.28),
  ]) {
    crown = Path.combine(
      PathOperation.union,
      crown,
      _ring(
        Offset(dx * size, dy * size),
        r * size,
        seed + (dx * 10).round(),
        n: 12,
      ),
    );
  }
  _flat(canvas, crown, p.leaf, ink, line, a);
}

/// The signpost beside the phone, its board naming the chapter: the old name
/// folds away as the new one unfolds when the chapter turns.
void _signpost(
  Canvas canvas,
  Size s,
  _Palette p,
  Color ink,
  String face,
  double line,
  double t,
  double a,
  Rect phone,
  LookBeats beats,
) {
  final tall = s.height > s.width;
  final step = beats.stepAt(t);
  if (step == null && beats.steps.isNotEmpty) return;
  final x = tall
      ? s.width * 0.87
      : math.min(s.width * 0.9, phone.right + s.width * 0.1);
  final y = _crest(2, x, s) + line;
  final postH = s.height * (tall ? 0.17 : 0.3);
  final w = tall ? s.width * 0.22 : s.width * 0.15,
      h = s.height * (tall ? 0.062 : 0.1);
  // The post.
  final post = RRect.fromRectAndRadius(
    Rect.fromLTRB(x - line * 1.7, y - postH, x + line * 1.7, y),
    Radius.circular(line),
  );
  _flat(canvas, Path()..addRRect(post), p.wood, ink, line, a);
  // The board folds: the old name shrinks to nothing, the new one grows.
  final turned = step == null ? 1.0 : ((t - step.s) / 0.55).clamp(0.0, 1.0);
  final index = step == null ? -1 : step.n - 1;
  final name = turned < 0.5 && index > 0
      ? beats.steps[index - 1].name
      : step?.name ?? '';
  final fold = turned < 0.5 && index > 0
      ? 1 - turned * 2
      : math.min(
          1.0,
          (index > 0 ? turned - 0.5 : turned) * (index > 0 ? 2 : 1.6),
        );
  final c = Offset(x, y - postH + h * 0.15);
  canvas
    ..save()
    ..translate(c.dx, c.dy)
    ..scale(1, math.max(0.02, Curves.easeOut.transform(fold.clamp(0.0, 1.0))))
    ..rotate(-0.04);
  final board = RRect.fromRectAndRadius(
    Rect.fromCenter(center: Offset.zero, width: w, height: h),
    Radius.circular(h * 0.22),
  );
  _flat(canvas, Path()..addRRect(board), p.board, ink, line, a);
  final label = TextPainter(
    text: TextSpan(
      text: name.toUpperCase(),
      style: TextStyle(
        fontFamily: face,
        fontSize: h * 0.4,
        fontWeight: FontWeight.w900,
        letterSpacing: h * 0.03,
        color: ink.withValues(alpha: a),
      ),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();
  // Shrunk to fit the board when the name is long.
  final fit = math.min(1.0, w * 0.86 / label.width);
  canvas.scale(fit);
  label.paint(canvas, Offset(-label.width / 2, -label.height / 2));
  canvas.restore();
}

/// Grass in the near corners, over the hills, under the words.
void _foreground(
  Canvas canvas,
  Size s,
  _Palette p,
  Color ink,
  double t,
  double a,
) {
  final line = math.min(s.width, s.height) * 0.0046;
  final tall = s.height > s.width;
  for (var i = 0; i < 6; i++) {
    final fx = [0.0, 0.05, 0.1, 0.9, 0.95, 1.0][i];
    final x = s.width * fx;
    final y = s.height * (tall ? 1.0 : 1.0) + line;
    canvas
      ..save()
      ..translate(x, y)
      ..rotate(math.sin(t * 1.4 + i) * 0.05 + (fx < 0.5 ? 0.1 : -0.1));
    _tuft(
      canvas,
      s.height * (tall ? 0.075 : 0.1) * (1 + (i % 3) * 0.2),
      p,
      ink,
      line,
      a,
    );
    canvas.restore();
  }
}

/// Drawn World's last card: the landscape at dusk, the logo painted on a
/// signboard, the line and address under it.
Scene _endCard(LookEndCard c, _Palette p) {
  final l = c.length;
  final stage = c.format.logical;
  final wide = !c.format.isTall;
  final tk = c.look.tokens;
  final brand = c.brand;
  final logo = c.logo;
  final centre = Offset(
    stage.width * c.logoOffset.dx,
    stage.height * (c.logoOffset.dy - (wide ? 0.1 : 0.12)),
  );
  // A layer's position is from the frame's middle; the art is drawn from its
  // corner.
  final middle = Offset(stage.width / 2, stage.height / 2) + centre;
  final box = c.logoSize * c.logoScale;
  return Scene(
    name: 'end',
    length: l,
    camera: Camera.tracks(zoom: Track.from(0.99).to(l, 1.02, Ease.linear)),
    art: [
      FrameArt((canvas, size, time) {
        final s = secondsOf(time);
        final line = math.min(size.width, size.height) * 0.0046;
        _world(
          canvas,
          size,
          p,
          tk.ink,
          brand.display,
          t: s + 20,
          a: 1,
          phone: Rect.fromCenter(
            center: Offset(size.width / 2, size.height * 0.62),
            width: 10,
            height: size.height * 0.5,
          ),
          beats: LookBeats.none,
          progress: 0.82,
          sign: false,
        );
        // The signboard the logo is painted on: two posts, a board that
        // drops in.
        final drop = Curves.easeOutBack.transform((s / 0.7).clamp(0.0, 1.0));
        final board = Rect.fromCenter(
          center: middle + Offset(0, (1 - drop) * -size.height * 0.4),
          width: box.width + size.width * 0.1,
          height: box.height + size.height * 0.06,
        );
        for (final dx in [-0.32, 0.32]) {
          final post = Rect.fromLTRB(
            board.center.dx + board.width * dx - line * 1.8,
            board.bottom - line,
            board.center.dx + board.width * dx + line * 1.8,
            size.height * 0.9,
          );
          _flat(
            canvas,
            Path()
              ..addRRect(RRect.fromRectAndRadius(post, Radius.circular(line))),
            p.wood,
            tk.ink,
            line,
            1,
          );
        }
        _flat(
          canvas,
          Path()..addRRect(
            RRect.fromRectAndRadius(
              board,
              Radius.circular(board.height * 0.16),
            ),
          ),
          p.board,
          tk.ink,
          line * 1.2,
          1,
        );
      }),
    ],
    layers: [
      if (logo != null)
        Layer.timed(
          logo,
          size: box,
          position: centre,
          motion: Motion(
            y: Track.from(-stage.height * 0.4).to(700.ms, 0, Ease.pop),
            opacity: Track.from(0).to(300.ms, 1, Ease.out),
          ),
        ),
    ],
    words: [
      if (c.line != null)
        Words(
          c.line!,
          at: 1.0.s,
          reveal: Reveal.words,
          stagger: 80.ms,
          align: Alignment(0, wide ? 0.42 : 0.3),
          textAlign: TextAlign.center,
          maxWidth: 0.9,
          accent: tk.ink,
          marker: true,
          markerColor: tk.marker ?? tk.accent,
          style: c.look.type.line(brand, wide ? 30 : 28, tk.ink),
          plate: tk.plate,
          plateRadius: 0.3,
        ),
      if (c.url != null)
        Words(
          c.url!,
          at: 1.7.s,
          reveal: Reveal.fade,
          align: Alignment(0, wide ? 0.74 : 0.58),
          textAlign: TextAlign.center,
          style: brand.small(wide ? 15 : 14, tk.ink, weight: 700),
          plate: tk.plate,
          plateRadius: 0.4,
        ),
    ],
  );
}
