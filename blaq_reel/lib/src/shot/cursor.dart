// A pointer for films of wide, web and desktop apps (a phone's `touches
// cursor`): it glides from one pointing action to the next and takes its
// true shape from what it is over, as the system's does: the arrow, a
// pointing finger on what can be pressed, an open hand on what can be
// dragged (closing while it drags), a text cursor in a field. Everything
// is a function of the scene's time.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../doc/action.dart';
import '../doc/words.dart' show smoothStep;

/// The pointer's shapes.
enum CursorShape {
  /// The arrow.
  arrow,

  /// A pointing finger: something to press.
  hand,

  /// An open hand: something to drag.
  open,

  /// A closed hand: dragging.
  grab,

  /// A text cursor: a field.
  text,
}

/// The shape the pointer takes over [e]: read from the widgets it is in,
/// nearest first (a field's text cursor, a draggable's open hand, a
/// button's finger), else the arrow.
CursorShape cursorShapeOver(Element? e) {
  if (e == null) return CursorShape.arrow;
  var found = CursorShape.arrow;
  bool look(Widget w) {
    final shape = switch (w) {
      EditableText() => CursorShape.text,
      Draggable() ||
      LongPressDraggable() ||
      ReorderableDragStartListener() ||
      Dismissible() => CursorShape.open,
      GestureDetector(
        :final onPanStart,
        :final onVerticalDragStart,
        :final onHorizontalDragStart,
      )
          when onPanStart != null ||
              onVerticalDragStart != null ||
              onHorizontalDragStart != null =>
        CursorShape.open,
      InkWell(:final onTap) when onTap != null => CursorShape.hand,
      InkResponse(:final onTap) when onTap != null => CursorShape.hand,
      GestureDetector(:final onTap) when onTap != null => CursorShape.hand,
      ButtonStyleButton() || IconButton() => CursorShape.hand,
      _ => null,
    };
    if (shape == null) return true;
    found = shape;
    return false;
  }

  // The widget itself and what is inside it (a field's EditableText sits
  // deep in a TextField), then what holds it.
  // visitChildren, not visitChildElements: the stage asks while it is
  // building (the screen under the cursor is built already), and a debug
  // build refuses visitChildElements during any build.
  void down(Element x) {
    if (found != CursorShape.arrow) return;
    if (!look(x.widget)) return;
    x.visitChildren(down);
  }

  if (look(e.widget)) {
    e.visitChildren(down);
  }
  if (found == CursorShape.arrow) {
    var depth = 0;
    e.visitAncestorElements((a) => depth++ < 12 && look(a.widget));
  }
  return found;
}

/// One stop on the pointer's way: an action's widget, where it is now on
/// the screen, and its shape.
class CursorStop {
  /// A stop.
  const CursorStop(this.clip, this.at, this.shape, {this.travel = Offset.zero});

  /// How far it moves through the action, in screen points: a selection's
  /// width, from the start of the words to their end.
  final Offset travel;

  /// The action.
  final ActionClip clip;

  /// The widget's centre, in screen points.
  final Offset at;

  /// The shape over it.
  final CursorShape shape;
}

/// Where the pointer is at [t] (scene seconds) given its [stops] (in time
/// order) on a screen of [size]: its place, shape, how pressed (0 to 1)
/// and how visible. It enters from the lower right before the first stop,
/// glides into each stop over at most 0.6 s on an ease, holds there for the
/// action (moving with a drag), and stays after the last.
({Offset at, CursorShape shape, double press, double opacity})? cursorAt(
  List<CursorStop> stops,
  double t,
  Size size,
  Offset Function(ActionClip clip, double progress) dragOffset,
) {
  if (stops.isEmpty) return null;
  const glide = 0.6;
  final start = Offset(size.width * 0.84, size.height * 0.88);
  var from = start, leave = stops.first.clip.at - glide - 0.4;
  if (t < leave) return null;
  for (var i = 0; i < stops.length; i++) {
    final s = stops[i], c = s.clip;
    final arrive = c.at;
    final go = math.max(leave, arrive - glide);
    if (t < arrive) {
      final k = smoothStep(((t - go) / (arrive - go)).clamp(0.0, 1.0));
      return (
        at: Offset.lerp(from, s.at, k)!,
        shape: k < 0.75 ? CursorShape.arrow : s.shape,
        press: 0,
        opacity: i == 0 ? ((t - leave) / 0.3).clamp(0.0, 1.0) : 1,
      );
    }
    final end = c.at + c.length;
    final drag = c.kind == ActionKind.drag;
    final select = c.kind == ActionKind.select;
    final p = c.length <= 0 ? 1.0 : ((t - c.at) / c.length).clamp(0.0, 1.0);
    final here = s.at + (drag ? dragOffset(c, p) : s.travel * smoothStep(p));
    if (t <= end || i == stops.length - 1) {
      final pressing = c.kind == ActionKind.tap || drag || select;
      final press = !pressing || t > end
          ? 0.0
          : math.min(1.0, math.min((t - c.at) / 0.08, (end - t) / 0.08));
      return (
        at: here,
        shape: drag
            ? (t <= end ? CursorShape.grab : CursorShape.open)
            : select
            ? CursorShape.text
            : s.shape,
        press: press.clamp(0.0, 1.0),
        opacity: 1,
      );
    }
    from = here;
    leave = end;
  }
  return null;
}

/// Draws the pointer: its glyph at [at] (its hotspot there), pressed in a
/// little by [press], with a soft shadow.
void paintCursor(
  Canvas canvas,
  Offset at,
  CursorShape shape,
  double press,
  double opacity, {
  double scale = 1,
  String? label,
  Color labelColour = const Color(0xFF17181A),
}) {
  if (opacity <= 0) return;
  if (label != null && label.isNotEmpty) {
    _paintLabel(canvas, at, label, labelColour, opacity, scale);
  }
  final glyph = _glyphs[shape]!;
  final s = scale * (1 - 0.1 * press);
  canvas
    ..save()
    ..translate(at.dx, at.dy)
    ..scale(s)
    ..translate(-glyph.hotspot.dx, -glyph.hotspot.dy);
  final a = opacity;
  canvas
    ..drawPath(
      glyph.path.shift(const Offset(0, 1.2)),
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, 0.32 * a)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6),
    )
    ..drawPath(
      glyph.path,
      Paint()
        ..color =
            (glyph.dark ? const Color(0xFF111111) : const Color(0xFFFFFFFF))
                .withValues(alpha: a),
    )
    ..drawPath(
      glyph.path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeJoin = StrokeJoin.round
        ..color =
            (glyph.dark ? const Color(0xFFFFFFFF) : const Color(0xFF111111))
                .withValues(alpha: a),
    );
  if (shape == CursorShape.text) {
    // The I-beam is a stroke, drawn dark on a light rim.
    canvas
      ..drawPath(
        glyph.path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.6
          ..strokeCap = StrokeCap.round
          ..color = Color.fromRGBO(255, 255, 255, 0.9 * a),
      )
      ..drawPath(
        glyph.path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFF111111).withValues(alpha: a),
      );
  }
  canvas.restore();
}

class _Glyph {
  const _Glyph(this.path, this.hotspot, {this.dark = false});
  final Path path;
  final Offset hotspot;
  final bool dark;
}

final _glyphs = <CursorShape, _Glyph>{
  // A rounded arrowhead with no tail, its lower edge drawn in, as design
  // tools draw their pointer.
  CursorShape.arrow: _Glyph(
    _svgPath(
      'M3.72 2.76 C3.72 1.92 4.56 1.44 5.28 1.8 L19.92 10.08 '
      'C20.88 10.56 20.64 11.88 19.68 12 C15.72 12.48 12.72 13.92 10.32 17.16 '
      'L7.44 21.12 C6.72 22.08 5.16 21.6 5.04 20.4 Z',
    ),
    const Offset(4, 2.2),
    dark: true,
  ),
  CursorShape.hand: _Glyph(
    _svgPath(
      'M7 11 V3.2 a1.6 1.6 0 0 1 3.2 0 V10 V8.6 a1.6 1.6 0 0 1 3.2 0 V10.4 '
      'V9.4 a1.6 1.6 0 0 1 3.2 0 V11 V10.4 a1.6 1.6 0 0 1 3.2 0 V16 '
      'c0 3.6-2.6 6.4-6.6 6.4 h-1.6 c-2.4 0-3.8-1-5-2.8 L2.2 14.4 '
      'a1.6 1.6 0 0 1 2.6-1.8 L7 15 Z',
    ),
    const Offset(8.6, 1.6),
  ),
  CursorShape.open: _Glyph(
    _svgPath(
      'M6 13 V6 a1.5 1.5 0 0 1 3 0 V11 V4 a1.5 1.5 0 0 1 3 0 V11 V5 '
      'a1.5 1.5 0 0 1 3 0 V11.5 V7.4 a1.5 1.5 0 0 1 3 0 V15.5 '
      'c0 3.8-2.6 6.5-6.4 6.5 h-1.2 c-2.4 0-3.8-1-5-2.8 L2.6 14 '
      'a1.5 1.5 0 0 1 2.5-1.7 Z',
    ),
    const Offset(11, 11),
  ),
  CursorShape.grab: _Glyph(
    _svgPath(
      'M6 10 V8.4 a1.5 1.5 0 0 1 3 0 V9 V7.4 a1.5 1.5 0 0 1 3 0 V9 V7.6 '
      'a1.5 1.5 0 0 1 3 0 V9.2 V8.4 a1.5 1.5 0 0 1 3 0 V14 '
      'c0 3.8-2.6 6.5-6.4 6.5 h-1.2 c-2.4 0-3.8-1-5-2.8 L3 13.2 '
      'a1.5 1.5 0 0 1 2.4-1.8 Z',
    ),
    const Offset(11, 11),
  ),
  CursorShape.text: _Glyph(
    _svgPath(
      'M3 2 H5 Q6 2 6 3 Q6 2 7 2 H9 M6 3 V21 M3 22 H5 Q6 22 6 21 '
      'Q6 22 7 22 H9',
    ),
    const Offset(6, 12),
  ),
};

/// A path from SVG path data: M, L, H, V, C, Q, A and Z, absolute or
/// relative. Enough for the cursor's glyphs.
Path _svgPath(String d) {
  final path = Path();
  final tokens = RegExp(
    r'[A-Za-z]|-?\d*\.?\d+(?:e-?\d+)?',
  ).allMatches(d).map((m) => m.group(0)!).toList();
  var i = 0, cmd = '';
  var x = 0.0, y = 0.0, sx = 0.0, sy = 0.0;
  double n() => double.parse(tokens[i++]);
  bool num() => i < tokens.length && !RegExp('^[A-Za-z]').hasMatch(tokens[i]);
  while (i < tokens.length) {
    if (!num()) cmd = tokens[i++];
    final rel = cmd == cmd.toLowerCase();
    switch (cmd.toUpperCase()) {
      case 'M':
        x = (rel ? x : 0) + n();
        y = (rel ? y : 0) + n();
        path.moveTo(x, y);
        sx = x;
        sy = y;
        cmd = rel ? 'l' : 'L';
      case 'L':
        x = (rel ? x : 0) + n();
        y = (rel ? y : 0) + n();
        path.lineTo(x, y);
      case 'H':
        x = (rel ? x : 0) + n();
        path.lineTo(x, y);
      case 'V':
        y = (rel ? y : 0) + n();
        path.lineTo(x, y);
      case 'C':
        final c = [for (var k = 0; k < 6; k++) n()];
        final ox = rel ? x : 0.0, oy = rel ? y : 0.0;
        path.cubicTo(
          ox + c[0],
          oy + c[1],
          ox + c[2],
          oy + c[3],
          ox + c[4],
          oy + c[5],
        );
        x = ox + c[4];
        y = oy + c[5];
      case 'Q':
        final c = [for (var k = 0; k < 4; k++) n()];
        final ox = rel ? x : 0.0, oy = rel ? y : 0.0;
        path.quadraticBezierTo(ox + c[0], oy + c[1], ox + c[2], oy + c[3]);
        x = ox + c[2];
        y = oy + c[3];
      case 'A':
        final rx = n(), ry = n(), rot = n(), large = n(), sweep = n();
        final ex = (rel ? x : 0) + n(), ey = (rel ? y : 0) + n();
        path.arcToPoint(
          Offset(ex, ey),
          radius: Radius.elliptical(rx, ry),
          rotation: rot,
          largeArc: large != 0,
          clockwise: sweep != 0,
        );
        x = ex;
        y = ey;
      case 'Z':
        path.close();
        x = sx;
        y = sy;
      default:
        i++;
    }
  }
  return path;
}

/// The label a pointer carries (`touches cursor label "You"`): a small pill
/// of white words in [colour], just below and to the right of its tip.
void _paintLabel(
  Canvas canvas,
  Offset at,
  String label,
  Color colour,
  double opacity,
  double scale,
) {
  final painter = TextPainter(
    text: TextSpan(
      text: label,
      style: TextStyle(
        color: const Color(0xFFFFFFFF).withValues(alpha: opacity),
        fontSize: 12 * scale,
        fontWeight: FontWeight.w700,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final pill = RRect.fromRectAndRadius(
    Rect.fromLTWH(
      at.dx + 14 * scale,
      at.dy + 18 * scale,
      painter.width + 14 * scale,
      painter.height + 6 * scale,
    ),
    Radius.circular((painter.height + 6 * scale) / 2),
  );
  canvas.drawRRect(pill, Paint()..color = colour.withValues(alpha: opacity));
  painter.paint(canvas, Offset(pill.left + 7 * scale, pill.top + 3 * scale));
  painter.dispose();
}
