// A film's storyboard, read from its script alone: the shots (each scene
// cut at its camera's keys), what happens in each in plain words, and a
// sketch of each shot's framing. Pure Dart over the script's tree, so the
// command line writes it in a moment with nothing built or launched: the
// plan of the film, for the person to approve before anything renders.
//
// The sketch is the camera's framing worked out simply (how big the phone
// is from the camera's distance, where it sits from the aim, how it is
// turned from the turn and tilt), close to the render, not the render.
import 'dart:math' as math;

import '../script/parser.dart';
import '../script/schema.dart';
import '../script/tree.dart';

part 'shape.dart';

/// The shortest shot the board shows on its own, in seconds: a stretch
/// between camera keys shorter than this joins the shot after it.
const double boardShortestShot = 1.2;

/// A camera key, its missing values carried from the key before.
class BoardCamera {
  /// A camera at [t].
  const BoardCamera({
    required this.t,
    this.yaw = 0,
    this.pitch = 0,
    this.distance = 23,
    this.fov = 35,
    this.aimX = 0,
    this.aimY = 0,
  });

  /// When, on its scene's clock.
  final double t;

  /// Turn and tilt, in degrees.
  final double yaw, pitch;

  /// From the eye to what it looks at, in world units (1 = 100 points).
  final double distance;

  /// The vertical field of view, in degrees.
  final double fov;

  /// Where it looks, in world units.
  final double aimX, aimY;

  /// This camera with [o]'s values over it.
  BoardCamera over(Map<String, Object?> o, double t) => BoardCamera(
    t: t,
    yaw: _d(o['yaw']) ?? yaw,
    pitch: _d(o['pitch']) ?? pitch,
    distance: _d(o['distance']) ?? distance,
    fov: _d(o['fov']) ?? fov,
    aimX: _d(o['targetX']) ?? aimX,
    aimY: _d(o['targetY']) ?? aimY,
  );

  /// The camera part of the way ([k], 0 to 1) from this one to [b].
  BoardCamera lerp(BoardCamera b, double k) => BoardCamera(
    t: t + (b.t - t) * k,
    yaw: yaw + (b.yaw - yaw) * k,
    pitch: pitch + (b.pitch - pitch) * k,
    distance: distance + (b.distance - distance) * k,
    fov: fov + (b.fov - fov) * k,
    aimX: aimX + (b.aimX - aimX) * k,
    aimY: aimY + (b.aimY - aimY) * k,
  );
}

/// Where a phone is drawn in a frame, as fractions of it.
class BoardPhone {
  /// A phone in a frame.
  const BoardPhone({
    required this.screen,
    required this.x,
    required this.y,
    required this.height,
    required this.yaw,
    required this.pitch,
    this.opacity = 1,
    this.turn = 0,
  });

  /// How far the phone itself is turned from facing the camera's axis, in
  /// degrees (the larger of its `turn x` and `turn y`). From 55° it is
  /// seen edge-on or laid flat (a tunnel's wall, a phone lying down): the
  /// board's flat box for it is not where it shows.
  final double turn;

  /// How much of it shows at the shot's moment, 0 to 1 (its `opacity`
  /// keys): a phone faded out is not looked at.
  final double opacity;

  /// The kit screen it shows.
  final String screen;

  /// Its middle, as fractions of the frame's width and height.
  final double x, y;

  /// Its body's height, as a fraction of the frame's height.
  final double height;

  /// How it is turned to the camera, in degrees.
  final double yaw, pitch;

  /// It as the page reads it.
  Map<String, Object?> toJson() => {
    'screen': screen,
    'x': _r(x),
    'y': _r(y),
    'height': _r(height),
    'yaw': _r(yaw),
    'pitch': _r(pitch),
  };
}

/// Words drawn in a frame.
class BoardWords {
  /// Words in a frame.
  const BoardWords({
    this.until,
    required this.text,
    required this.x,
    required this.y,
    required this.size,
    required this.colour,
    this.accent,
    this.logo = false,
    this.ontoPart = false,
  });

  /// What they say (a logo's name for a logo), braces kept for the accent.
  final String text;

  /// The last moment in its shot the words show, on the scene's clock:
  /// the check reads them against the phones then, not as the shot ends
  /// (words gone before a phone rises do not cover it). Null: the shot's
  /// end.
  final double? until;

  /// Their middle, as fractions of the frame.
  final double x, y;

  /// Their size, as a fraction of the frame's width.
  final double size;

  /// Their colour, `#rrggbb`.
  final String colour;

  /// The colour of the words in braces, `#rrggbb`, when the script sets
  /// one.
  final String? accent;

  /// Whether this is a logo, not words.
  final bool logo;

  /// Whether it goes onto a part of the screen (a ribbon `into` one, a
  /// logo docking `into` one): it is meant to lie over the phone.
  final bool ontoPart;

  /// It as the page reads it.
  Map<String, Object?> toJson() => {
    'text': text,
    'x': _r(x),
    'y': _r(y),
    'size': _r(size),
    'colour': colour,
    'accent': ?accent,
    if (logo) 'logo': true,
  };
}

/// One shot: a stretch of a scene between camera keys, with what happens
/// in it and a sketch of where the camera ends up.
class BoardShot {
  /// A shot.
  BoardShot({
    required this.scene,
    required this.sceneName,
    required this.from,
    required this.to,
    required this.camera,
    required this.actions,
    required this.words,
    required this.voice,
    required this.sounds,
    required this.ground,
    required this.phones,
    required this.drawn,
    required this.move,
    this.then,
  });

  /// Its scene's index.
  final int scene;

  /// Its scene's name.
  final String sceneName;

  /// Where it starts and ends, on the film's clock, in seconds.
  final double from, to;

  /// The camera across it, in words.
  final String camera;

  /// What the app and the film's marks do, a line each, in time order.
  final List<String> actions;

  /// The words on screen while it plays.
  final List<String> words;

  /// The voice lines that start in it.
  final List<String> voice;

  /// The sounds cued in it.
  final List<String> sounds;

  /// The ground behind it: its colours, `#rrggbb`, and its pattern (or
  /// empty).
  final ({List<String> colours, String pattern}) ground;

  /// The phones as the camera ends the shot.
  final List<BoardPhone> phones;

  /// The words drawn in the shot's frame: every line on screen at some
  /// point in it.
  final List<BoardWords> drawn;

  /// The camera's move, for the arrows drawn on the frame: `push`,
  /// `pull`, `turn-left`, `turn-right`, `pan-left`, `pan-right`, `pan-up`,
  /// `pan-down`, `into` or `hold`, the first that applies.
  final String move;

  /// How the scene ends, on its last shot: the join into the next.
  final String? then;

  /// It as the page reads it.
  Map<String, Object?> toJson() => {
    'scene': scene,
    'sceneName': sceneName,
    'from': _r(from),
    'to': _r(to),
    'camera': camera,
    'actions': actions,
    'words': words,
    'voice': voice,
    'sounds': sounds,
    'ground': {'colours': ground.colours, 'pattern': ground.pattern},
    'phones': [for (final p in phones) p.toJson()],
    'drawn': [for (final w in drawn) w.toJson()],
    'move': move,
    'then': ?then,
  };
}

/// A shape the film is made in, with its nudges by scene.
class BoardShape {
  /// A shape.
  const BoardShape(this.name, this.width, this.height, this.nudges);

  /// How the script names it (`9:16`).
  final String name;

  /// Its frame, in pixels.
  final int width, height;

  /// Each nudged scene's move (frame points) and size.
  final Map<String, ({double x, double y, double scale})> nudges;

  /// It as the page reads it.
  Map<String, Object?> toJson() => {
    'name': name,
    'width': width,
    'height': height,
    'nudges': {
      for (final e in nudges.entries)
        e.key: {'x': e.value.x, 'y': e.value.y, 'scale': e.value.scale},
    },
  };
}

/// A film's storyboard.
class Board {
  /// A board.
  Board({
    required this.film,
    required this.width,
    required this.height,
    required this.duration,
    required this.scenes,
    required this.shapes,
    required this.shots,
    required this.starts,
    required this.script,
    this.problems = const [],
  });

  /// The film's name.
  final String film;

  /// Its frame, in pixels.
  final int width, height;

  /// How long it runs, in seconds.
  final double duration;

  /// Its scenes' names.
  final List<String> scenes;

  /// The shapes it is made in, its own first.
  final List<BoardShape> shapes;

  /// Its shots, in order.
  final List<BoardShot> shots;

  /// Where each scene starts, on the film's clock, in seconds.
  final List<double> starts;

  /// The script itself, as the page plays it: each line's form, its
  /// values and its lines, from the film (or the lone scene) down.
  final Map<String, Object?> script;

  /// What the board's check found, in shot order: for the agent, on the
  /// command line, never on the page the person sees.
  final List<BoardProblem> problems;

  /// It as the page reads it.
  Map<String, Object?> toJson() => {
    'film': film,
    'width': width,
    'height': height,
    'duration': _r(duration),
    'scenes': scenes,
    'shapes': [for (final s in shapes) s.toJson()],
    'shots': [for (final s in shots) s.toJson()],
    'starts': [for (final s in starts) _r(s)],
    'script': script,
  };
}

/// Something the board's check found: in a shot (or the film, when
/// [shot] is null), to [fix] (the film will not work as written) or to
/// look at.
class BoardProblem {
  /// A problem.
  const BoardProblem(this.message, {this.shot, this.fix = true});

  /// The shot's index on the board, or null for the whole film.
  final int? shot;

  /// What is wrong, and what to do.
  final String message;

  /// Whether it must be fixed before the board is shown (else it is a
  /// thing to look at).
  final bool fix;

  /// It as the page reads it.
  Map<String, Object?> toJson() => {
    'shot': ?shot,
    'message': message,
    'fix': fix,
  };

  @override
  String toString() =>
      '${fix ? 'fix' : 'look'}${shot == null ? '' : ' · shot ${shot! + 1}'}: '
      '$message';
}

/// [line] and its lines as the page reads them: `f` its form, `v` its
/// values (a size as `[w, h]`), `c` its lines.
Map<String, Object?> _tree(ScriptLine line) => {
  'f': line.form.id,
  if (line.values.isNotEmpty)
    'v': {for (final e in line.values.entries) e.key: _plainValue(e.value)},
  if (line.children.isNotEmpty) 'c': [for (final c in line.children) _tree(c)],
};

Object? _plainValue(Object? v) => switch (v) {
  (final num a, final num b) => [a, b],
  final List<Object?> l => [for (final x in l) _plainValue(x)],
  num _ || String _ || bool _ || null => v,
  _ => '$v',
};

/// The board of the film in [source], checked against the screen
/// sketches in [screens] (`app_reels/screens.json`) when given, or a
/// [FormatException] naming the script's first error.
Board boardOf(String source, {Map<String, Object?>? screens}) {
  final doc = parseScript(source);
  final root = doc.root;
  if (root == null || !doc.ok) {
    final e = doc.errors.isEmpty ? null : doc.errors.first;
    throw FormatException(
      e == null
          ? 'This is not a scene script.'
          : 'Line ${doc.where(e.span.start)}: ${e.message}',
    );
  }
  final film = root.form.id == 'film';
  final (w, h) = _size(root) ?? (1080, 1920);
  final filmGround = _ground(root);
  final sceneLines = film ? root.childrenOf('scene').toList() : [root];
  final joins = _joinsAfter(root, sceneLines);
  // The scenes' starts: each after the last, less the join's overlap.
  final starts = <double>[];
  var at = 0.0;
  for (var i = 0; i < sceneLines.length; i++) {
    starts.add(at);
    final length = _d(sceneLines[i].values['length']) ?? 6;
    final join = joins[i];
    final overlap = join == null || join.form.id == 'join:cut'
        ? 0.0
        : (_d(join.values['for']) ?? 0);
    at += length - overlap;
  }
  final duration = sceneLines.isEmpty
      ? 0.0
      : starts.last + (_d(sceneLines.last.values['length']) ?? 6);

  // Film-level voice, cues and titles, on the film's clock.
  final voice = <(double, String)>[];
  final cues = <(double, String)>[];
  final titles = <(ScriptLine, double)>[];
  void sounds(ScriptLine owner, double start) {
    for (final c in owner.children) {
      if (c.form.id == 'voice') {
        voice.add((start + (_d(c.values['at']) ?? 0), '${c.values['text']}'));
      } else if (c.form.id == 'cue-sound' || c.form.id == 'cue') {
        final what = c.values['sound'] ?? c.values['file'];
        if (what != null) {
          cues.add((start + (_d(c.values['at']) ?? 0), '$what'));
        }
      }
    }
  }

  if (film) {
    sounds(root, 0);
    for (final t in root.childrenOf('title')) {
      titles.add((t, 0));
    }
  }
  for (var i = 0; i < sceneLines.length; i++) {
    sounds(sceneLines[i], starts[i]);
  }

  final shots = <BoardShot>[];
  for (var i = 0; i < sceneLines.length; i++) {
    final s = sceneLines[i];
    final length = _d(s.values['length']) ?? 6;
    final start = starts[i];
    final cams = _cameras(s);
    final cuts = <double>{0, length};
    for (final c in cams) {
      cuts.add(c.t);
    }
    final camera = s.child('camera');
    for (final m in camera?.children ?? const <ScriptLine>[]) {
      if (m.form.id == 'into' || m.form.id == 'dolly') {
        final a = _d(m.values['at']) ?? 0;
        cuts
          ..add(a)
          ..add(a + (_d(m.values['for']) ?? 0));
      }
    }
    final times = [
      for (final t in cuts.toList()..sort())
        if (t >= 0 && t <= length) t,
    ];
    final kept = <double>[0];
    for (final t in times.skip(1)) {
      if (t - kept.last >= boardShortestShot &&
          length - t >= boardShortestShot) {
        kept.add(t);
      }
    }
    kept.add(length);
    final join = i + 1 < sceneLines.length ? joins[i] : null;
    final ground = _ground(s) ?? filmGround ?? _defaultGround;
    for (var k = 0; k + 1 < kept.length; k++) {
      final a = kept[k], b = kept[k + 1];
      if (b - a <= 1e-6) continue;
      final ca = _cameraAt(cams, a), cb = _cameraAt(cams, b);
      final last = k + 2 == kept.length;
      bool inShot(double t) => t >= a - 1e-6 && t < b - 1e-6;
      bool inFilm(double t) => t >= start + a - 1e-6 && t < start + b - 1e-6;
      final into = [
        for (final m in camera?.children ?? const <ScriptLine>[])
          if (m.form.id == 'into' && inShot(_d(m.values['at']) ?? 0)) m,
      ];
      shots.add(
        BoardShot(
          scene: i,
          sceneName: '${s.values['name'] ?? 'scene ${i + 1}'}',
          from: start + a,
          to: start + b,
          camera: _cameraWords(ca, cb, camera, inShot),
          actions: _actions(s, inShot, last: last),
          words: [
            for (final t in [
              for (final c in s.children)
                if (ReelSchema.overFrame.contains(c.form.id)) c,
            ])
              if (_shows(t, a, b, length)) _plain(t),
            for (final (t, _) in titles)
              if (_shows(t, start + a, start + b, duration)) _plain(t),
          ],
          voice: [
            for (final (t, words) in voice)
              if (inFilm(t)) words,
          ],
          sounds: [
            for (final (t, what) in cues)
              if (inFilm(t)) what,
          ],
          ground: ground,
          phones: _phones(s, cb, b, w / h),
          drawn: [
            for (final t in [
              for (final c in s.children)
                if (ReelSchema.overFrame.contains(c.form.id)) c,
            ])
              if (_shows(t, a, b, length))
                _drawn(t, w, h, until: math.min(b, _showsTo(t, length))),
            for (final (t, _) in titles)
              if (_shows(t, start + a, start + b, duration))
                _drawn(
                  t,
                  w,
                  h,
                  until: math.min(b, _showsTo(t, duration) - start),
                ),
          ],
          move: into.isNotEmpty ? 'into' : _move(ca, cb),
          then: last && join != null ? _join(join) : null,
        ),
      );
    }
  }

  final shapes = <BoardShape>[BoardShape(_ratio(w, h), w, h, const {})];
  for (final e in root.childrenOf('export')) {
    for (final f in e.childrenOf('format')) {
      final aspect = '${f.values['aspect'] ?? ''}';
      final size = f.values['size'];
      final (fw, fh) = size is (int, int) ? size : _aspectPixels(aspect);
      if (fw * h == fh * w && f.children.isEmpty) continue;
      shapes.add(
        BoardShape(aspect, fw, fh, {
          for (final n in f.childrenOf('scene'))
            '${n.values['scene']}': (
              x: _d(n.values['x']) ?? 0,
              y: _d(n.values['y']) ?? 0,
              scale: _d(n.values['scale']) ?? 1,
            ),
        }),
      );
    }
  }

  return Board(
    film: '${root.values['name'] ?? 'film'}',
    width: w,
    height: h,
    duration: duration,
    scenes: [
      for (final (i, s) in sceneLines.indexed)
        '${s.values['name'] ?? 'scene ${i + 1}'}',
    ],
    shapes: shapes,
    shots: shots,
    starts: starts,
    script: _tree(root),
    problems: _check(sceneLines, shots, starts, shapes, w, h, screens),
  );
}

const _defaultGround = (colours: ['#EDEFF3', '#D5D9E1'], pattern: '');

(int, int)? _size(ScriptLine root) {
  final v = root.child('size')?.values['size'];
  return v is (int, int) ? v : null;
}

({List<String> colours, String pattern})? _ground(ScriptLine owner) {
  for (final c in owner.children) {
    final id = c.form.id;
    if (!id.startsWith('ground') || id == 'ground-image') continue;
    final colours = c.values['colours'];
    if (colours is! List) continue;
    return (
      colours: [for (final v in colours) _hex(v as int)],
      pattern: id.startsWith('ground-') ? id.substring(7) : '',
    );
  }
  return null;
}

List<BoardCamera> _cameras(ScriptLine scene) {
  final out = <BoardCamera>[];
  var last = const BoardCamera(t: 0);
  for (final k
      in scene.child('camera')?.childrenOf('at') ?? const <ScriptLine>[]) {
    last = last.over(k.values, _d(k.values['t']) ?? 0);
    out.add(last);
  }
  out.sort((a, b) => a.t.compareTo(b.t));
  return out;
}

BoardCamera _cameraAt(List<BoardCamera> keys, double t) {
  if (keys.isEmpty) return BoardCamera(t: t);
  if (t <= keys.first.t) return keys.first;
  for (var i = 0; i + 1 < keys.length; i++) {
    final a = keys[i], b = keys[i + 1];
    if (t <= b.t) {
      final k = b.t - a.t <= 1e-9 ? 1.0 : (t - a.t) / (b.t - a.t);
      return a.lerp(b, k);
    }
  }
  return keys.last;
}

String _cameraWords(
  BoardCamera a,
  BoardCamera b,
  ScriptLine? camera,
  bool Function(double) inShot,
) {
  final words = <String>[];
  for (final m in camera?.children ?? const <ScriptLine>[]) {
    final at = _d(m.values['at']) ?? 0;
    if (!inShot(at)) continue;
    switch (m.form.id) {
      case 'into':
        final target = '${m.values['target'] ?? 'screen'}';
        words.add(target == 'screen' ? 'Into the screen' : 'Into $target');
      case 'out':
        words.add('Out of ${m.values['target'] ?? 'the screen'}');
      case 'dolly':
        words.add('Dolly zoom to ${_n(_d(m.values['fov']) ?? 35)}°');
      case 'follow':
        words.add('Follows ${m.values['part'] ?? 'a part'}');
      case 'focus':
        words.add('Focus pulls');
    }
  }
  final ratio = b.distance / math.max(a.distance, 1e-6);
  if (ratio < 0.92) {
    words.add('Push in, distance ${_n(a.distance)} → ${_n(b.distance)}');
  } else if (ratio > 1.08) {
    words.add('Pull back, distance ${_n(a.distance)} → ${_n(b.distance)}');
  }
  if ((b.yaw - a.yaw).abs() >= 4) {
    words.add('Turn ${_n(a.yaw)}° → ${_n(b.yaw)}°');
  }
  if ((b.pitch - a.pitch).abs() >= 4) {
    words.add('Tilt ${_n(a.pitch)}° → ${_n(b.pitch)}°');
  }
  final dx = b.aimX - a.aimX, dy = b.aimY - a.aimY;
  if (math.max(dx.abs(), dy.abs()) >= 0.4) {
    words.add(
      dx.abs() >= dy.abs()
          ? 'Pan ${dx > 0 ? 'right' : 'left'}'
          : 'Pan ${dy > 0 ? 'up' : 'down'}',
    );
  }
  return words.isEmpty ? 'Hold' : words.join(' · ');
}

String _move(BoardCamera a, BoardCamera b) {
  final ratio = b.distance / math.max(a.distance, 1e-6);
  if (ratio < 0.92) return 'push';
  if (ratio > 1.08) return 'pull';
  if ((b.yaw - a.yaw).abs() >= 4) {
    return b.yaw > a.yaw ? 'turn-right' : 'turn-left';
  }
  final dx = b.aimX - a.aimX, dy = b.aimY - a.aimY;
  if (math.max(dx.abs(), dy.abs()) >= 0.4) {
    return dx.abs() >= dy.abs()
        ? (dx > 0 ? 'pan-right' : 'pan-left')
        : (dy > 0 ? 'pan-up' : 'pan-down');
  }
  return 'hold';
}

/// What every action line says, by its line's id.
/// The moment, on the film's clock, at which each of the app's actions in
/// [source] (a `.reel`) shows best in a still, in order and each once: 0.1
/// s into a tap or touch (its mark showing), the end of typing, a scroll,
/// a drag or a count, and well into anything else (a ring, a highlighter, a
/// pill). What `stills --also actions` draws, so the moments are never
/// worked out by hand. Empty for a script that does not parse.
List<double> actionMoments(String source) {
  final doc = parseScript(source);
  final root = doc.root;
  if (root == null || doc.errors.isNotEmpty) return const [];
  final film = root.form.id == 'film';
  final sceneLines = film ? root.childrenOf('scene').toList() : [root];
  final joins = _joinsAfter(root, sceneLines);
  final out = <double>{};
  var start = 0.0;
  for (var i = 0; i < sceneLines.length; i++) {
    final scene = sceneLines[i];
    final length = _d(scene.values['length']) ?? 6;
    void walk(ScriptLine layer) {
      for (final c in layer.children) {
        final id = c.form.id;
        final at = _d(c.values['at']);
        if (at != null && _actionWords.containsKey(id)) {
          final dur = _d(c.values['for']) ?? 0.3;
          final into = switch (id) {
            'tap' || 'touch' => 0.1,
            'type' ||
            'scroll' ||
            'drag' ||
            'count' ||
            'badge' => math.max(0.0, dur - 0.05),
            _ => math.min(dur, 1.0) * 0.6,
          };
          final t = start + math.min(at + into, length - 0.02);
          out.add((t * 100).round() / 100);
        }
        walk(c);
      }
    }

    walk(scene);
    final join = joins[i];
    final overlap = join == null || join.form.id == 'join:cut'
        ? 0.0
        : (_d(join.values['for']) ?? 0);
    start += length - overlap;
  }
  return out.toList()..sort();
}

const _actionWords = <String, String>{
  'type': 'typed',
  'tap': 'Tap',
  'touch': 'A touch on',
  'scroll': 'Scroll',
  'drag': 'Drag',
  'point': 'Point at',
  'count': 'counts up',
  'badge': 'A badge climbs on',
  'pill': 'A pill',
  'tip': 'A tip names',
  'mark': 'A highlighter across',
  'scan': 'A scan line sweeps',
  'check': 'A tick draws itself on',
  'pulse': 'Rings spread from',
  'orbit': 'A streak of light rings',
  'burst': 'A burst of colour from',
  'clip': 'The recording plays:',
  'wave': 'A voice message plays beside',
  'timer': 'A timer runs on',
  'hover': 'The pointer rests on',
  'glow': 'A light fills',
};

List<String> _actions(
  ScriptLine scene,
  bool Function(double) inShot, {
  required bool last,
}) {
  final lines = <(double, String)>[];
  void walk(ScriptLine layer, String who) {
    final part = layer.form.id == 'part';
    var moves = false;
    for (final c in layer.children) {
      final id = c.form.id;
      final at = _d(c.values['at']);
      if (id == 'part') {
        final type = '${c.values['type'] ?? 'a part'}';
        final n = c.values['index'];
        walk(c, n is int && n > 0 ? '$type #${n + 1}' : type);
        continue;
      }
      // A key of a part's path or look, after its first: the part moves.
      if (part && id == 'at' && !moves) {
        final t = _d(c.values['t']) ?? 0;
        if (t > 0 && inShot(t)) {
          moves = true;
          lines.add((t, '$who moves'));
        }
        continue;
      }
      if (part && id == 'morph' && last) {
        lines.add((double.infinity, '$who carries into the next scene'));
        continue;
      }
      if (id == 'lift') {
        final t = _d(c.values['lift']) ?? 0;
        if (inShot(t)) lines.add((t, '$who lifts off the screen'));
        continue;
      }
      // An action counts in every shot it runs through, not only the one
      // it starts in (typing that goes on while the camera moves in).
      final dur = _d(c.values['for']) ?? 0;
      if (at == null ||
          !const [
            0.0,
            0.25,
            0.5,
            0.75,
            0.999,
          ].any((k) => inShot(at + dur * k))) {
        continue;
      }
      final text = c.values['text'];
      final target = c.values['target'] ?? c.values['widget'] ?? c.values['on'];
      final on = target == null ? who : '$target';
      final line = switch (id) {
        'type' => '“$text” typed into ${c.values['into'] ?? 'speech'}',
        'scroll' => 'Scroll ${_n(_d(c.values['by']) ?? 0)} points',
        'count' => '$on counts to ${_n(_d(c.values['to']) ?? 0)}',
        'pill' => 'A pill: “$text”${target == null ? '' : ' beside $target'}',
        'select' => '“$text” is selected, as if to copy it',
        'redact' => '“$text” is barred while it changes',
        'step-in' => '$who steps in over the screen',
        'converge' => '$who converges on ${c.values['target']}',
        'flows-into' => '$who flows into ${c.values['target']}',
        'flows-out' => '$who flows out of ${c.values['target']}',
        'wireframe' => 'The screen becomes its wireframe',
        'label' => 'A label on $who: “$text”',
        'clip' => 'The recording “$text” plays on the screen',
        'becomes' when c.values['as'] == 'drag' =>
          'The pointer carries $who into ${c.values['into']}',
        'becomes' => '$who becomes ${c.values['into']}',
        'alone' => '$who alone, the phone gone',
        'fan' || 'deal' || 'explode' || 'carousel' => switch (id) {
          'fan' => 'The parts fan out',
          'deal' => 'The parts deal in',
          'explode' => 'The parts explode into depth',
          _ => 'The parts circle on a carousel',
        },
        'wipe-in' => 'The screen wipes in: before and after',
        _ when _actionWords.containsKey(id) => '${_actionWords[id]} $on',
        _ => null,
      };
      if (line != null) lines.add((at, line));
    }
  }

  for (final p in scene.childrenOf('phone')) {
    walk(p, '${p.values['screen'] ?? 'the screen'}');
  }
  lines.sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final l in lines) l.$2];
}

/// When [words] stop showing on their clock ([length] when they never do).
double _showsTo(ScriptLine words, double length) =>
    _d(words.child('shows')?.values['to']) ?? length;

bool _shows(ScriptLine words, double a, double b, double length) {
  final shows = words.child('shows');
  final from = _d(shows?.values['from']) ?? 0;
  final to = _d(shows?.values['to']) ?? length;
  return from < b && to > a;
}

String _plain(ScriptLine words) {
  if (words.form.id == 'logo') return 'The ${words.values['logo']} logo';
  if (words.form.id == 'icon') {
    return 'Icons: ${(words.values['icons'] as List?)?.join(', ') ?? ''}';
  }
  if (words.form.id == 'clock') return 'A clock';
  if (words.form.id == 'ribbon') return 'A ribbon';
  if (words.form.id == 'curve') {
    return 'A curve: ${'${words.values['labels'] ?? ''}'.replaceAll('|', ', ')}';
  }
  return '${words.values['text'] ?? ''}'
      .replaceAll('\n', ' ')
      // A swap slot reads as its words in turn: Say it / Snap it.
      .replaceAllMapped(
        RegExp(r'\{([^{}]*\|[^{}]*)\}'),
        (m) => m[1]!.replaceAll('|', ' / '),
      )
      .replaceAll(RegExp(r'[{}]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

BoardWords _drawn(ScriptLine words, int w, int h, {double? until}) {
  final pw = w / 2, ph = h / 2;
  final key = words.childrenOf('at').lastOrNull?.values ?? const {};
  final logo = words.form.id == 'logo';
  final size = _d(words.child('size')?.values['size']) ?? (logo ? 120.0 : 44.0);
  final colour = words.child('colour')?.values['colour'];
  final accent = words.child('accent')?.values['accent'];
  return BoardWords(
    until: until,
    text: logo
        ? '${words.values['logo']}'
        : const {'icon', 'clock', 'curve', 'ribbon'}.contains(words.form.id)
        ? _plain(words)
        : '${words.values['text'] ?? ''}',
    x: 0.5 + (_d(key['x']) ?? 0) / pw,
    y: 0.5 + (_d(key['y']) ?? 0) / ph,
    size: size / pw,
    colour: colour is int ? _hex(colour) : '#111114',
    accent: accent is int ? _hex(accent) : null,
    logo: logo,
    ontoPart: words.child('into') != null || words.child('dock') != null,
  );
}

/// The phones of [scene] at [t] through [camera], in a frame [aspect]
/// wide to its height. The phone's body is 876 points tall (100 points a
/// world unit); the frame shows `2 · distance · tan(fov/2)` units of it.
List<BoardPhone> _phones(
  ScriptLine scene,
  BoardCamera camera,
  double t,
  double aspect,
) {
  final out = <BoardPhone>[];
  final view = 2 * camera.distance * math.tan(camera.fov / 2 * math.pi / 180);
  for (final p in scene.childrenOf('phone')) {
    if (p.child('hidden') != null) continue;
    var x = 0.0, y = 0.0, scale = 1.0, rx = 0.0, ry = 0.0;
    double? opacity;
    for (final k in p.childrenOf('at')) {
      final o = _d(k.values['opacity']);
      // A first key holds back to the start.
      if ((_d(k.values['t']) ?? 0) > t + 1e-6) {
        opacity ??= o;
        break;
      }
      x = _d(k.values['x']) ?? x;
      y = _d(k.values['y']) ?? y;
      scale = _d(k.values['scale']) ?? scale;
      rx = _d(k.values['rotateX']) ?? rx;
      ry = _d(k.values['rotateY']) ?? ry;
      opacity = o ?? opacity;
    }
    // A part gone alone fades the rest of its phone out round it.
    final alone = p.childrenOf('part').any((part) {
      final a = part.child('alone');
      final at = _d(a?.values['at']);
      if (at == null) return false;
      final until = _d(a!.values['until']) ?? double.infinity;
      return t >= at + (_d(a.values['for']) ?? 0.6) - 1e-6 && t < until;
    });
    if (alone) opacity = 0;
    out.add(
      BoardPhone(
        screen: '${p.values['screen'] ?? ''}',
        x: 0.5 + (x / 100 - camera.aimX) / (view * aspect),
        y: 0.5 + (y / 100 + camera.aimY) / view,
        height: 8.76 * scale / view,
        yaw: camera.yaw,
        pitch: camera.pitch,
        opacity: opacity ?? 1,
        turn: math.max(_folded(rx), _folded(ry)),
      ),
    );
  }
  return out;
}

/// How far [degrees] turns a phone from facing the camera's axis, 0 to
/// 90: a half turn faces it again.
double _folded(double degrees) {
  final d = degrees.abs() % 180;
  return d > 90 ? 180 - d : d;
}

/// The join after each of [scenes] (the lines of [root], a film), in the
/// script's order: the join line between it and the next scene, or null
/// for none (a cut), as the film reads them. Never paired by counting the
/// join lines alone: a scene with no join after it would hand its next
/// scene's join to itself, and every join after it would land a scene
/// early.
List<ScriptLine?> _joinsAfter(ScriptLine root, List<ScriptLine> scenes) {
  final out = List<ScriptLine?>.filled(scenes.length, null);
  var scene = -1;
  for (final c in root.children) {
    if (c.form.id == 'scene') {
      scene++;
    } else if (c.form.id.startsWith('join:') &&
        scene >= 0 &&
        scene < out.length) {
      out[scene] = c;
    }
  }
  return out;
}

String _join(ScriptLine join) {
  final kind = join.form.id.substring('join:'.length);
  if (kind == 'cut') return 'Cut';
  final way = join.values['way'];
  final length = _d(join.values['for']);
  final name = '${kind[0].toUpperCase()}${kind.substring(1)}';
  return [
    name,
    if (way != null) '$way',
    if (length != null) '${_n(length)}s',
  ].join(' ');
}

String _ratio(int w, int h) {
  int gcd(int a, int b) => b == 0 ? a : gcd(b, a % b);
  final g = gcd(w, h);
  return '${w ~/ g}:${h ~/ g}';
}

(int, int) _aspectPixels(String aspect) => switch (aspect) {
  '16:9' => (1920, 1080),
  '1:1' => (1080, 1080),
  '4:5' => (1080, 1350),
  '4:3' => (1440, 1080),
  '3:4' => (1080, 1440),
  _ => (1080, 1920),
};

String _hex(int argb) =>
    '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

double? _d(Object? v) => v is num ? v.toDouble() : null;

String _n(double v) =>
    v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

double _r(double v) => (v * 1000).roundToDouble() / 1000;

/// The actions that point at a widget.
const _targeted = {
  'tap', 'touch', 'drag', 'point', 'count', 'badge', 'pill', 'tip', //
  'mark', 'scan', 'check', 'pulse', 'orbit', 'burst', 'select', //
  'redact', 'wave', 'timer', 'hover', 'glow',
};

/// One thing a screen's sketch draws: a block or one of its rows or
/// items, by its id, its words and its seam.
typedef _Drawn = ({String id, String words, String? seam});

List<_Drawn> _sketchItems(Map<Object?, Object?> sketch) {
  final out = <_Drawn>[];
  String low(Object? v) => '${v ?? ''}'.toLowerCase().trim();
  void add(Map<Object?, Object?> m) {
    final words = [
      for (final k in const ['title', 'text', 'value', 'label', 'placeholder'])
        if (m[k] != null) low(m[k]),
      for (final k in const ['sub', 'subtitle'])
        if (m[k] != null) low(m[k]),
    ].join(' ');
    out.add((id: low(m['id']), words: words, seam: m['seam'] as String?));
    for (final k in const ['rows', 'items']) {
      for (final r in (m[k] as List?) ?? const []) {
        if (r is Map) {
          add(r);
        } else {
          out.add((id: '', words: low(r), seam: null));
        }
      }
    }
  }

  for (final b in (sketch['blocks'] as List?) ?? const []) {
    if (b is Map) add(b);
  }
  return out;
}

/// Whether a widget named [name] is on a sketch: a block or row whose id
/// is the name, else (unless [byId]) one whose words are it or hold it,
/// as the render looks a widget up.
bool _finds(List<_Drawn> drawn, String name, {bool byId = false}) {
  final n = name.toLowerCase().trim();
  if (drawn.any((d) => d.id == n)) return true;
  if (byId) return false;
  return drawn.any((d) => d.words == n || d.words.contains(n));
}

/// The board's check: what would not work as written (an action on a
/// widget the screen does not have, typing with no field to land in, a
/// scroll up past the top, words over the phone's screen or off the
/// frame, the phone out of the frame) and what is worth a look (a shot
/// where nothing acts, a phone left small, a screen with no sketch).
List<BoardProblem> _check(
  List<ScriptLine> scenes,
  List<BoardShot> shots,
  List<double> starts,
  List<BoardShape> shapes,
  int w,
  int h,
  Map<String, Object?>? screens,
) {
  final out = <BoardProblem>[];
  final seen = <String>{};
  void add(String message, {int? shot, bool fix = true}) {
    if (seen.add('$shot $message')) {
      out.add(BoardProblem(message, shot: shot, fix: fix));
    }
  }

  final sketches = screens?['screens'];
  final noSketch = <String>{};
  final ar = w / h;
  for (var k = 0; k < shots.length; k++) {
    final shot = shots[k];
    final scene = scenes[shot.scene];
    final a = shot.from - starts[shot.scene], b = shot.to - starts[shot.scene];
    bool inShot(double t) => t >= a - 1e-6 && t < b - 1e-6;
    // The film's opening and closing shots may hold words alone (a title,
    // the end card): the skill keeps those, so they are not flagged.
    final bookend = (k == 0 || k == shots.length - 1) && shot.words.isNotEmpty;
    // A beat of words alone or a part alone is a beat, not an empty shot:
    // only a shot a phone leads (seen, and nothing of it shown alone) has
    // to show the app acting.
    final phoneLed =
        shot.phones.any((p) => p.opacity >= 0.5) &&
        !scene.childrenOf('phone').expand((p) => p.childrenOf('part')).any((
          part,
        ) {
          final alone = _d(part.child('alone')?.values['at']);
          if (alone == null) return false;
          final until =
              _d(part.child('alone')?.values['until']) ?? double.infinity;
          return alone < b - 1e-6 && until > a + 1e-6;
        });
    if (shot.actions.isEmpty && !bookend && phoneLed) {
      add(
        'Nothing happens in the app: give the shot its action (a seam and '
        'an action, a lift, pointing at what changed) or cut it.',
        shot: k,
        fix: false,
      );
    }
    for (final p in scene.childrenOf('phone')) {
      if (p.child('hidden') != null) continue;
      final screen = '${p.values['screen'] ?? ''}';
      final sketch = sketches is Map ? sketches[screen] : null;
      final drawn = sketch is Map ? _sketchItems(sketch) : null;
      if (sketches is Map && drawn == null) noSketch.add(screen);
      var scroll = 0.0;
      void walk(ScriptLine layer, String? own) {
        for (final c in layer.children) {
          final id = c.form.id;
          if (id == 'part') {
            final type = '${c.values['type'] ?? ''}';
            // Alone, a part keeps its size in the app: a card, a photo or a
            // row comes out small in the frame unless it is scaled.
            final alone = _d(c.child('alone')?.values['at']);
            // The camera going into the part frames it: not small.
            final parts = [
              for (final ph in scene.childrenOf('phone'))
                ...ph.childrenOf('part'),
            ];
            final id =
                '${c.child('id')?.values['id'] ?? 'part-${parts.indexOf(c)}'}';
            final framed =
                (scene.child('camera')?.childrenOf('into') ??
                        const <ScriptLine>[])
                    .any((m) => m.values.values.any((v) => '$v' == id));
            if (alone != null &&
                inShot(alone) &&
                !framed &&
                !c
                    .childrenOf('at')
                    .any((key) => (_d(key.values['scale']) ?? 1) > 1.3)) {
              add(
                '$type is shown alone at its size in the app: a card, a '
                'photo or a row reads small on its own. Bring the camera in to '
                'it, or give it `scale` (150% to 250%, as wide as the frame '
                'allows) on a key at or after the `alone`: growing it is the '
                'move to use twice a film at most.',
                shot: k,
                fix: false,
              );
            }
            final lift = _d(c.child('lift')?.values['lift']);
            if (lift != null &&
                inShot(lift) &&
                drawn != null &&
                !_finds(drawn, type, byId: true)) {
              add(
                '$type lifts, but the sketch of $screen has no block with the '
                'id "$type": check the widget\'s class name, or give the '
                'sketch\'s block that id.',
                shot: k,
              );
            }
            walk(c, type);
            continue;
          }
          final at = _d(c.values['at']);
          if (at == null) continue;
          if (id == 'scroll') {
            final by = _d(c.values['by']) ?? 0;
            if (at < a - 1e-6) {
              scroll += by;
            } else if (inShot(at)) {
              scroll += by;
              if (scroll < -1) {
                add(
                  'scroll ${_n(by)} on $screen goes up past the top of the '
                  'screen, so nothing would move: scroll down (a positive '
                  'number) or cut it.',
                  shot: k,
                );
              }
            }
            continue;
          }
          if (!inShot(at) || drawn == null) continue;
          if (id == 'type') {
            final into = '${c.values['into'] ?? 'speech'}';
            final on = c.values['on'] ?? c.values['target'];
            if (!drawn.any((d) => d.seam == into) &&
                (on == null || !_finds(drawn, '$on'))) {
              add(
                'Typing into the "$into" seam, but the sketch of $screen has '
                'no field with that seam, so the words would land nowhere: '
                'type on a screen that has that field, or fix the seam (and '
                'the sketch).',
                shot: k,
              );
            }
            continue;
          }
          if (!_targeted.contains(id)) continue;
          final target = id == 'mark' || id == 'select' || id == 'redact'
              ? (c.values['on'] ?? c.values['text'])
              : (c.values['target'] ??
                    c.values['on'] ??
                    c.values['widget'] ??
                    own);
          if (target == null) continue;
          if (!_finds(drawn, '$target')) {
            add(
              '$id "$target": the sketch of $screen has nothing called that, '
              'so the mark would land nowhere: check the widget\'s words, or '
              'the sketch.',
              shot: k,
            );
          }
        }
      }

      walk(p, null);
    }

    // The words and the phones as the camera ends the shot, in each shape.
    for (final shape in shapes) {
      final out = shape.width / shape.height;
      final fw = ar >= out ? 1.0 : ar / out, fh = ar >= out ? out / ar : 1.0;
      final nudge =
          shape.nudges[shot.sceneName] ?? (x: 0.0, y: 0.0, scale: 1.0);
      final s = nudge.scale;
      final nx = nudge.x / (w / 2) * fw, ny = nudge.y / (h / 2) * fh;
      // A box in the film's frame (fractions), in the shape's.
      (double, double, double, double) inShape(
        double x0,
        double y0,
        double x1,
        double y1,
      ) => (
        0.5 + (x0 - 0.5) * s * fw + nx,
        0.5 + (y0 - 0.5) * s * fh + ny,
        0.5 + (x1 - 0.5) * s * fw + nx,
        0.5 + (y1 - 0.5) * s * fh + ny,
      );
      final where = shapes.length > 1 ? ' in ${shape.name}' : '';
      // The screens a set of phones shows, in this shape: the ones seen,
      // facing the camera.
      List<(double, double, double, double)> screensOf(
        List<BoardPhone> phones,
      ) => [
        for (final p in phones)
          if (p.opacity >= 0.1 && p.turn < 55)
            inShape(
              p.x - p.height * (417 / 876) / ar / 2 * 0.94,
              p.y - p.height / 2 * 0.97,
              p.x + p.height * (417 / 876) / ar / 2 * 0.94,
              p.y + p.height / 2 * 0.97,
            ),
      ];
      final screensAt = <(double, double, double, double)>[];
      for (final p in shot.phones) {
        final ph = p.height, pw = p.height * (417 / 876) / ar;
        final box = inShape(
          p.x - pw / 2 * 0.94,
          p.y - ph / 2 * 0.97,
          p.x + pw / 2 * 0.94,
          p.y + ph / 2 * 0.97,
        );
        // Faded out at this moment: not on screen, so not where it is.
        if (p.opacity < 0.1) continue;
        // Seen edge-on or laid flat (a tunnel's wall): scenery, and not
        // where the flat box says. Its screen is not read, and words may
        // pass over it.
        if (p.turn >= 55) continue;
        screensAt.add(box);
        final cx = (box.$1 + box.$3) / 2, cy = (box.$2 + box.$4) / 2;
        if (cx < 0 || cx > 1 || cy < 0 || cy > 1) {
          add(
            'The phone ${p.screen} is mostly out of the frame$where: bring '
            'the camera\'s '
            'aim back to it.',
            shot: k,
          );
        } else if ((box.$4 - box.$2) < 0.3 && shot.actions.isNotEmpty) {
          add(
            'The phone ${p.screen} is small$where (${((box.$4 - box.$2) * 100).round()} '
            '% of the height): what the app does will be hard to see. Bring '
            'the camera in${where.isEmpty ? '' : ', nudge the scene'}.',
            shot: k,
            fix: false,
          );
        }
      }
      // Two phones over each other read as neither: a look, as a stack in
      // depth can mean it.
      for (var i = 0; i < screensAt.length; i++) {
        for (var j = i + 1; j < screensAt.length; j++) {
          final p = screensAt[i], q = screensAt[j];
          final ix = math.min(p.$3, q.$3) - math.max(p.$1, q.$1);
          final iy = math.min(p.$4, q.$4) - math.max(p.$2, q.$2);
          final smaller = math.min(
            (p.$3 - p.$1) * (p.$4 - p.$2),
            (q.$3 - q.$1) * (q.$4 - q.$2),
          );
          if (ix > 0 && iy > 0 && ix * iy > smaller * 0.15) {
            add(
              'Two phones overlap$where (${(ix * iy / smaller * 100).round()} '
              '% of the smaller one\'s screen): move them apart, or bring one '
              'in as the other goes, so both screens read.',
              shot: k,
              fix: false,
            );
          }
        }
      }
      for (final words in shot.drawn) {
        final maxW = (w / 2 - 48) / (w / 2);
        // The words' box in the frame, a letter reckoned [em] wide. The
        // board knows no face, so it reckons twice: wide (0.56 of the size
        // a letter) for what the words may cover, and by the letters'
        // shapes (a full stop, an i or a space narrower than an m) for
        // whether they leave the frame at all.
        (double, double, double, double) boxOf(double Function(String) em) {
          double bw, bh;
          if (words.logo) {
            bw = words.size;
            bh = words.size * ar;
          } else {
            final plain = words.text.replaceAll(RegExp('[{}]'), '');
            var lines = 0;
            var widest = 0.0;
            for (final line in plain.split('\n')) {
              final width = em(line) * words.size;
              lines += (width / maxW).ceil().clamp(1, 99);
              widest = width > widest ? width : widest;
            }
            bw = widest < maxW ? widest : maxW;
            bh = lines * words.size * 1.08 * ar;
          }
          return inShape(
            words.x - bw / 2,
            words.y - bh / 2,
            words.x + bw / 2,
            words.y + bh / 2,
          );
        }

        // Half an em a letter was too narrow for a bold display face:
        // "Your money, explained." at 40 fitted here and wrapped onto the
        // phone in the render.
        final box = boxOf((line) => line.length * 0.56);
        // "Spend. Say it. Done." at 52 is 447 points wide in a bold
        // geometric face (0.43 em a letter): the wide reckoning wrapped it
        // onto two lines and pushed it off the top at y -460.
        final narrow = boxOf(letterEms);
        bool off((double, double, double, double) b) =>
            b.$1 < -0.03 || b.$3 > 1.03 || b.$2 < -0.03 || b.$4 > 1.03;
        final short = words.logo
            ? 'The ${words.text} logo'
            : '"${_short(words.text)}"';
        if (off(narrow)) {
          add(
            '$short runs off the frame$where: move it in or make it smaller'
            '${where.isEmpty ? '' : ' (or change the scene\'s nudge)'}.',
            shot: k,
          );
        } else if (off(box)) {
          add(
            '$short may run off the frame$where if it wraps onto a second '
            'line in its face: look at a still of it.',
            shot: k,
            fix: false,
          );
        }
        // Going onto a part, it is meant to lie over the phone.
        if (words.ontoPart) continue;
        final area = (box.$3 - box.$1) * (box.$4 - box.$2);
        // The phones at the last moment the words show in the shot: words
        // that go before a phone rises into their place do not cover it.
        final until = words.until;
        final screens = until == null || until >= b - 1e-6
            ? screensAt
            : screensOf(
                _phones(
                  scene,
                  _cameraAt(_cameras(scene), until - 0.02),
                  until - 0.02,
                  ar,
                ),
              );
        for (final sc in screens) {
          final ix =
              (box.$3 < sc.$3 ? box.$3 : sc.$3) -
              (box.$1 > sc.$1 ? box.$1 : sc.$1);
          final iy =
              (box.$4 < sc.$4 ? box.$4 : sc.$4) -
              (box.$2 > sc.$2 ? box.$2 : sc.$2);
          // A tenth: two lines whose second touched the phone's top (its
          // status bar) read badly and were let through at a quarter.
          if (ix > 0 && iy > 0 && ix * iy > area * 0.1) {
            add(
              '$short covers the phone\'s screen$where while both show: '
              'move the words or the camera so both read.',
              shot: k,
            );
          }
        }
      }
    }
  }
  if (noSketch.isNotEmpty) {
    add(
      'No sketch in app_reels/screens.json for ${noSketch.join(', ')}: they '
      'show as placeholders. Sketch them from their code.',
      fix: false,
    );
  }
  return out;
}

String _short(String s) {
  final plain = s.replaceAll(RegExp('[{}]'), '').replaceAll('\n', ' ');
  return plain.length <= 32 ? plain : '${plain.substring(0, 30)}…';
}

/// How many ems wide [line] reckons in a bold sans face, letter by letter:
/// a full stop, an i or a space narrow, an m or a W wide, a capital wider
/// than a small letter. A guess with no face to measure, near a bold
/// geometric face's widths.
double letterEms(String line) {
  var ems = 0.0;
  for (final c in line.runes.map(String.fromCharCode)) {
    ems += switch (c) {
      ' ' => 0.27,
      '.' ||
      ',' ||
      ':' ||
      ';' ||
      "'" ||
      '!' ||
      '|' ||
      'i' ||
      'l' ||
      'j' => 0.28,
      'I' => 0.3,
      'f' || 't' || 'r' => 0.38,
      'm' || 'w' => 0.85,
      'M' || 'W' => 0.95,
      _ when RegExp('[A-Z]').hasMatch(c) => 0.68,
      _ when RegExp('[0-9]').hasMatch(c) => 0.6,
      _ => 0.56,
    };
  }
  return ems;
}
