// App actions (decision Q6): typing, a tap, a scroll, each a clip on the
// widget's row with a start and a length. The app itself does the work:
// typed words go into one of the host's seams, a tap is a real press, a
// scroll moves the app's own list.

/// What an action clip makes the app do.
enum ActionKind {
  /// Words going in, a character at a time, through one of the host's
  /// seams (`speech`: Say it's recogniser).
  type('type', 'Type', 'words going in, a character at a time'),

  /// A press on a widget, held for the clip's length.
  tap('tap', 'Tap', 'a press on a widget, held for the clip'),

  /// A list moving by some points over the clip.
  scroll('scroll', 'Scroll', 'a list moving by some points'),

  /// A touch shown on a widget without pressing it: the film shows a
  /// press the app is not asked to act on.
  touch('touch', 'Touch', 'a touch shown on a widget, not pressed');

  const ActionKind(this.key, this.label, this.about);

  /// How a scene file writes it.
  final String key;

  /// How the editor shows it.
  final String label;

  /// What it does, in a few words (the script's hover help).
  final String about;

  /// The kind a scene file calls [key].
  static ActionKind parse(String key) =>
      values.firstWhere((k) => k.key == key, orElse: () => type);
}

/// One action on a layer's row: from [at] for [length] seconds.
class ActionClip {
  /// What it does.
  ActionKind kind;

  /// When it starts, in seconds.
  double at;

  /// How long it lasts, in seconds.
  double length;

  /// For typing: the host's seam the words go into.
  String cue;

  /// For typing: everything said, once it is all said.
  String text;

  /// For a tap, a touch or a scroll: the widget, by the words it shows (a
  /// tap or a touch) or by its type's name; empty for the layer's own
  /// widget.
  String target;

  /// For a scroll: how far, in points (down is positive).
  double by;

  /// A clip.
  ActionClip({
    required this.kind,
    required this.at,
    required this.length,
    this.cue = 'speech',
    this.text = '',
    this.target = '',
    this.by = 0,
  });

  /// When it ends.
  double get end => at + length;

  /// How far through it [t] is, 0 before it to 1 after it.
  double progress(double t) {
    if (t <= at) return 0;
    if (t >= end || length <= 0) return 1;
    return (t - at) / length;
  }

  /// Whether [t] falls inside it.
  bool activeAt(double t) => t >= at && t < end;

  /// For typing: what has been said by [t] seconds. Nothing before the
  /// clip, all of it from its end, and in between one more character each
  /// equal step of time, the first landing as the clip starts.
  String typedAt(double t) {
    if (t < at) return '';
    if (t >= end || length <= 0) return text;
    final n = ((t - at) / length * text.length).floor() + 1;
    return text.substring(0, n.clamp(0, text.length));
  }

  /// Reads `{"type": "type", "cue": "speech", "text": "…", "at": 1.8,
  /// "length": 1.8}` (a tap or a scroll names a `target`, a scroll `by`).
  factory ActionClip.fromJson(Map<String, Object?> j) => ActionClip(
    kind: ActionKind.parse(j['type']! as String),
    at: (j['at'] as num? ?? 0).toDouble(),
    length: (j['length'] as num? ?? 0.15).toDouble(),
    cue: j['cue'] as String? ?? 'speech',
    text: j['text'] as String? ?? '',
    target: j['target'] as String? ?? '',
    by: (j['by'] as num? ?? 0).toDouble(),
  );

  /// The JSON [ActionClip.fromJson] reads.
  Map<String, Object?> toJson() => {
    'type': kind.key,
    if (kind == ActionKind.type) 'cue': cue,
    if (kind == ActionKind.type) 'text': text,
    if (target.isNotEmpty) 'target': target,
    if (kind == ActionKind.scroll) 'by': _num(by),
    'at': _num(at),
    'length': _num(length),
  };

  /// A copy.
  ActionClip copy() => ActionClip(
    kind: kind,
    at: at,
    length: length,
    cue: cue,
    text: text,
    target: target,
    by: by,
  );
}

/// [v] as a scene file writes every number: rounded to a millionth, and a
/// whole number without its `.0`.
num _num(double v) {
  final r = (v * 1e6).round() / 1e6;
  return r == r.roundToDouble() ? r.round() : r;
}
