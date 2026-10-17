/// Word Cards, worn by a narrated reel.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../backdrop.dart';
import '../format.dart';
import '../packs/brand.dart';
import 'look.dart';

/// Word Cards: white, with the phone leaning a little, bold words beside it,
/// and a full-frame word card at the start of every chapter that names the
/// feature in huge type before the shot cuts back to the phone. From
/// Things' feature films.
Look wordsLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF);
  Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  final tall = ctx.tall;
  final cards = _Cards(brand, ctx.format);
  return Look(
    info: lookInfo('words')!,
    tokens: LookTokens(
      ground: Backdrop(
        top: white,
        bottom: mix(white, brand.paper, 0.5),
        vignette: 0.0,
        light: true,
      ),
      ink: brand.ink,
      accent: brand.accent,
      secondary: mix(brand.accent, white, 0.5),
      plate: white.withValues(alpha: 0.96),
      plateRadius: 0.3,
      typeBox: brand.ink,
      typeInk: mix(brand.paper, white, 0.7),
      marker: brand.accent.withValues(alpha: 0.85),
      onAccent: readableOn(brand.accent, brand),
    ),
    type: LookType(
      weight: 800,
      tracking: -0.035,
      height: 1.04,
      size: const LookSizes(wide: 1.1, vertical: 1.1),
      label: false,
      place: tall ? null : const LookPlace(width: 0.5),
    ),
    device: LookDevice(
      shadow: 1.3,
      scale: tall ? 0.82 : 0.88,
      tilt: 5,
      turn: -12,
      roll: -3,
      sway: 2,
      period: 9,
    ),
    camera: const LookCamera(
      driftFrom: 0.98,
      driftTo: 1.03,
      focusZoom: 1.45,
      liftZoom: 1.2,
      liftHeight: 110,
    ),
    props: LookProps(front: cards.paint),
  );
}

/// How long a chapter's word card is up at most, in seconds.
const _cardLength = 1.4;

/// The shortest one is worth cutting to.
const _cardLeast = 0.65;

/// How long before a tap's press the card must have gone, so the finger
/// (which shows 0.45 s before) is seen coming.
const _fingerLead = 0.5;

/// The word cards: for each chapter, a full-frame card over the phone that
/// names it, from when its first line comes on screen. The spoken line is
/// drawn over it as it is over the phone. A card stops short of the first
/// tap of its line, and a chapter too brief to hold one has none.
class _Cards {
  final Brand brand;
  final Format format;

  _Cards(this.brand, this.format);

  bool get tall => format.isTall;

  /// The card up at [f]'s moment, if one is: its chapter's line, and how
  /// long it has been up.
  ({LookLine line, double since})? _at(LookFrame f) {
    for (final l in f.lines) {
      if (!l.opens || l.chapter == null || f.t < l.s) continue;
      var end = math.min(l.s + _cardLength, l.e);
      if (l.tap != null) end = math.min(end, l.tap! - _fingerLead);
      if (end - l.s < _cardLeast || f.t >= end) continue;
      return (line: l, since: f.t - l.s);
    }
    return null;
  }

  void paint(Canvas canvas, Size stage, LookFrame f) {
    final card = _at(f);
    if (card == null) return;
    final k = f.strength, since = card.since;
    // A cut, the type rising as it lands.
    final land = Curves.easeOutCubic.transform((since / 0.45).clamp(0.0, 1.0));
    final bar = Curves.easeOutCubic.transform(
      ((since - 0.12) / 0.5).clamp(0.0, 1.0),
    );
    const white = Color(0xFFFFFFFF);
    canvas.drawRect(
      Offset.zero & stage,
      Paint()..color = white.withValues(alpha: k),
    );

    // A huge figure of the step, off the edge, in a tint of the accent.
    final tint = Color.lerp(brand.accent, white, 0.5)!;
    final size = stage.height * (tall ? 0.42 : 0.95);
    final figure = TextPainter(
      text: TextSpan(
        text: '${math.max(1, card.line.step)}',
        style: TextStyle(
          fontFamily: brand.display,
          fontSize: size,
          fontWeight: FontWeight.w900,
          fontVariations: const [FontVariation('wght', 900)],
          letterSpacing: -size * 0.05,
          height: 0.9,
          color: tint.withValues(alpha: k * land),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final scale = 0.94 + 0.06 * land;
    canvas.save();
    final at = tall
        ? Offset(stage.width - figure.width * 0.8, stage.height * 0.33)
        : Offset(stage.width - figure.width * 0.9, stage.height * 0.06);
    canvas.translate(at.dx + figure.width / 2, at.dy + figure.height / 2);
    canvas.scale(scale);
    figure.paint(canvas, Offset(-figure.width / 2, -figure.height / 2));
    canvas.restore();

    // The chapter's name, as big as fits above where the line sits.
    final safe = format.safe;
    final left = stage.width * safe.left;
    final room = stage.width * (tall ? 1 - safe.left - safe.right : 0.54);
    final top = stage.height * (tall ? safe.top + 0.03 : 0.11);
    final height = stage.height * (tall ? 0.2 : 0.235);
    final name = card.line.chapter!;
    TextPainter title(double s) => TextPainter(
      text: TextSpan(
        text: name,
        style: TextStyle(
          fontFamily: brand.display,
          fontSize: s,
          fontWeight: FontWeight.w900,
          fontVariations: const [FontVariation('wght', 900)],
          letterSpacing: -s * 0.025,
          height: 0.98,
          color: brand.ink.withValues(alpha: k * land),
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: room);
    var s = height * (tall ? 0.8 : 0.9);
    var t = title(s);
    while (s > 24 && (t.height > height || t.didExceedMaxLines)) {
      s *= 0.92;
      t = title(s);
    }
    final y = top + (1 - land) * s * 0.35;
    t.paint(canvas, Offset(left, y));
    // The accent bar draws itself under it.
    final under = top + t.height + s * 0.12;
    final lines = t.computeLineMetrics();
    final barWidth = lines.isEmpty ? t.width : lines.last.width;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(left, under, barWidth * bar, s * 0.11),
        Radius.circular(s * 0.055),
      ),
      Paint()..color = brand.accent.withValues(alpha: k),
    );
  }
}
