// A lifted part's course through space: keyframes joined by cubic bezier
// segments whose handles bend the path, walked at a smooth, continuous
// speed, or along a key's own ease. Units are the screen's logical points:
// x right, y down, z toward the viewer (the part's height above the glass).
import 'dart:math' as math;

import 'package:vector_math/vector_math.dart' as vm;

import 'ease.dart';
import 'ease_curve.dart';

/// One keyframe of a [ShotPath]: where the part is at [t] seconds, and the
/// handles that shape the curve either side of it, relative to [at].
///
/// A key with [handle] is *smooth*: it leaves along [handle] and arrives
/// along its opposite, so the path has no corner there. [inHandle] and
/// [outHandle] set the two sides apart (a corner, or a path's ends).
///
/// Mutable, so the editor can move a key in place; a [ShotPath] is built
/// from the keys as they are when it is made.
class PathKey {
  /// When the part is here, in seconds on the shot's clock.
  double t;

  /// Where it is: x, y (screen points from where it sat) and z (points above
  /// the glass).
  vm.Vector3 at;

  /// The handle the path arrives along, relative to [at].
  vm.Vector3? inHandle;

  /// The handle the path leaves along, relative to [at].
  vm.Vector3? outHandle;

  /// The smooth handle: the path leaves along it and arrives along its
  /// opposite, relative to [at].
  vm.Vector3? handle;

  /// How the part travels into this key along the curve. Null: the path's
  /// own even timing, from rest at the first key to rest at the last with
  /// no jolt between (see [ShotPath]).
  DocEase? ease;

  /// A key.
  PathKey(
    this.t,
    this.at, {
    this.handle,
    this.inHandle,
    this.outHandle,
    this.ease,
  });

  /// The handle out of this key: [outHandle], else the smooth [handle].
  vm.Vector3 get leaving => outHandle ?? handle ?? vm.Vector3.zero();

  /// The handle into this key: [inHandle], else the smooth handle's
  /// opposite.
  vm.Vector3 get arriving => inHandle ?? -(handle ?? vm.Vector3.zero());

  /// A copy, with nothing shared.
  PathKey copy() => PathKey(
    t,
    at.clone(),
    handle: handle?.clone(),
    inHandle: inHandle?.clone(),
    outHandle: outHandle?.clone(),
    ease: ease,
  );

  /// Reads `{"t": 2.8, "at": [x, y, z], "handle": [x, y, z]}` (or `"in"` /
  /// `"out"` in place of `"handle"`), with an optional `"ease"`.
  factory PathKey.fromJson(Map<String, Object?> json) {
    vm.Vector3? v(String key) {
      final list = json[key];
      if (list == null) return null;
      final l = (list as List).cast<num>();
      return vm.Vector3(
        l[0].toDouble(),
        l[1].toDouble(),
        l.length > 2 ? l[2].toDouble() : 0,
      );
    }

    return PathKey(
      (json['t']! as num).toDouble(),
      v('at')!,
      handle: v('handle'),
      inHandle: v('in'),
      outHandle: v('out'),
      ease: DocEase.tryParse(json['ease'] as String?),
    );
  }

  /// The JSON [PathKey.fromJson] reads.
  Map<String, Object?> toJson() {
    List<num> v(vm.Vector3 p) => [_num(p.x), _num(p.y), _num(p.z)];
    return {
      't': _num(t),
      'at': v(at),
      if (handle != null) 'handle': v(handle!),
      if (inHandle != null) 'in': v(inHandle!),
      if (outHandle != null) 'out': v(outHandle!),
      if (ease != null) 'ease': ease!.key,
    };
  }
}

/// [v] as a scene file writes it: a whole number without its `.0`, else
/// rounded to a millionth.
num _num(double v) {
  final r = (v * 1e6).round() / 1e6;
  return r == r.roundToDouble() ? r.round() : r;
}

/// The course: [keys] joined by cubic beziers (key, key + leaving handle,
/// next key + its arriving handle, next key), walked so the part's speed is
/// continuous through every key and eases from rest at the first and to
/// rest at the last. Before the first key it sits at the first; after the
/// last, at the last. A key with its own [PathKey.ease] is arrived at along
/// that ease instead, over the stretch of path that leads to it.
///
/// Speed along the curve follows a monotone cubic through each key's time
/// and its distance along the path (Fritsch–Carlson), so a key is reached
/// exactly at its time, the part never runs backwards, and there is no jolt
/// at the middle keys.
class ShotPath {
  /// The keys, in time order.
  final List<PathKey> keys;

  /// A path through [keys] (at least one).
  ShotPath(this.keys) : assert(keys.isNotEmpty) {
    for (var i = 0; i + 1 < keys.length; i++) {
      if (keys[i + 1].t <= keys[i].t) {
        throw ArgumentError('path keys must be in time order');
      }
      _segments.add(_Segment(_control(i)));
    }
    _lengths.add(0);
    for (final s in _segments) {
      _lengths.add(_lengths.last + s.length);
    }
    _slopes = _hermiteSlopes();
  }

  /// Reads a list of [PathKey.fromJson] maps.
  factory ShotPath.fromJson(List<Object?> json) => ShotPath([
    for (final k in json) PathKey.fromJson((k! as Map).cast<String, Object?>()),
  ]);

  final _segments = <_Segment>[];

  /// Distance along the path at each key, in points.
  final _lengths = <double>[];
  late final List<double> _slopes;

  /// The whole path's length, in points.
  double get length => _lengths.last;

  /// When the part leaves its first key, in seconds.
  double get start => keys.first.t;

  /// When it reaches its last.
  double get end => keys.last.t;

  List<vm.Vector3> _control(int i) {
    final a = keys[i], b = keys[i + 1];
    return [a.at, a.at + a.leaving, b.at + b.arriving, b.at];
  }

  /// The slope of distance over time at each key: zero at the ends (from
  /// and to rest), and Fritsch–Carlson's weighted harmonic mean of the
  /// neighbouring secants inside, which keeps the curve monotone.
  List<double> _hermiteSlopes() {
    final n = keys.length;
    final m = List<double>.filled(n, 0);
    for (var i = 1; i + 1 < n; i++) {
      final h0 = keys[i].t - keys[i - 1].t, h1 = keys[i + 1].t - keys[i].t;
      final d0 = (_lengths[i] - _lengths[i - 1]) / h0;
      final d1 = (_lengths[i + 1] - _lengths[i]) / h1;
      if (d0 <= 0 || d1 <= 0) continue;
      final w0 = 2 * h1 + h0, w1 = h1 + 2 * h0;
      m[i] = (w0 + w1) / (w0 / d0 + w1 / d1);
    }
    return m;
  }

  /// Distance along the path at [t] seconds.
  double distanceAt(double t) {
    if (keys.length == 1 || t <= start) return 0;
    if (t >= end) return length;
    var i = 0;
    while (keys[i + 1].t < t) {
      i++;
    }
    final t0 = keys[i].t, h = keys[i + 1].t - t0;
    final u = (t - t0) / h;
    final ease = keys[i + 1].ease;
    if (ease != null) {
      return _lengths[i] +
          (_lengths[i + 1] - _lengths[i]) * ease.curve.transform(u);
    }
    final u2 = u * u, u3 = u2 * u;
    final s =
        (2 * u3 - 3 * u2 + 1) * _lengths[i] +
        (u3 - 2 * u2 + u) * h * _slopes[i] +
        (-2 * u3 + 3 * u2) * _lengths[i + 1] +
        (u3 - u2) * h * _slopes[i + 1];
    return s.clamp(_lengths[i], _lengths[i + 1]);
  }

  /// Where the part is at [t] seconds.
  vm.Vector3 at(double t) {
    if (_segments.isEmpty) return keys.first.at.clone();
    if (t > start && t < end) {
      var i = 0;
      while (keys[i + 1].t < t) {
        i++;
      }
      final ease = keys[i + 1].ease;
      if (ease != null) {
        final seg = _segments[i];
        final f = ease.curve.transform(
          (t - keys[i].t) / (keys[i + 1].t - keys[i].t),
        );
        if (f >= 0 && f <= 1) return seg.atDistance(seg.length * f);
        // A spring past its mark: on along the curve's own direction.
        return f > 1
            ? seg.p[3] + seg.direction(1) * ((f - 1) * seg.length)
            : seg.p[0] + seg.direction(0) * (f * seg.length);
      }
    }
    final d = distanceAt(t);
    var i = 0;
    while (i + 1 < _segments.length && d > _lengths[i + 1]) {
      i++;
    }
    return _segments[i].atDistance(d - _lengths[i]);
  }
}

/// One cubic bezier, with a table from distance along it to its parameter.
class _Segment {
  _Segment(this.p) {
    var last = p[0];
    _table.add(0);
    for (var k = 1; k <= _steps; k++) {
      final q = point(k / _steps);
      _table.add(_table.last + (q - last).length);
      last = q;
    }
  }

  static const _steps = 256;

  final List<vm.Vector3> p;
  final _table = <double>[];

  double get length => _table.last;

  vm.Vector3 point(double u) {
    final v = 1 - u;
    return p[0] * (v * v * v) +
        p[1] * (3 * v * v * u) +
        p[2] * (3 * v * u * u) +
        p[3] * (u * u * u);
  }

  /// The unit direction the curve runs in at [u] (0 or 1): along its
  /// handle, or straight from end to end where the handle is zero.
  vm.Vector3 direction(double u) {
    final d = u >= 1 ? p[3] - p[2] : p[1] - p[0];
    final v = d.length > 1e-9 ? d : p[3] - p[0];
    return v.length > 1e-9 ? v.normalized() : vm.Vector3.zero();
  }

  /// The point [d] points along the curve.
  vm.Vector3 atDistance(double d) {
    if (length == 0) return p[0].clone();
    final target = d.clamp(0.0, length);
    var lo = 0, hi = _steps;
    while (hi - lo > 1) {
      final mid = (lo + hi) >> 1;
      if (_table[mid] < target) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final span = _table[hi] - _table[lo];
    final f = span == 0 ? 0.0 : (target - _table[lo]) / span;
    return point((lo + f) / _steps);
  }
}

/// [a] in degrees, in radians.
double radians(num a) => a * math.pi / 180;
