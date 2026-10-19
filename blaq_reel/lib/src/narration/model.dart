/// The narration core: a script whose bracketed words carry actions, the
/// moments each word is spoken, and the rules that turn one into the other.
///
/// Pure Dart, with no Flutter: the command line (which must not import
/// Flutter), the engine and the studio all read the same script and the same
/// times, so a tap lands on its word everywhere.
library;

import 'dart:math' as math;

import '../moves/diagram_spec.dart';

/// What an anchor does when its word is spoken.
enum ActionKind {
  /// A fingertip (or cursor) presses a part of the screen.
  tap,

  /// Text appears in a field, word by word with the voice.
  type,

  /// The camera closes in on a part and a spotlight marks it.
  focus,

  /// A part lifts off the screen toward the camera.
  lift,

  /// The next screen arrives.
  go,

  /// The screen's list scrolls.
  scroll,

  /// A figure on the screen counts up to its value while the anchor is said.
  count,

  /// A pill pops up beside a part (`Saved`), with a tick that draws itself.
  pill,

  /// A tooltip with a small arrow names a control (`Save`).
  tip,

  /// Chips settle on an ellipse around the phone, a part or a point, joined
  /// to it by flowing lines, and slowly orbit it.
  orbit,

  /// A rendered 3D hero clip plays from the anchor for its length, full
  /// frame or in a box, in front of the reel or behind it.
  hero,

  /// A product diagram beside the phone, made of the app's own parts: a
  /// collapse, a flow, a total, a before and after (see [DiagramSpec]).
  diagram,

  /// A recording of the real app (a device clip) plays inside the phone's
  /// screen from the anchor: what widgets can't draw, such as a share sheet.
  clip,

  /// The app hears the anchor's words: they go into one of the app's own
  /// seams (a cue its host names, `speech` by default) as they are said, a
  /// beat after each word, the way a phone's recogniser writes them. The
  /// app's own code makes whatever follows, so a record appears when its
  /// words do.
  hear,

  /// The camera moves: zooms, turns, tilts, rolls or travels across, on
  /// top of the look's own camera (see [motionProperties]).
  camera,

  /// The lens changes: which depth is sharp, how fast the rest softens, a
  /// blur over everything (see [motionProperties]).
  lens,

  /// A part of the screen moves in 3D: toward the camera, across, turning,
  /// growing or fading, and back (see [motionProperties]).
  move,
}

/// What each motion action ([ActionKind.camera], [ActionKind.lens],
/// [ActionKind.move]) can change, and the value each rests at.
///
/// A camera's are on top of the look's camera: `zoom` multiplies (1.2 is a
/// fifth closer), `turn`, `tilt` and `roll` add degrees (turn swings the
/// right side away, tilt takes the top away, roll spins clockwise), and `x`
/// and `y` move the camera across, in percent of the frame's shorter side
/// (`x: 10` travels right, so the picture slides left).
///
/// A lens's add to the look's: `focus` is the depth that is sharp, in the
/// screen's points toward the camera (a part moved to `z: 120` is sharp at
/// `focus: 120`); `aperture` is how soft things go outside it, a blur per
/// 100 points of depth; `blur` softens everything at once, a focus pull.
///
/// A part's are from where it sits on its screen: `x`, `y` and `z` in the
/// screen's points (`z` toward the camera), `turn`, `tilt` and `roll` in
/// degrees, `scale` and `opacity`.
const motionProperties = <String, Map<String, double>>{
  'camera': {'zoom': 1, 'turn': 0, 'tilt': 0, 'roll': 0, 'x': 0, 'y': 0},
  'lens': {'focus': 0, 'aperture': 0, 'blur': 0},
  'move': {
    'x': 0,
    'y': 0,
    'z': 0,
    'turn': 0,
    'tilt': 0,
    'roll': 0,
    'scale': 1,
    'opacity': 1,
  },
};

/// A motion action's timing, beside its properties: `for` (seconds it takes,
/// 1 by default), `ease` (one of [motionEases]), `delay` (seconds after its
/// word), `hold` (seconds it stays before going back; by default until its
/// line ends), `back` (seconds going back; as long as `for` by default) and
/// `stay` (true: it never goes back, until another move takes over).
const motionTiming = ['for', 'ease', 'delay', 'hold', 'back', 'stay'];

/// The eases a motion action can name. `cinematic`, the default, sets off
/// and stops with no jolt; `smooth` is a plain ease in and out; `out`
/// leaves fast and settles long; `in` gathers speed; `arrive` is under way
/// at once and lands slowly; `drift` slows to a stop; `pop` overshoots and
/// settles back; `linear` keeps one speed.
const motionEases = [
  'cinematic',
  'smooth',
  'out',
  'in',
  'arrive',
  'drift',
  'pop',
  'linear',
];

/// How long a motion action takes when it does not say, in seconds.
const motionFor = 1.0;

/// Whether [kind] (an action's name) is a motion action.
bool isMotionKind(Object? kind) => motionProperties.containsKey(kind);

/// What is wrong with a motion action [kind] written as [v], and how to put
/// it right; null when nothing is.
String? motionProblem(String kind, Object? v) {
  final props = motionProperties[kind];
  if (props == null) return null;
  final names = props.keys.join(', ');
  final example = switch (kind) {
    'camera' => '{"zoom": 1.2, "turn": -8, "for": 1.2}',
    'lens' => '{"focus": 120, "aperture": 3}',
    _ => '{"label": "Invite code", "z": [0, 120], "turn": 10}',
  };
  if (v is! Map) {
    return '$kind takes an object of what to change and how: $example.';
  }
  const partKeys = ['type', 'label', 'text', 'nth', 'box'];
  var changes = 0;
  for (final MapEntry(:key, :value) in v.entries) {
    final k = '$key';
    if (props.containsKey(k)) {
      changes++;
      final vs = value is num
          ? [value]
          : value is List && value.isNotEmpty && value.every((x) => x is num)
          ? value.cast<num>()
          : null;
      if (vs == null) {
        return '$kind\'s "$k" is ${_shown(value)}: write a number, or a list '
            'of numbers it passes through in turn (${k == 'zoom' || k == 'scale' ? '[1, 1.3, 1.1]' : '[0, 120, 80]'}).';
      }
      if ((k == 'zoom' || k == 'scale') && vs.any((x) => x <= 0)) {
        return '$kind\'s "$k" must stay above 0: 1 is as it is, 1.2 a fifth '
            'bigger, 0.8 a fifth smaller.';
      }
      if (k == 'opacity' && vs.any((x) => x < 0 || x > 1)) {
        return '$kind\'s "opacity" runs from 0 (gone) to 1 (as it is).';
      }
      if ((k == 'aperture' || k == 'blur') && vs.any((x) => x < 0)) {
        return '$kind\'s "$k" cannot go below 0.';
      }
    } else if (k == 'ease') {
      if (!motionEases.contains(value)) {
        return '$kind\'s ease ${_shown(value)} is not one of '
            '${motionEases.join(', ')}. Leave it out for cinematic.';
      }
    } else if (k == 'stay') {
      if (value is! bool) {
        return '$kind\'s "stay" is true (it stays where it ends) or false.';
      }
    } else if (motionTiming.contains(k)) {
      if (value is! num || value < 0 || (k == 'for' && value == 0)) {
        return '$kind\'s "$k" is ${_shown(value)}: write seconds, a number '
            '${k == 'for' ? 'above 0' : 'from 0'} (${k == 'for' ? '1.2' : '0.5'}).';
      }
    } else if (!(kind == 'move' && partKeys.contains(k))) {
      return '$kind has "$k", which it cannot change. ${_cap(kind)} '
          'changes $names; its timing is ${motionTiming.join(', ')}'
          '${kind == 'move' ? '; the part is type, label, text and nth, or a box' : ''}.';
    }
  }
  if (changes == 0) {
    return '$kind changes nothing: give it at least one of $names, as in '
        '$example.';
  }
  if (kind == 'move') {
    final box = v['box'];
    final hasBox = box is List && box.length == 4 && box.every((x) => x is num);
    if (!hasBox && v['type'] is! String && v['label'] is! String) {
      return 'move needs the part it moves: name it as a part is named '
          '({"type": "AppCard", "text": "INVITE CODE"} or {"label": "Save"}), '
          'or give a "box": [left, top, width, height] in fractions of the '
          'screen.';
    }
  }
  return null;
}

String _shown(Object? v) => v is String ? '"$v"' : '$v';

String _cap(String s) => s[0].toUpperCase() + s.substring(1);

/// How long after a word starts the app hears it, in seconds: a phone's
/// recogniser writes a word a moment after it ends.
const heardLag = 0.45;

/// How a line's words arrive as they are said: `spoken` (faint words light),
/// `type` (typed behind a caret), `mask` (each rises from behind a line),
/// `swap` (ink, the anchors turning to the accent).
const lineReveals = ['spoken', 'type', 'mask', 'swap'];

/// How a `go` can bring the next screen in: `push` (it slides in over the
/// last), `morph` (the phone shrinks into a shape that opens out as the
/// next), `zoomThrough` (the last grows past the camera), `cut`, `fly` (the
/// camera flies to the next, which waits along a path in space).
const screenTransitions = ['push', 'morph', 'zoomThrough', 'cut', 'fly'];

/// The icons an orbit's chips can carry.
const orbitIcons = [
  'dot',
  'card',
  'coin',
  'bank',
  'cloud',
  'shield',
  'wallet',
  'chart',
  'lock',
  'bell',
];

/// One chip of an orbit: its words and an optional icon from [orbitIcons].
class OrbitItem {
  /// What the chip says.
  final String text;

  /// Its icon, or null for none.
  final String? icon;

  /// A chip.
  const OrbitItem(this.text, {this.icon});

  /// Reads `"Cash"` or `{"text": "Card", "icon": "card"}`.
  factory OrbitItem.fromJson(Object? j) => j is Map
      ? OrbitItem('${j['text'] ?? ''}', icon: j['icon'] as String?)
      : OrbitItem('$j');

  /// As a spec writes it.
  Object toJson() => icon == null ? text : {'text': text, 'icon': icon};
}

/// One action on an anchor: what happens, and to what.
///
/// Targets are written the way the rest of a spec names parts: a part as the
/// map names it (`{"type": "AppCard", "text": "FOR", "nth": 0}`), or, where a
/// screen has nothing to name, a place in fractions of the screen: a point
/// `[x, y]` for a tap, a box `[left, top, width, height]` for a focus, a lift
/// or a typed overlay.
class NarrationAction {
  /// What it does.
  final ActionKind kind;

  /// The part it acts on, as the map names it; null when [box] is used.
  final Map<String, Object?>? part;

  /// A point (two values) or a box (four), in fractions of the screen.
  final List<double>? box;

  /// For [ActionKind.type]: what appears.
  final String? text;

  /// For [ActionKind.go]: the kit's id of the next screen.
  final String? screen;

  /// For [ActionKind.scroll]: the scroll offset to reach, in logical pixels.
  final double? to;

  /// For [ActionKind.tap]: whether the app really receives the tap.
  final bool press;

  /// Settings beyond the target, as written: a focus's `style`; a count's
  /// `to`, `from`, `prefix`, `suffix`, `decimals`, `group`, `point`, `bg`,
  /// `color` and `hold`; a pill's `tick`, `glow`, `hold` and `place`; a
  /// tip's `hold` and `place`, or `off` when it is written `false`; a clip's
  /// settings; a diagram's form and pieces, as [DiagramSpec.toOptions]
  /// writes them.
  final Map<String, Object?> options;

  /// For [ActionKind.go]: how the next screen arrives, one of
  /// [screenTransitions], or null for the look's.
  final String? via;

  /// For [ActionKind.orbit]: the chips. Its hub is [part], or the point
  /// [box], or the phone when both are null.
  final List<OrbitItem> items;

  /// For [ActionKind.orbit]: the lines from the hub to the chips, `dashed`,
  /// `solid` or `none`.
  final String lines;

  /// For [ActionKind.orbit]: how long it holds, in seconds, before the chips
  /// fold back; null holds until the line ends and a moment more.
  final double? hold;

  /// An action.
  const NarrationAction(
    this.kind, {
    this.part,
    this.box,
    this.text,
    this.screen,
    this.to,
    this.press = false,
    this.options = const {},
    this.via,
    this.items = const [],
    this.lines = 'dashed',
    this.hold,
  });

  /// The settings a count keeps beside its target.
  static const countKeys = [
    'to',
    'from',
    'prefix',
    'suffix',
    'decimals',
    'group',
    'point',
    'bg',
    'color',
    'hold',
  ];

  /// The settings a pill keeps beside its text and place.
  static const pillKeys = ['tick', 'glow', 'hold', 'place'];

  /// A lift's own motion: `z` (how high, the screen's units), `scale`,
  /// and `tilt`, `turn`, `roll` in degrees; and its timing: `delay` after
  /// its word, `rise` (how long it takes to rise) and `hold` (how long it
  /// stays up), in seconds. The look's where not given.
  static const liftKeys = [
    'z',
    'scale',
    'tilt',
    'turn',
    'roll',
    'delay',
    'rise',
    'hold',
  ];

  /// The settings a tip keeps beside its text and place.
  static const tipKeys = ['hold', 'place'];

  /// The settings a hero clip keeps: its `scene`, `box` (`"full"` or
  /// `[left, top, width, height]` in fractions of the frame) and `behind`,
  /// and, once the clip is found, its `frames`, `fps` and `length`.
  static const heroKeys = ['scene', 'box', 'behind', 'frames', 'fps', 'length'];

  /// The settings a device clip keeps: its `flow` (or a `file` recorded by
  /// hand), `fit` (`screen` or `frame`), `speed` (`fit` or a rate), `from`
  /// and `to` (seconds into the clip) and `hold`, and, once the clip is
  /// found, its `frames`, `fps` and `length`.
  static const clipKeys = [
    'flow',
    'file',
    'fit',
    'speed',
    'from',
    'to',
    'hold',
    'frames',
    'fps',
    'length',
  ];

  /// Reads one entry of an anchor's `do` map: `"tap": [0.64, 0.95]`,
  /// `"tap": {"type": "MicButton", "press": true}`, `"type": "R760"`,
  /// `"type": {"text": "R760", "into": [0.04, 0.09, 0.91, 0.1]}`,
  /// `"focus": {"type": "AmountRow"}`, `"lift": [..]`, `"go": "say"`,
  /// `"scroll": 240`, `"focus": {"box": [..], "style": "brackets"}`,
  /// `"count": {"to": 18240.5, "box": [..], "prefix": "R"}`,
  /// `"pill": {"text": "Saved", "at": [0.5, 0.8], "tick": true}`,
  /// `"tip": true`, `"tip": "Save"`, `"tip": {"text": "Save", "at": [..]}`,
  /// `"tip": false` (no tip, where the look would add one),
  /// `"go": {"screen": "say", "via": "morph"}`,
  /// `"orbit": {"items": ["Cash", "Card"], "lines": true, "around": "phone"}`,
  /// `"hero": "orbit"`, `"hero": {"scene": "orbit", "box": "full"}`,
  /// `"clip": "share"`, `"clip": {"flow": "share", "speed": "fit"}`,
  /// `"diagram": {"flow": ["say/MicButton", "Check it", "Save it"]}`.
  ///
  /// A diagram that is not written as one throws a [FormatException]
  /// saying why.
  factory NarrationAction.fromJson(String kind, Object? v) {
    final k = ActionKind.values.firstWhere(
      (x) => x.name == kind,
      orElse: () => throw FormatException('Unknown action "$kind"'),
    );
    List<double>? nums(Object? x) =>
        x is List &&
            x.every((e) => e is num) &&
            (x.length == 2 || x.length == 4)
        ? [for (final e in x) (e as num).toDouble()]
        : null;
    Map<String, Object?>? partOf(Object? x) =>
        x is Map && (x['type'] is String || x['label'] is String)
        ? x.cast<String, Object?>()
        : null;
    final m = v is Map ? v.cast<String, Object?>() : const <String, Object?>{};
    switch (k) {
      case ActionKind.camera:
      case ActionKind.lens:
      case ActionKind.move:
        // Its properties (a value, or a list of values passed through in
        // turn) and its timing; for a part, the part or the box beside them.
        final problem = motionProblem(k.name, v);
        if (problem != null) throw FormatException(problem);
        final props = motionProperties[k.name]!;
        final options = <String, Object?>{
          for (final MapEntry(:key, :value) in m.entries)
            if (props.containsKey(key) &&
                (value is num ||
                    (value is List &&
                        value.isNotEmpty &&
                        value.every((x) => x is num))))
              key: value
            else if (motionTiming.contains(key) && value != null)
              key: value,
        };
        if (k != ActionKind.move) return NarrationAction(k, options: options);
        final part = partOf(m);
        return NarrationAction(
          k,
          box: nums(m['box']),
          part: part == null
              ? null
              : ({...part}..removeWhere(
                  (key, _) =>
                      props.containsKey(key) ||
                      motionTiming.contains(key) ||
                      key == 'box',
                )),
          options: options,
        );
      case ActionKind.go:
        if (v is Map) {
          return NarrationAction(
            k,
            screen: '${v['screen'] ?? v['to'] ?? ''}',
            via: v['via'] as String?,
            options: {
              if (v['delay'] is num && (v['delay']! as num) > 0)
                'delay': v['delay'],
            },
          );
        }
        return NarrationAction(k, screen: '$v');
      case ActionKind.orbit:
        final o = v is List ? {'items': v} : m;
        final around = o['around'];
        final lines = o['lines'];
        return NarrationAction(
          k,
          items: [
            for (final i in (o['items'] as List?) ?? const <Object?>[])
              OrbitItem.fromJson(i),
          ],
          lines: switch (lines) {
            false || 'none' => 'none',
            'solid' => 'solid',
            _ => 'dashed',
          },
          part: partOf(around),
          box: nums(around),
          hold: (o['hold'] as num?)?.toDouble(),
        );
      case ActionKind.scroll:
        final to = v is num ? v : (v is Map ? v['to'] : null);
        return NarrationAction(k, to: to is num ? to.toDouble() : 0);
      case ActionKind.type:
        if (v is String) return NarrationAction(k, text: v);
        return NarrationAction(
          k,
          text: '${m['text'] ?? ''}',
          box: nums(m['into']),
          part: partOf(m['into']),
        );
      case ActionKind.hear:
        if (v is String) return NarrationAction(k, text: v);
        return NarrationAction(
          k,
          text: '${m['text'] ?? ''}',
          options: {if (m['cue'] is String) 'cue': m['cue']},
        );
      case ActionKind.focus:
        final part = partOf(v);
        return NarrationAction(
          k,
          box: nums(v) ?? nums(m['box']),
          part: part == null ? null : ({...part}..remove('style')),
          options: {if (m['style'] is String) 'style': m['style']},
        );
      case ActionKind.tap:
        return NarrationAction(
          k,
          box: nums(v),
          part: partOf(v),
          press: v is Map && v['press'] == true,
        );
      case ActionKind.lift:
        // Its own motion over the look's, as Classic set a part's: how high
        // it rises (`z`), its size, and its angles in degrees.
        final part = partOf(v);
        return NarrationAction(
          k,
          box: nums(v) ?? nums(m['box']),
          part: part == null
              ? null
              : ({...part}..removeWhere((key, _) => liftKeys.contains(key))),
          options: {
            for (final key in liftKeys)
              if (m[key] is num) key: m[key],
          },
        );
      case ActionKind.count:
        return NarrationAction(
          k,
          box: nums(m['box']),
          part: partOf(m['part']),
          options: {
            if (v is num) 'to': v,
            for (final key in countKeys)
              if (m[key] != null) key: m[key],
          },
        );
      case ActionKind.hero:
        return NarrationAction(
          k,
          options: {
            if (v is String) 'scene': v,
            for (final key in heroKeys)
              if (m[key] != null) key: m[key],
          },
        );
      case ActionKind.diagram:
        return NarrationAction(k, options: DiagramSpec.fromJson(v).toOptions());
      case ActionKind.clip:
        return NarrationAction(
          k,
          options: {
            if (v is String) 'flow': v,
            for (final key in clipKeys)
              if (m[key] != null) key: m[key],
          },
        );
      case ActionKind.pill:
        if (v is String) return NarrationAction(k, text: v);
        return NarrationAction(
          k,
          text: '${m['text'] ?? ''}',
          box: nums(m['at']),
          part: partOf(m['at']),
          options: {
            for (final key in pillKeys)
              if (m[key] != null) key: m[key],
          },
        );
      case ActionKind.tip:
        if (v == false) {
          return NarrationAction(k, options: const {'off': true});
        }
        if (v is String) return NarrationAction(k, text: v);
        return NarrationAction(
          k,
          text: m['text'] is String ? m['text'] as String : null,
          box: nums(m['at']),
          part: partOf(m['at']),
          options: {
            for (final key in tipKeys)
              if (m[key] != null) key: m[key],
          },
        );
    }
  }

  /// This action as a spec writes it, keyed by [kind]'s name.
  Object? toJson() => switch (kind) {
    ActionKind.go =>
      via == null && options.isEmpty
          ? screen
          : {'screen': screen, 'via': ?via, ...options},
    ActionKind.orbit => {
      'items': [for (final i in items) i.toJson()],
      'lines': lines,
      'around': box ?? part ?? 'phone',
      'hold': ?hold,
    },
    ActionKind.scroll => to,
    ActionKind.type =>
      box == null && part == null ? text : {'text': text, 'into': box ?? part},
    ActionKind.hear => options.isEmpty ? text : {'text': text, ...options},
    ActionKind.focus when options.isNotEmpty =>
      part != null ? {...part!, ...options} : {'box': box, ...options},
    ActionKind.count => {
      ...options,
      if (box != null) 'box': box,
      if (part != null) 'part': part,
    },
    ActionKind.hero =>
      options.keys.every((k) => k == 'scene') ? options['scene'] : options,
    ActionKind.diagram => DiagramSpec.fromOptions(options).toJson(),
    ActionKind.clip =>
      options.keys.every((k) => k == 'flow') ? options['flow'] : options,
    ActionKind.pill =>
      box == null && part == null && options.isEmpty
          ? text
          : {'text': text, 'at': ?(box ?? part), ...options},
    ActionKind.tip when options['off'] == true => false,
    ActionKind.tip =>
      box == null && part == null && options.isEmpty
          ? (text ?? true)
          : {'text': ?text, 'at': ?(box ?? part), ...options},
    ActionKind.lift when options.isNotEmpty =>
      part != null ? {...?part, ...options} : {'box': ?box, ...options},
    ActionKind.camera || ActionKind.lens => options,
    ActionKind.move =>
      part != null ? {...?part, ...options} : {'box': ?box, ...options},
    _ => box ?? {...?part, if (press) 'press': true},
  };
}

/// A bracketed run of words in a line, and what happens when it is spoken.
class Anchor {
  /// The words, as written between the brackets.
  final String label;

  /// The first word of the run, counted from the line's first word.
  final int first;

  /// The last word of the run.
  final int last;

  /// What happens on it.
  final List<NarrationAction> actions;

  /// An anchor.
  const Anchor(this.label, this.first, this.last, this.actions);
}

/// One line of a narrated reel: what is said, on which screen, and the
/// actions its anchors carry.
class NarratedLine {
  /// The kit's id of the screen the line starts on.
  final String screen;

  /// What is said, brackets included: `"Tap the [mic],"`.
  final String say;

  /// Silence after the line, in seconds, before the next one.
  final double hold;

  /// A chapter that starts with this line, for step labels and chapters.
  final String? chapter;

  /// The look this line switches to, if it changes look (mix and match).
  final String? look;

  /// How its words arrive as they are said, one of [lineReveals]; null for
  /// the reel's.
  final String? reveal;

  /// How its screen arrives when the line cuts to it (no `go` brings it):
  /// `push`, `morph`, `zoomThrough`, `cut` or `fly`; null for the look's.
  final String? via;

  /// The anchors, in order.
  final List<Anchor> anchors;

  /// A line.
  const NarratedLine({
    required this.screen,
    required this.say,
    this.hold = 0,
    this.chapter,
    this.look,
    this.reveal,
    this.via,
    this.anchors = const [],
  });

  /// What is said, without brackets.
  String get text => say.replaceAll('[', '').replaceAll(']', '');

  /// The words, as said.
  List<String> get words =>
      text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

  /// Reads a line of a spec's `lines`.
  factory NarratedLine.fromJson(Map<String, Object?> j) {
    final say = '${j['say'] ?? ''}';
    final doMap = (j['do'] as Map?)?.cast<String, Object?>() ?? const {};
    return NarratedLine(
      screen: '${j['screen'] ?? ''}',
      say: say,
      hold: (j['hold'] as num?)?.toDouble() ?? 0,
      chapter: j['chapter'] as String?,
      look: j['look'] as String?,
      reveal: j['reveal'] as String?,
      via: j['via'] as String?,
      anchors: parseAnchors(say, doMap),
    );
  }

  /// This line as a spec writes it.
  Map<String, Object?> toJson() => {
    'screen': screen,
    'say': say,
    if (hold != 0) 'hold': hold,
    if (chapter != null) 'chapter': chapter,
    if (look != null) 'look': look,
    if (reveal != null) 'reveal': reveal,
    if (via != null) 'via': via,
    if (anchors.any((a) => a.actions.isNotEmpty))
      'do': {
        for (final a in anchors)
          if (a.actions.isNotEmpty)
            a.label: {
              for (final kind in {for (final x in a.actions) x.kind})
                kind.name: () {
                  final of = [
                    for (final x in a.actions)
                      if (x.kind == kind) x.toJson(),
                  ];
                  return of.length == 1 ? of.single : of;
                }(),
            },
      },
  };
}

/// The kinds one word may carry several of, written as a list: lift two
/// parts at once, move three, put a pill or a count on each. The others are
/// one a word: one finger taps, one camera focuses, one screen comes next.
const severalKinds = {'lift', 'move', 'pill', 'count'};

/// Whether [value] of action [kind] is several of it: a list whose every
/// item is one written on its own (an object, a box of four numbers, or a
/// pill's text). A single box (`[x, y, w, h]`) is one, not several.
bool isSeveral(String kind, Object? value) =>
    severalKinds.contains(kind) &&
    value is List &&
    value.isNotEmpty &&
    value.every(
      (x) =>
          x is Map ||
          (kind == 'pill' && x is String) ||
          (x is List && x.length == 4 && x.every((e) => e is num)),
    );

/// The anchors in [say]: each bracketed run, with the actions [doMap] gives
/// its label. A run with no entry in [doMap] is still an anchor (its words
/// are emphasised) but does nothing.
List<Anchor> parseAnchors(String say, Map<String, Object?> doMap) {
  final out = <Anchor>[];
  var removed = 0;
  final plain = say.replaceAll('[', '').replaceAll(']', '');
  // Word start offsets in the plain text.
  final starts = [for (final m in RegExp(r'\S+').allMatches(plain)) m.start];
  final ends = [for (final m in RegExp(r'\S+').allMatches(plain)) m.end];
  for (final m in RegExp(r'\[([^\]]+)\]').allMatches(say)) {
    final label = m.group(1)!;
    final a = m.start - removed, b = a + label.length;
    removed += 2;
    var first = -1, last = -1;
    for (var i = 0; i < starts.length; i++) {
      if (starts[i] < b && ends[i] > a) {
        if (first < 0) first = i;
        last = i;
      }
    }
    if (first < 0) continue;
    var acts = doMap[label];
    // An "into" beside "type" belongs to the typing (an early form).
    if (acts is Map && acts['into'] != null && acts['type'] is String) {
      acts = {
        ...acts,
        'type': {'text': acts['type'], 'into': acts['into']},
      }..remove('into');
    }
    // So does a "style" beside "focus": `{"focus": [..], "style": "brackets"}`.
    if (acts is Map && acts['style'] != null && acts['focus'] != null) {
      final f = acts['focus'];
      acts = {
        ...acts,
        'focus': f is Map
            ? {...f, 'style': acts['style']}
            : {'box': f, 'style': acts['style']},
      }..remove('style');
    }
    // So does a "via" beside "go".
    if (acts is Map && acts['via'] != null && acts['go'] is String) {
      acts = {
        ...acts,
        'go': {'screen': acts['go'], 'via': acts['via']},
      }..remove('via');
    }
    out.add(
      Anchor(label, first, last, [
        if (acts is Map)
          for (final e in acts.entries)
            // Several of a kind on one word: a list, each its own action.
            if (isSeveral('${e.key}', e.value))
              for (final v in e.value! as List)
                NarrationAction.fromJson('${e.key}', v)
            else
              NarrationAction.fromJson('${e.key}', e.value),
      ]),
    );
  }
  return out;
}

/// The script of a narrated reel: its lines, and how it should be voiced.
///
/// A spec is narrated when it has `lines`. Its `voice` map says who reads it
/// (`provider`, `voice`, `speed`), at what `pace` (words a minute) and in
/// what `tone`; `timing` says where the times come from: `voice` (a voice
/// model reads it), `audio` (a file you bring, `voice.audio`), `read` (no
/// voice: captions paced for reading) or `music` (the beats of a track).
class NarrationScript {
  /// The lines, in order.
  final List<NarratedLine> lines;

  /// The voice settings, as written.
  final Map<String, Object?> voice;

  /// Where the times come from.
  final String timing;

  /// A script.
  const NarrationScript(
    this.lines, {
    this.voice = const {},
    this.timing = 'voice',
  });

  /// The script in a spec, or null when the spec is not narrated.
  static NarrationScript? fromSpec(Map<String, Object?> spec) {
    final lines = spec['lines'];
    if (lines is! List || lines.isEmpty) return null;
    final voice = (spec['voice'] as Map?)?.cast<String, Object?>() ?? const {};
    return NarrationScript(
      [for (final l in lines) NarratedLine.fromJson((l as Map).cast())],
      voice: voice,
      timing:
          '${spec['timing'] ?? (voice['audio'] != null ? 'audio' : 'voice')}',
    );
  }

  /// The pace asked for, in words a minute.
  double get pace => (voice['pace'] as num?)?.toDouble() ?? 150;

  /// Every word, in order, with the line it belongs to.
  List<({String w, int line, int index})> get words => [
    for (var l = 0; l < lines.length; l++)
      for (final (i, w) in lines[l].words.indexed) (w: w, line: l, index: i),
  ];
}

/// One spoken word: when it starts and ends, in seconds from the start of
/// the voice, and where it is in the script.
class WordTime {
  /// The word as written in the script.
  final String w;

  /// When it starts.
  final double s;

  /// When it ends.
  final double e;

  /// Its line.
  final int line;

  /// Its place in the line.
  final int index;

  /// A word's time.
  const WordTime(this.w, this.s, this.e, this.line, this.index);

  /// Reads `{"w", "s", "e", "l", "i"}`.
  factory WordTime.fromJson(Map<String, Object?> j) => WordTime(
    '${j['w']}',
    (j['s']! as num).toDouble(),
    (j['e']! as num).toDouble(),
    (j['l']! as num).toInt(),
    (j['i']! as num).toInt(),
  );

  /// As `timing.json` writes it.
  Map<String, Object?> toJson() => {
    'w': w,
    's': _r(s),
    'e': _r(e),
    'l': line,
    'i': index,
  };
}

double _r(double x) => (x * 1000).roundToDouble() / 1000;

/// A word heard in a recording, as a speech-to-text model reports it.
class HeardWord {
  /// The word as heard.
  final String w;

  /// When it starts, in seconds.
  final double s;

  /// When it ends.
  final double e;

  /// A heard word.
  const HeardWord(this.w, this.s, this.e);
}

/// When every word of a script is spoken: `app_reels/voice/<reel>/timing.json`.
///
/// [source] says where the times came from: `estimate` (from the pace, before
/// any voice), `read` (paced for reading), `kokoro:af_heart`,
/// `elevenlabs:<voice>`, `say:Tessa`, or `file:<name>` for a recording.
class Timing {
  /// Where the times came from.
  final String source;

  /// The audio the times belong to, relative to the app's folder; null when
  /// there is none.
  final String? audio;

  /// How long the voice runs, holds included, in seconds.
  final double length;

  /// Every word of the script, in order.
  final List<WordTime> words;

  /// How many words were matched to what was heard; null for timings that
  /// were not heard.
  final int? matched;

  /// What a speech-to-text model heard, for showing beside the script.
  final String? heard;

  /// A timing.
  const Timing({
    required this.source,
    required this.length,
    required this.words,
    this.audio,
    this.matched,
    this.heard,
  });

  /// Reads `timing.json`.
  factory Timing.fromJson(Map<String, Object?> j) => Timing(
    source: '${j['source']}',
    audio: j['audio'] as String?,
    length: (j['length']! as num).toDouble(),
    words: [
      for (final w in (j['words'] as List?) ?? const [])
        WordTime.fromJson((w as Map).cast()),
    ],
    matched: (j['matched'] as num?)?.toInt(),
    heard: j['heard'] as String?,
  );

  /// As `timing.json` writes it.
  Map<String, Object?> toJson() => {
    'version': 1,
    'source': source,
    'audio': audio,
    'length': _r(length),
    'matched': matched,
    'total': words.length,
    'heard': heard,
    'words': [for (final w in words) w.toJson()],
  };

  /// The words of [line].
  List<WordTime> line(int line) => [
    for (final w in words)
      if (w.line == line) w,
  ];

  /// When [line] starts and ends.
  ({double s, double e}) lineSpan(int line) {
    final ws = this.line(line);
    return ws.isEmpty ? (s: 0, e: 0) : (s: ws.first.s, e: ws.last.e);
  }

  /// When [anchor] of [line] starts and ends.
  ({double s, double e}) anchorSpan(int line, Anchor anchor) {
    final ws = this.line(line);
    if (ws.isEmpty) return (s: 0, e: 0);
    final a = ws[anchor.first.clamp(0, ws.length - 1)];
    final b = ws[anchor.last.clamp(0, ws.length - 1)];
    return (s: a.s, e: b.e);
  }

  /// Whether this timing still fits [script]: the same words, in order.
  bool fits(NarrationScript script) {
    final ws = script.words;
    if (ws.length != words.length) return false;
    for (var i = 0; i < ws.length; i++) {
      if (normWord(ws[i].w) != normWord(words[i].w)) return false;
    }
    return true;
  }
}

/// A word reduced for matching: lower case, letters, digits and apostrophes,
/// with accents taken off Latin letters (`café` and `cafe` match), so a
/// script in French or Portuguese matches what was heard as English does.
String normWord(String w) {
  final folded = StringBuffer();
  for (final r in w.toLowerCase().runes) {
    final c = String.fromCharCode(r);
    final k = _accented.indexOf(c);
    folded.write(k >= 0 ? _plain[k] : (_ligatures[c] ?? c));
  }
  return folded.toString().replaceAll(_notWord, '');
}

final _notWord = RegExp(r"[^\p{L}\p{N}']", unicode: true);

/// Accented Latin letters, and each one's letter without the accent.
const _accented = 'àáâãäåçèéêëìíîïñòóôõöøùúûüýÿ';
const _plain = 'aaaaaaceeeeiiiinoooooouuuuyy';
const _ligatures = {'æ': 'ae', 'œ': 'oe', 'ß': 'ss'};

/// Times for [script] before any voice exists: each word at [wpm] words a
/// minute (by its length), a pause after commas and full stops, and each
/// line's hold. This is the target a voice script hands to a person or a
/// model.
Timing estimateTiming(
  NarrationScript script, {
  double? wpm,
  double start = 0.4,
}) {
  // 6.8 characters a word, spaces and punctuation included, makes the
  // measured rate come out at the asked one (calibrated against real takes).
  return _paced(script, (wpm ?? script.pace) * 6.8 / 60, start, 0, 'estimate');
}

/// Times for a captions-only cut: each word at [cps] characters a second,
/// and a [beat] after every line so the screen can act. Without [cps], the
/// reel's pace sets it: 15 at the default 150 (`voice.pace`), so a faster
/// pace reads faster.
Timing readingTiming(
  NarrationScript script, {
  double? cps,
  double beat = 0.6,
}) => _paced(script, cps ?? (script.pace / 10).clamp(6, 40), 0.4, beat, 'read');

Timing _paced(
  NarrationScript script,
  double cps,
  double start,
  double beat,
  String source,
) {
  final out = <WordTime>[];
  var t = start;
  for (var l = 0; l < script.lines.length; l++) {
    final line = script.lines[l], ws = line.words;
    for (var i = 0; i < ws.length; i++) {
      final w = ws[i], d = (w.length + 1) / cps;
      out.add(WordTime(w, t, t + d, l, i));
      t += d;
      final last = w[w.length - 1];
      if (',:;'.contains(last)) t += 0.25;
      if ('.?!'.contains(last)) t += 0.45;
    }
    t += line.hold + beat;
  }
  return Timing(source: source, length: t + 0.6, words: out);
}

/// Times for [script] from what a speech-to-text model [heard] in a
/// recording: each script word takes the time of the heard word it matches;
/// words that were not matched (a number heard as digits, a name misheard)
/// are spread between their matched neighbours by length.
Timing alignToHeard(
  NarrationScript script,
  List<HeardWord> heard, {
  required String source,
  required double length,
  String? audio,
}) {
  final ws = script.words;
  final a = [for (final w in ws) normWord(w.w)];
  final b = [for (final h in heard) normWord(h.w)];
  // Longest common subsequence over the normalised words.
  final n = a.length, m = b.length;
  final dp = List.generate(n + 1, (_) => List.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      dp[i][j] = a[i].isNotEmpty && a[i] == b[j]
          ? dp[i + 1][j + 1] + 1
          : math.max(dp[i + 1][j], dp[i][j + 1]);
    }
  }
  final times = List<({double s, double e})?>.filled(n, null);
  var i = 0, j = 0, matched = 0;
  while (i < n && j < m) {
    if (a[i].isNotEmpty && a[i] == b[j]) {
      times[i] = (s: heard[j].s, e: heard[j].e);
      matched++;
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      i++;
    } else {
      j++;
    }
  }
  // Spread the unmatched runs between their neighbours.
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
    final lo = k > 0 ? times[k - 1]!.e : 0.0;
    final hi = end < n
        ? times[end]!.s
        : math.max(lo + 0.35 * (end - k), length - 0.2);
    final weights = [for (var x = k; x < end; x++) ws[x].w.length + 1];
    final total = weights.fold<int>(0, (p, q) => p + q);
    var at = lo;
    for (var x = k; x < end; x++) {
      final d = (hi - lo) * weights[x - k] / total;
      times[x] = (s: at, e: at + d);
      at += d;
    }
    k = end;
  }
  return Timing(
    source: source,
    audio: audio,
    length: length,
    matched: matched,
    heard: heard.map((h) => h.w).join(' '),
    words: [
      for (var x = 0; x < n; x++)
        WordTime(ws[x].w, times[x]!.s, times[x]!.e, ws[x].line, ws[x].index),
    ],
  );
}

/// One caption: a stretch of what is said, on screen from [start] to [end].
class CaptionCue {
  /// When it appears, on the video's clock.
  final Duration start;

  /// When it goes.
  final Duration end;

  /// What it says.
  final String text;

  /// A caption.
  const CaptionCue(this.start, this.end, this.text);
}
