// The camera's focus (step 4 of the techniques plan): depth of field and
// rack focus. A `focus on <layer>` line puts the focal plane where that
// layer is; everything nearer or further goes soft by how far it is from
// that plane. A later line racks the focus to another layer, or off.
//
// Pure Dart, as the script's words come from here: evaluate eases it, and
// the stage, which knows where each layer is, does the blurring.
import 'ease.dart';

/// The camera's focus moving to [on] (a layer's id; null for none: all
/// sharp) from [at], over [length], along [ease], with [blur] as how soft
/// things out of the focal plane get.
class FocusMove {
  /// A focus move.
  const FocusMove({
    this.on,
    required this.at,
    this.length = defaultLength,
    this.blur = defaultBlur,
    this.ease = DocEase.cinematic,
  });

  /// How long a rack takes when a scene does not say: 0.6 s.
  static const defaultLength = 0.6;

  /// How soft something half a phone's height from the focal plane gets,
  /// when a scene does not say: a blur's sigma of 10 points in the frame.
  static const defaultBlur = 10.0;

  /// The layer focused on (`phone`, `part-0`, `text-1`), or null for none.
  final String? on;

  /// When the focus starts to move, and how long it takes, in seconds.
  final double at, length;

  /// How soft what is out of focus gets: the sigma, in the frame's points,
  /// of something half a phone's height (4 world units) from the focal
  /// plane; twice that at most.
  final double blur;

  /// How the focus travels.
  final DocEase ease;

  /// As a scene file holds it.
  Map<String, Object?> toJson() => {
    'on': ?on,
    'at': at,
    if (length != defaultLength) 'for': length,
    if (blur != defaultBlur) 'blur': blur,
    if (ease != DocEase.cinematic) 'ease': ease.key,
  };

  /// Reads [toJson]'s form.
  static FocusMove fromJson(Map<String, Object?> j) => FocusMove(
    on: j['on'] as String?,
    at: (j['at'] as num?)?.toDouble() ?? 0,
    length: (j['for'] as num?)?.toDouble() ?? defaultLength,
    blur: (j['blur'] as num?)?.toDouble() ?? defaultBlur,
    ease: DocEase.parse(j['ease'] as String?, DocEase.cinematic),
  );
}

/// The focus at a moment: racking from [from] (with [blurFrom]) to [to]
/// (with [blurTo]), [progress] of the way (eased). A layer of null is no
/// focus, everything sharp; its blur is 0.
class FocusState {
  /// A focus.
  const FocusState({
    this.from,
    this.to,
    this.blurFrom = 0,
    this.blurTo = 0,
    this.progress = 1,
  });

  /// No focus: everything sharp.
  static const none = FocusState();

  /// The layers it racks between.
  final String? from, to;

  /// How soft out of focus is at either end.
  final double blurFrom, blurTo;

  /// How far, 0 at [from], 1 at [to].
  final double progress;

  /// Whether anything is soft now.
  bool get any => blur > 0;

  /// How soft out of focus is now.
  double get blur => blurFrom + (blurTo - blurFrom) * progress;

  /// The sigma, in the frame's points, of something [off] world units from
  /// the focal plane, at [blur] softness.
  static double sigmaAt(double off, double blur) {
    final k = off.abs() / 4;
    return blur * (k > 2 ? 2 : k);
  }
}
