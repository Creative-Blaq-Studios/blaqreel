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
  touch('touch', 'Touch', 'a touch shown on a widget, not pressed'),

  /// A widget pressed and dragged by some points, through the app's own
  /// gestures: a card moved, a list reordered, a sheet pulled.
  drag('drag', 'Drag', 'a widget dragged through the app\'s own gestures'),

  /// A ring, corner brackets or a spotlight closing on a widget while the
  /// rest of the screen dims: pointing at it.
  point('point', 'Point', 'a ring, brackets or a spotlight on a widget'),

  /// A figure on the screen counting to its value.
  count('count', 'Count', 'a figure on the screen counting to its value'),

  /// A small round badge on a widget whose number climbs.
  badge('badge', 'Badge', 'a badge on a widget whose number climbs'),

  /// A pill popping beside a widget to say what just happened.
  pill('pill', 'Pill', 'a pill beside a widget saying what happened'),

  /// A tooltip naming a widget.
  tip('tip', 'Tip', 'a tooltip naming a widget'),

  /// A highlighter stroke drawn across words on the screen.
  mark('mark', 'Mark', 'a highlighter stroke across words on the screen'),

  /// A line of light sweeping down a widget as the app reads it.
  scan('scan', 'Scan', 'a line of light sweeping down a widget'),

  /// A ring and a tick drawing themselves on a widget: done.
  check('check', 'Check', 'a ring and a tick drawing themselves: done'),

  /// Rings spreading from a widget: syncing, listening, live.
  pulse('pulse', 'Pulse', 'rings spreading from a widget: live, syncing'),

  /// A streak of light ringing a widget once, like a ring round a planet,
  /// behind it and then in front, leaving its edge lit: the moment it is
  /// ready.
  orbit(
    'orbit',
    'Orbit',
    'a streak of light rings it once and leaves its edge lit',
  ),

  /// A burst of colour from a widget: the film's one true completion.
  burst('burst', 'Burst', 'a burst of colour on the film\'s one completion'),

  /// A recording of the real app playing in the phone's screen: what no
  /// seam can drive (a camera, a map, a system sheet).
  clip('clip', 'Clip', 'a recording of the real app plays in the screen'),

  /// A selection growing across words on the screen, as a person selects
  /// something to copy.
  select('select', 'Select', 'a selection grows across words on the screen'),

  /// Bars sweeping across words on the screen while the app changes them,
  /// then sweeping off to show what is there now.
  redact('redact', 'Redact', 'bars cover words while the app changes them'),

  /// A voice message playing beside a widget, its wave filling as it goes.
  wave('wave', 'Wave', 'a voice message plays beside a widget'),

  /// A running time on a widget's corner, counting the clip's seconds.
  timer('timer', 'Timer', 'a running time counts on a widget\'s corner'),

  /// The pointer resting on a widget, which rises a little under it.
  hover('hover', 'Hover', 'the pointer rests on a widget and it rises'),

  /// A soft light filling a widget from its middle out to its edges: a
  /// press answered.
  glow('glow', 'Glow', 'a soft light fills a widget: a press answered');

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

  /// For a scroll: how far, in points (down is positive); for a drag, how
  /// far down.
  double by;

  /// For a drag: how far right, in points.
  double right;

  /// For a focus: `ring`, `brackets` or `spot`; for a pill or a tip, where
  /// it sits: `above`, `below`, `left` or `right`. Empty is the default.
  String style;

  /// For a count or a badge: the number it ends on.
  double? to;

  /// For a count or a badge: the number it starts from (0 when left out).
  double? from;

  /// For a count: how the number is written, as `R#,##0.00` (its prefix,
  /// grouping, decimals and suffix); empty copies the widget's own.
  String format;

  /// For a count: the colour of the plate the counting figure sits on,
  /// covering the app's own (ARGB); null is the colour behind the widget.
  int? colour;

  /// A clip.
  ActionClip({
    required this.kind,
    required this.at,
    required this.length,
    this.cue = 'speech',
    this.text = '',
    this.target = '',
    this.by = 0,
    this.right = 0,
    this.style = '',
    this.to,
    this.from,
    this.format = '',
    this.colour,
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
    right: (j['right'] as num? ?? 0).toDouble(),
    style: j['style'] as String? ?? '',
    to: (j['to'] as num?)?.toDouble(),
    from: (j['from'] as num?)?.toDouble(),
    format: j['format'] as String? ?? '',
    colour: j['colour'] == null
        ? null
        : int.parse((j['colour']! as String).substring(1), radix: 16),
  );

  /// The JSON [ActionClip.fromJson] reads.
  Map<String, Object?> toJson() => {
    'type': kind.key,
    if (kind == ActionKind.type) 'cue': cue,
    if (text.isNotEmpty || kind == ActionKind.type) 'text': text,
    if (target.isNotEmpty) 'target': target,
    if (kind == ActionKind.scroll || by != 0) 'by': _num(by),
    if (right != 0) 'right': _num(right),
    if (style.isNotEmpty) 'style': style,
    if (to != null) 'to': _num(to!),
    if (from != null) 'from': _num(from!),
    if (format.isNotEmpty) 'format': format,
    if (colour != null)
      'colour': '#${colour!.toRadixString(16).padLeft(8, '0').toUpperCase()}',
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
    right: right,
    style: style,
    to: to,
    from: from,
    format: format,
    colour: colour,
  );
}

/// [v] as a scene file writes every number: rounded to a millionth, and a
/// whole number without its `.0`.
num _num(double v) {
  final r = (v * 1e6).round() / 1e6;
  return r == r.roundToDouble() ? r.round() : r;
}
