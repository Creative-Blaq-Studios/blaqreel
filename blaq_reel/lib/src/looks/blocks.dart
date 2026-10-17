/// Colour Blocks, worn by a narrated reel.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:material_color_utilities/material_color_utilities.dart'
    show Hct;

import '../backdrop.dart';
import '../camera.dart';
import '../fonts.dart';
import '../layer.dart';
import '../motion.dart';
import '../packs/brand.dart';
import '../palette/derive.dart' show contrastRatio;
import '../scene.dart';
import '../time.dart';
import '../words.dart';
import 'look.dart';

/// Colour Blocks: bold flat colour (the brand's accent, then its two
/// companions in the app's palette, one to a chapter), organic blobs that melt slowly from one
/// shape to another, flat blocks the shape of a phone tipped behind the real
/// one, a giant chapter number bleeding off the corner, and the line in
/// Anton, a heavy condensed face the package bundles, in capitals. Made for
/// mobile apps. From HiBob's and Remanders' mobile films.
Look blocksLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF), black = Color(0xFF000000);
  Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  final palette = blocksPalette(brand);
  final dark = _dark(brand);
  final fg = dark ? brand.paper : brand.ink;
  final look = Look(
    info: lookInfo('blocks')!,
    tokens: LookTokens(
      ground: Backdrop(
        top: palette[0],
        bottom: palette[0],
        vignette: 0,
        light: !dark,
      ),
      ink: fg,
      accent: dark ? brand.ink : white,
      secondary: palette[1],
      // A solid block under the line in a tall frame.
      plate: dark ? mix(brand.ink, black, 0.35) : mix(brand.paper, white, 0.8),
      typeBox: fg,
      typeInk: palette[0],
      marker: dark
          ? black.withValues(alpha: 0.3)
          : mix(brand.paper, white, 0.8).withValues(alpha: 0.85),
    ),
    type: const LookType(
      display: antonFamily,
      weight: 400,
      upper: true,
      tracking: 0.01,
      height: 0.98,
      size: LookSizes(wide: 1.5, vertical: 1.42, square: 1.45, portrait: 1.4),
    ),
    device: LookDevice(
      body: mix(brand.ink, black, 0.2),
      shadow: 0.7,
      scale: ctx.tall ? 0.98 : 1.02,
      tilt: 0,
      turn: -4,
      roll: -1.5,
      sway: 2,
      period: 9,
    ),
    camera: const LookCamera(
      driftFrom: 0.99,
      driftTo: 1.03,
      focusZoom: 1.38,
      liftZoom: 1.2,
      liftHeight: 90,
      dim: 0.2,
    ),
    props: LookProps(
      behind: (canvas, stage, f) =>
          _blocks(canvas, stage, f, palette, fill: ctx.ground == null),
    ),
    end: (c) => blocksEndCard(c, palette),
  );
  final ground = ctx.ground;
  return ground == null ? look : look.onGround(ground, brand);
}

/// Whether the brand's type is paper-coloured on its field.
bool _dark(Brand brand) => readableField(brand).fg == brand.paper;

/// The three grounds Colour Blocks turns through, one to a chapter: the
/// accent (as [readableField] has it), then its two companions in the app's
/// palette (about 20° either side, never a far hue), at the accent's own
/// chroma and moved in tone until the type holds 4.5:1 on them.
List<Color> blocksPalette(Brand brand) {
  final (:field, :fg) = readableField(brand);
  final dark = fg == brand.paper;
  final f = Hct.fromInt(field.toARGB32());
  // A companion's hue at the field's chroma and tone, made lighter (or
  // darker, under pale type) until the type holds 4.5:1 on it.
  Color companion(Color c) {
    final hue = Hct.fromInt(c.toARGB32()).hue;
    var tone = f.tone;
    Color at(double t) => Color(Hct.from(hue, f.chroma, t).toInt());
    while (contrastRatio(fg.toARGB32(), at(tone).toARGB32()) < 4.6 &&
        tone > 3 &&
        tone < 97) {
      tone += dark ? -1 : 1;
    }
    return at(tone);
  }

  final companions = brand.palette.companions;
  return [field, companion(companions[1]), companion(companions[0])];
}

/// A closed smooth blob of about radius [r] round [c], its outline moving
/// with [t]; [seed] keeps two blobs from moving alike.
Path _blob(Offset c, double r, double t, int seed) {
  const n = 7;
  final pts = <Offset>[];
  for (var i = 0; i < n; i++) {
    final a = i / n * 2 * math.pi + math.sin(t * 0.05 + seed) * 0.4;
    final rr =
        r *
        (1 +
            0.17 * math.sin(t * 0.42 + i * 1.7 + seed * 2.3) +
            0.08 * math.sin(t * 0.77 + i * 2.9 + seed));
    pts.add(c + Offset(math.cos(a), math.sin(a)) * rr);
  }
  // A closed Catmull-Rom spline through them, as Béziers.
  final path = Path()..moveTo(pts[0].dx, pts[0].dy);
  for (var i = 0; i < n; i++) {
    final p0 = pts[(i - 1 + n) % n], p1 = pts[i];
    final p2 = pts[(i + 1) % n], p3 = pts[(i + 2) % n];
    final c1 = p1 + (p2 - p0) / 6, c2 = p2 - (p3 - p1) / 6;
    path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
  }
  return path..close();
}

/// The colour grounds ease between as the chapters turn: the colour of the
/// chapter [t] is in, and the index of the one it is easing from and to.
(Color, int, int, double) _ground(List<Color> palette, LookBeats b, double t) {
  var to = 0, from = 0;
  var at = double.negativeInfinity;
  for (var i = 0; i < b.steps.length; i++) {
    if (t < b.steps[i].s) break;
    from = to;
    to = i % palette.length;
    at = b.steps[i].s;
  }
  final u = Curves.easeInOutCubic.transform(((t - at) / 0.6).clamp(0.0, 1.0));
  return (Color.lerp(palette[from], palette[to], u)!, from, to, u);
}

/// The ground, the blobs, the phone-shaped blocks and the giant number.
///
/// With [fill] off (a spec gave its own ground) the colour field is left to
/// that ground and only the shapes are drawn.
void _blocks(
  Canvas canvas,
  Size stage,
  LookFrame f,
  List<Color> palette, {
  required bool fill,
}) {
  final t = f.t, a = f.strength;
  final tk = f.look.tokens;
  final (ground, from, to, u) = _ground(palette, f.beats, t);
  if (fill) {
    canvas.drawRect(
      Offset.zero & stage,
      Paint()..color = ground.withValues(alpha: a),
    );
  }
  final tall = stage.height > stage.width;
  final phone = f.phone;
  // Two grounds of the palette are not the one in force: those are blobs,
  // each easing between its colour in the chapter before and in this one.
  Color blobColour(int k) {
    Color pick(int g) => palette[(g + 1 + k) % palette.length];
    return Color.lerp(pick(from), pick(to), u)!;
  }

  final h = stage.height, w = stage.width;
  final blobs = <(Offset, double, Color, int)>[
    (
      Offset(tall ? w * 0.05 : w * 0.34, h * (tall ? 0.75 : 1.02)),
      h * (tall ? 0.34 : 0.62),
      blobColour(0),
      1,
    ),
    (
      phone.center + Offset(tall ? w * 0.28 : w * 0.14, -phone.height * 0.4),
      h * (tall ? 0.24 : 0.38),
      blobColour(1),
      2,
    ),
    (
      Offset(w * (tall ? 0.95 : 0.98), h * (tall ? 0.68 : 0.9)),
      h * (tall ? 0.15 : 0.24),
      Color.lerp(tk.ink, ground, 0.9)!,
      3,
    ),
  ];
  for (final (c, r, colour, seed) in blobs) {
    canvas.drawPath(
      _blob(
        c +
            Offset(
              math.sin(t * 0.18 + seed) * 10,
              math.cos(t * 0.13 + seed) * 8,
            ),
        r,
        t,
        seed,
      ),
      Paint()..color = colour.withValues(alpha: a),
    );
  }

  // The chapter's number, giant, in the corner: the old one drops away as
  // the new one rises.
  final step = f.beats.stepAt(t);
  if (step != null) {
    final pop = Curves.easeOutBack.transform(
      ((t - step.s) / 0.6).clamp(0.0, 1.0),
    );
    final number = TextPainter(
      text: TextSpan(
        text: '${step.n}',
        style: TextStyle(
          fontFamily: antonFamily,
          fontSize: h * (tall ? 0.34 : 0.8),
          height: 0.9,
          color: tk.ink.withValues(alpha: 0.15 * a * pop.clamp(0.0, 1.0)),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    number.paint(
      canvas,
      Offset(w - number.width - w * 0.012, h * 0.01 + (1 - pop) * h * 0.08),
    );
  }

  // Phone-shaped blocks tipped behind the phone: one a hard shadow, one a
  // colour of its own.
  void ghost(Offset shift, double turn, Color colour, double grow) {
    canvas
      ..save()
      ..translate(phone.center.dx + shift.dx, phone.center.dy + shift.dy)
      ..rotate(turn);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset.zero,
          width: phone.width * grow,
          height: phone.height * grow,
        ),
        Radius.circular(phone.width * 0.17),
      ),
      Paint()..color = colour.withValues(alpha: a),
    );
    canvas.restore();
  }

  final sway = math.sin(t * 0.7) * 0.012;
  ghost(
    Offset(-phone.width * 0.2, phone.height * 0.04),
    -0.14 + sway,
    tk.plate.withValues(alpha: 1),
    1.0,
  );
  ghost(
    Offset(phone.width * 0.13, phone.height * 0.035),
    0.06 - sway,
    Color.lerp(tk.ink, ground, 0.12)!,
    1.0,
  );
}

/// Colour Blocks' last card: the accent field with a blob, the logo popping
/// in, the line in capitals, the address after.
Scene blocksEndCard(LookEndCard c, List<Color> palette) {
  final l = c.length;
  final stage = c.format.logical;
  final wide = !c.format.isTall;
  final t = c.look.tokens;
  final brand = c.brand;
  final logo = c.logo;
  return Scene(
    name: 'end',
    length: l,
    camera: Camera.tracks(zoom: Track.from(0.98).to(l, 1.03, Ease.linear)),
    art: [
      FrameArt((canvas, size, time) {
        final s = secondsOf(time);
        final grow = Curves.easeOutBack.transform((s / 0.9).clamp(0.0, 1.0));
        final path = _blob(
          Offset(
            size.width * (wide ? 0.5 : 0.5),
            size.height * (wide ? 0.46 : 0.42),
          ),
          size.height * (wide ? 0.62 : 0.34) * grow.clamp(0.0, 1.2),
          s + 3,
          4,
        );
        canvas.drawPath(path, Paint()..color = palette[1]);
        canvas.drawPath(
          _blob(
            Offset(
              size.width * (wide ? 0.12 : 0.1),
              size.height * (wide ? 0.95 : 0.9),
            ),
            size.height * (wide ? 0.3 : 0.18) * grow.clamp(0.0, 1.2),
            s,
            5,
          ),
          Paint()..color = palette[2],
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
          c.line!.toUpperCase(),
          at: 900.ms,
          reveal: Reveal.words,
          stagger: 90.ms,
          align: Alignment(0, wide ? 0.42 : 0.36),
          textAlign: TextAlign.center,
          maxWidth: 0.9,
          accent: t.ink,
          marker: true,
          markerColor: t.marker ?? t.accent,
          style: c.look.type.line(brand, wide ? 40 : 38, t.ink),
        ),
      if (c.url != null)
        Words(
          c.url!,
          at: 1.7.s,
          reveal: Reveal.fade,
          align: Alignment(0, wide ? 0.7 : 0.56),
          textAlign: TextAlign.center,
          style: brand.small(
            wide ? 15 : 14,
            t.ink.withValues(alpha: 0.8),
            weight: 700,
          ),
        ),
    ],
  );
}
