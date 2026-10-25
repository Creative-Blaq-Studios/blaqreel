// Cues BlaqReel suggests from what happens in a film (step 5, decision
// Q12 "Cues A"): a tap is a soft tick, each letter typed a key click, a
// part leaving the glass a rise, a join between scenes a whoosh.
//
// A suggestion is an ordinary cue with an `auto <origin>` naming what it
// came from, so it is moved, swapped and deleted like any other; the
// editor offers back any suggestion that is not in the film (Restore).
//
// Origins:
// - `<layer id>.action-<n>`: that layer's nth app action, from 0 (a tap,
//   or a run of typing);
// - `<part id>.lift`: the part leaving the glass;
// - `join-<n>`: the film's nth join.
//
// Scenes' cues are on the scene's clock (they move with it); joins' on the
// film's. A cue suggested from typing plays once a letter (see
// [typingTimes]), shifted by however far the cue has been moved from the
// typing's start.
import 'dart:math' as math;

import '../doc/action.dart';
import '../doc/film.dart';
import '../doc/layers.dart';
import '../doc/scene.dart';

/// The sound suggested for each kind of moment. Built-in names
/// (`Sfx.sources`); an app's own `app_reels/sound/<name>.wav` takes the
/// name's place when it has one.
abstract final class CueSounds {
  /// A press on a widget.
  static const tap = 'tick';

  /// A letter typed.
  static const key = 'key';

  /// A part leaving the glass.
  static const lift = 'rise';

  /// A pill or a badge popping on.
  static const pop = 'pop';

  /// A check drawing itself: done.
  static const done = 'chime';

  /// One scene giving way to the next.
  static const join = 'whoosh';

  /// How long the whoosh runs: it is placed so its loudest moment, its
  /// middle, falls on the join's middle.
  static const joinLength = 0.75;
}

/// Key clicks come no closer together than this, in seconds: typing faster
/// than 22 letters a second clicks on every few letters, as a fast typist
/// sounds, rather than buzzing.
const minKeyGap = 0.045;

/// A cue BlaqReel suggests: [sound] at [at] seconds on the clock of scene
/// [scene] (-1: the film's), suggested from [origin].
class SuggestedCue {
  /// A suggestion.
  const SuggestedCue(this.scene, this.at, this.sound, this.origin);

  /// Whose clock it is on: a scene's index, or -1 for the film's.
  final int scene;

  /// When it plays.
  final double at;

  /// What plays.
  final String sound;

  /// What it was suggested from.
  final String origin;

  /// The cue it becomes.
  CueClip toClip() => CueClip(sound: sound, at: at, origin: origin);

  @override
  String toString() => 'SuggestedCue($scene, $at, $sound, $origin)';
}

/// Every cue [film] suggests, the film's first, then each scene's, each in
/// time order.
List<SuggestedCue> suggestCues(FilmDoc film) => [
  for (var j = 0; j < film.joins.length; j++)
    if (film.joins[j].kind != JoinKind.cut && film.joinFrames(j) > 0)
      SuggestedCue(-1, _joinCueAt(film, j), CueSounds.join, 'join-$j'),
  for (var i = 0; i < film.scenes.length; i++) ...sceneSuggestions(film, i),
];

/// When the whoosh of join [j] starts, on the film's clock: its middle on
/// the join's middle, never before the film starts, on a whole frame.
double _joinCueAt(FilmDoc film, int j) {
  final start = film.startFrame(j + 1) / film.fps;
  final mid = start + film.joinFrames(j) / film.fps / 2;
  return film.snap(math.max(0, mid - CueSounds.joinLength / 2));
}

/// The cues scene [i] of [film] suggests, in time order: one per tap and
/// per run of typing, and one per part that leaves the glass (but not a
/// part that arrives by a morph: the join's whoosh is its sound).
List<SuggestedCue> sceneSuggestions(FilmDoc film, int i) {
  final scene = film.scenes[i];
  final arrives = <String>{
    if (i > 0)
      for (final m in film.morphsAt(i - 1)) m.to.id,
  };
  final out = <SuggestedCue>[];
  for (final layer in scene.layers) {
    for (var n = 0; n < layer.actions.length; n++) {
      final a = layer.actions[n];
      final origin = '${layer.id}.action-$n';
      switch (a.kind) {
        case ActionKind.tap || ActionKind.touch:
          out.add(SuggestedCue(i, a.at, CueSounds.tap, origin));
        case ActionKind.type:
          if (a.text.isNotEmpty) {
            out.add(SuggestedCue(i, a.at, CueSounds.key, origin));
          }
        case ActionKind.pill:
          out.add(SuggestedCue(i, a.at, CueSounds.pop, origin));
        case ActionKind.check:
          out.add(
            SuggestedCue(i, a.at + a.length * 0.5, CueSounds.done, origin),
          );
        case ActionKind.scroll ||
            ActionKind.drag ||
            ActionKind.point ||
            ActionKind.count ||
            ActionKind.badge ||
            ActionKind.tip ||
            ActionKind.mark ||
            ActionKind.scan ||
            ActionKind.pulse ||
            ActionKind.orbit ||
            ActionKind.clip ||
            ActionKind.select ||
            ActionKind.redact ||
            ActionKind.wave ||
            ActionKind.timer ||
            ActionKind.hover ||
            ActionKind.glow:
          break;
        case ActionKind.burst:
          out.add(SuggestedCue(i, a.at, CueSounds.done, origin));
      }
    }
    if (layer is PartLayer && !arrives.contains(layer.id) && _rises(layer)) {
      out.add(SuggestedCue(i, layer.lift, CueSounds.lift, '${layer.id}.lift'));
    }
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  return out;
}

/// Whether [part] leaves the glass: some key of its path, from its lift
/// on, is above it.
bool _rises(PartLayer part) =>
    part.path.any((k) => k.t >= part.lift && k.at.z > 1);

/// The action or part an origin names in [scene]: (layer, action index),
/// the action index null for a lift. Null when it is gone.
(DocLayer, int?)? originIn(SceneDoc scene, String origin) {
  final dot = origin.lastIndexOf('.');
  if (dot < 0) return null;
  final id = origin.substring(0, dot);
  final what = origin.substring(dot + 1);
  for (final l in scene.layers) {
    if (l.id != id) continue;
    if (what == 'lift') return l is PartLayer ? (l, null) : null;
    final m = RegExp(r'^action-(\d+)$').firstMatch(what);
    if (m == null) return null;
    final n = int.parse(m[1]!);
    return n < l.actions.length ? (l, n) : null;
  }
  return null;
}

/// When an origin's moment is, on its clock: the action's start, the
/// part's lift, or for a join the suggested whoosh's start. Null when the
/// origin is gone. Where a moved cue's guide points.
double? originTime(FilmDoc film, int scene, String origin) {
  final join = RegExp(r'^join-(\d+)$').firstMatch(origin);
  if (join != null) {
    final j = int.parse(join[1]!);
    return j < film.joins.length ? _joinCueAt(film, j) : null;
  }
  if (scene < 0 || scene >= film.scenes.length) return null;
  final found = originIn(film.scenes[scene], origin);
  if (found == null) return null;
  final (layer, n) = found;
  return n == null ? (layer as PartLayer).lift : layer.actions[n].at;
}

/// The times, on its clock, that a cue suggested from typing plays at:
/// once per letter typed (spaces too, as a keyboard sounds), the first as
/// the typing starts, but never closer than [minKeyGap]. All moved by
/// [offset], how far the cue sits from the typing's start.
List<double> typingTimes(ActionClip typing, {double offset = 0}) {
  final n = typing.text.length;
  if (n == 0) return [typing.at + offset];
  final gap = typing.length <= 0 ? 0.0 : typing.length / n;
  final every = gap >= minKeyGap || gap == 0 ? 1 : (minKeyGap / gap).ceil();
  return [for (var k = 0; k < n; k += every) typing.at + offset + k * gap];
}

/// The suggestions [film] makes that it does not hold (none of its cues
/// in the same place came from that origin): what Restore offers back.
List<SuggestedCue> missingSuggestions(FilmDoc film) {
  bool held(SuggestedCue s) {
    final cues = s.scene < 0
        ? film.sound.cues
        : film.scenes[s.scene].sound.cues;
    return cues.any((c) => c.origin == s.origin);
  }

  return [
    for (final s in suggestCues(film))
      if (!held(s)) s,
  ];
}

/// Adds every suggestion [film] does not hold yet to its cues (each where
/// it belongs, after the cues already there). Returns how many it added.
int addSuggestions(FilmDoc film, [List<SuggestedCue>? only]) {
  final add = only ?? missingSuggestions(film);
  for (final s in add) {
    (s.scene < 0 ? film.sound.cues : film.scenes[s.scene].sound.cues).add(
      s.toClip(),
    );
  }
  return add.length;
}
