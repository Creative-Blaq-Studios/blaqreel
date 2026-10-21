// Presets (decision Q4): saved sets of keyframes you drop on a layer. A
// preset's keys sit on its own clock, 0 at its start and 1 at its end, and
// act on top of the layer's own keys: a move or a turn adds to where the
// layer is, a size or an opacity multiplies it, a colour washes over it.
// Dropped on a layer, a preset keeps its own copy of the keys, so it can
// be opened up and edited there without changing the preset.
import 'dart:ui' show Color;

import 'ease.dart';
import 'prop.dart';
import 'track.dart';

/// How a preset's value combines with the layer's own.
enum PresetMode {
  /// Added: positions, turns, blur, corners. Identity 0.
  add,

  /// Multiplied: scale and opacity. Identity 1.
  multiply,

  /// Washed over: the colour, by its alpha. Identity transparent.
  over;

  /// How [prop] combines.
  static PresetMode of(Prop prop) => switch (prop) {
    Prop.scale || Prop.opacity => multiply,
    Prop.tint => over,
    _ => add,
  };
}

/// A saved preset: a name, how long it lasts when dropped, and its keys on
/// its own 0-to-1 clock.
class PresetDef {
  /// Its name, as the editor lists it and a scene file writes it.
  final String name;

  /// How long it lasts when dropped, in seconds.
  final double length;

  /// Its keys, by property; each key's `t` runs from 0 (the start) to 1.
  final Map<Prop, List<DocKey>> keys;

  /// What it is for, in a few words.
  final String about;

  /// A preset.
  const PresetDef(this.name, this.length, this.keys, {this.about = ''});

  /// A fresh copy of its keys, to drop on a layer.
  Map<Prop, List<DocKey>> copyKeys() => {
    for (final e in keys.entries) e.key: [for (final k in e.value) k.copy()],
  };
}

/// The presets the editor offers.
abstract final class Presets {
  /// Fades in as it rises 60 points into place.
  static final riseIn = PresetDef('Rise in', 0.6, {
    Prop.opacity: [DocKey(0, 0), DocKey(1, 1)],
    Prop.y: [DocKey(0, 60), DocKey(1, 0)],
  }, about: 'fades in, rising into place');

  /// Fades away.
  static final fadeOut = PresetDef('Fade out', 0.5, {
    Prop.opacity: [DocKey(0, 1), DocKey(1, 0)],
  }, about: 'fades away');

  /// Springs up from 60% to full size as it appears.
  static final pop = PresetDef('Pop', 0.5, {
    Prop.scale: [DocKey(0, 0.6), DocKey(1, 1, ease: DocEase.spring)],
    Prop.opacity: [DocKey(0, 0), DocKey(0.3, 1)],
  }, about: 'springs to full size');

  /// Slides in from 140 points to the left.
  static final slide = PresetDef('Slide', 0.6, {
    Prop.x: [DocKey(0, -140), DocKey(1, 0)],
    Prop.opacity: [DocKey(0, 0), DocKey(0.5, 1)],
  }, about: 'slides in from the left');

  /// Flies in from far in front of the phone, turning as it lands.
  static final flyIn = PresetDef('Fly in', 0.9, {
    Prop.z: [DocKey(0, 600), DocKey(1, 0, ease: DocEase.cinematic)],
    Prop.rotateY: [DocKey(0, -30), DocKey(1, 0, ease: DocEase.cinematic)],
    Prop.opacity: [DocKey(0, 0), DocKey(0.3, 1)],
  }, about: 'flies in toward its place');

  /// Rises 160 points off the glass and grows a little.
  static final liftOff = PresetDef('Lift off', 0.8, {
    Prop.z: [DocKey(0, 0), DocKey(1, 160)],
    Prop.scale: [DocKey(0, 1), DocKey(1, 1.06)],
  }, about: 'rises off the glass');

  /// Every preset, in the order the editor lists them.
  static final all = [riseIn, fadeOut, pop, slide, flyIn, liftOff];

  /// The preset called [name], or null.
  static PresetDef? named(String name) {
    for (final p in all) {
      if (p.name.toLowerCase() == name.toLowerCase()) return p;
    }
    return null;
  }
}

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
