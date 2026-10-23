// The mark a press leaves on the screen (section 2.4 of the Khumio
// findings): a film shows where a finger touches, as a screen recording
// shows taps. Drawn wherever a `tap` presses, a `touch` points, or a seam
// presses through ReelSeams.
//
// Pure Dart: the scene script's words and the mark's timing come from
// here; the stage paints what [touchMarkAt] gives.
import 'dart:math' as math;

/// How a phone shows its touches.
enum TouchStyle {
  /// A soft disc that presses in, then a ring that spreads as the finger
  /// lets go: 0.52 s.
  press('press', 'Press', 'a disc that presses in and a ring that spreads'),

  /// A grey fingertip with a light rim, held while pressed, as iOS's
  /// "show touches" draws it.
  fingertip('fingertip', 'Fingertip', 'a grey fingertip, held while pressed'),

  /// A thin ring that opens from the touch and fades: 0.5 s.
  ripple('ripple', 'Ripple', 'a thin ring that opens and fades'),

  /// A pointer that glides from one action to the next and clicks, its
  /// shape from what it is over: for wide films, the web and desktop apps.
  cursor('cursor', 'Cursor', 'a pointer that glides and clicks'),

  /// No mark.
  none('none', 'None', 'no mark');

  const TouchStyle(this.key, this.label, this.about);

  /// How a scene file writes it.
  final String key;

  /// How the editor shows it.
  final String label;

  /// What it is, in a few words (the script's hover help).
  final String about;

  /// The style a scene file calls [key]; [press] for anything else.
  static TouchStyle parse(String? key) =>
      values.firstWhere((s) => s.key == key, orElse: () => press);
}

/// What a touch mark draws at one moment, in the screen's points: a filled
/// disc and a ring round the same centre. An opacity of 0 draws nothing.
class TouchMarkFrame {
  /// A frame of a mark.
  const TouchMarkFrame({
    this.disc = 0,
    this.discOpacity = 0,
    this.ring = 0,
    this.ringOpacity = 0,
    this.ringWidth = 0,
    this.lightRing = false,
  });

  /// The disc's radius.
  final double disc;

  /// How much of the mark's colour the disc shows, 0 to 1.
  final double discOpacity;

  /// The ring's radius, to the middle of its stroke.
  final double ring;

  /// How much of its colour the ring shows, 0 to 1.
  final double ringOpacity;

  /// The ring's stroke.
  final double ringWidth;

  /// Whether the ring is white (a fingertip's rim), not the mark's colour.
  final bool lightRing;
}

/// How long a mark of [style] lasts after the finger goes down, for a
/// press held [held] seconds.
double touchMarkLength(TouchStyle style, double held) => switch (style) {
  TouchStyle.press => 0.52,
  TouchStyle.fingertip => math.max(held, 0.3) + 0.15,
  TouchStyle.ripple => 0.5,
  TouchStyle.cursor => 0.35,
  TouchStyle.none => 0,
};

/// What a mark of [style] draws [age] seconds after the finger went down,
/// for a press held [held] seconds; null before it or once it is gone.
TouchMarkFrame? touchMarkAt(TouchStyle style, double age, double held) {
  if (age < 0 || age >= touchMarkLength(style, held)) return null;
  double clamp(double x) => x.clamp(0.0, 1.0);
  double easeOut(double x) => 1 - math.pow(1 - x, 3).toDouble();
  switch (style) {
    case TouchStyle.press:
      // Pressed in over the first fifth, then spreading as it lets go.
      final u = age / 0.52;
      final press = clamp(u / 0.2);
      final spread = clamp((u - 0.2) / 0.8);
      final e = easeOut(spread);
      return TouchMarkFrame(
        disc: 26 - 4 * press + 4 * e,
        discOpacity: 0.34 * press * (1 - spread),
        ring: 24 + 30 * e,
        ringOpacity: 0.4 * (1 - e),
        ringWidth: 3,
      );
    case TouchStyle.fingertip:
      // Down in 60 ms, held for the press, gone over 150 ms.
      final hold = math.max(held, 0.3);
      final a = age < hold ? 1.0 : 1 - (age - hold) / 0.15;
      final r = 22 * (0.85 + 0.15 * clamp(age / 0.06));
      return TouchMarkFrame(
        disc: r,
        discOpacity: 0.4 * a,
        ring: r,
        ringOpacity: 0.85 * a,
        ringWidth: 2,
        lightRing: true,
      );
    case TouchStyle.ripple:
      final e = easeOut(age / 0.5);
      return TouchMarkFrame(
        ring: 14 + 34 * e,
        ringOpacity: 0.6 * (1 - e),
        ringWidth: 2.5,
      );
    case TouchStyle.cursor:
      // A small click ring at the pointer's tip.
      final e = easeOut(age / 0.35);
      return TouchMarkFrame(
        ring: 5 + 13 * e,
        ringOpacity: 0.5 * (1 - e),
        ringWidth: 2,
      );
    case TouchStyle.none:
      return null;
  }
}
