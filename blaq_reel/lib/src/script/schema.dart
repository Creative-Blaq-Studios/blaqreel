// The scene script's one list of words: every line a block can hold, the
// values each takes and the words that may follow, built from the same
// registry that drives the editor's inspector, its presets and its eases
// (Prop, DocEase, LeaveBehind, PartKind, ScreenFocus, ActionKind, Presets).
// The parser, the writer, autocomplete, hover help and the diagnostics all
// read this; nothing else lists a word.
import '../doc/action.dart';
import '../doc/ease.dart';
import '../doc/join.dart';
import '../doc/leave.dart';
import '../doc/preset_defs.dart';
import '../doc/prop.dart';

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
      about: 'Tap: ${ActionKind.tap.about}.',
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
  ];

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
    [k.word],
    args: [
      if (k == JoinKind.push)
        Slot(
          'way',
          SlotKind.choice,
          about: 'Which way both scenes move.',
          choices: [for (final w in PushWay.values) Choice(w.word, w.about)],
        ),
    ],
    clauses: [
      if (k != JoinKind.cut) _joinFor,
      if (k != JoinKind.cut) _joinEase,
    ],
    about:
        'A join: ${k.about}. It goes between two scenes; with none, the next '
        'scene simply starts (a cut).',
    blankBefore: true,
  );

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

  static List<LineForm> get _presetsAndActions => [
    for (final p in Presets.all) presetLine(p),
    _customPreset,
    ..._actions,
  ];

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
      const LineForm(
        'music',
        ['music'],
        args: [
          Slot(
            'file',
            SlotKind.text,
            about: 'The audio file, as a path from the app\'s folder.',
          ),
        ],
        clauses: [_from, _to],
        about:
            'Music under the film, on its clock. Kept for sound (step 5): '
            'not heard in a render yet.',
        blankBefore: true,
      ),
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
    ]),
    BlockSchema('camera', 'the camera', [
      _keyLine(
        Prop.camera,
        about: 'A camera key: where the camera is at this time.',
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
            'How a ghost looks: how much shows (28%), how soft (1.5), how '
            'much colour it keeps (15%).',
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
      _hidden,
      _keyLine(Prop.layer),
      ..._presetsAndActions,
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
