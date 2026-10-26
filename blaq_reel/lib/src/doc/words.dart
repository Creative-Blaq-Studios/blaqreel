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

import 'action.dart';
import 'number_look.dart';

/// How a logo arrives (`appear` on a `logo`).
enum LogoAppear {
  /// It is simply there.
  none('none', 'it is simply there'),

  /// A soft bloom of light opens behind it as it settles in.
  bloom('bloom', 'a soft bloom of light opens behind it as it settles in'),

  /// Copies of it spread outward behind it, like ripples of the shape.
  echo('echo', 'copies of it spread outward behind it, like ripples'),

  /// Its quarters fly in from the frame's edges, far too big, and close.
  pieces('pieces', 'its quarters fly in from the edges, too big, and close'),

  /// It grows out of another layer's shape and place (`appear from
  /// text-0`): the last moving shape becomes the mark.
  from('from', 'it grows out of another layer\'s shape and place');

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
    from => 0.8,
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
  roll('roll', 'Roll', 'lines turning past on a drum, the middle one sharp'),

  /// The whole line lands at once: from large it springs down to its size,
  /// and one thin ring of light spreads from it once and fades. The moment
  /// a film turns.
  impact(
    'impact',
    'Impact',
    'the line lands big on a spring, a ring spreading',
  ),

  /// The accent words lead: they arrive first, large and soft in the middle
  /// of the line, then shrink into their place as the rest of the words
  /// build round them, a word at a time.
  lead('lead', 'Lead', 'the accent words lead, large, then shrink into place'),

  /// Each line a word hanging in depth round the middle; the cloud flies
  /// forward and each comes sharp as it passes, the last landing in the
  /// middle.
  cloud('cloud', 'Cloud', 'words in depth, each sharp as the cloud flies by'),

  /// Little squares bounce like a loader, then each flies into its place
  /// and becomes a letter.
  loader(
    'loader',
    'Loader',
    'squares bounce like a loader, then become letters',
  ),

  /// A point of the accent falls to the line and the words open out from
  /// where it lands.
  light('light', 'Light', 'a point of light falls and the words open from it');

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
  bool get byLetter =>
      this == letter || this == type || this == drop || this == loader;

  /// Whether its units are the line's lines (a drum, a cloud).
  bool get byLine => this == roll || this == cloud;

  /// The time between one unit and the next, when the line sets none.
  double get each => switch (this) {
    none || impact => 0,
    word || mask || turn => 0.12,
    letter => 0.035,
    type => 0.075,
    spoken => 0.32,
    drop => 0.06,
    roll => 1.5,
    lead => 0.1,
    cloud => 0.45,
    loader => 0.03,
    light => 0,
  };

  /// How long one unit takes to arrive.
  double get unitLength => switch (this) {
    none => 0,
    word || lead => 0.55,
    letter => 0.45,
    type => 0,
    mask => 0.6,
    spoken => 0.18,
    drop => 0.5,
    turn => 0.65,
    roll => 0,
    impact => impactRing,
    cloud => cloudFlight,
    loader => 0.4,
    light => 0.55,
  };
}

/// How long one word of a cloud takes to fly from far off, through the
/// focal plane (sharp, half way), past the eye, in seconds.
const double cloudFlight = 1.6;

/// Where a cloud's word [i] of [n] is [age] seconds into the reveal
/// ([each] apart): how far along its flight, 0 far off to 1 past the eye
/// (0.5 sharp in the focal plane); the last one stops there. Negative
/// before it sets off.
double cloudAt(int i, int n, double age, double each) {
  final k = (age - i * each) / cloudFlight;
  return i == n - 1 ? math.min(k, 0.5) : k;
}

/// How long a loader's squares bounce before they become letters, in
/// seconds.
const double loaderBounce = 0.9;

/// How long a light takes to fall to the line, in seconds.
const double lightFall = 0.5;

/// When each unit of a light reveal starts: as the light lands, the words
/// nearest where it lands first, spreading out to the ends of the line
/// over [spread] seconds. [centres] are the units' middles across the line
/// and [middle] where the light lands, both in the line's points; [reach]
/// is how far the furthest unit is.
List<double> lightStarts(
  List<double> centres,
  double middle,
  double reach, {
  double spread = 0.4,
}) => [
  for (final c in centres)
    lightFall + spread * ((c - middle).abs() / math.max(1, reach)),
];

/// How long an impact's landing takes, in seconds: the line springs from
/// large to its size over it.
const double impactLand = 0.45;

/// How long an impact's ring takes to spread and fade, in seconds.
const double impactRing = 1.0;

/// How large an impact's line starts, as a factor of its size.
const double impactFrom = 1.7;

/// A lead's accent words: how long they take to arrive, large and soft
/// ([leadIn]), and when they start to shrink into the line ([leadHold]),
/// and how long that takes ([leadShrink]), in seconds from the reveal's
/// start. The rest of the words build once they have mostly shrunk.
const double leadIn = 0.4, leadHold = 0.8, leadShrink = 0.7;

/// When a lead's other words start to build, in seconds from the reveal's
/// start: once the accent words have mostly shrunk into the line, so the
/// two never cover each other.
const double leadRest = leadHold + leadShrink * 0.7;

/// How large a lead's accent words start, as a factor of their size.
const double leadFrom = 2.6;

/// How a lead's accent words stand at [age] seconds into the reveal: how
/// much shows (0 to 1, with a blur of [soft], 0 to 1), and how far they
/// have shrunk into the line (0 large in the middle, 1 in place).
({double shows, double soft, double placed}) leadAt(double age) {
  final arrive = easeOutCubic((age / leadIn).clamp(0.0, 1.0));
  return (
    shows: arrive,
    soft:
        (1 - arrive) * 0.6 + 0.4 * (1 - ((age - leadIn) / 0.3).clamp(0.0, 1.0)),
    placed: smoothStep(((age - leadHold) / leadShrink).clamp(0.0, 1.0)),
  );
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
  sheen('sheen', 'Sheen', 'a band of light passes across them'),

  /// A thin outline draws itself round them, from the top left round.
  frame('frame', 'Frame', 'a thin outline draws itself round them');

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
    frame => 0.7,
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
    this.swapOnce = false,
    this.stretch,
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

  /// Whether a swap slot goes through its words once and holds the last,
  /// rather than going round them again.
  final bool swapOnce;

  /// A letter repeated so its word grows longer, or null.
  final StretchLook? stretch;

  /// Whether it does nothing beyond plain words.
  bool get isPlain =>
      reveal == WordReveal.none &&
      accent.isEmpty &&
      emphasis == WordEmphasis.none &&
      revealAt == null &&
      each == null &&
      emphasisAt == null &&
      swapAt == null &&
      swapEach == 1.2 &&
      !swapOnce &&
      stretch == null;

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
    bool? swapOnce,
    StretchLook? Function()? stretch,
  }) => WordsLook(
    reveal: reveal ?? this.reveal,
    revealAt: revealAt == null ? this.revealAt : revealAt(),
    each: each == null ? this.each : each(),
    accent: accent ?? this.accent,
    emphasis: emphasis ?? this.emphasis,
    emphasisAt: emphasisAt == null ? this.emphasisAt : emphasisAt(),
    swapEach: swapEach ?? this.swapEach,
    swapAt: swapAt == null ? this.swapAt : swapAt(),
    swapOnce: swapOnce ?? this.swapOnce,
    stretch: stretch == null ? this.stretch : stretch(),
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
    if (swapOnce) 'swapOnce': true,
    if (stretch != null) 'stretch': stretch!.toJson(),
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
      swapOnce: j['swapOnce'] == true,
      stretch: StretchLook.fromJson(j['stretch']),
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
/// comma or a full stop. An impact lands every unit at once. A lead's
/// accent units (those [accent] marks) arrive first, together; the rest
/// build [step] apart as they shrink into the line. The others are evenly
/// staggered.
List<double> unitStarts(
  WordReveal reveal,
  List<String> units,
  double step, {
  List<bool> accent = const [],
}) {
  if (reveal == WordReveal.impact) return List.filled(units.length, 0);
  if (reveal == WordReveal.loader) {
    return [for (var i = 0; i < units.length; i++) loaderBounce + i * step];
  }
  if (reveal == WordReveal.light) {
    // Without the line's layout: from its middle out, evenly.
    final mid = (units.length - 1) / 2;
    return [
      for (var i = 0; i < units.length; i++)
        lightFall + 0.4 * ((i - mid).abs() / math.max(1, mid)),
    ];
  }
  if (reveal == WordReveal.lead) {
    var k = 0;
    return [
      for (var i = 0; i < units.length; i++)
        i < accent.length && accent[i] ? 0 : leadRest + step * k++,
    ];
  }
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
  if (reveal == WordReveal.cloud) {
    // The last word lands half way through its flight.
    return starts.last + cloudFlight / 2;
  }
  final last = starts.reduce(math.max) + reveal.unitLength;
  return reveal == WordReveal.lead
      ? math.max(last, leadHold + leadShrink)
      : last;
}

/// One letter of a line repeated, so the word holding it grows longer: a
/// joke in the type (`stretch "o" to 6`: “So many” becomes “Soooooo many”).
class StretchLook {
  /// [letter] repeated until there are [to] of it, from [at] over [length].
  const StretchLook({
    required this.letter,
    required this.to,
    this.at,
    this.length = defaultLength,
  });

  /// How long it takes when a line does not say: 0.8 s.
  static const defaultLength = 0.8;

  /// The letter, as written: its first place in the words is the one that
  /// repeats.
  final String letter;

  /// How many of it there are once stretched.
  final int to;

  /// When it starts; null is once the words have arrived.
  final double? at;

  /// How long it takes, in seconds.
  final double length;

  /// As a scene file holds it.
  Map<String, Object?> toJson() => {
    'letter': letter,
    'to': to,
    if (at != null) 'at': _num(at!),
    if (length != defaultLength) 'for': _num(length),
  };

  /// Reads [toJson]'s form; null for null.
  static StretchLook? fromJson(Object? j) {
    if (j is! Map) return null;
    return StretchLook(
      letter: '${j['letter'] ?? ''}',
      to: (j['to'] as num? ?? 1).toInt(),
      at: (j['at'] as num?)?.toDouble(),
      length: (j['for'] as num? ?? defaultLength).toDouble(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is StretchLook &&
      other.letter == letter &&
      other.to == to &&
      other.at == at &&
      other.length == length;

  @override
  int get hashCode => Object.hash(letter, to, at, length);
}

/// Where in [raw] the letter a stretch repeats is: its first place outside
/// a held part's brackets; -1 when the words have no such letter.
int stretchIndex(String raw, String letter) {
  if (letter.isEmpty) return -1;
  var inPart = false;
  for (var i = 0; i + letter.length <= raw.length; i++) {
    final c = raw[i];
    if (c == '[') inPart = true;
    if (c == ']') inPart = false;
    if (!inPart && raw.startsWith(letter, i)) return i;
  }
  return -1;
}

/// [raw] with its stretched letter written [n] times (once is as written).
String stretchedWords(String raw, String letter, int n) {
  final i = stretchIndex(raw, letter);
  if (i < 0 || n <= 1) return raw;
  return raw.substring(0, i) + letter * n + raw.substring(i + letter.length);
}

/// How far a stretch is [since] seconds after it starts: how many of its
/// letter are written in full, and how far the next one has come, 0 to 1.
/// It speeds up as it goes, and lands on [StretchLook.to].
({int whole, double next}) stretchAt(StretchLook s, double since) {
  if (since <= 0 || s.to <= 1) return (whole: 1, next: 0);
  if (since >= s.length || s.length <= 0) return (whole: s.to, next: 0);
  final p = easeOutCubic(since / s.length);
  final n = 1 + (s.to - 1) * p;
  final whole = n.floor().clamp(1, s.to);
  return (whole: whole, next: whole >= s.to ? 0 : n - whole);
}

/// Where a swap slot is at [t] seconds after its first swap ([since], may
/// be negative), changing every [each] seconds among [n] choices: the
/// choice showing (or leaving), the one arriving, and how far the change
/// is, 0 to 1 (0 when still). [once]: it goes through the choices once
/// and holds the last.
({int from, int to, double change}) swapAt(
  double since,
  double each,
  int n, {
  bool once = false,
}) {
  if (n < 2 || since < 0 || each <= 0) return (from: 0, to: 0, change: 0);
  final k = (since / each).floor();
  if (once && k >= n - 1) return (from: n - 1, to: n - 1, change: 0);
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

/// [raw] as a count on the words (`count to 14000 from 50000` on a `text`)
/// writes it at [t]: the figure in the first accent words (or, with none,
/// the first figure in the words) counting from the clip's `from` (0) to
/// its `to`, written as its `as` says or as the figure is written. Before
/// the clip it shows `from`; after it, `to`.
String countedWords(String raw, ActionClip count, double t) {
  final figure = RegExp(r'\S*\d[\d,. ]*\S*');
  var start = 0, end = raw.length;
  final open = raw.indexOf('{');
  final close = open < 0 ? -1 : raw.indexOf('}', open);
  if (open >= 0 && close > open && !raw.substring(open, close).contains('|')) {
    start = open + 1;
    end = close;
  }
  final m = figure.firstMatch(raw.substring(start, end));
  if (m == null) return raw;
  final own = m.group(0)!;
  final look = NumberLook.of(count.format.isEmpty ? own : count.format);
  final from = count.from ?? 0, to = count.to ?? 0;
  final p = count.length <= 0
      ? (t >= count.at ? 1.0 : 0.0)
      : ((t - count.at) / count.length).clamp(0.0, 1.0);
  final value = from + (to - from) * easeOutCubic(p);
  return raw.substring(0, start + m.start) +
      look.write(value) +
      raw.substring(start + m.end);
}

/// When a stretch on [raw] (moved by [look], on from [from]) starts: its
/// own `at`, else once the words have arrived.
double stretchStart(WordsLook look, String raw, double from) {
  final own = look.stretch?.at;
  if (own != null) return own;
  final start = look.revealAt ?? from;
  if (look.reveal == WordReveal.none) return start;
  final plain = plainWords(raw);
  final units = look.reveal.byLetter
      ? [
          for (final c in plain.split(''))
            if (c.trim().isNotEmpty) c,
        ]
      : [for (final m in RegExp(r'\S+').allMatches(plain)) m.group(0)!];
  return start +
      revealLength(look.reveal, unitStarts(look.reveal, units, look.step));
}

/// The words a line shows at [t] once a stretch on it has had its way:
/// [raw] with as many of the letter as the stretch has written by then,
/// the words it is gliding to (one letter more; empty when it is not), and
/// how far that glide has come, 0 to 1.
({String now, String next, double toNext}) stretchWords(
  String raw,
  WordsLook look,
  double from,
  double t,
) {
  final s = look.stretch;
  if (s == null || stretchIndex(raw, s.letter) < 0) {
    return (now: raw, next: '', toNext: 0);
  }
  final k = stretchAt(s, t - stretchStart(look, raw, from));
  return (
    now: stretchedWords(raw, s.letter, k.whole),
    next: k.next > 0 ? stretchedWords(raw, s.letter, k.whole + 1) : '',
    toNext: k.next,
  );
}
