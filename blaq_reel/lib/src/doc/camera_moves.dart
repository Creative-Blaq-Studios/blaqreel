// What only a camera in 3D can do (step 6 of the techniques plan): a dolly
// zoom, where the camera moves in as the lens widens so what it looks at
// holds its size and the world stretches behind; and following a part, the
// camera's aim staying on it as it moves.
//
// Pure Dart, as the script's words come from here: evaluate eases them.
import 'ease.dart';

/// A dolly zoom from [at] over [length]: the field of view goes to [fov]
/// degrees while the distance changes so what is looked at keeps its size.
class DollyMove {
  /// A dolly zoom.
  const DollyMove({
    required this.fov,
    required this.at,
    required this.length,
    this.ease = DocEase.cinematic,
  });

  /// The field of view it ends at, in degrees: wider than the camera's own
  /// moves in (the world stretches), narrower moves out (it flattens).
  final double fov;

  /// When it starts, and how long it takes, in seconds.
  final double at, length;

  /// How it travels.
  final DocEase ease;

  /// As a scene file holds it.
  Map<String, Object?> toJson() => {
    'fov': fov,
    'at': at,
    'for': length,
    if (ease != DocEase.cinematic) 'ease': ease.key,
  };

  /// Reads [toJson]'s form.
  static DollyMove fromJson(Map<String, Object?> j) => DollyMove(
    fov: (j['fov'] as num?)?.toDouble() ?? 35,
    at: (j['at'] as num?)?.toDouble() ?? 0,
    length: (j['for'] as num?)?.toDouble() ?? 1,
    ease: DocEase.parse(j['ease'] as String?, DocEase.cinematic),
  );
}

/// The camera's aim following part [part] from [at] (easing on over
/// [settle]) until [until] (easing off), or to the end.
class FollowMove {
  /// A follow.
  const FollowMove({required this.part, required this.at, this.until});

  /// How long the aim takes to come onto the part, and off it: 0.4 s.
  static const settle = 0.4;

  /// The part followed, by its id.
  final String part;

  /// When the camera starts to follow, and stops (null: to the end).
  final double at;

  /// When it lets go, or null.
  final double? until;

  /// As a scene file holds it.
  Map<String, Object?> toJson() => {'part': part, 'at': at, 'until': ?until};

  /// Reads [toJson]'s form.
  static FollowMove fromJson(Map<String, Object?> j) => FollowMove(
    part: j['part'] as String? ?? '',
    at: (j['at'] as num?)?.toDouble() ?? 0,
    until: (j['until'] as num?)?.toDouble(),
  );
}
