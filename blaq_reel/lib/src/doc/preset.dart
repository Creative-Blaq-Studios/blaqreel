// Presets (decision Q4): saved sets of keyframes you drop on a layer. A
// preset's keys sit on its own clock, 0 at its start and 1 at its end, and
// act on top of the layer's own keys: a move or a turn adds to where the
// layer is, a size or an opacity multiplies it, a colour washes over it.
// Dropped on a layer, a preset keeps its own copy of the keys, so it can
// be opened up and edited there without changing the preset.
import 'dart:ui' show Color;

import 'color.dart';
import 'preset_defs.dart';
import 'prop.dart';
import 'track.dart';

export 'preset_defs.dart';

/// A preset dropped on a layer: when it starts, how long it lasts, and its
/// own copy of the keys (0 to 1 on its clock), which can be edited.
class PresetUse {
  /// The preset's name.
  String name;

  /// When it starts, in seconds.
  double at;

  /// How long it lasts, in seconds.
  double length;

  /// Its keys, by property, on its 0-to-1 clock.
  final Map<Prop, List<DocKey>> keys;

  /// A preset on a layer.
  PresetUse({
    required this.name,
    required this.at,
    required this.length,
    required this.keys,
  });

  /// [def] dropped at [at] seconds, for its own length unless [length].
  factory PresetUse.of(PresetDef def, double at, {double? length}) => PresetUse(
    name: def.name,
    at: at,
    length: length ?? def.length,
    keys: def.copyKeys(),
  );

  /// When it ends.
  double get end => at + length;

  /// Its keys on the scene's clock: each key at `at + t × length`.
  Map<Prop, PropTrack> expand() => {
    for (final e in keys.entries)
      e.key: PropTrack(e.key, [
        for (final k in e.value)
          DocKey(at + k.t * length, k.value, ease: k.ease),
      ]),
  };

  /// Whether its keys are still the saved preset's (so a scene file need
  /// not write them).
  bool get isStock {
    final def = Presets.named(name);
    if (def == null || def.keys.length != keys.length) return false;
    for (final e in def.keys.entries) {
      final mine = keys[e.key];
      if (mine == null || mine.length != e.value.length) return false;
      for (var i = 0; i < mine.length; i++) {
        final a = mine[i], b = e.value[i];
        if (a.t != b.t || a.value != b.value || a.ease != b.ease) return false;
      }
    }
    return true;
  }

  /// A deep copy.
  PresetUse copy() => PresetUse(
    name: name,
    at: at,
    length: length,
    keys: {
      for (final e in keys.entries) e.key: [for (final k in e.value) k.copy()],
    },
  );
}

/// [base] with a preset's [value] for [prop] combined in (see [PresetMode]).
double combinePreset(Prop prop, double base, double value) =>
    switch (PresetMode.of(prop)) {
      PresetMode.add => base + value,
      PresetMode.multiply => base * value,
      PresetMode.over => _over(base, value),
    };

/// Colour [top] washed over [bottom], each with its own alpha.
double _over(double bottom, double top) {
  final b = unpackColor(bottom), t = unpackColor(top);
  final ta = t.a, ba = b.a;
  final a = ta + ba * (1 - ta);
  if (a <= 0) return packColor(const Color(0x00000000));
  double ch(double tc, double bc) => (tc * ta + bc * ba * (1 - ta)) / a;
  return packColor(
    Color.from(
      alpha: a,
      red: ch(t.r, b.r),
      green: ch(t.g, b.g),
      blue: ch(t.b, b.b),
    ),
  );
}
