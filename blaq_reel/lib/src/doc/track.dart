// A property's keyframes: a value at a time, reached along an ease from
// the key before it. Held before the first key and after the last.
import 'ease.dart';
import 'prop.dart';

/// One keyframe: [value] at [t] seconds, arrived at from the key before
/// along [ease]. Mutable, so the editor can drag and retype it in place.
class DocKey {
  /// When, in seconds on the scene's clock.
  double t;

  /// The value (see [Prop] for units).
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

/// The keyframes of one property, in time order.
class PropTrack {
  /// Which property.
  final Prop prop;

  /// The keys, kept in time order.
  final List<DocKey> keys;

  /// A track for [prop] through [keys] (sorted here).
  PropTrack(this.prop, [List<DocKey>? keys]) : keys = keys ?? [] {
    sort();
  }

  /// Whether it has no keys.
  bool get isEmpty => keys.isEmpty;

  /// Puts the keys back in time order after a key's time changed.
  void sort() => keys.sort((a, b) => a.t.compareTo(b.t));

  /// The value at [t]: the first key's before it, the last key's after it,
  /// and between two keys the later key's ease from one to the other.
  /// [Prop.identity] with no keys.
  double at(double t) {
    if (keys.isEmpty) return prop.identity;
    if (t <= keys.first.t) return keys.first.value;
    for (var i = 1; i < keys.length; i++) {
      final b = keys[i];
      if (t <= b.t) {
        final a = keys[i - 1];
        final span = b.t - a.t;
        if (span <= 0) return b.value;
        return prop.lerp(
          a.value,
          b.value,
          b.ease.curve.transform((t - a.t) / span),
        );
      }
    }
    return keys.last.value;
  }

  /// The key within [tolerance] seconds of [t], the nearest if several.
  DocKey? keyAt(double t, {double tolerance = 1e-6}) {
    DocKey? best;
    var gap = double.infinity;
    for (final k in keys) {
      final d = (k.t - t).abs();
      if (d <= tolerance && d < gap) {
        best = k;
        gap = d;
      }
    }
    return best;
  }

  /// Sets the value at [t]: the key there takes [value], or a new key is
  /// made (arriving along [ease], or the ease of the key it now precedes).
  DocKey set(double t, double value, {DocEase? ease, double tolerance = 1e-6}) {
    final k = keyAt(t, tolerance: tolerance);
    if (k != null) {
      k.value = value;
      if (ease != null) k.ease = ease;
      return k;
    }
    final next = keys.where((k) => k.t > t).firstOrNull;
    final made = DocKey(t, value, ease: ease ?? next?.ease ?? DocEase.smooth);
    keys.add(made);
    sort();
    return made;
  }

  /// A deep copy.
  PropTrack copy() => PropTrack(prop, [for (final k in keys) k.copy()]);
}
