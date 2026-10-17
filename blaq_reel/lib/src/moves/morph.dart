import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../camera.dart';
import '../layer.dart';
import '../motion.dart';
import '../scene.dart';
import '../time.dart';

/// The shape a phone passes through when a screen arrives by morph.
enum MorphForm {
  /// A circle (the default).
  circle,

  /// A four-pointed star with a soft glow, turning as it forms.
  star,
}

/// One change of shape of a narrated reel's phone: a `go` by morph (the
/// phone floods with the accent, shrinks through a rounded square into a
/// circle and opens out again as the next screen), or the fold into the
/// end card's logo (it floods, folds into a rounded square and flies to
/// where the logo will be).
class PhoneMorph {
  /// When it starts, on the scene's clock.
  final Duration at;

  /// How long it takes.
  final Duration length;

  /// Whether it folds into the end card rather than opening out again.
  final bool end;

  /// For [end]: where the phone's centre ends up, moved from where it was,
  /// in world units.
  final Offset to;

  /// For [end]: the phone's scale when it gets there.
  final double scale;

  /// For [end]: the height of the shape it folds into over its width: the
  /// end card logo's box (1 for a square mark).
  final double aspect;

  /// The shape's colour (the accent of the look in force); null for the
  /// painter's own.
  final Color? color;

  /// What a `go` passes through; the end card's fold ignores it.
  final MorphForm form;

  /// A morph.
  const PhoneMorph({
    required this.at,
    required this.length,
    this.end = false,
    this.to = Offset.zero,
    this.scale = 1,
    this.aspect = 1,
    this.color,
    this.form = MorphForm.circle,
  });

  /// How far through it [t] is, unclamped.
  double _u(Duration t) =>
      (t - at).inMicroseconds / math.max(1, length.inMicroseconds);

  /// When the accent has covered the phone, and the screens can go.
  Duration get covered => at + length * (end ? 0.24 : 0.22);

  /// When it has opened out far enough for the next screen to show under
  /// the accent; never, for [end].
  Duration get opened => at + length * 0.78;

  /// The side of the circle a `go` passes through, and the width of the
  /// logo's box the end card's fold makes, as a fraction of the phone's
  /// width.
  static const circle = 0.42, square = 0.4;
}

/// The phone's moves through its morphs: one scale and one shift that the
/// body, every screen, the status bar and the shape all share, so they stay
/// together.
class PhoneMoves {
  /// The morphs, in time order.
  final List<PhoneMorph> morphs;

  final List<({Duration at, double s, Offset d, Curve ease})> _keys;

  /// The moves through [morphs].
  PhoneMoves(this.morphs) : _keys = _build(morphs);

  static List<({Duration at, double s, Offset d, Curve ease})> _build(
    List<PhoneMorph> morphs,
  ) {
    final keys = <({Duration at, double s, Offset d, Curve ease})>[
      (at: Duration.zero, s: 1, d: Offset.zero, ease: Ease.linear),
    ];
    for (final m in morphs) {
      final l = m.length;
      if (m.end) {
        keys
          ..add((at: m.at, s: 1, d: Offset.zero, ease: Ease.linear))
          ..add((
            at: m.at + l * 0.18,
            s: 0.94,
            d: Offset.zero,
            ease: Ease.inOut,
          ))
          ..add((at: m.at + l, s: m.scale, d: m.to, ease: Ease.inOut));
      } else {
        keys
          ..add((at: m.at, s: 1, d: Offset.zero, ease: Ease.linear))
          ..add((
            at: m.covered,
            s: 0.88,
            d: Offset.zero,
            ease: const Cubic(0.5, 0, 0.75, 0.4),
          ))
          ..add((at: m.opened, s: 0.88, d: Offset.zero, ease: Ease.linear))
          ..add((at: m.at + l, s: 1, d: Offset.zero, ease: Ease.out));
      }
    }
    return keys;
  }

  /// The motion of a part of the phone whose centre sits [at] from the
  /// phone's (the status bar sits above it), with its own [opacity] and
  /// [scale] (a screen zooming through): it scales about the phone's
  /// centre, not its own.
  Motion motion({Offset at = Offset.zero, Track? opacity, Track? scale}) {
    final own = Track([
      for (final k in _keys) Keyframe(k.at, k.s, ease: k.ease),
    ]);
    return Motion(
      scale: scale == null ? own : times(own, scale),
      x: Track([
        for (final k in _keys)
          Keyframe(k.at, at.dx * (k.s - 1) + k.d.dx, ease: k.ease),
      ]),
      y: Track([
        for (final k in _keys)
          Keyframe(k.at, at.dy * (k.s - 1) + k.d.dy, ease: k.ease),
      ]),
      opacity: opacity,
    );
  }

  /// [a] times [b], keyed wherever either is: exact while only one of them
  /// changes at a time, as a morph and a zoom through never overlap.
  static Track times(Track a, Track b) {
    final at = {
      for (final k in a.keys) k.at,
      for (final k in b.keys) k.at,
    }.toList()..sort();
    Curve easeAt(Duration t) {
      for (final k in [...b.keys, ...a.keys]) {
        if (k.at == t) return k.ease;
      }
      return Ease.linear;
    }

    return Track([
      for (final t in at) Keyframe(t, a.at(t) * b.at(t), ease: easeAt(t)),
    ]);
  }

  /// Shown, except while a morph has the phone covered: from [PhoneMorph.covered]
  /// until it has opened out again (or for good, at the end).
  Track shown() {
    final keys = [const Keyframe(Duration.zero, 1, ease: Ease.linear)];
    for (final m in morphs) {
      keys
        ..add(Keyframe(m.covered - 1.ms, 1, ease: Ease.linear))
        ..add(Keyframe(m.covered, 0, ease: Ease.linear));
      if (!m.end) {
        keys
          ..add(Keyframe(m.opened - 1.ms, 0, ease: Ease.linear))
          ..add(Keyframe(m.opened, 1, ease: Ease.linear));
      }
    }
    return Track(keys);
  }
}

/// The shape a phone morphs through, drawn over it in the phone's own box
/// (its body): see [PhoneMorph].
class MorphShape extends StatelessWidget {
  /// The morphs.
  final List<PhoneMorph> morphs;

  /// The moment.
  final Duration t;

  /// The shape's colour: the accent.
  final Color color;

  /// The phone body's corner radius, the shape's at the start.
  final double radius;

  /// A shape.
  const MorphShape({
    super.key,
    required this.morphs,
    required this.t,
    required this.color,
    required this.radius,
  });

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: MorphPainter(morphs, t, color, radius));
}

/// Paints the shape of the morph under way at a moment, or nothing.
class MorphPainter extends CustomPainter {
  /// The morphs.
  final List<PhoneMorph> morphs;

  /// The moment.
  final Duration t;

  /// The shape's colour.
  final Color color;

  /// The body's corner radius.
  final double radius;

  /// A painter.
  const MorphPainter(this.morphs, this.t, this.color, this.radius);

  static double _span(double u, double a, double b) =>
      ((u - a) / (b - a)).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    PhoneMorph? m;
    for (final x in morphs) {
      final u = x._u(t);
      if (u >= 0 && (u <= 1 || x.end)) m = x;
    }
    if (m == null) return;
    final u = m._u(t);
    final c = size.center(Offset.zero);
    final full = Offset.zero & size;
    double alpha;
    // How far the body's outline has gone toward the target shape.
    double v;
    double target, targetH;
    double roundness;
    if (m.end) {
      alpha = Ease.out.transform(_span(u, 0, 0.24));
      v = Ease.inOut.transform(_span(u, 0.2, 0.8));
      target = size.width * PhoneMorph.square;
      targetH = target * m.aspect;
      roundness = 0.28;
    } else {
      final down = _span(u, 0.22, 0.5), up = _span(u, 0.5, 0.78);
      alpha =
          Ease.out.transform(_span(u, 0, 0.22)) *
          (1 - Ease.inOut.transform(_span(u, 0.78, 1)));
      v = u <= 0.5 ? Ease.inOut.transform(down) : 1 - Ease.inOut.transform(up);
      target = size.width * PhoneMorph.circle;
      targetH = target;
      roundness = 0.5;
    }
    if (alpha <= 0) return;
    // The height gives way first, so a tall phone passes through a rounded
    // square on its way to the shape.
    final vh = 1 - math.pow(1 - v, 1.7).toDouble();
    final w = full.width + (target - full.width) * v;
    final h = full.height + (targetH - full.height) * vh;
    final side = math.min(w, h);
    final r0 = radius / (full.width / 2);
    final r = side / 2 * (r0 + (roundness * 2 - r0) * v * v);
    final rect = Rect.fromCenter(center: c, width: w, height: h);
    final shape = RSuperellipse.fromRectAndRadius(rect, Radius.circular(r));
    // A soft shadow, as the phone's own, coming as the phone's goes.
    for (final (dy, blur, a) in const [(26.0, 60.0, 0.22), (7.0, 16.0, 0.14)]) {
      canvas.drawRSuperellipse(
        shape.shift(Offset(0, dy * (0.4 + 0.6 * (1 - v)))),
        Paint()
          ..color = const Color(0xFF17181A).withValues(alpha: a * alpha)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur * 0.577 + 0.5),
      );
    }
    final color = m.color ?? this.color;
    final hsl = HSLColor.fromColor(color);
    // A star forms out of the rounded shape as it narrows, holds through
    // the middle, and gives way to it again as it opens out.
    final star = m.end || m.form != MorphForm.star
        ? 0.0
        : Ease.inOut.transform(_span(u, 0.26, 0.42)) *
              (1 - Ease.inOut.transform(_span(u, 0.6, 0.74)));
    Color tone(double dl, [double a = 1]) => hsl
        .withLightness((hsl.lightness + dl).clamp(0.0, 1.0))
        .toColor()
        .withValues(alpha: color.a * alpha * a);
    Paint fill(Rect r, double a) => Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [tone(0.06, a), tone(-0.05, a)],
      ).createShader(r);
    if (star < 1) {
      canvas.drawRSuperellipse(shape, fill(rect, 1 - star));
      // A thin light edge, so it reads as an object rather than a hole.
      canvas.drawRSuperellipse(
        shape.deflate(0.75),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color(
            0xFFFFFFFF,
          ).withValues(alpha: 0.22 * alpha * (1 - star)),
      );
    }
    if (star > 0) {
      // Larger than the circle, its points reaching past it, turning a
      // quarter as it forms.
      // Its points reach past the shape it grew from, and it turns a
      // quarter on its way through.
      final path = starPath(
        c,
        math.min(side * 0.62, size.width * 0.42),
        turn: (u - 0.5) * math.pi / 2,
      );
      canvas
        ..drawPath(
          path,
          Paint()
            ..color = tone(0.12, 0.55 * star)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, side * 0.12),
        )
        ..drawPath(path, fill(rect, star));
    }
  }

  /// A four-pointed star centred on [c], [radius] to each point, its sides
  /// curving in: the sparkle a morph can pass through.
  static Path starPath(Offset c, double radius, {double turn = 0}) {
    final path = Path();
    for (var i = 0; i < 4; i++) {
      final a = turn + i * math.pi / 2 - math.pi / 2;
      final b = a + math.pi / 2;
      final tip = c + Offset(math.cos(a), math.sin(a)) * radius;
      final next = c + Offset(math.cos(b), math.sin(b)) * radius;
      final mid =
          c +
          Offset(math.cos(a + math.pi / 4), math.sin(a + math.pi / 4)) *
              radius *
              0.16;
      if (i == 0) path.moveTo(tip.dx, tip.dy);
      path.quadraticBezierTo(mid.dx, mid.dy, next.dx, next.dy);
    }
    return path..close();
  }

  @override
  bool shouldRepaint(MorphPainter old) =>
      old.t != t || old.color != color || old.morphs != morphs;
}

/// The rounded box the phone folds into (the end card logo's own box),
/// drawn over the logo and crossfading into it: [shown] of it.
class MarkShape extends StatelessWidget {
  /// The colour: the accent.
  final Color color;

  /// How much of it shows, 0 to 1.
  final double shown;

  /// A mark.
  const MarkShape({super.key, required this.color, required this.shown});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _MarkPainter(color, shown));
}

class _MarkPainter extends CustomPainter {
  final Color color;
  final double shown;

  const _MarkPainter(this.color, this.shown);

  @override
  void paint(Canvas canvas, Size size) {
    if (shown <= 0) return;
    final rect = Offset.zero & size;
    final shape = RSuperellipse.fromRectAndRadius(
      rect,
      Radius.circular(math.min(size.width, size.height) * 0.28),
    );
    final hsl = HSLColor.fromColor(color);
    Color tone(double dl) => hsl
        .withLightness((hsl.lightness + dl).clamp(0.0, 1.0))
        .toColor()
        .withValues(alpha: color.a * shown);
    canvas
      ..drawRSuperellipse(
        shape,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [tone(0.06), tone(-0.05)],
          ).createShader(rect),
      )
      ..drawRSuperellipse(
        shape.deflate(0.75),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.22 * shown),
      );
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.shown != shown || old.color != color;
}

/// The end card's logo: the last layer of [card] built from its clock.
Layer? endLogo(Scene card) {
  for (final l in card.layers.reversed) {
    if (l.builder != null) return l;
  }
  return null;
}

/// The fold of a narrated reel's phone into [card]'s logo: starting at [at]
/// on the voice's clock, over [length], landing when the card's own clock
/// reads [settle]. [body] is the voice's camera when it lands, [phone] the
/// phone body's size, [stage] the frame's, [color] the shape's. With no
/// logo, it lands small in the middle of the frame.
PhoneMorph foldInto(
  Scene card, {
  required Duration at,
  required Duration length,
  required Duration settle,
  required CameraPose body,
  required Size phone,
  required Size stage,
  Color? color,
}) {
  final logo = endLogo(card);
  final pose = card.camera.at(settle);
  final box = logo?.size ?? const Size(90, 90);
  final centre = stage.center(Offset.zero);
  final spot = logo == null
      ? centre
      : centre + pose.pan + logo.position * pose.zoom;
  final wide = box.width * (logo == null ? 1 : pose.zoom);
  return PhoneMorph(
    at: at,
    length: length,
    end: true,
    to: (spot - centre - body.pan) / body.zoom,
    scale: wide / (PhoneMorph.square * phone.width * body.zoom),
    aspect: box.height / math.max(1, box.width),
    color: color,
  );
}

/// [card] with its logo arriving from the fold: the rounded box the phone
/// became sits on the logo's place from [settle] on the card's
/// clock (as the voice's stretch leaves), then opens a little and fades as
/// the logo itself fades and grows into place.
Scene foldedCard(Scene card, {required Duration settle, required Color color}) {
  final logo = endLogo(card);
  final layers = [
    for (final l in card.layers)
      if (identical(l, logo))
        Layer.timed(
          l.builder!,
          size: l.size,
          position: l.position,
          motion: Motion(
            opacity: Track.from(
              0,
            ).hold(settle + 40.ms).to(settle + 380.ms, 1, Ease.out),
            scale: Track.from(
              0.9,
            ).hold(settle + 40.ms).to(settle + 520.ms, 1, Ease.out),
          ),
        )
      else
        l,
    Layer.timed(
      (t) => MarkShape(
        color: color,
        shown: t < settle
            ? 0
            : 1 -
                  progress(
                    t,
                    settle + 60.ms,
                    settle + 420.ms,
                    curve: Ease.inOut,
                  ),
      ),
      size: logo?.size ?? const Size(90, 90),
      position: logo?.position ?? Offset.zero,
      motion: Motion(
        scale: Track.from(1).hold(settle).to(settle + 420.ms, 1.08, Ease.out),
      ),
    ),
  ];
  return Scene(
    name: card.name,
    length: card.length,
    camera: card.camera,
    layers: layers,
    words: card.words,
    media: card.media,
    cues: card.cues,
  );
}
