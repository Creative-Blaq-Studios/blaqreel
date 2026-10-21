// Each ease's curve from 0 to 1, for the evaluator and the editor.
import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../time.dart' show Ease;
import 'ease.dart';

/// The curve of a [DocEase].
extension DocEaseCurve on DocEase {
  /// The curve from 0 to 1.
  Curve get curve => switch (this) {
    DocEase.smooth => Ease.inOut,
    DocEase.cinematic => Ease.cinematic,
    DocEase.spring => const SpringEase(),
    DocEase.linear => Ease.linear,
  };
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
