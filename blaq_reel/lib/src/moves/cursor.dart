import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../time.dart';

/// A desktop pointer in place of the fingertip, for a screen's taps and
/// typing (`"hand": "cursor"` in a spec).
///
/// It glides on an eased curve from where it rests to each tap, arriving
/// just before the press, presses (a slight shrink and a soft ripple), and
/// rests there with a faint drift. Over typing it turns into an I-beam on
/// the field until the typing is done. It stays on screen between taps; at
/// a change of screen it fades and comes back by its next target only when
/// that is far away. Drawn in the screen's own units, so it scales with
/// the phone: [size] is the arrow's height.
class Pointer {
  /// The arrow's height, in the screen's units.
  final double size;

  /// The arrow's fill.
  final Color fill;

  /// Its outline.
  final Color outline;

  /// The ripple a press leaves.
  final Color ripple;

  /// A pointer.
  const Pointer({
    this.size = 34,
    this.fill = const Color(0xFFFFFFFF),
    this.outline = const Color(0xFF17181A),
    this.ripple = const Color(0xFF17181A),
  });
}

/// Somewhere the pointer goes: it presses [point] at [at], and for typing
/// rests there as an I-beam until [until]. [layer] is the screen it is on,
/// among its scene's layers.
class PointerStop {
  /// When it presses.
  final Duration at;

  /// Where, in the screen's own units.
  final Offset point;

  /// For typing: when the typing is done.
  final Duration? until;

  /// The screen's layer in its scene.
  final int layer;

  /// A stop.
  const PointerStop(this.at, this.point, {this.until, this.layer = 0});

  /// Whether it types here.
  bool get typing => until != null;
}

/// The pointer at a moment: where its tip is, how much of an I-beam it is
/// (0 an arrow, 1 a beam), how far it is pressed, how far a ripple has
/// spread (null for none), how strongly it shows, and which screen it is
/// on.
class PointerPose {
  /// The tip, in the screen's own units.
  final Offset point;

  /// 0 an arrow, 1 an I-beam.
  final double beam;

  /// 0 up, 1 pressed.
  final double press;

  /// A ripple's spread, 0 to 1; null when there is none.
  final double? ripple;

  /// How strongly it shows, 0 to 1.
  final double alpha;

  /// The screen's layer in its scene.
  final int layer;

  /// A pose.
  const PointerPose(
    this.point, {
    this.beam = 0,
    this.press = 0,
    this.ripple,
    this.alpha = 1,
    this.layer = 0,
  });
}

/// How long before a press the pointer arrives.
const pointerArrive = Duration(milliseconds: 110);

/// How long a glide of [distance] screen units takes: longer for further,
/// between 0.42 and 0.9 s.
Duration pointerGlide(double distance) =>
    (0.32 + distance / 700).clamp(0.42, 0.9).s;

/// The pointer at [t] among [stops] on a screen of [screen] size; null
/// before it has come. It comes 0.6 s before it first sets off, near its
/// first stop.
PointerPose? pointerAt(List<PointerStop> stops, Duration t, Size screen) {
  if (stops.isEmpty) return null;
  final s = [...stops]..sort((a, b) => a.at.compareTo(b.at));
  final far = screen.width * 0.45;

  // Where it rests after stop [i], at [t]: a step back off the press, then
  // a faint drift.
  Offset rest(int i, Duration t) {
    final st = s[i];
    final settled = st.typing ? st.until! : st.at + 120.ms;
    final back = progress(t, settled, settled + 700.ms, curve: Ease.out);
    final drift = progress(t, settled + 400.ms, settled + 1600.ms);
    final x = secondsOf(t);
    return st.point +
        Offset(6, 9) * back +
        Offset(
              math.sin(x * 2 * math.pi / 3.7) * 1.8,
              math.sin(x * 2 * math.pi / 4.9 + 1) * 1.4,
            ) *
            drift;
  }

  // Where it waits before coming to [st] from nowhere: a little below and
  // to the right, inside the screen.
  Offset enter(PointerStop st, double reach) => Offset(
    (st.point.dx + screen.width * 0.16 * reach).clamp(
      screen.width * 0.08,
      screen.width * 0.92,
    ),
    (st.point.dy + screen.height * 0.1 * reach).clamp(
      screen.height * 0.1,
      screen.height * 0.92,
    ),
  );

  // Each stop's way in: from where, setting off when, arriving when, and
  // whether it faded out and back to get there.
  final legs = <({Offset from, Duration off, Duration arrive, bool fade})>[];
  for (var i = 0; i < s.length; i++) {
    final st = s[i];
    final arrive = st.at - pointerArrive;
    if (i == 0) {
      final from = enter(st, 1);
      final off = arrive - pointerGlide((st.point - from).distance);
      legs.add((from: from, off: off, arrive: arrive, fade: true));
      continue;
    }
    final prev = s[i - 1];
    final busy = prev.typing ? prev.until! : prev.at + 200.ms;
    final away = (st.point - prev.point).distance;
    if (st.layer != prev.layer && away > far) {
      // Out after the last press, back in by the next target.
      final from = enter(st, 0.45);
      final off = arrive - pointerGlide((st.point - from).distance);
      if (off - _lead(i) > busy + 450.ms) {
        legs.add((from: from, off: off, arrive: arrive, fade: true));
        continue;
      }
    }
    var off = arrive - pointerGlide(away);
    if (off < busy) off = busy;
    final from = rest(i - 1, off);
    legs.add((
      from: from,
      off: off,
      arrive: arrive > off + 150.ms ? arrive : off + 150.ms,
      fade: false,
    ));
  }

  // Which leg it is on: the last that has set off (or faded in to), or the
  // first.
  var i = 0;
  for (var k = 0; k < s.length; k++) {
    final comes = legs[k].fade ? legs[k].off - _lead(k) : legs[k].off;
    if (t >= comes) i = k;
  }
  final leg = legs[i], st = s[i];
  // Before its first leg's fade-in, it is not there.
  final fadeIn = progress(t, leg.off - _lead(i), leg.off - _lead(i) + 250.ms);
  if (i == 0 && fadeIn <= 0) return null;

  Offset point;
  if (t < leg.off) {
    point = leg.from;
  } else if (t < leg.arrive) {
    // A gentle arc: the middle bowed a little off the straight line.
    final p = progress(t, leg.off, leg.arrive, curve: Curves.easeInOutCubic);
    final a = leg.from, b = st.point;
    final d = b - a;
    final bow = Offset(-d.dy, d.dx) * 0.12;
    final c = (a + b) / 2 + bow;
    final q = 1 - p;
    point = a * (q * q) + c * (2 * q * p) + b * (p * p);
  } else {
    point = rest(i, t);
  }

  var alpha = 1.0;
  if (leg.fade) alpha = fadeIn;
  // Fading out ahead of the next leg's fade.
  if (i + 1 < s.length && legs[i + 1].fade) {
    final busy = st.typing ? st.until! : st.at + 200.ms;
    alpha *= 1 - progress(t, busy + 250.ms, busy + 450.ms);
  }

  final arriveAt = leg.arrive;
  final beam = st.typing
      ? progress(t, arriveAt - 120.ms, arriveAt + 60.ms) *
            (1 - progress(t, st.until!, st.until! + 160.ms))
      : 0.0;
  final down =
      progress(t, st.at - 60.ms, st.at + 60.ms, curve: Curves.easeOut) *
      (1 - progress(t, st.at + 90.ms, st.at + 220.ms, curve: Curves.easeOut));
  final spread = t >= st.at && t < st.at + 520.ms
      ? progress(t, st.at, st.at + 520.ms, curve: Ease.out)
      : null;
  return PointerPose(
    point,
    beam: beam,
    press: down,
    ripple: spread,
    alpha: alpha,
    layer: st.layer,
  );
}

/// How long before it sets off for stop [i] a pointer that faded in shows:
/// longer at the first, to be seen resting before it moves.
Duration _lead(int i) => i == 0 ? 600.ms : 350.ms;

/// Draws a [Pointer] at a [PointerPose]: the arrow (or the I-beam) with its
/// soft shadow, and the ripple of a press.
class PointerPainter extends CustomPainter {
  /// The pointer.
  final Pointer pointer;

  /// Where it is and how.
  final PointerPose pose;

  /// A painter.
  const PointerPainter(this.pointer, this.pose);

  /// The arrow, its tip at the origin, [size] tall.
  static Path arrow(double size) {
    final k = size;
    return Path()
      ..moveTo(0, 0)
      ..lineTo(0, 0.8 * k)
      ..lineTo(0.205 * k, 0.615 * k)
      ..lineTo(0.335 * k, 0.915 * k)
      ..lineTo(0.47 * k, 0.858 * k)
      ..lineTo(0.34 * k, 0.565 * k)
      ..lineTo(0.6 * k, 0.565 * k)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final a = pose.alpha.clamp(0.0, 1.0);
    if (a <= 0) return;
    final k = pointer.size;
    final p = pose.point;
    final ripple = pose.ripple;
    if (ripple != null) {
      final r = k * (0.25 + 0.95 * ripple);
      canvas.drawCircle(
        p,
        r,
        Paint()
          ..color = pointer.ripple.withValues(alpha: 0.14 * (1 - ripple) * a),
      );
      canvas.drawCircle(
        p,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = k * 0.06
          ..color = pointer.ripple.withValues(alpha: 0.5 * (1 - ripple) * a),
      );
    }
    final arrowAlpha = a * (1 - pose.beam);
    if (arrowAlpha > 0) {
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.scale(1 - 0.12 * pose.press);
      final path = arrow(k);
      canvas.drawPath(
        path.shift(Offset(0, k * 0.07 * (1 - pose.press))),
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, 0.32 * arrowAlpha)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, k * 0.09),
      );
      canvas.drawPath(
        path,
        Paint()..color = pointer.fill.withValues(alpha: arrowAlpha),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = k * 0.065
          ..strokeJoin = StrokeJoin.round
          ..color = pointer.outline.withValues(alpha: arrowAlpha),
      );
      canvas.restore();
    }
    final beamAlpha = a * pose.beam;
    if (beamAlpha > 0) {
      final h = k * 0.82, w = k * 0.26;
      final beam = Path()
        ..moveTo(p.dx - w / 2, p.dy - h / 2)
        ..quadraticBezierTo(p.dx, p.dy - h / 2, p.dx, p.dy - h / 2 + w * 0.5)
        ..lineTo(p.dx, p.dy + h / 2 - w * 0.5)
        ..quadraticBezierTo(p.dx, p.dy + h / 2, p.dx - w / 2, p.dy + h / 2)
        ..moveTo(p.dx + w / 2, p.dy - h / 2)
        ..quadraticBezierTo(p.dx, p.dy - h / 2, p.dx, p.dy - h / 2 + w * 0.5)
        ..moveTo(p.dx + w / 2, p.dy + h / 2)
        ..quadraticBezierTo(p.dx, p.dy + h / 2, p.dx, p.dy + h / 2 - w * 0.5);
      canvas.drawPath(
        beam,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = k * 0.17
          ..strokeCap = StrokeCap.round
          ..color = pointer.fill.withValues(alpha: 0.9 * beamAlpha),
      );
      canvas.drawPath(
        beam,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = k * 0.075
          ..strokeCap = StrokeCap.round
          ..color = pointer.outline.withValues(alpha: beamAlpha),
      );
    }
  }

  @override
  bool shouldRepaint(PointerPainter old) =>
      old.pose != pose || old.pointer != pointer;
}
