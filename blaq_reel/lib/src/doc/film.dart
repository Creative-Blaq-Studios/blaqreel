// A film (decisions Q7 and Q8): scenes in order, each on its own clock
// from 0 s, joined by a cut, a crossfade, a push or a zoom-through; a film
// level above them on the film's own clock, for what spans scenes (titles,
// the ground, music); and morphs, parts that fly and resize from their
// spot in one scene to their partner's spot in the next while the rest of
// the join plays.
//
//   film "khumio-promo"
//     size 1080×1920
//     fps 30
//     ground #FFF8E7 #FFE9B0
//     title "Bring them in. Then just say it."
//       shows from 0.6s to 15s
//     scene "invite" 9s
//       …
//     crossfade for 0.8s
//     scene "say-it" 11s
//       …
import 'dart:convert';
import 'dart:io';

import 'backdrop.dart';
import 'film_script.dart';
import 'join.dart';
import 'layers.dart';
import 'scene.dart';

export 'join.dart';

/// A ground on the film level: [look] behind every scene that has none of
/// its own, from [from] to [to] on the film's clock.
class FilmGround {
  /// A ground.
  FilmGround(this.look, {this.from = 0, this.to = double.infinity});

  /// What it looks like.
  Backdrop look;

  /// When it starts and ends, in seconds on the film's clock.
  double from, to;

  /// Its layer id on the film level: `ground-<n>`.
  String id(int n) => 'ground-$n';

  /// The ground as a film file holds it.
  Map<String, Object?> toJson() => {
    ...look.toJson(),
    if (from != 0) 'from': jsonNum(from),
    if (to.isFinite) 'to': jsonNum(to),
  };

  /// Reads [toJson]'s form.
  factory FilmGround.fromJson(Map<String, Object?> j) => FilmGround(
    Backdrop.fromJson(j),
    from: (j['from'] as num? ?? 0).toDouble(),
    to: j['to'] == null ? double.infinity : (j['to']! as num).toDouble(),
  );
}

/// Music on the film level. A place kept for step 5 (sound): it is read,
/// written and shown on the timeline, not yet heard in a render.
class MusicClip {
  /// [file] (from the app's folder), from [from] to [to] on the film's
  /// clock.
  MusicClip(this.file, {this.from = 0, this.to = double.infinity});

  /// The audio file.
  String file;

  /// When it plays, in seconds on the film's clock.
  double from, to;

  /// The clip as a film file holds it.
  Map<String, Object?> toJson() => {
    'file': file,
    if (from != 0) 'from': jsonNum(from),
    if (to.isFinite) 'to': jsonNum(to),
  };

  /// Reads [toJson]'s form.
  factory MusicClip.fromJson(Map<String, Object?> j) => MusicClip(
    j['file']! as String,
    from: (j['from'] as num? ?? 0).toDouble(),
    to: j['to'] == null ? double.infinity : (j['to']! as num).toDouble(),
  );
}

/// Two parts that morph across join [join]: [from] in the scene before,
/// [to] in the scene after, paired by their shared [name].
class MorphPair {
  /// A pair.
  const MorphPair(this.name, this.join, this.from, this.to);

  /// The name they share.
  final String name;

  /// Which join (scene [join] to scene `join + 1`).
  final int join;

  /// The part in the scene before, and its partner in the scene after.
  final PartLayer from, to;

  @override
  String toString() => 'MorphPair($name, join $join, ${from.id} → ${to.id})';
}

/// A film: scenes on their own clocks, the joins between them, and the
/// film level above them. A lone scene file is a film of one scene
/// ([isFilm] false), written back as a scene.
class FilmDoc {
  /// A film of [scenes], joined by [joins] (one fewer than the scenes;
  /// missing ones are cuts).
  FilmDoc({
    required this.name,
    required this.width,
    required this.height,
    required this.fps,
    required this.scenes,
    List<SceneJoin>? joins,
    List<TextLayer>? titles,
    List<FilmGround>? grounds,
    List<MusicClip>? music,
    this.isFilm = true,
  }) : joins = joins ?? [],
       titles = titles ?? [],
       grounds = grounds ?? [],
       music = music ?? [] {
    tidy();
  }

  /// A lone scene, as a film of one.
  factory FilmDoc.of(SceneDoc scene) => FilmDoc(
    name: scene.name,
    width: scene.width,
    height: scene.height,
    fps: scene.fps,
    scenes: [scene],
    isFilm: false,
  );

  /// The film file format this writes (format 2 is a lone scene's).
  static const format = 3;

  /// Its name: the files it renders are named after it.
  String name;

  /// The frame, in pixels, and frames per second: every scene's.
  int width, height, fps;

  /// The scenes, in order.
  final List<SceneDoc> scenes;

  /// The joins: [joins] `[i]` hands scene i over to scene i + 1.
  final List<SceneJoin> joins;

  /// Words over every scene, on the film's clock.
  final List<TextLayer> titles;

  /// Grounds behind the scenes that have none of their own, on the film's
  /// clock.
  final List<FilmGround> grounds;

  /// Music, on the film's clock (step 5 plays it).
  final List<MusicClip> music;

  /// Whether the file is a film (else a lone scene's).
  bool isFilm;

  /// Every scene's frame and rate made the film's, and exactly one join
  /// between each pair of scenes.
  void tidy() {
    for (final s in scenes) {
      s
        ..width = width
        ..height = height
        ..fps = fps;
    }
    while (joins.length < scenes.length - 1) {
      joins.add(SceneJoin());
    }
    if (scenes.isNotEmpty && joins.length > scenes.length - 1) {
      joins.removeRange(scenes.length - 1, joins.length);
    }
  }

  // ── Time ──────────────────────────────────────────────────────────────

  /// How many frames join [j]'s two scenes overlap: its length in frames,
  /// no more than either scene can give (the scene before keeps a frame of
  /// its own after the join before it).
  int joinFrames(int j) {
    final join = joins[j];
    if (join.isCut) return 0;
    final n = (join.length * fps).round();
    final before = scenes[j].frames - (j > 0 ? joinFrames(j - 1) : 0) - 1;
    final after = scenes[j + 1].frames - 1;
    return n.clamp(0, before < after ? before : after).clamp(0, 1 << 30);
  }

  /// The film frame scene [i] starts on.
  int startFrame(int i) {
    var n = 0;
    for (var k = 0; k < i; k++) {
      n += scenes[k].frames - joinFrames(k);
    }
    return n;
  }

  /// The film frame after scene [i]'s last.
  int endFrame(int i) => startFrame(i) + scenes[i].frames;

  /// How many frames the film has.
  int get frames => scenes.isEmpty ? 0 : endFrame(scenes.length - 1);

  /// When scene [i] starts on the film's clock, in seconds.
  double start(int i) => startFrame(i) / fps;

  /// When scene [i] ends on the film's clock, in seconds.
  double end(int i) => endFrame(i) / fps;

  /// How long the film runs, in seconds.
  double get duration => frames / fps;

  /// When frame [n] is drawn, in seconds.
  double frameTime(int n) => n / fps;

  /// When frame [n] is drawn.
  Duration frameAt(int n) => Duration(microseconds: (n * 1e6 / fps).round());

  /// [t] moved to the frame nearest it.
  double snap(double t) => (t * fps).round() / fps;

  /// The scene showing at film time [t] that an edit there belongs to:
  /// the one starting latest at or before it (the incoming scene, through
  /// a join).
  int sceneAt(double t) {
    final n = (t * fps).round();
    var at = 0;
    for (var i = 0; i < scenes.length; i++) {
      if (startFrame(i) <= n) at = i;
    }
    return at;
  }

  /// The scene called [name], or null.
  SceneDoc? scene(String name) {
    for (final s in scenes) {
      if (s.name == name) return s;
    }
    return null;
  }

  /// A name for a new scene, from [base]: [base], else `base-2`, `base-3` …
  String freeName(String base) {
    if (scene(base) == null) return base;
    var n = 2;
    while (scene('$base-$n') != null) {
      n++;
    }
    return '$base-$n';
  }

  // ── The film level ───────────────────────────────────────────────────

  /// The film level's layers, in the editor's order: the titles.
  List<DocLayer> get layers => [...titles];

  /// The film-level layer called [id], or null.
  DocLayer? layer(String id) {
    for (final l in titles) {
      if (l.id == id) return l;
    }
    return null;
  }

  /// The ground behind scenes with none of their own at [t]: the last of
  /// [grounds] covering it, or null (the standard ground).
  Backdrop? groundAt(double t) {
    Backdrop? out;
    for (final g in grounds) {
      if (t >= g.from && t < g.to) out = g.look;
    }
    return out;
  }

  /// Swaps grounds by [swaps]: a scene's name to its new ground, or
  /// `film` to one ground under the whole film. What a render is given in
  /// BLAQ_REEL_GROUNDS.
  void swapGrounds(Map<String, Backdrop> swaps) {
    for (final e in swaps.entries) {
      if (e.key == 'film') {
        grounds
          ..clear()
          ..add(FilmGround(e.value));
        continue;
      }
      final s = scene(e.key);
      if (s == null) {
        throw ArgumentError.value(e.key, 'scene', 'no scene of that name');
      }
      s.ground = e.value;
    }
  }

  // ── Morphs ───────────────────────────────────────────────────────────

  /// The parts that morph across join [j]: each part of the scene before
  /// with a morph name, and the first part of the scene after with the
  /// same name (each partner taken once). None across a cut.
  List<MorphPair> morphsAt(int j) {
    if (j < 0 || j >= joins.length || joinFrames(j) == 0) return const [];
    final a = scenes[j], b = scenes[j + 1];
    final taken = <String>{};
    final out = <MorphPair>[];
    for (final p in a.parts) {
      final m = p.morph;
      if (m == null) continue;
      for (final q in b.parts) {
        if (q.morph == m && !taken.contains(q.id)) {
          taken.add(q.id);
          out.add(MorphPair(m, j, p, q));
          break;
        }
      }
    }
    return out;
  }

  /// Every morph in the film, join by join.
  List<MorphPair> get morphs => [
    for (var j = 0; j < joins.length; j++) ...morphsAt(j),
  ];

  /// Parts that could be paired across join [j]: the same widget on the
  /// same screen in both scenes, neither paired yet. What the editor
  /// offers to pair by itself.
  List<(PartLayer, PartLayer)> pairable(int j) {
    if (j < 0 || j >= joins.length) return const [];
    final a = scenes[j], b = scenes[j + 1];
    final out = <(PartLayer, PartLayer)>[];
    final taken = <String>{};
    for (final p in a.parts) {
      if (p.morph != null) continue;
      for (final q in b.parts) {
        if (q.morph != null || taken.contains(q.id)) continue;
        if (q.type == p.type &&
            q.index == p.index &&
            a.phoneOf(p).screen == b.phoneOf(q).screen) {
          taken.add(q.id);
          out.add((p, q));
          break;
        }
      }
    }
    return out;
  }

  // ── Files ────────────────────────────────────────────────────────────

  /// Reads the file at [path]: a film's or a lone scene's script (`.reel`),
  /// or JSON (a film's, format 3, or any scene's, to import it).
  factory FilmDoc.load(String path) {
    final text = File(path).readAsStringSync();
    if (SceneDoc.isScript(path)) return filmFromScript(text, file: path);
    return FilmDoc.fromJson((jsonDecode(text) as Map).cast<String, Object?>());
  }

  /// Reads a film's (or a lone scene's) script; throws a ScriptException
  /// when it cannot be read.
  factory FilmDoc.fromScript(String source) => filmFromScript(source);

  /// The film as its script (a lone scene's as a scene).
  String toScript() => filmToScript(this);

  /// Writes the film to [path]: as its script for a `.reel` (keeping the
  /// file's notes), else as JSON.
  void save(String path) => SceneDoc.isScript(path)
      ? saveFilmScript(this, path)
      : File(path).writeAsStringSync(encode());

  /// Reads a film file's JSON, or a scene's (as a film of one).
  factory FilmDoc.fromJson(Map<String, Object?> j) {
    if (j['scenes'] == null) return FilmDoc.of(SceneDoc.fromJson(j));
    final size = (j['size'] as List? ?? const [1080, 1920]).cast<num>();
    final titles = j['titles'] as List? ?? const [];
    return FilmDoc(
      name: j['name']! as String,
      width: size[0].toInt(),
      height: size[1].toInt(),
      fps: (j['fps'] as num? ?? 30).toInt(),
      scenes: [
        for (final s in j['scenes']! as List)
          SceneDoc.fromJson({
            'format': SceneDoc.format,
            'size': size,
            'fps': j['fps'] ?? 30,
            ...(s! as Map).cast<String, Object?>(),
          }),
      ],
      joins: [
        for (final s in j['joins'] as List? ?? const [])
          SceneJoin.fromJson((s! as Map).cast<String, Object?>()),
      ],
      titles: [
        for (var i = 0; i < titles.length; i++)
          readTextJson(
            (titles[i]! as Map).cast<String, Object?>(),
            i,
            prefix: 'title',
          ),
      ],
      grounds: [
        for (final g in j['grounds'] as List? ?? const [])
          FilmGround.fromJson((g! as Map).cast<String, Object?>()),
      ],
      music: [
        for (final m in j['music'] as List? ?? const [])
          MusicClip.fromJson((m! as Map).cast<String, Object?>()),
      ],
    );
  }

  /// The film file's JSON; a lone scene's is the scene's own.
  Map<String, Object?> toJson() {
    if (!isFilm) return scenes.single.toJson();
    return {
      'format': format,
      'name': name,
      'size': [width, height],
      'fps': fps,
      if (grounds.isNotEmpty) 'grounds': [for (final g in grounds) g.toJson()],
      if (titles.isNotEmpty)
        'titles': [for (final t in titles) writeTextJson(t)],
      if (music.isNotEmpty) 'music': [for (final m in music) m.toJson()],
      'scenes': [
        for (final s in scenes)
          {...s.toJson()}
            ..remove('format')
            ..remove('size')
            ..remove('fps'),
      ],
      'joins': [for (final j in joins) j.toJson()],
    };
  }

  /// The film file's text.
  String encode() =>
      '${const JsonEncoder.withIndent('  ').convert(toJson())}\n';

  /// A copy with nothing shared.
  FilmDoc copy() => FilmDoc.fromJson(
    (jsonDecode(jsonEncode(toJson())) as Map).cast<String, Object?>(),
  )..isFilm = isFilm;

  /// Makes this film [other] in place (an undo step put back), keeping
  /// each scene object whose name is still there, so whatever holds a
  /// scene draws the change without being handed a new one. [other] is
  /// used up.
  void assign(FilmDoc other) {
    name = other.name;
    width = other.width;
    height = other.height;
    fps = other.fps;
    isFilm = other.isFilm;
    final kept = {for (final s in scenes) s.name: s};
    final next = <SceneDoc>[];
    for (final s in other.scenes) {
      final mine = kept.remove(s.name);
      if (mine == null) {
        next.add(s);
      } else {
        mine.assign(s);
        next.add(mine);
      }
    }
    scenes
      ..clear()
      ..addAll(next);
    joins
      ..clear()
      ..addAll(other.joins);
    titles
      ..clear()
      ..addAll(other.titles);
    grounds
      ..clear()
      ..addAll(other.grounds);
    music
      ..clear()
      ..addAll(other.music);
    tidy();
  }
}
