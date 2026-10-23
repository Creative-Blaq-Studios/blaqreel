// A scene's taps, pressed straight into the app's screen.
//
// A tap used to be sent to the window at the point the camera drew its
// widget, and the window hit-tested it from the top: in a render the
// panel laid over the stage took every press, and anything drawn over the
// screen (words over the frame, a lifted copy, the editor's handles) would
// have taken it too. So a press is hit-tested in the screen's own points,
// against the screen alone, and handed to what it hits there with the
// gesture binding: the app's own gesture code still decides what a press
// does, whatever the camera, the window or the layers above.
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';

import '../clock/frame_clock.dart';

/// Fingers held down on screens, each under a key (an action clip, say):
/// put down on a widget's centre by [down], lifted by [up].
class ScreenPresses {
  final _held = <Object, _Finger>{};
  var _pointer = 900;

  /// Whether a finger is down under [key].
  bool isDown(Object key) => _held.containsKey(key);

  /// Puts a finger down under [key] on [target]'s centre, inside
  /// [screen] (the box holding the app's screen): hit-tested there, in
  /// [screen]'s points. Returns where, in those points, or null when
  /// [target] is not laid out inside [screen].
  Offset? down(Object key, RenderBox screen, RenderBox target) {
    final at = centreIn(screen, target);
    if (at == null) return null;
    up(key);
    final result = HitTestResult();
    screen.hitTest(BoxHitTestResult.wrap(result), position: at);
    // The binding sees the press too: it closes the gesture arena on the
    // way down and sweeps it on the way up, as for a real finger.
    result.add(HitTestEntry(GestureBinding.instance));
    final finger = _Finger(_pointer++, at, result);
    _held[key] = finger;
    _send(PointerDownEvent(pointer: finger.pointer, position: at), result);
    return at;
  }

  /// Moves the finger under [key] to [offset] from where it went down (a
  /// drag), in the screen's points.
  void moveTo(Object key, Offset offset) {
    final f = _held[key];
    if (f == null) return;
    final to = f.down + offset;
    final delta = to - f.at;
    if (delta == Offset.zero) return;
    f.at = to;
    _send(
      PointerMoveEvent(pointer: f.pointer, position: to, delta: delta),
      f.result,
    );
  }

  /// Lifts the finger under [key], where it is now.
  void up(Object key) {
    final f = _held.remove(key);
    if (f == null) return;
    _send(PointerUpEvent(pointer: f.pointer, position: f.at), f.result);
  }

  /// Lifts every finger without pressing anything: a scene played again
  /// from its start.
  void cancelAll() {
    for (final f in _held.values) {
      _send(PointerCancelEvent(pointer: f.pointer, position: f.at), f.result);
    }
    _held.clear();
  }

  /// [target]'s centre in [screen]'s points, or null when it is not laid
  /// out under [screen].
  static Offset? centreIn(RenderBox screen, RenderBox target) {
    if (!target.attached || !target.hasSize || !screen.hasSize) return null;
    for (RenderObject? r = target; r != screen; r = r.parent) {
      if (r == null) return null;
    }
    return MatrixUtils.transformPoint(
      target.getTransformTo(screen),
      target.size.center(Offset.zero),
    );
  }

  static void _send(PointerEvent e, HitTestResult result) {
    void send() => GestureBinding.instance.dispatchEvent(e, result);
    final binding = GestureBinding.instance;
    if (binding is FrameClock) {
      // Timers the press starts (a long-press's, a tap's down delay) run
      // on the frame clock.
      binding.inApp(send);
    } else {
      send();
    }
  }
}

class _Finger {
  _Finger(this.pointer, this.down, this.result) : at = down;

  final int pointer;

  /// Where it went down, and where it is now.
  final Offset down;
  Offset at;
  final HitTestResult result;
}
