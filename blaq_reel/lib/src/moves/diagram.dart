import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/widgets.dart';

import '../layer.dart';
import '../looks/look.dart';
import '../packs/brand.dart';
import '../time.dart';
import 'diagram_spec.dart';

export 'diagram_spec.dart';

/// Something drawn flat in the frame, beside the phone, out of copies of the
/// parts of a scene's screens: a product diagram.
///
/// The stage finds each of [parts] in its screen once (every match, for a
/// part named for all of them), copies it as the screen draws it, and from
/// [at] to [until] calls [build] with the copies and where each sits in the
/// frame at that moment, so a copy can rise out of the phone and travel.
abstract class FrameDiagram {
  /// A diagram.
  const FrameDiagram();

  /// What it copies out of the scene's screens.
  List<DiagramPart> get parts;

  /// When it starts, on the scene's clock.
  Duration get at;

  /// When it has gone.
  Duration get until;

  /// The diagram at [t] on a stage of [stage] size; [copies] has, for each
  /// of [parts] in order, its copies (several for a part named for every
  /// match).
  Widget build(Duration t, Size stage, List<List<DiagramCopy>> copies);
}

/// A part of one of a scene's screens that a [FrameDiagram] copies.
class DiagramPart {
  /// The screen's layer in its scene.
  final int layer;

  /// The part; null copies the whole screen.
  final Pick? pick;

  /// Whether every match of [pick] is copied (up to twelve), in the order
  /// the screen builds them, rather than the one [pick] names.
  final bool every;

  /// A part.
  const DiagramPart(this.layer, {this.pick, this.every = false});
}

/// A copy of a screen's part, as a [FrameDiagram] is handed it.
class DiagramCopy {
  /// The copy, laid out at [size]: it follows the screen's widget, so it
  /// shows what the screen shows now.
  final Widget child;

  /// Its size, in the screen's units.
  final Size size;

  /// Where the part sits in the frame at this moment, on its screen.
  final Rect onStage;

  /// How much its screen shows at this moment, 0 to 1: a copy whose screen
  /// is not showing should not rise out of the phone.
  final double shown;

  /// The colour the screen paints behind it.
  final Color ground;

  /// The words in it, in the order the screen builds them.
  final List<String> texts;

  /// The screen's corner radius, for a whole screen; 0 for a part.
  final double radius;

  /// A copy.
  const DiagramCopy({
    required this.child,
    required this.size,
    required this.onStage,
    this.shown = 1,
    this.ground = const Color(0xFFFFFFFF),
    this.texts = const [],
    this.radius = 0,
  });
}

/// A diagram's colours and type, from the look in force: what it draws
/// reads on that look's ground, light or dark.
class DiagramStyle {
  /// What the diagram sits on: the look's ground, mid-way.
  final Color ground;

  /// Words and lines on the ground.
  final Color ink;

  /// The look's accent, for fills and glows.
  final Color accent;

  /// The accent made to stand 3:1 off the ground, for lines and words in
  /// it.
  final Color mark;

  /// Words on the accent.
  final Color onAccent;

  /// Chips, nodes and the label's plate, and the words on them.
  final Color card, cardInk;

  /// How strong shadows are, 1 as Clean Studio, 0 none.
  final double shadow;

  /// A glow round cards in this colour, on a look whose phone glows.
  final Color? glow;

  /// The text face, and the display face for figures.
  final String? textFace, displayFace;

  /// The weight the look sets its line in.
  final double weight;

  /// Words in capitals.
  final bool upper;

  /// The size of a caption, in the frame's units; the rest scale from it.
  final double size;

  /// A style.
  const DiagramStyle({
    required this.ground,
    required this.ink,
    required this.accent,
    required this.mark,
    required this.onAccent,
    required this.card,
    required this.cardInk,
    this.shadow = 1,
    this.glow,
    this.textFace,
    this.displayFace,
    this.weight = 700,
    this.upper = false,
    this.size = 9,
  });

  /// The style of [look] for [brand], captions [size] high.
  factory DiagramStyle.of(Look look, Brand brand, {double size = 9}) {
    final tk = look.tokens;
    final ground = Color.lerp(tk.ground.top, tk.ground.bottom, 0.5)!;
    final card = Color.alphaBlend(
      tk.plate.withValues(alpha: math.max(tk.plate.a, 0.96)),
      ground,
    );
    final cardInk = readableOf(brand.ink, brand.paper, card);
    return DiagramStyle(
      ground: ground,
      ink: tk.ink,
      accent: tk.accent,
      mark: standOff(tk.accent, ground, 3),
      onAccent: tk.onAccent ?? readableOf(brand.ink, brand.paper, tk.accent),
      card: card,
      cardInk: cardInk,
      shadow: look.device.shadow,
      glow: look.device.glow,
      textFace: look.type.text ?? brand.text,
      displayFace: look.type.display ?? brand.display,
      weight: look.type.weight,
      upper: look.type.upper,
      size: size,
    );
  }

  /// Whether the ground is light.
  bool get light => ground.computeLuminance() > 0.4;

  /// Words in the text face, [scale] times a caption, in [color].
  TextStyle text(Color color, {double scale = 1, FontWeight? weight}) =>
      TextStyle(
        fontFamily: textFace,
        fontSize: size * scale,
        fontWeight: weight ?? FontWeight.w600,
        color: color,
        height: 1.15,
        letterSpacing: size * scale * -0.005,
      );

  /// Figures and headlines in the display face, [scale] times a caption.
  TextStyle display(Color color, {double scale = 1}) {
    final w = weight.round();
    return TextStyle(
      fontFamily: displayFace,
      fontSize: size * scale,
      fontWeight: FontWeight.values[(w ~/ 100 - 1).clamp(0, 8)],
      fontVariations: [FontVariation('wght', weight)],
      color: color,
      height: 1.1,
      letterSpacing: size * scale * -0.01,
    );
  }

  /// [s] as the look sets it.
  String cased(String s) => upper ? s.toUpperCase() : s;
}

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

/// Whichever of [a] and [b] reads better on [bg].
Color readableOf(Color a, Color b, Color bg) =>
    _contrast(a, bg) >= _contrast(b, bg) ? a : b;

/// [c] darkened (on a light [bg]) or lightened (on a dark one), its hue
/// kept, until it stands [ratio]:1 off [bg].
Color standOff(Color c, Color bg, double ratio) {
  if (_contrast(c, bg) >= ratio) return c;
  final dark = bg.computeLuminance() > 0.4;
  final hsl = HSLColor.fromColor(c);
  var l = hsl.lightness;
  var out = c;
  for (var i = 0; i < 100 && _contrast(out, bg) < ratio; i++) {
    l = (l + (dark ? -0.01 : 0.01)).clamp(0.0, 1.0);
    out = hsl.withLightness(l).toColor();
    if (l <= 0 || l >= 1) break;
  }
  return out;
}

/// Where a diagram goes in a frame, and how the phone makes room for it:
/// [scale] and [shift] are what the camera does to the phone while it
/// shows, [area] where the diagram is drawn.
class DiagramRoom {
  /// How much the phone shrinks, 1 not at all.
  final double scale;

  /// How far the phone moves, in the frame's units.
  final Offset shift;

  /// Where the diagram is drawn, in the frame's units.
  final Rect area;

  /// Whether it needs a panel under it: the screen fills the frame, so it
  /// sits over the app.
  final bool panel;

  /// Room.
  const DiagramRoom({
    required this.scale,
    required this.shift,
    required this.area,
    this.panel = false,
  });

  /// Where the phone is when it has made room, from [phone] at rest.
  Rect phoneIn(Rect phone) => Rect.fromCenter(
    center: phone.center + shift,
    width: phone.width * scale,
    height: phone.height * scale,
  );
}

/// A [DiagramRoom] worked out from [work] when it is read, and again
/// whenever fonts have loaded since: the words it keeps clear of are then
/// measured in the type they are drawn in, which a reel's host loads after
/// the reel is built.
class LiveRoom implements DiagramRoom {
  /// Works the room out.
  final DiagramRoom Function() work;

  DiagramRoom? _room;
  int _fonts = -1;

  /// A room worked out as it is read.
  LiveRoom(this.work);

  /// The room as things stand.
  DiagramRoom get now {
    final fonts = _fontLoads();
    if (_room == null || fonts != _fonts) {
      _room = work();
      _fonts = fonts;
    }
    return _room!;
  }

  @override
  double get scale => now.scale;

  @override
  Offset get shift => now.shift;

  @override
  Rect get area => now.area;

  @override
  bool get panel => now.panel;

  @override
  Rect phoneIn(Rect phone) => now.phoneIn(phone);
}

var _loads = 0;
var _listening = false;

/// How many times fonts have changed since this was first asked.
int _fontLoads() {
  if (!_listening) {
    _listening = true;
    PaintingBinding.instance.systemFonts.addListener(() => _loads++);
  }
  return _loads;
}

/// The room a diagram takes in a [stage] whose words keep inside [safe]
/// (fractions of each edge), with the phone at rest at [phone] and the
/// spoken line, the step label and any other words at [avoid].
///
/// - **Wide** frames: the phone shrinks to 0.9 and moves left (at most 7.5%
///   of the frame, never nearer the words than a gap), and the diagram takes
///   the column on its right.
/// - **Tall** frames (9:16 and 4:5): the phone shrinks (to 0.6, and 0.7 in
///   4:5) under its top edge, and the diagram takes the band under it, above
///   the line's plate.
/// - **Square**: the phone shrinks to 0.78 into its top right corner.
/// - A screen that **fills the frame** stays; the diagram goes in the
///   largest place clear of the words, on a panel.
///
/// In every case the area is the largest place left beside, above or below
/// the phone, clear of [avoid]. With [panel] (a look that paints its own
/// props round the phone) the diagram sits on a panel wherever it is.
DiagramRoom diagramRoom({
  required Size stage,
  required EdgeInsets safe,
  required Rect phone,
  List<Rect> avoid = const [],
  bool panel = false,
}) {
  final w = stage.width, h = stage.height, aspect = h / w;
  final gap = stage.shortestSide * 0.03;
  final edge = stage.shortestSide * 0.04;
  final frame = Rect.fromLTRB(edge, edge, w - edge, h - edge);
  final safeArea = Rect.fromLTRB(
    w * safe.left,
    h * safe.top,
    w * (1 - safe.right),
    h * (1 - safe.bottom),
  );
  final clear = [for (final a in avoid) a.inflate(gap)];
  final fills = phone.width >= w * 0.9 || phone.height >= h * 1.05;
  final top = math.max(frame.top, safeArea.top);
  final bottom = math.min(frame.bottom, safeArea.bottom);
  final left = math.max(frame.left, safeArea.left);
  final right = aspect > 1.1 ? safeArea.right : frame.right;

  // The best place with the phone shrunk by [scale] and moved by [shift].
  ({Rect? area, double score}) placed(double scale, Offset shift) {
    final moved = Rect.fromCenter(
      center: phone.center + shift,
      width: phone.width * scale,
      height: phone.height * scale,
    );
    final candidates = fills
        ? [Rect.fromLTRB(left, top, right, bottom)]
        : [
            Rect.fromLTRB(moved.right + gap, top, right, bottom),
            Rect.fromLTRB(left, top, moved.left - gap, bottom),
            Rect.fromLTRB(left, moved.bottom + gap, right, bottom),
            Rect.fromLTRB(left, top, right, moved.top - gap),
          ];
    Rect? best;
    var score = 0.0;
    for (var c in candidates) {
      for (final a in clear) {
        c = _outside(c, a);
        if (c.isEmpty) break;
      }
      if (c.width <= 0 || c.height <= 0) continue;
      final s =
          c.width *
          c.height *
          (c.shortestSide / (stage.shortestSide * 0.3)).clamp(0.0, 1.0);
      if (s > score) {
        score = s;
        best = c;
      }
    }
    return (area: best, score: score);
  }

  final tries = <(double, Offset)>[];
  if (fills) {
    tries.add((1, Offset.zero));
  } else if (aspect > 1.1) {
    final scale = aspect > 1.5 ? 0.6 : 0.7;
    tries.add((scale, Offset(0, -(1 - scale) * phone.height / 2)));
  } else if (aspect < 0.8) {
    const scale = 0.9;
    final half = phone.width * scale / 2;
    // As far left as the words beside it allow...
    final words = avoid.where((a) => a.center.dx < phone.center.dx);
    final wordsEnd = words.isEmpty
        ? safeArea.left
        : words.map((a) => a.right).reduce(math.max);
    final need = wordsEnd + gap * 2 - phone.center.dx + half;
    tries.add((scale, Offset(math.min(0, math.max(-0.075 * w, need)), 0)));
    // ...or, for a phone a look has set further right than the layout's
    // (its centre past 70% of the frame), out to the edge.
    final toEdge = frame.right - gap - (phone.center.dx + half);
    if (phone.center.dx > w * 0.7 && toEdge > 0) {
      tries.add((scale, Offset(toEdge, 0)));
    }
  } else {
    const scale = 0.78;
    tries.add((
      scale,
      Offset((1 - scale) * phone.width / 2, -(1 - scale) * phone.height / 2),
    ));
  }
  var pick = tries.first;
  var found = placed(pick.$1, pick.$2);
  for (final t in tries.skip(1)) {
    final other = placed(t.$1, t.$2);
    if (other.score > found.score * 1.05) {
      pick = t;
      found = other;
    }
  }
  return DiagramRoom(
    scale: pick.$1,
    shift: pick.$2,
    area:
        found.area ??
        Rect.fromLTRB(left, top, right, top + (bottom - top) * 0.4),
    panel: fills || panel,
  );
}

/// The largest part of [r] clear of [a].
Rect _outside(Rect r, Rect a) {
  if (!r.overlaps(a)) return r;
  final parts = [
    Rect.fromLTRB(r.left, r.top, r.right, math.min(r.bottom, a.top)),
    Rect.fromLTRB(r.left, math.max(r.top, a.bottom), r.right, r.bottom),
    Rect.fromLTRB(r.left, r.top, math.min(r.right, a.left), r.bottom),
    Rect.fromLTRB(math.max(r.left, a.right), r.top, r.right, r.bottom),
  ].where((p) => p.width > 0 && p.height > 0);
  if (parts.isEmpty) return Rect.zero;
  return parts.reduce(
    (x, y) => x.width * x.height >= y.width * y.height ? x : y,
  );
}

// ── Motion ─────────────────────────────────────────────────────────────

/// How a diagram comes and goes: 0 before [at], 1 once arrived (0.3 s),
/// back to 0 over [diagramLeave] from [until] less that.
double diagramShown(Duration t, Duration at, Duration until) {
  final leave = until - 400.ms;
  return progress(t, at, at + 300.ms, curve: Ease.out) *
      (1 - progress(t, leave, until, curve: Curves.easeInCubic));
}

/// A point bowed along the way from [a] to [b] at [p] (0 to 1): lifted by
/// [bow] at the middle, so things travel in an arc rather than a line.
Offset bowed(Offset a, Offset b, double p, double bow) =>
    Offset.lerp(a, b, p)! + Offset(0, -bow * math.sin(math.pi * p));

/// A rect grown and moved: [r] scaled by [s] about its centre.
Rect scaled(Rect r, double s) =>
    Rect.fromCenter(center: r.center, width: r.width * s, height: r.height * s);

/// A piece of a diagram as drawn at one moment: where its box is in the
/// frame, how it is turned and how strongly it shows.
class PiecePose {
  /// Its box, in the frame's units.
  final Rect box;

  /// Its turn, in radians.
  final double angle;

  /// How strongly it shows, 0 to 1.
  final double opacity;

  /// How far it has risen, 0 to 1: its shadow spreads with it.
  final double lift;

  /// A pose.
  const PiecePose(this.box, {this.angle = 0, this.opacity = 1, this.lift = 1});
}

// ── Drawing ────────────────────────────────────────────────────────────

/// A copy of a part drawn on its own tile: the colour its screen paints
/// behind it, rounded, with a soft shadow, the copy scaled to the tile.
class DiagramTile extends StatelessWidget {
  /// The copy.
  final DiagramCopy copy;

  /// Where and how.
  final PiecePose pose;

  /// The style, for the shadow and a glow.
  final DiagramStyle style;

  /// A ring round it in this colour, at this strength (a lit node).
  final Color? ring;

  /// How strong the ring is, 0 to 1.
  final double ringStrength;

  /// How much it is dimmed toward the ground, 0 to 1.
  final double dim;

  /// A tile.
  const DiagramTile({
    super.key,
    required this.copy,
    required this.pose,
    required this.style,
    this.ring,
    this.ringStrength = 0,
    this.dim = 0,
  });

  @override
  Widget build(BuildContext context) {
    final b = pose.box;
    final radius = copy.radius > 0
        ? copy.radius * b.width / copy.size.width
        : math.min(b.shortestSide * 0.22, b.width * 0.06 + 2);
    return Positioned.fromRect(
      rect: b.inflate(radius + 12),
      child: Opacity(
        opacity: pose.opacity.clamp(0.0, 1.0),
        child: Transform.rotate(
          angle: pose.angle,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _TilePainter(
                    inset: radius + 12,
                    radius: radius,
                    fill: copy.ground,
                    style: style,
                    lift: pose.lift,
                    ring: ring,
                    ringStrength: ringStrength,
                  ),
                ),
              ),
              Positioned(
                left: radius + 12,
                top: radius + 12,
                width: b.width,
                height: b.height,
                child: ClipRSuperellipse(
                  borderRadius: BorderRadius.circular(radius),
                  child: FittedBox(
                    fit: BoxFit.fill,
                    child: SizedBox.fromSize(
                      size: copy.size,
                      child: copy.child,
                    ),
                  ),
                ),
              ),
              if (dim > 0)
                Positioned(
                  left: radius + 12,
                  top: radius + 12,
                  width: b.width,
                  height: b.height,
                  child: CustomPaint(
                    painter: _DimPainter(
                      radius,
                      style.ground.withValues(alpha: 0.62 * dim),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TilePainter extends CustomPainter {
  final double inset, radius, lift, ringStrength;
  final Color fill;
  final DiagramStyle style;
  final Color? ring;

  const _TilePainter({
    required this.inset,
    required this.radius,
    required this.fill,
    required this.style,
    required this.lift,
    this.ring,
    this.ringStrength = 0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final box = (Offset.zero & size).deflate(inset);
    paintCard(
      canvas,
      box,
      radius: radius,
      fill: fill,
      style: style,
      lift: lift,
      ring: ring,
      ringStrength: ringStrength,
    );
  }

  @override
  bool shouldRepaint(_TilePainter old) =>
      old.lift != lift ||
      old.fill != fill ||
      old.ringStrength != ringStrength ||
      old.ring != ring ||
      old.inset != inset ||
      old.radius != radius;
}

class _DimPainter extends CustomPainter {
  final double radius;
  final Color color;

  const _DimPainter(this.radius, this.color);

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRSuperellipse(
    RSuperellipse.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    ),
    Paint()..color = color,
  );

  @override
  bool shouldRepaint(_DimPainter old) =>
      old.color != color || old.radius != radius;
}

/// A card at [box]: a soft shadow under it as strong as the look's (and as
/// far risen as [lift]), a glow round it on a look that glows, [fill], a
/// hairline edge, and a ring of [ring] at [ringStrength].
void paintCard(
  Canvas canvas,
  Rect box, {
  required double radius,
  required Color fill,
  required DiagramStyle style,
  double lift = 1,
  double opacity = 1,
  Color? ring,
  double ringStrength = 0,
}) {
  if (opacity <= 0) return;
  final shape = RSuperellipse.fromRectAndRadius(box, Radius.circular(radius));
  final s = style.shadow * opacity;
  if (s > 0) {
    final dark = style.light ? 1.0 : 1.6;
    for (final (dy, blur, alpha) in [
      (2.0 + 6 * lift, 4.0 + 10 * lift, 0.16 * dark),
      (1.0, 2.0, 0.08 * dark),
    ]) {
      canvas.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(
          box.shift(Offset(0, dy)),
          Radius.circular(radius),
        ),
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, (alpha * s).clamp(0.0, 1.0))
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur * 0.57735),
      );
    }
  }
  final glow = style.glow;
  if (glow != null) {
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        box.inflate(2),
        Radius.circular(radius + 2),
      ),
      Paint()
        ..color = glow.withValues(alpha: 0.28 * opacity * (0.4 + 0.6 * lift))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
  }
  if (ring != null && ringStrength > 0) {
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        box.inflate(3),
        Radius.circular(radius + 3),
      ),
      Paint()
        ..color = ring.withValues(alpha: 0.45 * ringStrength * opacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
  }
  canvas.drawRSuperellipse(
    shape,
    Paint()..color = fill.withValues(alpha: fill.a * opacity),
  );
  final edge = style.light ? const Color(0x14000000) : const Color(0x1FFFFFFF);
  canvas.drawRSuperellipse(
    RSuperellipse.fromRectAndRadius(box.deflate(0.35), Radius.circular(radius)),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..color = edge.withValues(alpha: edge.a * opacity),
  );
  if (ring != null && ringStrength > 0) {
    final w = math.max(1.4, box.shortestSide * 0.035);
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        box.inflate(w * 0.9),
        Radius.circular(radius + w * 0.9),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..color = ring.withValues(alpha: ringStrength * opacity),
    );
  }
}

/// A chip at [box]: a card with [text] on it, or, blank, the shape of a
/// row (a disc in the accent and two bars); an [amount] sits on its right.
void paintChip(
  Canvas canvas,
  Rect box, {
  required DiagramStyle style,
  String? text,
  String? amount,
  double opacity = 1,
  double lift = 1,
  Color? ring,
  double ringStrength = 0,
}) {
  if (opacity <= 0) return;
  final radius = math.min(box.height * 0.32, 10.0);
  paintCard(
    canvas,
    box,
    radius: radius,
    fill: style.card,
    style: style,
    lift: lift,
    opacity: opacity,
    ring: ring,
    ringStrength: ringStrength,
  );
  final pad = box.height * 0.3;
  final ink = style.cardInk;
  var x = box.left + pad;
  final words = text ?? '';
  if (words.isEmpty && amount == null) {
    // The shape of a row: a disc, a long bar, a short one.
    final d = box.height * 0.46;
    canvas.drawCircle(
      Offset(x + d / 2, box.center.dy),
      d / 2,
      Paint()..color = style.accent.withValues(alpha: 0.85 * opacity),
    );
    x += d + pad * 0.8;
    final bar = Paint()..color = ink.withValues(alpha: 0.2 * opacity);
    final bh = box.height * 0.13;
    final room = box.right - pad - x;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, box.center.dy - bh * 1.6, room * 0.72, bh),
        Radius.circular(bh / 2),
      ),
      bar,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, box.center.dy + bh * 0.6, room * 0.42, bh),
        Radius.circular(bh / 2),
      ),
      bar..color = ink.withValues(alpha: 0.12 * opacity),
    );
    return;
  }
  final size = box.height * 0.36;
  final right = amount == null
      ? null
      : layoutText(
          amount,
          style
              .display(ink, scale: size / style.size)
              .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          opacity: opacity,
        );
  final room = box.right - pad - x - (right == null ? 0 : right.width + pad);
  if (words.isNotEmpty) {
    final base = style.text(
      ink,
      scale: size / style.size,
      weight: FontWeight.w600,
    );
    final left = ArrowWords(
      style.cased(words),
      (part, f) => TextSpan(
        text: part,
        style: base.copyWith(
          fontSize: base.fontSize! * f,
          color: ink.withValues(alpha: ink.a * opacity),
        ),
      ),
      em: base.fontSize!,
      maxWidth: math.max(10, room),
      color: ink,
      opacity: opacity,
    );
    final lx = amount == null ? box.center.dx - left.width / 2 : x;
    left.paint(canvas, Offset(lx, box.center.dy - left.height / 2));
  }
  right?.paint(
    canvas,
    Offset(box.right - pad - right.width, box.center.dy - right.height / 2),
  );
}

/// [text] laid out in [style], faded to [opacity], on one line unless
/// [lines] says more, shrunk to [maxWidth] if it runs wider.
TextPainter layoutText(
  String text,
  TextStyle style, {
  double opacity = 1,
  double? maxWidth,
  bool center = false,
  int lines = 1,
}) {
  final c = style.color ?? const Color(0xFF000000);
  TextPainter lay(TextStyle s) => TextPainter(
    text: TextSpan(
      text: text,
      style: s.copyWith(color: c.withValues(alpha: c.a * opacity)),
    ),
    textDirection: TextDirection.ltr,
    textAlign: center ? TextAlign.center : TextAlign.left,
    maxLines: lines,
    ellipsis: '…',
  )..layout(maxWidth: maxWidth ?? double.infinity);
  var p = lay(style);
  if (maxWidth != null && lines == 1) {
    final wide = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    if (wide.width > maxWidth && wide.width > 0) {
      final f = math.max(0.72, maxWidth / wide.width);
      p = lay(style.copyWith(fontSize: (style.fontSize ?? 14) * f));
    }
  }
  return p;
}

/// An arrow from [a] to [b], drawn as far as [p] (0 to 1) with its head
/// arriving at the end, a [width] stroke in [color].
void paintArrow(
  Canvas canvas,
  Offset a,
  Offset b, {
  required double p,
  required Color color,
  double width = 1.6,
  double opacity = 1,
  double bend = 0,
}) {
  if (p <= 0 || opacity <= 0) return;
  final path = Path()..moveTo(a.dx, a.dy);
  if (bend == 0) {
    path.lineTo(b.dx, b.dy);
  } else {
    final mid = Offset.lerp(a, b, 0.5)!;
    final d = b - a;
    final n = Offset(-d.dy, d.dx) / d.distance;
    final c = mid + n * bend;
    path.quadraticBezierTo(c.dx, c.dy, b.dx, b.dy);
  }
  final head = width * 3.4;
  final metrics = path.computeMetrics().toList();
  if (metrics.isEmpty) return;
  final PathMetric m = metrics.first;
  final shown = (m.length - head * 0.55) * p.clamp(0.0, 1.0);
  final paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = color.withValues(alpha: color.a * opacity);
  canvas.drawPath(m.extractPath(0, math.max(0.01, shown)), paint);
  // The head: two strokes, arriving as the line does.
  final grow = ((p - 0.6) / 0.4).clamp(0.0, 1.0);
  if (grow <= 0) return;
  final at = m.getTangentForOffset(math.max(0.01, shown + head * 0.5));
  if (at == null) return;
  final dir = at.vector / at.vector.distance;
  final tip = at.position;
  final back = dir * (head * grow);
  final side = Offset(-dir.dy, dir.dx) * (head * 0.62 * grow);
  final arrow = Path()
    ..moveTo(tip.dx - back.dx + side.dx, tip.dy - back.dy + side.dy)
    ..lineTo(tip.dx, tip.dy)
    ..lineTo(tip.dx - back.dx - side.dx, tip.dy - back.dy - side.dy);
  canvas.drawPath(arrow, paint);
}

/// A pill at [center] saying [text]: in the card's colours, or in the
/// accent with [accented]; numbers in it set in the mark's colour, and an
/// arrow (`→` or `->`) drawn as a line, whatever the face has. Returns its
/// box.
Rect paintLabel(
  Canvas canvas,
  Offset center,
  String text, {
  required DiagramStyle style,
  double opacity = 1,
  double scale = 1,
  bool accented = false,
  double maxWidth = double.infinity,
}) {
  final ink = accented ? style.onAccent : style.cardInk;
  final figure = accented ? ink : standOff(style.mark, style.card, 3);
  final base = style.text(ink, scale: 1.08 * scale, weight: FontWeight.w700);
  final em = base.fontSize!;
  final padX = em * 0.9, padY = em * 0.5;
  final words = ArrowWords(
    style.cased(text),
    (part, f) => TextSpan(
      children: [
        for (final m in RegExp(r'\d[\d,.]*\d|\d|[^\d]+').allMatches(part))
          TextSpan(
            text: m.group(0),
            style: RegExp(r'^\d').hasMatch(m.group(0)!)
                ? base.copyWith(
                    fontSize: em * f,
                    color: figure.withValues(alpha: figure.a * opacity),
                    fontWeight: FontWeight.w800,
                  )
                : base.copyWith(
                    fontSize: em * f,
                    color: ink.withValues(alpha: ink.a * opacity),
                  ),
          ),
      ],
    ),
    em: em,
    maxWidth: maxWidth - padX * 2,
    color: accented ? ink : style.mark,
    opacity: opacity,
  );
  final box = Rect.fromCenter(
    center: center,
    width: words.width + padX * 2,
    height: words.height + padY * 2,
  );
  if (opacity <= 0) return box;
  paintCard(
    canvas,
    box,
    radius: box.height / 2,
    fill: accented ? style.accent : style.card,
    style: style,
    opacity: opacity,
    lift: 0.6,
  );
  words.paint(
    canvas,
    Offset(box.left + padX, box.center.dy - words.height / 2),
  );
  return box;
}

/// Words with arrows in them, `→` or `->`, the arrows drawn as lines
/// whatever the face has: each run of words is [span] at a size [f] times
/// its own, shrunk (to 0.6 at least) to fit [maxWidth].
class ArrowWords {
  final List<TextPainter> _parts;
  final double _arrow, _stroke;

  /// The arrows' colour, and how strongly they show.
  final Color color;

  /// See [color].
  final double opacity;

  ArrowWords._(
    this._parts,
    this._arrow,
    this._stroke,
    this.color,
    this.opacity,
  );

  /// Lays out [text]; [em] is the type's size, for the arrows.
  factory ArrowWords(
    String text,
    InlineSpan Function(String part, double f) span, {
    required double em,
    required Color color,
    double maxWidth = double.infinity,
    double opacity = 1,
  }) {
    final runs = text.split(RegExp(r'\s*(?:→|->)\s*'));
    ArrowWords lay(double f) => ArrowWords._(
      [
        for (final r in runs)
          TextPainter(
            text: span(r, f),
            textDirection: TextDirection.ltr,
            maxLines: 1,
          )..layout(),
      ],
      em * f * 1.7,
      math.max(1.1, em * f * 0.11),
      color,
      opacity,
    );
    var out = lay(1);
    if (out.width > maxWidth && maxWidth > 0) {
      out = lay(math.max(0.6, maxWidth / out.width));
    }
    return out;
  }

  /// How wide it is.
  double get width =>
      _parts.fold<double>(0, (w, p) => w + p.width) +
      _arrow * (_parts.length - 1);

  /// How tall it is.
  double get height => _parts.map((p) => p.height).reduce(math.max);

  /// Paints it with its top left at [at].
  void paint(Canvas canvas, Offset at) {
    var x = at.dx;
    final y = at.dy + height / 2;
    for (var i = 0; i < _parts.length; i++) {
      final p = _parts[i];
      p.paint(canvas, Offset(x, y - p.height / 2));
      x += p.width;
      if (i == _parts.length - 1) break;
      paintArrow(
        canvas,
        Offset(x + _arrow * 0.2, y),
        Offset(x + _arrow * 0.8, y),
        p: 1,
        color: color,
        width: _stroke,
        opacity: opacity,
      );
      x += _arrow;
    }
  }
}

/// A badge at [center]: a disc in the accent holding [text].
void paintBadge(
  Canvas canvas,
  Offset center,
  String text, {
  required DiagramStyle style,
  required double size,
  double opacity = 1,
  double scale = 1,
}) {
  if (opacity <= 0 || scale <= 0) return;
  final words = layoutText(
    text,
    style
        .display(style.onAccent, scale: size * 0.5 / style.size)
        .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
    opacity: opacity,
  );
  final r = math.max(size / 2, words.width / 2 + size * 0.22) * scale;
  canvas.drawCircle(
    center + const Offset(0, 1.5),
    r,
    Paint()
      ..color = Color.fromRGBO(0, 0, 0, 0.22 * opacity * style.shadow)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
  );
  canvas.drawCircle(
    center,
    r,
    Paint()..color = style.accent.withValues(alpha: opacity),
  );
  canvas.drawCircle(
    center,
    r,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = style.card.withValues(alpha: 0.9 * opacity),
  );
  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.scale(scale);
  words.paint(canvas, Offset(-words.width / 2, -words.height / 2));
  canvas.restore();
}

/// Paints [painter] over the frame: a diagram's drawn parts.
class DiagramPaint extends StatelessWidget {
  /// What paints.
  final void Function(Canvas canvas, Size size) painter;

  /// Something that changes when the painting does.
  final Object stamp;

  /// A painting.
  const DiagramPaint(this.painter, {super.key, required this.stamp});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _FnPainter(painter, stamp), size: Size.infinite);
}

class _FnPainter extends CustomPainter {
  final void Function(Canvas canvas, Size size) fn;
  final Object stamp;

  const _FnPainter(this.fn, this.stamp);

  @override
  void paint(Canvas canvas, Size size) => fn(canvas, size);

  @override
  bool shouldRepaint(_FnPainter old) => old.stamp != stamp;
}

/// The figure in [texts] a row shows: the last of its words that reads as
/// a number (`R420.00`, `-$12.5`, `1 240,50` with [point] `,`), with what
/// is written before it; null when none does.
({double value, String prefix, int decimals})? figureIn(
  List<String> texts, {
  String point = '.',
}) {
  final re = RegExp(r'(-?)([^\d\s-]*)\s?(\d[\d,.\s ]*)');
  for (final t in texts.reversed) {
    final m = re.firstMatch(t.trim());
    if (m == null) continue;
    var digits = m.group(3)!.trim();
    final at = digits.lastIndexOf(point);
    var decimals = 0;
    String whole = digits, frac = '';
    if (at >= 0 && digits.length - at - 1 <= 2) {
      whole = digits.substring(0, at);
      frac = digits.substring(at + 1);
      decimals = frac.length;
    }
    whole = whole.replaceAll(RegExp(r'[^\d]'), '');
    digits = '$whole${frac.isEmpty ? '' : '.$frac'}';
    final v = double.tryParse(digits);
    if (v == null) continue;
    return (
      value: m.group(1) == '-' ? -v : v,
      prefix: m.group(2) ?? '',
      decimals: decimals,
    );
  }
  return null;
}

// ── Pieces ─────────────────────────────────────────────────────────────

/// One of a diagram's pieces as written, and which of the diagram's
/// [FrameDiagram.parts] copies it (null for a chip).
class DiagramSource {
  /// The piece as the spec wrote it.
  final DiagramItem item;

  /// Its part among the diagram's, or null for a chip.
  final int? part;

  /// A source.
  const DiagramSource(this.item, [this.part]);
}

/// A thing a diagram draws: a copy of a part, or a chip.
class DiagramPiece {
  /// The piece as written.
  final DiagramItem item;

  /// The copy; null for a chip.
  final DiagramCopy? copy;

  /// How big it is drawn at a scale of 1, in the screen's units.
  final Size natural;

  /// A piece.
  const DiagramPiece(this.item, this.copy, this.natural);
}

/// The size of a row on a phone, for chips drawn in its place.
const chipSize = Size(393, 62);

/// The pieces [sources] stand for, with [copies] as the stage found them:
/// each copy of a part named for every match (or its first, without
/// [every]), else a chip of [chip] size, at most [most].
List<DiagramPiece> piecesOf(
  List<DiagramSource> sources,
  List<List<DiagramCopy>> copies, {
  bool every = true,
  Size chip = chipSize,
  int most = 12,
}) {
  final out = <DiagramPiece>[];
  for (final s in sources) {
    final found = s.part == null || s.part! >= copies.length
        ? const <DiagramCopy>[]
        : copies[s.part!];
    if (found.isEmpty) {
      out.add(DiagramPiece(s.item, null, chip));
    } else {
      for (final c in every && s.item.every ? found : found.take(1)) {
        out.add(DiagramPiece(s.item, c, c.size));
      }
    }
  }
  return out.take(most).toList();
}

/// [p] drawn at [pose]: its copy on its tile, or its chip.
Widget pieceWidget(
  DiagramPiece p,
  PiecePose pose,
  DiagramStyle style, {
  Key? key,
  Color? ring,
  double ringStrength = 0,
  double dim = 0,
  String? amount,
}) {
  final copy = p.copy;
  if (copy != null) {
    return DiagramTile(
      key: key,
      copy: copy,
      pose: pose,
      style: style,
      ring: ring,
      ringStrength: ringStrength,
      dim: dim,
    );
  }
  final pad = 14.0;
  return Positioned.fromRect(
    key: key,
    rect: pose.box.inflate(pad),
    child: Transform.rotate(
      angle: pose.angle,
      child: DiagramPaint(
        (canvas, size) => paintChip(
          canvas,
          (Offset.zero & size).deflate(pad),
          style: style,
          text: p.item.text ?? p.item.label,
          amount: amount,
          opacity: pose.opacity * (1 - dim * 0.45),
          lift: pose.lift,
          ring: ring,
          ringStrength: ringStrength,
        ),
        stamp: Object.hash(
          pose.box.size,
          pose.opacity,
          pose.lift,
          ringStrength,
          dim,
          amount,
        ),
      ),
    ),
  );
}

/// Boxes for [n] pieces of [natural] size in [columns] columns, as large
/// as fit in [area] (at most [most] times their natural size), rows
/// [spacing] of a piece's height apart, the group centred on [center].
({List<Rect> boxes, double scale, Rect bounds}) gridIn(
  Rect area,
  int n,
  Size natural, {
  required int columns,
  required Offset center,
  double most = 1,
  double spacing = 0.16,
  double columnGap = 0.05,
}) {
  final cols = math.max(1, math.min(columns, n));
  final rows = (n / cols).ceil();
  final gapX = area.width * columnGap;
  final byWidth = (area.width - gapX * (cols - 1)) / cols / natural.width;
  final byHeight =
      area.height / (natural.height * (rows + spacing * (rows - 1)));
  final k = math.max(0.01, math.min(most, math.min(byWidth, byHeight)));
  final w = natural.width * k, h = natural.height * k;
  final total = Size(
    w * cols + gapX * (cols - 1),
    h * rows + h * spacing * (rows - 1),
  );
  final origin = center - Offset(total.width / 2, total.height / 2);
  return (
    boxes: [
      for (var i = 0; i < n; i++)
        Rect.fromLTWH(
          origin.dx + (i ~/ rows) * (w + gapX),
          origin.dy + (i % rows) * h * (1 + spacing),
          w,
          h,
        ),
    ],
    scale: k,
    bounds: origin & total,
  );
}

/// A box of [natural] proportions as large as fits in [room], centred in
/// it, at most [most] times its natural size.
Rect fitIn(Rect room, Size natural, {double most = double.infinity}) {
  final k = math.min(
    most,
    math.min(room.width / natural.width, room.height / natural.height),
  );
  return Rect.fromCenter(
    center: room.center,
    width: natural.width * k,
    height: natural.height * k,
  );
}

/// How far a piece is on its way out of the phone to [slot] at [t]: it
/// rises from [copy]'s place on its screen (when that screen is showing)
/// along a bow, a little larger mid-way; else it pops in at its slot.
/// [from] and [to] bound the journey.
PiecePose arriving(
  Duration t,
  Rect slot, {
  required Duration from,
  required Duration to,
  DiagramCopy? copy,
  double angle = 0,
  double bow = 14,
}) {
  final rises = copy != null && copy.shown > 0.5;
  if (t < from) {
    return rises
        ? PiecePose(copy.onStage, opacity: 1, lift: 0)
        : PiecePose(slot, opacity: 0, lift: 0);
  }
  if (rises) {
    final p = progress(t, from, to, curve: Curves.easeInOutCubic);
    final start = copy.onStage;
    final c = bowed(start.center, slot.center, p, bow);
    final size = Size.lerp(start.size, slot.size, p)!;
    final grow = 1 + 0.06 * math.sin(math.pi * p);
    return PiecePose(
      Rect.fromCenter(
        center: c,
        width: size.width * grow,
        height: size.height * grow,
      ),
      angle: angle * Curves.easeOut.transform(p),
      lift: p,
    );
  }
  final p = progress(t, from, to);
  final s = 0.82 + 0.18 * Ease.pop.transform(p);
  return PiecePose(
    scaled(slot.shift(Offset(0, 6 * (1 - Ease.out.transform(p)))), s),
    angle: angle,
    opacity: Ease.out.transform((p * 2.5).clamp(0.0, 1.0)),
    lift: p,
  );
}
