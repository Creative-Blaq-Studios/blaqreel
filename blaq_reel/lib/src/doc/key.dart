// One keyframe: a value at a time, and the ease it arrives by. Pure Dart,
// so the saved presets (preset_defs.dart) are too.
import 'ease.dart';

/// One keyframe: [value] at [t] seconds, arrived at from the key before
/// along [ease]. Mutable, so the editor can drag and retype it in place.
class DocKey {
  /// When, in seconds on the scene's clock.
  double t;

  /// The value (see `Prop` for units).
  double value;

  /// The curve into this key from the one before.
  DocEase ease;

  /// A key.
  DocKey(this.t, this.value, {this.ease = DocEase.smooth});

  /// A copy.
  DocKey copy() => DocKey(t, value, ease: ease);

  @override
  String toString() => 'DocKey($t, $value, ${ease.key})';
}
