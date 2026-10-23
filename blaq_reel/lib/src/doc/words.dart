// How words over the frame move as a line, beyond the layer's own keys:
// how they arrive (a word at a time, a letter at a time, typed, risen from
// a mask, lit as spoken, dropped, turned in 3D), which of them carry the
// accent (written in {braces}), a word that swaps in place
// ({Collect|Organize|Prioritize}), and what marks the accent words (a box
// behind them, a drawn underline, a glow, a sheen).
//
// Pure Dart: the scene script, the editor and the renderer read the same
// timing from here. The renderer lays the whole line out once, as the font
// sets it, and moves each unit from that layout (lib/src/words/).
import 'dart:math' as math;

/// How a logo arrives (`appear` on a `logo`).
enum LogoAppear {
  /// It is simply there.
  none('none', 'it is simply there'),

  /// A soft bloom of light opens behind it as it settles in.
  bloom('bloom', 'a soft bloom of light opens behind it as it settles in'),

  /// Copies of it spread outward behind it, like ripples of the shape.
  echo('echo', 'copies of it spread outward behind it, like ripples'),

  /// Its quarters fly in from the frame's edges, far too big, and close.
  pieces('pieces', 'its quarters fly in from the edges, too big, and close');

  const LogoAppear(this.key, this.about);

  /// How a scene file writes it.
  final String key;

  /// What it does.
  final String about;

  /// The appearance called [key]; [none] for anything else.
  static LogoAppear parse(String? key) =>
      values.firstWhere((a) => a.key == key, orElse: () => none);

  /// How long it takes, in seconds.
  double get length => switch (this) {
    none => 0,
    bloom => 1.2,
    echo => 1.4,
    pieces => 1.0,
  };
}

/// How a line's words arrive.
enum WordReveal {
  /// All at once (its presets and keys still move it as a whole).
  none('none', 'At once', 'all at once'),

  /// A word at a time, each rising a little out of a blur.
  word('word', 'Word by word', 'a word at a time, each rising out of a blur'),

  /// A letter at a time, each rising out of a blur.
  letter('letter', 'Letter by letter', 'a letter at a time, out of a blur'),

  /// Typed behind a caret, at a person's typing pace.
  type('type', 'Typed', 'typed behind a caret, at a typing pace'),

  /// Each word rising from behind its line, as from under a mask.
  mask('mask', 'Mask', 'each word rising from behind its line'),

  /// All the words faint, each lighting as it is reached.
  spoken('spoken', 'Spoken', 'all faint, each word lighting in turn'),

  /// Each letter falling into place with a small landing.
  drop('drop', 'Drop', 'each letter falling into place'),

  /// Each word turning up into place in 3D, on its own baseline.
  turn('turn', 'Turn', 'each word turning up into place in 3D'),

  /// Each line an item on a drum turning past: the middle line sharp and a
  /// little larger, the others curving away, softer and fainter. Each line
  /// holds, then the drum glides on to the next.
  roll('roll', 'Roll', 'lines turning past on a drum, the middle one sharp');

  const WordReveal(this.key, this.label, this.about);

  /// How a scene file writes it.
  final String key;

  /// How the editor shows it.
  final String label;

  /// What it does, in a few words (the script's hover help).
  final String about;

  /// The reveal a scene file calls [key]; [none] for anything else.
  static WordReveal parse(String? key) =>
      values.firstWhere((r) => r.key == key, orElse: () => none);

  /// Whether it moves letters (else words).
  bool get byLetter => this == letter || this == type || this == drop;

  /// The time between one unit and the next, when the line sets none.
  double get each => switch (this) {
    none => 0,
    word || mask || turn => 0.12,
    letter => 0.035,
    type => 0.075,
    spoken => 0.32,
    drop => 0.06,
    roll => 1.5,
  };

  /// How long one unit takes to arrive.
  double get unitLength => switch (this) {
    none => 0,
    word => 0.55,
    letter => 0.45,
    type => 0,
    mask => 0.6,
    spoken => 0.18,
    drop => 0.5,
    turn => 0.65,
    roll => 0,
  };
}

/// What marks the accent words, beyond their colour.
enum WordEmphasis {
  /// Their colour only.
  none('none', 'Colour', 'the accent colour only'),

  /// A filled box wipes in behind them; they turn the page's colour on it.
  box('box', 'Box', 'a filled box wipes in behind them'),

  /// A loose pen stroke draws itself under them.
  underline('underline', 'Underline', 'a pen stroke draws itself under them'),

  /// A soft glow swells round them once and settles.
  glow('glow', 'Glow', 'a soft glow swells round them'),

  /// A band of light passes across them once.
  sheen('sheen', 'Sheen', 'a band of light passes across them');

  const WordEmphasis(this.key, this.label, this.about);

  /// How a scene file writes it.
  final String key;

  /// How the editor shows it.
  final String label;

  /// What it does, in a few words.
  final String about;

  /// The emphasis a scene file calls [key]; [none] for anything else.
  static WordEmphasis parse(String? key) =>
      values.firstWhere((e) => e.key == key, orElse: () => none);

  /// How long it takes to play.
  double get length => switch (this) {
    none => 0,
    box => 0.45,
    underline => 0.55,
    glow => 1.2,
    sheen => 0.9,
  };
}

/// A piece of a line as written: plain words, accent words (in braces), or
/// a slot of words that swap in place (`{A|B|C}`, which are accent words).
class WordPiece {
  /// A piece.
  const WordPiece(this.choices, {this.accent = false, this.part});

  /// A part of the app held in the line (`[part-0]`): a gap the words make
  /// room for, where the part is drawn.
  const WordPiece.holding(String this.part)
    : choices = const [partMark],
      accent = false;

  /// What a held part's gap is in the set text: the object replacement
  /// character, as a placeholder is in a paragraph.
  static const partMark = '\uFFFC';

  /// The words; more than one for a swap slot.
  final List<String> choices;

  /// Whether it carries the accent.
  final bool accent;

  /// The id of the part it holds, or null for words.
  final String? part;

  /// Whether its words swap in place.
  bool get swaps => choices.length > 1;
}

/// [raw] read into its pieces: `See {who paid} what` is plain, accent,
/// plain; `{Collect|Organize} feedback` starts with a swap slot; `Any
/// language [part-0] instantly` holds a part between words. A brace left
/// open runs to the end; `\{` is a brace and `\[` a bracket.
List<WordPiece> wordPieces(String raw) {
  final out = <WordPiece>[];
  final b = StringBuffer();
  var inside = false;
  for (var i = 0; i < raw.length; i++) {
    final c = raw[i];
    if (c == r'\' && i + 1 < raw.length && '{}[]'.contains(raw[i + 1])) {
      b.write(raw[++i]);
    } else if (c == '{' && !inside) {
      if (b.isNotEmpty) out.add(WordPiece([b.toString()]));
      b.clear();
      inside = true;
    } else if (c == '}' && inside) {
      out.add(WordPiece(b.toString().split('|'), accent: true));
      b.clear();
      inside = false;
    } else if (c == '[' && !inside && raw.indexOf(']', i) > i + 1) {
      final end = raw.indexOf(']', i);
      if (b.isNotEmpty) out.add(WordPiece([b.toString()]));
      b.clear();
      out.add(WordPiece.holding(raw.substring(i + 1, end).trim()));
      i = end;
    } else {
      b.write(c);
    }
  }
  if (b.isNotEmpty) {
    out.add(
      inside
          ? WordPiece(b.toString().split('|'), accent: true)
          : WordPiece([b.toString()]),
    );
  }
  return out;
}

/// The ids of the parts [raw] holds in its line, in order.
List<String> heldParts(String raw) => [
  for (final p in wordPieces(raw))
    if (p.part != null) p.part!,
];

/// The words [raw] shows with every swap slot on its [n]th choice (wrapped
/// round), braces gone and held parts left out: what is measured and read
/// aloud.
String plainWords(String raw, [int n = 0]) => [
  for (final p in wordPieces(raw))
    if (p.part == null) p.choices[n % p.choices.length],
].join();

/// How a line moves: its reveal, its accent and emphasis, and its swaps.
/// Times are seconds on the layer's clock.
class WordsLook {
  /// A look.
  const WordsLook({
    this.reveal = WordReveal.none,
    this.revealAt,
    this.each,
    this.accent = const [],
    this.emphasis = WordEmphasis.none,
    this.emphasisAt,
    this.swapEach = 1.2,
    this.swapAt,
  });

  /// How the words arrive.
  final WordReveal reveal;

  /// When they start to; null is when the words come on.
  final double? revealAt;

  /// The time between units; null is the reveal's own.
  final double? each;

  /// The accent: one colour, or two or more for a gradient across the
  /// accent words. Empty is the kit's accent.
  final List<int> accent;

  /// What marks the accent words.
  final WordEmphasis emphasis;

  /// When it plays; null is once the accent words have arrived.
  final double? emphasisAt;

  /// How long each word of a swap slot stays.
  final double swapEach;

  /// When the first swap happens; null is one [swapEach] after the words
  /// have arrived.
  final double? swapAt;

  /// Whether it does nothing beyond plain words.
  bool get isPlain =>
      reveal == WordReveal.none &&
      accent.isEmpty &&
      emphasis == WordEmphasis.none &&
      revealAt == null &&
      each == null &&
      emphasisAt == null &&
      swapAt == null &&
      swapEach == 1.2;

  /// The step between units, in seconds.
  double get step => each ?? reveal.each;

  /// A copy with the given values changed.
  WordsLook copyWith({
    WordReveal? reveal,
    double? Function()? revealAt,
    double? Function()? each,
    List<int>? accent,
    WordEmphasis? emphasis,
    double? Function()? emphasisAt,
    double? swapEach,
    double? Function()? swapAt,
  }) => WordsLook(
    reveal: reveal ?? this.reveal,
    revealAt: revealAt == null ? this.revealAt : revealAt(),
    each: each == null ? this.each : each(),
    accent: accent ?? this.accent,
    emphasis: emphasis ?? this.emphasis,
    emphasisAt: emphasisAt == null ? this.emphasisAt : emphasisAt(),
    swapEach: swapEach ?? this.swapEach,
    swapAt: swapAt == null ? this.swapAt : swapAt(),
  );

  /// The look as a scene file holds it; only what is not the default.
  Map<String, Object?> toJson() => {
    if (reveal != WordReveal.none) 'reveal': reveal.key,
    if (revealAt != null) 'revealAt': _num(revealAt!),
    if (each != null) 'each': _num(each!),
    if (accent.isNotEmpty)
      'accent': [
        for (final c in accent)
          '#${(c & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}'
              '${((c >> 24) & 0xFF) == 0xFF ? '' : ((c >> 24) & 0xFF).toRadixString(16).padLeft(2, '0').toUpperCase()}',
      ],
    if (emphasis != WordEmphasis.none) 'emphasis': emphasis.key,
    if (emphasisAt != null) 'emphasisAt': _num(emphasisAt!),
    if (swapEach != 1.2) 'swapEach': _num(swapEach),
    if (swapAt != null) 'swapAt': _num(swapAt!),
  };

  /// Reads [toJson]'s form; null is plain.
  static WordsLook fromJson(Map<String, Object?>? j) {
    if (j == null) return const WordsLook();
    double? d(String k) => (j[k] as num?)?.toDouble();
    int argb(String hex) {
      final h = hex.replaceFirst('#', '');
      final rgb = int.parse(h.substring(0, 6), radix: 16);
      final a = h.length >= 8 ? int.parse(h.substring(6, 8), radix: 16) : 0xFF;
      return (a << 24) | rgb;
    }

    return WordsLook(
      reveal: WordReveal.parse(j['reveal'] as String?),
      revealAt: d('revealAt'),
      each: d('each'),
      accent: [for (final c in (j['accent'] as List? ?? const [])) argb('$c')],
      emphasis: WordEmphasis.parse(j['emphasis'] as String?),
      emphasisAt: d('emphasisAt'),
      swapEach: d('swapEach') ?? 1.2,
      swapAt: d('swapAt'),
    );
  }
}

/// How long a swap's change takes: the old word leaving and the new one
/// arriving overlap across it.
const double swapLength = 0.5;

/// When each of [units] starts to arrive, in seconds from the reveal's
/// start, for [reveal] with [step] between units.
///
/// Typing keeps a person's cadence: each key [step] apart on average,
/// unevenly (the same unevenness every render: it comes from the letters,
/// not a clock), a longer pause after a space and longer still after a
/// comma or a full stop. The others are evenly staggered.
List<double> unitStarts(WordReveal reveal, List<String> units, double step) {
  if (reveal != WordReveal.type) {
    return [for (var i = 0; i < units.length; i++) i * step];
  }
  final out = <double>[];
  var t = 0.0;
  for (var i = 0; i < units.length; i++) {
    out.add(t);
    final u = units[i];
    // An even spread of 0.65 to 1.35 times the step, from the letter and
    // its place: a typist's unevenness, the same on every render.
    final h = _hash(u.codeUnits.fold(i * 7919, (a, c) => a * 31 + c));
    var gap = step * (0.65 + 0.7 * h);
    if (u == ' ') gap = step * 1.5;
    if (',;:'.contains(u)) gap = step * 3.2;
    if ('.!?…'.contains(u)) gap = step * 4.5;
    t += gap;
  }
  return out;
}

/// How far unit [i] has arrived at [age] seconds into the reveal, 0 to 1,
/// given each unit's start ([starts], from [unitStarts]).
double unitProgress(WordReveal reveal, List<double> starts, int i, double age) {
  if (reveal == WordReveal.none) return 1;
  final start = starts[i];
  if (reveal == WordReveal.type) return age >= start ? 1 : 0;
  final length = reveal.unitLength;
  if (length <= 0) return age >= start ? 1 : 0;
  return ((age - start) / length).clamp(0.0, 1.0);
}

/// When the whole reveal is done, in seconds from its start.
double revealLength(WordReveal reveal, List<double> starts) {
  if (reveal == WordReveal.none || starts.isEmpty) return 0;
  return starts.last + reveal.unitLength;
}

/// Where a swap slot is at [t] seconds after its first swap ([since], may
/// be negative), changing every [each] seconds among [n] choices: the
/// choice showing (or leaving), the one arriving, and how far the change
/// is, 0 to 1 (0 when still).
({int from, int to, double change}) swapAt(double since, double each, int n) {
  if (n < 2 || since < 0 || each <= 0) return (from: 0, to: 0, change: 0);
  final k = (since / each).floor();
  final into = since - k * each;
  final change = (into / swapLength).clamp(0.0, 1.0);
  if (change >= 1) return (from: (k + 1) % n, to: (k + 1) % n, change: 0);
  return (from: k % n, to: (k + 1) % n, change: change);
}

/// Whether the caret of typed words shows at [age] seconds into the
/// reveal, which ends at [done]: solid while typing and for half a second
/// after, then blinking (0.53 s on, 0.53 s off) for [hold] seconds, then
/// gone. Before the first key it blinks, as an empty field's does.
bool caretShows(double age, double done, {double hold = 1.6}) {
  const blink = 0.53;
  if (age < 0) return (((-age) / blink).floor()).isEven;
  if (age <= done + 0.5) return true;
  final idle = age - done - 0.5;
  if (idle > hold) return false;
  return ((idle / blink).floor()).isOdd;
}

/// [v] as a scene file writes it: a whole number without its `.0`, else
/// rounded to a millionth (as `jsonNum` does, kept here so this file stays
/// free of `dart:ui`).
num _num(double v) {
  final r = (v * 1e6).round() / 1e6;
  return r == r.roundToDouble() ? r.round() : r;
}

/// Where a rolling list is at [age] seconds into it, in lines (a whole
/// number while a line holds), for lines [each] seconds apart: each holds
/// for 60% of that (the glide at most 0.6 s), then glides to the next on
/// an ease with no jolt at either end.
double rollPosition(double age, double each) {
  if (age <= 0 || each <= 0) return 0;
  final glide = math.min(0.6, each * 0.4);
  final hold = each - glide;
  final k = (age / each).floor();
  final into = age - k * each;
  return k + (into < hold ? 0 : smoothStep((into - hold) / glide));
}

/// A number from 0 to 1 spread evenly by [x]'s bits.
double _hash(int x) {
  var h = x & 0x7fffffff;
  h = ((h >> 16) ^ h) * 0x45d9f3b & 0x7fffffff;
  h = ((h >> 16) ^ h) * 0x45d9f3b & 0x7fffffff;
  h = (h >> 16) ^ h;
  return (h & 0xffff) / 0xffff;
}

/// Smooth 0-to-1 easing with no jolt at either end (the camera's cinematic
/// curve, as a function): used for the glide of words round a swap.
double smoothStep(double x) {
  final t = x.clamp(0.0, 1.0);
  return t * t * t * (t * (t * 6 - 15) + 10);
}

/// Fast away, long settle: how a unit arrives.
double easeOutCubic(double x) =>
    1 - math.pow(1 - x.clamp(0.0, 1.0), 3).toDouble();

/// Past the mark and back once, landing: how a dropped letter lands.
double easeOutBack(double x, [double overshoot = 1.4]) {
  final t = x.clamp(0.0, 1.0) - 1;
  return t * t * ((overshoot + 1) * t + overshoot) + 1;
}
