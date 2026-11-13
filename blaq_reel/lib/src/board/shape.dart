// The film's shape, measured from its script: what fills the frame moment
// by moment, how long a beat lasts, how many changes carry something
// from one beat into the next, what parks, and whether the grounds can be
// seen to move. `review` checks a film against these before anyone sees
// a draft (TECHNIQUES.md → Variety; SKILL.md → step 5).
//
// The template every agent fell into (a caption at the top over an
// upright phone, a scene a feature, a new join between every pair of
// scenes) scores badly on all of them; the house reference (no hard cuts,
// a beat about every 2 s, words and parts alone about half the time)
// scores well. The thresholds were set against both, and against films a
// person approved.
part of 'board.dart';

/// What fills the frame at a moment, the first that fits: the mark, a part
/// of the app on its own, a flat screen, one phone, several phones, words
/// alone, or none of these (the ground).
enum ShapeSubject {
  /// The app's logo.
  mark,

  /// A part of a screen alone, becoming another, or held in words.
  part,

  /// A screen with no phone round it (`frame none`).
  screen,

  /// One phone.
  phone,

  /// Two or more phones.
  phones,

  /// Words with no phone under them.
  words,

  /// Only the ground.
  scenery,
}

/// A stretch where a phone or a part holds still: no move, no turn, no
/// change of size, the camera still too.
typedef ShapeParked = ({String what, String scene, double from, double to});

/// A moving ground and how far apart its colours are in lightness.
typedef ShapeGround = ({String where, String pattern, double gap});

/// A film's shape (see the file's head).
class FilmShape {
  /// A shape.
  const FilmShape({
    required this.duration,
    required this.shares,
    required this.captionOverPhone,
    required this.longestCaption,
    required this.beats,
    required this.boundaries,
    required this.carried,
    required this.wholeFrameJoins,
    required this.joinKinds,
    required this.parked,
    required this.grounds,
    required this.movingGround,
    required this.hasIdea,
    required this.hasActs,
    this.beatSpread = 1,
    this.centreGrows = 0,
    this.techniques = const {},
  });

  /// How many times each technique is used: a part alone, the camera into
  /// a part, a becomes, a focus pull, an orbit, an explode, a fan, a dock.
  final Map<String, int> techniques;

  /// How much beat lengths vary: their standard deviation over their mean
  /// (the house reference about 0.6; beats all alike, near 0).
  final double beatSpread;

  /// How many times a part goes alone and grows (to the centre or not):
  /// one move, the one cold-start agents repeat.
  final int centreGrows;

  /// How long the film runs, in seconds.
  final double duration;

  /// Each subject's share of the film, 0 to 1.
  final Map<ShapeSubject, double> shares;

  /// The share of the film a phone is the subject with words over it.
  final double captionOverPhone;

  /// The longest stretch of words over a phone, in seconds.
  final double longestCaption;

  /// How many beats: stretches of one subject (a stretch under 0.5 s joins
  /// the next).
  final int beats;

  /// How many changes of beat, and how many of them carry something over.
  final int boundaries, carried;

  /// Joins that change the whole frame (a push, a whip, rings, a pour, a
  /// zoom-through, a cut with nothing in common), and their kinds.
  final int wholeFrameJoins;

  /// The kinds of [wholeFrameJoins].
  final Set<String> joinKinds;

  /// Stretches where something holds still too long.
  final List<ShapeParked> parked;

  /// Each moving ground.
  final List<ShapeGround> grounds;

  /// The share of the film on a moving ground, 0 to 1.
  final double movingGround;

  /// Whether the script opens with its plan: an `// Idea:` remark and at
  /// least one `// Act` remark.
  final bool hasIdea, hasActs;

  /// A subject's share.
  double share(ShapeSubject s) => shares[s] ?? 0;

  /// Words alone and parts alone together.
  double get alone => share(ShapeSubject.words) + share(ShapeSubject.part);

  /// One phone or several as the subject.
  double get phone => share(ShapeSubject.phone) + share(ShapeSubject.phones);

  /// How long a beat lasts on average, in seconds.
  double get meanBeat => beats == 0 ? duration : duration / beats;

  /// The share of changes that carry, 0 to 1 (1 when there are none).
  double get carryShare => boundaries == 0 ? 1 : carried / boundaries;

  /// It as JSON, for a report.
  Map<String, Object?> toJson() => {
    'duration': _r(duration),
    'shares': {for (final e in shares.entries) e.key.name: _r(e.value)},
    'captionOverPhone': _r(captionOverPhone),
    'longestCaption': _r(longestCaption),
    'beats': beats,
    'meanBeat': _r(meanBeat),
    'boundaries': boundaries,
    'carried': carried,
    'wholeFrameJoins': wholeFrameJoins,
    'joinKinds': joinKinds.toList(),
    'parked': [
      for (final p in parked)
        {'what': p.what, 'scene': p.scene, 'from': p.from, 'to': p.to},
    ],
    'grounds': [
      for (final g in grounds)
        {'where': g.where, 'pattern': g.pattern, 'gap': _r(g.gap)},
    ],
    'movingGround': _r(movingGround),
    'hasIdea': hasIdea,
    'hasActs': hasActs,
    'beatSpread': _r(beatSpread),
    'centreGrows': centreGrows,
    'techniques': techniques,
  };
}

/// The longest a beat should last on average, in seconds, at [pace]
/// (`calm`, `steady` or `punchy`; steady when it is anything else).
double shapeBeatLimit(String? pace) => switch (pace) {
  'punchy' => 2.5,
  'calm' => 6,
  _ => 4,
};

/// The shape of the film in [source] (a `.reel`), or a [FormatException]
/// naming the script's first error.
FilmShape filmShapeOf(String source) {
  final board = boardOf(source);
  final root = parseScript(source).root!;
  final film = root.form.id == 'film';
  final scenes = film ? root.childrenOf('scene').toList() : [root];
  final joins = _joinsAfter(root, scenes);
  final titles = film ? root.childrenOf('title').toList() : <ScriptLine>[];
  final aspect = board.width / board.height;
  final filmGround = _ground(root);
  final lengths = [for (final s in scenes) _d(s.values['length']) ?? 6];
  const step = 0.1;
  final n = math.max(1, (board.duration / step).round());

  // What fills the frame at each step, and who it is.
  final kinds = <ShapeSubject>[];
  final ids = <String>[];
  // The words on screen at each step.
  final said = <String>[];
  final sceneAt = <int>[];
  final caption = <bool>[];
  final screensAt = <Set<String>>[];
  var moving = 0;
  for (var k = 0; k < n; k++) {
    final t = (k + 0.5) * step;
    var i = 0;
    while (i + 1 < scenes.length && board.starts[i + 1] <= t + 1e-9) {
      i++;
    }
    final scene = scenes[i];
    final local = t - board.starts[i];
    final length = lengths[i];
    final camera = _cameraAt(_cameras(scene), local);
    final ground = (_ground(scene) ?? filmGround)?.pattern ?? '';
    if (ground.isNotEmpty) moving++;

    final words = <ScriptLine>[
      ...scene.childrenOf('text').where((w) => _showsAt(w, local, length)),
      ...titles.where((w) => _showsAt(w, t, board.duration)),
    ];
    final partWords = words.where(
      (w) => '${w.values['text']}'.contains('[part-'),
    );
    final plainWords = words.where(
      (w) => !'${w.values['text']}'.contains('[part-'),
    );
    final logo = scene
        .childrenOf('logo')
        .any((l) => _showsAt(l, local, length));

    String? part;
    final visible = <String>[];
    var flat = false;
    final phones = scene.childrenOf('phone').toList();
    // A part by its id: its own `id`, else `part-<n>`, its place among the
    // scene's parts. Two parts of one type are two subjects.
    final sceneParts = [for (final ph in phones) ...ph.childrenOf('part')];
    for (var p = 0; p < phones.length; p++) {
      final phone = phones[p];
      for (final pt in phone.childrenOf('part')) {
        final alone = pt.child('alone');
        final a = _d(alone?.values['at']);
        final u = _d(alone?.values['until']) ?? double.infinity;
        final b = pt.child('becomes');
        final ba = _d(b?.values['at']);
        final bf = _d(b?.values['for']) ?? 0.8;
        if ((a != null && local >= a && local < u) ||
            (ba != null && local >= ba && local < ba + bf)) {
          part ??=
              '${pt.child('id')?.values['id'] ?? 'part-${sceneParts.indexOf(pt)}'}';
        }
      }
      if (phone.child('hidden') != null) continue;
      final box = _phoneAt(phone, local, camera, aspect);
      if (box.opacity < 0.5 ||
          box.x < -0.15 ||
          box.x > 1.15 ||
          box.y < -0.15 ||
          box.y > 1.15) {
        continue;
      }
      visible.add('$i:$p:${phone.values['screen']}');
      if ('${phone.child('frame')?.values['frame']}' == 'none') flat = true;
    }
    if (part == null && partWords.isNotEmpty) {
      part = '${partWords.first.values['text']}';
    }

    final (kind, id) = logo
        ? (ShapeSubject.mark, 'logo')
        : part != null
        ? (ShapeSubject.part, '$i:$part')
        : visible.isNotEmpty && flat
        ? (ShapeSubject.screen, visible.join(','))
        : visible.length == 1
        ? (ShapeSubject.phone, visible.single)
        : visible.length > 1
        ? (ShapeSubject.phones, visible.join(','))
        : plainWords.isNotEmpty
        ? (ShapeSubject.words, '$i:${plainWords.first.values['text']}')
        : (ShapeSubject.scenery, '$i');
    kinds.add(kind);
    ids.add(id);
    said.add(words.map((w) => '${w.values['text']}').join('|'));
    sceneAt.add(i);
    caption.add(
      (kind == ShapeSubject.phone || kind == ShapeSubject.phones) &&
          plainWords.isNotEmpty,
    );
    screensAt.add({
      for (final v in visible)
        v.substring(v.indexOf(':', v.indexOf(':') + 1) + 1),
    });
  }

  final shares = <ShapeSubject, double>{};
  for (final s in kinds) {
    shares[s] = (shares[s] ?? 0) + 1 / n;
  }
  var captions = 0, run = 0, longest = 0;
  for (final c in caption) {
    if (c) {
      captions++;
      run++;
      longest = math.max(longest, run);
    } else {
      run = 0;
    }
  }

  // Runs of one subject (for what carries), and beats: runs of one
  // subject with the same words on screen (for how long a beat lasts; a
  // new line is a new beat). A run under 0.5 s joins the next.
  List<({int from, int to})> runsBy(bool Function(int a, int b) same) {
    final runs = <({int from, int to})>[];
    for (var k = 0; k < n; k++) {
      if (runs.isEmpty || !same(runs.last.from, k)) {
        runs.add((from: k, to: k + 1));
      } else {
        runs[runs.length - 1] = (from: runs.last.from, to: k + 1);
      }
    }
    final out = <({int from, int to})>[];
    for (final r in runs) {
      if (out.isNotEmpty && (out.last.to - out.last.from) * step < 0.5) {
        out[out.length - 1] = (from: out.last.from, to: r.to);
      } else {
        out.add(r);
      }
    }
    return out;
  }

  bool sameSubject(int a, int b) =>
      ids[a] == ids[b] && sceneAt[a] == sceneAt[b];
  final subjects = runsBy(sameSubject);
  final beats = runsBy((a, b) => sameSubject(a, b) && said[a] == said[b]);

  // Each change of beat: does something carry across it?
  var boundaries = 0, carried = 0;
  for (var b = 1; b < subjects.length; b++) {
    final k = subjects[b].from;
    final before = k - 1;
    boundaries++;
    final i0 = sceneAt[before], i1 = sceneAt[k];
    if (i0 == i1) {
      final local = k * step - board.starts[i0];
      final stays = ids[before]
          .split(',')
          .toSet()
          .intersection(ids[k].split(',').toSet())
          .isNotEmpty;
      final phoneStays =
          screensAt[before].isNotEmpty &&
          screensAt[k].isNotEmpty &&
          _visiblePhones(
            ids[before],
          ).intersection(_visiblePhones(ids[k])).isNotEmpty;
      if (stays ||
          phoneStays ||
          (kinds[before] == ShapeSubject.words &&
              kinds[k] == ShapeSubject.words) ||
          _carriesNear(scenes[i0], local)) {
        carried++;
      }
    } else {
      final join = joins[i0];
      final kind = join?.form.id.substring(5) ?? 'cut';
      final same = screensAt[before].intersection(screensAt[k]).isNotEmpty;
      final carriesInto =
          _carriesNear(scenes[i0], lengths[i0] - 0.05) ||
          _carriesNear(scenes[i1], 0.05);
      final carries = switch (kind) {
        'iris' || 'blur' || 'morph' => true,
        'wipe' => join!.values['from'] != null,
        'crossfade' || 'cut' => same || carriesInto,
        _ => false,
      };
      if (carries) carried++;
    }
  }
  var whole = 0;
  final wholeKinds = <String>{};
  for (var i = 0; i + 1 < scenes.length; i++) {
    final kind = joins[i]?.form.id.substring(5) ?? 'cut';
    if (const {
      'push',
      'whip',
      'rings',
      'pour',
      'zoom-through',
      'cut',
    }.contains(kind)) {
      whole++;
      wholeKinds.add(kind);
    }
  }

  // What parks: a phone or a part keyed the same way more than 1.5 s
  // apart, with the camera still, outside the film's last 2.5 s.
  final parked = <ShapeParked>[];
  for (var i = 0; i < scenes.length; i++) {
    final scene = scenes[i];
    final cams = _cameras(scene);
    final name = '${scene.values['name'] ?? 'scene ${i + 1}'}';
    for (final phone in scene.childrenOf('phone')) {
      if (phone.child('hidden') != null) continue;
      final moves = _moving(phone);
      final keys = phone.childrenOf('at').toList()
        ..sort(
          (a, b) => (_d(a.values['t']) ?? 0).compareTo(_d(b.values['t']) ?? 0),
        );
      final spans = <(double, double)>[];
      if (keys.isEmpty) {
        spans.add((0, lengths[i]));
      } else {
        for (var k = 0; k + 1 < keys.length; k++) {
          if (_sameKey(keys[k], keys[k + 1])) {
            spans.add((
              _d(keys[k].values['t']) ?? 0,
              _d(keys[k + 1].values['t']) ?? 0,
            ));
          }
        }
        spans.add((_d(keys.last.values['t']) ?? 0, lengths[i]));
      }
      for (var (a, b) in spans) {
        final end = board.starts[i] + b;
        final filmEnd = board.duration - 2.5;
        if (end > filmEnd) b = math.max(a, filmEnd - board.starts[i]);
        if (b - a <= 1.5) continue;
        if (_cameraMoves(cams, a, b)) continue;
        if (moves.any((m) => m.$1 < b && m.$2 > a)) continue;
        final box = _phoneAt(
          phone,
          (a + b) / 2,
          _cameraAt(cams, (a + b) / 2),
          aspect,
        );
        if (box.opacity < 0.5) continue;
        parked.add((
          what: 'phone ${phone.values['screen']}',
          scene: name,
          from: _r(board.starts[i] + a),
          to: _r(board.starts[i] + b),
        ));
      }
    }
  }

  // The grounds that move, and how far apart their colours are.
  final grounds = <ShapeGround>[];
  void ground(ScriptLine owner, String where) {
    final g = _ground(owner);
    if (g == null || g.pattern.isEmpty || g.colours.length < 2) return;
    final l = [for (final c in g.colours) _lightness(c)];
    var gap = 0.0;
    for (final v in l.skip(1)) {
      gap = math.max(gap, (v - l.first).abs());
    }
    grounds.add((where: where, pattern: g.pattern, gap: gap));
  }

  if (film) ground(root, 'the film');
  for (final s in scenes) {
    ground(s, 'scene "${s.values['name'] ?? ''}"');
  }

  // How much beat lengths vary.
  final lengthsOf = [for (final b in beats) (b.to - b.from) * step];
  var spread = 1.0;
  if (lengthsOf.length > 1) {
    final mean = lengthsOf.reduce((a, b) => a + b) / lengthsOf.length;
    final variance =
        lengthsOf.map((l) => (l - mean) * (l - mean)).reduce((a, b) => a + b) /
        lengthsOf.length;
    spread = mean == 0 ? 0 : math.sqrt(variance) / mean;
  }

  // The move cold starts repeat: a part alone, grown (glided to the
  // centre or not).
  // A part another becomes arrives through that hand-on: not counted.
  var centreGrows = 0;
  for (final scene in scenes) {
    // A part's id: its own `id`, else `part-<n>`, its place among the
    // scene's parts from 0.
    final parts = [
      for (final phone in scene.childrenOf('phone'))
        ...phone.childrenOf('part'),
    ];
    String idOf(ScriptLine pt) =>
        '${pt.child('id')?.values['id'] ?? 'part-${parts.indexOf(pt)}'}';
    final targets = {
      for (final pt in parts)
        if (pt.child('becomes') case final b?) '${b.values['into']}',
    };
    for (final phone in scene.childrenOf('phone')) {
      for (final pt in phone.childrenOf('part')) {
        if (targets.contains(idOf(pt))) continue;
        final alone = pt.child('alone');
        final at = _d(alone?.values['at']);
        // Glided to the centre or left in its slot: the same move when it
        // grows.
        if (at == null) continue;
        final grows = pt.childrenOf('at').any((k) {
          final t = _d(k.values['t']) ?? 0;
          return (_d(k.values['scale']) ?? 1) > 1.2 &&
              t >= at - 0.2 &&
              t <= at + 1.5;
        });
        if (grows) centreGrows++;
      }
    }
  }

  // How often each technique is used, film-wide.
  final techniques = <String, int>{};
  void count(String name) => techniques[name] = (techniques[name] ?? 0) + 1;
  for (final scene in scenes) {
    for (final m
        in scene.child('camera')?.childrenOf('into') ?? const <ScriptLine>[]) {
      if (!m.values.values.any(
        (v) => '$v' == 'screen' || '$v'.startsWith('phone'),
      )) {
        count('the camera into a part');
      }
    }
    for (final f
        in scene.child('camera')?.childrenOf('focus') ?? const <ScriptLine>[]) {
      if (f.values.isNotEmpty) count('a focus pull');
    }
    void walk(ScriptLine l) {
      for (final c in l.children) {
        switch (c.form.id) {
          case 'alone':
            count('a part alone');
          case 'becomes':
            count('a part becoming another');
          case 'orbit':
            count('an orbit');
          case 'explode':
            count('an explode');
          case 'fan':
            count('a fan');
          case 'dock':
            count('a dock');
        }
        walk(c);
      }
    }

    walk(scene);
  }

  return FilmShape(
    techniques: techniques,
    beatSpread: spread,
    centreGrows: centreGrows,
    duration: board.duration,
    shares: shares,
    captionOverPhone: captions / n,
    longestCaption: longest * step,
    beats: beats.length,
    boundaries: boundaries,
    carried: carried,
    wholeFrameJoins: whole,
    joinKinds: wholeKinds,
    parked: parked,
    grounds: grounds,
    movingGround: moving / n,
    hasIdea: RegExp(r'^\s*//\s*Idea\s*:', multiLine: true).hasMatch(source),
    hasActs: RegExp(r'^\s*//\s*Act\b', multiLine: true).hasMatch(source),
  );
}

/// What [shape] says to fix and to look at, for a film at [pace] in
/// [style] (`device showcase` and `walkthrough` lead with the phone).
List<BoardProblem> shapeProblems(
  FilmShape shape, {
  String? pace,
  String? style,
}) {
  final out = <BoardProblem>[];
  String pc(double v) => '${(v * 100).round()} %';
  final phoneLed = style == 'device showcase' || style == 'walkthrough';
  if (!shape.hasIdea || !shape.hasActs) {
    out.add(
      const BoardProblem(
        'The script has no plan: open it with `// Idea:`, `// Hook:`, '
        '`// Thread:` and an `// Act …` remark with a row a beat (SKILL.md → '
        'step 5, item 4), then write the film to it.',
      ),
    );
  }
  final limit = shapeBeatLimit(pace);
  if (shape.meanBeat > limit + 1e-6) {
    out.add(
      BoardProblem(
        'Beats last ${shape.meanBeat.toStringAsFixed(1)} s on average '
        '(${shape.beats} in ${shape.duration.toStringAsFixed(0)} s; '
        '${_n(limit)} s at most at ${pace ?? 'steady'}): change what fills '
        'the frame more often: words alone, a part alone, the camera into a '
        'part, a second phone.',
      ),
    );
  }
  if (!phoneLed && shape.phone >= 0.75) {
    out.add(
      BoardProblem(
        'A phone is the subject ${pc(shape.phone)} of the film: give beats '
        'to words alone, a part alone or a flat screen (35 % or less is the '
        'aim).',
      ),
    );
  } else if (shape.phone > (phoneLed ? 0.6 : 0.35)) {
    out.add(
      BoardProblem(
        'A phone is the subject ${pc(shape.phone)} of the film '
        '(${phoneLed ? 60 : 35} % or less is the aim).',
        fix: false,
      ),
    );
  }
  if (shape.captionOverPhone >= 0.55) {
    out.add(
      BoardProblem(
        'Words sit over a phone ${pc(shape.captionOverPhone)} of the film: '
        'give the words beats of their own (the phone hidden or not yet in), '
        'or let them hold a part; over a phone, a label of 1.5 s at most.',
      ),
    );
  } else if (shape.captionOverPhone > 0.1 || shape.longestCaption > 1.5) {
    out.add(
      BoardProblem(
        'Words sit over a phone ${pc(shape.captionOverPhone)} of the film, '
        'the longest stretch ${shape.longestCaption.toStringAsFixed(1)} s '
        '(10 % and 1.5 s is the aim).',
        fix: false,
      ),
    );
  }
  if (shape.alone < 0.35 && !phoneLed) {
    out.add(
      BoardProblem(
        'Words alone and parts alone fill ${pc(shape.alone)} of the film '
        '(35 % or more is the aim).',
        fix: false,
      ),
    );
  }
  if (shape.beats >= 6 && shape.beatSpread < 0.4) {
    out.add(
      BoardProblem(
        'Beats are all about the same length (they vary by '
        '${(shape.beatSpread * 100).round()} %; the house reference by about '
        '60 %): hold one beat 3 to 5 s in each act, and run two or three '
        'under 1.2 s.',
        fix: false,
      ),
    );
  }
  if (shape.centreGrows > 2) {
    out.add(
      BoardProblem(
        'The same move ${shape.centreGrows} times: a part going alone and '
        'growing. Twice a film at most: let other beats enter, '
        'act and hand on another way (a flat screen laid back, phones as '
        'scenery, the camera into a part, words that become a part).',
        fix: false,
      ),
    );
  }
  for (final e in shape.techniques.entries) {
    if (e.value > 4) {
      out.add(
        BoardProblem(
          '${e.key[0].toUpperCase()}${e.key.substring(1)} ${e.value} times: a '
          'favourite move becomes the film. Four times at most; give those '
          'beats another way in or out.',
          fix: false,
        ),
      );
    }
  }
  if (shape.boundaries > 0 && shape.carryShare < 0.6) {
    out.add(
      BoardProblem(
        '${shape.carried} of ${shape.boundaries} changes carry something '
        'into the next beat (60 % at least): a part that becomes the next, '
        'words that hold a part, the camera into a part, an iris or a wipe '
        'from a part, a blur hand-over, the same phone staying.',
      ),
    );
  }
  if (shape.wholeFrameJoins > math.max(1, shape.duration / 8) ||
      shape.joinKinds.length > 3) {
    out.add(
      BoardProblem(
        '${shape.wholeFrameJoins} whole-frame joins of '
        '${shape.joinKinds.length} kinds (${shape.joinKinds.join(', ')}): '
        'keep them for the change of act, three a film and two kinds at most.',
        fix: false,
      ),
    );
  }
  for (final p in shape.parked.take(4)) {
    out.add(
      BoardProblem(
        '${p.what} in ${p.scene} holds still from ${_n(p.from)} s to '
        '${_n(p.to)} s with the camera still: key it to keep moving (a slow '
        'turn, a drift), or move the camera.',
      ),
    );
  }
  // One problem a ground: scenes that share a pattern and its gap share it.
  final faint = <String, List<ShapeGround>>{};
  for (final g in shape.grounds) {
    if (const {'studio', 'set', 'stage'}.contains(g.pattern) || g.gap >= 15) {
      continue;
    }
    (faint['${g.pattern} ${g.gap.round()}'] ??= []).add(g);
  }
  for (final gs in faint.values) {
    final where = gs.length == 1
        ? gs.single.where
        : gs.length <= 3
        ? gs.map((g) => g.where).join(', ')
        : '${gs.take(2).map((g) => g.where).join(', ')} and ${gs.length - 2} more';
    out.add(
      BoardProblem(
        'The ${gs.first.pattern} ground of $where barely shows: its colours '
        'are ${gs.first.gap.toStringAsFixed(0)} L* apart (15 at least). Put '
        "the app's accent or a deeper tone among them.",
      ),
    );
  }
  if (shape.movingGround < 0.7) {
    out.add(
      BoardProblem(
        'Only ${pc(shape.movingGround)} of the film is on a moving ground: '
        'give each act a ground that moves (drift, mesh, silk, aurora).',
        fix: false,
      ),
    );
  }
  return out;
}

bool _showsAt(ScriptLine words, double t, double length) {
  final shows = words.child('shows');
  final from = _d(shows?.values['from']) ?? 0;
  final to = _d(shows?.values['to']) ?? length;
  return t >= from && t < to;
}

/// The phones' screens in a beat's id (`scene:phone:screen,…`).
Set<String> _visiblePhones(String id) => {
  for (final v in id.split(','))
    if (RegExp(r'^\d+:\d+:').hasMatch(v)) v,
};

/// A phone at [t] on its scene's clock: its keys followed in a straight
/// line between them, placed in the frame as the board places it.
({double x, double y, double opacity}) _phoneAt(
  ScriptLine phone,
  double t,
  BoardCamera camera,
  double aspect,
) {
  double value(String name, double fallback) {
    final keys = [
      for (final k in phone.childrenOf('at'))
        if (_d(k.values[name]) != null)
          (t: _d(k.values['t']) ?? 0, v: _d(k.values[name])!),
    ]..sort((a, b) => a.t.compareTo(b.t));
    if (keys.isEmpty) return fallback;
    if (t <= keys.first.t) return keys.first.v;
    for (var i = 0; i + 1 < keys.length; i++) {
      final a = keys[i], b = keys[i + 1];
      if (t <= b.t) {
        final k = b.t - a.t <= 1e-9 ? 1.0 : (t - a.t) / (b.t - a.t);
        return a.v + (b.v - a.v) * k;
      }
    }
    return keys.last.v;
  }

  final view = 2 * camera.distance * math.tan(camera.fov / 2 * math.pi / 180);
  return (
    x: 0.5 + (value('x', 0) / 100 - camera.aimX) / (view * aspect),
    y: 0.5 + (value('y', 0) / 100 + camera.aimY) / view,
    opacity: value('opacity', 1),
  );
}

/// Whether two keys put a phone in the same place, turned the same way at
/// the same size.
bool _sameKey(ScriptLine a, ScriptLine b) {
  for (final name in const [
    'x',
    'y',
    'z',
    'rotateX',
    'rotateY',
    'rotateZ',
    'scale',
  ]) {
    final va = _d(a.values[name]), vb = _d(b.values[name]);
    if (va == null && vb == null) continue;
    if ((va ?? 0) - (vb ?? 0) != 0) return false;
  }
  return true;
}

/// When a phone moves by something other than its keys: a preset, an
/// orbit, an explode, a spin, as (from, to) on its scene's clock.
List<(double, double)> _moving(ScriptLine phone) => [
  for (final c in phone.children)
    if (c.form.id != 'at' &&
        c.form.id != 'part' &&
        _d(c.values['at']) != null &&
        !const {
          'tap',
          'touch',
          'type',
          'scroll',
          'mark',
          'ring',
          'pulse',
          'glow',
          'count',
          'pill',
          'tip',
          'badge',
        }.contains(c.form.id))
      (_d(c.values['at'])!, _d(c.values['at'])! + (_d(c.values['for']) ?? 1)),
];

/// Whether the camera moves between [a] and [b]: a turn or tilt of a
/// degree, a tenth of its distance, or its aim.
bool _cameraMoves(List<BoardCamera> keys, double a, double b) {
  for (var k = 0; k < 4; k++) {
    final c0 = _cameraAt(keys, a + (b - a) * k / 4);
    final c1 = _cameraAt(keys, a + (b - a) * (k + 1) / 4);
    if ((c0.yaw - c1.yaw).abs() >= 1 ||
        (c0.pitch - c1.pitch).abs() >= 1 ||
        (c0.distance - c1.distance).abs() >= c0.distance * 0.03 ||
        (c0.aimX - c1.aimX).abs() >= 0.05 ||
        (c0.aimY - c1.aimY).abs() >= 0.05 ||
        (c0.fov - c1.fov).abs() >= 1) {
      return true;
    }
  }
  return false;
}

/// Whether a line in [scene] hands one beat to the next near [t]: a part
/// that becomes another or goes on alone, the camera into or out of a
/// part, words holding a part, a dock, a ribbon into a bar, a focus pull,
/// a blur hand-over, the mark appearing from a part.
bool _carriesNear(ScriptLine scene, double t) {
  var found = false;
  void walk(ScriptLine l) {
    if (found) return;
    final id = l.form.id;
    final carries =
        const {
          'becomes',
          'alone',
          'flows',
          'dock',
          'into',
          'out-of',
          'focus',
          'morph',
          'appear',
          'preset:blur in',
          'preset:blur out',
          'preset:turn in',
          'preset:step in',
        }.contains(id) ||
        (id == 'text' && '${l.values['text']}'.contains('[part-'));
    if (carries) {
      final shows = l.child('shows');
      final at =
          _d(l.values['at']) ??
          _d(l.child('reveal')?.values['at']) ??
          _d(shows?.values['from']) ??
          _d(l.values['t']);
      final until = _d(l.values['until']);
      final len = _d(l.values['for']) ?? 0.8;
      for (final m in [at, until]) {
        if (m != null && t >= m - 0.6 && t <= m + len + 0.3) found = true;
      }
      if (id == 'text') {
        final to = _d(shows?.values['to']);
        if (to != null && (t - to).abs() <= 0.7) found = true;
      }
    }
    for (final c in l.children) {
      walk(c);
    }
  }

  walk(scene);
  return found;
}

/// CIE L* (0 to 100) of a `#rrggbb` colour.
double _lightness(String hex) {
  final v = int.parse(hex.substring(1), radix: 16);
  double lin(int c) {
    final s = c / 255;
    return s <= 0.04045
        ? s / 12.92
        : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
  }

  final y =
      0.2126 * lin((v >> 16) & 0xFF) +
      0.7152 * lin((v >> 8) & 0xFF) +
      0.0722 * lin(v & 0xFF);
  return y <= 0.008856 ? 903.3 * y : 116 * math.pow(y, 1 / 3).toDouble() - 16;
}
