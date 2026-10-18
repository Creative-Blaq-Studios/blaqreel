import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter/rendering.dart';

import 'moves/spoken.dart';
import 'time.dart';

export 'moves/spoken.dart' show SpokenReveal, readableOn;

/// How [Words] arrive.
enum Reveal {
  /// Letter by letter, each rising into place from under its line.
  letters,

  /// Word by word, each rising into place.
  words,

  /// Typed, a character at a time, behind a caret.
  typewriter,

  /// All at once, fading up from a little below.
  fade,

  /// All at once and faint, each word lighting as it is said: the spoken
  /// line of a narrated reel. Needs [Words.times].
  spoken,
}

/// Words drawn flat over the world, arriving and leaving on their own clock.
///
/// Put the part to colour in braces — `'Split the {cart} bill'` — or name it
/// with [highlight]; it takes [accent], and with [marker] a band of
/// [markerColor] sweeps in behind it once it has landed.
class Words {
  /// The words, with any accented part in braces.
  final String text;

  /// When they start to arrive.
  final Duration at;

  /// When they leave, or null to stay.
  final Duration? until;

  /// Their style.
  final TextStyle style;

  /// A part to accent, besides any in braces.
  final String? highlight;

  /// The accent colour.
  final Color? accent;

  /// Draws a band behind the accented part once it lands.
  final bool marker;

  /// The band's colour; the accent at a third by default.
  final Color? markerColor;

  /// Where they sit inside the format's safe area.
  final Alignment align;

  /// How the lines line up with each other.
  final TextAlign textAlign;

  /// The widest they get, as a fraction of the safe area's width.
  final double maxWidth;

  /// How they arrive.
  final Reveal reveal;

  /// Time between letters, or words.
  final Duration stagger;

  /// Time each letter or word takes to land.
  final Duration rise;

  /// A sound cue as they start to arrive, or null for none.
  final String? sound;

  /// Keeps them on one line: the type shrinks until they fit the width.
  final bool fit;

  /// How much of the frame's foot they keep clear of, as a fraction of its
  /// height: a long line shrinks to stay above it (see [fitted]).
  final double floor;

  /// Moved from where [align] puts it, as fractions of the frame: `0.1`
  /// across is a tenth of the frame's width.
  final Offset offset;

  /// A backing plate behind the words, so they read over whatever is
  /// behind them; null draws none.
  final Color? plate;

  /// Blurs what is behind the plate, as frosted glass, by this sigma.
  final double plateBlur;

  /// The plate's corner radius, as a fraction of the type's size: 0 square,
  /// 0.6 or more a pill.
  final double plateRadius;

  /// Drawn behind the scene's layers (the phone, its parts) rather than in
  /// front of them.
  final bool behind;

  /// For [Reveal.spoken]: when each word is said, one per word of [plain]
  /// split on spaces, on the scene's clock.
  final List<Duration>? times;

  /// For [Reveal.spoken]: how faint a word is before it is said, 0 to 1.
  final double unspoken;

  /// Draws the marker as a box behind the whole accented part, from the
  /// moment it appears, rather than a band that sweeps in under it: a
  /// badge (`{STEP 01} Say it`).
  final bool markerBox;

  /// For [Reveal.spoken]: how each word shows as it is said: lit from
  /// faint, typed, risen from behind its line, or turned to the accent.
  final SpokenReveal spokenReveal;

  /// Words.
  const Words(
    this.text, {
    required this.at,
    required this.style,
    this.until,
    this.highlight,
    this.accent,
    this.marker = false,
    this.markerColor,
    this.align = Alignment.bottomLeft,
    this.textAlign = TextAlign.left,
    this.maxWidth = 1,
    this.reveal = Reveal.letters,
    this.stagger = const Duration(milliseconds: 55),
    this.rise = const Duration(milliseconds: 700),
    this.sound,
    this.fit = false,
    this.floor = 0,
    this.offset = Offset.zero,
    this.plate,
    this.plateBlur = 0,
    this.plateRadius = 0,
    this.behind = false,
    this.times,
    this.unspoken = 0.2,
    this.markerBox = false,
    this.spokenReveal = SpokenReveal.light,
    this.mark,
  }) : assert(reveal != Reveal.spoken || times != null);

  /// A name the studio finds them by in a frame (`words`, `open.lines`):
  /// see [ReelMark]. Null for none.
  final String? mark;

  /// These words with what is given changed.
  Words copyWith({
    TextStyle? style,
    Alignment? align,
    TextAlign? textAlign,
    double? maxWidth,
    Offset? offset,
    Color? accent,
    String? mark,
    Color? plate,
    bool noPlate = false,
    bool? marker,
    Color? markerColor,
  }) => Words(
    text,
    at: at,
    style: style ?? this.style,
    until: until,
    highlight: highlight,
    accent: accent ?? this.accent,
    marker: marker ?? this.marker,
    markerColor: markerColor ?? this.markerColor,
    align: align ?? this.align,
    textAlign: textAlign ?? this.textAlign,
    maxWidth: maxWidth ?? this.maxWidth,
    reveal: reveal,
    stagger: stagger,
    rise: rise,
    sound: sound,
    fit: fit,
    floor: floor,
    offset: offset ?? this.offset,
    plate: noPlate ? null : plate ?? this.plate,
    plateBlur: noPlate ? 0 : plateBlur,
    plateRadius: plateRadius,
    behind: behind,
    times: times,
    unspoken: unspoken,
    markerBox: markerBox,
    spokenReveal: spokenReveal,
    mark: mark ?? this.mark,
  );

  /// These words sized for a line of [maxWidth]: with [fit], shrunk to
  /// sit on one line; otherwise shrunk only if a single word is longer than
  /// a line, so that no word is ever broken in two. With [maxHeight], also
  /// shrunk until all their lines fit that tall (a long line in large type
  /// never runs off the frame), to no less than 40% of their size.
  Words fitted(double maxWidth, {double? maxHeight}) {
    double widthOf(String text) => (TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout()).width;
    final widest = fit
        ? widthOf(plain)
        : plain.split(RegExp(r'\s+')).map(widthOf).fold(0.0, math.max);
    final wide = widest <= maxWidth
        ? this
        : _sized((style.fontSize ?? 14) * maxWidth / widest * 0.98);
    if (maxHeight == null || maxHeight <= 0) return wide;
    final from = wide.style.fontSize ?? 14;
    var out = wide;
    for (var i = 0; i < 10; i++) {
      final h = WordsPainter.layout(out, maxWidth).height;
      if (h <= maxHeight) break;
      final size = math.max(
        from * 0.4,
        (out.style.fontSize ?? 14) * math.max(0.8, maxHeight / h) * 0.98,
      );
      if (size >= (out.style.fontSize ?? 14)) break;
      out = out._sized(size);
    }
    return out;
  }

  /// These words with their type at [size], tracking scaled with it.
  Words _sized(double size) => copyWith(
    style: style.copyWith(
      fontSize: size,
      letterSpacing: style.letterSpacing == null
          ? null
          : style.letterSpacing! * size / (style.fontSize ?? 14),
    ),
  );

  /// The text with the braces taken out.
  String get plain => text.replaceAll('{', '').replaceAll('}', '');

  /// The accented ranges of [plain].
  List<(int, int)> get accents {
    final ranges = <(int, int)>[];
    var removed = 0;
    for (final m in RegExp(r'\{([^}]*)\}').allMatches(text)) {
      final start = m.start - removed;
      ranges.add((start, start + m.group(1)!.length));
      removed += 2;
    }
    final h = highlight;
    if (h != null && h.isNotEmpty) {
      final i = plain.indexOf(h);
      if (i >= 0) ranges.add((i, i + h.length));
    }
    return ranges;
  }

  /// When the last of them has landed.
  Duration get landed {
    final p = plain;
    if (reveal == Reveal.spoken) {
      final ts = times ?? const <Duration>[];
      return ts.isEmpty ? at : ts.reduce((a, b) => a > b ? a : b);
    }
    final steps = switch (reveal) {
      Reveal.letters || Reveal.typewriter => p.length - 1,
      Reveal.words => p.split(RegExp(r'\s+')).length - 1,
      Reveal.fade || Reveal.spoken => 0,
    };
    return at + stagger * math.max(steps, 0) + rise;
  }
}

/// Paints [Words] at a moment.
class WordsPainter extends CustomPainter {
  /// The words.
  final Words words;

  /// The moment.
  final Duration t;

  /// The widest they may be.
  final double maxWidth;

  /// A painter.
  WordsPainter(this.words, this.t, {required this.maxWidth});

  /// The laid-out words, unrisen: callers size the box from it.
  static TextPainter layout(Words words, double maxWidth) => TextPainter(
    text: TextSpan(text: words.plain, style: words.style),
    textDirection: TextDirection.ltr,
    textAlign: words.textAlign,
  )..layout(maxWidth: maxWidth);

  static const Curve _rise = Ease.out;

  @override
  void paint(Canvas canvas, Size size) {
    if (t < words.at) return;
    if (words.reveal == Reveal.spoken) {
      _paintSpoken(canvas);
      return;
    }
    final until = words.until;
    var leaving = 0.0;
    if (until != null) {
      leaving = progress(t, until, until + 450.ms, curve: Ease.leave);
      if (leaving >= 1) return;
    }

    final plain = words.plain;
    final whole = layout(words, maxWidth);
    final accents = words.accents;
    bool accented(int i) => accents.any((r) => i >= r.$1 && i < r.$2);
    final base = words.style.color ?? const Color(0xFFFFFFFF);
    final wordIndex = _wordIndexes(plain);

    if (words.marker && words.accent != null) {
      _paintMarker(canvas, whole, accents, leaving);
    }

    var lastX = 0.0;
    var lastY = 0.0;
    var lastH = 0.0;
    var shown = 0;
    for (var i = 0; i < plain.length; i++) {
      final ch = plain[i];
      final start = switch (words.reveal) {
        Reveal.letters || Reveal.typewriter => words.at + words.stagger * i,
        Reveal.words => words.at + words.stagger * wordIndex[i],
        Reveal.fade || Reveal.spoken => words.at,
      };
      var p = switch (words.reveal) {
        Reveal.typewriter => t >= start ? 1.0 : 0.0,
        _ => progress(t, start, start + words.rise, curve: _rise),
      };
      if (p <= 0) continue;
      shown = i + 1;
      final caret = whole.getOffsetForCaret(TextPosition(offset: i), Rect.zero);
      final color = accented(i) && words.accent != null ? words.accent! : base;
      final glyph = TextPainter(
        text: TextSpan(
          text: ch,
          style: words.style.copyWith(color: color),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      lastX = caret.dx + glyph.width;
      lastY = caret.dy;
      lastH = glyph.height;
      if (ch.trim().isEmpty) continue;

      // Leaving, the letters go up and out in the order they came.
      final out = (leaving * 1.4 - i / math.max(plain.length, 1) * 0.4).clamp(
        0.0,
        1.0,
      );
      p = p * (1 - out);
      final alpha = switch (words.reveal) {
        Reveal.fade => p,
        _ => (p * 1.6).clamp(0.0, 1.0),
      };
      final rise = switch (words.reveal) {
        Reveal.typewriter => 0.0,
        Reveal.fade => (1 - p) * glyph.height * 0.25,
        _ => (1 - p) * glyph.height * 0.9,
      };
      final dy = out > 0 ? -out * glyph.height * 0.6 : rise;

      canvas.save();
      if (words.reveal == Reveal.letters || words.reveal == Reveal.words) {
        // The line the letters rise from: everything below it is hidden, so
        // a letter appears from nowhere rather than sliding up the screen.
        canvas.clipRect(
          Rect.fromLTRB(
            caret.dx - glyph.height,
            caret.dy - glyph.height,
            caret.dx + glyph.width + glyph.height,
            caret.dy + glyph.height,
          ),
        );
      }
      final paint = TextPainter(
        text: TextSpan(
          text: ch,
          style: words.style.copyWith(
            color: color.withValues(alpha: color.a * alpha),
            shadows: [
              for (final s in words.style.shadows ?? const <Shadow>[])
                Shadow(
                  color: s.color.withValues(alpha: s.color.a * alpha),
                  offset: s.offset,
                  blurRadius: s.blurRadius,
                ),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      paint.paint(canvas, Offset(caret.dx, caret.dy + dy));
      canvas.restore();
    }

    if (words.reveal == Reveal.typewriter && leaving == 0) {
      final typing = shown < plain.length;
      final blink = (secondsOf(t) * 2).floor().isEven;
      if (typing || blink) {
        canvas.drawRect(
          Rect.fromLTWH(lastX + 2, lastY + lastH * 0.12, 3, lastH * 0.76),
          Paint()..color = words.accent ?? base,
        );
      }
    }
  }

  /// A spoken line: in quickly, every word faint until it is said, then
  /// lit; accented words get their marker as they are said; out quickly.
  void _paintSpoken(Canvas canvas) {
    final until = words.until;
    final shown =
        progress(t, words.at, words.at + 150.ms) *
        (until == null ? 1 : 1 - progress(t, until, until + 150.ms));
    if (shown <= 0) return;
    if (words.spokenReveal != SpokenReveal.light) {
      paintSpokenReveal(canvas, words, t, maxWidth, shown, words.spokenReveal);
      return;
    }
    final plain = words.plain;
    final whole = layout(words, maxWidth);
    final accents = words.accents;
    bool accented(int i) => accents.any((r) => i >= r.$1 && i < r.$2);
    final base = words.style.color ?? const Color(0xFFFFFFFF);
    final index = _wordIndexes(plain);
    final times = words.times!;
    Duration said(int word) =>
        times.isEmpty ? words.at : times[word.clamp(0, times.length - 1)];

    if (words.marker && words.markerColor != null) {
      final color = words.markerColor!;
      for (final (a, b) in accents) {
        if (a >= plain.length) continue;
        final at = said(index[a]);
        final sweep = progress(t, at - 30.ms, at + 220.ms, curve: _rise);
        if (sweep <= 0) continue;
        for (final box in whole.getBoxesForSelection(
          TextSelection(baseOffset: a, extentOffset: b),
        )) {
          final r = box.toRect();
          canvas.drawRect(
            Rect.fromLTRB(
              r.left - 2,
              r.top + r.height * 0.62,
              r.left - 2 + (r.width + 4) * sweep,
              r.bottom - r.height * 0.04,
            ),
            Paint()..color = color.withValues(alpha: color.a * shown),
          );
        }
      }
    }
    for (var i = 0; i < plain.length; i++) {
      final ch = plain[i];
      if (ch.trim().isEmpty) continue;
      final at = said(index[i]);
      final lit = progress(t, at - 30.ms, at + 90.ms);
      final alpha = (words.unspoken + (1 - words.unspoken) * lit) * shown;
      final color = accented(i) && words.accent != null ? words.accent! : base;
      final caret = whole.getOffsetForCaret(TextPosition(offset: i), Rect.zero);
      (TextPainter(
        text: TextSpan(
          text: ch,
          style: words.style.copyWith(
            color: color.withValues(alpha: color.a * alpha),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout()).paint(canvas, caret);
    }
  }

  void _paintMarker(
    Canvas canvas,
    TextPainter whole,
    List<(int, int)> accents,
    double leaving,
  ) {
    final color = words.markerColor ?? words.accent!.withValues(alpha: 0.32);
    if (words.markerBox) {
      // A badge: the box comes with the words, behind all of the part.
      final shown =
          progress(t, words.at, words.at + words.rise) * (1 - leaving);
      if (shown <= 0) return;
      final size = words.style.fontSize ?? 14;
      for (final (a, b) in accents) {
        for (final box in whole.getBoxesForSelection(
          TextSelection(baseOffset: a, extentOffset: b),
        )) {
          final r = box.toRect();
          canvas.drawRect(
            Rect.fromLTRB(
              r.left - size * 0.5,
              r.top - size * 0.28,
              r.right + size * 0.5,
              r.bottom + size * 0.2,
            ),
            Paint()..color = color.withValues(alpha: color.a * shown),
          );
        }
      }
      return;
    }
    final sweep =
        progress(
          t,
          words.landed - 200.ms,
          words.landed + 350.ms,
          curve: _rise,
        ) *
        (1 - leaving);
    if (sweep <= 0) return;
    for (final (a, b) in accents) {
      for (final box in whole.getBoxesForSelection(
        TextSelection(baseOffset: a, extentOffset: b),
      )) {
        final r = box.toRect();
        final band = Rect.fromLTRB(
          r.left - 6,
          r.top + r.height * 0.45,
          r.left - 6 + (r.width + 12) * sweep,
          r.bottom - r.height * 0.05,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(band, const Radius.circular(4)),
          Paint()..color = color,
        );
      }
    }
  }

  static List<int> _wordIndexes(String text) {
    final out = <int>[];
    var word = 0;
    var inSpace = false;
    for (var i = 0; i < text.length; i++) {
      final space = text[i].trim().isEmpty;
      if (!space && inSpace) word++;
      inSpace = space;
      out.add(word);
    }
    return out;
  }

  @override
  bool shouldRepaint(WordsPainter old) =>
      old.t != t || old.words != words || old.maxWidth != maxWidth;
}
