// Words that move as a line: a word or a letter at a time, typed, risen
// from a mask, lit as spoken, dropped, turned in 3D, swapped in place, and
// marked with a box, an underline, a glow or a sheen (doc/words.dart says
// when).
//
// The whole line is laid out once, by the font, as plain text is: kerning,
// ligatures, wrapping and alignment are the font's own. At rest it is that
// paragraph, drawn once, so a still line is exactly plain text. While units
// move, each is drawn by itself at the very place the full layout gives it
// (a word as a word, so its own kerning holds), so nothing jumps when the
// motion starts or ends. A unit turned in 3D is drawn flat into a picture
// first and the picture is turned: text drawn under a perspective comes out
// differently from launch to launch (see FlatTransform), a picture does not.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../doc/words.dart';

/// [raw] (with `{accent}` words and `{A|B}` swaps) set in [style] and moved
/// by [look] at [t] seconds on the layer's clock; the words come on at
/// [from].
class KineticText extends LeafRenderObjectWidget {
  /// Words over the frame.
  const KineticText({
    super.key,
    required this.raw,
    required this.style,
    this.look = const WordsLook(),
    this.accent = const [Color(0xFFFF6B00)],
    this.onAccent = const Color(0xFFFFFFFF),
    this.t = 0,
    this.from = 0,
    this.textAlign = TextAlign.center,
    this.held = const {},
    this.next = '',
    this.toNext = 0,
  });

  /// The words a stretch is gliding to, one letter longer than [raw]
  /// (empty when none is), and how far it has come, 0 to 1.
  final String next;

  /// How far the glide to [next] has come.
  final double toNext;

  /// The size each part the line holds (`[part-0]`) takes in it, by id: the
  /// words make that much room, and the part is drawn there by the stage.
  final Map<String, Size> held;

  /// The words as written.
  final String raw;

  /// Their style; its colour is the plain words'.
  final TextStyle style;

  /// How they move.
  final WordsLook look;

  /// The accent: one colour, or a gradient across the accent words. The
  /// look's own accent wins when it has one.
  final List<Color> accent;

  /// The colour accent words take on a box (the page's).
  final Color onAccent;

  /// The layer's clock, in seconds.
  final double t;

  /// When the words come on, in seconds.
  final double from;

  /// How lines sit in the box.
  final TextAlign textAlign;

  @override
  RenderKineticText createRenderObject(BuildContext context) =>
      RenderKineticText()..configure(
        raw: raw,
        style: style,
        look: look,
        accent: accent,
        onAccent: onAccent,
        t: t,
        from: from,
        textAlign: textAlign,
        held: held,
        next: next,
        toNext: toNext,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    RenderKineticText renderObject,
  ) => renderObject.configure(
    raw: raw,
    style: style,
    look: look,
    accent: accent,
    onAccent: onAccent,
    t: t,
    from: from,
    textAlign: textAlign,
    held: held,
    next: next,
    toNext: toNext,
  );
}

/// One unit that moves: a word, a letter, or a swap slot's word, as a range
/// of the laid-out text.
class _Unit {
  _Unit(this.text, this.start, this.end, this.piece, this.accent, {this.part});

  final String text;
  final int start, end;

  /// Which piece of the line it belongs to.
  final int piece;
  final bool accent;

  /// The part whose gap it is, or null for words: a gap draws nothing.
  final String? part;

  /// Where it sits in the layout: its box and its line's baseline.
  Rect box = Rect.zero;
  double baseline = 0;
}

/// A laid-out line with its units.
class _Layout {
  _Layout(this.painter, this.units, this.text, this.pieceRanges);

  final TextPainter painter;
  final List<_Unit> units;
  final String text;

  /// Each piece's range of [text].
  final List<(int, int)> pieceRanges;

  /// The accent words' boxes, one rect a line.
  List<Rect> accentLines = const [];
}

/// The render object of [KineticText].
class RenderKineticText extends RenderBox {
  /// Draws every line a unit at a time, even at rest: for a test that the
  /// units land exactly where the whole paragraph puts its glyphs.
  @visibleForTesting
  static bool debugUnitsAlways = false;

  String _raw = '';
  TextStyle _style = const TextStyle();
  WordsLook _look = const WordsLook();
  List<Color> _accent = const [];
  Color _onAccent = const Color(0xFFFFFFFF);
  double _t = 0, _from = 0;
  TextAlign _align = TextAlign.center;
  Map<String, Size> _held = const {};
  String _next = '';
  double _toNext = 0;

  /// Sets everything at once, laying out again only when the words change.
  void configure({
    required String raw,
    required TextStyle style,
    required WordsLook look,
    required List<Color> accent,
    required Color onAccent,
    required double t,
    required double from,
    required TextAlign textAlign,
    Map<String, Size> held = const {},
    String next = '',
    double toNext = 0,
  }) {
    final words =
        raw != _raw ||
        style != _style ||
        textAlign != _align ||
        !_sameHeld(held, _held) ||
        !_same(accent, _accent) ||
        !_sameLook(look, _look);
    _raw = raw;
    _style = style;
    _look = look;
    _accent = accent;
    _onAccent = onAccent;
    _from = from;
    _align = textAlign;
    _held = held;
    if (words) _forget();
    final glides = next != _next || toNext != _toNext;
    _next = next;
    _toNext = toNext;
    final moved = t != _t;
    _t = t;
    if (words || glides || (moved && _swaps)) {
      markNeedsLayout();
    } else if (moved) {
      markNeedsPaint();
    }
  }

  static bool _same(List<Color> a, List<Color> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _sameHeld(Map<String, Size> a, Map<String, Size> b) =>
      a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

  static bool _sameLook(WordsLook a, WordsLook b) =>
      a.reveal == b.reveal &&
      a.revealAt == b.revealAt &&
      a.each == b.each &&
      a.emphasis == b.emphasis &&
      a.emphasisAt == b.emphasisAt &&
      a.swapEach == b.swapEach &&
      a.swapOnce == b.swapOnce &&
      a.swapAt == b.swapAt &&
      a.stretch == b.stretch &&
      a.accent.length == b.accent.length &&
      [
        for (var i = 0; i < a.accent.length; i++) a.accent[i] == b.accent[i],
      ].every((x) => x);

  List<Color> get _accents => _look.accent.isNotEmpty
      ? [for (final c in _look.accent) Color(c)]
      : (_accent.isEmpty ? [const Color(0xFFFF6B00)] : _accent);

  List<WordPiece> get _pieces => wordPieces(_raw);

  bool get _swaps => _pieces.any((p) => p.swaps);

  double get _size => _style.fontSize ?? 14;

  // ── Layout ────────────────────────────────────────────────────────────

  final _layouts = <String, _Layout>{};
  final _units = <String, TextPainter>{};
  final _pictures = <String, (ui.Image, Size)>{};

  /// The line with every swap slot on its [n]th choice, laid out at
  /// [width], with [accentColour] (null: the accent) on the accent words.
  _Layout _layout(
    int n,
    double width, {
    Color? accentColour,
    String? raw,
    bool byWords = false,
  }) {
    final key =
        '$n|$width|${accentColour?.toARGB32()}|${raw ?? ''}|${byWords ? 1 : 0}';
    final hit = _layouts[key];
    if (hit != null) return hit;
    final pieces = raw == null ? _pieces : wordPieces(raw);
    final ranges = <(int, int)>[];
    final spans = <InlineSpan>[];
    final b = StringBuffer();
    for (final p in pieces) {
      final s = p.choices[n % p.choices.length];
      ranges.add((b.length, b.length + s.length));
      b.write(s);
      spans.add(
        p.part != null
            ? _gap
            : TextSpan(
                text: s,
                style: p.accent ? _accentStyle(accentColour) : null,
              ),
      );
    }
    final text = b.toString();
    final painter = _painter(TextSpan(style: _style, children: spans), width);
    final units = _splitUnits(pieces, ranges, text, byWords: byWords);
    final lines = painter.computeLineMetrics();
    for (final u in units) {
      final boxes = painter.getBoxesForSelection(
        TextSelection(baseOffset: u.start, extentOffset: u.end),
        boxHeightStyle: ui.BoxHeightStyle.max,
      );
      if (boxes.isEmpty) continue;
      var r = boxes.first.toRect();
      for (final x in boxes.skip(1)) {
        if ((x.top - r.top).abs() < 1) r = r.expandToInclude(x.toRect());
      }
      u.box = r;
      final line = lines.firstWhere(
        (l) => r.center.dy <= l.baseline + l.descent + 0.5,
        orElse: () => lines.last,
      );
      u.baseline = line.baseline;
    }
    final l = _Layout(painter, units, text, ranges);
    l.accentLines = _lineRects([
      for (final u in units)
        if (u.accent) u.box,
    ]);
    // A gradient accent spans the accent words as they are laid out, so it
    // is set once the layout is known.
    if (_accents.length > 1 &&
        accentColour == null &&
        l.accentLines.isNotEmpty) {
      final bounds = l.accentLines.reduce((a, b) => a.expandToInclude(b));
      _gradientBounds = bounds;
      final again = _painter(
        TextSpan(
          style: _style,
          children: [
            for (var i = 0; i < pieces.length; i++)
              pieces[i].part != null
                  ? _gap
                  : TextSpan(
                      text: text.substring(ranges[i].$1, ranges[i].$2),
                      style: pieces[i].accent ? _accentStyle(null) : null,
                    ),
          ],
        ),
        width,
      );
      final withGradient = _Layout(again, units, text, ranges)
        ..accentLines = l.accentLines;
      return _layouts[key] = withGradient;
    }
    return _layouts[key] = l;
  }

  /// The accent words' bounds, for a gradient across them; in the line's
  /// own points.
  Rect? _gradientBounds;

  /// A held part's gap in the line: room the paragraph keeps, drawn by no
  /// one here.
  static const _gap = WidgetSpan(
    child: SizedBox.shrink(),
    alignment: PlaceholderAlignment.middle,
  );

  /// [span] laid out as the line is, each held part's gap its size.
  TextPainter _painter(TextSpan span, double width) {
    final painter = TextPainter(
      text: span,
      textAlign: _align,
      textDirection: TextDirection.ltr,
    );
    final gaps = [
      for (final p in _pieces)
        if (p.part != null)
          PlaceholderDimensions(
            size: _held[p.part] ?? Size.square(_size),
            alignment: PlaceholderAlignment.middle,
          ),
    ];
    if (gaps.isNotEmpty) painter.setPlaceholderDimensions(gaps);
    return painter..layoutLikeText(width);
  }

  TextStyle _accentStyle(Color? solid, {Offset origin = Offset.zero}) {
    if (solid != null) return TextStyle(color: solid);
    final cs = _accents;
    if (cs.length == 1) return TextStyle(color: cs.first);
    final b = _gradientBounds;
    if (b == null) return TextStyle(color: cs.first);
    return TextStyle(
      foreground: Paint()
        ..shader = ui.Gradient.linear(
          b.centerLeft - origin,
          b.centerRight - origin,
          cs,
          [for (var i = 0; i < cs.length; i++) i / (cs.length - 1)],
        ),
    );
  }

  /// The units the reveal moves: words, or letters (spaces carry no ink and
  /// are left out); a swap slot's word is always one unit.
  List<_Unit> _splitUnits(
    List<WordPiece> pieces,
    List<(int, int)> ranges,
    String text, {
    bool byWords = false,
  }) {
    final out = <_Unit>[];
    final byLetter = !byWords && _look.reveal.byLetter;
    for (var i = 0; i < pieces.length; i++) {
      final (a, b) = ranges[i];
      final s = text.substring(a, b);
      if (pieces[i].part != null) {
        out.add(_Unit(s, a, b, i, false, part: pieces[i].part));
        continue;
      }
      if (pieces[i].swaps) {
        out.add(_Unit(s, a, b, i, true));
        continue;
      }
      if (byLetter) {
        var at = a;
        for (final g in s.characters) {
          if (g.trim().isNotEmpty) {
            out.add(_Unit(g, at, at + g.length, i, pieces[i].accent));
          }
          at += g.length;
        }
      } else {
        for (final m in RegExp(r'\S+').allMatches(s)) {
          out.add(
            _Unit(m.group(0)!, a + m.start, a + m.end, i, pieces[i].accent),
          );
        }
      }
    }
    return out;
  }

  /// [boxes] joined into one rect a line.
  static List<Rect> _lineRects(List<Rect> boxes) {
    final out = <Rect>[];
    for (final b in boxes) {
      final i = out.indexWhere((r) => (r.top - b.top).abs() < 1);
      if (i < 0) {
        out.add(b);
      } else {
        out[i] = out[i].expandToInclude(b);
      }
    }
    return out;
  }

  // ── Time ──────────────────────────────────────────────────────────────

  double get _revealStart => _look.revealAt ?? _from;

  /// Each unit's start, from the reveal's start (for the layout's units).
  List<double> _starts(_Layout l) {
    if (_look.reveal == WordReveal.light && l.units.isNotEmpty) {
      // From where the light lands, the middle of the line, outward.
      final mid = l.painter.width / 2;
      final reach = l.units.fold(
        0.0,
        (a, u) => math.max(a, (u.box.center.dx - mid).abs()),
      );
      return lightStarts(
        [for (final u in l.units) u.box.center.dx],
        mid,
        reach,
      );
    }
    return unitStarts(
      _look.reveal,
      [for (final u in l.units) u.text],
      _look.step,
      accent: [for (final u in l.units) u.accent],
    );
  }

  ({int from, int to, double change}) get _swap {
    final slots = _pieces.where((p) => p.swaps);
    if (slots.isEmpty) return (from: 0, to: 0, change: 0);
    final n = slots.map((p) => p.choices.length).reduce(math.max);
    final l = _layout(0, _width);
    final at =
        _look.swapAt ??
        _revealStart + revealLength(_look.reveal, _starts(l)) + _look.swapEach;
    return swapAt(_t - at, _look.swapEach, n, once: _look.swapOnce);
  }

  double _width = double.infinity;

  @override
  void performLayout() {
    _width = constraints.maxWidth;
    if (_look.reveal == WordReveal.roll) {
      final lines = _rollLines(plain: true);
      final w = lines.fold(0.0, (a, p) => math.max(a, p.width));
      final h = lines.isEmpty ? 0.0 : lines.first.height;
      size = constraints.constrain(Size(w, h * _rollSpan));
      return;
    }
    if (_look.reveal == WordReveal.cloud) {
      // The cloud's room: the frame's width, a few lines tall; its words
      // spread past it as they fly by.
      final lines = _rollLines(plain: true);
      final h = lines.isEmpty ? 0.0 : lines.first.height;
      size = constraints.constrain(
        Size(constraints.maxWidth.isFinite ? constraints.maxWidth : 400, h * 4),
      );
      return;
    }
    final s = _swap;
    final a = _layout(s.from, _width);
    if (_gliding) {
      final b = _layout(0, _width, raw: _next);
      size = constraints.constrain(
        Size.lerp(a.painter.size, b.painter.size, smoothStep(_toNext))!,
      );
      return;
    }
    if (s.change <= 0) {
      size = constraints.constrain(a.painter.size);
      return;
    }
    final b = _layout(s.to, _width);
    size = constraints.constrain(
      Size.lerp(a.painter.size, b.painter.size, smoothStep(s.change))!,
    );
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      _layout(0, double.infinity).painter.minIntrinsicWidth;

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _layout(0, double.infinity).painter.maxIntrinsicWidth;

  @override
  double computeMinIntrinsicHeight(double width) =>
      _layout(0, width).painter.height;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _layout(0, width).painter.height;

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) => _layout(
    _swap.from,
    _width,
  ).painter.computeDistanceToActualBaseline(baseline);

  @override
  bool hitTestSelf(Offset position) => false;

  /// One rect a line of the words as they are set now, in this box's
  /// points: what a check of words over the screen reads.
  List<Rect> lineBoxes() {
    if (_look.reveal.byLine) return [Offset.zero & size];
    final l = _layout(_swap.from, _width);
    final shift = _shiftOf(l);
    return [
      for (final m in l.painter.computeLineMetrics())
        Rect.fromLTWH(
          m.left,
          m.baseline - m.ascent,
          m.width,
          m.ascent + m.descent,
        ).shift(shift),
    ];
  }

  /// The box of the first [glyph] in the words as they are set now, in
  /// this box's points; null when they do not hold it.
  Rect? glyphRect(String glyph) {
    if (_look.reveal.byLine) return null;
    final l = _layout(_swap.from, _width);
    final i = l.text.indexOf(glyph);
    if (i < 0) return null;
    final boxes = l.painter.getBoxesForSelection(
      TextSelection(baseOffset: i, extentOffset: i + glyph.length),
    );
    if (boxes.isEmpty) return null;
    return boxes.first.toRect().shift(_shiftOf(l));
  }

  /// Where a layout sits in this box: centred across while a swap changes
  /// its width.
  Offset _shiftOf(_Layout l) => Offset(
    (size.width - l.painter.width) / 2,
    (size.height - l.painter.height) / 2,
  );

  /// Where the part [id] sits in the line laid out [width] wide, from the
  /// line's centre, and how far its turn in the reveal has come, 0 to 1
  /// (gliding with the words while a swap changes the line); null when
  /// the line holds no such part.
  ({Rect rect, double progress})? heldSlot(String id, double width) {
    if (_look.reveal.byLine) return null;
    _width = width;
    Rect? at(_Layout l) {
      for (final u in l.units) {
        if (u.part == id) {
          return u.box.shift(-l.painter.size.center(Offset.zero));
        }
      }
      return null;
    }

    final s = _swap;
    final a = _layout(s.from, width);
    final ra = at(a);
    if (ra == null) return null;
    var rect = ra;
    if (s.change > 0) {
      final rb = at(_layout(s.to, width));
      if (rb != null) rect = Rect.lerp(ra, rb, smoothStep(s.change))!;
    }
    final i = a.units.indexWhere((u) => u.part == id);
    final starts = _starts(a);
    return (
      rect: rect,
      progress: unitProgress(_look.reveal, starts, i, _t - _revealStart),
    );
  }

  // ── Paint ─────────────────────────────────────────────────────────────

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    if (_look.reveal == WordReveal.roll) {
      _paintRoll(canvas, offset);
      return;
    }
    if (_look.reveal == WordReveal.cloud) {
      _paintCloud(canvas, offset);
      return;
    }
    final s = _swap;
    final a = _layout(s.from, _width);
    final shiftA = offset + _shiftOf(a);
    final starts = _starts(a);
    final age = _t - _revealStart;
    final reveal = _look.reveal;
    final done =
        reveal == WordReveal.none ||
        age >= revealLength(reveal, starts) &&
            !(reveal == WordReveal.type &&
                caretShows(age, revealLength(reveal, starts)));
    final em = _emphasis(a, starts);

    if (_gliding) {
      _paintStretch(canvas, offset);
      return;
    }
    _paintEmphasisBehind(canvas, a, shiftA, em);
    if (done && s.change <= 0 && !debugUnitsAlways) {
      // At rest: the paragraph itself, exactly as plain text draws it.
      a.painter.paint(canvas, shiftA);
    } else if (s.change > 0) {
      _paintSwap(canvas, offset, s);
    } else if (reveal == WordReveal.impact) {
      _paintImpact(canvas, a, shiftA, age);
    } else if (reveal == WordReveal.loader) {
      _paintLoader(canvas, a, shiftA, starts, age);
    } else if (reveal == WordReveal.light) {
      _paintLight(canvas, a, shiftA, starts, age);
    } else {
      if (reveal == WordReveal.lead) _paintLead(canvas, a, shiftA, age);
      for (var i = 0; i < a.units.length; i++) {
        final u = a.units[i];
        if (reveal == WordReveal.lead && u.accent) continue;
        final p = unitProgress(reveal, starts, i, age);
        _paintUnit(canvas, u, shiftA, reveal, p, age >= starts[i]);
      }
      if (reveal == WordReveal.type) {
        _paintCaret(canvas, a, shiftA, starts, age);
      }
    }
    _paintEmphasisOver(canvas, a, shiftA, em);
  }

  /// The painter for one unit's words, set as the line sets them.
  TextPainter _unitPainter(_Unit u, {Color? accentColour, Offset? origin}) {
    final key =
        '${u.text}|${u.accent}|${accentColour?.toARGB32()}|${origin?.dx},${origin?.dy}';
    return _units.putIfAbsent(key, () {
      final style = u.accent
          ? _style.merge(
              _accentStyle(accentColour, origin: origin ?? Offset.zero),
            )
          : _style;
      return TextPainter(
        text: TextSpan(text: u.text, style: style),
        textDirection: TextDirection.ltr,
      )..layout();
    });
  }

  /// Where a unit's own painter goes so its glyphs land on the line's:
  /// its own box for the same words on the box the line gives them (not
  /// its origin on the box's edge: letter spacing is split round each
  /// glyph, so a box starts a fraction before its first glyph), its
  /// baseline on the line's.
  Offset _unitOrigin(_Unit u, TextPainter p) {
    final own = p.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: u.text.length),
    );
    final left = own.isEmpty ? 0.0 : own.first.left;
    return Offset(
      u.box.left - left,
      u.baseline - p.computeDistanceToActualBaseline(TextBaseline.alphabetic),
    );
  }

  void _paintUnit(
    Canvas canvas,
    _Unit u,
    Offset shift,
    WordReveal reveal,
    double p,
    bool begun,
  ) {
    if (u.part != null) return;
    if (reveal == WordReveal.type) {
      if (!begun) return;
      final painter = _unitPainter(u, origin: _gradientOrigin(u));
      painter.paint(canvas, shift + _unitOrigin(u, painter));
      return;
    }
    if (reveal == WordReveal.spoken) {
      final painter = _unitPainter(u, origin: _gradientOrigin(u));
      final o = 0.28 + 0.72 * p;
      _withLayer(canvas, u.box.shift(shift), o, 0, () {
        painter.paint(canvas, shift + _unitOrigin(u, painter));
      });
      return;
    }
    if (p <= 0) return;
    final painter = _unitPainter(u, origin: _gradientOrigin(u));
    final at = shift + _unitOrigin(u, painter);
    final em = _size;
    final e = easeOutCubic(p);
    switch (reveal) {
      case WordReveal.word || WordReveal.letter || WordReveal.lead:
        final dy = (1 - e) * 0.28 * em;
        final blur = (1 - e) * 6 * em / 44;
        _withLayer(
          canvas,
          u.box.shift(shift).inflate(blur * 3 + 2),
          e,
          blur,
          () {
            painter.paint(canvas, at + Offset(0, dy));
          },
        );
      case WordReveal.mask:
        final lineH = _style.height == null ? em * 1.2 : em * _style.height!;
        final line = Rect.fromLTRB(
          u.box.left - em,
          u.baseline - lineH * 0.82,
          u.box.right + em,
          u.baseline + lineH * 0.26,
        ).shift(shift);
        canvas
          ..save()
          ..clipRect(line);
        painter.paint(canvas, at + Offset(0, (1 - e) * lineH * 1.05));
        canvas.restore();
      case WordReveal.drop:
        final land = easeOutBack(p, 1.2);
        final dy = -(1 - land) * 1.4 * em;
        _withLayer(
          canvas,
          u.box.shift(shift).inflate(em * 1.6),
          (p * 3).clamp(0, 1),
          0,
          () {
            painter.paint(canvas, at + Offset(0, dy));
          },
        );
      case WordReveal.turn:
        _paintTurned(canvas, u, painter, at, e);
      case WordReveal.none ||
          WordReveal.roll ||
          WordReveal.type ||
          WordReveal.spoken ||
          WordReveal.impact ||
          WordReveal.cloud ||
          WordReveal.loader ||
          WordReveal.light:
        painter.paint(canvas, at);
    }
  }

  /// A gradient accent is set across the accent words as the whole line
  /// lays them out, so a unit's own painter takes it from its place.
  Offset? _gradientOrigin(_Unit u) =>
      u.accent && _accents.length > 1 ? Offset(u.box.left, 0) : null;

  /// Draws [draw] at [opacity], blurred by [blur] (a sigma in points),
  /// within [bounds]; plainly when neither changes anything.
  void _withLayer(
    Canvas canvas,
    Rect bounds,
    double opacity,
    double blur,
    VoidCallback draw,
  ) {
    if (opacity <= 0) return;
    if (opacity >= 1 && blur <= 0.01) {
      draw();
      return;
    }
    final paint = Paint()..color = Color.fromRGBO(0, 0, 0, opacity);
    if (blur > 0.01) {
      paint.imageFilter = ui.ImageFilter.blur(
        sigmaX: blur,
        sigmaY: blur,
        tileMode: TileMode.decal,
      );
    }
    canvas.saveLayer(bounds, paint);
    draw();
    canvas.restore();
  }

  /// A word turned up from lying back to upright on its own baseline, in
  /// perspective: drawn flat into a picture, the picture turned.
  void _paintTurned(
    Canvas canvas,
    _Unit u,
    TextPainter painter,
    Offset at,
    double e,
  ) {
    const k = 3.0;
    final key = '${u.text}|${u.accent}|${u.box.left}';
    final (image, size) = _pictures.putIfAbsent(key, () {
      final rec = ui.PictureRecorder();
      final c = Canvas(rec)..scale(k);
      painter.paint(c, Offset.zero);
      final pic = rec.endRecording();
      final w = (painter.width * k).ceil(), h = (painter.height * k).ceil();
      final img = pic.toImageSync(math.max(1, w), math.max(1, h));
      pic.dispose();
      return (img, painter.size);
    });
    final base = painter.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    final angle = (1 - e) * math.pi / 2 * 0.98;
    // Turned about its baseline, seen through a perspective whose centre is
    // the word's own: the four matrices multiplied, so the perspective
    // carries the move to the word's place (setting the perspective entry
    // on a moved matrix shears the word instead).
    final pivot = Offset(at.dx + size.width / 2, at.dy + base);
    final m = Matrix4.translationValues(pivot.dx, pivot.dy, 0)
      ..multiply(Matrix4.identity()..setEntry(3, 2, -0.0035 * 44 / _size))
      ..multiply(Matrix4.rotationX(-angle))
      ..multiply(Matrix4.translationValues(-size.width / 2, -base, 0));
    canvas
      ..save()
      ..transform(m.storage);
    canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      Offset.zero & size,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(0, 0, 0, (e * 2).clamp(0, 1)),
    );
    canvas.restore();
  }

  void _paintCaret(
    Canvas canvas,
    _Layout l,
    Offset shift,
    List<double> starts,
    double age,
  ) {
    final done = revealLength(WordReveal.type, starts);
    if (!caretShows(age, done)) return;
    var typed = 0;
    for (var i = 0; i < l.units.length; i++) {
      if (age >= starts[i]) typed = l.units[i].end;
    }
    final at = l.painter.getOffsetForCaret(
      TextPosition(offset: typed),
      Rect.zero,
    );
    final h = l.painter.preferredLineHeight;
    final w = math.max(1.5, _size * 0.065);
    final r = Rect.fromLTWH(
      at.dx + _size * 0.04,
      at.dy + h * 0.1,
      w,
      h * 0.8,
    ).shift(shift);
    canvas.drawRect(
      r,
      Paint()..color = _style.color ?? const Color(0xFF111114),
    );
  }

  void _paintSwap(
    Canvas canvas,
    Offset offset,
    ({int from, int to, double change}) s,
  ) {
    final a = _layout(s.from, _width), b = _layout(s.to, _width);
    final sa = offset + _shiftOf(a), sb = offset + _shiftOf(b);
    final g = smoothStep(s.change);
    final e = easeOutCubic(s.change);
    final em = _size;
    for (var i = 0; i < a.units.length && i < b.units.length; i++) {
      final ua = a.units[i], ub = b.units[i];
      if (ua.part != null) continue;
      final pa = _unitPainter(ua, origin: _gradientOrigin(ua));
      final pb = _unitPainter(ub, origin: _gradientOrigin(ub));
      final from = sa + _unitOrigin(ua, pa), to = sb + _unitOrigin(ub, pb);
      if (_pieces[ua.piece].swaps) {
        // The old word goes up into a blur, the new one comes up out of it.
        final blurOut = e * 8 * em / 44, blurIn = (1 - e) * 8 * em / 44;
        _withLayer(canvas, ua.box.shift(sa).inflate(em), 1 - e, blurOut, () {
          pa.paint(canvas, from + Offset(0, -e * 0.55 * em));
        });
        _withLayer(canvas, ub.box.shift(sb).inflate(em), e, blurIn, () {
          pb.paint(canvas, to + Offset(0, (1 - e) * 0.55 * em));
        });
      } else {
        // Every other word glides to where the new line sets it.
        pa.paint(canvas, Offset.lerp(from, to, g)!);
      }
    }
  }

  // ── Roll ──────────────────────────────────────────────────────────────

  /// How many lines' height the drum's window is.
  static const _rollSpan = 4.8;

  final _rollPainters = <bool, List<TextPainter>>{};

  /// Each line of the words, set once in the words' colour ([plain]) or
  /// all in the accent.
  List<TextPainter> _rollLines({required bool plain}) =>
      _rollPainters.putIfAbsent(plain, () {
        final style = plain
            ? _style
            : _style.copyWith(color: _accents.first, foreground: null);
        return [
          for (final line in plainWords(_raw).split('\n'))
            TextPainter(
              text: TextSpan(text: line, style: style),
              textDirection: TextDirection.ltr,
            )..layout(),
        ];
      });

  /// The drum at the layer's time: each line turned on it by how far it
  /// is from the middle, drawn flat into a picture first and the picture
  /// turned (as a turned word is), softer and fainter the further round.
  void _paintRoll(Canvas canvas, Offset offset) {
    final plain = _rollLines(plain: true);
    final lit = _rollLines(plain: false);
    final n = plain.length;
    if (n == 0) return;
    final lineH = plain.first.height;
    // A line and a bit apart at the middle, closing up toward the edges.
    final radius = lineH * 2.75;
    const step = 0.42;
    final pos = rollPosition(_t - _revealStart, _look.step);
    final centre = offset + Offset(size.width / 2, size.height / 2);
    for (var i = 0; i < n; i++) {
      var d = (i - pos) % n;
      if (d > n / 2) d -= n;
      final a = d * step;
      if (a.abs() >= math.pi / 2) continue;
      final far = math.min(1.0, d.abs() / 2.2);
      final focus = math.max(0.0, 1 - d.abs());
      final scale = 1 + 0.08 * focus;
      final y = radius * math.sin(a);
      final z = radius * (math.cos(a) - 1);
      void line(TextPainter p, String key, double opacity) {
        if (opacity <= 0.003) return;
        final (image, sz) = _pictures.putIfAbsent('roll|$key|$i', () {
          const k = 3.0;
          final rec = ui.PictureRecorder();
          p.paint(Canvas(rec)..scale(k), Offset.zero);
          final pic = rec.endRecording();
          final img = pic.toImageSync(
            math.max(1, (p.width * k).ceil()),
            math.max(1, (p.height * k).ceil()),
          );
          pic.dispose();
          return (img, p.size);
        });
        final m = Matrix4.translationValues(centre.dx, centre.dy + y, 0)
          ..multiply(Matrix4.identity()..setEntry(3, 2, -0.0035 * 44 / _size))
          ..multiply(Matrix4.translationValues(0, 0, z))
          ..multiply(Matrix4.rotationX(-a))
          ..multiply(Matrix4.diagonal3Values(scale, scale, 1))
          ..multiply(
            Matrix4.translationValues(-sz.width / 2, -sz.height / 2, 0),
          );
        final blur = 3.2 * far * _size / 22;
        final paint = Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Color.fromRGBO(0, 0, 0, opacity);
        if (blur > 0.05) {
          paint.imageFilter = ui.ImageFilter.blur(
            sigmaX: blur,
            sigmaY: blur,
            tileMode: TileMode.decal,
          );
        }
        canvas
          ..save()
          ..transform(m.storage)
          ..drawImageRect(
            image,
            Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
            Offset.zero & sz,
            paint,
          )
          ..restore();
      }

      final opacity = 1 - 0.82 * far;
      // The focused line crossfades into the accent as it reaches the
      // middle.
      line(plain[i], 'plain', opacity * (1 - focus));
      line(lit[i], 'lit', opacity * focus);
    }
  }

  // ── Emphasis ──────────────────────────────────────────────────────────

  /// The colour accent words take on their box, from the box drawn (a
  /// kit's on-accent is for its own accent, not a line's own box): white on
  /// a deep or saturated box, as titles set it, the words' own dark ink on
  /// a light one (yellow, a pastel).
  Color get _onBox {
    final cs = _accents;
    final box =
        cs.map((c) => c.computeLuminance()).reduce((a, b) => a + b) / cs.length;
    if (box < 0.4) return const Color(0xFFFFFFFF);
    for (final c in [_onAccent, _style.color]) {
      if (c != null && c.computeLuminance() < 0.2) return c;
    }
    return const Color(0xFF111114);
  }

  /// How far the emphasis has played, 0 to 1 (0 before it).
  double _emphasis(_Layout l, List<double> starts) {
    final kind = _look.emphasis;
    if (kind == WordEmphasis.none || l.accentLines.isEmpty) return 0;
    var arrived = 0.0;
    for (var i = 0; i < l.units.length; i++) {
      if (l.units[i].accent) arrived = math.max(arrived, starts[i]);
    }
    final at =
        _look.emphasisAt ??
        _revealStart +
            (_look.reveal == WordReveal.none
                ? 0.3
                : arrived + _look.reveal.unitLength + 0.1);
    return ((_t - at) / kind.length).clamp(0.0, 1.0);
  }

  Rect _boxRect(Rect line) => Rect.fromLTRB(
    line.left - _size * 0.16,
    line.top + line.height * 0.08,
    line.right + _size * 0.16,
    line.bottom - line.height * 0.04,
  );

  void _paintEmphasisBehind(Canvas canvas, _Layout l, Offset shift, double p) {
    if (p <= 0) return;
    final cs = _accents;
    switch (_look.emphasis) {
      case WordEmphasis.box:
        final e = easeOutCubic(p);
        for (final line in l.accentLines) {
          final r = _boxRect(line).shift(shift);
          final grown = Rect.fromLTWH(r.left, r.top, r.width * e, r.height);
          final paint = Paint();
          if (cs.length > 1) {
            paint.shader = ui.Gradient.linear(r.centerLeft, r.centerRight, cs, [
              for (var i = 0; i < cs.length; i++) i / (cs.length - 1),
            ]);
          } else {
            paint.color = cs.first;
          }
          canvas.drawRRect(
            RRect.fromRectAndRadius(grown, Radius.circular(_size * 0.12)),
            paint,
          );
        }
      case WordEmphasis.glow:
        // Swells over the first third, settles to a soft rest.
        final a = p < 0.35 ? p / 0.35 : 1 - (p - 0.35) / 0.65 * 0.6;
        for (final line in l.accentLines) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              line.shift(shift).inflate(_size * 0.1),
              Radius.circular(_size * 0.4),
            ),
            Paint()
              ..color = cs.first.withValues(alpha: 0.32 * a)
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, _size * 0.45),
          );
        }
      case WordEmphasis.none ||
          WordEmphasis.underline ||
          WordEmphasis.sheen ||
          WordEmphasis.frame:
        break;
    }
  }

  void _paintEmphasisOver(Canvas canvas, _Layout l, Offset shift, double p) {
    if (p <= 0) return;
    switch (_look.emphasis) {
      case WordEmphasis.box:
        // Where the box has reached, the accent words are the page's colour.
        final e = easeOutCubic(p);
        final white = _layout(_swap.from, _width, accentColour: _onBox);
        canvas.save();
        final clip = Path();
        for (final line in l.accentLines) {
          final r = _boxRect(line).shift(shift);
          clip.addRect(Rect.fromLTWH(r.left, r.top, r.width * e, r.height));
        }
        canvas.clipPath(clip);
        white.painter.paint(canvas, shift);
        canvas.restore();
      case WordEmphasis.underline:
        final e = easeOutCubic(p);
        final paint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = math.max(1.5, _size * 0.075)
          ..color = _accents.first;
        for (final line in l.accentLines) {
          final r = line.shift(shift);
          final y = r.bottom - r.height * 0.06;
          final path = Path()
            ..moveTo(r.left - _size * 0.06, y)
            ..cubicTo(
              r.left + r.width * 0.3,
              y - _size * 0.12,
              r.left + r.width * 0.62,
              y + _size * 0.1,
              r.right + _size * 0.08,
              y - _size * 0.06,
            );
          for (final m in path.computeMetrics()) {
            canvas.drawPath(m.extractPath(0, m.length * e), paint);
          }
        }
      case WordEmphasis.sheen:
        if (p >= 1) return;
        for (final line in l.accentLines) {
          final r = line.shift(shift);
          final x = r.left - r.width * 0.3 + (r.width * 1.6) * p;
          canvas
            ..save()
            ..clipRect(r.inflate(_size * 0.1));
          final band = Paint()
            ..blendMode = BlendMode.srcATop
            ..shader = ui.Gradient.linear(
              Offset(x - _size * 0.8, r.top),
              Offset(x + _size * 0.8, r.bottom),
              const [Color(0x00FFFFFF), Color(0xCCFFFFFF), Color(0x00FFFFFF)],
              const [0, 0.5, 1],
            );
          canvas.saveLayer(r.inflate(_size * 0.1), Paint());
          l.painter.paint(canvas, shift);
          canvas
            ..drawRect(r.inflate(_size * 0.1), band)
            ..restore()
            ..restore();
        }
      case WordEmphasis.frame:
        // A thin outline drawing itself round them, from the top left,
        // clockwise.
        final e = smoothStep(p);
        final paint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.5, _size * 0.045)
          ..strokeCap = StrokeCap.round
          ..color = _accents.first;
        for (final line in l.accentLines) {
          final r = Rect.fromLTRB(
            line.left - _size * 0.2,
            line.top + line.height * 0.02,
            line.right + _size * 0.2,
            line.bottom + line.height * 0.02,
          ).shift(shift);
          final box = Path()
            ..addRRect(
              RRect.fromRectAndRadius(r, Radius.circular(_size * 0.14)),
            );
          for (final m in box.computeMetrics()) {
            canvas.drawPath(m.extractPath(0, m.length * e), paint);
          }
        }
      case WordEmphasis.none || WordEmphasis.glow:
        break;
    }
  }

  // ── Impact, lead and stretch ──────────────────────────────────────────

  /// Whether a stretch is gliding to [_next] now.
  bool get _gliding => _next.isNotEmpty && _toNext > 0 && _toNext < 1;

  /// The whole line landing from large on a spring, and a thin ring of
  /// light spreading from it once.
  void _paintImpact(Canvas canvas, _Layout l, Offset shift, double age) {
    final box = shift & l.painter.size;
    final centre = box.center;
    final land = (age / impactLand).clamp(0.0, 1.0);
    // The ring: from the line's edge outward, thinning and fading as it
    // goes; it starts as the line lands.
    final rp = ((age - impactLand * 0.5) / (impactRing - impactLand * 0.5))
        .clamp(0.0, 1.0);
    if (rp > 0 && rp < 1) {
      final e = easeOutCubic(rp);
      final base = math.max(box.width, box.height) * 0.55;
      canvas.drawOval(
        Rect.fromCenter(
          center: centre,
          width: (base + base * 0.9 * e) * 2,
          height: (base * 0.42 + base * 0.6 * e) * 2,
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1, _size * 0.05 * (1 - e))
          ..color = _accents.first.withValues(alpha: 0.85 * (1 - e)),
      );
    }
    final scale = 1 + (impactFrom - 1) * (1 - easeOutBack(land, 1.25));
    final blur = (1 - land) * 5 * _size / 44;
    final paint = Paint()
      ..color = Color.fromRGBO(0, 0, 0, (age / 0.12).clamp(0.0, 1.0));
    if (blur > 0.05) {
      paint.imageFilter = ui.ImageFilter.blur(
        sigmaX: blur,
        sigmaY: blur,
        tileMode: TileMode.decal,
      );
    }
    canvas
      ..save()
      ..translate(centre.dx, centre.dy)
      ..scale(scale)
      ..translate(-centre.dx, -centre.dy)
      ..saveLayer(box.inflate(_size * 1.2), paint);
    l.painter.paint(canvas, shift);
    canvas
      ..restore()
      ..restore();
  }

  /// A lead's accent words: large and soft in the middle of the line, then
  /// shrinking into their place in it.
  void _paintLead(Canvas canvas, _Layout l, Offset shift, double age) {
    final accent = [
      for (final u in l.units)
        if (u.accent && u.part == null) u,
    ];
    if (accent.isEmpty) return;
    final k = leadAt(age);
    if (k.shows <= 0) return;
    final group = accent
        .map((u) => u.box)
        .reduce((a, b) => a.expandToInclude(b));
    final mid = l.painter.size.center(Offset.zero);
    final from = group.center, to = Offset.lerp(mid, from, k.placed)!;
    final scale = leadFrom + (1 - leadFrom) * k.placed;
    final blur = k.soft * 8 * _size / 44;
    final paint = Paint()..color = Color.fromRGBO(0, 0, 0, k.shows);
    if (blur > 0.05) {
      paint.imageFilter = ui.ImageFilter.blur(
        sigmaX: blur,
        sigmaY: blur,
        tileMode: TileMode.decal,
      );
    }
    final bounds = group.shift(shift).inflate(_size * 0.6);
    canvas
      ..save()
      ..translate(shift.dx + to.dx, shift.dy + to.dy)
      ..scale(scale)
      ..translate(-shift.dx - from.dx, -shift.dy - from.dy)
      ..saveLayer(bounds, paint);
    for (final u in accent) {
      final painter = _unitPainter(u, origin: _gradientOrigin(u));
      painter.paint(canvas, shift + _unitOrigin(u, painter));
    }
    canvas
      ..restore()
      ..restore();
  }

  /// A cloud: each line a word hanging in depth round the middle, flying
  /// forward from far off (small, faint, soft) through the focal plane
  /// (sharp, its own size, in the accent) and on past the eye (large, soft,
  /// gone); the last one lands sharp in the middle.
  void _paintCloud(Canvas canvas, Offset offset) {
    final plain = _rollLines(plain: true);
    final lit = _rollLines(plain: false);
    final n = plain.length;
    if (n == 0) return;
    final centre = offset + Offset(size.width / 2, size.height / 2);
    final reach = size.width * 0.42;
    final age = _t - _revealStart;
    for (var i = 0; i < n; i++) {
      final q = cloudAt(i, n, age, _look.step);
      if (q <= 0 || q >= 1) continue;
      final scale = math.pow(4, q - 0.5).toDouble();
      // Each in its own direction (the golden angle apart); the last one
      // comes to the middle as it lands.
      final a = i * 2.39996 - math.pi / 2;
      final toward = i == n - 1
          ? 1 - smoothStep((q / 0.5).clamp(0.0, 1.0))
          : 1.0;
      final r = reach * (scale - 0.5) * 0.9 * toward + reach * 0.18 * toward;
      final at = centre + Offset(math.cos(a) * r, math.sin(a) * r * 0.75);
      final focus = (1 - (q - 0.5).abs() * 4).clamp(0.0, 1.0);
      final blur = (q - 0.5).abs() * 2 * 9 * _size / 44;
      final opacity =
          math.min(1.0, q * 5) *
          (q > 0.8 ? ((1 - q) / 0.2).clamp(0.0, 1.0) : 1);
      void draw(TextPainter p, double o) {
        if (o <= 0.003) return;
        final paint = Paint()..color = Color.fromRGBO(0, 0, 0, o);
        if (blur > 0.05) {
          paint.imageFilter = ui.ImageFilter.blur(
            sigmaX: blur,
            sigmaY: blur,
            tileMode: TileMode.decal,
          );
        }
        final box = Rect.fromCenter(
          center: at,
          width: p.width * scale,
          height: p.height * scale,
        );
        canvas
          ..saveLayer(box.inflate(blur * 3 + 4), paint)
          ..translate(at.dx, at.dy)
          ..scale(scale);
        p.paint(canvas, Offset(-p.width / 2, -p.height / 2));
        canvas.restore();
      }

      draw(plain[i], opacity * (1 - focus));
      draw(lit[i], opacity * focus);
    }
  }

  /// A loader's squares bouncing in a row over the line's middle, then each
  /// letter flying out of its square into its place.
  void _paintLoader(
    Canvas canvas,
    _Layout l,
    Offset shift,
    List<double> starts,
    double age,
  ) {
    const squares = 5;
    final n = l.units.length;
    if (n == 0) return;
    final side = _size * 0.2, gap = _size * 0.14;
    final mid = shift + l.painter.size.center(Offset.zero);
    Offset square(int j) =>
        mid +
        Offset(
          (j - (squares - 1) / 2) * (side + gap),
          -_size *
              0.35 *
              (age < loaderBounce
                  ? math.sin(age * math.pi * 2.4 + j * 0.7).abs()
                  : 0),
        );
    // Which square each letter comes out of: the row spread over the line.
    int from(int i) => (i * squares / n).floor().clamp(0, squares - 1);
    final paint = Paint()..color = _accents.first;
    for (var j = 0; j < squares; j++) {
      // A square goes as its first letter comes out of it.
      final first = List.generate(
        n,
        (i) => i,
      ).firstWhere((i) => from(i) == j, orElse: () => -1);
      final gone = first < 0
          ? 1.0
          : ((age - starts[first]) / 0.25).clamp(0.0, 1.0);
      if (gone >= 1) continue;
      final at = square(j);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: at,
            width: side * (1 - gone),
            height: side * (1 - gone),
          ),
          Radius.circular(side * 0.2),
        ),
        paint..color = _accents.first.withValues(alpha: 1 - gone),
      );
    }
    for (var i = 0; i < n; i++) {
      final u = l.units[i];
      if (u.part != null) continue;
      final p = ((age - starts[i]) / WordReveal.loader.unitLength).clamp(
        0.0,
        1.0,
      );
      if (p <= 0) continue;
      final painter = _unitPainter(u, origin: _gradientOrigin(u));
      final own = shift + _unitOrigin(u, painter);
      final e = easeOutCubic(p);
      final c = own + Offset(painter.width / 2, painter.height / 2);
      final start = square(from(i));
      final now = Offset.lerp(start, c, e)!;
      final k = 0.3 + 0.7 * e;
      _withLayer(
        canvas,
        Rect.fromCenter(
          center: now,
          width: painter.width * 2,
          height: painter.height * 2,
        ),
        e,
        0,
        () {
          canvas
            ..save()
            ..translate(now.dx, now.dy)
            ..scale(k);
          painter.paint(
            canvas,
            Offset(-painter.width / 2, -painter.height / 2),
          );
          canvas.restore();
        },
      );
    }
  }

  /// A point of the accent falling on a short trail to the middle of the
  /// line, and each word opening out from where it landed, the nearest
  /// first.
  void _paintLight(
    Canvas canvas,
    _Layout l,
    Offset shift,
    List<double> starts,
    double age,
  ) {
    final land = shift + l.painter.size.center(Offset.zero);
    final fall = (age / lightFall).clamp(0.0, 1.0);
    final top = land.dy - _size * 7;
    final light = _accents.first;
    final r = math.max(2.0, _size * 0.08);
    if (fall < 1) {
      // Falling: faster as it goes; a short trail of fading points above.
      for (var k = 4; k >= 0; k--) {
        final f = (fall - k * 0.035).clamp(0.0, 1.0);
        final y = top + (land.dy - top) * f * f;
        canvas.drawCircle(
          Offset(land.dx, y),
          r * (1 - k * 0.15),
          Paint()
            ..color = light.withValues(
              alpha: (1 - k * 0.22) * (k == 0 ? 1 : 0.5),
            )
            ..maskFilter = k == 0 ? null : MaskFilter.blur(BlurStyle.normal, r),
        );
      }
    } else {
      // Landed: it spreads into the words and is gone.
      final out = ((age - lightFall) / 0.25).clamp(0.0, 1.0);
      if (out < 1) {
        canvas.drawCircle(
          land,
          r * (1 + 3 * out),
          Paint()
            ..color = light.withValues(alpha: 0.8 * (1 - out))
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * (1 + 2 * out)),
        );
      }
    }
    for (var i = 0; i < l.units.length; i++) {
      final u = l.units[i];
      if (u.part != null) continue;
      final p = ((age - starts[i]) / WordReveal.light.unitLength).clamp(
        0.0,
        1.0,
      );
      if (p <= 0) continue;
      final painter = _unitPainter(u, origin: _gradientOrigin(u));
      final own = shift + _unitOrigin(u, painter);
      final e = easeOutCubic(p);
      final c = own + Offset(painter.width / 2, painter.height / 2);
      final now = Offset.lerp(land, c, e)!;
      final k = 0.4 + 0.6 * e;
      final blur = (1 - e) * 4 * _size / 44;
      _withLayer(
        canvas,
        Rect.fromCenter(
          center: now,
          width: painter.width * 2,
          height: painter.height * 2,
        ),
        e,
        blur,
        () {
          canvas
            ..save()
            ..translate(now.dx, now.dy)
            ..scale(k);
          painter.paint(
            canvas,
            Offset(-painter.width / 2, -painter.height / 2),
          );
          canvas.restore();
        },
      );
    }
  }

  /// A stretch gliding from these words to [_next] (one letter longer):
  /// every other word glides to where the longer line sets it, and the
  /// stretched word opens up at the new letter.
  void _paintStretch(Canvas canvas, Offset offset) {
    final a = _layout(0, _width, byWords: true);
    final b = _layout(0, _width, raw: _next, byWords: true);
    final sa = offset + _shiftOf(a), sb = offset + _shiftOf(b);
    final g = smoothStep(_toNext);
    for (var i = 0; i < a.units.length && i < b.units.length; i++) {
      final ua = a.units[i], ub = b.units[i];
      if (ua.part != null) continue;
      final pa = _unitPainter(ua, origin: _gradientOrigin(ua));
      final pb = _unitPainter(ub, origin: _gradientOrigin(ub));
      final from = sa + _unitOrigin(ua, pa), to = sb + _unitOrigin(ub, pb);
      final at = Offset.lerp(from, to, g)!;
      if (ua.text == ub.text) {
        pa.paint(canvas, at);
        continue;
      }
      // Where the words part: the new letter goes in there, opening as the
      // glide goes, and what follows it slides on by its width.
      var cut = 0;
      while (cut < ua.text.length && ua.text[cut] == ub.text[cut]) {
        cut++;
      }
      double x(int i) =>
          pb.getOffsetForCaret(TextPosition(offset: i), Rect.zero).dx;
      final open = x(cut + 1) - x(cut);
      final h = pb.height;
      canvas
        ..save()
        ..clipRect(
          Rect.fromLTWH(
            at.dx - _size,
            at.dy - h,
            x(cut) + open * g + _size,
            h * 3,
          ),
        );
      pb.paint(canvas, at);
      canvas
        ..restore()
        ..save()
        ..clipRect(
          Rect.fromLTWH(
            at.dx + x(cut) + open * g,
            at.dy - h,
            pb.width + _size,
            h * 3,
          ),
        );
      // What follows the new letter, slid back by what has not opened yet.
      pb.paint(canvas, at - Offset(open * (1 - g), 0));
      canvas.restore();
    }
  }

  /// Lets go of every layout, painter and picture made for the words.
  void _forget() {
    for (final (img, _) in _pictures.values) {
      img.dispose();
    }
    _pictures.clear();
    for (final p in _units.values) {
      p.dispose();
    }
    _units.clear();
    for (final l in _layouts.values) {
      l.painter.dispose();
    }
    _layouts.clear();
    for (final list in _rollPainters.values) {
      for (final p in list) {
        p.dispose();
      }
    }
    _rollPainters.clear();
  }

  @override
  void dispose() {
    _forget();
    super.dispose();
  }
}

extension on TextPainter {
  /// Lays out as plain text does: at its own width when the words fit on
  /// one line (a paragraph laid out wider and then aligned lands its glyphs
  /// a fraction of a pixel away), else wrapped at [maxWidth].
  void layoutLikeText(double maxWidth) {
    layout();
    if (width > maxWidth) layout(maxWidth: maxWidth);
  }
}
