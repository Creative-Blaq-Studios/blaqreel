/// Shape System, worn by a narrated reel.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../backdrop.dart';
import '../camera.dart';
import '../layer.dart';
import '../motion.dart';
import '../packs/brand.dart';
import '../scene.dart';
import '../time.dart';
import '../words.dart';
import 'look.dart';

/// Shape System: dots, rings, rounded squares and bars in the brand's
/// colours on a paper ground of faint dots, moving with the voice. Each
/// line the shapes take a new formation (they gather, split, line up, ring,
/// stack, grid), each word nudges a few, each anchor sends them all
/// bouncing and rings a ripple through the dots. The product is held back:
/// the phone arrives with a pop at the payoff, the shapes making room round
/// it. From FreshBooks' and Linear's release films.
Look shapesLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF);
  Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  final paper = mix(brand.paper, white, 0.45);
  final look = Look(
    info: lookInfo('shapes')!,
    tokens: LookTokens(
      ground: Backdrop(
        top: paper,
        bottom: mix(paper, brand.paper, 0.7),
        vignette: 0,
        light: true,
      ),
      ink: brand.ink,
      accent: brand.accent,
      secondary: _hue(brand.accent, 140),
      plate: mix(brand.paper, white, 0.7).withValues(alpha: 0.95),
      typeBox: brand.ink,
      typeInk: mix(brand.paper, white, 0.7),
      marker: brand.accent.withValues(alpha: 0.9),
    ),
    type: const LookType(
      weight: 900,
      tracking: -0.04,
      height: 1.02,
      size: LookSizes(wide: 1.12, vertical: 1.08, square: 1.1, portrait: 1.08),
    ),
    device: const LookDevice(
      tilt: 3,
      turn: -7,
      sway: 2,
      period: 10,
      arrive: LookArrival.payoff,
    ),
    camera: const LookCamera(
      driftFrom: 0.99,
      driftTo: 1.02,
      focusZoom: 1.4,
      liftZoom: 1.2,
    ),
    props: LookProps(behind: _shapes),
    end: shapesEndCard,
  );
  final ground = ctx.ground;
  return ground == null ? look : look.onGround(ground, brand);
}

/// [c] with its hue turned by [degrees], bright and soft, so a hue taken
/// from the accent is a friend of it.
Color _hue(Color c, double degrees) {
  final h = HSLColor.fromColor(c);
  return HSLColor.fromAHSL(
    1,
    (h.hue + degrees) % 360,
    (h.saturation * 0.9).clamp(0.45, 0.8),
    0.7,
  ).toColor();
}

/// What kind of shape.
enum _Kind { dot, ring, tile, bar }

/// One shape of the system: its kind, size against the unit, colour (an
/// index into the palette) and a phase for its idle float.
class _Shape {
  final _Kind kind;
  final double size;
  final int colour;
  final double phase;

  const _Shape(this.kind, this.size, this.colour, this.phase);
}

const _system = <_Shape>[
  _Shape(_Kind.dot, 1.5, 0, 0.0),
  _Shape(_Kind.tile, 1.3, 1, 1.3),
  _Shape(_Kind.bar, 1.6, 2, 2.1),
  _Shape(_Kind.ring, 1.4, 1, 0.7),
  _Shape(_Kind.dot, 0.7, 3, 3.4),
  _Shape(_Kind.tile, 0.9, 0, 4.2),
  _Shape(_Kind.dot, 1.0, 1, 5.0),
  _Shape(_Kind.bar, 1.2, 0, 0.4),
  _Shape(_Kind.ring, 0.9, 3, 1.9),
  _Shape(_Kind.dot, 1.8, 2, 2.8),
  _Shape(_Kind.tile, 1.0, 3, 3.9),
  _Shape(_Kind.bar, 1.0, 1, 4.6),
  _Shape(_Kind.dot, 0.6, 0, 5.5),
  _Shape(_Kind.ring, 1.1, 2, 0.9),
];

/// The formations shapes take, as indexes into [_place].
const _enter = 0, _scatter = 1, _ring = 5, _halo = 8;
const _cycle = [2, 3, 4, 5, 6, 7];

/// Where shape [i] of [n] sits in [formation], in arena units (-1 to 1
/// each way), with its size factor and its turn in radians.
(Offset, double, double) _place(int formation, int i, int n) {
  double rnd(int k) =>
      (math.sin(i * 127.1 + k * 311.7 + 1.7) * 43758.5453).abs() % 1;
  final shape = _system[i % _system.length];
  final tall = shape.kind == _Kind.bar;
  switch (formation) {
    case _enter:
      final a = i / n * 2 * math.pi + 0.5;
      return (Offset(math.cos(a), math.sin(a)) * 2.7, 0.4, a);
    case _scatter:
      return (
        Offset((rnd(1) * 2 - 1) * 0.85, (rnd(2) * 2 - 1) * 0.85),
        1,
        (rnd(3) - 0.5) * 1.2,
      );
    case 2:
      // Gather: a pile at the middle.
      final a = i * 2.39996;
      final r = 0.11 * math.sqrt(i + 1.0);
      return (Offset(math.cos(a), math.sin(a)) * r, 1.15, a * 0.3);
    case 3:
      // Split: round ones to the left, the rest to the right.
      final left = shape.kind == _Kind.dot || shape.kind == _Kind.ring;
      final mates = [
        for (var k = 0; k < n; k++)
          if ((_system[k % _system.length].kind == _Kind.dot ||
                  _system[k % _system.length].kind == _Kind.ring) ==
              left)
            k,
      ];
      final k = mates.indexOf(i), m = math.max(1, mates.length - 1);
      return (
        Offset(
          (left ? -0.62 : 0.62) + (k.isEven ? -0.14 : 0.14),
          -0.82 + 1.64 * k / m,
        ),
        0.95,
        0,
      );
    case 4:
      // Line up: a row, bars standing.
      return (
        Offset(-0.92 + 1.84 * i / (n - 1), 0),
        0.9,
        tall ? math.pi / 2 : 0,
      );
    case 5:
      // Ring.
      final a = -math.pi / 2 + i / n * 2 * math.pi;
      return (Offset(math.cos(a), math.sin(a)) * 0.82, 0.95, a + math.pi / 2);
    case 6:
      // Stack: a tower.
      return (Offset(0, -0.9 + 1.8 * i / (n - 1)), 0.8, 0);
    case 7:
      // Grid.
      const cols = 4;
      final rows = (n / cols).ceil();
      final c = i % cols, r = i ~/ cols;
      return (
        Offset(-0.78 + 1.56 * c / (cols - 1), -0.78 + 1.56 * r / (rows - 1)),
        0.85,
        0,
      );
    default:
      // Halo: round the phone, outside it.
      final a = i / n * 2 * math.pi + 0.3;
      return (Offset(math.cos(a) * 1.12, math.sin(a) * 0.98), 0.7, a);
  }
}

/// Which formation the shapes take for line [k]; the payoff is [_halo].
int _formationOf(int k) => k <= 0 ? _scatter : _cycle[(k - 1) % _cycle.length];

/// A shape's hop after an anchor [d] seconds ago: 0 to 1 and back, each
/// hop half the height of the last.
double _hop(double d) {
  if (d < 0 || d > 1.6) return 0;
  final n = (d / 0.42).floor();
  final p = (d - n * 0.42) / 0.42;
  return 4 * p * (1 - p) * math.pow(0.5, n);
}

/// How much a shape squashes as it lands from a hop, 0 to 1.
double _squash(double d) {
  if (d < 0 || d > 1.2) return 0;
  final p = (d % 0.42) / 0.42;
  return (math.pow(1 - 4 * p * (1 - p), 8) * math.pow(0.5, (d / 0.42).floor()))
      .toDouble();
}

/// The dot grid and the shapes, behind the phone.
void _shapes(Canvas canvas, Size stage, LookFrame f) {
  final t = f.t;
  final b = f.beats;
  final look = f.look;
  final a = f.strength;
  final tall = stage.height > stage.width;
  // The arena is where the phone will be: round it the shapes work.
  final c = f.phone.center;
  final half = tall
      ? Offset(stage.width * 0.46, f.phone.height * 0.5)
      : Offset(stage.width * 0.2, f.phone.height * 0.5);
  _dots(canvas, stage, look.tokens.ink, c, half, t, b, a);
  final palette = [
    look.tokens.accent,
    look.tokens.ink,
    look.tokens.secondary,
    _hue(look.tokens.accent, -110),
  ];
  _field(canvas, c, half, stage, palette, t, b, a, payoff: true);
}

/// The ground's dots, a ripple of them swelling out from the arena at each
/// anchor.
void _dots(
  Canvas canvas,
  Size stage,
  Color ink,
  Offset c,
  Offset half,
  double t,
  LookBeats b,
  double a,
) {
  const gap = 18.0;
  final since = b.sinceAnchor(t);
  final radius = since * 190;
  final paint = Paint();
  for (var y = gap / 2; y < stage.height; y += gap) {
    for (var x = gap / 2; x < stage.width; x += gap) {
      var r = 1.05;
      var alpha = 0.16;
      if (since < 1.1) {
        // A ring of swelling dots travels out, fading as it goes.
        final d = (Offset(x, y) - c).distance;
        final wave = (1 - ((d - radius).abs() / 34)).clamp(0.0, 1.0);
        final fade = 1 - since / 1.1;
        r += 1.8 * wave * fade;
        alpha += 0.3 * wave * fade;
      }
      paint.color = ink.withValues(alpha: alpha * a);
      canvas.drawCircle(Offset(x, y), r, paint);
    }
  }
}

/// The shapes at [t]: moving from the formation they were in to the one
/// line [t] is in, nudged by words, bouncing on anchors. With [payoff] the
/// shapes make room round the phone when the product arrives.
void _field(
  Canvas canvas,
  Offset c,
  Offset half,
  Size stage,
  List<Color> palette,
  double t,
  LookBeats b,
  double a, {
  required bool payoff,
  int? hold,
}) {
  final n = _system.length;
  final unit = math.min(stage.width, stage.height) * 0.07;
  // The formation changes: at each line, and at the payoff.
  final changes = <(double, int)>[
    (b.intro, _enter),
    for (var k = 0; k < b.lines.length; k++) (b.lines[k].s, _formationOf(k)),
    if (payoff && b.payoff > b.intro) (b.payoff, _halo),
  ]..sort((x, y) => x.$1.compareTo(y.$1));
  var from = _enter, to = hold ?? _enter;
  var at = b.intro;
  for (final (time, formation)
      in hold == null ? changes : const <(double, int)>[]) {
    if (t < time) break;
    from = to;
    to = formation;
    at = time;
  }
  final words = b.wordStarts;
  final paint = Paint();
  for (var i = 0; i < n; i++) {
    final shape = _system[i];
    final u = Curves.easeOutBack.transform(
      ((t - at - 0.035 * i) / 0.8).clamp(0.0, 1.0),
    );
    final k = Curves.easeInOut.transform(
      ((t - at - 0.035 * i) / 0.8).clamp(0.0, 1.0),
    );
    final (p0, s0, r0) = _place(from, i, n);
    final (p1, s1, r1) = _place(to, i, n);
    final unitPos = Offset(
      p0.dx + (p1.dx - p0.dx) * u,
      p0.dy + (p1.dy - p0.dy) * u,
    );
    var size = (s0 + (s1 - s0) * k) * shape.size * unit;
    final turn = r0 + (r1 - r0) * k;
    // A drifting float, always.
    final w = t * 0.9 + shape.phase;
    var pos = Offset(
      c.dx + unitPos.dx * half.dx + math.sin(w) * unit * 0.12,
      c.dy + unitPos.dy * half.dy + math.cos(w * 0.8) * unit * 0.12,
    );
    // A word nudges a few shapes: a swell that rings out.
    var swell = 0.0;
    for (var j = 0; j < words.length; j++) {
      final d = t - words[j];
      if (d < 0 || d > 0.7) continue;
      if ((j * 3 + i) % 5 < 2) {
        swell += 0.22 * math.exp(-6 * d) * math.cos(16 * d);
      }
    }
    size *= 1 + swell.clamp(-0.3, 0.4);
    // An anchor sends every shape bouncing, each a beat behind the last.
    final d = b.sinceAnchor(t) - 0.03 * i;
    pos -= Offset(0, _hop(d) * half.dy * 0.2);
    final squash = _squash(d);
    final sx = 1 + 0.16 * squash, sy = 1 - 0.14 * squash;

    paint.color = palette[shape.colour % palette.length].withValues(alpha: a);
    canvas
      ..save()
      ..translate(pos.dx, pos.dy)
      ..rotate(turn)
      ..scale(sx, sy);
    _draw(
      canvas,
      shape.kind,
      size,
      paint,
      palette[shape.colour % palette.length].withValues(alpha: a),
    );
    canvas.restore();
  }
}

void _draw(Canvas canvas, _Kind kind, double size, Paint paint, Color color) {
  switch (kind) {
    case _Kind.dot:
      canvas.drawCircle(
        Offset.zero,
        size / 2,
        paint..style = PaintingStyle.fill,
      );
    case _Kind.ring:
      canvas.drawCircle(
        Offset.zero,
        size / 2 - size * 0.09,
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = size * 0.18,
      );
      paint.style = PaintingStyle.fill;
    case _Kind.tile:
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: size, height: size),
          Radius.circular(size * 0.24),
        ),
        paint..style = PaintingStyle.fill,
      );
    case _Kind.bar:
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: size * 2.4,
            height: size * 0.42,
          ),
          Radius.circular(size * 0.21),
        ),
        paint..style = PaintingStyle.fill,
      );
  }
}

/// Shape System's last card: the shapes ring the logo, popping in a beat
/// apart, the line arriving word by word under it, the address after.
Scene shapesEndCard(LookEndCard c) {
  final l = c.length;
  final stage = c.format.logical;
  final wide = !c.format.isTall;
  final t = c.look.tokens;
  final brand = c.brand;
  final logo = c.logo;
  final palette = [t.accent, t.ink, t.secondary, _hue(t.accent, -110)];
  final centre = Offset(stage.width / 2, stage.height * (wide ? 0.4 : 0.36));
  final half = Offset(
    stage.width * (wide ? 0.36 : 0.56),
    stage.height * (wide ? 0.4 : 0.3),
  );
  return Scene(
    name: 'end',
    length: l,
    camera: Camera.tracks(zoom: Track.from(0.99).to(l, 1.02, Ease.linear)),
    art: [
      FrameArt((canvas, size, time) {
        final s = secondsOf(time);
        // The ring forms over the first second, then turns slowly.
        _field(
          canvas,
          centre,
          half,
          size,
          palette,
          s,
          LookBeats.none,
          1,
          payoff: false,
          hold: _ring,
        );
      }),
    ],
    layers: [
      if (logo != null)
        Layer.timed(
          logo,
          size: c.logoSize * c.logoScale,
          position: Offset(
            stage.width * c.logoOffset.dx,
            stage.height * (c.logoOffset.dy - (wide ? 0.1 : 0.12)),
          ),
          motion: Motion(
            scale: Track.from(0.8).to(700.ms, 1, Ease.pop),
            opacity: Track.from(0).to(400.ms, 1, Ease.out),
          ),
        ),
    ],
    words: [
      if (c.line != null)
        Words(
          c.line!,
          at: 900.ms,
          reveal: Reveal.words,
          stagger: 80.ms,
          align: Alignment(0, wide ? 0.62 : 0.5),
          textAlign: TextAlign.center,
          maxWidth: 0.9,
          accent: t.ink,
          marker: true,
          markerColor: t.marker ?? t.accent,
          style: c.look.type.line(brand, wide ? 30 : 28, t.ink),
        ),
      if (c.url != null)
        Words(
          c.url!,
          at: 1.6.s,
          reveal: Reveal.fade,
          align: Alignment(0, wide ? 0.84 : 0.68),
          textAlign: TextAlign.center,
          style: brand.small(wide ? 15 : 14, t.ink.withValues(alpha: 0.7)),
        ),
    ],
  );
}
