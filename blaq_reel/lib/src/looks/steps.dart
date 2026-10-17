/// Step Cards, worn by a narrated reel.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../backdrop.dart';
import '../format.dart';
import '../packs/brand.dart';
import 'look.dart';

/// Step Cards: a how-to where the step is the picture. A card beside the
/// phone (above it in tall frames) holds a big number, the chapter's name
/// and, in bold, the control being named, which changes as each anchor is
/// said; the spoken line sits under it. The phone stands on a field of the
/// accent. From PayPal's and Chime's help films.
Look stepsLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF);
  Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  final tall = ctx.tall;
  final card = _Card(brand, ctx.format);
  return Look(
    info: lookInfo('steps')!,
    tokens: LookTokens(
      ground: Backdrop(
        top: mix(brand.paper, brand.ink, 0.06),
        bottom: mix(brand.paper, brand.ink, 0.1),
        vignette: 0.03,
        light: true,
      ),
      ink: brand.ink,
      accent: brand.accent,
      secondary: mix(brand.accent, white, 0.5),
      plate: white.withValues(alpha: 0.94),
      plateRadius: 0.3,
      typeBox: brand.ink,
      typeInk: mix(brand.paper, white, 0.7),
      marker: brand.accent.withValues(alpha: 0.85),
      onAccent: inkOn(brand.accent, brand),
    ),
    type: LookType(
      weight: 700,
      tracking: -0.015,
      height: 1.14,
      size: const LookSizes(wide: 0.86, vertical: 1.0),
      label: false,
      place: LookPlace(
        align: tall ? null : Alignment.bottomLeft,
        width: tall ? null : 0.5,
      ),
    ),
    device: LookDevice(
      shadow: 1.1,
      scale: tall ? 0.8 : 0.98,
      // Down in tall frames to leave the strip above it; further right in
      // wide ones to leave the card room.
      at: tall ? const Offset(0.5, 0.468) : const Offset(0.746, 0.5),
    ),
    camera: const LookCamera(
      driftFrom: 0.99,
      driftTo: 1.02,
      focusZoom: 1.38,
      liftZoom: 1.18,
      liftHeight: 80,
    ),
    props: LookProps(behind: card.field, front: card.paint, keep: card.keep),
  );
}

/// What the card says from one moment on: the step, and the control named.
class _Beat {
  final double t;
  final int step;
  final String? title, control;

  const _Beat(this.t, this.step, this.title, this.control);
}

/// The card's beats: it changes with each line, and with each control said
/// in a line (a quarter second before its words, so it can be read as they
/// come). A reel with no chapters counts the lines that name a control.
List<_Beat> _beats(List<ScriptLine> lines) {
  final chapters = lines.any((l) => l.step > 0);
  final out = <_Beat>[];
  var counted = 0;
  for (final l in lines) {
    if (!chapters && l.controls.isNotEmpty) counted++;
    final step = chapters ? math.max(1, l.step) : math.max(1, counted);
    final title = chapters ? l.chapter : null;
    void add(double t, String? control) {
      if (out.isNotEmpty &&
          out.last.step == step &&
          out.last.control == control) {
        return;
      }
      out.add(_Beat(t, step, title, control));
    }

    add(l.s, l.controls.isEmpty ? null : l.controls.first.label);
    for (final c in l.controls.skip(1)) {
      add(math.max(l.s + 0.2, c.s - 0.25), c.label);
    }
  }
  return out;
}

/// How far the field reaches left of the phone, in phone widths.
const _slab = 0.55;

/// [text] set in [style] at [alpha], on one line, within [width].
TextPainter _set(
  String text,
  TextStyle style,
  double alpha, {
  double width = double.infinity,
}) => TextPainter(
  text: TextSpan(
    text: text,
    style: style.copyWith(color: style.color!.withValues(alpha: alpha)),
  ),
  textDirection: TextDirection.ltr,
  maxLines: 1,
  ellipsis: '…',
)..layout(maxWidth: width);

/// [s] with its first letter capitalised.
String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Draws Step Cards' field and card for a brand in a frame.
class _Card {
  final Brand brand;
  final Format format;

  _Card(this.brand, this.format);

  bool get tall => format.isTall;

  /// The display face at [size], weight [w].
  TextStyle _display(double size, double w) => TextStyle(
    fontFamily: brand.display,
    fontSize: size,
    fontWeight: FontWeight.w800,
    fontVariations: [FontVariation('wght', w)],
    letterSpacing: -size * 0.025,
    height: 1,
    color: brand.ink,
  );

  /// The small face in capitals' tracking at [size].
  TextStyle _kicker(double size) => TextStyle(
    fontFamily: brand.text,
    fontSize: size,
    fontWeight: FontWeight.w700,
    letterSpacing: size * 0.16,
    height: 1,
    color: brand.ink,
  );

  /// The field of the accent the phone stands on, behind it.
  void field(Canvas canvas, Size stage, LookFrame f) {
    final tint = Color.lerp(brand.accent, const Color(0xFFFFFFFF), 0.55)!;
    final paint = Paint()..color = tint.withValues(alpha: f.strength);
    if (tall) {
      // A disc behind the phone, a little wider than it.
      canvas.drawCircle(f.phone.center, f.phone.width * 1.05, paint);
      return;
    }
    // A slab from a little left of the phone across to the frame's edge.
    canvas.drawRRect(
      RRect.fromLTRBAndCorners(
        f.phone.left - f.phone.width * _slab,
        -20,
        stage.width + 20,
        stage.height + 20,
        topLeft: Radius.circular(stage.height * 0.09),
        bottomLeft: Radius.circular(stage.height * 0.09),
      ),
      paint,
    );
  }

  /// The card: a big number, the chapter, the control in bold, progress. It
  /// stays put and its words change: a new step rolls the number and the
  /// chapter up, a new control rolls the bold name.
  /// Where the card is, at its largest, with the phone at [phone].
  List<Rect> keep(Size stage, Rect phone) {
    final safe = format.safe;
    final left = stage.width * safe.left;
    final unit = (tall ? stage.width : stage.height) / 360;
    if (tall) {
      return [
        Rect.fromLTWH(
          left,
          stage.height * safe.top,
          stage.width * (1 - safe.left - safe.right),
          unit * 64,
        ),
      ];
    }
    final w = math.max(
      unit * 150,
      math.min(
        phone.left - phone.width * _slab - left - unit * 24,
        stage.width * 0.5,
      ),
    );
    return [Rect.fromLTWH(left, stage.height * 0.17, w, unit * 148)];
  }

  void paint(Canvas canvas, Size stage, LookFrame f) {
    final beats = _beats(f.lines);
    if (beats.isEmpty) return;
    var i = 0;
    for (var k = 0; k < beats.length; k++) {
      if (beats[k].t <= f.t + 1e-6) i = k;
    }
    final cur = beats[i], prev = i > 0 ? beats[i - 1] : null;
    final steps = beats.fold<int>(0, (n, b) => math.max(n, b.step));
    final since = f.t - cur.t;
    double eased(double len) =>
        Curves.easeOutCubic.transform((since / len).clamp(0.0, 1.0));
    final changed = prev != null && prev.step != cur.step;
    // The card arrives with the first beat; after that only its words move.
    final arrive = prev == null ? eased(0.5) : 1.0;
    _draw(
      canvas,
      stage,
      f,
      cur: cur,
      from: prev,
      steps: steps,
      roll: eased(changed ? 0.5 : 0.34),
      changed: changed,
      alpha: f.strength * arrive,
      dy: (1 - arrive) * 14,
    );
  }

  /// The card for [cur]; [from] is the beat before it, still rolling out
  /// while [roll] runs from 0 to 1 ([changed]: the step moved on).
  void _draw(
    Canvas canvas,
    Size stage,
    LookFrame f, {
    required _Beat cur,
    required _Beat? from,
    required int steps,
    required double roll,
    required bool changed,
    required double alpha,
    required double dy,
  }) {
    if (alpha <= 0) return;
    final safe = format.safe;
    final left = stage.width * safe.left;
    final unit = (tall ? stage.width : stage.height) / 360;
    final ink = brand.ink;
    final out = from != null && roll < 1 ? from : null;

    // Where the step's words are: the old ones leave upward, the new come up.
    double outA(double r) => (1 - r * 2.4).clamp(0.0, 1.0) * alpha;
    double inA(double r) => ((r - 0.3) / 0.7).clamp(0.0, 1.0) * alpha;

    void header(
      _Beat b, {
      required Offset at,
      required double room,
      required double size,
      required double badge,
      required double a,
      required double lift,
      bool title = true,
    }) {
      if (a <= 0) return;
      final of = steps > 1 ? ' OF $steps' : '';
      // The number, in its square: clipped, so it rolls inside it.
      final box = Rect.fromLTWH(at.dx, at.dy, badge, badge);
      canvas.save();
      canvas.clipRRect(
        RRect.fromRectAndRadius(box, Radius.circular(badge * 0.24)),
      );
      _number(canvas, box, '${b.step}', size, a, lift);
      canvas.restore();
      final x = box.right + unit * 14;
      final w = room - badge - unit * 14;
      if (title) {
        _set(
          'STEP ${b.step}$of',
          _kicker(unit * 9),
          0.6 * a,
          width: w,
        ).paint(canvas, Offset(x, at.dy + unit * 12 + lift));
        final name = b.title;
        if (name != null) {
          _set(
            name,
            _display(unit * 20, 800),
            a,
            width: w,
          ).paint(canvas, Offset(x, at.dy + unit * 30 + lift));
        }
      }
    }

    if (tall) {
      // A strip across the top: the number, then the step and the control.
      final w = stage.width * (1 - safe.left - safe.right);
      final top = stage.height * safe.top + dy;
      final strip = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, top, w, unit * 64),
        Radius.circular(unit * 16),
      );
      _plate(canvas, strip, alpha, unit);
      final at = Offset(left + unit * 8, top + unit * 8);
      final badge = unit * 48;
      final x = at.dx + badge + unit * 12;
      final room = left + w - x - unit * 12;
      // The number rolls with the step; the words beside it are the strip's.
      for (final (beat, a, lift) in [
        if (changed && out != null) (out, outA(roll), -roll * unit * 14),
        (
          cur,
          changed ? inA(roll) : alpha,
          changed ? (1 - roll) * unit * 16 : 0.0,
        ),
      ]) {
        header(
          beat,
          at: at,
          room: badge + unit * 12 + room,
          size: unit * 33,
          badge: badge,
          a: a,
          lift: lift,
          title: false,
        );
        final n = beat.step;
        final t = beat.title == null ? '' : '  ·  ${beat.title!.toUpperCase()}';
        _set(
          'STEP $n${steps > 1 ? ' OF $steps' : ''}$t',
          _kicker(unit * 8.5),
          0.6 * a,
          width: room,
        ).paint(canvas, Offset(x, top + unit * 14 + lift));
      }
      _control(
        canvas,
        Offset(x, top + unit * 29),
        room,
        unit * 22,
        cur.control ?? cur.title,
        out == null ? null : (out.control ?? out.title),
        roll,
        alpha,
      );
      return;
    }

    // Beside the phone, on the paper side of the field.
    final w = math.max(
      unit * 150,
      math.min(
        f.phone.left - f.phone.width * _slab - left - unit * 24,
        stage.width * 0.5,
      ),
    );
    final headH = unit * 70, controlH = unit * 46, pad = unit * 16;
    // The control's row opens and closes as a beat has a control or not.
    final had = out?.control != null ? 1.0 : 0.0;
    final has = cur.control != null ? 1.0 : 0.0;
    final open = had + (has - had) * roll;
    final top = stage.height * 0.17 + dy;
    final card = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, top, w, pad * 2 + headH + controlH * open),
      Radius.circular(unit * 22),
    );
    _plate(canvas, card, alpha, unit);
    final at = Offset(left + pad, top + pad);
    for (final (beat, a, lift) in [
      if (changed && out != null) (out, outA(roll), -roll * unit * 14),
      (
        cur,
        changed ? inA(roll) : alpha,
        changed ? (1 - roll) * unit * 16 : 0.0,
      ),
    ]) {
      header(
        beat,
        at: at,
        room: w - pad * 2,
        size: unit * 52,
        badge: headH,
        a: a,
        lift: lift,
      );
    }
    // Progress: a bar a step, the ones done darker.
    if (steps > 1) {
      final bw = unit * 16, gap = unit * 4;
      var bx = left + w - pad - steps * bw - (steps - 1) * gap;
      for (var s = 1; s <= steps; s++) {
        final o = s == cur.step ? 1.0 : (s < cur.step ? 0.45 : 0.14);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(bx, top + pad + unit * 2, bw, unit * 4),
            Radius.circular(unit * 2),
          ),
          Paint()..color = ink.withValues(alpha: o * alpha),
        );
        bx += bw + gap;
      }
    }
    if (open > 0.02) {
      final y = top + pad + headH + unit * 10;
      canvas.drawLine(
        Offset(left + pad, y - unit * 5),
        Offset(left + w - pad, y - unit * 5),
        Paint()
          ..strokeWidth = unit
          ..color = ink.withValues(alpha: 0.1 * alpha * open),
      );
      _control(
        canvas,
        Offset(left + pad, y + unit * 2),
        w - pad * 2,
        unit * 32,
        cur.control,
        out?.control,
        roll,
        alpha * open,
      );
    }
  }

  /// The control's name in bold, an accent bar under it; the one going out
  /// ([was]) rises away as [now] comes up from below, over [roll] 0 to 1.
  void _control(
    Canvas canvas,
    Offset at,
    double room,
    double size,
    String? now,
    String? was,
    double roll,
    double alpha,
  ) {
    void one(String name, double a, double dy) {
      if (a <= 0) return;
      final s = _cap(name);
      // At full size, or shrunk to fit the room it has.
      var fit = size;
      final wide = _set(s, _display(size, 900), a).width;
      if (wide > room) fit = math.max(size * 0.6, size * room / wide);
      final t = _set(s, _display(fit, 900), a, width: room);
      final p = at + Offset(0, dy);
      t.paint(canvas, p);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            p.dx,
            p.dy + t.height + fit * 0.14,
            math.min(t.width, room),
            fit * 0.14,
          ),
          Radius.circular(fit * 0.07),
        ),
        Paint()..color = brand.accent.withValues(alpha: a),
      );
    }

    final same = was == null || was == now;
    if (!same && roll < 1) {
      one(was, (1 - roll * 2.2).clamp(0.0, 1.0) * alpha, -roll * size * 0.5);
    }
    if (now != null) {
      one(
        now,
        same ? alpha : ((roll - 0.25) / 0.75).clamp(0.0, 1.0) * alpha,
        same ? 0 : (1 - roll) * size * 0.5,
      );
    }
  }

  /// The white card, with a soft shadow.
  void _plate(Canvas canvas, RRect card, double alpha, double unit) {
    canvas.drawRRect(
      card.shift(Offset(0, unit * 6)),
      Paint()
        ..color = const Color(0xFF17181A).withValues(alpha: 0.16 * alpha)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, unit * 10),
    );
    canvas.drawRRect(
      card,
      Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: alpha),
    );
  }

  /// The number in its brand-ink square, in the accent when that reads on
  /// the ink, else in paper; moved up by [lift] (the square's clip hides it
  /// as it rolls).
  void _number(
    Canvas canvas,
    Rect box,
    String figure,
    double size,
    double alpha,
    double lift,
  ) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, Radius.circular(box.width * 0.24)),
      Paint()..color = brand.ink.withValues(alpha: alpha.clamp(0.0, 1.0)),
    );
    double lum(Color c) => c.computeLuminance();
    final on = (lum(brand.accent) + 0.05) / (lum(brand.ink) + 0.05) >= 3
        ? brand.accent
        : brand.paper;
    final t = TextPainter(
      text: TextSpan(
        text: figure,
        style: TextStyle(
          fontFamily: brand.display,
          fontSize: size,
          fontWeight: FontWeight.w900,
          fontVariations: const [FontVariation('wght', 900)],
          letterSpacing: -size * 0.04,
          height: 1,
          color: on.withValues(alpha: alpha),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    t.paint(
      canvas,
      Offset(
        box.center.dx - t.width / 2,
        box.center.dy - t.height / 2 + size * 0.02 + lift,
      ),
    );
  }
}
