// What a scene stands on (decision Q7): a flat colour, a gradient top to
// bottom, a picture filling the frame, or nothing (a see-through render).
// It is its own layer under the scene, so it can be swapped for another,
// even at render time (BLAQ_REEL_GROUNDS), without touching the scene.
import 'dart:ui' show Color;

import '../ground_pattern.dart';
import 'color.dart';

/// How a ground moves: a [pattern] drawn over its gradient in [colours]
/// (up to three; left empty, taken from the gradient), at [speed], with
/// film [grain] and a pulse on the [beat]. Everything it draws is a
/// function of the film's time and the [seed].
class GroundMove {
  /// A move.
  const GroundMove(
    this.pattern, {
    this.colours = const [],
    this.speed = 1,
    this.grain = 0,
    this.beat,
    this.seed = 7,
    this.at,
    this.length,
  });

  /// What it draws.
  final GroundPattern pattern;

  /// What moves: up to three colours.
  final List<Color> colours;

  /// How fast: 1 is the pattern's own pace.
  final double speed;

  /// Film grain over the ground, 0 to 1.
  final double grain;

  /// A soft pulse of the first colour on every beat, at this tempo; null for
  /// none.
  final double? beat;

  /// Picks the bokeh's discs, the silk's folds, the tiles that light.
  final int seed;

  /// For a pattern that changes once (a bloom): when it does, in seconds
  /// on the ground's clock; null for never.
  final double? at;

  /// How long that change takes, in seconds; null for its own (0.9 s).
  final double? length;

  /// The move as a scene file holds it.
  Map<String, Object?> toJson() => {
    'pattern': pattern.key,
    if (colours.isNotEmpty) 'colours': [for (final c in colours) colorHex(c)],
    if (speed != 1) 'speed': speed,
    if (grain != 0) 'grain': grain,
    'beat': ?beat,
    if (seed != 7) 'seed': seed,
    'at': ?at,
    'for': ?length,
  };

  /// Reads [toJson]'s form; null when there is none or its pattern is not
  /// known.
  static GroundMove? fromJson(Object? j) {
    if (j is! Map) return null;
    final m = j.cast<String, Object?>();
    final pattern = GroundPattern.tryParse(m['pattern'] as String?);
    if (pattern == null) return null;
    return GroundMove(
      pattern,
      colours: [
        for (final c in m['colours'] as List? ?? const []) parseColorHex('$c'),
      ],
      speed: (m['speed'] as num? ?? 1).toDouble(),
      grain: (m['grain'] as num? ?? 0).toDouble(),
      beat: (m['beat'] as num?)?.toDouble(),
      seed: (m['seed'] as num? ?? 7).toInt(),
      at: (m['at'] as num?)?.toDouble(),
      length: (m['for'] as num?)?.toDouble(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is GroundMove &&
      other.pattern == pattern &&
      other.speed == speed &&
      other.grain == grain &&
      other.beat == beat &&
      other.seed == seed &&
      other.at == at &&
      other.length == length &&
      other.colours.length == colours.length &&
      [
        for (var i = 0; i < colours.length; i++)
          other.colours[i].toARGB32() == colours[i].toARGB32(),
      ].every((x) => x);

  @override
  int get hashCode => Object.hash(
    pattern,
    speed,
    grain,
    beat,
    seed,
    at,
    length,
    Object.hashAll([for (final c in colours) c.toARGB32()]),
  );
}

/// A ground: [colours] top to bottom (one is flat), or a picture.
class Backdrop {
  /// A ground of [colours], top to bottom; with [image], a picture filling
  /// the frame (cover), over the first colour if there is one.
  const Backdrop(this.colours, {this.image, this.move});

  /// The ground every scene had before scenes could choose: Khumio's cool
  /// page greys.
  static const standard = Backdrop([Color(0xFFEDEFF3), Color(0xFFD5D9E1)]);

  /// No ground: a see-through render.
  static const none = Backdrop([]);

  /// The colours, top to bottom.
  final List<Color> colours;

  /// A picture, as a path from the app's folder; null for none.
  final String? image;

  /// How it moves over its gradient; null for a still ground.
  final GroundMove? move;

  /// Whether nothing is drawn.
  bool get isNone => colours.isEmpty && image == null;

  /// The ground as a scene file holds it:
  /// `{"colours": ["#E9ECF1", "#CDD2DB"]}` or `{"image": "media/wash.png"}`.
  Map<String, Object?> toJson() => {
    'colours': [for (final c in colours) colorHex(c)],
    if (image != null) 'image': image,
    if (move != null) 'move': move!.toJson(),
  };

  /// Reads [toJson]'s form, or a bare list of colours (a step-2 scene's
  /// `background`).
  static Backdrop fromJson(Object? j) {
    if (j is List) return Backdrop([for (final c in j) parseColorHex('$c')]);
    final m = (j! as Map).cast<String, Object?>();
    return Backdrop(
      [for (final c in m['colours'] as List? ?? const []) parseColorHex('$c')],
      image: m['image'] as String?,
      move: GroundMove.fromJson(m['move']),
    );
  }

  /// The ground written in the script's words, after `ground`:
  /// `#E9ECF1 #CDD2DB`, `none`, or `image "media/wash.png"`.
  ///
  /// A moving ground leads with its pattern and follows the gradient with
  /// what moves and its settings: `silk #0B1020 #1E1B4B #4338CA #DB2777
  /// speed 0.6 grain 0.3`.
  String get words {
    if (image != null) return 'image "$image"';
    if (colours.isEmpty) return 'none';
    final m = move;
    final gradient = [for (final c in colours) colorHex(c)].join(' ');
    if (m == null) return gradient;
    return [
      m.pattern.key,
      gradient,
      for (final c in m.colours) colorHex(c),
      if (m.speed != 1) 'speed ${m.speed}',
      if (m.grain != 0) 'grain ${m.grain}',
      if (m.beat != null) 'beat ${m.beat}',
      if (m.seed != 7) 'seed ${m.seed}',
      if (m.at != null) 'at ${m.at}',
      if (m.length != null) 'for ${m.length}',
    ].join(' ');
  }

  /// Reads [words]' form: `#E9ECF1 #CDD2DB` (one colour or more), `none`,
  /// or `image "media/wash.png"` (the quotes may be left off).
  static Backdrop parseWords(String words) {
    final w = words.trim();
    if (w == 'none') return none;
    if (w.startsWith('image')) {
      var path = w.substring(5).trim();
      if (path.length >= 2 && path.startsWith('"') && path.endsWith('"')) {
        path = path.substring(1, path.length - 1);
      }
      if (path.isEmpty) throw FormatException('a picture needs its path', w);
      return Backdrop(const [], image: path);
    }
    final parts = [
      for (final c in w.split(RegExp(r'\s+')))
        if (c.isNotEmpty) c,
    ];
    final pattern = parts.isEmpty ? null : GroundPattern.tryParse(parts.first);
    if (pattern == null) {
      final colours = [for (final c in parts) parseColorHex(c)];
      if (colours.isEmpty) throw FormatException('not a ground', w);
      return Backdrop(colours);
    }
    final all = <Color>[];
    final settings = <String, double>{};
    for (var i = 1; i < parts.length; i++) {
      if (parts[i].startsWith('#')) {
        all.add(parseColorHex(parts[i]));
      } else if (i + 1 < parts.length) {
        settings[parts[i]] = double.parse(
          parts[++i].replaceFirst(RegExp(r's$'), ''),
        );
      }
    }
    if (all.isEmpty) throw FormatException('a moving ground needs colours', w);
    final gradient = all.length >= 2 ? all.sublist(0, 2) : all;
    return Backdrop(
      gradient,
      move: GroundMove(
        pattern,
        colours: all.length > 2 ? all.sublist(2) : const [],
        speed: settings['speed'] ?? 1,
        grain: settings['grain'] ?? 0,
        beat: settings['beat'],
        seed: (settings['seed'] ?? 7).round(),
        at: settings['at'],
        length: settings['for'],
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Backdrop &&
      other.image == image &&
      other.move == move &&
      other.colours.length == colours.length &&
      [
        for (var i = 0; i < colours.length; i++)
          other.colours[i].toARGB32() == colours[i].toARGB32(),
      ].every((x) => x);

  @override
  int get hashCode => Object.hash(
    image,
    move,
    Object.hashAll([for (final c in colours) c.toARGB32()]),
  );

  @override
  String toString() => 'Backdrop($words)';
}
