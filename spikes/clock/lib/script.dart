import 'package:flutter/material.dart';

import 'scene.dart';

/// What the scene should show at t, worked out from the constants alone —
/// not read from the app — so the render can be checked against it.
abstract final class Expected {
  static double _s(Duration t) => t.inMicroseconds / 1e6;

  /// The box's left edge, logical px.
  static double boxLeft(Duration t) =>
      boxStart +
      boxTravel * boxCurve.transform((_s(t) / 3).clamp(0.0, 1.0).toDouble());

  /// When the implicit animation is set off.
  static const growAt = Duration(milliseconds: 500);

  /// How far the implicit animation is, 0..1. It starts on the frame that
  /// builds the change, so it is (t - 0.5 s) / 1 s.
  static double growP(Duration t) =>
      ((_s(t) - _s(growAt)) / 1.0).clamp(0.0, 1.0).toDouble();

  static double growWidth(Duration t) =>
      growFrom + (growTo - growFrom) * growP(t);

  static Color growColor(Duration t) =>
      Color.lerp(growColorA, growColorB, growP(t))!;

  /// The field gets focus at 0.4 s; typing starts at 0.6 s, a key every
  /// 100 ms (as BlaqReel's TypeText counts them).
  static const focusAt = Duration(milliseconds: 400);
  static const typeAt = Duration(milliseconds: 600);
  static const perKey = Duration(milliseconds: 100);
  static const typed = 'Typed on our own clock';

  static String typedAt(Duration t) {
    if (t < typeAt) return '';
    final n = (t - typeAt).inMicroseconds ~/ perKey.inMicroseconds + 1;
    return typed.substring(0, n.clamp(0, typed.length));
  }

  /// The list's scroll offset: 0 → 900 px between 1.0 s and 2.6 s, eased.
  static double scrollAt(Duration t) =>
      900 *
      Curves.easeInOut.transform(
        ((_s(t) - 1.0) / 1.6).clamp(0.0, 1.0).toDouble(),
      );

  /// The card's spin controller: repeating every 2 s from frame 0.
  static double spinAt(Duration t) => (_s(t) % 2.0) / 2.0;
}

/// Applies the schedule for time [t] to the app, before its frame is drawn:
/// the implicit animation's trigger, focus, keys typed, the list's offset,
/// the readout.
void applySchedule(SceneHandles h, Duration t, {bool focus = true}) {
  h.time.value = t;
  if (t >= Expected.growAt && !h.expanded.value) h.expanded.value = true;
  if (focus && t >= Expected.focusAt && !h.focus.hasFocus) {
    h.focus.requestFocus();
  }
  _typeTo(h, Expected.typedAt(t));
  if (h.list.hasClients) h.list.jumpTo(Expected.scrollAt(t));
}

/// Keys in what [want] has beyond what the field holds, a character at a
/// time, through the field's text-input client: the path a keyboard's
/// characters take on a real device (formatters, onChanged, the cursor).
void _typeTo(SceneHandles h, String want) {
  var have = h.text.text;
  if (have == want) return;
  final field = _editableOf(h.field.currentContext);
  if (field == null) return;
  while (have.length < want.length) {
    have = want.substring(0, have.length + 1);
    field.updateEditingValue(
      TextEditingValue(
        text: have,
        selection: TextSelection.collapsed(offset: have.length),
      ),
    );
  }
}

EditableTextState? _editableOf(BuildContext? context) {
  if (context == null) return null;
  EditableTextState? found;
  void visit(Element e) {
    if (found != null) return;
    if (e is StatefulElement && e.state is EditableTextState) {
      found = e.state as EditableTextState;
      return;
    }
    e.visitChildren(visit);
  }

  (context as Element).visitChildren(visit);
  return found;
}
