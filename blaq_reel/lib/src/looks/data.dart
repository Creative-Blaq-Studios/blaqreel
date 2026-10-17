/// Data Panels, worn by a narrated reel.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../backdrop.dart';
import '../camera.dart';
import '../packs/brand.dart';
import '../palette.dart';
import '../scene.dart';
import '../time.dart';
import 'art.dart';
import 'endcard.dart';
import 'look.dart';

/// Data Panels: dashboards float and stack behind a dark phone, and the
/// ground turns from dark to light and back at each chapter (a circle of the
/// new ground opening out from the phone), the panels taking the opposite
/// tone each time. The line sits on a block of the brand's accent, which
/// reads on either; a part lifted off the screen flies out of the phone to
/// sit by the line as a callout. A `count` or a `pill` fits it as it is.
/// From dashboard-heavy product launches.
Look dataLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF);
  final tall = ctx.tall;
  final onAccent = _readable(brand.accent, brand);
  final grounds = _grounds(brand);
  final look = Look(
    info: lookInfo('data')!,
    tokens: LookTokens(
      ground: Backdrop(
        top: grounds.dark[0],
        bottom: grounds.dark[1],
        vignette: 0.3,
        light: false,
      ),
      ink: onAccent,
      accent: brand.accent,
      secondary: mixed(brand.accent, white, 0.4),
      // The line on the brand's accent: it reads on a dark ground and on a
      // light one.
      plate: brand.accent,
      plateRadius: 0.22,
      typeBox: grounds.dark[0],
      typeInk: brand.palette.dark.ink,
      marker: onAccent.withValues(alpha: 0.2),
      onAccent: onAccent,
    ),
    type: const LookType(
      weight: 800,
      tracking: -0.03,
      height: 1.06,
      size: LookSizes(wide: 1.04),
      label: false,
    ),
    device: LookDevice(
      body: _neutral(brand, 7),
      shadow: 0.9,
      tilt: 8,
      turn: -17,
      roll: -1,
      sway: 2,
      period: 11,
    ),
    camera: const LookCamera(
      driftFrom: 0.98,
      driftTo: 1.04,
      focusZoom: 1.45,
      liftZoom: 1,
      liftHeight: 120,
      dim: 0.36,
      aperture: 0.9,
      depth: 40,
      lift: LiftStyle.fly,
    ),
    props: LookProps(
      behind: (canvas, stage, f) => _behind(canvas, stage, f, tall, brand),
    ),
    end: dataEndCard,
  );
  final ground = ctx.ground;
  return ground == null ? look : look.onGround(ground, brand);
}

/// The two grounds the look turns between, in the app's own neutrals: its
/// palette on a dark ground and on a light one, each top and foot.
({List<Color> dark, List<Color> light}) _grounds(Brand brand) {
  final d = brand.palette.dark, l = brand.palette.light;
  return (
    dark: [ReelPalette.mix(d.base, d.surface, 0.3), d.baseDeep],
    light: [l.base, l.baseDeep],
  );
}

/// A tone of the app's neutrals, 0 black to 100 white.
Color _neutral(Brand brand, double tone) =>
    ReelPalette.atTone(brand.palette.light.base, tone);

/// The brand's ink or paper, whichever reads better on [bg]; plain black or
/// white where neither reaches 4.5:1.
Color _readable(Color bg, Brand brand) {
  double contrast(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
  }

  final best = [brand.ink, brand.paper]
    ..sort((a, b) => contrast(b, bg).compareTo(contrast(a, bg)));
  if (contrast(best.first, bg) >= 4.5) return best.first;
  return contrast(const Color(0xFF000000), bg) >= contrast(_white, bg)
      ? const Color(0xFF000000)
      : _white;
}

const _white = Color(0xFFFFFFFF);

/// Where the ground is turning from and to (0 dark, 1 light), and how far
/// the new one has opened: it flips at each chapter, light on every second.
(double, double, double) _flip(LookFrame f) {
  final cs = f.chapters;
  final k = f.chapter;
  if (cs.isEmpty || f.t < cs.first - 1e-6) return (0, 0, 1);
  double light(int i) => i < 0 ? 0 : (i.isOdd ? 1 : 0);
  return (light(k - 1), light(k), smooth((f.t - cs[k]) / 0.8));
}

void _behind(Canvas canvas, Size stage, LookFrame f, bool tall, Brand brand) {
  final k = f.strength;
  if (k <= 0) return;
  final (from, to, p) = _flip(f);
  final all = Offset.zero & stage;
  final grounds = _grounds(brand);
  canvas.saveLayer(all, Paint()..color = Color.fromRGBO(0, 0, 0, k));
  void ground(double light) => canvas.drawRect(
    all,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: light > 0.5 ? grounds.light : grounds.dark,
      ).createShader(all),
  );
  ground(from);
  if (to != from && p > 0) {
    // The new ground opens out from the phone.
    final c = f.phone.center;
    final far = [
      (c - all.topLeft).distance,
      (c - all.topRight).distance,
      (c - all.bottomLeft).distance,
      (c - all.bottomRight).distance,
    ].reduce(math.max);
    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: c, radius: far * p)),
    );
    ground(to);
    canvas.restore();
  }
  // How light the ground is now, for the panels: they take the other tone.
  final light = from + (to - from) * p;
  final spread = 0.82 + 0.18 * light;
  final sites = tall
      ? const [
          (-250.0, -250.0, -150.0, 620.0, 400.0),
          (270.0, 50.0, -230.0, 620.0, 400.0),
          (-130.0, 540.0, -310.0, 580.0, 370.0),
        ]
      : const [
          (430.0, -170.0, -150.0, 620.0, 400.0),
          (570.0, 130.0, -270.0, 620.0, 400.0),
          (-440.0, 340.0, -210.0, 560.0, 360.0),
        ];
  for (final (i, s) in sites.indexed.toList().reversed) {
    final bob = math.sin(f.t * 0.6 + i * 2.1) * 10;
    final size = Size(s.$4, s.$5);
    final m = f.plane(
      size,
      across: s.$1 * spread,
      down: s.$2 * spread + bob,
      toward: s.$3,
      stage: stage,
    );
    canvas.save();
    canvas.transform(m.storage);
    _window(canvas, size, i, light, brand, f.t);
    canvas.restore();
  }
  canvas.restore();
}

/// One dashboard window in [size]: a panel of the tone against the ground
/// ([light] is how light the ground is), with a bar and a side menu, tiles
/// of figures, a chart and a few rows. No words: the shapes of a dashboard.
void _window(
  Canvas canvas,
  Size size,
  int seed,
  double light,
  Brand brand,
  double t,
) {
  final accent = brand.accent;
  final w = size.width, h = size.height;
  // On a light ground the panel is dark, and the other way about.
  final dark = light > 0.5;
  Color tone(Color onLight, Color onDark) =>
      mixed(onLight, onDark, smooth((light - 0.2) / 0.6));
  Color grey(double t) => _neutral(brand, t);
  final panel = tone(grey(99), grey(12));
  final tile = tone(grey(95), grey(17));
  final line = tone(grey(83), grey(28));
  final strong = tone(grey(22), grey(90));
  final shell = RRect.fromRectAndRadius(
    Offset.zero & size,
    Radius.circular(h * 0.035),
  );
  // Its shadow on whatever lies behind.
  canvas.drawRRect(
    shell.shift(Offset(0, h * 0.04)),
    Paint()
      ..color = const Color(0xFF000000).withValues(alpha: dark ? 0.5 : 0.28)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.05),
  );
  canvas.drawRRect(shell, Paint()..color = panel);
  canvas.drawRRect(
    shell,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = line.withValues(alpha: 0.7),
  );
  final stroke = Paint()
    ..strokeCap = StrokeCap.round
    ..strokeWidth = h * 0.014;
  // The top bar: three dots, a search pill, a round avatar.
  final bar = h * 0.11;
  for (var i = 0; i < 3; i++) {
    canvas.drawCircle(
      Offset(h * 0.045 + i * h * 0.035, bar / 2),
      h * 0.009,
      Paint()..color = line,
    );
  }
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(w * 0.5, bar / 2),
        width: w * 0.3,
        height: h * 0.04,
      ),
      Radius.circular(h * 0.02),
    ),
    Paint()..color = tile,
  );
  canvas.drawCircle(
    Offset(w - h * 0.06, bar / 2),
    h * 0.025,
    Paint()..color = accent,
  );
  canvas.drawLine(Offset(0, bar), Offset(w, bar), stroke..color = line);
  // The side menu.
  final side = w * 0.17;
  for (var i = 0; i < 6; i++) {
    final y = bar + h * 0.06 + i * h * 0.075;
    if (i == 1) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(h * 0.025, y - h * 0.026, side - h * 0.05, h * 0.052),
          Radius.circular(h * 0.016),
        ),
        Paint()..color = accent.withValues(alpha: 0.28),
      );
    }
    canvas.drawLine(
      Offset(h * 0.05, y),
      Offset(h * 0.05 + (side - h * 0.1) * (0.5 + 0.4 * scatter(seed + i)), y),
      stroke..color = i == 1 ? strong : line,
    );
  }
  // Tiles of figures.
  final body = Rect.fromLTRB(side + h * 0.03, bar + h * 0.05, w - h * 0.03, h);
  final tw = (body.width - h * 0.04) / 3;
  for (var i = 0; i < 3; i++) {
    final r = Rect.fromLTWH(
      body.left + i * (tw + h * 0.02),
      body.top,
      tw,
      h * 0.17,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, Radius.circular(h * 0.02)),
      Paint()..color = tile,
    );
    canvas.drawLine(
      r.topLeft + Offset(h * 0.03, h * 0.04),
      r.topLeft + Offset(h * 0.03 + tw * 0.3, h * 0.04),
      stroke..color = line,
    );
    canvas.drawLine(
      r.topLeft + Offset(h * 0.03, h * 0.1),
      r.topLeft +
          Offset(h * 0.03 + tw * (0.35 + 0.2 * scatter(seed * 5 + i)), h * 0.1),
      stroke
        ..strokeWidth = h * 0.03
        ..color = i == 0 ? accent : strong,
    );
    stroke.strokeWidth = h * 0.014;
  }
  // A chart: bars, and a line over them.
  final chart = Rect.fromLTWH(
    body.left,
    body.top + h * 0.21,
    body.width * 0.62,
    h * 0.34,
  );
  canvas.drawRRect(
    RRect.fromRectAndRadius(chart, Radius.circular(h * 0.02)),
    Paint()..color = tile,
  );
  const n = 12;
  final bw = chart.width / n;
  final pts = <Offset>[];
  for (var i = 0; i < n; i++) {
    final v = 0.25 + 0.6 * scatter(seed * 13 + i) + 0.05 * math.sin(t + i);
    final r = Rect.fromLTWH(
      chart.left + i * bw + bw * 0.22,
      chart.bottom - h * 0.03 - (chart.height - h * 0.07) * v.clamp(0.1, 0.95),
      bw * 0.56,
      (chart.height - h * 0.07) * v.clamp(0.1, 0.95),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, Radius.circular(bw * 0.18)),
      Paint()..color = i == 8 ? accent : line.withValues(alpha: 0.85),
    );
    pts.add(Offset(r.center.dx, r.top - h * 0.03));
  }
  final trend = Path()..moveTo(pts.first.dx, pts.first.dy);
  for (var i = 1; i < pts.length; i++) {
    trend.lineTo(pts[i].dx, pts[i].dy);
  }
  canvas.drawPath(
    trend,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.009
      ..strokeJoin = StrokeJoin.round
      ..color = strong.withValues(alpha: 0.7),
  );
  // A ring beside it.
  final ring = Rect.fromCenter(
    center: Offset(body.right - body.width * 0.17, chart.center.dy),
    width: h * 0.26,
    height: h * 0.26,
  );
  var a = -math.pi / 2;
  for (final (share, color) in [(0.5, accent), (0.3, strong), (0.2, line)]) {
    final sweep = math.pi * 2 * share;
    canvas.drawArc(
      ring,
      a + 0.05,
      sweep - 0.1,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.04
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
    a += sweep;
  }
  // A few table rows.
  for (var i = 0; i < 3; i++) {
    final y = chart.bottom + h * 0.07 + i * h * 0.065;
    canvas.drawLine(
      Offset(body.left, y),
      Offset(body.left + body.width * (0.5 + 0.3 * scatter(seed * 3 + i)), y),
      stroke
        ..strokeWidth = h * 0.016
        ..color = i == 0 ? strong : line,
    );
    canvas.drawLine(
      Offset(body.right - body.width * 0.16, y),
      Offset(body.right - h * 0.02, y),
      stroke..color = line,
    );
  }
}

/// Data Panels' last card: the logo over a stack of dark dashboards that
/// float and settle, the line and the address under it.
Scene dataEndCard(LookEndCard c) {
  final tall = c.format.isTall;
  return artEndCard(
    c,
    art: [
      FrameArt((canvas, stage, t) {
        final s = secondsOf(t);
        final k = smooth(s / 0.9);
        final f = LookFrame(
          look: c.look,
          t: s,
          strength: k,
          phone: Rect.fromCenter(
            center: stage.center(Offset.zero),
            width: stage.width * 0.3,
            height: stage.height * 0.6,
          ),
          pose: CameraPose(tilt: 8, turn: -17, zoom: tall ? 0.44 : 0.36),
        );
        final sites = tall
            ? const [
                (-250.0, -380.0, -200.0, 620.0, 400.0),
                (260.0, -150.0, -260.0, 620.0, 400.0),
                (-170.0, 330.0, -320.0, 580.0, 370.0),
              ]
            : const [
                (-720.0, -130.0, -200.0, 620.0, 400.0),
                (730.0, 150.0, -260.0, 620.0, 400.0),
                (-80.0, 450.0, -320.0, 560.0, 360.0),
              ];
        for (final (i, site) in sites.indexed.toList().reversed) {
          final size = Size(site.$4, site.$5);
          final m = f.plane(
            size,
            across: site.$1 * (0.8 + 0.2 * k),
            down: site.$2 * (0.8 + 0.2 * k) + math.sin(s * 0.6 + i * 2.1) * 10,
            toward: site.$3,
            stage: stage,
          );
          canvas.save();
          canvas.transform(m.storage);
          canvas.saveLayer(
            Offset.zero & size,
            Paint()..color = Color.fromRGBO(0, 0, 0, 0.5 * k),
          );
          // Dark panels, so a light logo reads across them.
          _window(canvas, size, i, 1, c.brand, s);
          canvas.restore();
          canvas.restore();
        }
      }),
    ],
  );
}
