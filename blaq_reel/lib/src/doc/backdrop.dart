// What a scene stands on (decision Q7): a flat colour, a gradient top to
// bottom, a picture filling the frame, or nothing (a see-through render).
// It is its own layer under the scene, so it can be swapped for another,
// even at render time (BLAQ_REEL_GROUNDS), without touching the scene.
import 'dart:ui' show Color;

import 'color.dart';

/// A ground: [colours] top to bottom (one is flat), or a picture.
class Backdrop {
  /// A ground of [colours], top to bottom; with [image], a picture filling
  /// the frame (cover), over the first colour if there is one.
  const Backdrop(this.colours, {this.image});

  /// The ground every scene had before scenes could choose: Khumio's cool
  /// page greys.
  static const standard = Backdrop([Color(0xFFEDEFF3), Color(0xFFD5D9E1)]);

  /// No ground: a see-through render.
  static const none = Backdrop([]);

  /// The colours, top to bottom.
  final List<Color> colours;

  /// A picture, as a path from the app's folder; null for none.
  final String? image;

  /// Whether nothing is drawn.
  bool get isNone => colours.isEmpty && image == null;

  /// The ground as a scene file holds it:
  /// `{"colours": ["#E9ECF1", "#CDD2DB"]}` or `{"image": "media/wash.png"}`.
  Map<String, Object?> toJson() => {
    'colours': [for (final c in colours) colorHex(c)],
    if (image != null) 'image': image,
  };

  /// Reads [toJson]'s form, or a bare list of colours (a step-2 scene's
  /// `background`).
  static Backdrop fromJson(Object? j) {
    if (j is List) return Backdrop([for (final c in j) parseColorHex('$c')]);
    final m = (j! as Map).cast<String, Object?>();
    return Backdrop([
      for (final c in m['colours'] as List? ?? const []) parseColorHex('$c'),
    ], image: m['image'] as String?);
  }

  /// The ground written in the script's words, after `ground`:
  /// `#E9ECF1 #CDD2DB`, `none`, or `image "media/wash.png"`.
  String get words => image != null
      ? 'image "$image"'
      : colours.isEmpty
      ? 'none'
      : [for (final c in colours) colorHex(c)].join(' ');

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
    final colours = [
      for (final c in w.split(RegExp(r'\s+')))
        if (c.isNotEmpty) parseColorHex(c),
    ];
    if (colours.isEmpty) throw FormatException('not a ground', w);
    return Backdrop(colours);
  }

  @override
  bool operator ==(Object other) =>
      other is Backdrop &&
      other.image == image &&
      other.colours.length == colours.length &&
      [
        for (var i = 0; i < colours.length; i++)
          other.colours[i].toARGB32() == colours[i].toARGB32(),
      ].every((x) => x);

  @override
  int get hashCode => Object.hash(
    image,
    Object.hashAll([for (final c in colours) c.toARGB32()]),
  );

  @override
  String toString() => 'Backdrop($words)';
}
