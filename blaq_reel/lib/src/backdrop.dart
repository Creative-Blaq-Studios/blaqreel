import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'ground.dart';
import 'time.dart';

/// A soft light on the backdrop that drifts slowly.
class Glow {
  /// Its colour at the centre.
  final Color color;

  /// Where its centre rests.
  final Alignment center;

  /// Its radius, as a fraction of the stage's longer side.
  final double radius;

  /// How far it wanders from [center], in alignment units.
  final Offset drift;

  /// Seconds per wander.
  final double period;

  /// Its strength over time, 0 to 1.
  final Track? strength;

  /// A glow.
  const Glow(
    this.color, {
    this.center = Alignment.center,
    this.radius = 0.6,
    this.drift = const Offset(0.08, 0.05),
    this.period = 9,
    this.strength,
  });
}

/// What the world sits on: a vertical gradient from [top] to [bottom], glows
/// over it, and a vignette at the edges.
class Backdrop {
  /// The colour at the top.
  final Color top;

  /// The colour at the bottom.
  final Color bottom;

  /// Soft lights, drawn in order.
  final List<Glow> glows;

  /// How dark the corners go, 0 to 1.
  final double vignette;

  /// A floor the wall curves into, in this colour: a photo studio's sweep.
  final Color? floor;

  /// How it moves: a pattern drawn over the gradient in place of [glows].
  final GroundMotion? motion;

  /// Whether it is light, so words on it go dark; null leaves it to the
  /// pack's look.
  final bool? light;

  /// A picture over the gradient, filling the frame and pushing in slowly:
  /// a generated or photographed background. Relative to the app's folder.
  final String? image;

  /// How much the picture is darkened (or, on a light ground, lightened),
  /// 0 to 1, so screens and words stand clear of it.
  final double imageDim;

  /// A gradient of more than two colours, or at an angle: its colours, at
  /// [stops] (fractions along it, one each; null spaces them evenly), at
  /// [angle]. Null draws [top] to [bottom].
  final List<Color>? colors;

  /// Where each of [colors] sits along the gradient, 0 to 1.
  final List<double>? stops;

  /// The gradient's direction in degrees, as CSS writes it: 180 runs top to
  /// bottom, 90 left to right.
  final double angle;

  /// Grounds this one hands over to later, in time order, each crossfading
  /// or wiping in: a narrated reel changing look. Their own [changes] and
  /// [image] are not drawn.
  final List<GroundChange> changes;

  /// A backdrop.
  const Backdrop({
    required this.top,
    required this.bottom,
    this.glows = const [],
    this.vignette = 0.35,
    this.floor,
    this.motion,
    this.light,
    this.image,
    this.imageDim = 0,
    this.colors,
    this.stops,
    this.angle = 180,
    this.changes = const [],
  });

  /// [first], handing over to each later ground in [then] at its time, over
  /// [fade] centred on it. With nothing in [then], [first] itself.
  ///
  /// Grounds alike in lightness crossfade. Given [wipeFrom] (a point in
  /// fractions of the frame, such as the phone's centre), a light ground
  /// and a dark one never do, since half of each is a flat grey: the new
  /// ground grows from that point in a soft-edged circle until it fills the
  /// frame, over [wipe] centred on its time.
  factory Backdrop.sequence(
    Backdrop first,
    List<(Duration, Backdrop)> then, {
    Duration fade = const Duration(milliseconds: 500),
    Offset? wipeFrom,
    Duration wipe = const Duration(milliseconds: 640),
  }) {
    if (then.isEmpty) return first;
    var last = first;
    final changes = <GroundChange>[];
    for (final (at, b) in then) {
      final wipes = wipeFrom != null && unlike(last, b);
      changes.add(
        GroundChange(
          at,
          b,
          fade: wipes ? wipe : fade,
          wipeFrom: wipes ? wipeFrom : null,
        ),
      );
      last = b;
    }
    return Backdrop(
      top: first.top,
      bottom: first.bottom,
      glows: first.glows,
      vignette: first.vignette,
      floor: first.floor,
      motion: first.motion,
      light: first.light,
      image: first.image,
      imageDim: first.imageDim,
      colors: first.colors,
      stops: first.stops,
      angle: first.angle,
      changes: changes,
    );
  }

  /// Its colour on average: the middle of its gradient, or of all its
  /// [colors].
  Color get mid {
    final cs = colors;
    if (cs == null || cs.length < 2) return Color.lerp(top, bottom, 0.5)!;
    double avg(double Function(Color) f) =>
        cs.map(f).reduce((a, b) => a + b) / cs.length;
    return Color.from(
      alpha: 1,
      red: avg((c) => c.r),
      green: avg((c) => c.g),
      blue: avg((c) => c.b),
    );
  }

  /// Whether [a] and [b] differ in lightness so much that a crossfade
  /// between them would pass through grey: their middles stand 3:1 apart.
  static bool unlike(Backdrop a, Backdrop b) {
    final x = a.mid.computeLuminance(), y = b.mid.computeLuminance();
    return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05) >= 3;
  }

  /// A plain [base] with one [glow] of light behind the middle.
  factory Backdrop.glow(Color base, Color glow, {double strength = 0.35}) =>
      Backdrop(
        top: base,
        bottom: Color.lerp(base, const Color(0xFF000000), 0.35)!,
        glows: [
          Glow(
            glow.withValues(alpha: strength),
            center: const Alignment(0.1, -0.2),
            radius: 0.65,
          ),
        ],
      );
}

/// A ground a [Backdrop] hands over to at [at], over [fade] centred on it:
/// a crossfade, or with [wipeFrom] a wipe.
class GroundChange {
  /// When the new ground is half in, on the reel's clock.
  final Duration at;

  /// The new ground.
  final Backdrop to;

  /// How long the change takes.
  final Duration fade;

  /// Where a wipe grows from, in fractions of the frame; null crossfades.
  final Offset? wipeFrom;

  /// A change of ground.
  const GroundChange(
    this.at,
    this.to, {
    this.fade = const Duration(milliseconds: 500),
    this.wipeFrom,
  });
}

/// Slow coloured blobs drifting over [base]: the Kinetic Launch look on a
/// light ground, or the Dark Glow look on a dark one.
Backdrop blobs(Color base, List<Color> colors, {double strength = 0.45}) {
  const spots = [
    Alignment(-0.7, -0.6),
    Alignment(0.75, -0.2),
    Alignment(-0.4, 0.7),
    Alignment(0.6, 0.8),
  ];
  return Backdrop(
    top: base,
    bottom: Color.lerp(base, const Color(0xFF000000), 0.12)!,
    vignette: 0.15,
    glows: [
      for (var i = 0; i < colors.length; i++)
        Glow(
          colors[i].withValues(alpha: strength),
          center: spots[i % spots.length],
          radius: 0.55,
          drift: const Offset(0.15, 0.1),
          period: 7.0 + i * 2.3,
        ),
    ],
  );
}

/// Paints a [Backdrop] at a moment.
class BackdropPainter extends CustomPainter {
  /// The backdrop.
  final Backdrop backdrop;

  /// The moment.
  final Duration t;

  /// A painter.
  const BackdropPainter(this.backdrop, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    _grounds(canvas, size);
    // Grain on the ground, drawn in the frame from a hash of each pixel (and
    // the moment), so a still has the grain its frame in the video has: a
    // still dither always, against banding, and film grain that moves when
    // the reel's ground asks for it.
    paintGrain(canvas, size, 0, 0.012);
    final grain = backdrop.motion?.grain ?? 0;
    if (grain > 0) paintGrain(canvas, size, secondsOf(t) + 1, grain * 0.06);
  }

  void _grounds(Canvas canvas, Size size) {
    final changes = backdrop.changes;
    if (changes.isEmpty) return _paint(canvas, size, backdrop);
    // The ground in force and the one before it, crossfading.
    var from = backdrop;
    for (final c in changes) {
      final half = c.fade ~/ 2;
      if (t < c.at - half) break;
      final p = progress(t, c.at - half, c.at + half, curve: Ease.inOut);
      if (p >= 1) {
        from = c.to;
        continue;
      }
      _paint(canvas, size, from);
      final origin = c.wipeFrom;
      if (origin == null) {
        canvas.saveLayer(
          Offset.zero & size,
          Paint()..color = Color.fromRGBO(0, 0, 0, p),
        );
        _paint(canvas, size, c.to);
        canvas.restore();
        return;
      }
      _wipe(canvas, size, c.to, origin, p);
      return;
    }
    _paint(canvas, size, from);
  }

  /// [to] grown [p] of the way from [origin] (fractions of the frame) in a
  /// circle with a soft edge, until it covers the farthest corner.
  void _wipe(Canvas canvas, Size size, Backdrop to, Offset origin, double p) {
    final rect = Offset.zero & size;
    final c = Offset(origin.dx * size.width, origin.dy * size.height);
    final soft = size.shortestSide * 0.22;
    final far = [
      rect.topLeft,
      rect.topRight,
      rect.bottomLeft,
      rect.bottomRight,
    ].map((k) => (k - c).distance).reduce(math.max);
    final r = (far + soft) * p;
    if (r <= 0) return;
    canvas.saveLayer(rect, Paint());
    _paint(canvas, size, to);
    // Keep only the circle: solid inside, fading out over its edge.
    final inner = math.max(0.0, (r - soft) / r);
    canvas
      ..drawRect(
        rect,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = RadialGradient(
            colors: const [Color(0xFF000000), Color(0x00000000)],
            stops: [inner, 1],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      )
      ..restore();
  }

  void _paint(Canvas canvas, Size size, Backdrop backdrop) {
    final rect = Offset.zero & size;
    final cs = backdrop.colors;
    // Its direction, as CSS turns it: 0° up, 90° right, 180° down.
    final a = backdrop.angle * math.pi / 180;
    final dir = Alignment(math.sin(a), -math.cos(a));
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: cs == null ? Alignment.topCenter : -dir,
          end: cs == null ? Alignment.bottomCenter : dir,
          colors: cs == null || cs.length < 2
              ? [backdrop.top, backdrop.bottom]
              : cs,
          stops: cs != null && cs.length >= 2 ? backdrop.stops : null,
        ).createShader(rect),
    );

    final floor = backdrop.floor;
    if (floor != null) {
      // The wall meets the floor in a soft curve two-thirds of the way down.
      final horizon = size.height * 0.6;
      canvas.drawRect(
        Rect.fromLTRB(0, horizon - size.height * 0.12, size.width, size.height),
        Paint()
          ..shader =
              LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [floor.withValues(alpha: 0), floor, floor],
                stops: const [0, 0.35, 1],
              ).createShader(
                Rect.fromLTRB(
                  0,
                  horizon - size.height * 0.12,
                  size.width,
                  size.height,
                ),
              ),
      );
    }

    final seconds = secondsOf(t);
    final motion = backdrop.motion;
    if (motion != null) {
      paintGround(
        canvas,
        size,
        seconds * motion.speed,
        motion,
        backdrop.top,
        backdrop.bottom,
      );
      // A soft pulse of the first colour on every beat.
      final bpm = motion.bpm;
      if (bpm != null && bpm > 0) {
        final pulse = math.pow(
          math.max(0, math.cos(2 * math.pi * seconds * bpm / 60)),
          8,
        );
        canvas.drawRect(
          rect,
          Paint()..color = motion.colours.first.withValues(alpha: 0.12 * pulse),
        );
      }
    }
    final longest = math.max(size.width, size.height);
    for (final glow in motion == null ? backdrop.glows : const <Glow>[]) {
      final phase = 2 * math.pi * seconds / glow.period;
      final c = Alignment(
        glow.center.x + glow.drift.dx * math.sin(phase),
        glow.center.y + glow.drift.dy * math.cos(phase * 0.8),
      ).withinRect(rect);
      final strength = glow.strength?.at(t) ?? 1;
      final r = glow.radius * longest;
      final color = glow.color.withValues(alpha: glow.color.a * strength);
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
            stops: const [0, 1],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }

    if (backdrop.vignette > 0) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            radius: 0.9,
            colors: [
              const Color(0x00000000),
              Color.fromRGBO(0, 0, 0, backdrop.vignette),
            ],
            stops: const [0.55, 1],
          ).createShader(rect),
      );
    }
  }

  @override
  bool shouldRepaint(BackdropPainter old) =>
      old.t != t || old.backdrop != backdrop;
}
