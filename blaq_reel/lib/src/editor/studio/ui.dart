// The studio's look (the planning workbook's: dark rounded panels, one
// orange accent) and the few controls every panel is made of. Plain
// widgets, no Material: the app's own theme stays the app's.
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../doc/ease.dart';
import '../../doc/ease_curve.dart';

/// The studio's colours.
abstract final class St {
  /// Behind everything.
  static const bg = Color(0xFF111113);

  /// A panel.
  static const panel = Color(0xFF18181B);

  /// Something raised on a panel: a field, a chip.
  static const raise = Color(0xFF202024);

  /// A lane on the timeline.
  static const lane = Color(0xFF0F0F11);

  /// Lines and borders.
  static const line = Color(0xFF2A2A2F);

  /// Text.
  static const fg = Color(0xFFECECEE);

  /// Quieter text.
  static const fg2 = Color(0xFF9A9AA2);

  /// The quietest text.
  static const fg3 = Color(0xFF6E6E76);

  /// The one accent.
  static const accent = Color(0xFFFF6B00);

  /// A live widget's badge, and a preset's block.
  static const butter = Color(0xFFFFD97A);

  /// An action clip's stripes.
  static const mint = Color(0xFFA7F3D0), mint2 = Color(0xFF8EE6BE);

  /// A layer's bar.
  static const bar = Color(0xFF2B2B31);

  /// The viewport behind the stage.
  static const view = Color(0xFF141416);

  /// Something failed.
  static const bad = Color(0xFFEF4444);

  /// Something worked.
  static const ok = Color(0xFF22C55E);

  /// Numbers and labels.
  static const mono = 'Menlo';

  /// Body text.
  static const TextStyle body = TextStyle(
    color: fg,
    fontSize: 12.5,
    height: 1.25,
  );

  /// A panel's heading: small, spaced capitals.
  static const TextStyle head = TextStyle(
    color: fg2,
    fontSize: 10,
    fontFamily: mono,
    letterSpacing: 1.3,
    height: 1.2,
  );

  /// A number.
  static const TextStyle num = TextStyle(
    color: fg,
    fontSize: 11.5,
    fontFamily: mono,
    height: 1.2,
  );
}

/// A rounded panel.
class Panel extends StatelessWidget {
  /// A panel holding [child], headed by [title] if given.
  const Panel({
    super.key,
    required this.child,
    this.title,
    this.trailing,
    this.padding = 10,
  });

  /// What it holds.
  final Widget child;

  /// Its heading.
  final String? title;

  /// Beside its heading.
  final Widget? trailing;

  /// Inside its edge.
  final double padding;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: St.panel,
      border: Border.all(color: St.line),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Padding(
      padding: EdgeInsets.all(padding),
      child: title == null
          ? child
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(title!.toUpperCase(), style: St.head)),
                    ?trailing,
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(child: child),
              ],
            ),
    ),
  );
}

/// A small heading inside a panel.
class Head extends StatelessWidget {
  /// A heading reading [text].
  const Head(this.text, {super.key, this.top = 12});

  /// The words.
  final String text;

  /// Space above.
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: top, bottom: 6),
    child: Text(text.toUpperCase(), style: St.head),
  );
}

/// Something you click: it lights a little under the pointer.
class Tap extends StatefulWidget {
  /// [child], calling [onTap].
  const Tap({
    super.key,
    required this.child,
    this.onTap,
    this.onDoubleTap,
    this.cursor = SystemMouseCursors.click,
  });

  /// What is shown.
  final Widget child;

  /// When clicked.
  final VoidCallback? onTap;

  /// When double-clicked.
  final VoidCallback? onDoubleTap;

  /// The pointer's shape over it.
  final MouseCursor cursor;

  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  bool _over = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: widget.onTap == null ? MouseCursor.defer : widget.cursor,
    onEnter: (_) => setState(() => _over = true),
    onExit: (_) => setState(() => _over = false),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onDoubleTap: widget.onDoubleTap,
      child: Opacity(
        opacity: _over && widget.onTap != null ? 0.85 : 1,
        child: widget.child,
      ),
    ),
  );
}

/// A rounded chip: on (orange), off, or not yet available.
class Chip extends StatelessWidget {
  /// A chip reading [label].
  const Chip(
    this.label, {
    super.key,
    this.on = false,
    this.onTap,
    this.enabled = true,
    this.color,
  });

  /// The words.
  final String label;

  /// Whether it is chosen.
  final bool on;

  /// When clicked.
  final VoidCallback? onTap;

  /// Whether it can be chosen at all.
  final bool enabled;

  /// A fill of its own (a preset's butter), when not chosen.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final fill = on ? St.accent : color ?? St.raise;
    final ink = on || color != null
        ? const Color(0xFF111111)
        : (enabled ? St.fg : St.fg3);
    return Tap(
      onTap: enabled ? onTap : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: on ? St.accent : St.line),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: ink,
            fontSize: 11.5,
            fontWeight: on ? FontWeight.w600 : FontWeight.w400,
            height: 1.1,
          ),
        ),
      ),
    );
  }
}

/// A button on the top bar.
class Btn extends StatelessWidget {
  /// A button reading [label].
  const Btn(
    this.label, {
    super.key,
    this.onTap,
    this.primary = false,
    this.icon,
  });

  /// The words.
  final String label;

  /// When clicked.
  final VoidCallback? onTap;

  /// Whether it is the main action (orange).
  final bool primary;

  /// A glyph before the words.
  final String? icon;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: primary ? St.accent : St.raise,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: primary ? St.accent : St.line),
      ),
      child: Text(
        icon == null ? label : '$icon  $label',
        style: TextStyle(
          color: primary
              ? const Color(0xFF111111)
              : (onTap == null ? St.fg3 : St.fg),
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

/// The yellow LIVE badge: a real widget, running.
class LiveBadge extends StatelessWidget {
  /// The badge.
  const LiveBadge({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
    decoration: BoxDecoration(
      color: St.butter,
      borderRadius: BorderRadius.circular(4),
    ),
    child: const Text(
      'LIVE',
      style: TextStyle(
        color: Color(0xFF111111),
        fontSize: 8.5,
        fontFamily: St.mono,
        letterSpacing: 0.6,
      ),
    ),
  );
}

/// How a keyframe diamond is drawn.
enum DiamondLook {
  /// No keys at all on the row.
  none,

  /// Keys on the row, none at the playhead.
  animated,

  /// A key at the playhead.
  here,
}

/// A keyframe diamond: outlined, outlined with a dot (animated), or filled
/// (a key here).
class Diamond extends StatelessWidget {
  /// A diamond.
  const Diamond({
    super.key,
    required this.look,
    this.size = 11,
    this.selected = false,
  });

  /// Which.
  final DiamondLook look;

  /// Its width.
  final double size;

  /// Ringed in white: the picked key.
  final bool selected;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size * 1.45,
    child: CustomPaint(painter: _DiamondPainter(look, selected)),
  );
}

class _DiamondPainter extends CustomPainter {
  _DiamondPainter(this.look, this.selected);
  final DiamondLook look;
  final bool selected;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 * 0.72;
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..lineTo(c.dx + r, c.dy)
      ..lineTo(c.dx, c.dy + r)
      ..lineTo(c.dx - r, c.dy)
      ..close();
    if (look == DiamondLook.here) {
      canvas.drawPath(path, Paint()..color = St.accent);
    } else {
      canvas.drawPath(
        path,
        Paint()
          ..color = look == DiamondLook.none ? St.fg3 : St.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      if (look == DiamondLook.animated) {
        canvas.drawCircle(c, 1.6, Paint()..color = St.accent);
      }
    }
    if (selected) {
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFFFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    }
  }

  @override
  bool shouldRepaint(_DiamondPainter old) =>
      old.look != look || old.selected != selected;
}

/// A number you drag sideways to change, or double-click to type: the
/// way motion tools edit values. [onChanged] gets every step of a drag
/// and the typed value; [onDone] fires when a drag or typing ends.
class NumberField extends StatefulWidget {
  /// A field showing [value].
  const NumberField({
    super.key,
    required this.value,
    required this.onChanged,
    this.onDone,
    this.unit = '',
    this.step = 1,
    this.digits = 1,
    this.width = 62,
    this.min = -double.infinity,
    this.max = double.infinity,
    this.highlight = false,
  });

  /// What it shows.
  final double value;

  /// Each change.
  final ValueChanged<double> onChanged;

  /// When a change is finished.
  final VoidCallback? onDone;

  /// After the number.
  final String unit;

  /// How much a point of drag changes it.
  final double step;

  /// Digits after the point.
  final int digits;

  /// Its width.
  final double width;

  /// Its bounds.
  final double min, max;

  /// Drawn in the accent: the value is keyed here.
  final bool highlight;

  @override
  State<NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<NumberField> {
  bool _typing = false;
  double? _dragFrom;
  double _dragged = 0;
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  String _fmt(double v) {
    final s = v.toStringAsFixed(widget.digits);
    return s == '-0.${'0' * widget.digits}' || s == '-0' ? s.substring(1) : s;
  }

  void _commit() {
    final v = double.tryParse(_text.text.replaceAll(widget.unit, '').trim());
    if (v != null) widget.onChanged(v.clamp(widget.min, widget.max).toDouble());
    setState(() => _typing = false);
    widget.onDone?.call();
  }

  @override
  Widget build(BuildContext context) {
    final style = St.num.copyWith(color: widget.highlight ? St.accent : St.fg);
    final Widget inner;
    if (_typing) {
      inner = EditableText(
        controller: _text,
        focusNode: _focus,
        style: style,
        cursorColor: St.accent,
        backgroundCursorColor: St.fg3,
        selectionColor: St.accent.withValues(alpha: 0.35),
        keyboardType: const TextInputType.numberWithOptions(
          decimal: true,
          signed: true,
        ),
        onSubmitted: (_) => _commit(),
        onTapOutside: (_) => _commit(),
        autofocus: true,
      );
    } else {
      inner = Text(
        '${_fmt(widget.value)}${widget.unit}',
        style: style,
        overflow: TextOverflow.clip,
        maxLines: 1,
      );
    }
    return MouseRegion(
      cursor: _typing
          ? SystemMouseCursors.text
          : SystemMouseCursors.resizeLeftRight,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: () {
          _text.text = _fmt(widget.value);
          _text.selection = TextSelection(
            baseOffset: 0,
            extentOffset: _text.text.length,
          );
          setState(() => _typing = true);
        },
        onHorizontalDragStart: _typing
            ? null
            : (_) {
                _dragFrom = widget.value;
                _dragged = 0;
              },
        onHorizontalDragUpdate: _typing
            ? null
            : (d) {
                final from = _dragFrom;
                if (from == null) return;
                final keys = HardwareKeyboard.instance;
                final k = keys.isShiftPressed
                    ? 10.0
                    : (keys.isAltPressed ? 0.1 : 1.0);
                _dragged += d.delta.dx;
                final v = (from + _dragged * widget.step * k)
                    .clamp(widget.min, widget.max)
                    .toDouble();
                widget.onChanged(v);
              },
        onHorizontalDragEnd: _typing
            ? null
            : (_) {
                _dragFrom = null;
                widget.onDone?.call();
              },
        child: Container(
          width: widget.width,
          height: 24,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: St.raise,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: _typing ? St.accent : St.line),
          ),
          child: inner,
        ),
      ),
    );
  }
}

/// A one-line text you can type into.
class WordsField extends StatefulWidget {
  /// A field holding [value].
  const WordsField({
    super.key,
    required this.value,
    required this.onDone,
    this.lines = 3,
  });

  /// The words.
  final String value;

  /// Called with the words when typing ends.
  final ValueChanged<String> onDone;

  /// How many lines it shows at most.
  final int lines;

  @override
  State<WordsField> createState() => _WordsFieldState();
}

class _WordsFieldState extends State<WordsField> {
  late final _text = TextEditingController(text: widget.value);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus && _text.text != widget.value) {
        widget.onDone(_text.text);
      }
    });
  }

  @override
  void didUpdateWidget(WordsField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && widget.value != _text.text) {
      _text.text = widget.value;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    decoration: BoxDecoration(
      color: St.raise,
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: St.line),
    ),
    child: EditableText(
      controller: _text,
      focusNode: _focus,
      style: St.body,
      cursorColor: St.accent,
      backgroundCursorColor: St.fg3,
      selectionColor: St.accent.withValues(alpha: 0.35),
      maxLines: widget.lines,
      minLines: 1,
      onSubmitted: widget.onDone,
      onTapOutside: (_) => _focus.unfocus(),
    ),
  );
}

/// An ease's curve, drawn from 0 to 1.
class EaseCurve extends StatelessWidget {
  /// The curve of [ease].
  const EaseCurve(this.ease, {super.key, this.height = 54});

  /// Which ease.
  final DocEase ease;

  /// How tall.
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: CustomPaint(painter: _CurvePainter(ease)),
  );
}

class _CurvePainter extends CustomPainter {
  _CurvePainter(this.ease);
  final DocEase ease;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 8.0;
    final w = size.width - pad * 2, h = size.height - pad * 2;
    // The spring rises past 1: leave it room.
    final top = ease == DocEase.spring ? 1.25 : 1.0;
    Offset at(double x, double y) => Offset(pad + x * w, pad + h - y / top * h);
    canvas.drawLine(at(0, 1), at(1, 1), Paint()..color = St.line);
    final path = Path()..moveTo(at(0, 0).dx, at(0, 0).dy);
    for (var i = 1; i <= 64; i++) {
      final x = i / 64;
      final p = at(x, ease.curve.transform(x));
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = St.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawCircle(at(0, 0), 3, Paint()..color = St.accent);
    canvas.drawCircle(at(1, 1), 3, Paint()..color = St.accent);
  }

  @override
  bool shouldRepaint(_CurvePainter old) => old.ease != ease;
}

/// Diagonal stripes: an action clip's fill.
class Stripes extends CustomPainter {
  /// Stripes of [a] and [b].
  const Stripes(this.a, this.b);

  /// The two colours.
  final Color a, b;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = a);
    final p = Paint()
      ..color = b
      ..strokeWidth = 6;
    for (var x = -size.height; x < size.width + size.height; x += 12) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), p);
    }
  }

  @override
  bool shouldRepaint(Stripes old) => old.a != a || old.b != b;
}

/// A drag that reports how far it has gone, in points, from where it
/// started: what the timeline's blocks and diamonds are moved by.
class DragBox extends StatefulWidget {
  /// [child], dragged sideways.
  const DragBox({
    super.key,
    required this.child,
    this.onStart,
    this.onDrag,
    this.onEnd,
    this.onTap,
    this.cursor = SystemMouseCursors.grab,
  });

  /// What is dragged.
  final Widget child;

  /// When a drag starts.
  final VoidCallback? onStart;

  /// How far the drag has gone, in points.
  final ValueChanged<double>? onDrag;

  /// When it ends.
  final VoidCallback? onEnd;

  /// When clicked without a drag.
  final VoidCallback? onTap;

  /// The pointer's shape over it.
  final MouseCursor cursor;

  @override
  State<DragBox> createState() => _DragBoxState();
}

class _DragBoxState extends State<DragBox> {
  double _dx = 0;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: widget.cursor,
    child: RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        TapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
              TapGestureRecognizer.new,
              (r) => r.onTap = widget.onTap,
            ),
        HorizontalDragGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<
              HorizontalDragGestureRecognizer
            >(
              () =>
                  HorizontalDragGestureRecognizer()
                    ..dragStartBehavior = DragStartBehavior.down,
              (r) => r
                ..onStart = (_) {
                  _dx = 0;
                  widget.onStart?.call();
                }
                ..onUpdate = (d) {
                  _dx += d.delta.dx;
                  widget.onDrag?.call(_dx);
                }
                ..onEnd = (_) => widget.onEnd?.call(),
            ),
      },
      child: widget.child,
    ),
  );
}

/// [v] seconds as the editor writes a time.
String secs(double v) => '${v.toStringAsFixed(2)} s';

/// The larger of [a] and [b].
double maxOf(double a, double b) => math.max(a, b);
