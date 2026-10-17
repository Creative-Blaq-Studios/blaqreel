/// Brand Tilt, worn by a narrated reel.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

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

/// Brand Tilt: a flat field of the brand's accent, the phone leaning and
/// swinging in deep perspective on it, a numbered list of the steps beside
/// the phone (a stepper along the top in a tall frame) with the current one
/// lit, and small props sliding across between steps: a coin as a chapter
/// turns, a card as the screen changes. From Chime's films.
Look tiltLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF), black = Color(0xFF000000);
  Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  // The type is whichever of the brand's ink and paper reads on the field.
  final (:field, :fg) = readableField(brand);
  final dark = fg == brand.ink;
  final look = Look(
    info: lookInfo('tilt')!,
    tokens: LookTokens(
      ground: Backdrop(top: field, bottom: field, vignette: 0, light: dark),
      ink: fg,
      accent: dark ? white : brand.accent,
      secondary: dark ? white : mix(brand.ink, black, 0.2),
      plate: dark
          ? mix(brand.paper, white, 0.7).withValues(alpha: 0.96)
          : mix(brand.ink, black, 0.3).withValues(alpha: 0.96),
      typeBox: fg,
      typeInk: field,
      // A highlighter band: pale on a field with dark type, a deeper shade
      // of it under pale type.
      marker: dark
          ? white.withValues(alpha: 0.62)
          : black.withValues(alpha: 0.28),
    ),
    type: const LookType(
      weight: 900,
      tracking: -0.04,
      height: 1.02,
      size: LookSizes(wide: 1.12, vertical: 1.08, square: 1.1, portrait: 1.08),
      label: false,
    ),
    device: LookDevice(
      body: mix(brand.ink, black, 0.25),
      shadow: 1.7,
      scale: ctx.tall ? 0.94 : 1.04,
      tilt: 11,
      turn: -21,
      roll: -3,
      sway: 5,
      period: 12,
    ),
    camera: const LookCamera(
      driftFrom: 0.98,
      driftTo: 1.05,
      focusZoom: 1.24,
      liftZoom: 1.12,
      liftHeight: 110,
      dim: 0.2,
      distance: 760,
    ),
    props: LookProps(
      behind: (canvas, stage, f) => _field(canvas, stage, f, brand),
      front: (canvas, stage, f) => _slides(canvas, stage, f),
      keep: (stage, phone) => [
        // The column of steps beside the phone, or the stepper along the
        // top of a tall frame.
        if (stage.height > stage.width)
          Rect.fromLTWH(0, 0, stage.width, stage.height * 0.07)
        else
          Rect.fromLTRB(
            stage.width * 0.835 - 16,
            stage.height * 0.12,
            stage.width,
            stage.height * 0.88,
          ),
      ],
    ),
    end: tiltEndCard,
  );
  final ground = ctx.ground;
  return ground == null ? look : look.onGround(ground, brand);
}

/// A soft disc and a ring behind the phone, and the list of steps.
void _field(Canvas canvas, Size stage, LookFrame f, Brand brand) {
  final t = f.t;
  final tk = f.look.tokens;
  final a = f.strength;
  final phone = f.phone;
  final tall = stage.height > stage.width;
  // Slowly drifting, like the phone's sway.
  final drift = Offset(math.sin(t / 5.5) * 8, math.cos(t / 7) * 6);
  final c = phone.center + drift + Offset(tall ? 0 : stage.width * 0.04, 0);
  final r = phone.height * (tall ? 0.6 : 0.5);
  canvas.drawCircle(c, r, Paint()..color = tk.ink.withValues(alpha: 0.07 * a));
  canvas.drawCircle(
    c,
    r * 1.17,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.5, stage.width * 0.003)
      ..color = tk.ink.withValues(alpha: 0.2 * a),
  );
  final steps = f.beats.steps;
  if (steps.isEmpty) return;
  if (tall) {
    _stepper(canvas, stage, f, brand);
  } else {
    _rail(canvas, stage, f, brand);
  }
}

TextPainter _words(String s, TextStyle style) => TextPainter(
  text: TextSpan(text: s, style: style),
  textDirection: TextDirection.ltr,
)..layout();

/// How lit step [i] is at [t]: 1 while it is the current one, easing in as
/// it starts and out as the next does.
double _lit(LookBeats b, int i, double t) {
  final step = b.steps[i];
  final into = Curves.easeOutBack.transform(
    ((t - step.s) / 0.55).clamp(0.0, 1.0),
  );
  final out = i + 1 < b.steps.length
      ? ((t - b.steps[i + 1].s) / 0.3).clamp(0.0, 1.0)
      : 0.0;
  return (into * (1 - out)).clamp(0.0, 1.2);
}

/// The steps as a column of numbered discs beside the phone, a line through
/// them, the current disc filled and swelling and its name beside it.
void _rail(Canvas canvas, Size stage, LookFrame f, Brand brand) {
  final b = f.beats, tk = f.look.tokens, t = f.t, a = f.strength;
  final n = b.steps.length;
  final gap = math.min(stage.height * 0.15, 54.0);
  final x = stage.width * 0.835;
  final top = stage.height / 2 - gap * (n - 1) / 2;
  final line = Paint()
    ..color = tk.ink.withValues(alpha: 0.28 * a)
    ..strokeWidth = 2;
  canvas.drawLine(Offset(x, top), Offset(x, top + gap * (n - 1)), line);
  final field = tk.ground.top;
  for (var i = 0; i < n; i++) {
    final lit = _lit(b, i, t);
    final c = Offset(x, top + gap * i);
    final r = 9 + 5 * lit.clamp(0.0, 1.0);
    canvas.drawCircle(c, r + 3, Paint()..color = field.withValues(alpha: a));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = tk.ink.withValues(alpha: (0.55 + 0.45 * lit.clamp(0, 1)) * a),
    );
    if (lit > 0) {
      canvas.drawCircle(
        c,
        r * lit.clamp(0.0, 1.0),
        Paint()..color = tk.ink.withValues(alpha: a),
      );
    }
    final number = _words(
      '${b.steps[i].n}'.padLeft(2, '0'),
      TextStyle(
        fontFamily: brand.display,
        fontSize: 8.5 + 2.5 * lit.clamp(0.0, 1.0),
        fontWeight: FontWeight.w900,
        color: Color.lerp(
          tk.ink,
          field,
          lit.clamp(0.0, 1.0),
        )!.withValues(alpha: a),
      ),
    );
    number.paint(canvas, c - Offset(number.width / 2, number.height / 2));
    final name = _words(
      b.steps[i].name,
      TextStyle(
        fontFamily: brand.display,
        fontSize: 11 + 3 * lit.clamp(0.0, 1.0),
        fontWeight: FontWeight.w900,
        letterSpacing: 0.2,
        color: tk.ink.withValues(alpha: (0.5 + 0.5 * lit.clamp(0.0, 1.0)) * a),
      ),
    );
    name.paint(canvas, c + Offset(r + 9, -name.height / 2));
  }
}

/// The steps as a row of numbered discs along the top of a tall frame, the
/// current one named.
void _stepper(Canvas canvas, Size stage, LookFrame f, Brand brand) {
  final b = f.beats, tk = f.look.tokens, t = f.t, a = f.strength;
  final n = b.steps.length;
  final y = stage.height * 0.034;
  final left = stage.width * 0.07;
  final field = tk.ground.top;
  var x = left;
  for (var i = 0; i < n; i++) {
    final lit = _lit(b, i, t).clamp(0.0, 1.0);
    final r = 9 + 4 * lit;
    final c = Offset(x + r, y);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = tk.ink.withValues(alpha: (0.55 + 0.45 * lit) * a),
    );
    if (lit > 0) {
      canvas.drawCircle(
        c,
        r * lit,
        Paint()..color = tk.ink.withValues(alpha: a),
      );
    }
    final number = _words(
      '${b.steps[i].n}'.padLeft(2, '0'),
      TextStyle(
        fontFamily: brand.display,
        fontSize: 8 + 2 * lit,
        fontWeight: FontWeight.w900,
        color: Color.lerp(tk.ink, field, lit)!.withValues(alpha: a),
      ),
    );
    number.paint(canvas, c - Offset(number.width / 2, number.height / 2));
    x += 2 * r + 6;
    if (lit > 0.01) {
      final name = _words(
        b.steps[i].name,
        TextStyle(
          fontFamily: brand.display,
          fontSize: 13,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.2,
          color: tk.ink.withValues(alpha: lit * a),
        ),
      );
      name.paint(canvas, Offset(x, y - name.height / 2));
      x += (name.width + 8) * lit;
    }
    if (i + 1 < n) {
      canvas.drawLine(
        Offset(x - 2, y),
        Offset(x + 8, y),
        Paint()
          ..strokeWidth = 1.8
          ..color = tk.ink.withValues(alpha: 0.3 * a),
      );
      x += 12;
    }
  }
}

/// A coin across the lower third as a chapter turns, a card across the upper
/// as the screen changes, each for about a second and a half.
void _slides(Canvas canvas, Size stage, LookFrame f) {
  final b = f.beats, tk = f.look.tokens, t = f.t, a = f.strength;
  const length = 1.5;
  // Chapter turns, but not the first.
  final turns = [for (var i = 1; i < b.steps.length; i++) b.steps[i].s];
  for (final s in turns) {
    final u = (t - s) / length;
    if (u < 0 || u > 1) continue;
    _coin(canvas, stage, tk, Curves.easeInOutCubic.transform(u), a);
  }
  // Screen changes that are not chapter turns.
  for (final s in b.cuts) {
    if (turns.any((c) => (c - s).abs() < 0.9)) continue;
    final u = (t - s) / (length - 0.3);
    if (u < 0 || u > 1) continue;
    _card(canvas, stage, tk, Curves.easeInOutCubic.transform(u), a);
  }
}

void _coin(Canvas canvas, Size stage, LookTokens tk, double u, double a) {
  final r = stage.width * 0.03 + 6;
  // Rolling in from the left, a shallow arc, spinning on its edge.
  final x = -r + (stage.width + 2 * r) * u;
  final y = stage.height * 0.8 - math.sin(u * math.pi) * stage.height * 0.06;
  final spin = math.cos(u * math.pi * 5);
  final fade = math.min(1.0, math.min(u * 8, (1 - u) * 8)) * a;
  // A coin of the accent: lighter on its face, deeper at its rim.
  final gold = ReelPalette.atTone(tk.accent, 88);
  final deep = ReelPalette.atTone(tk.accent, 62);
  canvas
    ..save()
    ..translate(x, y)
    ..scale(spin.abs().clamp(0.12, 1.0), 1);
  canvas.drawCircle(
    Offset(0, r * 0.08),
    r,
    Paint()..color = const Color(0xFF000000).withValues(alpha: 0.18 * fade),
  );
  canvas.drawCircle(
    Offset.zero,
    r,
    Paint()..color = deep.withValues(alpha: fade),
  );
  canvas.drawCircle(
    Offset.zero,
    r * 0.82,
    Paint()..color = gold.withValues(alpha: fade),
  );
  canvas.drawCircle(
    Offset.zero,
    r * 0.56,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.12
      ..color = deep.withValues(alpha: fade),
  );
  canvas.restore();
}

void _card(Canvas canvas, Size stage, LookTokens tk, double u, double a) {
  final w = stage.width * 0.12 + 22, h = w * 0.63;
  // Across from the right, tipping as it goes.
  final x = stage.width + w - (stage.width + 2 * w) * u;
  final y = stage.height * 0.22 + math.sin(u * math.pi) * stage.height * 0.04;
  final fade = math.min(1.0, math.min(u * 8, (1 - u) * 8)) * a;
  canvas
    ..save()
    ..translate(x, y)
    ..rotate(-0.21 + 0.1 * math.sin(u * math.pi * 2));
  final body = RRect.fromRectAndRadius(
    Rect.fromCenter(center: Offset.zero, width: w, height: h),
    Radius.circular(h * 0.14),
  );
  canvas.drawRRect(
    body.shift(Offset(0, h * 0.06)),
    Paint()..color = const Color(0xFF000000).withValues(alpha: 0.16 * fade),
  );
  canvas.drawRRect(
    body,
    Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: fade),
  );
  // A stripe and a chip.
  canvas.drawRect(
    Rect.fromLTWH(-w / 2, -h * 0.32, w, h * 0.16),
    Paint()..color = tk.ink.withValues(alpha: 0.85 * fade),
  );
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(-w * 0.38, h * 0.0, w * 0.2, h * 0.17),
      Radius.circular(h * 0.04),
    ),
    Paint()..color = ReelPalette.atTone(tk.accent, 62).withValues(alpha: fade),
  );
  canvas.restore();
}

/// Brand Tilt's last card: the logo popping in on the field, a coin rolling
/// past under it and a card across the top, the line arriving word by word
/// and the address after.
Scene tiltEndCard(LookEndCard c) {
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
        final coin = (s - 0.5) / 1.5, card = (s - 1.1) / 1.2;
        if (coin >= 0 && coin <= 1) {
          _coin(canvas, size, t, Curves.easeInOutCubic.transform(coin), 1);
        }
        if (card >= 0 && card <= 1) {
          _card(canvas, size, t, Curves.easeInOutCubic.transform(card), 1);
        }
      }, front: true),
    ],
    layers: [
      if (logo != null)
        Layer.timed(
          logo,
          size: c.logoSize * c.logoScale,
          position: Offset(
            stage.width * c.logoOffset.dx,
            stage.height * (c.logoOffset.dy - (wide ? 0.08 : 0.1)),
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
          align: Alignment(0, wide ? 0.4 : 0.34),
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
          align: Alignment(0, wide ? 0.66 : 0.52),
          textAlign: TextAlign.center,
          style: brand.small(
            wide ? 15 : 14,
            t.ink.withValues(alpha: 0.75),
            weight: 700,
          ),
        ),
    ],
  );
}
