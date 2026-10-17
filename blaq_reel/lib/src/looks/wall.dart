/// Type Wall, worn by a narrated reel.
library;

import 'package:flutter/widgets.dart';

import '../backdrop.dart';
import '../camera.dart';
import '../layer.dart';
import '../motion.dart';
import '../moves/cta.dart';
import '../packs/brand.dart';
import '../scene.dart';
import '../time.dart';
import '../words.dart';
import 'look.dart';

/// Type Wall: near-black ground filled wall to wall with the line's key
/// words in giant capitals, row upon row sliding opposite ways, each new
/// line's words rising into the rows through their masks with a flash of
/// the accent; the line itself in heavy capitals rising word by word; screens cutting;
/// the camera pulling back on a grid of the app's phones as the look comes
/// in and at each chapter. From short how-it-was-made films.
Look wallLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF), black = Color(0xFF000000);
  Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  final ground = mix(brand.ink, black, 0.4);
  return Look(
    info: lookInfo('wall')!,
    tokens: LookTokens(
      ground: Backdrop(
        top: ground,
        bottom: mix(ground, black, 0.35),
        vignette: 0.3,
        light: false,
      ),
      ink: mix(brand.paper, white, 0.3),
      accent: brand.accent,
      // The wall's type: the paper, barely there.
      secondary: mix(ground, brand.paper, 0.1),
      plate: mix(ground, black, 0.25).withValues(alpha: 0.93),
      typeBox: mix(brand.ink, black, 0.5),
      typeInk: white,
      marker: brand.accent.withValues(alpha: 0.45),
      onAccent: brand.ink,
    ),
    type: const LookType(
      weight: 900,
      upper: true,
      tracking: -0.02,
      height: 0.98,
      size: LookSizes(wide: 1.08, vertical: 1.12, square: 1.08, portrait: 1.1),
    ),
    device: LookDevice(
      body: mix(brand.ink, white, 0.1),
      shadow: 1.3,
      scale: 0.94,
    ),
    camera: const LookCamera(
      driftFrom: 1,
      driftTo: 1.035,
      focusZoom: 1.6,
      liftZoom: 1.3,
      dim: 0.42,
    ),
    props: LookProps(behind: (c, s, f) => wallType(c, s, f, brand)),
    grid: const LookGrid(dim: 0.64),
    end: wallEndCard,
  );
}

/// The words a wall repeats for [frame]: the line's anchors, else its
/// longest words, in capitals.
List<String> _wallWords(LookFrame frame) {
  if (frame.anchors.isNotEmpty) {
    return [for (final a in frame.anchors) a.toUpperCase()];
  }
  final words = frame.line
      .split(RegExp(r'\s+'))
      .map((w) => w.replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), ''))
      .where((w) => w.length > 3)
      .toList();
  words.sort((a, b) => b.length.compareTo(a.length));
  return [for (final w in words.take(2)) w.toUpperCase()];
}

/// Rows of [frame]'s key words in giant capitals filling the frame, every
/// other one outlined, sliding opposite ways; as a line comes on screen
/// its words rise into each row through the row's own mask, a beat apart,
/// flashing the accent as they come.
void wallType(Canvas canvas, Size stage, LookFrame frame, Brand brand) {
  final words = _wallWords(frame);
  if (words.isEmpty || frame.strength <= 0) return;
  final tk = frame.look.tokens;
  paintWall(
    canvas,
    stage,
    words.join('  •  '),
    t: frame.t,
    since: frame.lineStart,
    color: tk.secondary,
    flash: tk.accent,
    face: frame.look.type.display ?? brand.display,
    strength: frame.strength,
  );
}

/// The wall itself: [phrase] repeated across rows filling [stage], in
/// [color], risen in from [since] (seconds) with a flash of [flash].
void paintWall(
  Canvas canvas,
  Size stage,
  String phrase, {
  required double t,
  required double since,
  required Color color,
  required Color flash,
  required String face,
  double strength = 1,
}) {
  final tall = stage.height > stage.width * 1.1;
  final rows = tall ? 9 : 6;
  final rowH = stage.height / rows;
  for (var k = 0; k < rows; k++) {
    final outline = k.isOdd;
    final style = TextStyle(
      fontFamily: face,
      fontSize: rowH * 0.84,
      fontWeight: FontWeight.w900,
      fontVariations: const [FontVariation('wght', 900)],
      letterSpacing: -rowH * 0.02,
      height: 1,
    );
    final unit = _unit('$phrase  •  ', style);
    // Risen into its row, a beat after the row above.
    final start = since + k * 0.05;
    final rise = Ease.out.transform(((t - start) / 0.55).clamp(0.0, 1.0));
    if (rise <= 0) continue;
    final lit =
        1 - Ease.inOut.transform(((t - start - 0.15) / 0.6).clamp(0, 1));
    final c = Color.lerp(color, flash.withValues(alpha: 0.3), lit)!;
    final paint = Paint()
      ..color = c.withValues(alpha: c.a * strength)
      ..style = outline ? PaintingStyle.stroke : PaintingStyle.fill
      ..strokeWidth = rowH * 0.012;
    final row = Rect.fromLTWH(0, rowH * k, stage.width, rowH);
    final speed = rowH * (0.22 + 0.04 * (k % 3));
    final w = unit.width;
    var x = ((k.isEven ? -1 : 1) * t * speed) % w - w;
    final y = row.top + (rowH - unit.height) / 2 + (1 - rise) * rowH;
    final painter = TextPainter(
      text: TextSpan(
        text: unit.text,
        style: style.copyWith(foreground: paint),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    canvas
      ..save()
      ..clipRect(row);
    for (; x < stage.width; x += w) {
      painter.paint(canvas, Offset(x, y));
    }
    canvas.restore();
    painter.dispose();
  }
}

/// [text]'s width and height in [style], kept for the next frame.
({String text, double width, double height}) _unit(
  String text,
  TextStyle style,
) {
  final key = '${style.fontFamily}|${style.fontSize}|$text';
  return _units[key] ??= () {
    if (_units.length > 64) _units.clear();
    final p = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final size = (text: text, width: p.width, height: p.height);
    p.dispose();
    return size;
  }();
}

final _units = <String, ({String text, double width, double height})>{};

/// Type Wall's last card: the card's line as a wall behind, the logo
/// stamped in over it, the line in the accent under it, the address under
/// that.
Scene wallEndCard(LookEndCard c) {
  final l = c.length;
  final stage = c.format.logical;
  final tall = c.format.isTall;
  final t = c.look.tokens;
  final brand = c.brand;
  final logo = c.logo;
  final box = c.logoBox(-(tall ? 0.07 : 0.1) - c.lift);
  final phrase = (c.line ?? '').toUpperCase().replaceAll(RegExp(r'[.!]$'), '');
  final line = c.line == null
      ? null
      : Words(
          c.line!.toUpperCase(),
          at: 800.ms,
          reveal: Reveal.words,
          stagger: 90.ms,
          rise: 380.ms,
          align: Alignment.topCenter,
          textAlign: TextAlign.center,
          maxWidth: 0.9,
          offset: c.under(box, gap: 0.03),
          style: c.look.type.line(brand, tall ? 30 : 28, t.accent),
        );
  return Scene(
    name: 'end',
    length: l,
    camera: Camera.tracks(zoom: Track.from(1).to(l, 1.02, Ease.linear)),
    layers: [
      if (phrase.isNotEmpty)
        Layer.timed(
          (time) => CustomPaint(
            painter: _Wall(
              phrase,
              secondsOf(time),
              t.secondary,
              t.accent,
              c.look.type.display ?? brand.display,
            ),
          ),
          // Over the whole frame, and then some: the camera drifts in.
          size: stage * 1.1,
        ),
      if (logo != null)
        Layer.timed(
          logo,
          size: box.size,
          position: box.center - stage.center(Offset.zero),
          motion: Motion(
            scale: Track.from(1.25).hold(200.ms).to(600.ms, 1, Ease.out),
            opacity: Track.from(0).hold(200.ms).to(450.ms, 1, Ease.out),
          ),
        ),
    ],
    words: [
      ?line,
      if (c.url != null)
        Words(
          c.url!,
          at: 1.4.s,
          reveal: Reveal.fade,
          align: Alignment.topCenter,
          textAlign: TextAlign.center,
          offset: c.under(
            line == null ? box : wordsRect(line, c.format),
            gap: 0.025,
          ),
          style: brand.small(tall ? 15 : 16, t.ink.withValues(alpha: 0.8)),
        ),
    ],
  );
}

class _Wall extends CustomPainter {
  final String phrase;
  final double t;
  final Color color, flash;
  final String face;

  const _Wall(this.phrase, this.t, this.color, this.flash, this.face);

  @override
  void paint(Canvas canvas, Size size) => paintWall(
    canvas,
    size,
    phrase,
    t: t,
    since: 0,
    color: color,
    flash: flash,
    face: face,
  );

  @override
  bool shouldRepaint(_Wall old) => old.t != t || old.phrase != phrase;
}
