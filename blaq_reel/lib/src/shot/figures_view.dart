// What a layer over the frame draws in place of words: the kit's icons (one,
// with a ring working round it, or a row lighting in turn), a clock face
// whose hands race round, and a curve drawing itself through labelled
// points. Each is a function of the layer's time (doc/figures.dart says
// when).
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../doc/evaluate.dart' show TextState;
import '../doc/figures.dart';

/// [state]'s figure, in [colour] with the kit's [accent]: [icons] are the
/// kit's, by name; [style] sets a curve's labels; [width] is how wide the
/// frame lets it be.
class FigureOnFrame extends StatelessWidget {
  /// A figure.
  const FigureOnFrame({
    super.key,
    required this.state,
    required this.accent,
    required this.style,
    required this.width,
    this.icons = const {},
  });

  /// The layer now.
  final TextState state;

  /// The kit's accent.
  final Color accent;

  /// The labels' type.
  final TextStyle style;

  /// How wide it may be.
  final double width;

  /// The kit's icons, by name.
  final Map<String, Widget Function(Color color)> icons;

  @override
  Widget build(BuildContext context) => switch (state.figure) {
    FigureKind.icon => _icons(),
    FigureKind.clock => SizedBox.square(
      dimension: state.size,
      child: CustomPaint(
        painter: _ClockPainter(
          state.run == null
              ? (turns: 0.0, ring: 0.0)
              : runAt(state.run!, state.t),
          state.color,
          accent,
        ),
      ),
    ),
    FigureKind.curve => SizedBox(
      width: width * 0.86,
      height: width * 0.86 * 0.55,
      child: CustomPaint(
        painter: _CurvePainter(
          curveLabels(state.text),
          state.draw == null ? 1 : drawAt(state.draw!, state.t),
          style,
          accent,
        ),
      ),
    ),
    // A ribbon is drawn by the stage, under the words, where it can find
    // the part it straightens into.
    FigureKind.ribbon || null => const SizedBox.shrink(),
  };

  Widget _icons() {
    final names = state.icons;
    final size = state.size;
    final work = state.working == null
        ? (shows: 0.0, turn: 0.0)
        : workingAt(state.working!, state.t);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < names.length; i++) ...[
          if (i > 0) SizedBox(width: size * 0.45),
          () {
            final l = state.light == null
                ? (lit: 0.0, dim: 0.0, scale: 1.0)
                : lightAt(state.light!, i, names.length, state.t);
            final colour = Color.lerp(state.color, accent, l.lit)!;
            final make = icons[names[i]];
            Widget icon = SizedBox.square(
              dimension: size,
              child: make == null
                  ? const SizedBox.shrink()
                  : FittedBox(
                      child: SizedBox.square(
                        dimension: 24,
                        child: make(colour),
                      ),
                    ),
            );
            if (l.dim > 0) {
              icon = Opacity(opacity: 1 - 0.68 * l.dim, child: icon);
            }
            if (l.scale != 1) {
              icon = Transform.scale(scale: l.scale, child: icon);
            }
            if (work.shows <= 0) return icon;
            return CustomPaint(
              foregroundPainter: _WorkingPainter(work.shows, work.turn, accent),
              child: icon,
            );
          }(),
        ],
      ],
    );
  }
}

/// A ring working round an icon: a faint track, and an arc of the accent
/// turning on it.
class _WorkingPainter extends CustomPainter {
  _WorkingPainter(this.shows, this.turn, this.accent);

  final double shows, turn;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide * 0.78;
    final w = math.max(2.0, size.shortestSide * 0.06);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..color = accent.withValues(alpha: 0.18 * shows),
    );
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      turn * 2 * math.pi - math.pi / 2,
      math.pi * 0.62,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round
        ..color = accent.withValues(alpha: shows),
    );
  }

  @override
  bool shouldRepaint(_WorkingPainter old) =>
      old.shows != shows || old.turn != turn || old.accent != accent;
}

/// A clock face: twelve ticks, its hands where [run] has them, and the
/// ring round it filled as far as the run has gone.
class _ClockPainter extends CustomPainter {
  _ClockPainter(this.run, this.colour, this.accent);

  final ({double turns, double ring}) run;
  final Color colour, accent;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final face = r * 0.8;
    final line = math.max(2.0, r * 0.05);
    // The ring round it: a faint track, and the accent filling it.
    canvas
      ..drawCircle(
        c,
        r * 0.94,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = line * 1.3
          ..color = colour.withValues(alpha: 0.12),
      )
      ..drawArc(
        Rect.fromCircle(center: c, radius: r * 0.94),
        -math.pi / 2,
        2 * math.pi * run.ring,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = line * 1.3
          ..strokeCap = StrokeCap.round
          ..color = accent,
      )
      ..drawCircle(
        c,
        face,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = line
          ..color = colour,
      );
    for (var i = 0; i < 12; i++) {
      final a = i / 12 * 2 * math.pi;
      final d = Offset(math.sin(a), -math.cos(a));
      canvas.drawLine(
        c + d * face * (i % 3 == 0 ? 0.74 : 0.82),
        c + d * face * 0.9,
        Paint()
          ..strokeWidth = line * (i % 3 == 0 ? 0.9 : 0.6)
          ..strokeCap = StrokeCap.round
          ..color = colour,
      );
    }
    void hand(double turns, double length, double width) {
      final a = turns * 2 * math.pi;
      canvas.drawLine(
        c,
        c + Offset(math.sin(a), -math.cos(a)) * length,
        Paint()
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..color = colour,
      );
    }

    // From ten past ten: the hour hand a twelfth as fast as the minute.
    hand(10 / 12 + run.turns / 12, face * 0.48, line * 1.4);
    hand(2 / 12 + run.turns, face * 0.7, line);
    canvas.drawCircle(c, line * 1.3, Paint()..color = accent);
  }

  @override
  bool shouldRepaint(_ClockPainter old) =>
      old.run != run || old.colour != colour || old.accent != accent;
}

/// A thick line in the accent rising across its box through a point a
/// label, drawn [drawn] of the way; each point and its label pop on as the
/// line reaches it.
class _CurvePainter extends CustomPainter {
  _CurvePainter(this.labels, this.drawn, this.style, this.accent);

  final List<String> labels;
  final double drawn;
  final TextStyle style;
  final Color accent;

  /// Where a point [k] of the way along sits in [size]: rising from the
  /// lower left to the upper right, on a gentle S.
  static Offset at(double k, Size size) {
    final y = 0.82 - 0.64 * (k + 0.06 * math.sin(k * math.pi * 2));
    return Offset(size.width * k, size.height * y);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(at(0, size).dx, at(0, size).dy);
    for (var i = 1; i <= 64; i++) {
      final p = at(i / 64, size);
      path.lineTo(p.dx, p.dy);
    }
    final thick = math.max(4.0, size.width * 0.022);
    for (final m in path.computeMetrics()) {
      canvas.drawPath(
        m.extractPath(0, m.length * drawn),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = thick
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = accent,
      );
    }
    final places = curvePlaces(labels.length);
    final ink = style.color ?? const Color(0xFF111114);
    for (var i = 0; i < labels.length; i++) {
      final k = pointAt(drawn, places[i]);
      if (k <= 0) continue;
      final p = at(places[i], size);
      canvas
        ..save()
        ..translate(p.dx, p.dy)
        ..scale(k);
      canvas
        ..drawCircle(
          Offset.zero,
          thick * 1.5,
          Paint()..color = const Color(0xFFFFFFFF),
        )
        ..drawCircle(
          Offset.zero,
          thick * 1.5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = thick * 0.6
            ..color = ink,
        );
      final tp = TextPainter(
        text: TextSpan(text: labels[i], style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(-tp.width / 2, -thick * 2.6 - tp.height));
      canvas.restore();
      tp.dispose();
    }
  }

  @override
  bool shouldRepaint(_CurvePainter old) =>
      old.drawn != drawn ||
      old.labels.join('|') != labels.join('|') ||
      old.style != style ||
      old.accent != accent;
}
