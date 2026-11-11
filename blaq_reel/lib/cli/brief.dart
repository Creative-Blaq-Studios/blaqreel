// `app_reels/brief.md`: what the person asked for before a film is made,
// one answer a line with who chose it, so a later session reads it instead
// of asking again. `blaq_reel brief` prints and checks it, and lists the
// app's candidate features by name from its source (no build); `doctor`
// reads it to know whether a voice-over is wanted.
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';

import 'categories.dart';
import 'features.dart';
import 'project.dart';

/// Who chose an answer: the person, or the agent (the person said "You
/// decide", or "Decide everything for me").
enum Chooser {
  /// The person chose it, or approved the agent's draft.
  person,

  /// The agent chose it.
  agent,
}

/// One answer: `- <key>: <value> (person|agent)`.
class BriefAnswer {
  /// An answer.
  const BriefAnswer(this.key, this.value, this.by, this.line);

  /// What it answers: `shape`, `sound`, `line say-it`, ….
  final String key;

  /// The answer, as written.
  final String value;

  /// Who chose it.
  final Chooser by;

  /// Its line in the file, from 1.
  final int line;

  /// As JSON.
  Map<String, Object?> toJson() => {
    'key': key,
    'value': value,
    'by': by.name,
    'line': line,
  };
}

/// A problem with the brief, on its line (0 for the file as a whole).
class BriefProblem {
  /// A problem.
  const BriefProblem(this.line, this.message, {this.error = true});

  /// Its line, from 1; 0 for the whole file.
  final int line;

  /// What is wrong, and what to write.
  final String message;

  /// Whether it is an error (else a warning).
  final bool error;

  @override
  String toString() =>
      '${line == 0 ? '' : 'line $line: '}${error ? '' : 'warning: '}$message';
}

/// How a pace moves, in seconds: each a range, low to high.
class BriefPace {
  /// A pace.
  const BriefPace(
    this.name, {
    required this.scene,
    required this.hold,
    required this.lift,
    required this.join,
  });

  /// `calm`, `steady` or `punchy`.
  final String name;

  /// How long a scene runs.
  final (double, double) scene;

  /// How long the result of a feature holds still before the next move.
  final (double, double) hold;

  /// How long a part takes to lift from its slot to its rest.
  final (double, double) lift;

  /// How long a join between scenes lasts.
  final (double, double) join;

  /// The three paces, by name (reference.md → The brief has the table).
  static const all = {
    'calm': BriefPace(
      'calm',
      scene: (8, 12),
      hold: (2, 3),
      lift: (0.9, 1.1),
      join: (0.8, 1.0),
    ),
    'steady': BriefPace(
      'steady',
      scene: (6, 8),
      hold: (1.2, 1.8),
      lift: (0.6, 0.7),
      join: (0.6, 0.6),
    ),
    'punchy': BriefPace(
      'punchy',
      scene: (3, 5),
      hold: (0.6, 0.9),
      lift: (0.4, 0.5),
      join: (0.35, 0.45),
    ),
  };

  /// About how many scenes a film of [seconds] holds at this pace.
  int scenesIn(double seconds) =>
      (seconds / ((scene.$1 + scene.$2) / 2)).round().clamp(1, 99);

  static String _r((double, double) r) =>
      r.$1 == r.$2 ? '${_n(r.$1)} s' : '${_n(r.$1)}–${_n(r.$2)} s';

  /// In words: `scenes 6–8 s, hold the result 1.2–1.8 s, …`.
  String get words =>
      'scenes ${_r(scene)}, hold the result ${_r(hold)}, lifts ${_r(lift)}, '
      'joins ${_r(join)}';
}

String _n(double v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

/// The shapes a brief can name, and the frame each is made at.
const briefShapes = {
  '9:16': '1080×1920',
  '16:9': '1920×1080',
  '1:1': '1080×1080',
  '4:5': '1080×1350',
};

/// The grounds a brief's `look` can name: the app's own colours, or one of
/// the editor's swatches by name.
const briefGrounds = {
  'app colours': "a gradient of the app's page colour (kit.dart's palette)",
  'butter': '#FFF6DC #FFE3A3',
  'cool grey': '#E9ECF1 #CDD2DB',
  'mint': '#E6F4EC #C5E4D3',
  'sky': '#E8F0FB #C9D9F2',
  'blush': '#FBEDEA #F2CFC8',
  'paper': '#F4F1EA #E4DED2',
  'night': '#1B1C22 #0E0F13',
  'orange': '#FF8A3D #FF6B00',
};

const _aliases = {
  'shape': {
    'vertical': '9:16',
    'wide': '16:9',
    'square': '1:1',
    'portrait': '4:5',
  },
  'sound': {
    'neither': 'none',
    'silent': 'none',
    'music and voice': 'voice and music',
  },
  'look': {'app colors': 'app colours', 'cool gray': 'cool grey'},
  'style': {
    'showcase': 'device showcase',
    'device': 'device showcase',
    'launch': 'words-led launch',
    'words': 'words-led launch',
    'words-led': 'words-led launch',
    'component': 'component story',
    'components': 'component story',
    'story': 'component story',
    'tour': 'walkthrough',
    'mix': 'mixed',
    'you decide': 'mixed',
  },
};

/// What each film style sets: its proportions of beats (the phone, words
/// leading, pieces of the app alone) and the techniques it leans on. It
/// sets proportions only; every beat still takes the technique that fits
/// its action (TECHNIQUES.md has them all).
const briefStyles = {
  'device showcase':
      'mostly the phone (about 6 beats in 10), words for a title and a '
      'line or two, a component alone once or twice; lifts, pointing '
      'marks, the camera into the screen, explode or fan once',
  'words-led launch':
      'words lead about half the beats (reveals, an accent, a swap, a '
      'component in a sentence, a giant word), the phone in short beats '
      'between them, the logo at the end',
  'component story':
      'pieces of the app on their own most of the film (alone, turn in, '
      'becomes, depth, copies), the phone to place them and to end',
  'walkthrough':
      'the app in its own order in one take: into the screen, real taps and '
      'drags, pointing marks, follow; calm, few words, captions with a voice',
  'mixed':
      'a mix, chosen beat by beat: about a third each of the phone, words '
      'and pieces of the app',
};

/// The keys a brief answers, each with the values it takes (null: any
/// words). `line <scene>` takes any words too.
const briefKeys = <String, List<String>?>{
  'asks': ['none', 'key', 'all'],
  'film': null,
  'shape': null,
  'length': null,
  'sound': ['voice and music', 'music only', 'voice only', 'none'],
  'features': null,
  'pace': ['calm', 'steady', 'punchy'],
  'style': [
    'device showcase',
    'words-led launch',
    'component story',
    'walkthrough',
    'mixed',
  ],
  'look': null,
  'joins': null,
  'titles': ['one title', 'words each scene', 'none'],
  'end card': ['name and address', 'home screen', 'none'],
  'captions': ['on', 'off'],
  'cues': ['taps', 'some', 'full', 'none'],
  'extras': null,
  'music': null,
  'voice': null,
  'title': null,
  'reference': null,
};

/// The keys round 1 answers, which every brief has.
const briefRequired = ['asks', 'shape', 'length', 'sound'];

const _joins = [
  'push',
  'crossfade',
  'morph',
  'zoom-through',
  'cut',
  // A different join each time, chosen scene by scene (TECHNIQUES.md's
  // variety rules): what most people mean when they do not pick one.
  'varied',
];
const _extras = ['none', 'clips', 'alpha', 'layers'];

/// `app_reels/brief.md`, read.
class Brief {
  Brief._(this.answers, this.problems);

  /// The answers, in the file's order.
  final List<BriefAnswer> answers;

  /// What is wrong with it.
  final List<BriefProblem> problems;

  /// The file in [project].
  static File fileOf(Project project) => File('${project.reels}/brief.md');

  /// [project]'s brief, or null when it has none.
  static Brief? read(Project project) {
    final f = fileOf(project);
    return f.existsSync() ? Brief.parse(f.readAsStringSync()) : null;
  }

  /// Reads [text]. An answer is a bullet `- <key>: <value> (person)` or
  /// `(agent)`; other lines (headings, remarks, notes) are left alone, and
  /// so is a bullet under a `## Notes` heading that starts like an answer
  /// but says no chooser (`- Music: found on Mixkit, free to use`).
  factory Brief.parse(String text) {
    final answers = <BriefAnswer>[];
    final problems = <BriefProblem>[];
    final bullet = RegExp(r'^\s*[-*]\s+([A-Za-z][\w -]*?)\s*:\s*(.*)$');
    final by = RegExp(r'^(.*?)\s*\((person|agent)\)\s*$');
    final lines = const LineSplitter().convert(text);
    var inRemark = false, inNotes = false;
    final heading = RegExp(r'^\s*#{1,6}\s+(.*)$');
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      if (inRemark || l.contains('<!--')) {
        inRemark = !l.contains('-->');
        continue;
      }
      final h = heading.firstMatch(l);
      if (h != null) {
        inNotes = h.group(1)!.trim().toLowerCase().startsWith('notes');
        continue;
      }
      final m = bullet.firstMatch(l);
      if (m == null) continue;
      final key = m.group(1)!.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
      final known = briefKeys.containsKey(key) || key.startsWith('line ');
      final b = by.firstMatch(m.group(2)!);
      if (b == null) {
        if (known && !inNotes) {
          problems.add(
            BriefProblem(
              i + 1,
              'say who chose “$key”: end the line with (person) or (agent)',
            ),
          );
        }
        continue;
      }
      if (!known) {
        problems.add(
          BriefProblem(
            i + 1,
            '“$key” is not a brief key (${briefKeys.keys.join(', ')}, '
            'line <scene>): read as a note',
            error: false,
          ),
        );
        continue;
      }
      final value = b.group(1)!.trim();
      final a = BriefAnswer(
        key,
        value,
        Chooser.values.byName(b.group(2)!),
        i + 1,
      );
      final problem = _check(a);
      if (problem != null) problems.add(BriefProblem(i + 1, problem));
      answers.add(a);
    }
    final have = {for (final a in answers) a.key};
    final missing = [
      for (final k in briefRequired)
        if (!have.contains(k)) k,
    ];
    if (missing.isNotEmpty) {
      problems.add(
        BriefProblem(
          0,
          'round 1 is not answered: ${missing.join(', ')} '
          '(SKILL.md → Brief first)',
        ),
      );
    }
    final brief = Brief._(answers, problems);
    if (brief.voice == false && brief['captions'] == 'on') {
      problems.add(
        BriefProblem(
          answers.lastWhere((a) => a.key == 'captions').line,
          'captions are only drawn under a voice-over, and sound has none',
          error: false,
        ),
      );
    }
    return brief;
  }

  /// The last answer to [key], its value as the brief writes it (aliases
  /// read as their names), or null.
  String? operator [](String key) {
    for (final a in answers.reversed) {
      if (a.key == key) return _canon(key, a.value);
    }
    return null;
  }

  /// Who chose [key]'s answer, or null when it is not answered.
  Chooser? chooser(String key) {
    for (final a in answers.reversed) {
      if (a.key == key) return a.by;
    }
    return null;
  }

  /// Whether it has no errors.
  bool get ok => problems.every((p) => !p.error);

  /// Whether the film has a voice-over; null when `sound` is not answered
  /// (or not one of its values).
  bool? get voice => switch (this['sound']) {
    'voice and music' || 'voice only' => true,
    'music only' || 'none' => false,
    _ => null,
  };

  /// Whether the film has music; null when `sound` is not answered.
  bool? get music => switch (this['sound']) {
    'voice and music' || 'music only' => true,
    'voice only' || 'none' => false,
    _ => null,
  };

  /// The shapes, the main one first; empty when not answered.
  List<String> get shapes => _shapes(this['shape'] ?? '') ?? const [];

  /// The length in seconds, or null.
  double? get seconds => _seconds(this['length'] ?? '');

  /// The pace, or null.
  BriefPace? get pace => BriefPace.all[this['pace']];

  /// What the answers mean for the film, a line each: the frame, the
  /// voice, the music, the pace, how many questions are left.
  List<String> get meaning {
    final out = <String>[];
    final film = this['film'];
    if (film != null) out.add('the film: app_reels/shots/$film.reel');
    if (shapes.isNotEmpty) {
      out.add(
        'size ${briefShapes[shapes.first]}'
        '${shapes.length > 1 ? '; export also ${shapes.skip(1).join(', ')} (format lines, output film)' : ''}',
      );
    }
    switch (voice) {
      case true:
        out.add(
          'a voice-over: Kokoro (dart run blaq_reel voice setup once: about '
          '170 MB into ~/.blaqreel, 2 to 12 minutes), captions '
          '${this['captions'] ?? 'on'}',
        );
      case false:
        out.add(
          'no voice-over: skip `voice setup` (doctor counts it not needed)',
        );
      case null:
    }
    if (music == true) {
      final m = this['music'];
      final s = seconds;
      out.add(switch (m) {
        null || 'pad' =>
          'music: a placeholder pad, `dart run blaq_reel sfx --pad '
              '${s == null ? 31 : s.ceil() + 1}` (say it is a placeholder)',
        'find' =>
          'music: find a free track for it (free for commercial use, read '
              'on its own licence page), kept in app_reels/music/ with its '
              'licence in app_reels/music/CREDITS.md (reference.md → '
              'Finding music)',
        _ => 'music: $m (kept in app_reels/music/)',
      });
    } else if (music == false) {
      out.add('no music: the cues alone');
    }
    out.add(switch (this['cues'] ?? 'taps') {
      'none' => 'cues none: no sound effects at all',
      'some' =>
        'cues some: a tick on each tap, a key click while typing, and a rise '
            'or whoosh only where a scene earns one (two a film at most)',
      'full' =>
        'cues full: a tick on each tap, key clicks, a rise on each lift and '
            'a whoosh on each join',
      _ =>
        'cues taps: a tick on each tap and nothing else (no key clicks, '
            'rises, whooshes or chimes)',
    });
    final p = pace;
    if (p != null) {
      final s = seconds;
      out.add(
        'pace ${p.name}: ${p.words}'
        '${s == null ? '' : '; about ${p.scenesIn(s)} scenes in ${_n(s)} s'}',
      );
    }
    final style = this['style'];
    if (style != null && briefStyles[style] != null) {
      out.add('style $style: ${briefStyles[style]}');
    }
    final reference = this['reference'];
    if (reference != null && reference != 'none') {
      out.add(
        'a reference film: $reference; watch it for how it moves (its '
        'camera, its joins, how long things hold) and match that, not its '
        'content',
      );
    }
    switch (this['asks']) {
      case 'none':
        out.add(
          'asks none: no more questions; decide the rest; the person sees '
          'the storyboard, then the stills and the film at the end',
        );
      case 'key':
        out.add(
          'asks key: round 2 features, pace, look and music; the words go '
          'straight into the film, read and changed on the storyboard',
        );
      case 'all':
        out.add(
          'asks all: every question in round 2; the words written out in a '
          'plain message for the person to reply to (never in a picker)',
        );
    }
    return out;
  }

  /// As JSON: the answers, the problems and what they mean.
  Map<String, Object?> toJson() => {
    'ok': ok,
    'answers': [for (final a in answers) a.toJson()],
    'problems': [
      for (final p in problems)
        {'line': p.line, 'message': p.message, 'error': p.error},
    ],
    'voice': voice,
    'music': music,
    'shapes': shapes,
    'size': shapes.isEmpty ? null : briefShapes[shapes.first],
    'seconds': seconds,
    'pace': pace?.name,
    'style': this['style'],
    'meaning': meaning,
  };
}

String _canon(String key, String value) {
  final v = value.toLowerCase().trim();
  // A picture's path keeps its case.
  if (v.startsWith('image ')) return value.trim();
  final simple = briefKeys[key] != null || _aliases.containsKey(key);
  if (!simple) return value.trim();
  return _aliases[key]?[v] ?? v;
}

List<String>? _shapes(String value) {
  final v = value.toLowerCase().trim();
  if (v == 'all') return briefShapes.keys.toList();
  final out = <String>[];
  for (final s in v.split(',')) {
    final t = s.trim();
    final shape = _aliases['shape']![t] ?? t;
    if (!briefShapes.containsKey(shape)) return null;
    if (!out.contains(shape)) out.add(shape);
  }
  return out.isEmpty ? null : out;
}

double? _seconds(String value) {
  final m = RegExp(r'^~?\s*(\d+(?:\.\d+)?)\s*s$').firstMatch(value.trim());
  return m == null ? null : double.parse(m.group(1)!);
}

List<String> _list(String value) => [
  for (final s in value.split(','))
    if (s.trim().isNotEmpty) s.trim().toLowerCase(),
];

/// What is wrong with [a]'s value, or null.
String? _check(BriefAnswer a) {
  final v = _canon(a.key, a.value);
  if (v.isEmpty) return '“${a.key}” has no answer';
  final allowed = briefKeys[a.key];
  if (allowed != null && !allowed.contains(v)) {
    return '“${a.key}” is ${allowed.join(', ')}, not “${a.value}”';
  }
  switch (a.key) {
    case 'film':
      if (!RegExp(r'^[a-z0-9][a-z0-9-]*$').hasMatch(v)) {
        return 'the film is a file name: lower-case letters, digits and -';
      }
    case 'shape':
      if (_shapes(v) == null) {
        return 'a shape is 9:16, 16:9, 1:1 or 4:5 (several with commas, the '
            'main one first), or all';
      }
    case 'length':
      final s = _seconds(v);
      if (s == null) return 'write the length in seconds: 30s';
      if (s < 5 || s > 180) return 'a film is 5 to 180 seconds, not ${_n(s)}';
    case 'look':
      final hex = RegExp(r'^(#[0-9a-fA-F]{6}\s*){1,4}$');
      if (!briefGrounds.containsKey(v) &&
          !hex.hasMatch(v) &&
          !v.startsWith('image ')) {
        return 'a look is ${briefGrounds.keys.join(', ')}, colours '
            '(#F4F1EA #E4DED2) or image "<path>"';
      }
    case 'joins':
      for (final j in _list(v)) {
        if (!_joins.any((k) => j == k || j.startsWith('$k '))) {
          return 'a join is ${_joins.join(', ')}, not “$j”';
        }
      }
    case 'extras':
      for (final e in _list(v)) {
        if (!_extras.contains(e)) {
          return 'extras are ${_extras.join(', ')}, not “$e”';
        }
      }
  }
  return null;
}

/// `blaq_reel brief`: prints and checks `app_reels/brief.md`, or lists the
/// app's candidate features.
class BriefCommand extends Command<int> {
  @override
  String get category => setUpCategory;

  /// The command.
  BriefCommand() {
    argParser
      ..addFlag(
        'features',
        negatable: false,
        help:
            "List the app's candidate features by name, grouped by area, "
            'from its router, its screens and app_reels/inventory.json: '
            'read from the source, nothing built or run.',
      )
      ..addFlag('json', negatable: false, help: 'Print it as JSON.');
  }

  @override
  String get name => 'brief';

  @override
  String get description =>
      'Print and check app_reels/brief.md (the answers asked before a film '
      'is made), or list the app\'s features to ask about (--features).';

  @override
  Future<int> run() async {
    final project = Project.find();
    final json = argResults!['json'] as bool;
    if (argResults!['features'] as bool) {
      final found = featureCandidates(project);
      if (json) {
        stdout.writeln(
          const JsonEncoder.withIndent('  ').convert({
            'app': project.name,
            'features': [for (final f in found) f.toJson()],
          }),
        );
      } else {
        featureReport(project.name, found).forEach(stdout.writeln);
      }
      return 0;
    }
    final brief = Brief.read(project);
    if (brief == null) {
      if (json) {
        stdout.writeln(jsonEncode({'ok': false, 'missing': true}));
      } else {
        stdout.writeln(
          'No app_reels/brief.md yet: ask round 1 first (SKILL.md → Brief '
          'first), and write the answers there.',
        );
      }
      return 1;
    }
    if (json) {
      stdout.writeln(
        const JsonEncoder.withIndent('  ').convert(brief.toJson()),
      );
      return brief.ok ? 0 : 1;
    }
    briefReport(brief).forEach(stdout.writeln);
    return brief.ok ? 0 : 1;
  }
}

/// [brief] as `blaq_reel brief` prints it.
List<String> briefReport(Brief brief) {
  final width = brief.answers.fold(
    0,
    (w, a) => a.key.length > w ? a.key.length : w,
  );
  return [
    'app_reels/brief.md',
    for (final a in brief.answers)
      '  ${a.key.padRight(width)}  ${a.value}  (${a.by.name})',
    if (brief.meaning.isNotEmpty) 'What it means:',
    for (final m in brief.meaning) '  · $m',
    for (final p in brief.problems) '  ${p.error ? '✗' : '!'} $p',
    brief.ok
        ? 'The brief reads. Ask again only what the person wants to change.'
        : 'Put the ✗ lines right.',
  ];
}
