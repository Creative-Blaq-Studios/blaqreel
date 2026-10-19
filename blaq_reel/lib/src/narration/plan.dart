/// The plan of a narrated reel: every moment the engine draws, the studio
/// shows and the captions say, worked out once from the script and its
/// times. Pure Dart, so the studio (outside Flutter) and the engine agree to
/// the frame.
///
/// The shape is agreed in `docs/narration.md` (see
/// `docs/narration-plan.example.json`).
library;

import 'dart:math' as math;

import '../looks/catalogue.dart';
import '../looks/mix.dart';
import '../beats/plan_beats.dart';
import '../moves/diagram_spec.dart';
import '../clips/fit.dart';
import 'model.dart';

/// How far an action leads its word, in seconds: viewers notice a sound
/// 45 ms early or 125 ms late, so a tap lands just before the word.
const actionLead = 0.08;

/// How long after a tap the next screen arrives, when one anchor both taps
/// and goes: long enough to see the press land.
const goAfterTap = 0.34;

/// How long a screen change takes: the next screen pushes in over this.
const pushLength = 0.42;

/// How long a focus stays past the end of its line, when nothing comes
/// after it sooner.
const focusHold = 0.7;

/// How long a lift stays past the end of its line.
const liftHold = 1.0;

/// How long before the next screen starts to arrive a lifted part sets off
/// back down, so it is home as its screen leaves: nothing a line lifted is
/// carried over the next screen.
const liftLand = 0.5;

/// How long before the next screen starts to arrive a focus lets go, so the
/// camera is back as the screen leaves.
const focusLand = 0.45;

/// Gaps between spoken words shorter than this count as one stretch of
/// speech, for ducking the music.
const speechGap = 0.6;

/// The shortest an end card brought in by `go: "end"` is on screen: long
/// enough for its line (at 1.5 s) and address (at 2.2 s) to arrive.
const endCardMin = 3.2;

/// How early a line comes on screen before its first word is said.
const lineLead = 0.3;

/// How long a line stays after its last word starts, before the next may
/// take its place: long enough to see that word light.
const lineLinger = 0.25;

/// How long an end card added after the voice (no `go: "end"`) holds.
const endCardAfter = 3.0;

/// Characters in a caption row, and rows in a caption.
const captionRow = 42, captionRows = 2;

/// Typed words appear this long before the word is spoken.
const typedLead = 0.04;

/// The shortest a count takes, in seconds, however quickly its anchor is
/// said: long enough to see the figure run.
const countMin = 0.8;

/// How long a pill stays past the end of its line, when no `hold` is given.
const pillHold = 0.6;

/// How early a tip arrives before its anchor's word: with the fingertip,
/// which first shows 0.45 s before it presses.
const tipLead = 0.45;

/// How long a tip stays past the end of its line, when no `hold` is given
/// and no later tip in the line takes its place.
const tipHold = 0.5;

/// How long a hero clip is taken to run before its length is known: a
/// preset's default.
const heroLength = 4.0;

/// [value] written as money or a figure: [decimals] places after [point],
/// thousands joined by [group], between [prefix] and [suffix], a minus sign
/// before them all: `formatFigure(-1234.5, prefix: 'R')` is `-R1,234.50`.
/// No currency is assumed: a figure has only the prefix it is given.
String formatFigure(
  double value, {
  int decimals = 2,
  String group = ',',
  String point = '.',
  String prefix = '',
  String suffix = '',
}) {
  final fixed = value.abs().toStringAsFixed(decimals.clamp(0, 12));
  final dot = fixed.indexOf('.');
  final whole = dot < 0 ? fixed : fixed.substring(0, dot);
  final buf = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buf.write(group);
    buf.write(whole[i]);
  }
  final sign = value < 0 && double.parse(fixed) != 0 ? '-' : '';
  final frac = dot < 0 ? '' : '$point${fixed.substring(dot + 1)}';
  return '$sign$prefix$buf$frac$suffix';
}

/// How long a `go` by morph takes: the phone shrinks into a shape and
/// opens out again as the next screen.
const morphLength = 0.7;

/// How long the phone takes to fold into the end card's logo, for an
/// `"end": {"morph": true}`.
const endMorphLength = 0.75;

/// How far into that fold the end card's own clock starts (its logo, line
/// and address come that much later than without the morph).
const endMorphCard = 0.33;

/// When an end card's button (`end.cta`) rises in, and when it is pressed,
/// on the card's own clock.
const ctaRise = 2.0, ctaPress = 3.1;

/// The shortest an end card with a button is on screen: long enough for
/// the press to land and settle.
const endCardCta = 4.4;

/// How long an orbit holds past the end of its line.
const orbitHold = 0.8;

double _r(double x) => (x * 1000).roundToDouble() / 1000;

/// The times a reel can use for [script]: [timing] when it still fits the
/// words, else an estimate (paced for reading when the spec's `timing` is
/// `read`). `stale` is true when [timing] was given but no longer fits: the
/// words changed since it was voiced.
///
/// [cps] is the reading speed for a reel with no voice, when the plan has
/// fitted it to the reel's `length` ([fittedReadingCps]); else its pace's.
({Timing timing, bool stale}) usableTiming(
  NarrationScript script,
  Timing? timing, {
  double? cps,
}) {
  // A take that fits is used as it is; a reading estimate handed in gives
  // way to the fitted speed.
  final estimated = timing?.source == 'read' || timing?.source == 'estimate';
  if (timing != null &&
      timing.words.isNotEmpty &&
      timing.fits(script) &&
      !(cps != null && estimated)) {
    return (timing: timing, stale: false);
  }
  final fallback = script.timing == 'read'
      ? readingTiming(script, cps: cps)
      : estimateTiming(script);
  return (timing: fallback, stale: timing != null);
}

/// The reading speed (characters a second) that makes a reel with no voice
/// run its spec's `length` in seconds, intro and end card included; null
/// when it has no `length`, is voiced, or has a take that fits. Its pace
/// sets the speed otherwise. Worked out from the plan at its own pace and
/// corrected once, within 6 to 40 characters a second (a fifth to nearly
/// three times the default), so a length too short or too long for the
/// words gets as close as reading allows.
double? fittedReadingCps(
  Map<String, Object?> spec,
  NarrationScript script,
  Timing? timing, {
  String format = 'vertical',
}) {
  final target = spec['length'];
  if (target is! num || target <= 0 || script.timing != 'read') return null;
  // A real take that fits sets the times; a reading estimate does not.
  final taken =
      timing != null && timing.source != 'read' && timing.source != 'estimate';
  if (taken && timing.words.isNotEmpty && timing.fits(script)) return null;
  double wordTime(Timing t) => t.words.fold(0.0, (sum, w) => sum + (w.e - w.s));
  var cps = (script.pace / 10).clamp(6.0, 40.0);
  for (var pass = 0; pass < 2; pass++) {
    final plan = _plan(spec, timing, format: format, cps: cps);
    final length = (plan['length']! as num).toDouble();
    final words = wordTime(readingTiming(script, cps: cps));
    final want = words + (target.toDouble() - length);
    cps = (cps * words / math.max(words * 0.2, want)).clamp(6.0, 40.0);
  }
  return cps;
}

/// How long [spec]'s intro (`open`) runs before the voice starts, in
/// seconds: 0 with none. The same rule the packs use: `open.length` if
/// given, else 2.6 s for a logo alone, or 1.4 s a line plus 2 s for a logo,
/// between 1.2 and 12 s.
///
/// An intro that opens on a hero clip (`"open": {"hero": "orbit"}`) runs
/// for `open.length` (the clip's, once found), else [heroLength] seconds.
double introLength(Map<String, Object?> spec) {
  final o = spec['open'];
  if (o == null || o == false || o == 'none') return 0;
  if (o is Map && o['off'] == true) return 0;
  if (o is Map && o['hero'] != null) {
    final s = o['length'];
    return (s is num ? s.toDouble() : heroLength).clamp(0.5, 30);
  }
  final key = o is Map ? (o.containsKey('logo') ? o['logo'] : 'mark') : o;
  final logo = !(key == null || key == false || key == 'none');
  final lines = o is Map && o['lines'] is List
      ? (o['lines']! as List).where((l) => '$l'.trim().isNotEmpty).length
      : 0;
  if (!logo && lines == 0) return 0;
  final num s = o is Map && o['length'] is num
      ? o['length']! as num
      : lines == 0
      ? 2.6
      : lines * 1.4 + (logo ? _logoFor(o) : 0.2);
  return s.toDouble().clamp(1.2, 12);
}

/// How long the intro's logo holds after its lines (`open.logoFor`), 2 s
/// unless given.
double _logoFor(Object? o) => o is Map && o['logoFor'] is num
    ? (o['logoFor']! as num).toDouble().clamp(0.6, 8.0)
    : 2.0;

/// The intro's pieces and when each is on screen, by the rule its Glass
/// Layers opening draws them by: its scene runs the intro plus the 0.8 s it
/// overlaps the first screen; the logo holds its `logoFor` at the end; the
/// lines share the time before it, each arriving 0.12 s into its share and
/// leaving 0.33 s before the next. `[{kind: "line", i, text, s, e}, {kind:
/// "logo", s, e}]`; empty with no intro or a hero opening.
List<Map<String, Object?>> introParts(Map<String, Object?> spec) {
  final o = spec['open'];
  final intro = introLength(spec);
  if (intro <= 0 || o is! Map || o['hero'] != null) return const [];
  final key = o.containsKey('logo') ? o['logo'] : 'mark';
  final logo = !(key == null || key == false || key == 'none');
  final lines = [
    for (final l
        in o['lines'] is List ? o['lines']! as List : const <Object?>[])
      if ('$l'.trim().isNotEmpty) '$l',
  ];
  final n = lines.length, length = intro + 0.8;
  final hold = _logoFor(o).clamp(0.6, math.max(0.6, length - 0.4 * n));
  final logoAt = !logo || n == 0 ? 0.0 : length - hold;
  final each = n == 0 ? 0.0 : (logo ? logoAt : length) / n;
  return [
    for (var i = 0; i < n; i++)
      {
        'kind': 'line',
        'i': i,
        'text': lines[i],
        's': _r(each * i + 0.12),
        'e': _r(
          i < n - 1
              ? each * (i + 1) - 0.33
              : logo
              ? logoAt - 0.45
              : length - 0.5,
        ),
      },
    if (logo) {'kind': 'logo', 's': _r(logoAt), 'e': _r(intro)},
  ];
}

/// When each word of [text] appears, typed while [spoken] is said: a word
/// that matches a spoken one appears as it is said ([typedLead] early);
/// the rest (`R760` for "seven hundred and sixty rand") are spread between
/// their matched neighbours. Times are on [spoken]'s clock plus [offset].
List<({String w, double t})> typedWords(
  String text,
  List<WordTime> spoken, {
  double offset = 0,
}) {
  final tw = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (tw.isEmpty) return const [];
  if (spoken.isEmpty) return [for (final w in tw) (w: w, t: offset)];
  final a = [for (final w in tw) normWord(w)];
  final b = [for (final w in spoken) normWord(w.w)];
  final n = a.length, m = b.length;
  final dp = List.generate(n + 1, (_) => List.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      dp[i][j] = a[i].isNotEmpty && a[i] == b[j]
          ? dp[i + 1][j + 1] + 1
          : math.max(dp[i + 1][j], dp[i][j + 1]);
    }
  }
  final times = List<double?>.filled(n, null);
  var i = 0, j = 0;
  while (i < n && j < m) {
    if (a[i].isNotEmpty && a[i] == b[j]) {
      times[i] = spoken[j].s;
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      i++;
    } else {
      j++;
    }
  }
  var k = 0;
  while (k < n) {
    if (times[k] != null) {
      k++;
      continue;
    }
    var end = k;
    while (end < n && times[end] == null) {
      end++;
    }
    final run = end - k;
    final lead = k == 0, tail = end == n;
    final lo = lead ? spoken.first.s : times[k - 1]!;
    final hi = tail ? spoken.last.e : times[end]!;
    // A run at the start begins on the first spoken word; any other sits
    // evenly between its neighbours.
    for (var x = 0; x < run; x++) {
      final f = lead ? x / run : (x + 1) / (run + 1);
      times[k + x] = lo + (hi - lo) * f;
    }
    k = end;
  }
  return [
    for (var x = 0; x < n; x++)
      (w: tw[x], t: _r(math.max(0, times[x]! - typedLead) + offset)),
  ];
}

/// Greedy word wrap of [text] into rows of at most [width] characters (a
/// longer word gets a row of its own).
List<String> wrapRows(String text, [int width = captionRow]) {
  final rows = <String>[];
  var row = '';
  for (final w in text.split(RegExp(r'\s+'))) {
    if (w.isEmpty) continue;
    if (row.isEmpty) {
      row = w;
    } else if (row.length + 1 + w.length <= width) {
      row = '$row $w';
    } else {
      rows.add(row);
      row = w;
    }
  }
  if (row.isNotEmpty) rows.add(row);
  return rows;
}

Duration _dur(double s) => Duration(microseconds: (s * 1e6).round());

/// The captions of [script] spoken at [timing]: each line split into cues of
/// at most two rows of 42 characters, breaking at full stops, on screen
/// from its first word to its last (and never over the next cue). [offset]
/// moves them onto the video's clock (an intro before the voice). A cue's
/// text holds its rows joined by a line break.
List<CaptionCue> captionCues(
  NarrationScript script,
  Timing timing, {
  double offset = 0,
}) {
  final chunks = <List<WordTime>>[];
  String joined(List<WordTime> ws) => ws.map((w) => w.w).join(' ');
  for (var l = 0; l < script.lines.length; l++) {
    var chunk = <WordTime>[];
    for (final w in timing.line(l)) {
      if (chunk.isNotEmpty &&
          wrapRows(joined([...chunk, w])).length > captionRows) {
        chunks.add(chunk);
        chunk = [];
      }
      chunk.add(w);
      final last = w.w.isEmpty ? '' : w.w[w.w.length - 1];
      if ('.?!'.contains(last) &&
          last.isNotEmpty &&
          joined(chunk).length >= 20) {
        chunks.add(chunk);
        chunk = [];
      }
    }
    if (chunk.isNotEmpty) chunks.add(chunk);
  }
  return [
    for (var i = 0; i < chunks.length; i++)
      () {
        final c = chunks[i];
        final s = c.first.s;
        var e = c.last.e + 0.15;
        if (i + 1 < chunks.length) {
          e = math.min(e, chunks[i + 1].first.s - 0.02);
        }
        e = math.max(e, s + 0.1);
        return CaptionCue(
          _dur(_r(s + offset)),
          _dur(_r(e + offset)),
          wrapRows(joined(c)).join('\n'),
        );
      }(),
  ];
}

/// The move [pick] makes in [slot] (`focus`, `hand`, …) by default: the
/// look the slot comes from, as the catalogue lists it; Clean Studio's for
/// a look it does not list.
String _move(LookPick pick, String slot) {
  final moves = (lookInfo(pick.of(slot)) ?? lookInfo(defaultLook)!).moves
      .toJson();
  return moves[slot]!;
}

/// Whether taps are named by tooltips: the spec's `tips` when it says,
/// else whether the look [pick]'s hand comes from does.
bool _tipsOn(Map<String, Object?> spec, LookPick pick) {
  final t = spec['tips'];
  if (t is bool) return t;
  return (lookInfo(pick.of('hand')) ?? lookInfo(defaultLook)!).moves.tips;
}

/// [label] as a tooltip says it: capitalised, without a trailing comma.
String _tipText(String label) {
  final s = label.trim().replaceAll(RegExp(r'[,;:]+$'), '');
  return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

String _title(String id) => id.isEmpty
    ? id
    : id[0].toUpperCase() + id.substring(1).replaceAll('-', ' ');

/// The plan of [spec] (a narrated spec: it has `lines`) with [timing], for
/// [format] (`vertical`, `wide`, `square`, `portrait`), as the JSON the studio
/// reads: `length`, `intro`, `timing`, `lines`, `scenes`, `actions`, `looks`,
/// `captions`, `speech`, `sfx`, `chapters`. Times are seconds on the video's
/// clock: an intro (`open`) comes first, and the voice starts after it.
///
/// [timing] is used when it still fits the script; otherwise (or when null)
/// the estimate is, and `timing.stale` says whether a timing was given and
/// no longer fits. [labels] names the kit's screens for the scenes (`Say
/// it` for `say`); [name] is the reel's, written as `reel`.
///
/// Beyond the agreed keys, each line carries `show`, `{s, e}`, when its
/// words are on screen (the next line takes over at its `e`); a `focus` or
/// `lift` action carries `e`, when it
/// lets go; a `type` action carries `words`, `[{w, t}]`, when each typed word
/// appears; a screen a line names that no `go` brings in arrives by an
/// action with `"implicit": true`.
///
/// The moves: a `focus` carries its `style` (`ring` or `brackets`, the
/// spec's `focusStyle` when the action names none); a `count` carries `e`
/// (when it lands, at least [countMin] after it starts) and its `from`,
/// `to`, `prefix`, `suffix`, `decimals`, `group` and `point`; a `pill`
/// carries `e`, `text`, `at` or `part`, `tick`, `glow` and `place`, and
/// sounds a `pop`; a `tip` carries `text` (the anchor's words unless it
/// gives its own), `at` or `part` (its tap's, focus's or lift's unless it
/// names one), `place`, `hold` when given, `e`, and `implicit` when a look's
/// tips (or the spec's `tips`) added it, arriving [tipLead] before its tap.
/// `pointer` says what taps: `finger`, `cursor` (`"hand": "cursor"`) or `hand`
/// (a picture).
///
/// Each line carries `reveal`, how its words arrive (the line's, else the
/// spec's `reveal`, else the look in force's). A `go` and the scene it
/// brings carry `via`, how it arrives (the go's own, else the transition of
/// the look in force at its line), when that is not the push; an `orbit`
/// action carries its `items`, `lines`, `around` and `e`. With an end card, `end` says when it comes (`s`),
/// when its own clock starts (`card`: later by [endMorphCard] when it
/// arrives by morph), and its button: `cta`, `{text, url, at, press}`.
///
/// The beats: given the music's beats in the spec (`beatGrid`, see
/// `withBeatGrid`) and a spec that asks for them (`beats`, `music.endOnBeat`,
/// `music.offset: "auto"`), screen changes, look changes and the end card
/// move onto the nearest beat where that keeps every action before its word.
/// What moved carries a `beat` (`{was, n, bar}`), and the plan carries `beats`
/// (what was asked, the music, where in its file it starts, how much moved).
///
/// A `hero` action carries its `scene`, `box` (`"full"` or fractions of
/// the frame), `behind`, and `e` (its start plus the clip's length, or
/// [heroLength] before the clip is found), and once found its `frames`
/// and `fps`.
///
/// A `diagram` carries its `form`, its pieces and the moments they move
/// (see [diagramPlan]), and `e`, when it has gone (before the next diagram
/// and the end card); it sounds a `pop` as it comes, and a collapse a
/// `whoosh` as it merges.
/// A `clip` action (a recording of the real app, played in the phone)
/// carries its `flow` or `file`, `fit` (`screen` or `frame`), `from` and
/// `to` (seconds into the clip), `speed` (the rate it plays at: `"speed":
/// "fit"` fills the rest of its line, within 0.75–1.5×, with a `note` when
/// that is not enough), `e` (when it stops: its played length, or with
/// `hold` the next screen change, and never past it), and once recorded
/// its `frames` and `fps`. Before then it is timed as [clipLength] seconds.
Map<String, Object?> narrationPlan(
  Map<String, Object?> spec,
  Timing? timing, {
  String format = 'vertical',
  String? name,
  Map<String, String> labels = const {},
}) {
  final script =
      NarrationScript.fromSpec(spec) ??
      (throw const FormatException('Not a narrated spec: it has no lines'));
  // A reel with no voice and a `length` reads at the speed that fits it.
  final cps = fittedReadingCps(spec, script, timing, format: format);
  final plan = _plan(
    spec,
    timing,
    format: format,
    name: name,
    labels: labels,
    cps: cps,
  );
  if (cps != null) {
    plan['fit'] = {
      'length': spec['length'],
      'cps': _r(cps),
      'pace': (cps * 10).round(),
    };
  }
  return plan;
}

Map<String, Object?> _plan(
  Map<String, Object?> spec,
  Timing? timing, {
  String format = 'vertical',
  String? name,
  Map<String, String> labels = const {},
  double? cps,
}) {
  final script =
      NarrationScript.fromSpec(spec) ??
      (throw const FormatException('Not a narrated spec: it has no lines'));
  final used = usableTiming(script, timing, cps: cps);
  final t = used.timing;
  final o = introLength(spec);
  final lines = script.lines;
  final mix = LookMix.of(spec, format: format);

  // ── Lines ────────────────────────────────────────────────────────────
  final spans = [
    for (var l = 0; l < lines.length; l++)
      () {
        final s = t.lineSpan(l);
        return (s: s.s + o, e: s.e + o);
      }(),
  ];
  final linesOut = <Map<String, Object?>>[];
  for (var l = 0; l < lines.length; l++) {
    final line = lines[l];
    String? anchorOf(int i) {
      for (final a in line.anchors) {
        if (i >= a.first && i <= a.last) return a.label;
      }
      return null;
    }

    linesOut.add({
      'i': l,
      's': _r(spans[l].s),
      'e': _r(spans[l].e),
      'screen': line.screen,
      'say': line.say,
      'text': line.text,
      'hold': line.hold,
      'chapter': line.chapter,
      if (line.look != null) 'look': line.look,
      'reveal': revealOf(line, spec, look: _move(mix.lines[l], 'reveal')),
      'words': [
        for (final w in t.line(l))
          {
            'w': w.w,
            's': _r(w.s + o),
            'e': _r(w.e + o),
            'anchor': anchorOf(w.index),
          },
      ],
      'anchors': [
        for (final a in line.anchors)
          () {
            final s = t.anchorSpan(l, a);
            return {'label': a.label, 's': _r(s.s + o), 'e': _r(s.e + o)};
          }(),
      ],
    });
  }

  // ── Actions ──────────────────────────────────────────────────────────
  final actions = <Map<String, Object?>>[];
  for (var l = 0; l < lines.length; l++) {
    for (final a in lines[l].anchors) {
      final span = t.anchorSpan(l, a);
      final at = math.max(0.0, span.s + o - actionLead);
      final tapped = a.actions.any((x) => x.kind == ActionKind.tap);
      // Which of several of its kind on this word an action is.
      final seen = <ActionKind, int>{};
      final many = {
        for (final k in ActionKind.values)
          k: a.actions.where((x) => x.kind == k).length > 1,
      };
      for (final x in a.actions) {
        final n = seen[x.kind] = (seen[x.kind] ?? -1) + 1;
        // A go waits for its tap to land, and for its own `delay`: the
        // screen held longer before the next arrives.
        final when = x.kind == ActionKind.go
            ? (tapped ? at + goAfterTap : at) +
                  ((x.options['delay'] as num?)?.toDouble() ?? 0)
            : at;
        final base = <String, Object?>{
          't': _r(when),
          'kind': x.kind.name,
          'line': l,
          'anchor': a.label,
          if (many[x.kind]!) 'n': n,
        };
        switch (x.kind) {
          case ActionKind.tap:
          case ActionKind.focus:
          case ActionKind.lift:
            actions.add({
              ...base,
              if (x.box != null) 'box': x.box,
              if (x.part != null) 'part': {...x.part!}..remove('press'),
              if (x.press) 'press': true,
              if (x.kind == ActionKind.lift) ...x.options,
              if (x.kind == ActionKind.focus)
                'style':
                    x.options['style'] ??
                    spec['focusStyle'] ??
                    _move(mix.lines[l], 'focus'),
            });
          case ActionKind.count:
            final o = x.options;
            final to = (o['to'] as num?)?.toDouble() ?? 0;
            final hold = o['hold'];
            actions.add({
              ...base,
              'e': _r(when + math.max(countMin, span.e - span.s + actionLead)),
              if (x.box != null) 'box': x.box,
              if (x.part != null) 'part': x.part,
              'from': (o['from'] as num?)?.toDouble() ?? 0,
              'to': to,
              'prefix': '${o['prefix'] ?? ''}',
              'suffix': '${o['suffix'] ?? ''}',
              'decimals':
                  (o['decimals'] as num?)?.toInt() ?? (to % 1 == 0 ? 0 : 2),
              'group': '${o['group'] ?? ','}',
              'point': '${o['point'] ?? '.'}',
              if (o['bg'] != null) 'bg': '${o['bg']}',
              if (o['color'] != null) 'color': '${o['color']}',
              if (hold is num) 'hold': hold.toDouble(),
            });
          case ActionKind.pill:
            final o = x.options;
            actions.add({
              ...base,
              'text': x.text,
              if (x.box != null) 'at': x.box,
              if (x.part != null) 'part': x.part,
              'tick': o['tick'] == true,
              'glow': o['glow'] != false,
              'place': '${o['place'] ?? 'above'}',
              if (o['hold'] is num) 'hold': (o['hold']! as num).toDouble(),
            });
          case ActionKind.hero:
            final o = x.options;
            final len = (o['length'] as num?)?.toDouble() ?? heroLength;
            actions.add({
              ...base,
              'scene': '${o['scene'] ?? ''}',
              'box': o['box'] ?? 'full',
              'behind': o['behind'] == true,
              'e': _r(when + len),
              if (o['frames'] != null) 'frames': o['frames'],
              if (o['fps'] != null) 'fps': o['fps'],
            });
          case ActionKind.diagram:
            actions.add({
              ...base,
              ...diagramPlan(
                DiagramSpec.fromOptions(x.options),
                t: when,
                lineEnd: spans[l].e,
                words: [
                  for (final w in t.line(l))
                    if (w.index >= a.first) (w: w.w, s: w.s + o),
                ],
              ),
            });
          case ActionKind.clip:
            final c = x.options;
            final full = (c['length'] as num?)?.toDouble() ?? clipLength;
            final from = ((c['from'] as num?)?.toDouble() ?? 0)
                .clamp(0.0, full)
                .toDouble();
            final to = ((c['to'] as num?)?.toDouble() ?? full)
                .clamp(from, full)
                .toDouble();
            final fit = clipSpeed(
              c['speed'],
              length: to - from,
              span: spans[l].e - when,
            );
            actions.add({
              ...base,
              if (c['flow'] != null) 'flow': '${c['flow']}',
              if (c['file'] != null) 'file': '${c['file']}',
              'fit': c['fit'] == 'frame' ? 'frame' : 'screen',
              'from': _r(from),
              'to': _r(to),
              'speed': fit.speed,
              'e': _r(when + (to - from) / fit.speed),
              if (c['hold'] == true) 'hold': true,
              if (c['frames'] != null) 'frames': c['frames'],
              if (c['fps'] != null) 'fps': c['fps'],
              'note': ?fit.note,
            });
          case ActionKind.go:
            actions.add({
              ...base,
              'screen': x.screen,
              if (x.via != null) 'via': x.via,
            });
          case ActionKind.orbit:
            actions.add({
              ...base,
              'items': [
                for (final i in x.items) {'text': i.text, 'icon': i.icon},
              ],
              'lines': x.lines,
              'around': x.box ?? x.part ?? 'phone',
              if (x.hold != null) 'hold': x.hold,
            });
          case ActionKind.type:
            final spoken = [
              for (final w in t.line(l))
                if (w.index >= a.first && w.index <= a.last) w,
            ];
            actions.add({
              ...base,
              'text': x.text,
              if (x.box != null) 'into': x.box,
              if (x.part != null) 'into': x.part,
              'words': [
                for (final w in typedWords(x.text ?? '', spoken, offset: o))
                  {'w': w.w, 't': w.t},
              ],
            });
          case ActionKind.hear:
            final spoken = [
              for (final w in t.line(l))
                if (w.index >= a.first && w.index <= a.last) w,
            ];
            actions.add({
              ...base,
              'text': x.text,
              'cue': x.options['cue'] ?? 'speech',
              'words': [
                for (final w in typedWords(x.text ?? '', spoken, offset: o))
                  {'w': w.w, 't': _r(w.t + typedLead + heardLag)},
              ],
            });
          case ActionKind.scroll:
            actions.add({...base, 'to': x.to});
          case ActionKind.camera:
          case ActionKind.lens:
          case ActionKind.move:
            actions.add({
              ...base,
              if (x.box != null) 'box': x.box,
              if (x.part != null) 'part': x.part,
              ...x.options,
            });
          case ActionKind.tip:
            break;
        }
      }
      // A tip names a control in the anchor's own words, over its tap (or
      // its focus, lift or typing) unless it says where. A look whose taps
      // are named (or a spec's `tips`) adds one to every tap that has none;
      // `"tip": false` keeps it off.
      final own = a.actions.where((x) => x.kind == ActionKind.tip).firstOrNull;
      final wanted = own != null
          ? own.options['off'] != true
          : tapped && _tipsOn(spec, mix.lines[l]);
      if (wanted) {
        NarrationAction? from =
            own != null && (own.box != null || own.part != null) ? own : null;
        for (final kind in const [
          ActionKind.tap,
          ActionKind.focus,
          ActionKind.lift,
          ActionKind.type,
          ActionKind.count,
          ActionKind.pill,
        ]) {
          if (from != null) break;
          for (final x in a.actions) {
            if (x.kind == kind && (x.box != null || x.part != null)) {
              from = x;
              break;
            }
          }
        }
        final text = own?.text ?? _tipText(a.label);
        final hold = own?.options['hold'];
        if (text.isNotEmpty) {
          actions.add({
            't': _r(
              math.min(
                at,
                math.max(math.max(o, spans[l].s - lineLead), at - tipLead),
              ),
            ),
            'kind': 'tip',
            'line': l,
            'anchor': a.label,
            'text': text,
            if (from?.box != null) 'at': from!.box,
            if (from?.part != null) 'part': {...from!.part!}..remove('press'),
            'place': '${own?.options['place'] ?? 'auto'}',
            if (hold is num) 'hold': hold.toDouble(),
            if (own == null) 'implicit': true,
            // The tap, press or word it is for: the screen it belongs on.
            'for': _r(at),
          });
        }
      }
    }
  }

  // ── Screens: explicit gos, and lines that name a screen nothing brings ──
  double tOf(Map<String, Object?> m) => (m['t']! as num).toDouble();
  final gos = [
    for (final a in actions)
      if (a['kind'] == 'go') a,
  ]..sort((x, y) => tOf(x).compareTo(tOf(y)));
  var cur = lines.first.screen;
  var g = 0;
  for (var l = 1; l < lines.length; l++) {
    final start = math.max(0.0, spans[l].s - actionLead);
    while (g < gos.length && tOf(gos[g]) <= start) {
      cur = '${gos[g++]['screen']}';
    }
    final want = lines[l].screen;
    if (want.isEmpty || want == cur) continue;
    // A go to it soon after the line starts, or in the line itself, brings
    // it; otherwise the line cuts to it as it starts.
    final soon = gos.any(
      (x) =>
          x['screen'] == want &&
          tOf(x) > start - 0.01 &&
          (tOf(x) <= start + 0.6 || x['line'] == l),
    );
    if (soon) continue;
    actions.add({
      't': _r(start),
      'kind': 'go',
      'line': l,
      'anchor': null,
      'screen': want,
      'implicit': true,
      'via': ?lines[l].via,
    });
    cur = want;
  }
  // In time order; a sort that keeps the written order where times tie.
  final order = {for (final (i, a) in actions.indexed) a: i};
  actions.sort((x, y) {
    final c = tOf(x).compareTo(tOf(y));
    return c != 0 ? c : order[x]!.compareTo(order[y]!);
  });

  // ── Scenes ───────────────────────────────────────────────────────────
  final voiceEnd = o + t.length;
  final lastWord = t.words.isEmpty ? o : o + t.words.last.e;
  final endRaw = spec['end'];
  final hasEndCard = endRaw is Map && endRaw['off'] != true;
  // The music's beats, when the spec asks to sync to them and was handed
  // them (`beatGrid`): screen changes move onto the nearest beat, and the
  // music is placed. See `docs/narration.md` → Beats.
  final beats = PlanBeats.of(spec);
  if (beats != null) {
    beats.arrange(
      actions,
      linesOut,
      wordsEnd: lastWord,
      hold: lines.last.hold,
      endCard: hasEndCard,
    );
    actions.sort((x, y) {
      final c = tOf(x).compareTo(tOf(y));
      return c != 0 ? c : order[x]!.compareTo(order[y]!);
    });
  }
  // A look that morphs between screens folds into its end card too, unless
  // the card says `"morph": false`.
  final endMorph =
      hasEndCard &&
      (endRaw['morph'] is bool
          ? endRaw['morph'] == true
          : _move(
                  mix.lines.isEmpty ? mix.reel : mix.lines.last,
                  'transition',
                ) ==
                'morph');
  final cta = hasEndCard ? ctaOf(endRaw.cast<String, Object?>()) : null;
  // The end card's own clock starts this long after it is cut to, and it
  // holds at least this long from there.
  final cardDelay = endMorph ? endMorphCard : 0.0;
  final cuts = <({double s, String screen, String? via})>[
    (s: o, screen: lines.first.screen, via: null),
  ];
  final sfx = <Map<String, Object?>>[];
  void endSounds(double at) {
    final beat = beats?.cutMove(_r(at));
    if (endMorph) {
      sfx
        ..add({'t': _r(at), 'sound': 'whoosh', 'beat': ?beat})
        ..add({'t': _r(at + endMorphLength), 'sound': 'chime'});
    } else {
      sfx.add({'t': _r(at), 'sound': 'chime', 'beat': ?beat});
    }
    if (cta != null) {
      sfx.add({'t': _r(at + cardDelay + ctaPress), 'sound': 'tap'});
    }
  }

  for (final a in actions) {
    if (a['kind'] == 'tap') sfx.add({'t': a['t'], 'sound': 'tap'});
    if (a['kind'] == 'pill') sfx.add({'t': a['t'], 'sound': 'pop'});
    if (a['kind'] == 'diagram') {
      sfx.add({'t': a['t'], 'sound': 'pop'});
      if (a['merge'] != null) sfx.add({'t': a['merge'], 'sound': 'whoosh'});
    }
    if (a['kind'] != 'go') continue;
    final to = '${a['screen']}';
    if (cuts.last.screen == 'end' || to == cuts.last.screen) continue;
    final at = math.max(tOf(a), cuts.last.s + 0.01);
    String? via;
    if (to == 'end') {
      via = endMorph ? 'morph' : null;
    } else {
      final move = viaOf(
        a['via'],
        look: _move(mix.lines[a['line']! as int], 'transition'),
      );
      via = move == 'push' ? null : move;
      if (via == null) {
        a.remove('via');
      } else {
        a['via'] = via;
      }
    }
    cuts.add((s: at, screen: to, via: via));
    if (to == 'end') {
      endSounds(at);
    } else {
      sfx.add({
        't': _r(at),
        'sound': 'whoosh',
        'beat': ?beats?.cutMove(_r(at)),
      });
    }
  }
  double length;
  if (cuts.last.screen == 'end') {
    // The card's own `hold` when it gives one, never shorter than it needs.
    final own = endRaw is Map && endRaw['hold'] is num
        ? (endRaw['hold']! as num).toDouble()
        : 0.0;
    final hold = math.max(
      math.max(endCardMin, cta == null ? 0.0 : endCardCta),
      own,
    );
    length = math.max(voiceEnd, cuts.last.s + cardDelay + hold);
  } else if (hasEndCard) {
    final held = lastWord + lines.last.hold;
    final at = beats?.end(held + 0.4, after: held + 0.2) ?? held + 0.4;
    cuts.add((s: at, screen: 'end', via: endMorph ? 'morph' : null));
    endSounds(at);
    final hold = math.max(
      math.max(endCardAfter, cta == null ? 0.0 : endCardCta),
      endRaw['hold'] is num ? (endRaw['hold']! as num).toDouble() : 0.0,
    );
    length = at + cardDelay + hold;
  } else {
    length = voiceEnd;
  }
  final scenes = <Map<String, Object?>>[
    for (var i = 0; i < cuts.length; i++)
      {
        'i': i,
        's': _r(cuts[i].s),
        'e': _r(i + 1 < cuts.length ? cuts[i + 1].s : length),
        'screen': cuts[i].screen,
        'label':
            labels[cuts[i].screen] ??
            (cuts[i].screen == 'end' ? 'End card' : _title(cuts[i].screen)),
        if (cuts[i].via != null) 'via': cuts[i].via,
        'beat': ?beats?.cutMove(_r(cuts[i].s)),
      },
  ];
  sfx.sort((x, y) => tOf(x).compareTo(tOf(y)));

  // ── Focus and lift windows ───────────────────────────────────────────
  double nextCut(double at) {
    for (final c in cuts) {
      if (c.s > at + 0.01) return c.s;
    }
    return length;
  }

  for (final a in actions) {
    if (a['kind'] != 'pill') continue;
    final at = tOf(a);
    final hold = a['hold'] as double?;
    final e = hold != null ? at + hold : spans[a['line']! as int].e + pillHold;
    a['e'] = _r(math.max(at + 0.8, math.min(e, nextCut(at))));
  }

  // A diagram goes before the next one comes, and before the end card.
  final cardAt = cuts.last.screen == 'end' ? cuts.last.s : length;
  final drawn = [
    for (final a in actions)
      if (a['kind'] == 'diagram') a,
  ];
  for (var i = 0; i < drawn.length; i++) {
    final at = tOf(drawn[i]);
    var e = (drawn[i]['e']! as num).toDouble();
    if (i + 1 < drawn.length) e = math.min(e, tOf(drawn[i + 1]) - diagramLeave);
    drawn[i]['e'] = _r(math.max(at + 0.8, math.min(e, cardAt - diagramLeave)));
  }

  // A tip arrives with its tap's finger, but never before the screen its
  // anchor is on, and stays until the next tip in its line arrives, else
  // until the line ends.
  var tipped = false;
  for (final a in actions) {
    if (a['kind'] != 'tip') continue;
    tipped = true;
    final forT = (a['for']! as num).toDouble();
    var screenAt = o;
    for (final c in cuts) {
      if (c.s <= forT + 0.01) screenAt = c.s;
    }
    a['t'] = _r(math.min(forT, math.max(tOf(a), screenAt + 0.05)));
    a.remove('for');
  }
  if (tipped) {
    final was = {for (final (i, a) in actions.indexed) a: i};
    actions.sort((x, y) {
      final c = tOf(x).compareTo(tOf(y));
      return c != 0 ? c : was[x]!.compareTo(was[y]!);
    });
    for (final a in actions) {
      if (a['kind'] != 'tip') continue;
      final at = tOf(a), l = a['line']! as int;
      final hold = a['hold'] as double?;
      Map<String, Object?>? next;
      for (final b in actions) {
        if (b['kind'] == 'tip' && b['line'] == l && tOf(b) > at + 0.01) {
          next = b;
          break;
        }
      }
      final e = hold != null
          ? at + hold
          : next != null
          ? tOf(next)
          : spans[l].e + tipHold;
      a['e'] = _r(math.max(at + 0.6, math.min(e, nextCut(at))));
    }
  }

  // A clip plays in its screen: it stops as the screen changes, and with
  // `hold` keeps its last frame until then.
  for (final a in actions) {
    if (a['kind'] != 'clip') continue;
    final at = tOf(a), cut = nextCut(at);
    final e = a['hold'] == true ? cut : math.min(tOf({'t': a['e']}), cut);
    a['e'] = _r(math.max(at + 0.1, e));
  }

  for (var i = 0; i < actions.length; i++) {
    final a = actions[i];
    final kind = a['kind'];
    if (kind != 'focus' && kind != 'lift' && kind != 'orbit') continue;
    final l = a['line']! as int;
    // A lift may wait after its word (its own `delay`).
    final wait = kind == 'lift' && a['delay'] is num
        ? (a['delay']! as num).toDouble().clamp(0.0, 10.0)
        : 0.0;
    if (wait > 0) a['t'] = _r(tOf(a) + wait);
    final at = tOf(a);
    double e;
    if (kind == 'orbit') {
      final hold = a['hold'];
      e = hold is num ? at + hold : spans[l].e + orbitHold;
      a['e'] = _r(math.max(at + 1.0, math.min(e, nextCut(at))));
      continue;
    }
    if (kind == 'focus') {
      Map<String, Object?>? next;
      for (var k = i + 1; k < actions.length; k++) {
        if (actions[k]['kind'] == 'focus') {
          next = actions[k];
          break;
        }
      }
      e = next != null && next['line'] == l
          ? tOf(next)
          : spans[l].e + focusHold;
    } else {
      // Up for its own `hold` when it has one, else to its line's end.
      final hold = a['hold'];
      e = hold is num ? at + hold.toDouble() : spans[l].e + liftHold;
    }
    // Back by the time the next screen starts to arrive.
    final land = kind == 'lift' ? liftLand : focusLand;
    a['e'] = _r(math.max(at + 0.2, math.min(e, nextCut(at) - land)));
  }

  // Motion: from its word (and its `delay`) over `for`, held for its `hold`
  // or to its line's end, then back over `back`, home by the time the next
  // screen starts to arrive. One that `stay`s holds: a part until its screen
  // goes (it leaves with it), the camera and the lens across screens.
  for (final a in actions) {
    if (!isMotionKind(a['kind'])) continue;
    double seconds(String key, double or, double lo, double hi) =>
        a[key] is num ? (a[key]! as num).toDouble().clamp(lo, hi) : or;
    final wait = seconds('delay', 0, 0, 10);
    if (wait > 0) a['t'] = _r(tOf(a) + wait);
    final at = tOf(a);
    final travel = seconds('for', motionFor, 0.05, 30);
    final hold = a['hold'];
    final l = a['line']! as int;
    final stays = a['stay'] == true;
    final cut = nextCut(at);
    // Home by the time the next screen starts to arrive: with little room
    // it comes back quicker, never late.
    var back = seconds('back', travel, 0.05, 30);
    if (!stays) back = math.max(0.2, math.min(back, cut - at - travel - 0.2));
    final until = stays ? (a['kind'] == 'move' ? cut : length) : cut - back;
    final e = stays
        ? until
        : hold is num
        ? at + travel + hold.toDouble().clamp(0, 600)
        : math.max(at + travel, spans[l].e + liftHold);
    a['for'] = _r(travel);
    a['back'] = _r(back);
    a['e'] = _r(math.max(at + 0.05, math.min(e, until)));
  }

  // ── When each line is on screen ──────────────────────────────────────
  // From 0.3 s before its first word until the next line's turn, but never
  // before its own last word has lit.
  final endsAt = cuts.last.screen == 'end' ? cuts.last.s : length;
  for (var l = 0; l < lines.length; l++) {
    final ws = linesOut[l]['words']! as List;
    if (ws.isEmpty) continue;
    final s = l == 0
        ? math.max(o, spans[0].s - lineLead)
        : (linesOut[l - 1]['show'] as Map?)?['e'] as double? ??
              math.max(o, spans[l].s - lineLead);
    double turn() {
      final lastSaid = ((ws.last as Map)['s']! as num).toDouble();
      final next = l + 1 < lines.length ? spans[l + 1].s - lineLead : endsAt;
      return math.min(endsAt, math.max(next, lastSaid + lineLinger));
    }

    linesOut[l]['show'] = {'s': _r(s), 'e': _r(math.max(s, turn()))};
  }

  // ── Looks ────────────────────────────────────────────────────────────
  // A band for each run of lines in one look (and the same borrows), from
  // when its first line comes on screen; the intro's and the end card's
  // apart. See `LookMix` for which look is in force.
  final endStart = cuts.last.screen == 'end' ? cuts.last.s : length;
  final bands = <({double s, double e, LookPick pick, String? part})>[];
  var from = 0.0;
  if (o > 0) {
    bands.add((s: 0, e: o, pick: mix.intro, part: 'Intro'));
    from = o;
  }
  var pick = mix.lines.isEmpty ? mix.reel : mix.lines.first;
  for (var l = 1; l < lines.length; l++) {
    final show = linesOut[l]['show'] as Map?;
    final s = show == null ? spans[l].s : (show['s']! as num).toDouble();
    final next = mix.lines[l];
    if (next == pick || s >= endStart) continue;
    // On the music's beat when the spec asks, within its tolerance.
    final at = beats?.look(s, after: from + 0.05) ?? s;
    if (at > from + 0.01) bands.add((s: from, e: at, pick: pick, part: null));
    pick = next;
    from = math.max(from, at);
  }
  bands.add((s: from, e: endStart, pick: pick, part: null));
  if (endStart < length) {
    bands.add((s: endStart, e: length, pick: mix.end, part: 'End card'));
  }
  final body = [
    for (final b in bands)
      if (b.part == null) b,
  ];
  String partOf(int k) {
    if (body.length > 1 && k == 0) return 'Hook';
    if (body.length > 2 && k == body.length - 1) return 'Payoff';
    return 'Steps';
  }

  final looks = [
    for (final b in bands)
      if (b.e > b.s)
        {
          's': _r(b.s),
          'e': _r(b.e),
          'look': b.pick.look,
          'part': b.part ?? partOf(body.indexOf(b)),
          if (b.pick.borrow.isNotEmpty) 'borrow': b.pick.borrow,
          'beat': ?beats?.lookMove(_r(b.s)),
        },
  ];

  // ── Captions, speech, chapters ───────────────────────────────────────
  final captions = [
    for (final c in captionCues(script, t, offset: o))
      {
        's': c.start.inMicroseconds / 1e6,
        'e': c.end.inMicroseconds / 1e6,
        'text': c.text.replaceAll('\n', ' '),
      },
  ];
  final speech = <({double s, double e})>[];
  for (final w in t.words) {
    final s = w.s + o, e = w.e + o;
    if (speech.isNotEmpty && s - speech.last.e < speechGap) {
      speech.last = (s: speech.last.s, e: math.max(speech.last.e, e));
    } else {
      speech.add((s: s, e: e));
    }
  }
  var n = 0;
  final chapters = [
    for (var l = 0; l < lines.length; l++)
      if (lines[l].chapter != null)
        {
          't': _r(math.max(0, spans[l].s - 0.25)),
          'n': ++n,
          'name': lines[l].chapter,
        },
  ];

  final hand = spec['hand'];
  return {
    'reel': ?name,
    'format': format,
    'pointer': hand == 'cursor'
        ? 'cursor'
        : hand is Map
        ? 'hand'
        : _move(mix.reel, 'hand'),
    'length': _r(length),
    'intro': _r(o),
    'introParts': introParts(spec),
    'timing': {
      'source': t.source,
      'audio': t.audio,
      'matched': t.matched,
      'total': t.words.length,
      'stale': used.stale,
    },
    'lines': linesOut,
    'scenes': scenes,
    'actions': actions,
    'looks': looks,
    'captions': captions,
    'speech': [
      for (final s in speech) {'s': _r(s.s), 'e': _r(s.e)},
    ],
    'sfx': sfx,
    'chapters': chapters,
    if (hasEndCard)
      'end': {
        's': _r(endStart),
        'card': _r(endStart + cardDelay),
        'morph': endMorph,
        if (cta != null)
          'cta': {
            'text': cta.text,
            if (cta.url != null) 'url': cta.url,
            'at': _r(endStart + cardDelay + ctaRise),
            'press': _r(endStart + cardDelay + ctaPress),
          },
      },
    'beats': ?beats?.report(),
  };
}

/// How [line]'s words arrive: its own `reveal`, else [spec]'s, else
/// [look]'s (the look in force, borrows included); a value not in
/// [lineReveals] is passed over.
String revealOf(
  NarratedLine line,
  Map<String, Object?> spec, {
  String look = 'spoken',
}) {
  for (final r in [line.reveal, spec['reveal']]) {
    if (lineReveals.contains(r)) return r! as String;
  }
  return lineReveals.contains(look) ? look : 'spoken';
}

/// How a screen arrives by a `go`: the go's own [via] when it is one of
/// [screenTransitions], else [look]'s transition (the look in force at the
/// go's line, borrows included).
String viaOf(Object? via, {String look = 'push'}) {
  if (screenTransitions.contains(via)) return via! as String;
  return screenTransitions.contains(look) ? look : 'push';
}

/// The button an end card asks for: `"cta": "Get the app"`, or
/// `"cta": {"text": "Get the app", "url": "example.com"}`; null for none.
({String text, String? url})? ctaOf(Map<String, Object?> end) {
  final c = end['cta'];
  if (c is String && c.trim().isNotEmpty) return (text: c.trim(), url: null);
  if (c is Map && '${c['text'] ?? ''}'.trim().isNotEmpty) {
    final url = c['url'];
    return (
      text: '${c['text']}'.trim(),
      url: url is String && url.trim().isNotEmpty ? url.trim() : null,
    );
  }
  return null;
}
