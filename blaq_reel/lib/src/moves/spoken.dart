import 'dart:math' as math;

import 'package:flutter/rendering.dart';

import '../time.dart';
import '../words.dart';

/// How a spoken line ([Reveal.spoken]) shows each word as it is said.
enum SpokenReveal {
  /// Every word faint until it is said, then lit.
  light,

  /// Nothing until said: each word's characters are typed as it is said,
  /// behind a blinking caret that leaves after the last word.
  type,

  /// Nothing until said: each word rises into place from behind its line.
  mask,

  /// Every word in ink from the start; the accented ones turn to the accent
  /// as they are said, a highlight sweeping across them.
  swap;

  /// The reveal a spec names (`spoken`, `type`, `mask`, `swap`); `spoken`
  /// and anything else is [light].
  static SpokenReveal of(String? id) => switch (id) {
    'type' => type,
    'mask' => mask,
    'swap' => swap,
    _ => light,
  };
}

/// [color] darkened (on a light [ground]) or lightened (on a dark one)
/// until it stands out from it by [contrast]: an accent drawn as text,
/// which a pale brand colour on a pale ground would not be.
Color readableOn(Color color, Color ground, {double contrast = 3}) {
  double ratio(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
  }

  final toward = ground.computeLuminance() > 0.4
      ? const Color(0xFF000000)
      : const Color(0xFFFFFFFF);
  var c = color;
  for (var k = 1; k <= 20 && ratio(c, ground) < contrast; k++) {
    c = Color.lerp(color, toward, k / 20)!;
  }
  return c;
}

/// Paints a spoken line drawn by [style] (anything but [SpokenReveal.light],
/// which [WordsPainter] draws itself): [words] at [t], laid out at
/// [maxWidth], [shown] of the way in (it comes and goes quickly).
void paintSpokenReveal(
  Canvas canvas,
  Words words,
  Duration t,
  double maxWidth,
  double shown,
  SpokenReveal style,
) {
  final plain = words.plain;
  final whole = WordsPainter.layout(words, maxWidth);
  final accents = words.accents;
  bool accented(int i) => accents.any((r) => i >= r.$1 && i < r.$2);
  final base = words.style.color ?? const Color(0xFFFFFFFF);
  final accent = words.accent ?? base;
  final marker = words.markerColor ?? accent;
  final index = _wordIndexes(plain);
  final times = words.times ?? const <Duration>[];
  final count = index.isEmpty ? 0 : index.last + 1;
  Duration said(int w) =>
      times.isEmpty ? words.at : times[w.clamp(0, times.length - 1)];
  // When the next word is said: how long this one has to be typed in.
  Duration next(int w) =>
      w + 1 < count && w + 1 < times.length ? said(w + 1) : said(w) + 400.ms;
  // Where each word starts in the text, and its length.
  final starts = <int, int>{}, lengths = <int, int>{};
  for (var i = 0; i < plain.length; i++) {
    if (plain[i].trim().isEmpty) continue;
    starts.putIfAbsent(index[i], () => i);
    lengths[index[i]] = (lengths[index[i]] ?? 0) + 1;
  }

  TextPainter glyph(String ch, Color color) => TextPainter(
    text: TextSpan(
      text: ch,
      style: words.style.copyWith(color: color),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  Offset at(int i) =>
      whole.getOffsetForCaret(TextPosition(offset: i), Rect.zero);
  Color faded(Color c, double a) => c.withValues(alpha: c.a * a * shown);

  // When each character of a typed word appears: spread over the word's
  // own time, quicker for short words, never past the next word.
  Duration typedAt(int i) {
    final w = index[i];
    final s = said(w);
    final n = lengths[w] ?? 1;
    final room = (next(w) - s).inMicroseconds / 1e6;
    final d = math.max(0.06, math.min(math.min(room * 0.9, n * 0.045), 0.42));
    return s - 20.ms + (d * (i - (starts[w] ?? i)) / n).s;
  }

  // The accent's marker band sweeping under each anchor as it is said
  // (types and masks); a swap draws its own highlight below.
  if (style != SpokenReveal.swap && words.marker && words.markerColor != null) {
    for (final (a, b0) in accents) {
      if (a >= plain.length) continue;
      var b = b0;
      var sweep = 1.0;
      if (style == SpokenReveal.type) {
        // Under what has been typed so far, growing with it.
        b = a;
        while (b < b0 && t >= typedAt(b)) {
          b++;
        }
        while (b > a && plain[b - 1].trim().isEmpty) {
          b--;
        }
        if (b == a) continue;
      } else {
        final start = said(index[a]);
        sweep = progress(t, start, start + 260.ms, curve: Ease.out);
        if (sweep <= 0) continue;
      }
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
          Paint()..color = faded(marker, 1),
        );
      }
    }
  }

  switch (style) {
    case SpokenReveal.light:
      return;

    case SpokenReveal.type:
      var typed = 0;
      Duration? lastAt;
      for (var i = 0; i < plain.length; i++) {
        final ch = plain[i];
        if (ch.trim().isEmpty) continue;
        final when = typedAt(i);
        if (t < when) continue;
        typed = i + 1;
        lastAt = lastAt == null || when > lastAt ? when : lastAt;
        final a = progress(t, when, when + 40.ms);
        final color = accented(i) ? accent : base;
        glyph(ch, faded(color, a)).paint(canvas, at(i));
      }
      // The caret: steady while typing, blinking while it waits, gone a
      // little after the last word.
      final end = plain.isEmpty ? words.at : typedAt(plain.length - 1);
      final leave = 1 - progress(t, end + 600.ms, end + 800.ms);
      if (leave <= 0) return;
      final typing = lastAt != null && t - lastAt < 160.ms;
      final blink = (secondsOf(t - words.at) * 2.2).floor().isEven;
      if (!typing && !blink) return;
      final size = words.style.fontSize ?? 40;
      final c = at(typed);
      final h = whole.preferredLineHeight;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            c.dx + size * 0.06,
            c.dy + h * 0.14,
            math.max(2, size * 0.075),
            h * 0.74,
          ),
          Radius.circular(size * 0.04),
        ),
        Paint()..color = faded(marker, leave),
      );

    case SpokenReveal.mask:
      for (var w = 0; w < count; w++) {
        final a = starts[w];
        if (a == null) continue;
        final b = a + (lengths[w] ?? 0);
        final s = said(w);
        final p = progress(t, s - 40.ms, s + 420.ms, curve: Ease.out);
        if (p <= 0) continue;
        for (final box in whole.getBoxesForSelection(
          TextSelection(baseOffset: a, extentOffset: b),
        )) {
          final r = box.toRect();
          canvas
            ..save()
            // The mask: the word's own line, so it appears from under it.
            ..clipRect(
              Rect.fromLTRB(
                r.left - r.height * 0.3,
                r.top - r.height * 0.4,
                r.right + r.height * 0.3,
                r.bottom + r.height * 0.02,
              ),
            );
          final dy = (1 - p) * r.height * 1.05;
          for (var i = a; i < b; i++) {
            final color = accented(i) ? accent : base;
            final o = at(i);
            glyph(
              plain[i],
              faded(color, math.min(1, p * 1.8)),
            ).paint(canvas, Offset(o.dx, o.dy + dy));
          }
          canvas.restore();
        }
      }

    case SpokenReveal.swap:
      // The highlight: a band of the marker colour that grows across the
      // anchor as it is said, then slips off its far end.
      if (words.markerColor != null) {
        for (final (a, b) in accents) {
          if (a >= plain.length) continue;
          final s = said(index[a]);
          final grow = progress(t, s - 40.ms, s + 180.ms, curve: Ease.out);
          final go = progress(t, s + 200.ms, s + 520.ms, curve: Ease.inOut);
          if (grow <= 0 || go >= 1) continue;
          for (final box in whole.getBoxesForSelection(
            TextSelection(baseOffset: a, extentOffset: b),
          )) {
            final r = box.toRect();
            final left = r.left - 4, right = r.right + 4;
            final w = right - left;
            canvas.drawRect(
              Rect.fromLTRB(
                left + w * go,
                r.top + r.height * 0.12,
                left + w * grow,
                r.bottom - r.height * 0.06,
              ),
              Paint()..color = faded(marker, 0.9),
            );
          }
        }
      }
      for (var i = 0; i < plain.length; i++) {
        final ch = plain[i];
        if (ch.trim().isEmpty) continue;
        var color = base;
        if (accented(i)) {
          // Ink while the highlight covers it; the accent once the
          // highlight's trailing edge has passed it, so the word is never
          // colour on colour.
          final s = said(index[i]);
          final range = accents.firstWhere((r) => i >= r.$1 && i < r.$2);
          final c = at(i);
          final x = c.dx + glyph(ch, base).width / 2;
          var passed = 0.0;
          for (final box in whole.getBoxesForSelection(
            TextSelection(baseOffset: range.$1, extentOffset: range.$2),
          )) {
            final r = box.toRect();
            if (c.dy < r.top - 1 || c.dy > r.bottom) continue;
            final go = progress(t, s + 200.ms, s + 520.ms, curve: Ease.inOut);
            final edge = r.left - 4 + (r.width + 8) * go;
            passed = ((edge - x) / 6 + 0.5).clamp(0.0, 1.0);
          }
          color = Color.lerp(base, accent, passed)!;
        }
        glyph(ch, faded(color, 1)).paint(canvas, at(i));
      }
  }
}

List<int> _wordIndexes(String text) {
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
