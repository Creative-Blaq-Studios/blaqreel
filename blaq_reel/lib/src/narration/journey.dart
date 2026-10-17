/// One take: a narrated reel's screens laid out along a path in space, and
/// the camera flying from one to the next at each `go` instead of one
/// screen pushing in over the other.
///
/// The body's screens keep their layers; what changes is where each one
/// sits. A screen's place is its own spot on the path less where the camera
/// is, so as the camera travels every screen moves the other way, the ones
/// ahead rising out of the distance (dim and soft at first), the one just
/// left passing the camera and gone. Nothing here knows a look's name: the
/// path, the speed and the bank are a look's data ([LookPath]).
library;

import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../looks/look.dart';
import '../motion.dart';
import '../time.dart';

/// A point in the world: across, down, and toward the camera.
class Spot {
  /// Across, down, toward the camera.
  final double x, y, z;

  /// A point.
  const Spot(this.x, this.y, this.z);

  /// The origin.
  static const zero = Spot(0, 0, 0);

  /// This point plus [o].
  Spot operator +(Spot o) => Spot(x + o.x, y + o.y, z + o.z);

  /// This point less [o].
  Spot operator -(Spot o) => Spot(x - o.x, y - o.y, z - o.z);

  /// This point [k] times as far from the origin.
  Spot operator *(double k) => Spot(x * k, y * k, z * k);
}

/// The camera moving from one screen to the next.
class Flight {
  /// The screen it arrives at, by its place in the body's list.
  final int to;

  /// When it sets off and when it lands, on the body's clock.
  final Duration start, end;

  /// How the screens it crosses are laid out and how it flies.
  final LookPath path;

  /// The step it covers: across, down, toward the camera.
  final Spot step;

  /// A flight.
  const Flight(this.to, this.start, this.end, this.path, this.step);

  /// How far through it [t] is, 0 to 1, eased as the camera travels.
  double at(Duration t) => progress(t, start, end, curve: Journey.travelCurve);

  /// Its middle.
  Duration get middle => start + (end - start) ~/ 2;
}

/// The path through a body's screens and the flights along it.
class Journey {
  /// How the camera travels: under way at once, a long settle on the
  /// screen it comes to.
  static const travelCurve = Cubic(0.6, 0, 0.18, 1);

  /// The flights, in order.
  final List<Flight> flights;

  /// Each screen's spot on the path, by its place in the body's list: the
  /// number of flights before it. Screens a push or a cut brings share the
  /// spot of the one before.
  final List<int> spot;

  /// Where each spot is in the world, the first at the origin.
  final List<Spot> spots;

  Journey._(this.flights, this.spot, this.spots);

  /// The journey for a body whose screen `k` arrives at `arrivals[k]` (on
  /// the body's clock) by the flight `paths[k]` describes, or by something
  /// else (a push, a cut) where that is null. Null when nothing flies.
  static Journey? plan(List<Duration> arrivals, List<LookPath?> paths) {
    if (arrivals.length < 2 || paths.every((p) => p == null)) return null;
    final flights = <Flight>[];
    final spot = <int>[0];
    final spots = <Spot>[Spot.zero];
    var after = Duration.zero;
    for (var k = 1; k < arrivals.length; k++) {
      final path = paths[k];
      if (path == null) {
        spot.add(spot.last);
        continue;
      }
      final n = flights.length + 1;
      // Zig and zag about the way through, or keep to one side.
      final side = path.wind && n.isEven ? -1.0 : 1.0;
      final step = Spot(path.across * side, path.down, -path.depth);
      // Set off a little before the screen is due, never on top of the
      // flight before, and land by the time its words have begun.
      var start = arrivals[k] - path.flight.s * path.lead;
      if (start < after) start = after;
      var end = start + path.flight.s;
      if (end > arrivals[k] + 800.ms) end = arrivals[k] + 800.ms;
      if (end < start + 450.ms) end = start + 450.ms;
      flights.add(Flight(k, start, end, path, step));
      spots.add(spots.last + step);
      spot.add(n);
      after = end;
    }
    return flights.isEmpty ? null : Journey._(flights, spot, spots);
  }

  /// Whether screen [k] arrives by a flight.
  bool arrivesFlying(int k) => flights.any((f) => f.to == k);

  /// Whether the camera leaves screen [k] by a flight.
  bool leavesFlying(int k) => arrivesFlying(k + 1);

  /// How far along the path the camera is at [t], in spots: 0 at the first
  /// screen, 1 once the first flight has landed, between while it flies.
  double travel(Duration t) {
    var done = 0;
    for (final f in flights) {
      if (t >= f.end) {
        done++;
        continue;
      }
      return done + f.at(t);
    }
    return done.toDouble();
  }

  /// The flight under way at [t] and how far through it is; null between
  /// flights.
  (Flight, double)? flying(Duration t) {
    for (final f in flights) {
      if (t >= f.start && t < f.end) return (f, f.at(t));
    }
    return null;
  }

  /// The camera's zoom while it flies, as a multiple: a push in at speed.
  double surge(Duration t) {
    final f = flying(t);
    if (f == null) return 1;
    return 1 + f.$1.path.surge * math.sin(math.pi * f.$2);
  }

  /// The camera's roll while it flies, in degrees: it banks the way the
  /// path bends.
  double bank(Duration t) {
    final f = flying(t);
    if (f == null) return 0;
    final side = f.$1.step.x.sign;
    return f.$1.path.bank * side * math.sin(math.pi * f.$2);
  }

  /// The point [u] spots along the path: a straight run between spots.
  Spot at(double u) {
    if (u <= 0) return spots.first;
    final i = u.floor();
    if (i >= spots.length - 1) return spots.last;
    return spots[i] + (spots[i + 1] - spots[i]) * (u - i);
  }

  /// How much of a screen on spot [s] shows when the camera is [u] spots
  /// along: fully at its own spot, fading with the distance ahead (dim, then
  /// gone past [ahead] spots), and quickly once the camera has passed it.
  double visible(int s, double u, double ahead) {
    final d = s - u;
    if (d < 0) return (1 + d / 0.55).clamp(0.0, 1.0);
    final far = ahead + 0.5;
    if (d >= far) return 0;
    return math.pow(1 - d / far, 1.25).toDouble();
  }

  /// How far the corridor is open at [t], 0 to 1: the screens ahead are
  /// seen down it. A reel in a look that flies has it open throughout; one
  /// that only flies in places opens it as a flight nears, over
  /// [preroll], and [on] says where the look in force flies.
  double open(Duration t, bool Function(Duration t) on) {
    // On or off by the look in force, eased over half a second.
    var v = 0.0;
    for (var i = 0; i < 6; i++) {
      if (on(t - 250.ms + 100.ms * i)) v += 1 / 6;
    }
    for (final f in flights) {
      v = math.max(
        v,
        progress(t, f.start - preroll, f.start, curve: Curves.easeInOut),
      );
    }
    return v;
  }

  /// How long before a flight the screens ahead come into view, where the
  /// look in force does not fly.
  static const preroll = Duration(milliseconds: 900);

  /// The motion of what sits on spot [s] over the body: across, down and
  /// toward the camera as the camera travels, its opacity as the camera
  /// nears and leaves, and a little blur at speed. With [seen], what is
  /// still ahead of the camera shows only as far as the corridor is open
  /// ([open], sampled over [length]).
  Motion motion(
    int s, {
    bool Function(Duration t)? seen,
    Duration length = Duration.zero,
  }) {
    Track along(double Function(Spot p) axis) {
      var track = Track.from(axis(spots[s] - spots.first));
      for (var u = 0; u < flights.length; u++) {
        final f = flights[u];
        track = track
            .hold(f.start)
            .to(f.end, axis(spots[s] - spots[u + 1]), Journey.travelCurve);
      }
      return track;
    }

    var opacity = Track.from(visible(s, 0, flights.first.path.ahead));
    var blur = Track.from(0);
    for (var u = 0; u < flights.length; u++) {
      final f = flights[u];
      final from = visible(s, u.toDouble(), f.path.ahead);
      final to = visible(s, u + 1.0, f.path.ahead);
      opacity = opacity.hold(f.start).to(f.end, to, Journey.travelCurve);
      // A little blur at the height of the flight, on what is in view.
      final peak = f.path.speedBlur * math.max(from, to);
      blur = blur
          .hold(f.start)
          .to(f.middle, peak, Curves.easeOut)
          .to(f.end, 0, Curves.easeIn);
    }
    if (seen != null && length > Duration.zero) {
      // Sampled, since a fade and a flight multiplied are not one eased
      // track; only on a screen that is ahead of the camera at some point.
      final n = math.max(2, (secondsOf(length) * 20).ceil());
      opacity = Track([
        for (var i = 0; i <= n; i++)
          Keyframe(
            length * (i / n),
            opacity.at(length * (i / n)) *
                (travel(length * (i / n)) < s - 1e-6
                    ? open(length * (i / n), seen)
                    : 1.0),
            ease: Curves.linear,
          ),
      ]);
    }
    return Motion(
      x: along((p) => p.x),
      y: along((p) => p.y),
      z: along((p) => p.z),
      opacity: opacity,
      blur: blur,
    );
  }
}

/// [a] times [b] over [length], as one track: sampled, since two eased
/// tracks multiplied are not one eased track.
Track product(Track a, Track b, Duration length, {int perSecond = 20}) {
  final n = math.max(2, (secondsOf(length) * perSecond).ceil());
  return Track([
    for (var i = 0; i <= n; i++)
      Keyframe(
        length * (i / n),
        a.at(length * (i / n)) * b.at(length * (i / n)),
        ease: Curves.linear,
      ),
  ]);
}
