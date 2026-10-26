// The scene script's one list of words: every line a block can hold, the
// values each takes and the words that may follow, built from the same
// registry that drives the editor's inspector, its presets and its eases
// (Prop, DocEase, LeaveBehind, PartKind, ScreenFocus, TouchStyle, ActionKind,
// Presets).
// The parser, the writer, autocomplete, hover help and the diagnostics all
// read this; nothing else lists a word.
import '../doc/action.dart';
import '../doc/alone.dart';
import '../doc/ease.dart';
import '../doc/export.dart';
import '../doc/join.dart';
import '../doc/leave.dart';
import '../doc/notes.dart';
import '../doc/part_moves.dart';
import '../doc/preset_defs.dart';
import '../doc/prop.dart';
import '../doc/sound.dart';
import '../doc/touch.dart';
import '../doc/words.dart';
import '../ground_pattern.dart';
import '../sfx.dart';
import 'numbers.dart';

/// What kind of value a slot takes.
enum SlotKind {
  /// Words in double quotes: `"Spend, say it, done."`.
  text,

  /// A name, bare or quoted: `SayItTranscript`, `say-it-live`.
  name,

  /// Seconds: `1.2s`.
  time,

  /// Degrees: `18°` (or `18deg`).
  angle,

  /// A factor in percent: `110%` is 1.1.
  percent,

  /// A plain number: `-40`, `22.5`.
  number,

  /// A whole number: `30`.
  integer,

  /// A colour: `#E9ECF1`, or `#RRGGBBAA`.
  colour,

  /// One colour or more, top to bottom, or `none`.
  colours,

  /// A frame size: `1080×1920`.
  size,

  /// Which match of a widget: `#2` is the second.
  ordinal,

  /// One word from a list.
  choice,

  /// Three numbers: x, y and z.
  vector,

  /// A colour and how strong it is: `#FF6B00 40%`.
  tint,

  /// A level in decibels: `-6dB`.
  decibels,

  /// A frame's shape, width to height: `9:16`.
  aspect,

  /// One word or more from a list: `ground phone app text`.
  choices,
}

/// One word a choice slot allows, and what it means.
class Choice {
  /// [word], meaning [about].
  const Choice(this.word, this.about);

  /// The word.
  final String word;

  /// What it means.
  final String about;
}

/// A value a line or a clause takes.
class Slot {
  /// A slot called [id].
  const Slot(
    this.id,
    this.kind, {
    this.about = '',
    this.choices = const [],
    this.optional = false,
  });

  /// What the parsed value is filed under.
  final String id;

  /// What it takes.
  final SlotKind kind;

  /// What it is.
  final String about;

  /// For [SlotKind.choice], the words allowed.
  final List<Choice> choices;

  /// Whether it can be left out (only at the end of a line's own values).
  final bool optional;

  /// The choice written [w], or null.
  Choice? choice(String w) {
    for (final c in choices) {
      if (c.word == w) return c;
    }
    return null;
  }

  /// How a value of this kind is written, for messages.
  String get example => switch (kind) {
    SlotKind.text => '"words in quotes"',
    SlotKind.name => 'a name',
    SlotKind.time => 'a time, like 1.2s',
    SlotKind.angle => 'an angle, like 18°',
    SlotKind.percent => 'a percent, like 40%',
    SlotKind.number => 'a number, like -40',
    SlotKind.integer => 'a whole number, like 30',
    SlotKind.colour => 'a colour, like #FF6B00',
    SlotKind.colours => 'colours, like #E9ECF1 #CDD2DB, or none',
    SlotKind.size => 'a size, like 1080×1920',
    SlotKind.ordinal => 'which match, like #2',
    SlotKind.choice => 'one of ${choices.map((c) => c.word).join(', ')}',
    SlotKind.vector => 'three numbers, x y z, like 0 -10 120',
    SlotKind.tint => 'a colour and a strength, like #FF6B00 40%',
    SlotKind.decibels => 'a level in decibels, like -6dB',
    SlotKind.aspect => 'one of ${choices.map((c) => c.word).join(', ')}',
    SlotKind.choices =>
      'one or more of ${choices.map((c) => c.word).join(', ')}',
  };
}

/// A named part of a line after its own values: `ease smooth`, `turn x
/// 45°`, `at 1.8s`. At most once on a line.
class Clause {
  /// A clause called [id], written [words] then its [slot].
  const Clause(
    this.id,
    this.words,
    this.slot, {
    this.about = '',
    this.required = false,
    this.prop,
  });

  /// What its value is filed under.
  final String id;

  /// The words that start it.
  final List<String> words;

  /// The value after them.
  final Slot slot;

  /// What it does.
  final String about;

  /// Whether a line must have it.
  final bool required;

  /// The property it keys, for a key line's clause.
  final Prop? prop;

  /// Its words, joined.
  String get label => words.join(' ');
}

/// One kind of line: the words it starts with, its own values, the
/// clauses that may follow, and the block it opens.
class LineForm {
  /// A line called [id] within its block.
  const LineForm(
    this.id,
    this.head, {
    this.args = const [],
    this.clauses = const [],
    this.about = '',
    this.opens,
    this.once = false,
    this.blankBefore = false,
    this.group = false,
    this.preset,
  });

  /// Its name within its block.
  final String id;

  /// The words it starts with.
  final List<String> head;

  /// The values straight after them.
  final List<Slot> args;

  /// The clauses that may follow, in the order the writer puts them.
  final List<Clause> clauses;

  /// What it is.
  final String about;

  /// The block its indented lines belong to, if it opens one.
  final String? opens;

  /// Whether a block may hold it only once.
  final bool once;

  /// Whether the writer puts a blank line before it.
  final bool blankBefore;

  /// Whether the writer puts a blank line before the first of a run of
  /// these (cues stand together, apart from what comes before them).
  final bool group;

  /// For a preset's line, the preset.
  final PresetDef? preset;

  /// Its head, joined.
  String get label => head.join(' ');

  /// The clause called [id], or null.
  Clause? clause(String id) {
    for (final c in clauses) {
      if (c.id == id) return c;
    }
    return null;
  }
}

/// The lines one block may hold.
class BlockSchema {
  /// A block called [id].
  const BlockSchema(this.id, this.about, this.forms);

  /// Its name.
  final String id;

  /// What it is.
  final String about;

  /// The lines it may hold.
  final List<LineForm> forms;

  /// The line called [id].
  LineForm form(String id) => forms.firstWhere((f) => f.id == id);
}

/// The script's word for [l], with what it does.
Choice leaveChoice(LeaveBehind l) => Choice(l.word, l.about);

/// The scene script's whole grammar.
abstract final class ReelSchema {
  /// The eases a key can arrive by.
  static final easeSlot = Slot(
    'ease',
    SlotKind.choice,
    about: 'How the value travels into this key from the one before.',
    choices: [for (final e in DocEase.values) Choice(e.key, e.about)],
  );

  static final _ease = Clause(
    'ease',
    const ['ease'],
    easeSlot,
    about: 'How the value travels into this key from the one before.',
  );

  static Clause _prop(Prop p) => Clause(
    p.key,
    p.words,
    Slot(p.key, switch (p.value) {
      PropValue.points || PropValue.units => SlotKind.number,
      PropValue.angle => SlotKind.angle,
      PropValue.percent => SlotKind.percent,
      PropValue.tint => SlotKind.tint,
    }, about: p.about),
    about: p.about,
    prop: p,
  );

  /// The properties a part keys on its own `at` lines: its position is its
  /// path (`move`).
  static const partProps = [
    Prop.rotateX,
    Prop.rotateY,
    Prop.rotateZ,
    Prop.scale,
    Prop.opacity,
    Prop.tint,
    Prop.blur,
    Prop.radius,
  ];

  static LineForm _keyLine(
    List<Prop> props, {
    String about = 'A keyframe: the values this layer has at this time.',
    List<Clause> extra = const [],
    SlotKind time = SlotKind.time,
  }) => LineForm(
    'at',
    const ['at'],
    args: [
      Slot(
        't',
        time,
        about: time == SlotKind.percent
            ? 'When, through the preset: 0% is its start, 100% its end.'
            : 'When, in seconds on the scene\'s clock.',
      ),
    ],
    clauses: [...extra, for (final p in props) _prop(p), _ease],
    about: about,
  );

  static Clause _vector(String id, String about, {bool required = false}) =>
      Clause(
        id,
        [id],
        Slot(id, SlotKind.vector, about: about),
        about: about,
        required: required,
      );

  static final _at = Clause(
    'at',
    const ['at'],
    const Slot('at', SlotKind.time, about: 'When it starts, in seconds.'),
    about: 'When it starts, in seconds.',
    required: true,
  );

  static final _for = Clause(
    'for',
    const ['for'],
    const Slot('for', SlotKind.time, about: 'How long it lasts, in seconds.'),
    about: 'How long it lasts, in seconds.',
    required: true,
  );

  static const _screenTarget = Slot(
    'target',
    SlotKind.name,
    about: 'screen (the first phone\'s), or a part by its id: part-0.',
  );

  static Clause _forOptional(String about) => Clause(
    'for',
    const ['for'],
    Slot('for', SlotKind.time, about: about),
    about: about,
  );

  /// A preset's line, `rise in at 0.3s for 0.6s`, from its saved preset.
  static LineForm presetLine(PresetDef def) => LineForm(
    'preset:${def.name.toLowerCase()}',
    def.name.toLowerCase().split(' '),
    clauses: [_at, _for],
    about:
        'The ${def.name} preset (${def.about}), dropped on this layer. '
        'Indented keys under it replace the saved ones.',
    opens: 'preset',
    preset: def,
  );

  static final _customPreset = LineForm(
    'preset',
    const ['preset'],
    args: const [Slot('name', SlotKind.text, about: 'The preset\'s name.')],
    clauses: [_at, _for],
    about: 'A preset of your own, by name, with its keys indented under it.',
    opens: 'preset',
  );

  static final _actions = [
    LineForm(
      'clip',
      const ['clip'],
      args: const [
        Slot(
          'text',
          SlotKind.name,
          about:
              'The device clip, by name: one `clip record` or `clip import` '
              'kept in app_reels/out/clips/.',
        ),
      ],
      clauses: [
        _at,
        _for,
        const Clause(
          'from',
          ['from'],
          Slot('from', SlotKind.time, about: 'How far into the recording.'),
          about: 'How far into the recording it starts (0s).',
        ),
        const Clause(
          'speed',
          ['speed'],
          Slot('speed', SlotKind.number, about: 'How fast it plays.'),
          about: 'How fast it plays: 1 as recorded (left out).',
        ),
        const Clause(
          'as',
          ['as'],
          Slot(
            'as',
            SlotKind.choice,
            about: 'How it fills the screen.',
            choices: [
              Choice('fill', 'edge to edge, cropping another shape'),
              Choice('frame', 'the whole recording, on black round it'),
            ],
          ),
          about: 'How it fills the screen: fill (left out) or frame.',
        ),
      ],
      about:
          'A device clip: a recording of the real app plays in the phone\'s '
          'screen over the clip (masked to its corners, under the marks), '
          'for what no seam can drive. Record or import it first with '
          '`dart run blaq_reel clip`.',
    ),
    LineForm(
      'type',
      const ['type'],
      args: const [
        Slot('text', SlotKind.text, about: 'Everything said, once said.'),
      ],
      clauses: [
        const Clause(
          'into',
          ['into'],
          Slot(
            'into',
            SlotKind.name,
            about: 'The host\'s seam the words go into.',
          ),
          about: 'The host\'s seam the words go into (speech when left out).',
        ),
        const Clause(
          'on',
          ['on'],
          Slot('on', SlotKind.text, about: 'The widget, by its words or type.'),
          about: 'The widget it acts on, by its words or its type\'s name.',
        ),
        _at,
        _for,
      ],
      about:
          'Type: ${ActionKind.type.about}, through one of the host\'s '
          'seams, from its start for its length.',
    ),
    LineForm(
      'tap',
      const ['tap'],
      args: const [
        Slot(
          'target',
          SlotKind.text,
          optional: true,
          about: 'The widget, by its words or type; left out, this layer\'s.',
        ),
      ],
      clauses: [_at, _for],
      about:
          'Tap: ${ActionKind.tap.about}, pressed into the app; its touch '
          'mark is drawn (see touches).',
    ),
    LineForm(
      'touch',
      const ['touch'],
      args: const [
        Slot(
          'target',
          SlotKind.text,
          optional: true,
          about: 'The widget, by its words or type; left out, this layer\'s.',
        ),
      ],
      clauses: [_at, _for],
      about:
          'Touch: ${ActionKind.touch.about}: the mark is drawn, the app is '
          'not pressed.',
    ),
    LineForm(
      'scroll',
      const ['scroll'],
      args: const [
        Slot(
          'target',
          SlotKind.text,
          optional: true,
          about: 'The list, by its words or type; left out, this layer\'s.',
        ),
      ],
      clauses: [
        const Clause(
          'by',
          ['by'],
          Slot('by', SlotKind.number, about: 'How far, in points.'),
          about: 'How far it scrolls, in points: down is positive.',
          required: true,
        ),
        _at,
        _for,
      ],
      about: 'Scroll: ${ActionKind.scroll.about}.',
    ),
    LineForm(
      'drag',
      const ['drag'],
      args: const [_widget],
      clauses: [
        const Clause(
          'right',
          ['right'],
          Slot('right', SlotKind.number, about: 'Points right (left is -).'),
          about: 'How far right it is dragged, in points (left is negative).',
        ),
        const Clause(
          'down',
          ['down'],
          Slot('down', SlotKind.number, about: 'Points down (up is -).'),
          about: 'How far down it is dragged, in points (up is negative).',
        ),
        _at,
        _for,
      ],
      about:
          'Drag: ${ActionKind.drag.about}: pressed, moved and let go over '
          'the clip.',
    ),
    LineForm(
      'point',
      const ['point'],
      args: const [_widget],
      clauses: [
        Clause(
          'as',
          const ['as'],
          const Slot(
            'as',
            SlotKind.choice,
            about: 'How it marks the widget.',
            choices: [
              Choice('ring', 'a ring round it, the rest dimmed (left out)'),
              Choice('brackets', 'corner brackets closing on it'),
              Choice('spot', 'only it lit, the rest dimmed hard'),
            ],
          ),
          about: 'How: ring (left out), brackets or spot.',
        ),
        _at,
        _for,
      ],
      about: 'Focus: ${ActionKind.point.about}.',
    ),
    LineForm(
      'count',
      const ['count'],
      args: const [_widget],
      clauses: [
        const Clause(
          'to',
          ['to'],
          Slot('to', SlotKind.number, about: 'The number it ends on.'),
          about: 'The number it ends on.',
          required: true,
        ),
        const Clause(
          'from',
          ['from'],
          Slot('from', SlotKind.number, about: 'Where it starts.'),
          about: 'Where it starts (0 when left out).',
        ),
        const Clause(
          'as',
          ['as'],
          Slot('as', SlotKind.text, about: 'How it is written: "R#,##0.00".'),
          about:
              'How the number is written: its prefix, grouping, decimals and '
              'suffix, as "R#,##0.00" or "#%"; left out, the widget\'s own.',
        ),
        const Clause(
          'on',
          ['on'],
          Slot('on', SlotKind.colour, about: 'The plate\'s colour.'),
          about:
              'The colour the figure sits on, covering the app\'s; left out, '
              'the colour behind the widget.',
        ),
        _at,
        _for,
      ],
      about: 'Count: ${ActionKind.count.about}, in the widget\'s own type.',
    ),
    LineForm(
      'badge',
      const ['badge'],
      args: const [_widget],
      clauses: [
        const Clause(
          'to',
          ['to'],
          Slot('to', SlotKind.number, about: 'The number it ends on.'),
          about: 'The number it climbs to.',
          required: true,
        ),
        const Clause(
          'from',
          ['from'],
          Slot('from', SlotKind.number, about: 'Where it starts.'),
          about: 'Where it starts (1 when left out).',
        ),
        _at,
        _for,
      ],
      about: 'Badge: ${ActionKind.badge.about}.',
    ),
    for (final k in [ActionKind.pill, ActionKind.tip])
      LineForm(
        k.key,
        [k.key],
        args: const [Slot('text', SlotKind.text, about: 'The words in it.')],
        clauses: [
          const Clause(
            'on',
            ['on'],
            Slot('on', SlotKind.text, about: 'The widget, by words or type.'),
            about: 'The widget it is beside, by its words or its type.',
          ),
          _place,
          _at,
          _for,
        ],
        about: '${k.label}: ${k.about}.',
      ),
    LineForm(
      'mark',
      const ['mark'],
      args: const [
        Slot('text', SlotKind.text, about: 'The words on the screen.'),
      ],
      clauses: [
        const Clause(
          'on',
          ['on'],
          Slot('on', SlotKind.text, about: 'The widget the words are in.'),
          about: 'The widget the words are in, when they are on it twice.',
        ),
        _at,
        _for,
      ],
      about: 'Mark: ${ActionKind.mark.about}, left to right over the clip.',
    ),
    for (final k in [
      ActionKind.scan,
      ActionKind.check,
      ActionKind.pulse,
      ActionKind.orbit,
      ActionKind.burst,
      ActionKind.hover,
      ActionKind.glow,
    ])
      LineForm(
        k.key,
        [k.key],
        args: const [_widget],
        clauses: [_at, _for],
        about: '${k.label}: ${k.about}.',
      ),
    for (final k in [ActionKind.select, ActionKind.redact])
      LineForm(
        k.key,
        [k.key],
        args: const [
          Slot('text', SlotKind.text, about: 'The words on the screen.'),
        ],
        clauses: [
          const Clause(
            'on',
            ['on'],
            Slot('on', SlotKind.text, about: 'The widget the words are in.'),
            about: 'The widget the words are in, when they are on it twice.',
          ),
          _at,
          _for,
        ],
        about: switch (k) {
          ActionKind.select =>
            'Select: ${k.about}, left to right over the clip, as a person '
                'would select something to copy; with touches cursor, the '
                'text cursor drags across them.',
          _ =>
            'Redact: ${k.about}: every place the words show is barred, the '
                'bars hold while the app changes what is under them, and '
                'sweep off as the clip ends.',
        },
      ),
    for (final k in [ActionKind.wave, ActionKind.timer])
      LineForm(
        k.key,
        [k.key],
        args: const [_widget],
        clauses: [_place, _at, _for],
        about: switch (k) {
          ActionKind.wave =>
            'Wave: ${k.about}: a bubble of bars beside it (above, left out) '
                'whose bars fill in the accent from left to right over the '
                'clip, as the message is heard.',
          _ =>
            'Timer: ${k.about}: a pill on its corner (above, left out) '
                'counting 0:00.0 up over the clip, held at the end a moment.',
        },
      ),
  ];

  /// The widget an action acts on, by its words or its type's name.
  static const _widget = Slot(
    'target',
    SlotKind.text,
    optional: true,
    about: 'The widget, by its words or type; left out, this layer\'s.',
  );

  static const _place = Clause(
    'place',
    ['place'],
    Slot(
      'place',
      SlotKind.choice,
      about: 'Where it sits.',
      choices: [
        Choice('above', 'above the widget (left out)'),
        Choice('below', 'below it'),
        Choice('left', 'to its left'),
        Choice('right', 'to its right'),
      ],
    ),
    about: 'Where it sits: above (left out), below, left or right.',
  );

  static const _hidden = LineForm(
    'hidden',
    ['hidden'],
    about: 'Not drawn, in the preview or the render.',
    once: true,
  );

  static const _name = LineForm(
    'name',
    ['name'],
    args: [Slot('name', SlotKind.text, about: 'What the editor calls it.')],
    about: 'What the editor calls this layer.',
    once: true,
  );

  static const _id = LineForm(
    'id',
    ['id'],
    args: [Slot('id', SlotKind.name, about: 'Its id within the scene.')],
    about: 'Its id, which keeps it the same layer across saves.',
    once: true,
  );

  static const _from = Clause(
    'from',
    ['from'],
    Slot('from', SlotKind.time, about: 'When it starts, on the film\'s clock.'),
    about:
        'When it starts, in seconds on the film\'s clock (0s when left out).',
  );

  static const _to = Clause(
    'to',
    ['to'],
    Slot('to', SlotKind.time, about: 'When it ends, on the film\'s clock.'),
    about:
        'When it ends, in seconds on the film\'s clock (the end when left out).',
  );

  static final _joinFor = Clause(
    'for',
    const ['for'],
    const Slot(
      'for',
      SlotKind.time,
      about: 'How long the two scenes overlap, in seconds.',
    ),
    about:
        'How long the two scenes overlap: the end of this one and the start '
        'of the next play at once.',
    required: true,
  );

  static final _joinEase = Clause(
    'ease',
    const ['ease'],
    easeSlot,
    about: 'How the hand-over moves (smooth when left out).',
  );

  /// A join's line, `crossfade for 0.8s`, between two scenes of a film.
  static LineForm joinLine(JoinKind k) => LineForm(
    'join:${k.word}',
    [k.word, if (k == JoinKind.iris) 'through'],
    args: [
      if (k.hasWay)
        Slot(
          'way',
          SlotKind.choice,
          about: 'Which way both scenes move.',
          choices: [for (final w in PushWay.values) Choice(w.word, w.about)],
        ),
      if (k == JoinKind.pour)
        const Slot(
          'colours',
          SlotKind.colours,
          optional: true,
          about:
              'The band\'s colours, its leading edge first; left out, the '
              'kit\'s accent.',
        ),
      if (k == JoinKind.iris)
        const Slot(
          'part',
          SlotKind.name,
          about: 'The part of the scene before it opens through, by id.',
        ),
      if (k == JoinKind.wipe)
        Slot(
          'shape',
          SlotKind.choice,
          about: 'The shape that grows.',
          choices: [for (final w in WipeShape.values) Choice(w.word, w.about)],
        ),
    ],
    clauses: [
      if (k == JoinKind.wipe)
        const Clause(
          'from',
          ['from'],
          Slot(
            'from',
            SlotKind.name,
            about: 'A part or words of the scene before.',
          ),
          about:
              'The part or words of the scene before it grows from, by id '
              '(words: from their ✦); left out, the frame\'s middle.',
        ),
      if (k != JoinKind.cut) _joinFor,
      if (k != JoinKind.cut) _joinEase,
    ],
    about:
        'A join: ${k.about}. It goes between two scenes; with none, the next '
        'scene simply starts (a cut).',
    blankBefore: true,
  );

  /// `ground <pattern> <colours…>` for each moving pattern: the gradient
  /// top to bottom, then up to three colours that move, and the pattern's
  /// settings; on the film level also `from` and `to`.
  static List<LineForm> _groundMoves({bool film = false}) => [
    for (final p in GroundPattern.values)
      LineForm(
        'ground-${p.key}',
        ['ground', p.key],
        args: const [
          Slot(
            'colours',
            SlotKind.colours,
            about:
                'The gradient top to bottom (one or two colours), then up to '
                'three that move.',
          ),
        ],
        clauses: [
          const Clause(
            'speed',
            ['speed'],
            Slot('speed', SlotKind.number, about: 'How fast; 1 is its own.'),
            about: 'How fast it moves: 1 (left out) is its own pace.',
          ),
          const Clause(
            'grain',
            ['grain'],
            Slot('grain', SlotKind.percent, about: 'How much film grain.'),
            about: 'Film grain over it, 0% to 100%.',
          ),
          const Clause(
            'beat',
            ['beat'],
            Slot('beat', SlotKind.number, about: 'Beats a minute.'),
            about: 'A soft pulse of the first moving colour on every beat.',
          ),
          const Clause(
            'seed',
            ['seed'],
            Slot('seed', SlotKind.integer, about: 'Which variation.'),
            about: 'Picks its variation (the discs, the folds, the tiles).',
          ),
          if (p.timed)
            const Clause(
              'at',
              ['at'],
              Slot('at', SlotKind.time, about: 'When it blooms.'),
              about:
                  'When it blooms, in seconds on its clock; left out, it '
                  'stays a small orb.',
            ),
          if (p.timed)
            const Clause(
              'for',
              ['for'],
              Slot('for', SlotKind.time, about: 'How long it takes.'),
              about: 'How long it takes to fill the frame (0.9s).',
            ),
          if (film) _from,
          if (film) _to,
        ],
        about: 'A moving ground: ${p.about}.',
        once: !film,
      ),
  ];

  static const _groundImage = LineForm(
    'ground-image',
    ['ground', 'image'],
    args: [
      Slot(
        'image',
        SlotKind.text,
        about: 'The picture, as a path from the app\'s folder.',
      ),
    ],
    about: 'A picture to stand on, filling the frame.',
    once: true,
  );

  // ── Sound (step 5) ───────────────────────────────────────────────────

  static String _clockOf(String clock) =>
      clock == 'film' ? 'the film\'s clock' : 'the scene\'s clock';

  static Clause _soundFrom(String clock) => Clause(
    'from',
    const ['from'],
    Slot(
      'from',
      SlotKind.time,
      about: 'When it starts, on ${_clockOf(clock)}.',
    ),
    about:
        'When it starts, in seconds on ${_clockOf(clock)} (0s when left out).',
  );

  static Clause _soundTo(String clock) => Clause(
    'to',
    const ['to'],
    Slot('to', SlotKind.time, about: 'When it ends, on ${_clockOf(clock)}.'),
    about:
        'When it ends, in seconds on ${_clockOf(clock)} (the end when left '
        'out).',
  );

  static Clause _soundAt(String clock, String what) => Clause(
    'at',
    const ['at'],
    Slot('at', SlotKind.time, about: '$what, on ${_clockOf(clock)}.'),
    about: '$what, in seconds on ${_clockOf(clock)}.',
    required: true,
  );

  static Slot _gainSlot(String about) =>
      Slot('gain', SlotKind.decibels, about: about);

  static Clause _gainClause(String about) =>
      Clause('gain', const ['gain'], _gainSlot(about), about: about);

  static LineForm _gainLine(String about) => LineForm(
    'gain',
    const ['gain'],
    args: [_gainSlot(about)],
    about: about,
    once: true,
  );

  static const _onOff = [Choice('on', 'On.'), Choice('off', 'Off.')];

  /// Music under a film or a scene, on its clock: `music "<file>"`.
  static LineForm _music(String clock) => LineForm(
    'music',
    const ['music'],
    args: const [
      Slot(
        'file',
        SlotKind.text,
        about: 'The audio file, as a path from the app\'s folder.',
      ),
    ],
    clauses: [_soundFrom(clock), _soundTo(clock)],
    about:
        'Music under the ${clock == 'film' ? 'film' : 'scene'}, on '
        '${_clockOf(clock)}: its trim, gain, fades and ducking indented under '
        'it. Kept for sound (step 5): not heard in a render yet.',
    opens: 'music',
    blankBefore: true,
  );

  static final _cueClauses = [
    _gainClause('Its level, in dB from its own (0dB when left out).'),
    const Clause(
      'auto',
      ['auto'],
      Slot(
        'auto',
        SlotKind.name,
        about:
            'What it was suggested from: <layer>.action-<n>, <part>.lift or '
            'join-<n>.',
      ),
      about:
          'A cue BlaqReel suggested, and what from: a layer\'s nth action '
          '(part-0.action-0), a part leaving the glass (part-0.lift) or a '
          'join (join-0). Left out, it was placed by hand.',
    ),
  ];

  /// A sound at a moment, from a file: `cue "<file>" at <time>`.
  static LineForm _cueFile(String clock) => LineForm(
    'cue',
    const ['cue'],
    args: const [
      Slot(
        'file',
        SlotKind.text,
        about: 'The audio file, as a path from the app\'s folder.',
      ),
    ],
    clauses: [_soundAt(clock, 'When it plays'), ..._cueClauses],
    about:
        'A sound at a moment, from a file. Kept for sound (step 5): not '
        'heard in a render yet.',
    group: true,
  );

  /// A built-in sound at a moment: `cue sound <name> at <time>`.
  static LineForm _cueSound(String clock) => LineForm(
    'cue-sound',
    const ['cue', 'sound'],
    args: [
      Slot(
        'sound',
        SlotKind.choice,
        about: 'One of BlaqReel\'s own sounds.',
        choices: [
          for (final name in Sfx.sources.keys)
            Choice(name, 'BlaqReel\'s own $name sound.'),
        ],
      ),
    ],
    clauses: [_soundAt(clock, 'When it plays'), ..._cueClauses],
    about:
        'One of BlaqReel\'s own sounds at a moment. Kept for sound (step 5): '
        'not heard in a render yet.',
    group: true,
  );

  /// A line of voice-over: `voice "<words>" at <time>`.
  static LineForm _voice(String clock) => LineForm(
    'voice',
    const ['voice'],
    args: const [Slot('text', SlotKind.text, about: 'What it says.')],
    clauses: [_soundAt(clock, 'When it starts')],
    about:
        'A line of voice-over: who says it, a recorded take and its captions '
        'indented under it. Kept for sound (step 5): not heard in a render '
        'yet.',
    opens: 'voice',
    blankBefore: true,
  );

  static List<LineForm> _sound(String clock) => [
    _music(clock),
    _cueFile(clock),
    _cueSound(clock),
    _voice(clock),
  ];

  // ── Export (step 6) ──────────────────────────────────────────────────

  static const _export = LineForm(
    'export',
    ['export'],
    about:
        'How the film is exported: its shapes, what comes out, the quality '
        'and the rate, indented under it. The Export button and '
        '`blaq_reel export` make what it lists.',
    opens: 'export',
    once: true,
    blankBefore: true,
  );

  static final _codecSlot = Slot(
    'codec',
    SlotKind.choice,
    about: 'How it is encoded.',
    choices: [for (final c in AlphaCodec.values) Choice(c.word, c.about)],
  );

  // ── Notes (step 7) ───────────────────────────────────────────────────

  static const _by = Clause(
    'by',
    ['by'],
    Slot('by', SlotKind.name, about: 'Who wrote it.'),
    about: 'Who wrote it: a name, bare or in quotes.',
  );

  static const _change = Clause(
    'change',
    ['change'],
    Slot('change', SlotKind.name, about: 'The id of the change it made.'),
    about: 'The id of the change it made, so it can be undone.',
  );

  static LineForm _note(String where) => LineForm(
    'note',
    const ['note'],
    args: const [Slot('text', SlotKind.text, about: 'What it says.')],
    clauses: const [_by],
    about:
        'A note pinned to $where: what it is pinned to, its status, the '
        'change it made and its replies indented under it. The editor '
        'writes these: pin one on the canvas and Claude answers it.',
    opens: 'note',
    blankBefore: true,
  );

  static List<LineForm> get _presetsAndActions => [
    for (final p in Presets.all) presetLine(p),
    _customPreset,
    ..._actions,
  ];

  /// The scene's lines that open a layer over the frame (its words, a
  /// logo, icons, a clock, a curve): each is a text layer, `text-<n>` in
  /// order.
  static const overFrame = {'text', 'logo', 'icon', 'clock', 'curve', 'ribbon'};

  /// Every block, by name.
  static final Map<String, BlockSchema> blocks = {
    for (final b in _build()) b.id: b,
  };

  /// The block called [id].
  static BlockSchema block(String id) => blocks[id]!;

  static List<BlockSchema> _build() => [
    const BlockSchema('root', 'the file', [
      LineForm(
        'scene',
        ['scene'],
        args: [
          Slot(
            'name',
            SlotKind.text,
            about: 'Its name: the files it renders are named after it.',
          ),
          Slot('length', SlotKind.time, about: 'How long it runs.'),
        ],
        about: 'The scene: its name and how long it runs.',
        opens: 'scene',
        once: true,
      ),
      LineForm(
        'film',
        ['film'],
        args: [
          Slot(
            'name',
            SlotKind.text,
            about: 'Its name: the files it renders are named after it.',
          ),
        ],
        about:
            'A film: scenes in order, each on its own clock, the joins '
            'between them, and the film level above them (titles, the '
            'ground, music) on the film\'s own clock.',
        opens: 'film',
        once: true,
      ),
    ]),
    BlockSchema('film', 'the film', [
      const LineForm(
        'size',
        ['size'],
        args: [
          Slot('size', SlotKind.size, about: 'Width × height, in pixels.'),
        ],
        about: 'The frame, in pixels, for every scene: 1080×1920 is 9:16.',
        once: true,
      ),
      const LineForm(
        'fps',
        ['fps'],
        args: [Slot('fps', SlotKind.integer, about: 'Frames per second.')],
        about: 'Frames per second, for every scene.',
        once: true,
      ),
      const LineForm(
        'ground',
        ['ground'],
        args: [
          Slot(
            'colours',
            SlotKind.colours,
            about: 'Top to bottom; none for a see-through render.',
          ),
        ],
        clauses: [_from, _to],
        about:
            'The film\'s ground, behind every scene that has none of its '
            'own, top to bottom, on the film\'s clock.',
      ),
      const LineForm(
        'ground-image',
        ['ground', 'image'],
        args: [
          Slot(
            'image',
            SlotKind.text,
            about: 'The picture, as a path from the app\'s folder.',
          ),
        ],
        clauses: [_from, _to],
        about:
            'A picture for the film\'s ground, filling the frame, behind '
            'every scene that has none of its own.',
      ),
      ..._groundMoves(film: true),
      const LineForm(
        'title',
        ['title'],
        args: [Slot('text', SlotKind.text, about: 'The words.')],
        about:
            'Words over every scene, on the film\'s clock: a title that '
            'stays up across a join.',
        opens: 'text',
        blankBefore: true,
      ),
      ..._sound('film'),
      _export,
      _note('the film'),
      const LineForm(
        'scene',
        ['scene'],
        args: [
          Slot('name', SlotKind.text, about: 'Its name, unique in the film.'),
          Slot('length', SlotKind.time, about: 'How long it runs.'),
        ],
        about:
            'A scene of the film, on its own clock from 0s: its phones, '
            'camera and words.',
        opens: 'scene',
        blankBefore: true,
      ),
      for (final k in JoinKind.values) joinLine(k),
    ]),
    BlockSchema('scene', 'the scene', [
      const LineForm(
        'size',
        ['size'],
        args: [
          Slot('size', SlotKind.size, about: 'Width × height, in pixels.'),
        ],
        about: 'The frame, in pixels: 1080×1920 is 9:16.',
        once: true,
      ),
      const LineForm(
        'fps',
        ['fps'],
        args: [Slot('fps', SlotKind.integer, about: 'Frames per second.')],
        about: 'Frames per second.',
        once: true,
      ),
      const LineForm(
        'ground',
        ['ground'],
        args: [
          Slot(
            'colours',
            SlotKind.colours,
            about: 'Top to bottom; none for a see-through render.',
          ),
        ],
        about:
            'The ground behind the phones, top to bottom. In a film, left '
            'out, the scene stands on the film\'s ground.',
        once: true,
      ),
      _groundImage,
      ..._groundMoves(),
      const LineForm(
        'camera',
        ['camera'],
        about: 'The camera: an orbit about the phone, keyed in time.',
        opens: 'camera',
        once: true,
        blankBefore: true,
      ),
      const LineForm(
        'text',
        ['text'],
        args: [Slot('text', SlotKind.text, about: 'The words.')],
        about: 'Words over the frame, placed from its centre.',
        opens: 'text',
        blankBefore: true,
      ),
      const LineForm(
        'logo',
        ['logo'],
        args: [
          Slot(
            'logo',
            SlotKind.name,
            about: 'One of the kit\'s logos, by name: mark, wordmark.',
          ),
        ],
        about:
            'The app\'s logo over the frame, as words are (size is its '
            'height, colour its colour): one of the kit\'s logos.',
        opens: 'text',
        blankBefore: true,
      ),
      const LineForm(
        'icon',
        ['icon'],
        args: [
          Slot(
            'icons',
            SlotKind.choices,
            about:
                'One of the kit\'s icons by name, or several for a row: '
                'mic users spark.',
          ),
        ],
        about:
            'The app\'s own icons over the frame (the kit\'s icons), as words '
            'are: size is an icon\'s height, colour its colour; several '
            'stand in a row. working turns a ring round one; light lights '
            'them in turn.',
        opens: 'text',
        blankBefore: true,
      ),
      const LineForm(
        'clock',
        ['clock'],
        about:
            'A clock face over the frame, as words are: size is its width, '
            'colour its colour. run races its hands round.',
        opens: 'text',
        blankBefore: true,
      ),
      const LineForm(
        'ribbon',
        ['ribbon'],
        about:
            'A thick ribbon of the accent weaving through the frame behind '
            'the words, as words are placed (size is its thickness). into '
            'straightens it onto a part.',
        opens: 'text',
        blankBefore: true,
      ),
      const LineForm(
        'curve',
        ['curve'],
        args: [
          Slot(
            'labels',
            SlotKind.text,
            about: 'The points\' labels, split by |: "Spend|Say it|Done".',
          ),
        ],
        about:
            'A thick line rising across the frame through a point a label, '
            'as words are: size is the labels\' size, colour theirs; the '
            'line is in the accent. draw draws it.',
        opens: 'text',
        blankBefore: true,
      ),
      const LineForm(
        'phone',
        ['phone'],
        args: [
          Slot('screen', SlotKind.name, about: 'The kit\'s screen it shows.'),
        ],
        about:
            'A phone, with one of the app\'s screens live on it. A scene '
            'can hold several, back to front.',
        opens: 'phone',
        blankBefore: true,
      ),
      ..._sound('scene'),
      _export,
      _note('the scene'),
    ]),
    BlockSchema('camera', 'the camera', [
      _keyLine(
        Prop.camera,
        about: 'A camera key: where the camera is at this time.',
      ),
      LineForm(
        'into',
        const ['into'],
        args: const [_screenTarget],
        clauses: [
          _at,
          _for,
          Clause(
            'to',
            const ['to'],
            Slot(
              'to',
              SlotKind.choice,
              about: 'How the screen takes the frame once in.',
              choices: [
                for (final f in ScreenFit.values) Choice(f.key, f.about),
              ],
            ),
            about:
                'How the screen takes the frame once in: fill (left out) or '
                'fit.',
          ),
          _ease,
        ],
        about:
            'The camera goes into the first phone\'s screen until the screen '
            'is the frame, and the phone\'s body is gone: the film goes on in '
            'the app itself. Its keys wait while it is in. Into a part (by '
            'its id), it faces the part until it fills the frame: cut there, '
            'and come out of a part in the next scene, for a match cut.',
      ),
      LineForm(
        'out',
        const ['out', 'of'],
        args: const [_screenTarget],
        clauses: [_at, _for, _ease],
        about:
            'The camera comes back out of the screen (or a part) to its own '
            'keys, the phone\'s body coming back round the screen.',
      ),
      LineForm(
        'dolly',
        const ['dolly', 'to'],
        args: const [
          Slot('fov', SlotKind.angle, about: 'The field of view it ends at.'),
        ],
        clauses: [_at, _for, _ease],
        about:
            'A dolly zoom: the lens goes to this field of view while the '
            'camera moves so what it looks at keeps its size. Wider moves in '
            'and stretches the world behind; narrower moves out and '
            'flattens it. Once a film, at most.',
      ),
      LineForm(
        'follow',
        const ['follow'],
        args: const [
          Slot('part', SlotKind.name, about: 'The part followed, by its id.'),
        ],
        clauses: [
          _at,
          const Clause(
            'until',
            ['until'],
            Slot('until', SlotKind.time, about: 'When it lets go.'),
            about: 'When the camera lets go of it; left out, the end.',
          ),
        ],
        about:
            'The camera\'s aim follows a part as it moves, coming onto it '
            'over 0.4s and off it as smoothly.',
      ),
      LineForm(
        'focus-on',
        const ['focus', 'on'],
        args: const [
          Slot(
            'on',
            SlotKind.name,
            about: 'The layer to focus on: phone, part-0, text-1.',
          ),
        ],
        clauses: [
          _at,
          _forOptional('How long the focus takes to get there (0.6s).'),
          const Clause(
            'blur',
            ['blur'],
            Slot('blur', SlotKind.number, about: 'How soft.'),
            about:
                'How soft what is out of focus gets: the blur, in the '
                'frame\'s points, of something half a phone from the focal '
                'plane (10); twice that at most.',
          ),
          _ease,
        ],
        about:
            'The lens focuses on a layer: what is nearer or further goes '
            'soft by how far it is from it. A later focus line racks to '
            'another layer.',
      ),
      LineForm(
        'focus-off',
        const ['focus', 'off'],
        clauses: [
          _at,
          _forOptional('How long everything takes to come sharp (0.6s).'),
          _ease,
        ],
        about: 'The lens lets go: everything comes sharp.',
      ),
    ]),
    BlockSchema('phone', 'the phone', [
      const LineForm(
        'id',
        ['id'],
        args: [Slot('id', SlotKind.name, about: 'Its id within the scene.')],
        about:
            'Its id, written only when it is not phone (the first) or '
            'phone-<n> (the ones after it).',
        once: true,
      ),
      _name,
      _hidden,
      LineForm(
        'focus',
        const ['focus'],
        args: [
          Slot(
            'focus',
            SlotKind.choice,
            about: 'What the rest of the screen does while parts are lifted.',
            choices: [
              for (final f in ScreenFocus.values) Choice(f.key, f.about),
            ],
          ),
        ],
        about: 'What the rest of the screen does while parts are lifted.',
        once: true,
      ),
      LineForm(
        'frame',
        const ['frame'],
        args: [
          Slot(
            'frame',
            SlotKind.choice,
            about: 'Whether the phone\'s body is drawn round its screen.',
            choices: const [
              Choice('phone', 'the phone\'s body round the screen'),
              Choice('none', 'the screen alone, with no phone round it'),
            ],
          ),
        ],
        about:
            'The phone\'s body: phone (left out), or none for its screen '
            'alone, with a soft shadow under it.',
        once: true,
      ),
      LineForm(
        'fan',
        const ['fan'],
        clauses: [
          _at,
          _forOptional('How long, out and back (1.6s).'),
          const Clause(
            'spread',
            ['spread'],
            Slot('spread', SlotKind.angle, about: 'How wide the hand is.'),
            about: 'How wide the hand opens, across all its parts (24°).',
          ),
        ],
        about:
            'Its parts rise and fan out in depth like a hand of cards, a '
            'little after one another, then settle back.',
      ),
      LineForm(
        'deal',
        const ['deal', 'in'],
        clauses: [
          _at,
          _forOptional('How long each part takes to land (0.6s).'),
          const Clause(
            'each',
            ['each'],
            Slot('each', SlotKind.time, about: 'Time between parts.'),
            about: 'The time between one part landing and the next (0.18s).',
          ),
        ],
        about:
            'Its parts arrive from above the glass and land in their slots '
            'one after another, as a feed fills.',
      ),
      LineForm(
        'explode',
        const ['explode'],
        clauses: [
          _at,
          _forOptional('How long, apart and back (1.6s).'),
          const Clause(
            'depth',
            ['depth'],
            Slot('depth', SlotKind.number, about: 'Points between layers.'),
            about: 'How far apart the layers stand, in points (90).',
          ),
        ],
        about:
            'An exploded view: its parts separate into depth, each a layer '
            'above the last, then come back together. Turn the phone to '
            'show it.',
      ),
      LineForm(
        'wipe-in',
        const ['wipe', 'in'],
        clauses: [
          const Clause(
            'from',
            ['from'],
            Slot(
              'from',
              SlotKind.choice,
              about: 'The side the edge starts from.',
              choices: [
                Choice('left', 'the edge moves from the left'),
                Choice('right', 'the edge moves from the right'),
              ],
            ),
            about: 'The side the edge starts from: left (left out) or right.',
          ),
          _at,
          _forOptional('How long the edge takes to cross (1.2s).'),
        ],
        about:
            'Its screen is wiped in across from one side, behind a lit edge: '
            'over a phone showing the screen before, before and after.',
        once: true,
      ),
      LineForm(
        'wireframe',
        const ['wireframe'],
        clauses: [
          _at,
          _forOptional('How long it takes (0.8s).'),
          const Clause(
            'until',
            ['until'],
            Slot('until', SlotKind.time, about: 'When the screen comes back.'),
            about: 'When the screen comes back; left out, never.',
          ),
        ],
        about:
            'Its screen dissolves into glowing outlines of its own shapes, a '
            'blueprint on dark, and comes back from until.',
        once: true,
      ),
      LineForm(
        'carousel',
        const ['carousel'],
        clauses: [
          _at,
          _forOptional('How long one turn takes (4s).'),
          const Clause(
            'radius',
            ['radius'],
            Slot('radius', SlotKind.number, about: 'The ring\'s radius.'),
            about: 'How far round the phone the ring runs, in points (300).',
          ),
        ],
        about:
            'Its parts leave their slots and circle round the phone on a '
            'tilted ring once, passing behind it, then settle back: the '
            'things it brings together.',
      ),
      LineForm(
        'touches',
        const ['touches'],
        args: [
          Slot(
            'touches',
            SlotKind.choice,
            about: 'How a press shows on this screen.',
            choices: [
              for (final s in TouchStyle.values) Choice(s.key, s.about),
            ],
          ),
        ],
        clauses: const [
          Clause(
            'colour',
            ['colour'],
            Slot('colour', SlotKind.colour, about: 'The mark\'s colour.'),
            about: 'The mark\'s colour; left out, ink.',
          ),
          Clause(
            'label',
            ['label'],
            Slot('label', SlotKind.text, about: 'The words on the pointer.'),
            about:
                'With cursor, a small label the pointer carries, so every '
                'press reads as the viewer\'s own: "You".',
          ),
        ],
        about:
            'The mark drawn where a tap, a touch or a seam presses: press '
            '(left out), fingertip, ripple or none.',
        once: true,
      ),
      _keyLine(Prop.layer),
      ..._presetsAndActions,
      const LineForm(
        'part',
        ['part'],
        args: [
          Slot(
            'type',
            SlotKind.name,
            about: 'The widget\'s type, as the screen builds it.',
          ),
          Slot(
            'match',
            SlotKind.ordinal,
            optional: true,
            about: 'Which match of that type, counting from #1.',
          ),
        ],
        about: 'A part of the screen, detached: it lifts off the glass.',
        opens: 'part',
        blankBefore: true,
      ),
    ]),
    BlockSchema('part', 'a part', [
      _id,
      _name,
      LineForm(
        'kind',
        const ['kind'],
        args: [
          Slot(
            'kind',
            SlotKind.choice,
            about: 'What kind of widget it is; it picks the default look.',
            choices: [for (final k in PartKind.values) Choice(k.key, k.about)],
          ),
        ],
        about: 'What kind of widget it is, which picks what it leaves.',
        once: true,
      ),
      const LineForm(
        'morph',
        ['morph'],
        args: [
          Slot(
            'morph',
            SlotKind.name,
            about: 'The name it shares with its partner in the next scene.',
          ),
        ],
        about:
            'A morph: across the join into the next scene, this part flies '
            'and resizes from its spot here to the spot of the part there '
            'with the same morph name, while the rest of the join plays.',
        once: true,
      ),
      _hidden,
      const LineForm(
        'lift',
        ['lift', 'at'],
        args: [Slot('lift', SlotKind.time, about: 'When it leaves the glass.')],
        about: 'When it leaves the glass.',
        once: true,
      ),
      const LineForm(
        'becomes',
        ['becomes'],
        args: [
          Slot(
            'into',
            SlotKind.name,
            about: 'The part it becomes, by its id: part-1.',
          ),
        ],
        clauses: [
          Clause(
            'at',
            ['at'],
            Slot('at', SlotKind.time, about: 'When it starts, in seconds.'),
            about: 'When it starts, in seconds.',
            required: true,
          ),
          Clause(
            'for',
            ['for'],
            Slot('for', SlotKind.time, about: 'How long it takes (0.8s).'),
            about: 'How long it takes (0.8s).',
          ),
          Clause(
            'as',
            ['as'],
            Slot(
              'as',
              SlotKind.choice,
              about: 'How it becomes the other.',
              choices: [
                Choice('morph', 'it flies onto the other, changing shape'),
                Choice('flip', 'it turns over, the other on its back'),
                Choice('drag', 'the pointer grabs it and carries it there'),
              ],
            ),
            about: 'How: morph (left out), flip or drag.',
          ),
        ],
        about:
            'The part becomes another part of the scene: it flies onto that '
            'part\'s place and takes its size as the two crossfade. Several '
            'parts becoming one fold into it, like rows into their total. '
            'As flip, it turns over where it is and the other is on its '
            'back. A part of another phone: it travels there (a hand-off).',
        once: true,
      ),
      const LineForm(
        'copies',
        ['copies'],
        args: [Slot('count', SlotKind.integer, about: 'How many copies.')],
        clauses: [
          Clause(
            'at',
            ['at'],
            Slot('at', SlotKind.time, about: 'When the first arrives.'),
            about: 'When the first copy arrives, in seconds.',
            required: true,
          ),
          Clause(
            'for',
            ['for'],
            Slot('for', SlotKind.time, about: 'By when the last has.'),
            about: 'How long until the last has arrived (1.2s).',
          ),
          Clause(
            'seed',
            ['seed'],
            Slot('seed', SlotKind.integer, about: 'Another scatter.'),
            about: 'Another scatter of the copies (7).',
          ),
        ],
        about:
            'The part copies itself: copies pop in one after another, '
            'scattered through the frame and its depth, until they are a '
            'wall. Many of one thing, made visible.',
        once: true,
      ),
      LineForm(
        'step-in',
        const ['step', 'in'],
        clauses: [
          Clause(
            'from',
            const ['from'],
            Slot(
              'from',
              SlotKind.choice,
              about: 'The frame\'s edge it comes from.',
              choices: [
                for (final side in StepSide.values)
                  Choice(side.key, side.about),
              ],
            ),
            about:
                'The frame\'s edge it comes from: top (left out), bottom, '
                'left or right.',
          ),
          _at,
          _forOptional('How long it takes to arrive (0.6s).'),
          const Clause(
            'until',
            ['until'],
            Slot('until', SlotKind.time, about: 'When it goes back.'),
            about: 'When it goes back the way it came; left out, never.',
          ),
        ],
        about:
            'The part steps in over its screen: it waits off the frame\'s '
            'edge and arrives in its slot, standing a little over the '
            'screen, as an alert or a suggestion arrives. On a hidden phone '
            'laid over another, it steps in over that phone\'s screen.',
        once: true,
      ),
      LineForm(
        'converge',
        const ['converge', 'on'],
        args: const [
          Slot('target', SlotKind.name, about: 'The hub, a part: part-0.'),
        ],
        clauses: [_at, _forOptional('How long it takes to settle (0.8s).')],
        about:
            'The part converges on a hub (another part of the scene): it '
            'waits off the frame beyond the hub and flies in to settle in a '
            'ring round it, smaller, each part converging on the same hub '
            'in its own place round it. Everything in one place.',
        once: true,
      ),
      LineForm(
        'flows-into',
        const ['flows', 'into'],
        args: const [
          Slot('target', SlotKind.name, about: 'Words or a logo: text-0.'),
        ],
        clauses: [_at, _forOptional('How long it takes (0.8s).')],
        about:
            'The part flows into a layer over the frame (the app\'s mark, '
            'words) along a dashed line, shrinking into it and gone: what '
            'goes into the app.',
        once: true,
      ),
      LineForm(
        'flows-out',
        const ['flows', 'out', 'of'],
        args: const [
          Slot('target', SlotKind.name, about: 'Words or a logo: text-0.'),
        ],
        clauses: [_at, _forOptional('How long it takes (0.8s).')],
        about:
            'The part flows out of a layer over the frame to its own place '
            'along a dashed line, growing out of it: what comes out of the '
            'app.',
        once: true,
      ),
      LineForm(
        'label',
        const ['label'],
        args: const [
          Slot('text', SlotKind.text, about: 'The words on the label.'),
        ],
        clauses: [_at, _place],
        about:
            'A small label pops onto the part and moves with it from then '
            'on, naming it: above it (left out), below, left or right.',
        once: true,
      ),
      LineForm(
        'alone',
        const ['alone'],
        clauses: [
          _at,
          const Clause(
            'for',
            ['for'],
            Slot('for', SlotKind.time, about: 'How long the rest takes to go.'),
            about: 'How long the rest of the phone takes to go (0.6s).',
          ),
          const Clause(
            'until',
            ['until'],
            Slot('until', SlotKind.time, about: 'When the rest comes back.'),
            about:
                'When the rest of the phone starts to come back round it; left '
                'out, never.',
          ),
          const Clause(
            'place',
            ['place'],
            Slot(
              'place',
              SlotKind.choice,
              about: 'Where the part goes as the rest leaves.',
              choices: [
                Choice('slot', 'it stays where it is'),
                Choice('centre', 'it glides to the middle of the screen'),
              ],
            ),
            about:
                'Where it goes as the rest leaves: slot (left out) or centre.',
          ),
        ],
        about:
            'The part goes on alone: everything else of its phone (the body, '
            'the screen, its other parts) fades, and the part stays.',
        once: true,
      ),
      LineForm(
        'leave',
        const ['leave'],
        args: [
          Slot(
            'leave',
            SlotKind.choice,
            about: 'What it leaves in its slot as it lifts.',
            choices: [for (final l in LeaveBehind.values) leaveChoice(l)],
          ),
        ],
        about:
            'What it leaves in its slot as it lifts. Left out, its kind\'s '
            'default: rows and cards a ghost, buttons, text and fields the '
            'original, photos a gap.',
        once: true,
      ),
      const LineForm(
        'shadow',
        ['shadow'],
        args: [
          Slot('shadow', SlotKind.percent, about: 'How dark, 0% for none.'),
        ],
        about: 'How dark its shadow on the screen gets (18% when left out).',
        once: true,
      ),
      const LineForm(
        'ghost',
        ['ghost'],
        args: [
          Slot('opacity', SlotKind.percent, about: 'How much of it shows.'),
        ],
        clauses: [
          Clause(
            'blur',
            ['blur'],
            Slot('blur', SlotKind.number, about: 'How soft, as a sigma.'),
            about: 'How soft the ghost is, as a blur\'s sigma in points.',
          ),
          Clause(
            'saturation',
            ['saturation'],
            Slot('saturation', SlotKind.percent, about: 'How much colour.'),
            about: 'How much colour it keeps: 0% is grey.',
          ),
          Clause(
            'patch',
            ['patch'],
            Slot('patch', SlotKind.colour, about: 'The patch\'s colour.'),
            about:
                'The colour of the patch under it; left out, read off the '
                'screen beside the part.',
          ),
        ],
        about:
            'How a ghost looks: how much shows (30%), how soft (9: nothing '
            'in it can be read), how much colour it keeps (10%).',
        once: true,
      ),
      _keyLine(
        partProps,
        about:
            'A keyframe. With move, a key of its path: where the part is at '
            'this time, x and y from its slot and z above the glass, in '
            'points. Without, its turns, scale and look.',
        extra: [
          _vector(
            'move',
            'Where it is: x right, y down from its slot, z above the glass.',
          ),
          _vector(
            'bend',
            'A smooth bend: the path leaves along this handle and arrives '
                'along its opposite.',
          ),
          _vector('in', 'The handle the path arrives along.'),
          _vector('out', 'The handle the path leaves along.'),
        ],
      ),
      ..._presetsAndActions,
    ]),
    BlockSchema('text', 'words over the frame', [
      _id,
      _name,
      LineForm(
        'appear',
        const ['appear'],
        args: [
          Slot(
            'appear',
            SlotKind.choice,
            about: 'How a logo arrives.',
            choices: [
              for (final a in LogoAppear.values) Choice(a.key, a.about),
            ],
          ),
          const Slot(
            'from',
            SlotKind.name,
            optional: true,
            about: 'With from, the layer it grows out of: text-0, part-0.',
          ),
        ],
        clauses: [
          const Clause(
            'at',
            ['at'],
            Slot('at', SlotKind.time, about: 'When it arrives.'),
            about: 'When it arrives; left out, when it comes on.',
          ),
        ],
        about:
            'How a logo arrives: bloom (a soft light opens behind it), echo '
            '(copies of it spread outward), pieces (its quarters fly in from '
            'the edges and close).',
        once: true,
      ),
      const LineForm(
        'push',
        ['push'],
        args: [
          Slot('push', SlotKind.number, about: 'Points the phones move down.'),
        ],
        about:
            'While the words show, the scene\'s phones move down this many '
            'points (up, negative) to make room, easing there as the words '
            'come on and back as they go: words and product as one '
            'composition.',
        once: true,
      ),
      const LineForm(
        'behind',
        ['behind'],
        about:
            'Drawn behind the phone and its parts, over the ground: a huge, '
            'soft word the app stands in front of.',
        once: true,
      ),
      const LineForm(
        'size',
        ['size'],
        args: [Slot('size', SlotKind.number, about: 'The type size.')],
        about: 'The type size, in the frame\'s points (44 when left out).',
        once: true,
      ),
      const LineForm(
        'weight',
        ['weight'],
        args: [Slot('weight', SlotKind.integer, about: '100 to 900.')],
        about: 'The weight, 100 to 900 (800 when left out).',
        once: true,
      ),
      const LineForm(
        'font',
        ['font'],
        args: [
          Slot(
            'font',
            SlotKind.name,
            about:
                'headline or body (the app\'s own faces), or a font '
                'family by name.',
            choices: [
              Choice(
                'headline',
                'The app\'s face for headlines: the kit\'s type. What '
                    'words have when left out.',
              ),
              Choice('body', 'The app\'s face for body copy: the kit\'s type.'),
            ],
          ),
        ],
        about:
            'The face: headline (when left out) or body, the app\'s own '
            'faces from its kit, or a font family by name, in quotes.',
        once: true,
      ),
      const LineForm(
        'colour',
        ['colour'],
        args: [Slot('colour', SlotKind.colour, about: 'The colour.')],
        about: 'The colour of the words (#111114 when left out).',
        once: true,
      ),
      const LineForm(
        'shows',
        ['shows'],
        clauses: [
          Clause(
            'from',
            ['from'],
            Slot('from', SlotKind.time, about: 'When it comes on.'),
            about: 'When it comes on.',
            required: true,
          ),
          Clause(
            'to',
            ['to'],
            Slot('to', SlotKind.time, about: 'When it goes off.'),
            about: 'When it goes off; left out, at the end.',
          ),
        ],
        about: 'When the words are on screen (all along when left out).',
        once: true,
      ),
      LineForm(
        'reveal',
        const ['reveal'],
        args: [
          Slot(
            'reveal',
            SlotKind.choice,
            about: 'How the words arrive.',
            choices: [
              for (final r in WordReveal.values) Choice(r.key, r.about),
            ],
          ),
        ],
        clauses: const [
          Clause(
            'at',
            ['at'],
            Slot('at', SlotKind.time, about: 'When it starts.'),
            about: 'When it starts; left out, when the words come on.',
          ),
          Clause(
            'each',
            ['each'],
            Slot('each', SlotKind.time, about: 'The time between units.'),
            about:
                'The time between one word (or letter, or key) and the next; '
                'left out, the reveal\'s own.',
          ),
        ],
        about:
            'How the words arrive: a word or a letter at a time, typed, '
            'risen from a mask, lit as spoken, dropped, or turned in 3D.',
        once: true,
      ),
      const LineForm(
        'accent',
        ['accent'],
        args: [Slot('accent', SlotKind.colour, about: 'The accent colour.')],
        clauses: [
          Clause(
            'to',
            ['to'],
            Slot('to', SlotKind.colour, about: 'The gradient\'s other end.'),
            about: 'A second colour: a gradient across the accent words.',
          ),
        ],
        about:
            'The colour of the words in {braces} (the kit\'s accent when left '
            'out); with to, a gradient across them.',
        once: true,
      ),
      LineForm(
        'emphasis',
        const ['emphasis'],
        args: [
          Slot(
            'emphasis',
            SlotKind.choice,
            about: 'What marks the accent words.',
            choices: [
              for (final e in WordEmphasis.values) Choice(e.key, e.about),
            ],
          ),
        ],
        clauses: const [
          Clause(
            'at',
            ['at'],
            Slot('at', SlotKind.time, about: 'When it plays.'),
            about: 'When it plays; left out, once the accent words are in.',
          ),
        ],
        about:
            'What marks the words in {braces}: a box behind them, a drawn '
            'underline, a glow or a sheen.',
        once: true,
      ),
      const LineForm(
        'swap',
        ['swap'],
        clauses: [
          Clause(
            'each',
            ['each'],
            Slot('each', SlotKind.time, about: 'How long each word stays.'),
            about: 'How long each word of a {A|B|C} slot stays.',
            required: true,
          ),
          Clause(
            'at',
            ['at'],
            Slot('at', SlotKind.time, about: 'When the first swap happens.'),
            about:
                'When the first swap happens; left out, one each after the '
                'words are in.',
          ),
          Clause(
            'then',
            ['then'],
            Slot(
              'then',
              SlotKind.choice,
              about: 'What happens after the last word.',
              choices: [
                Choice('loop', 'round the words again'),
                Choice('stay', 'the last word stays'),
              ],
            ),
            about:
                'After the last word: loop (left out) round them again, or '
                'stay on it.',
          ),
        ],
        about: 'How the words in a {A|B|C} slot swap in place.',
        once: true,
      ),
      LineForm(
        'stretch',
        const ['stretch'],
        args: const [
          Slot('letter', SlotKind.text, about: 'The letter that repeats.'),
        ],
        clauses: [
          const Clause(
            'to',
            ['to'],
            Slot('to', SlotKind.integer, about: 'How many of it at the end.'),
            about: 'How many of the letter there are once stretched.',
            required: true,
          ),
          const Clause(
            'at',
            ['at'],
            Slot('at', SlotKind.time, about: 'When it starts.'),
            about: 'When it starts; left out, once the words are in.',
          ),
          _forOptional('How long it takes (0.8s).'),
        ],
        about:
            'One letter repeats and its word grows longer, the line gliding '
            'wider round it: a joke in the type ("So many" to "Soooooo '
            'many"). Its first place in the words is the one that repeats.',
        once: true,
      ),
      LineForm(
        'callout',
        const ['callout'],
        args: const [
          Slot(
            'target',
            SlotKind.name,
            about: 'The layer the line points at, by id: part-0, phone.',
          ),
        ],
        clauses: [_at, _forOptional('How long the line takes to draw (0.5s).')],
        about:
            'A thin dashed line draws from the words to the layer they name '
            '(a part, a phone, other words), a dot at its end, and both '
            'hold together: a claim linked to its proof.',
        once: true,
      ),
      LineForm(
        'working',
        const ['working'],
        clauses: [_at, _for],
        about:
            'On an icon: an arc of the accent turns round it on a faint '
            'ring, a loader at work, fading in and out.',
        once: true,
      ),
      LineForm(
        'light',
        const ['light'],
        clauses: [
          _at,
          const Clause(
            'each',
            ['each'],
            Slot('each', SlotKind.time, about: 'Time between icons.'),
            about: 'The time between one icon lighting and the next.',
            required: true,
          ),
        ],
        about:
            'On a row of icons: they sit dim, and each lights in the accent '
            'in turn (with a small pop), going back to its own colour as '
            'the next lights; the last stays lit.',
        once: true,
      ),
      LineForm(
        'run',
        const ['run'],
        clauses: [
          _at,
          _for,
          const Clause(
            'turns',
            ['turns'],
            Slot('turns', SlotKind.number, about: 'Turns of the minute hand.'),
            about: 'How many times the minute hand goes round (12).',
          ),
        ],
        about:
            'On a clock: its hands race round, easing in and out, while a '
            'ring of the accent fills round it: time passing.',
        once: true,
      ),
      LineForm(
        'into',
        const ['into'],
        args: const [Slot('target', SlotKind.name, about: 'The part: part-0.')],
        clauses: [_at, _forOptional('How long it takes (0.8s).')],
        about:
            'On a ribbon: it straightens and narrows onto the part, which '
            'takes over from it (a progress bar).',
        once: true,
      ),
      LineForm(
        'dock',
        const ['dock', 'into'],
        args: const [Slot('target', SlotKind.name, about: 'The part: part-0.')],
        clauses: [_at, _forOptional('How long it takes (0.8s).')],
        about:
            'On a logo: it flies and shrinks onto the part (the app\'s own '
            'mark or logotype on its screen), and fades as the part takes '
            'over.',
        once: true,
      ),
      LineForm(
        'draw',
        const ['draw'],
        clauses: [_at, _for],
        about:
            'On a curve: the line draws itself across the frame, a point and '
            'its label popping on as it reaches each.',
        once: true,
      ),
      _hidden,
      _keyLine(Prop.layer),
      ..._presetsAndActions,
    ]),
    BlockSchema('music', 'music', [
      LineForm(
        'trim',
        const ['trim'],
        args: const [
          Slot(
            'in',
            SlotKind.time,
            about: 'Where in the file it starts playing.',
          ),
        ],
        clauses: const [
          Clause(
            'out',
            ['to'],
            Slot('out', SlotKind.time, about: 'Where in the file it stops.'),
            about: 'Where in the file it stops (its end when left out).',
          ),
        ],
        about:
            'The part of the file that plays: from this far into it, to '
            'that far (0s to its end when left out).',
        once: true,
      ),
      _gainLine(
        'Its level, in dB (${fmtNum(MusicClip.defaultGain)}dB when left out).',
      ),
      LineForm(
        'fade-in',
        const ['fade', 'in'],
        args: const [
          Slot('fade-in', SlotKind.time, about: 'How long it fades in.'),
        ],
        about:
            'How long it fades in (${MusicClip.defaultFadeIn}s when left '
            'out).',
        once: true,
      ),
      LineForm(
        'fade-out',
        const ['fade', 'out'],
        args: const [
          Slot('fade-out', SlotKind.time, about: 'How long it fades out.'),
        ],
        about:
            'How long it fades out (${fmtNum(MusicClip.defaultFadeOut)}s when '
            'left out).',
        once: true,
      ),
      const LineForm(
        'duck',
        ['duck'],
        args: [
          Slot(
            'duck',
            SlotKind.choice,
            about: 'Whether it dips under voice-over.',
            choices: _onOff,
          ),
        ],
        about: 'Whether it dips under voice-over (on when left out).',
        once: true,
      ),
    ]),
    BlockSchema('voice', 'a line of voice-over', [
      const LineForm(
        'by',
        ['by'],
        args: [
          Slot(
            'voice',
            SlotKind.name,
            about: 'Who says it: <provider>:<voice>.',
            choices: [
              Choice('kokoro:af_heart', 'Kokoro, Heart (when left out).'),
              Choice('kokoro:af_bella', 'Kokoro, Bella.'),
              Choice('kokoro:af_nicole', 'Kokoro, Nicole.'),
              Choice('kokoro:am_michael', 'Kokoro, Michael.'),
              Choice('kokoro:bf_emma', 'Kokoro, Emma.'),
              Choice('kokoro:bm_george', 'Kokoro, George.'),
            ],
          ),
        ],
        about:
            'Who says it: a provider and its voice, like kokoro:af_heart '
            '(${VoiceClip.defaultVoice} when left out).',
        once: true,
      ),
      const LineForm(
        'take',
        ['take'],
        args: [
          Slot(
            'take',
            SlotKind.text,
            about: 'The recording, as a path from the app\'s folder.',
          ),
        ],
        about: 'A recording of the line, played instead of voicing it.',
        once: true,
      ),
      _gainLine('Its level, in dB (0dB when left out).'),
      const LineForm(
        'captions',
        ['captions'],
        args: [
          Slot(
            'captions',
            SlotKind.choice,
            about: 'Whether its words show as captions.',
            choices: _onOff,
          ),
        ],
        about: 'Whether its words show as captions (on when left out).',
        once: true,
      ),
    ]),
    BlockSchema('export', 'the export', [
      LineForm(
        'quality',
        const ['quality'],
        args: [
          Slot(
            'quality',
            SlotKind.choice,
            about: 'How good.',
            choices: [
              for (final q in ExportQuality.values) Choice(q.word, q.about),
            ],
          ),
        ],
        about: 'How good: draft, or final (when left out).',
        once: true,
      ),
      const LineForm(
        'fps',
        ['fps'],
        args: [Slot('fps', SlotKind.integer, about: 'Frames per second.')],
        about: 'Frames per second of the export (the film\'s when left out).',
        once: true,
      ),
      const LineForm(
        'motion-blur',
        ['motion', 'blur'],
        clauses: [
          Clause(
            'shutter',
            ['shutter'],
            Slot('shutter', SlotKind.angle, about: 'Degrees of a frame.'),
            about:
                'How long the shutter is open, in degrees of a frame (180°: '
                'half the frame, as film cameras shoot).',
          ),
          Clause(
            'samples',
            ['samples'],
            Slot('samples', SlotKind.integer, about: 'Drawings a frame.'),
            about:
                'The fewest drawings a frame is averaged from (8); fast '
                'moves get more by themselves.',
          ),
        ],
        about:
            'Real motion blur in the final render: each frame is drawn '
            'across the open shutter and averaged, so what moves smears by '
            'as far as it moved: at least samples times, and where things '
            'move fast as often as keeps them a few pixels apart (64 at '
            'most). A draft has none.',
        once: true,
      ),
      LineForm(
        'format',
        const ['format'],
        args: [
          Slot(
            'aspect',
            SlotKind.aspect,
            about: 'The frame\'s shape, width to height.',
            choices: [
              for (final a in ExportAspect.values)
                Choice(a.word, '${a.about}: ${a.width}×${a.height}.'),
            ],
          ),
        ],
        clauses: const [
          Clause(
            'size',
            ['size'],
            Slot('size', SlotKind.size, about: 'Width × height, in pixels.'),
            about: 'The frame in pixels (the shape\'s own when left out).',
          ),
        ],
        about:
            'A shape to export in, with nudges to each scene\'s framing in it '
            'indented under it. With none, the film\'s own frame.',
        opens: 'format',
      ),
      LineForm(
        'output-film',
        const ['output', 'film'],
        about: '${OutputKind.film.about}.',
        once: true,
      ),
      LineForm(
        'output-clips',
        const ['output', 'clips'],
        clauses: const [
          Clause(
            'handles',
            ['handles'],
            Slot('handles', SlotKind.time, about: 'How much film either side.'),
            about:
                'How much film each clip keeps either side of its scene '
                '(1s when left out).',
          ),
        ],
        about: '${OutputKind.clips.about}.',
        once: true,
      ),
      LineForm(
        'output-alpha',
        const ['output', 'alpha'],
        args: [_codecSlot],
        about: '${OutputKind.alpha.about}: ProRes 4444 or WebM.',
      ),
      LineForm(
        'output-layers',
        const ['output', 'layers'],
        args: [
          Slot(
            'layers',
            SlotKind.choices,
            about: 'Which layers.',
            choices: [
              for (final l in ExportLayer.values) Choice(l.word, l.about),
            ],
          ),
        ],
        clauses: [
          Clause(
            'as',
            const ['as'],
            _codecSlot,
            about: 'How each is encoded (prores when left out).',
          ),
          const Clause(
            'scene',
            ['scene'],
            Slot('scene', SlotKind.name, about: 'The scene, by name.'),
            about:
                'Only this scene, over its clip\'s frames, handles and all '
                '(the whole film when left out).',
          ),
        ],
        about: '${OutputKind.layers.about}.',
        once: true,
      ),
    ]),
    BlockSchema('format', 'a shape to export in', [
      const LineForm(
        'scene',
        ['scene'],
        args: [Slot('scene', SlotKind.name, about: 'The scene, by name.')],
        clauses: [
          Clause(
            'x',
            ['x'],
            Slot('x', SlotKind.number, about: 'Right, in points.'),
            about: 'How far right, in this frame\'s points (half its pixels).',
          ),
          Clause(
            'y',
            ['y'],
            Slot('y', SlotKind.number, about: 'Down, in points.'),
            about: 'How far down, in this frame\'s points (half its pixels).',
          ),
          Clause(
            'scale',
            ['scale'],
            Slot('scale', SlotKind.percent, about: 'How much bigger.'),
            about: 'How much bigger (100% when left out).',
          ),
        ],
        about: 'A nudge to one scene\'s framing in this shape.',
      ),
    ]),
    BlockSchema('note', 'a note', [
      _id,
      LineForm(
        'on',
        const ['on'],
        args: const [
          Slot('layer', SlotKind.name, about: 'The layer, by its id.'),
        ],
        clauses: const [
          Clause(
            'at',
            ['at'],
            Slot('at', SlotKind.time, about: 'When.'),
            about: 'When, in seconds on its clock (all along when left out).',
          ),
        ],
        about:
            'Pinned to a layer, by its id (part-0, text-1, title-0, phone, '
            'camera), maybe at a moment.',
        once: true,
      ),
      const LineForm(
        'box',
        ['box'],
        args: [
          Slot(
            'x',
            SlotKind.number,
            about: 'Its left, in the frame\'s pixels.',
          ),
          Slot('y', SlotKind.number, about: 'Its top, in the frame\'s pixels.'),
          Slot('w', SlotKind.number, about: 'Its width, in pixels.'),
          Slot('h', SlotKind.number, about: 'Its height, in pixels.'),
        ],
        clauses: [
          Clause(
            'at',
            ['at'],
            Slot('at', SlotKind.time, about: 'When.'),
            about: 'When, in seconds on its clock.',
            required: true,
          ),
        ],
        about:
            'Pinned to a box of the frame at a moment: left, top, width and '
            'height in the frame\'s pixels, from its top left.',
        once: true,
      ),
      const LineForm(
        'moment',
        ['at'],
        args: [Slot('at', SlotKind.time, about: 'When.')],
        about: 'Pinned to a moment, in seconds on its clock.',
        once: true,
      ),
      LineForm(
        'status',
        const ['status'],
        args: [
          Slot(
            'status',
            SlotKind.choice,
            about: 'Whether it still wants something done.',
            choices: [
              for (final st in NoteStatus.values) Choice(st.word, st.about),
            ],
          ),
        ],
        about: 'Open (when left out) or resolved.',
        once: true,
      ),
      const LineForm(
        'change',
        ['change'],
        args: [
          Slot('change', SlotKind.name, about: 'The id of the change it made.'),
        ],
        about: 'The change the note made, by its id, so it can be undone.',
        once: true,
      ),
      const LineForm(
        'reply',
        ['reply'],
        args: [Slot('text', SlotKind.text, about: 'What it says.')],
        clauses: [_by, _change],
        about: 'A reply in the note\'s thread, oldest first.',
      ),
    ]),
    BlockSchema('preset', 'a preset\'s own keys', [
      _keyLine(
        Prop.layer,
        time: SlotKind.percent,
        about:
            'A key of this preset, on its own clock: 0% is its start, 100% '
            'its end. Moves, turns, blur and corners add to the layer\'s; '
            'scale and opacity multiply; a tint washes over.',
      ),
      const LineForm(
        'none',
        ['no', 'keys'],
        about: 'This preset has had all its keys taken away.',
        once: true,
      ),
    ]),
  ];
}
