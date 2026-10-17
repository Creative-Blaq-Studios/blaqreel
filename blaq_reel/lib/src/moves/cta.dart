import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../format.dart';
import '../layer.dart';
import '../motion.dart';
import '../packs/glass_layers.dart';
import '../scene.dart';
import '../time.dart';
import '../words.dart';

/// The text colour for a button in [accent]: [ink] (dark, as an app's
/// `onAccent` usually is) when it reads at 4.5:1, else white when that
/// reads better.
Color ctaInk(Color accent, Color ink) {
  double ratio(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
  }

  const white = Color(0xFFFFFFFF);
  if (ratio(ink, accent) >= 4.5) return ink;
  return ratio(white, accent) > ratio(ink, accent) ? white : ink;
}

/// An end card's button: a pill in the accent that rises in at [rise],
/// then is pressed at [press] (it gives to 0.96 and springs back, a soft
/// ripple spreading inside it). Drawn in a box [CtaPill.pad] larger than
/// the pill on every side, for its shadow.
class CtaPill extends StatelessWidget {
  /// Clear space around the pill, for its shadow.
  static const pad = 24.0;

  /// What it says.
  final String text;

  /// Its type.
  final TextStyle style;

  /// Its colour: the accent.
  final Color color;

  /// Its text's colour.
  final Color ink;

  /// The moment, on the card's clock.
  final Duration t;

  /// When it rises in.
  final Duration rise;

  /// When it is pressed.
  final Duration press;

  /// A button.
  const CtaPill({
    super.key,
    required this.text,
    required this.style,
    required this.color,
    required this.ink,
    required this.t,
    required this.rise,
    required this.press,
  });

  /// The pill's size for [text] in [style].
  static Size sizeOf(String text, TextStyle style) {
    final p = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final h = (style.fontSize ?? 16) * 2.7;
    return Size(p.width + h * 1.25, h);
  }

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _PillPainter(this));
}

class _PillPainter extends CustomPainter {
  final CtaPill pill;

  const _PillPainter(this.pill);

  @override
  void paint(Canvas canvas, Size size) {
    final p = pill;
    final t = p.t;
    final up = progress(t, p.rise, p.rise + 550.ms, curve: Ease.out);
    if (up <= 0) return;
    final shown = progress(t, p.rise, p.rise + 300.ms);
    // The press: in quickly, back with a little spring.
    final down = progress(t, p.press - 20.ms, p.press + 90.ms, curve: Ease.out);
    final back = progress(
      t,
      p.press + 90.ms,
      p.press + 420.ms,
      curve: Ease.pop,
    );
    final scale = (0.92 + 0.08 * up) * (1 - 0.04 * down * (1 - back));
    final box = Rect.fromLTRB(
      CtaPill.pad,
      CtaPill.pad,
      size.width - CtaPill.pad,
      size.height - CtaPill.pad,
    );
    final lift = (1 - up) * box.height * 0.45;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2 + lift)
      ..scale(scale)
      ..translate(-size.width / 2, -size.height / 2);
    final shape = RRect.fromRectAndRadius(box, Radius.circular(box.height / 2));
    // Its shadow, softer while it is pressed in.
    final press = down * (1 - back);
    for (final (dy, blur, a) in const [(10.0, 22.0, 0.22), (2.0, 5.0, 0.12)]) {
      canvas.drawRRect(
        shape.shift(Offset(0, dy * (1 - 0.5 * press))),
        Paint()
          ..color = const Color(
            0xFF17181A,
          ).withValues(alpha: a * shown * (1 - 0.4 * press))
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur * 0.577 + 0.5),
      );
    }
    final hsl = HSLColor.fromColor(p.color);
    Color tone(double dl) => hsl
        .withLightness((hsl.lightness + dl).clamp(0.0, 1.0))
        .toColor()
        .withValues(alpha: p.color.a * shown);
    canvas.drawRRect(
      shape,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [tone(0.04), tone(-0.03)],
        ).createShader(box),
    );
    // The ripple, from where it was pressed, inside the pill: a soft glow
    // that spreads and fades.
    final ripple = progress(t, p.press, p.press + 560.ms, curve: Ease.out);
    if (ripple > 0 && ripple < 1) {
      final at = Offset(box.left + box.width * 0.56, box.center.dy);
      final r = math.max(1.0, box.width * 0.7 * ripple);
      final a = 0.34 * (1 - ripple);
      canvas
        ..save()
        ..clipRRect(shape)
        ..drawCircle(
          at,
          r,
          Paint()
            ..shader = RadialGradient(
              colors: [
                const Color(0xFFFFFFFF).withValues(alpha: a),
                const Color(0xFFFFFFFF).withValues(alpha: a * 0.6),
                const Color(0x00FFFFFF),
              ],
              stops: const [0, 0.6, 1],
            ).createShader(Rect.fromCircle(center: at, radius: r)),
        )
        ..restore();
    }
    final label = TextPainter(
      text: TextSpan(
        text: p.text,
        style: p.style.copyWith(color: p.ink.withValues(alpha: shown)),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    label.paint(canvas, box.center - Offset(label.width / 2, label.height / 2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PillPainter old) => old.pill.t != pill.t;
}

/// Where [words] sit in a frame of [format], as the stage places them: in
/// the safe area, by their alignment and offset, plate included.
Rect wordsRect(Words words, Format format) {
  final stage = format.logical;
  final safe = format.safe;
  final area = Rect.fromLTRB(
    stage.width * safe.left,
    stage.height * safe.top,
    stage.width * (1 - safe.right),
    stage.height * (1 - safe.bottom),
  );
  final width = area.width * words.maxWidth;
  final fitted = words.fitted(width);
  var size = WordsPainter.layout(fitted, width).size;
  if (words.plate != null) {
    final f = fitted.style.fontSize ?? 40;
    size = Size(size.width + f * 0.56, size.height + f * 0.3);
  }
  final at = words.align.inscribe(size, area);
  return at.shift(
    Offset(words.offset.dx * stage.width, words.offset.dy * stage.height),
  );
}

/// [words] moved so its top sits at [top] on the frame (horizontally where
/// it was) and arriving at [at].
Words wordsAt(Words words, Format format, {required double top, Duration? at}) {
  final stage = format.logical;
  final now = wordsRect(words, format);
  return Words(
    words.text,
    at: at ?? words.at,
    style: words.style,
    until: words.until,
    highlight: words.highlight,
    accent: words.accent,
    marker: words.marker,
    markerColor: words.markerColor,
    align: words.align,
    textAlign: words.textAlign,
    maxWidth: words.maxWidth,
    reveal: words.reveal,
    stagger: words.stagger,
    rise: words.rise,
    sound: words.sound,
    fit: words.fit,
    offset: words.offset + Offset(0, (top - now.top) / stage.height),
    plate: words.plate,
    plateBlur: words.plateBlur,
    behind: words.behind,
    times: words.times,
    unspoken: words.unspoken,
    markerBox: words.markerBox,
    spokenReveal: words.spokenReveal,
  );
}

/// [card] with a button under its line: [text] in a pill of [color] with
/// [ink] text in [style], rising in at [rise] and pressed at [press] on the
/// card's clock. The card's address ([url], if it has one) moves under the
/// button and arrives after it. The pill holds still on the frame, as the
/// card's words do, while the card's camera drifts.
Scene withCta(
  Scene card, {
  required Format format,
  required String text,
  required TextStyle style,
  required Color color,
  required Color ink,
  required Duration rise,
  required Duration press,
  String? line,
  String? url,
}) {
  final stage = format.logical;
  final size = CtaPill.sizeOf(text, style);
  Words? lineWords, urlWords;
  for (final w in card.words) {
    if (line != null && w.plain == line && lineWords == null) lineWords = w;
    if (url != null && w.plain == url && urlWords == null) urlWords = w;
  }
  // Under the line, centred on it as the card's words are (on the safe
  // area, which is not always the frame's middle).
  final safe = format.safe;
  final lineBox = lineWords == null ? null : wordsRect(lineWords, format);
  final top = lineBox == null
      ? stage.height * (format.isTall ? 0.62 : 0.68)
      : lineBox.bottom + size.height * 0.42;
  final x =
      lineBox?.center.dx ??
      stage.width * (safe.left + (1 - safe.left - safe.right) / 2);
  final centre = Offset(x, top + size.height / 2);
  final bottom = top + size.height;

  // Held still on the frame: placed and scaled against the camera's drift.
  final keys = <({Duration at, double x, double y, double s})>[];
  for (var at = Duration.zero; ; at += 200.ms) {
    final c = at < card.length ? at : card.length;
    final pose = card.camera.at(c);
    final d = (centre - stage.center(Offset.zero) - pose.pan) / pose.zoom;
    keys.add((at: c, x: d.dx, y: d.dy, s: 1 / pose.zoom));
    if (c >= card.length) break;
  }
  Track track(
    double Function(({Duration at, double x, double y, double s})) f,
  ) => Track([for (final k in keys) Keyframe(k.at, f(k), ease: Ease.linear)]);

  final box = size + const Offset(CtaPill.pad * 2, CtaPill.pad * 2);
  return Scene(
    name: card.name,
    length: card.length,
    camera: card.camera,
    layers: [
      ...card.layers,
      Layer.timed(
        (t) => CtaPill(
          text: text,
          style: style,
          color: color,
          ink: ink,
          t: t,
          rise: rise,
          press: press,
        ),
        size: box,
        motion: Motion(
          x: track((k) => k.x),
          y: track((k) => k.y),
          scale: track((k) => k.s),
        ),
      ),
    ],
    words: [
      for (final w in card.words)
        if (identical(w, urlWords))
          wordsAt(
            w,
            format,
            top: bottom + size.height * 0.36,
            at: rise + 450.ms,
          )
        else
          w,
    ],
    media: card.media,
    cues: card.cues,
    art: card.art,
  );
}

/// How far up an end card's logo and line move to make room for a button
/// and the address under it, as a fraction of the frame's height.
double ctaLift(Format format) => format.isTall ? 0.05 : 0.075;

/// [card] with its logo and line moved up by [lift] (a fraction of the
/// frame), to make room for a button under them.
GlassEnd liftedCard(GlassEnd card, double lift) {
  final w = card.lineWords;
  return GlassEnd(
    logo: card.logo,
    logoSize: card.logoSize,
    line: card.line,
    url: card.url,
    fan: card.fan,
    length: card.length,
    lineWords: GlassWords(
      color: w?.color,
      accent: w?.accent,
      size: w?.size,
      weight: w?.weight,
      reveal: w?.reveal,
      at: w?.at,
      until: w?.until,
      anchor: w?.anchor,
      offset: (w?.offset ?? Offset.zero) - Offset(0, lift),
      width: w?.width,
      plate: w?.plate,
      plateBlur: w?.plateBlur,
      behind: w?.behind,
    ),
    urlWords: card.urlWords,
    logoOffset: card.logoOffset - Offset(0, lift),
    logoScale: card.logoScale,
    blur: card.blur,
    logoZoom: card.logoZoom,
    media: card.media,
  );
}
