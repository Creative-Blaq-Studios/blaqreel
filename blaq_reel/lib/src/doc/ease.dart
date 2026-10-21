// The four eases a keyframe can arrive by. They are the editor's only
// eases (decision Q4), each written in a scene by its plain name.
import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../time.dart' show Ease;

/// How a value travels into a keyframe from the one before it.
enum DocEase {
  /// Slow in, slow out (an ease-in-out cubic): most moves.
  smooth('smooth', 'Smooth'),

  /// A camera operator's move: speed and acceleration both ease from and to
  /// nothing (smootherstep), so there is no jolt at either end.
  cinematic('cinematic', 'Cinematic'),

  /// Past the mark and back, settling like a spring.
  spring('spring', 'Spring'),

  /// A constant speed.
  linear('linear', 'Linear');

  const DocEase(this.key, this.label);

  /// How a scene file writes it.
  final String key;

  /// How the editor shows it.
  final String label;

  /// The curve from 0 to 1.
  Curve get curve => switch (this) {
    DocEase.smooth => Ease.inOut,
    DocEase.cinematic => Ease.cinematic,
    DocEase.spring => const SpringEase(),
    DocEase.linear => Ease.linear,
  };

  /// The ease a scene file names: one of the four, or an older name from
  /// the shot format mapped to the nearest of them (`pop` to [spring],
  /// every other to [smooth]). Null for null.
  static DocEase? tryParse(String? name) {
    if (name == null) return null;
    for (final e in values) {
      if (e.key == name) return e;
    }
    return name == 'pop' ? spring : smooth;
  }

  /// [tryParse], with [fallback] for null.
  static DocEase parse(String? name, [DocEase fallback = DocEase.smooth]) =>
      tryParse(name) ?? fallback;
}

/// A damped spring from 0 to 1: it overshoots by about a fifth, swings back
/// and settles, landing on exactly 1 at the end.
class SpringEase extends Curve {
  /// The spring.
  const SpringEase();

  static const double _damping = 6, _turn = 12;

  static double _raw(double p) =>
      1 - math.exp(-_damping * p) * math.cos(_turn * p);

  @override
  double transformInternal(double t) => _raw(t) + t * (1 - _raw(1));
}
