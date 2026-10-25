// The film at one moment: which scenes show (one, or two through a join),
// each at its own clock's time and how the join moves it, the ground
// behind them, the titles above them, and every morph in flight. Pure, so
// the editor's preview and the render agree; the stage draws each scene
// from evaluate(scene, local) as before.
import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'backdrop.dart';
import 'ease_curve.dart';
import 'evaluate.dart';
import 'film.dart';

/// A scene opening out of the one before it (an iris or a wipe): through
/// [shape] (an iris's is the part's own), from [part] of scene [from] (null:
/// the frame's middle), [progress] of the way (eased: 0 a point, 1 past the
/// frame's edges).
class SceneOpening {
  /// An opening.
  const SceneOpening({
    required this.kind,
    required this.progress,
    required this.from,
    this.shape = WipeShape.circle,
    this.part,
    this.way = PushWay.left,
    this.colours = const [],
  });

  /// An iris, a wipe, a pour or rings.
  final JoinKind kind;

  /// For a pour or rings, which way it travels.
  final PushWay way;

  /// For a pour, its band's colours (ARGB), leading edge first; empty for
  /// the kit's accent.
  final List<int> colours;

  /// How far it has opened.
  final double progress;

  /// The scene before, whose part it opens from.
  final int from;

  /// A wipe's shape.
  final WipeShape shape;

  /// The part it opens from, or null for the frame's middle.
  final String? part;
}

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
    this.blur = 0,
    this.smear = Offset.zero,
    this.carried = const {},
    this.camera,
    this.opening,
    this.turn = 0,
  });

  /// How far it is turned about the frame's centre, in degrees (rings).
  final double turn;

  /// A smear along the way it moves (a whip): a blur's sigma across and
  /// down, in the frame's points.
  final Offset smear;

  /// How it opens out of the scene before (an iris or a wipe), or null.
  final SceneOpening? opening;

  /// How out of focus it is, a blur's sigma in the frame's points (a blur
  /// join).
  final double blur;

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
      opacity == 1 &&
      dx == 0 &&
      dy == 0 &&
      scale == 1 &&
      blur == 0 &&
      smear == Offset.zero &&
      camera == null &&
      opening == null &&
      turn == 0;

  @override
  String toString() =>
      'SceneShow($index at $local, opacity $opacity, dx $dx, dy $dy, '
      'scale $scale, blur $blur, carried $carried, camera $camera)';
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

/// How out of focus a blur join takes its scenes, at the softest: a blur's
/// sigma in the frame's points.
const joinBlur = 22.0;

/// How smeared a whip's scenes are as they pass fastest: a blur's sigma
/// along the way, in the frame's points.
const whipSmear = 46.0;

/// A whip's ease: a quintic in and out, so it leaves and arrives slowly
/// and passes the middle very fast.
double _whip(double x) =>
    x < 0.5 ? 16 * x * x * x * x * x : 1 - math.pow(-2 * x + 2, 5) / 2;

double _ramp(double a, double b, double x) =>
    ((x - a) / (b - a)).clamp(0.0, 1.0).toDouble();

/// [film] at [t] seconds on its clock: which scenes show is the frame
/// nearest's, and each scene's clock, the join's progress and the titles
/// run on from it by however far [t] is past that frame (a motion blur's
/// drawings between frames).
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
  // How far past frame n, in frames (a frame's own moment, to a hair, is
  // the frame itself).
  final past = t * film.fps - n;
  final sub = past.abs() < 1e-3 ? 0.0 : past.clamp(-0.5, 0.5).toDouble();
  final shows = <SceneShow>[];
  final morphs = <MorphShow>[];
  int? join;
  var progress = 0.0;
  for (var i = 0; i < film.scenes.length; i++) {
    final s = film.startFrame(i), e = film.endFrame(i);
    if (n < s || n >= e) continue;
    shows.add(SceneShow(index: i, local: (n - s + sub) / film.fps));
  }
  if (shows.length == 2) {
    final a = shows[0], b = shows[1];
    final j = a.index;
    final k = film.joinFrames(j);
    final p = k <= 1 ? 1.0 : (n + sub - film.startFrame(b.index)) / (k - 1);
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
      double blur = 0,
      Offset smear = Offset.zero,
      CameraPose? camera,
      SceneOpening? opening,
      double turn = 0,
    }) => SceneShow(
      opening: opening,
      turn: turn,
      smear: smear,
      index: s.index,
      local: s.local,
      opacity: opacity,
      dx: dx,
      dy: dy,
      scale: scale,
      blur: blur,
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
        // A whip: both scenes travel the way a push does, on a sharp ease
        // (slow away, fast through the middle, slow onto the next), smeared
        // along the way by how fast they go.
        JoinKind.whip => () {
          final w = _whip(p.clamp(0.0, 1.0).toDouble());
          final speed = math.pow(math.sin(math.pi * w), 2).toDouble();
          final smear = Offset(
            whipSmear * speed * jn.way.dx.abs(),
            whipSmear * speed * jn.way.dy.abs(),
          );
          return [
            out(
              a,
              fromCarried,
              dx: jn.way.dx * w,
              dy: jn.way.dy * w,
              smear: smear,
            ),
            out(
              b,
              toCarried,
              dx: jn.way.dx * (w - 1),
              dy: jn.way.dy * (w - 1),
              smear: smear,
            ),
          ];
        }(),
        // The next scene on top, seen through a shape that opens out of a
        // part of this one (an iris) or grows from the middle (a wipe),
        // past the frame's edges; this one presses a touch closer as it
        // opens.
        JoinKind.iris || JoinKind.wipe => [
          out(a, fromCarried, scale: 1 + 0.12 * e),
          out(
            b,
            toCarried,
            scale: 1.06 - 0.06 * e,
            opening: SceneOpening(
              kind: jn.kind,
              progress: e,
              from: a.index,
              shape: jn.shape,
              part: jn.part,
            ),
          ),
        ],
        // A glossy band of colour flows across: this scene under its
        // leading edge, the next opening behind its trailing edge.
        JoinKind.pour => [
          out(a, fromCarried),
          out(
            b,
            toCarried,
            opening: SceneOpening(
              kind: jn.kind,
              progress: p.clamp(0.0, 1.0).toDouble(),
              from: a.index,
              way: jn.way,
              colours: jn.colours,
            ),
          ),
        ],
        // Rings slide across; this scene slips away under them and the
        // next rides in on one, tilted, straightening as it lands.
        JoinKind.rings => [
          out(
            a,
            fromCarried,
            dx: jn.way.dx * 0.35 * e,
            dy: jn.way.dy * 0.35 * e,
            opacity: 1 - _ramp(0.1, 0.55, e),
          ),
          out(
            b,
            toCarried,
            dx: -jn.way.dx * 0.45 * (1 - e),
            dy: -jn.way.dy * 0.45 * (1 - e),
            turn: -ringsTilt * (1 - e),
            opacity: _ramp(0.25, 0.6, e),
            opening: SceneOpening(
              kind: jn.kind,
              progress: p.clamp(0.0, 1.0).toDouble(),
              from: a.index,
              way: jn.way,
            ),
          ),
        ],
        // This scene goes soft and a touch closer as it fades; the next
        // comes sharp out of a blur, settling from a touch further back.
        // The two are softest as they cross, so neither reads as doubled.
        JoinKind.blur => [
          out(
            b,
            toCarried,
            blur: joinBlur * (1 - _ramp(0.35, 1, e)),
            scale: 0.97 + 0.03 * e,
            opacity: _ramp(0.2, 0.65, e),
          ),
          out(
            a,
            fromCarried,
            blur: joinBlur * _ramp(0, 0.65, e),
            scale: 1 + 0.04 * e,
            opacity: 1 - _ramp(0.35, 0.8, e),
          ),
        ],
      });
  }
  final ft = (n + sub) / film.fps;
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
          behind: x.behind,
          logo: x.logo,
          appear: x.appear,
          appearAt: x.appearAt ?? x.from,
        ),
    ],
    morphs: morphs,
    join: join,
    progress: progress,
  );
}

/// How far the next scene of a rings join is turned as it arrives, in
/// degrees; it straightens as it lands.
const double ringsTilt = 12;
