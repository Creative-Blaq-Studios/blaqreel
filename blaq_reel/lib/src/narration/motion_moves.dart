/// Motion actions as tracks: a plan's `camera`, `lens` and `move` actions,
/// each a property's keyframes from its word, turned into one [Track] per
/// property that the camera, the lens or a part follows.
library;

import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../motion.dart';
import '../time.dart';
import 'model.dart';

/// The gap a jump is drawn across: a value that changes at a moment.
const _instant = Duration(microseconds: 1);

/// One motion action as the plan has timed it: from [at], through [values]
/// for each property over [travel], held until [until], then back to rest
/// over [back], unless it [stays].
class MotionMove {
  /// When it sets off, on the scene's clock.
  final Duration at;

  /// How long it takes to pass through its values.
  final Duration travel;

  /// When it starts going back.
  final Duration until;

  /// How long going back takes.
  final Duration back;

  /// Whether it stays where it ends until another move takes over.
  final bool stays;

  /// Its ease, there and back.
  final Curve ease;

  /// The values each property passes through. A single value is where it
  /// goes from wherever it is; with more, the first is where it starts.
  final Map<String, List<double>> values;

  /// A move.
  const MotionMove({
    required this.at,
    required this.travel,
    required this.until,
    required this.back,
    required this.values,
    this.stays = false,
    this.ease = Ease.cinematic,
  });

  /// A plan's motion action [a] of [kind], its seconds put on the scene's
  /// clock by [local].
  factory MotionMove.of(
    Map<String, Object?> a, {
    required String kind,
    required Duration Function(double seconds) local,
  }) {
    double n(Object? v, double or) => v is num ? v.toDouble() : or;
    final t = n(a['t'], 0);
    final travel = n(a['for'], motionFor);
    return MotionMove(
      at: local(t),
      travel: (travel * 1000).round().ms,
      until: local(n(a['e'], t + travel)),
      back: (n(a['back'], travel) * 1000).round().ms,
      stays: a['stay'] == true,
      ease: Ease.named(a['ease'] as String?),
      values: {
        for (final key in motionProperties[kind]!.keys)
          if (a[key] is num)
            key: [(a[key]! as num).toDouble()]
          else if (a[key] is List && (a[key]! as List).every((x) => x is num))
            key: [for (final x in a[key]! as List) (x as num).toDouble()],
      },
    );
  }

  /// When it is back at rest; null when it [stays].
  Duration? get done => stays ? null : until + back;
}

/// One track per property [moves] change, each starting at its [rest]
/// value: every move sets off from wherever the property is at its moment
/// (a later move takes over from an earlier one still under way), passes
/// through its values, holds, and goes back to rest.
Map<String, Track> motionTracks(
  Iterable<MotionMove> moves, {
  required Map<String, double> rest,
}) {
  final sorted = [...moves]..sort((a, b) => a.at.compareTo(b.at));
  final out = <String, Track>{};
  for (final MapEntry(key: name, value: still) in rest.entries) {
    var keys = <Keyframe>[Keyframe(Duration.zero, still, ease: Ease.linear)];
    var touched = false;
    for (final m in sorted) {
      final vs = m.values[name];
      if (vs == null || vs.isEmpty) continue;
      touched = true;
      final from = Track(keys).at(m.at);
      final path = vs.length == 1 ? [from, vs.single] : vs;
      // Taking over: what the last move would have done from here on goes.
      // A list that starts somewhere else is there from its moment.
      keys = [
        for (final k in keys)
          if (k.at < m.at) k,
        if (path.first != from && m.at > Duration.zero)
          Keyframe(m.at - _instant, from, ease: Ease.linear),
        Keyframe(m.at, path.first, ease: Ease.linear),
      ];
      for (var i = 1; i < path.length; i++) {
        keys.add(
          Keyframe(
            m.at + m.travel * (i / (path.length - 1)),
            path[i],
            ease: m.ease,
          ),
        );
      }
      if (m.stays) continue;
      // Called back before it has arrived (its screen is about to go): it
      // turns back from wherever it has got to.
      if (m.until < m.at + m.travel) {
        final there = Track(keys).at(m.until);
        keys = [
          for (final k in keys)
            if (k.at < m.until) k,
          Keyframe(m.until, there, ease: m.ease),
        ];
      } else {
        keys.add(Keyframe(m.until, path.last, ease: Ease.linear));
      }
      keys.add(Keyframe(m.until + m.back, still, ease: m.ease));
    }
    if (touched) out[name] = Track(keys);
  }
  return out;
}

/// How far from rest a part [moves] puts is, 0 to 1, moment by moment:
/// open from each move's start, over the first part of its travel, and
/// closing as it comes back to rest.
Track motionOpen(Iterable<MotionMove> moves) {
  final sorted = [...moves]..sort((a, b) => a.at.compareTo(b.at));
  var keys = <Keyframe>[const Keyframe(Duration.zero, 0, ease: Ease.linear)];
  for (final m in sorted) {
    final from = Track(keys).at(m.at);
    // Open over the first 0.3 s of the way, or less if it is called back.
    final opened =
        m.at +
        Duration(
          microseconds: math.max(
            1,
            math.min(
              math.min(m.travel.inMicroseconds, 300000),
              (m.until - m.at).inMicroseconds,
            ),
          ),
        );
    keys = [
      for (final k in keys)
        if (k.at < m.at) k,
      Keyframe(m.at, from, ease: Ease.linear),
      Keyframe(opened, 1, ease: Ease.out),
    ];
    final done = m.done;
    if (done == null) continue;
    final closing = m.until + m.back * 0.6;
    keys
      ..add(Keyframe(closing > opened ? closing : opened, 1, ease: Ease.linear))
      ..add(Keyframe(done, 0, ease: Ease.linear));
  }
  return Track(keys);
}

/// A part's [Motion] from its [moves]: their tracks, its opacity shown only
/// while it is away from where it sits, so the screen shows the part itself
/// the rest of the time.
Motion motionOfPart(Iterable<MotionMove> moves) {
  final tracks = motionTracks(moves, rest: motionProperties['move']!);
  final sorted = [...moves]..sort((a, b) => a.at.compareTo(b.at));
  final first = sorted.first.at;
  final dones = [for (final m in sorted) m.done];
  final last = dones.contains(null)
      ? null
      : dones.whereType<Duration>().reduce((a, b) => a > b ? a : b);
  final shown = Track([
    if (first > Duration.zero) ...[
      const Keyframe(Duration.zero, 0, ease: Ease.linear),
      Keyframe(first - _instant, 0, ease: Ease.linear),
    ],
    Keyframe(first, 1, ease: Ease.linear),
    if (last != null) ...[
      Keyframe(last, 1, ease: Ease.linear),
      Keyframe(last + _instant, 0, ease: Ease.linear),
    ],
  ]);
  final opacity = tracks['opacity'];
  return Motion(
    x: tracks['x'],
    y: tracks['y'],
    z: tracks['z'],
    turn: tracks['turn'],
    tilt: tracks['tilt'],
    roll: tracks['roll'],
    scale: tracks['scale'],
    opacity: opacity == null ? shown : shown.times(opacity),
  );
}
