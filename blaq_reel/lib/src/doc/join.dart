// How one scene of a film hands over to the next: a cut, a crossfade, a
// push, a zoom-through or a blur, how long the two overlap, and how it eases.
//
// Pure Dart: the scene script's words for joins come from here too.
import 'ease.dart';

/// How one scene hands over to the next.
enum JoinKind {
  /// The next scene starts at once.
  cut('cut', 'Cut', 'the next scene starts at once'),

  /// This scene fades out over the next.
  crossfade('crossfade', 'Crossfade', 'this scene fades out over the next'),

  /// The next scene pushes this one off the frame.
  push('push', 'Push', 'the next scene pushes this one off the frame'),

  /// The frame flies forward through this scene into the next.
  zoomThrough(
    'zoom-through',
    'Zoom through',
    'the frame flies forward through this scene into the next',
  ),

  /// This scene goes out of focus as the next comes into it.
  blur(
    'blur',
    'Blur',
    'this scene goes out of focus as the next comes sharp out of a blur',
  ),

  /// The next scene opens out of a part of this one, as if through it.
  iris(
    'iris',
    'Iris',
    'the next scene opens out of a part of this one, as if through it',
  ),

  /// A shape grows from the middle (or from a part) past the frame's edges,
  /// and the next scene is inside it.
  wipe(
    'wipe',
    'Wipe',
    'a shape grows past the frame\'s edges and the next scene is inside it',
  ),

  /// The camera whips sideways, smeared, and stops on the next scene.
  whip(
    'whip',
    'Whip',
    'the camera whips sideways, smeared, and stops on the next scene',
  ),

  /// A thick, glossy band of colour flows in from one side, covers the
  /// frame, and flows on to leave the next scene.
  pour(
    'pour',
    'Pour',
    'a glossy band of colour flows across and leaves the next scene',
  ),

  /// Large thin rings slide across the frame and the next scene arrives
  /// riding one of them, tilted, then straightens.
  rings(
    'rings',
    'Rings',
    'thin rings slide across and the next scene rides in on one',
  );

  /// Whether it goes one way (a push, a whip, a pour, rings).
  bool get hasWay =>
      this == push || this == whip || this == pour || this == rings;

  const JoinKind(this.word, this.label, this.about);

  /// How the script and the scene file write it.
  final String word;

  /// How the editor shows it.
  final String label;

  /// What it does.
  final String about;

  /// The join written [w], or null.
  static JoinKind? tryParse(String? w) {
    for (final k in values) {
      if (k.word == w) return k;
    }
    return null;
  }
}

/// Which way a push moves the two scenes.
enum PushWay {
  /// Both move left: the next comes in from the right.
  left(
    'left',
    'both scenes move left: the next comes in from the right',
    -1,
    0,
  ),

  /// Both move right: the next comes in from the left.
  right(
    'right',
    'both scenes move right: the next comes in from the left',
    1,
    0,
  ),

  /// Both move up: the next comes in from below.
  up('up', 'both scenes move up: the next comes in from below', 0, -1),

  /// Both move down: the next comes in from above.
  down('down', 'both scenes move down: the next comes in from above', 0, 1);

  const PushWay(this.word, this.about, this.dx, this.dy);

  /// How it is written.
  final String word;

  /// What it does.
  final String about;

  /// The way they travel, in frames (x right, y down).
  final double dx, dy;

  /// The way written [w], or left.
  static PushWay parse(String? w) =>
      values.firstWhere((v) => v.word == w, orElse: () => left);
}

/// The shape a wipe grows.
enum WipeShape {
  /// A circle.
  circle('circle', 'a circle'),

  /// A four-pointed sparkle, like a glyph between words.
  star('star', 'a four-pointed sparkle'),

  /// A square turned on its point.
  diamond('diamond', 'a square on its point');

  const WipeShape(this.word, this.about);

  /// How it is written.
  final String word;

  /// What it is.
  final String about;

  /// The shape written [w], or a circle.
  static WipeShape parse(String? w) =>
      values.firstWhere((v) => v.word == w, orElse: () => circle);
}

/// The join between a scene and the next: what kind, how long the two
/// overlap, which way a push goes, and how the hand-over eases.
class SceneJoin {
  /// A join; a cut by default.
  SceneJoin({
    this.kind = JoinKind.cut,
    this.length = 0,
    this.way = PushWay.left,
    this.ease = DocEase.smooth,
    this.shape = WipeShape.circle,
    this.part,
    this.colours = const [],
  });

  /// For a pour, its colours across the band (ARGB), leading edge first;
  /// empty is the kit's accent.
  List<int> colours;

  /// For a wipe, its shape.
  WipeShape shape;

  /// For an iris, the part of the scene before it opens through; for a
  /// wipe, the part it grows from (null: the frame's middle).
  String? part;

  /// What kind of join.
  JoinKind kind;

  /// How long the two scenes overlap, in seconds (none for a cut).
  double length;

  /// For a push, which way.
  PushWay way;

  /// How the hand-over moves.
  DocEase ease;

  /// Whether the next scene simply starts.
  bool get isCut => kind == JoinKind.cut || length <= 0;

  /// The join as a film file holds it.
  Map<String, Object?> toJson() => {
    'kind': kind.word,
    if (kind != JoinKind.cut) 'length': _num(length),
    if (kind.hasWay) 'way': way.word,
    if (colours.isNotEmpty)
      'colours': [
        for (final c in colours)
          '#${(c & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}',
      ],
    if (kind == JoinKind.wipe) 'shape': shape.word,
    if (kind == JoinKind.iris || kind == JoinKind.wipe) 'part': ?part,
    if (ease != DocEase.smooth) 'ease': ease.key,
  };

  /// Reads [toJson]'s form.
  factory SceneJoin.fromJson(Map<String, Object?> j) => SceneJoin(
    kind: JoinKind.tryParse(j['kind'] as String?) ?? JoinKind.cut,
    length: (j['length'] as num? ?? 0).toDouble(),
    way: PushWay.parse(j['way'] as String?),
    ease: DocEase.parse(j['ease'] as String?),
    shape: WipeShape.parse(j['shape'] as String?),
    part: j['part'] as String?,
    colours: [
      for (final c in j['colours'] as List? ?? const [])
        0xFF000000 | int.parse('$c'.replaceFirst('#', ''), radix: 16),
    ],
  );

  /// A copy.
  SceneJoin copy() => SceneJoin(
    kind: kind,
    length: length,
    way: way,
    ease: ease,
    shape: shape,
    part: part,
    colours: [...colours],
  );
}

num _num(double v) {
  final r = (v * 1e6).round() / 1e6;
  return r == r.roundToDouble() ? r.round() : r;
}
