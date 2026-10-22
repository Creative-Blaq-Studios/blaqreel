// Drawing the touch marks a phone's screen shows (doc/touch.dart says what
// each looks like at each moment), and the way a seam asks for one.
import 'package:flutter/widgets.dart';

import '../doc/touch.dart';

/// The colour a touch mark is drawn in when the phone sets none: ink.
const Color touchInk = Color(0xFF17181A);

/// Where the app's seams have touched: a seam that presses a widget itself
/// (calling its callback, say) names it here, and the phone whose screen
/// holds it draws its touch mark there.
///
/// A seam may name every match it found: BlaqReel keeps copies of a
/// screen's widgets (lifted parts, ghosts), and only the one on a screen
/// itself draws a mark.
abstract final class ReelTouches {
  static final _touched = ValueNotifier<int>(0);
  static List<Element> _last = const [];

  /// Draws a touch on whichever of [elements] is on a phone's screen.
  static void touch(Iterable<Element> elements) {
    final at = elements.toList();
    if (at.isEmpty) return;
    _last = at;
    _touched.value++;
  }

  /// What the last [touch] named.
  static List<Element> get last => _last;

  /// Calls [listener] after each [touch].
  static void addListener(VoidCallback listener) =>
      _touched.addListener(listener);

  /// Stops calling [listener].
  static void removeListener(VoidCallback listener) =>
      _touched.removeListener(listener);
}

/// Paints touch marks, each a [TouchMarkFrame] at a point in the box's
/// points, in [colour].
class TouchMarkPainter extends CustomPainter {
  /// [marks] in [colour].
  TouchMarkPainter(this.marks, this.colour);

  /// Where each mark is, and what it draws now.
  final List<(Offset, TouchMarkFrame)> marks;

  /// The marks' colour (a fingertip's rim is white whatever it is).
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (at, f) in marks) {
      if (f.discOpacity > 0 && f.disc > 0) {
        canvas.drawCircle(
          at,
          f.disc,
          Paint()..color = colour.withValues(alpha: f.discOpacity),
        );
      }
      if (f.ringOpacity > 0 && f.ring > 0 && f.ringWidth > 0) {
        final ink = f.lightRing ? const Color(0xFFFFFFFF) : colour;
        canvas.drawCircle(
          at,
          f.ring,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = f.ringWidth
            ..color = ink.withValues(alpha: f.ringOpacity),
        );
      }
    }
  }

  @override
  bool shouldRepaint(TouchMarkPainter old) =>
      old.colour != colour || old.marks != marks;
}
