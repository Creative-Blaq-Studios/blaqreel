// The saved presets (decision Q4): sets of keyframes on their own 0-to-1
// clock, and how each property's preset value combines with the layer's.
// Pure Dart: the scene script names them from this list.
import 'ease.dart';
import 'key.dart';
import 'prop.dart';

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

  /// Arrives large and out of focus, shrinking into place as it sharpens.
  static final blurIn = PresetDef('Blur in', 0.6, {
    Prop.blur: [DocKey(0, 14), DocKey(1, 0)],
    Prop.opacity: [DocKey(0, 0), DocKey(0.45, 1)],
    Prop.scale: [DocKey(0, 1.18), DocKey(1, 1)],
  }, about: 'arrives large and soft, sharpening into place');

  /// Goes soft and a little smaller as it fades: leaves by defocusing.
  static final blurOut = PresetDef('Blur out', 0.45, {
    Prop.blur: [DocKey(0, 0), DocKey(1, 14)],
    Prop.opacity: [DocKey(0, 1), DocKey(1, 0)],
    Prop.scale: [DocKey(0, 1), DocKey(1, 0.94)],
  }, about: 'goes soft and fades away');

  /// Turns in from the side, edge first, and settles flat facing the
  /// camera: a card or a panel arriving on its own.
  static final turnIn = PresetDef('Turn in', 0.8, {
    Prop.rotateY: [DocKey(0, 70), DocKey(1, 0, ease: DocEase.cinematic)],
    Prop.x: [DocKey(0, 90), DocKey(1, 0, ease: DocEase.cinematic)],
    Prop.opacity: [DocKey(0, 0), DocKey(0.35, 1)],
  }, about: 'turns in from the side and settles flat');

  /// Falls into place from above the frame and settles on its shadow:
  /// the phone arriving at the start of a film.
  static final dropIn = PresetDef('Drop in', 0.9, {
    Prop.y: [DocKey(0, -1100), DocKey(1, 0, ease: DocEase.spring)],
    Prop.rotateX: [DocKey(0, -24), DocKey(1, 0, ease: DocEase.spring)],
  }, about: 'falls into place and settles on its shadow');

  /// Every preset, in the order the editor lists them.
  static final all = [
    riseIn,
    fadeOut,
    pop,
    slide,
    flyIn,
    liftOff,
    blurIn,
    blurOut,
    turnIn,
    dropIn,
  ];

  /// The preset called [name], or null.
  static PresetDef? named(String name) {
    for (final p in all) {
      if (p.name.toLowerCase() == name.toLowerCase()) return p;
    }
    return null;
  }
}
