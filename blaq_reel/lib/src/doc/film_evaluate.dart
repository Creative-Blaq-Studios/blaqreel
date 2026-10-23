// The film at one moment: which scenes show (one, or two through a join),
// each at its own clock's time and how the join moves it, the ground
// behind them, the titles above them, and every morph in flight. Pure, so
// the editor's preview and the render agree; the stage draws each scene
// from evaluate(scene, local) as before.
import 'dart:math' as math;

import 'backdrop.dart';
import 'ease_curve.dart';
import 'evaluate.dart';
import 'film.dart';

/// A scene as the film shows it at a moment: its own time, and how the
/// join (if one is under way) moves it, in fractions of the frame.
class SceneShow {
  /// A scene shown.
  const SceneShow({
    required this.index,
    required this.local,
    this.opacity = 1,
    this.dx = 0,
    this.dy = 0,
    this.scale = 1,
    this.carried = const {},
    this.camera,
  });

  /// The camera it is drawn through, when the join carries the camera
  /// (a crossfade: both scenes share one, eased from this scene's framing
  /// to the next's, so the phone stays one phone and only what is on it
  /// and round it dissolves); null draws it through its own.
  final CameraPose? camera;

  /// Which scene.
  final int index;

  /// Its own clock's time, in seconds (from 0 at its start).
  final double local;

  /// How much of it shows.
  final double opacity;

  /// How far it is moved, in frame widths and heights (a push).
  final double dx, dy;

  /// How much it is enlarged about the frame's centre (a zoom-through).
  final double scale;

  /// Its parts being carried by a morph now.
  final Set<String> carried;

  /// Whether the join leaves it as drawn.
  bool get still =>
      opacity == 1 && dx == 0 && dy == 0 && scale == 1 && camera == null;

  @override
  String toString() =>
      'SceneShow($index at $local, opacity $opacity, dx $dx, dy $dy, '
      'scale $scale, carried $carried, camera $camera)';
}

/// A morph at a moment: [pair] flying from its spot in the scene before
/// (at that scene's [fromLocal]) to its partner's in the scene after (at
/// [toLocal]), [progress] of the way (eased: 0 on the first spot, 1 on
/// the second).
class MorphShow {
  /// A morph in flight.
  const MorphShow(this.pair, this.progress, this.fromLocal, this.toLocal);

  /// The two parts.
  final MorphPair pair;

  /// How far, eased: 0 is exactly the first part's spot, 1 the second's.
  final double progress;

  /// The two scenes' own times now.
  final double fromLocal, toLocal;
}

/// The film at one moment.
class FilmState {
  /// A moment.
  const FilmState({
    required this.t,
    required this.frame,
    required this.scenes,
    required this.ground,
    required this.titles,
    required this.morphs,
    this.join,
    this.progress = 0,
  });

  /// The moment, in seconds on the film's clock, and its frame.
  final double t;

  /// The frame.
  final int frame;

  /// The scenes showing, back to front.
  final List<SceneShow> scenes;

  /// The film's ground, behind every scene with none of its own.
  final Backdrop ground;

  /// The film's titles, back to front.
  final List<TextState> titles;

  /// The morphs in flight.
  final List<MorphShow> morphs;

  /// The join under way, if one is.
  final int? join;

  /// How far through it, 0 to 1 (not eased).
  final double progress;

  /// The scene [i] as shown, or null.
  SceneShow? show(int i) {
    for (final s in scenes) {
      if (s.index == i) return s;
    }
    return null;
  }
}

double _ramp(double a, double b, double x) =>
    ((x - a) / (b - a)).clamp(0.0, 1.0).toDouble();

/// [film] at [t] seconds on its clock (the frame nearest it).
///
/// Through join j, scene j and scene j + 1 both show, each at its own time.
/// The join's progress runs from 0 on the first frame they share to 1 on
/// the last, so a morph starts exactly on its first spot and ends exactly
/// on its partner's; on the frame after, the next scene draws the part
/// itself, where the morph left it.
FilmState evaluateFilm(FilmDoc film, double t) {
  final n = (t * film.fps)
      .round()
      .clamp(0, math.max(0, film.frames - 1))
      .toInt();
  final shows = <SceneShow>[];
  final morphs = <MorphShow>[];
  int? join;
  var progress = 0.0;
  for (var i = 0; i < film.scenes.length; i++) {
    final s = film.startFrame(i), e = film.endFrame(i);
    if (n < s || n >= e) continue;
    shows.add(SceneShow(index: i, local: (n - s) / film.fps));
  }
  if (shows.length == 2) {
    final a = shows[0], b = shows[1];
    final j = a.index;
    final k = film.joinFrames(j);
    final p = k <= 1 ? 1.0 : (n - film.startFrame(b.index)) / (k - 1);
    final jn = film.joins[j];
    final e = jn.ease.curve.transform(p.clamp(0.0, 1.0).toDouble());
    join = j;
    progress = p;
    final pairs = film.morphsAt(j);
    final fromCarried = {for (final m in pairs) m.from.id};
    final toCarried = {for (final m in pairs) m.to.id};
    for (final m in pairs) {
      morphs.add(MorphShow(m, e, a.local, b.local));
    }
    SceneShow out(
      SceneShow s,
      Set<String> carried, {
      double opacity = 1,
      double dx = 0,
      double dy = 0,
      double scale = 1,
      CameraPose? camera,
    }) => SceneShow(
      index: s.index,
      local: s.local,
      opacity: opacity,
      dx: dx,
      dy: dy,
      scale: scale,
      carried: carried,
      camera: camera,
    );
    // Through a crossfade both scenes are seen through one camera, eased
    // from where this scene's has it to where the next scene's has it: the
    // two phones lie exactly on each other, so the phone reads as one
    // while its screen, its parts and the ground dissolve, never as two
    // phones in two places at half strength.
    final carry = jn.kind == JoinKind.crossfade
        ? lerpCamera(
            cameraAt(film.scenes[a.index], a.local),
            cameraAt(film.scenes[b.index], b.local),
            e,
          )
        : null;
    shows
      ..clear()
      ..addAll(switch (jn.kind) {
        // The next scene underneath; this one fades away over it.
        JoinKind.crossfade || JoinKind.cut => [
          out(b, toCarried, camera: carry),
          out(a, fromCarried, opacity: 1 - e, camera: carry),
        ],
        // Both travel the same way: this one off the frame, the next on.
        JoinKind.push => [
          out(a, fromCarried, dx: jn.way.dx * e, dy: jn.way.dy * e),
          out(b, toCarried, dx: jn.way.dx * (e - 1), dy: jn.way.dy * (e - 1)),
        ],
        // The frame flies on into this scene as it fades, and the next
        // comes up to meet it from further back.
        JoinKind.zoomThrough => [
          out(
            b,
            toCarried,
            scale: 0.72 + 0.28 * e,
            opacity: _ramp(0.1, 0.6, e),
          ),
          out(
            a,
            fromCarried,
            scale: 1 + 0.9 * e * e,
            opacity: 1 - _ramp(0.3, 0.8, e),
          ),
        ],
      });
  }
  final ft = n / film.fps;
  return FilmState(
    t: ft,
    frame: n,
    scenes: shows,
    ground: film.groundAt(ft) ?? Backdrop.standard,
    titles: [
      for (final x in film.titles)
        TextState(
          id: x.id,
          text: x.text,
          size: x.size,
          weight: x.weight,
          font: x.font,
          color: x.color,
          visible: x.visible && ft >= x.from && ft < x.to,
          pose: poseAt(x, ft),
          words: x.words,
          t: ft,
          from: x.from,
        ),
    ],
    morphs: morphs,
    join: join,
    progress: progress,
  );
}
