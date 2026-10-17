/// Type-led, worn by a narrated reel.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../backdrop.dart';
import '../format.dart';
import '../packs/brand.dart';
import '../palette.dart';
import 'look.dart';

/// Type-led: the words carry the idea, set huge and heavy, the key ones
/// marked in the accent; the phone is small and stands off to one side, and
/// comes into its own as proof when a part is lifted (it rises high and the
/// screen softens behind it). Thin rules, a folio and a trail of the
/// controls named make it read like a page. From Splitwise's explainers.
Look typeLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF);
  Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  final tall = ctx.tall;
  final page = _Page(brand, ctx.format);
  // Paper lighter than the app's page, so its screens sit on it; a page
  // too near white for that gets the palette's own ground, a little under.
  final p = brand.palette.light;
  final paperUp = ReelPalette.tone(p.page) < 95;
  return Look(
    info: lookInfo('type')!,
    tokens: LookTokens(
      ground: Backdrop(
        top: paperUp ? white : p.base,
        bottom: paperUp ? ReelPalette.mix(p.base, white, 0.85) : p.baseDeep,
        vignette: paperUp ? 0 : 0.02,
        light: true,
      ),
      ink: brand.ink,
      accent: brand.accent,
      secondary: mix(brand.ink, brand.paper, 0.55),
      plate: mix(brand.paper, white, 0.5).withValues(alpha: 0.95),
      typeBox: brand.ink,
      typeInk: mix(brand.paper, white, 0.7),
      marker: brand.accent.withValues(alpha: 0.9),
      onAccent: inkOn(brand.accent, brand),
    ),
    type: LookType(
      weight: 900,
      tracking: -0.04,
      height: 1.0,
      size: const LookSizes(wide: 1.62, vertical: 1.7),
      label: false,
      // The line fills the page: centred beside the phone in wide frames,
      // at the head of tall ones, on no plate.
      place: tall
          ? const LookPlace(
              align: Alignment.topLeft,
              offset: Offset(0, 0.045),
              width: 0.92,
              plate: false,
            )
          : const LookPlace(
              align: Alignment.centerLeft,
              offset: Offset(0, -0.02),
              width: 0.62,
            ),
    ),
    device: LookDevice(
      shadow: 1.2,
      scale: tall ? 0.66 : 0.62,
      // Small, to the right and low: under the line's last rows in tall
      // frames.
      at: tall ? const Offset(0.59, 0.587) : const Offset(0.816, 0.595),
      tilt: 3,
      turn: -8,
      sway: 1.5,
      period: 10,
    ),
    camera: const LookCamera(
      driftFrom: 1,
      driftTo: 1.03,
      // The phone is small: a focus goes in far, a lift goes in far and
      // rises high, the screen blurring behind it.
      focusZoom: 1.9,
      liftZoom: 1.7,
      liftHeight: 220,
      dim: 0.3,
      aperture: 1.8,
      depth: 24,
    ),
    props: LookProps(behind: page.paint),
  );
}

/// The page: rules across the head and foot, a folio, and the trail.
class _Page {
  final Brand brand;
  final Format format;

  _Page(this.brand, this.format);

  bool get tall => format.isTall;

  void paint(Canvas canvas, Size stage, LookFrame f) {
    final k = f.strength;
    final safe = format.safe;
    final left = stage.width * safe.left;
    final right = stage.width * (1 - safe.right);
    final unit = (tall ? stage.width : stage.height) / 360;
    final ink = brand.ink;
    final line = f.current;
    Paint rule(double o) => Paint()
      ..strokeWidth = math.max(1, unit * 1.1)
      ..color = ink.withValues(alpha: o * k);
    TextPainter small(String s, double size, double o) => TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontFamily: brand.text,
          fontSize: size,
          fontWeight: FontWeight.w700,
          letterSpacing: size * 0.18,
          height: 1,
          color: ink.withValues(alpha: o * k),
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(maxWidth: right - left);

    // The head: a rule, the chapter on the left, the step on the right.
    final head = stage.height * (tall ? safe.top + 0.028 : 0.085);
    canvas.drawLine(Offset(left, head), Offset(right, head), rule(0.22));
    final steps = f.steps;
    if (line != null && line.chapter != null) {
      small(
        line.chapter!.toUpperCase(),
        unit * 8.5,
        0.7,
      ).paint(canvas, Offset(left, head - unit * 15));
      if (steps > 1) {
        final t = small('${line.step} / $steps', unit * 8.5, 0.7);
        t.paint(canvas, Offset(right - t.width, head - unit * 15));
      }
    }

    // The foot (wide frames): a rule, and the trail of controls named in
    // the reel, the one being said filled in the accent.
    if (tall) return;
    final foot = stage.height * 0.915;
    canvas.drawLine(Offset(left, foot), Offset(right, foot), rule(0.22));
    final names = <ScriptControl>[for (final l in f.lines) ...l.controls];
    if (names.isEmpty) return;
    var now = -1;
    for (var i = 0; i < names.length; i++) {
      if (names[i].s - 0.25 <= f.t) now = i;
    }
    final gap = math.min(unit * 22, (right - left) * 0.4 / names.length);
    final y = foot + unit * 14;
    for (var i = 0; i < names.length - 1; i++) {
      canvas.drawLine(
        Offset(left + i * gap, y),
        Offset(left + (i + 1) * gap, y),
        rule(i < now ? 0.8 : 0.2),
      );
    }
    for (var i = 0; i < names.length; i++) {
      final c = Offset(left + i * gap, y);
      if (i == now) {
        canvas.drawCircle(
          c,
          unit * 5.5,
          Paint()..color = brand.accent.withValues(alpha: k),
        );
        canvas.drawCircle(
          c,
          unit * 5.5,
          rule(0.9)..style = PaintingStyle.stroke,
        );
      } else if (i < now) {
        canvas.drawCircle(
          c,
          unit * 3,
          Paint()..color = ink.withValues(alpha: 0.8 * k),
        );
      } else {
        canvas.drawCircle(
          c,
          unit * 3,
          rule(0.35)..style = PaintingStyle.stroke,
        );
      }
    }
    if (now >= 0) {
      small(names[now].label.toUpperCase(), unit * 8.5, 0.85).paint(
        canvas,
        Offset(left + (names.length - 1) * gap + unit * 16, y - unit * 4.5),
      );
    }
  }
}
