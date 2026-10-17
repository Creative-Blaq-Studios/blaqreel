/// SaaS Motion, worn by a narrated reel.
library;

import 'dart:math' as math;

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

/// SaaS Motion: an airy gradient of sky, lilac and peach, frosted panels of
/// bare interface floating around a white phone in slight 3D, a pointer
/// doing the work, words rising into place, one long glide of a camera.
/// The phone sits a little small, so chips orbiting it have room. From the
/// launch films of web software.
Look saasLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF);
  const sky = Color(0xFFD5DEFF), lilac = Color(0xFFE6D8FF);
  const peach = Color(0xFFFFDCC8);
  return Look(
    info: lookInfo('saas')!,
    tokens: LookTokens(
      ground: Backdrop(
        top: const Color(0xFFF2F4FF),
        bottom: const Color(0xFFFBF7FF),
        vignette: 0,
        light: true,
        glows: [
          Glow(
            sky.withValues(alpha: 0.95),
            center: const Alignment(-0.75, -0.85),
            radius: 0.62,
            drift: const Offset(0.06, 0.04),
            period: 17,
          ),
          Glow(
            lilac.withValues(alpha: 0.9),
            center: const Alignment(0.85, -0.25),
            radius: 0.55,
            drift: const Offset(0.05, 0.06),
            period: 19,
          ),
          Glow(
            peach.withValues(alpha: 0.85),
            center: const Alignment(0.1, 1.0),
            radius: 0.5,
            drift: const Offset(0.07, 0.03),
            period: 15,
          ),
          Glow(
            brand.accent.withValues(alpha: 0.16),
            center: const Alignment(0.5, 0.1),
            radius: 0.32,
            period: 11,
          ),
        ],
      ),
      ink: brand.ink,
      accent: brand.accent,
      secondary: lilac,
      // Frosted white glass under the line in tall frames.
      plate: white.withValues(alpha: 0.7),
      plateBlur: 18,
      plateRadius: 0.34,
      typeBox: brand.ink,
      typeInk: white,
      marker: brand.accent.withValues(alpha: 0.6),
    ),
    type: const LookType(
      weight: 760,
      tracking: -0.025,
      height: 1.1,
      size: LookSizes(wide: 0.98, square: 0.98),
    ),
    device: const LookDevice(
      body: white,
      shadow: 0.85,
      scale: 0.9,
      tilt: 7,
      turn: -12,
      roll: -1,
      sway: 1.5,
      period: 14,
    ),
    camera: const LookCamera(
      driftFrom: 0.96,
      driftTo: 1.05,
      focusZoom: 1.38,
      liftZoom: 1.2,
      liftHeight: 110,
      dim: 0.16,
      aperture: 0.6,
      depth: 40,
    ),
    props: LookProps(behind: (c, s, f) => saasPanels(c, s, f, brand)),
    end: saasEndCard,
  );
}

/// The kinds of bare interface a SaaS Motion panel shows.
enum _Panel { chart, rows, toggle }

/// Frosted panels of bare interface (a chart, a few rows, a switch)
/// floating around the phone, each turned a little in 3D and bobbing
/// slowly; [frame] places them and fades them with the look.
void saasPanels(Canvas canvas, Size stage, LookFrame frame, Brand brand) {
  final p = frame.phone;
  final tall = stage.height > stage.width * 1.1;
  final h = p.height;
  // Where each sits, in the phone's heights from its centre, its size and
  // its turn (radians about the vertical, then the horizontal).
  final panels = tall
      ? const [
          // Peeking out from behind the phone: a tall frame has little
          // room at its sides.
          (_Panel.chart, Offset(-0.37, -0.3), Size(0.3, 0.18), 0.42, 0.1),
          (_Panel.toggle, Offset(0.38, -0.06), Size(0.28, 0.1), -0.4, -0.08),
          (_Panel.rows, Offset(-0.36, 0.3), Size(0.28, 0.17), 0.36, -0.1),
        ]
      : const [
          (_Panel.chart, Offset(0.5, -0.24), Size(0.4, 0.24), -0.42, 0.1),
          (_Panel.rows, Offset(-0.5, 0.3), Size(0.42, 0.25), 0.38, -0.08),
          (_Panel.toggle, Offset(0.5, 0.3), Size(0.36, 0.13), -0.36, -0.1),
        ];
  for (final (i, (kind, at, size, yaw, pitch)) in panels.indexed) {
    // Each comes in a moment after the last, and bobs on its own clock.
    final shown =
        frame.strength *
        Ease.out.transform(((frame.t - i * 0.25) / 0.8).clamp(0.0, 1.0));
    if (shown <= 0) continue;
    final w = frame.t * 2 * math.pi / (7 + i * 1.7);
    final centre =
        p.center + Offset(at.dx * h, at.dy * h + math.sin(w) * h * 0.012);
    final box = Rect.fromCenter(
      center: Offset.zero,
      width: size.width * h,
      height: size.height * h,
    );
    final m = Matrix4.identity()
      ..setEntry(3, 2, 0.9 / h)
      ..rotateY(yaw + math.sin(w * 0.8) * 0.03)
      ..rotateX(pitch);
    canvas
      ..save()
      ..translate(centre.dx, centre.dy)
      ..transform(m.storage);
    _panel(canvas, box, kind, shown, brand, frame.t + i);
    canvas.restore();
  }
}

/// One frosted panel of [kind] in [box], [shown] of the way in.
void _panel(
  Canvas canvas,
  Rect box,
  _Panel kind,
  double shown,
  Brand brand,
  double t,
) {
  const white = Color(0xFFFFFFFF);
  final r = box.shortestSide * 0.16;
  final shape = RRect.fromRectAndRadius(box, Radius.circular(r));
  Paint blur(Color c, double sigma) => Paint()
    ..color = c
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);
  canvas
    ..drawRRect(
      shape.shift(Offset(0, box.height * 0.12)),
      blur(
        const Color(0xFF3B3F7A).withValues(alpha: 0.13 * shown),
        box.height * 0.16,
      ),
    )
    ..drawRRect(shape, Paint()..color = white.withValues(alpha: 0.78 * shown))
    ..drawRRect(
      shape.deflate(0.6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = white.withValues(alpha: 0.95 * shown),
    );
  final ink = brand.ink.withValues(alpha: 0.16 * shown);
  final accent = brand.accent.withValues(alpha: shown);
  final pad = box.shortestSide * 0.16;
  final inner = box.deflate(pad);
  RRect bar(Rect b) =>
      RRect.fromRectAndRadius(b, Radius.circular(b.shortestSide / 2));
  switch (kind) {
    case _Panel.chart:
      // A label, then bars that grow and settle, the last in the accent.
      canvas.drawRRect(
        bar(
          Rect.fromLTWH(inner.left, inner.top, inner.width * 0.36, pad * 0.5),
        ),
        Paint()..color = ink,
      );
      const heights = [0.35, 0.55, 0.42, 0.7, 0.9];
      final base = inner.bottom, top = inner.top + pad * 1.1;
      final gap = inner.width / heights.length;
      for (final (k, v) in heights.indexed) {
        final grow = Ease.out.transform(((t - k * 0.08) / 0.9).clamp(0.0, 1.0));
        final bh = (base - top) * v * grow;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              inner.left + gap * k + gap * 0.18,
              base - bh,
              gap * 0.64,
              bh,
            ),
            Radius.circular(gap * 0.16),
          ),
          Paint()..color = k == heights.length - 1 ? accent : ink,
        );
      }
    case _Panel.rows:
      // Rows of a list: a dot, a long bar, a short one.
      for (var k = 0; k < 3; k++) {
        final y = inner.top + inner.height * (k + 0.5) / 3;
        final d = inner.height / 3 * 0.42;
        canvas
          ..drawCircle(
            Offset(inner.left + d / 2, y),
            d / 2,
            Paint()..color = k == 0 ? accent : ink,
          )
          ..drawRRect(
            bar(
              Rect.fromLTWH(
                inner.left + d * 1.6,
                y - d * 0.22,
                inner.width * (0.55 - k * 0.08),
                d * 0.44,
              ),
            ),
            Paint()..color = ink,
          )
          ..drawRRect(
            bar(
              Rect.fromLTWH(
                inner.right - inner.width * 0.16,
                y - d * 0.22,
                inner.width * 0.16,
                d * 0.44,
              ),
            ),
            Paint()..color = ink,
          );
      }
    case _Panel.toggle:
      // A label and a switch that turns on.
      final on = Ease.inOut.transform(((t % 6 - 2.2) / 0.35).clamp(0.0, 1.0));
      final th = inner.height * 0.62;
      final track = Rect.fromLTWH(
        inner.right - th * 1.8,
        inner.center.dy - th / 2,
        th * 1.8,
        th,
      );
      canvas
        ..drawRRect(
          bar(
            Rect.fromLTWH(
              inner.left,
              inner.center.dy - pad * 0.25,
              inner.width * 0.45,
              pad * 0.5,
            ),
          ),
          Paint()..color = ink,
        )
        ..drawRRect(bar(track), Paint()..color = Color.lerp(ink, accent, on)!)
        ..drawCircle(
          Offset(
            track.left + th / 2 + (track.width - th) * on,
            track.center.dy,
          ),
          th * 0.4,
          Paint()..color = white.withValues(alpha: shown),
        );
  }
}

/// SaaS Motion's last card: a large frosted panel rises and settles flat,
/// the logo on it, its line rising under the logo, the address under that;
/// two small panels float at its sides.
Scene saasEndCard(LookEndCard c) {
  final l = c.length;
  final stage = c.format.logical;
  final tall = c.format.isTall;
  final t = c.look.tokens;
  final brand = c.brand;
  final logo = c.logo;
  final box = c.logoBox(-(tall ? 0.1 : 0.15) - c.lift);
  final line = c.line == null
      ? null
      : Words(
          c.line!,
          at: 900.ms,
          reveal: Reveal.words,
          stagger: 70.ms,
          rise: 360.ms,
          align: Alignment.topCenter,
          textAlign: TextAlign.center,
          maxWidth: tall ? 0.8 : 0.46,
          offset: c.under(box, gap: 0.03),
          accent: t.ink,
          marker: true,
          markerColor: t.marker ?? t.accent,
          style: c.look.type.line(brand, tall ? 30 : 28, t.ink),
        );
  final url = c.url == null
      ? null
      : Words(
          c.url!,
          at: 1.4.s,
          reveal: Reveal.fade,
          align: Alignment.topCenter,
          textAlign: TextAlign.center,
          offset: c.under(
            line == null ? box : wordsRect(line, c.format),
            gap: 0.025,
          ),
          style: brand.small(tall ? 14 : 15, t.ink.withValues(alpha: 0.62)),
        );
  // The panel holds the logo, the line and the address, and the button
  // with the address under it when there is one.
  final last = url ?? line;
  var bottom = last == null ? box.bottom : wordsRect(last, c.format).bottom;
  if (c.lift > 0) bottom += stage.height * c.lift * (tall ? 2.6 : 1.9);
  final pad = stage.shortestSide * 0.06;
  final panel = Rect.fromLTRB(
    stage.width * (tall ? 0.08 : 0.25),
    box.top - pad,
    stage.width * (tall ? 0.92 : 0.75),
    bottom + pad,
  );
  final rise = Track.from(0).to(800.ms, 1, Ease.out);
  return Scene(
    name: 'end',
    length: l,
    camera: Camera.tracks(zoom: Track.from(1).to(l, 1.025, Ease.linear)),
    layers: [
      Layer.timed(
        (time) => CustomPaint(
          painter: _EndPanels(brand, rise.at(time), secondsOf(time), tall),
        ),
        size: panel.size * _EndPanels.room,
        position: panel.center - stage.center(Offset.zero),
      ),
      if (logo != null)
        Layer.timed(
          logo,
          size: box.size,
          position: box.center - stage.center(Offset.zero),
          motion: Motion(
            y: Track.from(24).hold(300.ms).to(1100.ms, 0, Ease.out),
            opacity: Track.from(0).hold(300.ms).to(900.ms, 1, Ease.out),
          ),
        ),
    ],
    words: [?line, ?url],
  );
}

/// The end card's panel (centred in its box, [room] times smaller) and
/// the two small ones beside it, [rise] of the way up.
class _EndPanels extends CustomPainter {
  /// How much larger the box is than the panel, for the small ones.
  static const room = 2.0;

  final Brand brand;
  final double rise;
  final double t;
  final bool tall;

  const _EndPanels(this.brand, this.rise, this.t, this.tall);

  @override
  void paint(Canvas canvas, Size size) {
    if (rise <= 0) return;
    const white = Color(0xFFFFFFFF);
    final c = size.center(Offset.zero);
    final box = Rect.fromCenter(
      center: Offset.zero,
      width: size.width / room,
      height: size.height / room,
    );
    final m = Matrix4.identity()
      ..setEntry(3, 2, 0.6 / box.height)
      ..rotateX(0.32 * (1 - rise));
    final shape = RRect.fromRectAndRadius(
      box,
      Radius.circular(box.shortestSide * 0.12),
    );
    canvas
      ..save()
      ..translate(c.dx, c.dy + box.height * 0.18 * (1 - rise))
      ..transform(m.storage)
      ..drawRRect(
        shape.shift(Offset(0, box.height * 0.08)),
        Paint()
          ..color = const Color(0xFF3B3F7A).withValues(alpha: 0.14 * rise)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, box.height * 0.1),
      )
      ..drawRRect(shape, Paint()..color = white.withValues(alpha: 0.82 * rise))
      ..drawRRect(
        shape.deflate(0.8),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = white.withValues(alpha: rise),
      )
      ..restore();
    if (tall) return;
    // Two small panels at its sides, drifting.
    for (final (k, side) in const [(0, -1.0), (1, 1.0)]) {
      final shown = ((rise - 0.3 - k * 0.2) / 0.5).clamp(0.0, 1.0);
      if (shown <= 0) continue;
      final w = t * 2 * math.pi / (8 + k * 2);
      final small = Rect.fromCenter(
        center: Offset.zero,
        width: box.width * 0.36,
        height: box.height * 0.3,
      );
      final mm = Matrix4.identity()
        ..setEntry(3, 2, 0.9 / box.height)
        ..rotateY(-side * 0.42);
      canvas
        ..save()
        ..translate(
          c.dx + side * box.width * 0.7,
          c.dy + (k == 0 ? -0.34 : 0.36) * box.height + math.sin(w) * 4,
        )
        ..transform(mm.storage);
      _panel(
        canvas,
        small,
        k == 0 ? _Panel.chart : _Panel.toggle,
        shown,
        brand,
        t,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_EndPanels old) => old.rise != rise || old.t != t;
}
