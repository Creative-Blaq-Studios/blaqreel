// Squircle outlines and the meshes built from them: a flat cap and a rounded
// side wall. Ported from prototype P4 (flutter_scene phone slab).
//
// World units throughout the 3D stage: 1 unit = 100 logical points. Outlines
// are in the x/y plane, y up, counter-clockwise, centred on the origin.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// The product of [ms], left to right, typed (vector_math's `*` is dynamic).
vm.Matrix4 mul(List<vm.Matrix4> ms) {
  final out = ms.first.clone();
  for (final m in ms.skip(1)) {
    out.multiply(m);
  }
  return out;
}

/// World units per logical point: one world unit is 100 pt.
const double stageUnitsPerPoint = 0.01;

/// A squircle (superellipse corners of exponent [n]) of [w] x [h] with
/// corners [e] long, centred on the origin, y up, counter-clockwise,
/// [perCorner] points per corner. At n = 2 the corners are circular.
List<vm.Vector2> squircle(
  double w,
  double h,
  double e,
  double n, {
  int perCorner = 24,
}) {
  final pts = <vm.Vector2>[];
  final hx = w / 2, hy = h / 2;
  final centres = [
    vm.Vector2(hx - e, -hy + e),
    vm.Vector2(hx - e, hy - e),
    vm.Vector2(-hx + e, hy - e),
    vm.Vector2(-hx + e, -hy + e),
  ];
  for (var c = 0; c < 4; c++) {
    final start = -math.pi / 2 + c * math.pi / 2;
    for (var i = 0; i <= perCorner; i++) {
      final t = start + (math.pi / 2) * i / perCorner;
      final ct = math.cos(t), st = math.sin(t);
      final x = ct.sign * math.pow(ct.abs(), 2 / n) * e;
      final y = st.sign * math.pow(st.abs(), 2 / n) * e;
      pts.add(centres[c] + vm.Vector2(x.toDouble(), y.toDouble()));
    }
  }
  return pts;
}

/// The same squircle as a Flutter [ui.Path] in a box of [w] x [h] logical
/// points with its origin top-left and y down, so a live layer can be
/// clipped to exactly the outline the 3D screen uses.
ui.Path squirclePath(double w, double h, double e, double n) {
  final pts = squircle(w, h, e, n, perCorner: 32);
  final path = ui.Path();
  for (var i = 0; i < pts.length; i++) {
    final x = pts[i].x + w / 2, y = h / 2 - pts[i].y;
    i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
  }
  return path..close();
}

/// Outward 2D normals of a closed CCW outline (averaged edge normals).
List<vm.Vector2> outlineNormals(List<vm.Vector2> o) {
  final n = <vm.Vector2>[];
  for (var i = 0; i < o.length; i++) {
    final prev = o[(i - 1 + o.length) % o.length];
    final next = o[(i + 1) % o.length];
    final d = next - prev;
    n.add(vm.Vector2(d.y, -d.x)..normalize());
  }
  return n;
}

/// Insets every point of a closed outline along its normal.
List<vm.Vector2> inset(List<vm.Vector2> o, double d) {
  final n = outlineNormals(o);
  return [for (var i = 0; i < o.length; i++) o[i] - n[i] * d];
}

/// Accumulates triangles, fixing each one's winding so it faces along the
/// normal it was meant to have (the engine's front-face convention).
class StageMeshBuilder {
  final _pos = <double>[], _nor = <double>[], _uv = <double>[];
  final _idx = <int>[];

  /// Adds a vertex and returns its index.
  int vert(vm.Vector3 p, vm.Vector3 n, [double u = 0, double v = 0]) {
    _pos.addAll([p.x, p.y, p.z]);
    _nor.addAll([n.x, n.y, n.z]);
    _uv.addAll([u, v]);
    return _pos.length ~/ 3 - 1;
  }

  vm.Vector3 _p(int i) =>
      vm.Vector3(_pos[i * 3], _pos[i * 3 + 1], _pos[i * 3 + 2]);
  vm.Vector3 _n(int i) =>
      vm.Vector3(_nor[i * 3], _nor[i * 3 + 1], _nor[i * 3 + 2]);

  /// Adds a triangle, wound to face along its vertices' normals.
  void tri(int a, int b, int c) {
    final cross = (_p(b) - _p(a)).cross(_p(c) - _p(a));
    if (cross.length2 < 1e-14) return;
    final want = _n(a) + _n(b) + _n(c);
    if (cross.dot(want) >= 0) {
      _idx.addAll([a, b, c]);
    } else {
      _idx.addAll([a, c, b]);
    }
  }

  /// The mesh.
  MeshGeometry build() => MeshGeometry.fromArrays(
    positions: Float32List.fromList(_pos),
    normals: Float32List.fromList(_nor),
    texCoords: Float32List.fromList(_uv),
    indices: _idx,
  );
}

/// A flat cap filling [outline] at depth [z], facing [nz] (-1 = toward a
/// camera on the -z side). UVs map the outline's [w] x [h] box to 0..1 with
/// v down, so a texture of the screen lands the right way up.
MeshGeometry capGeometry(
  List<vm.Vector2> outline,
  double z,
  double nz,
  double w,
  double h,
) {
  final b = StageMeshBuilder();
  final n = vm.Vector3(0, 0, nz);
  final centre = b.vert(vm.Vector3(0, 0, z), n, 0.5, 0.5);
  final ring = [
    for (final p in outline)
      b.vert(vm.Vector3(p.x, p.y, z), n, p.x / w + 0.5, 0.5 - p.y / h),
  ];
  for (var i = 0; i < ring.length; i++) {
    b.tri(centre, ring[i], ring[(i + 1) % ring.length]);
  }
  return b.build();
}

/// The side wall of a slab: a front round-over of radius [rf], a straight
/// band, and a back round-over of radius [rk], from z = 0 (front) to [depth].
MeshGeometry rimGeometry(
  List<vm.Vector2> outline,
  double depth,
  double rf,
  double rk, {
  int steps = 8,
}) {
  final b = StageMeshBuilder();
  final normals = outlineNormals(outline);
  final profile = <List<double>>[];
  for (var i = 0; i <= steps; i++) {
    final phi = -math.pi / 2 + (math.pi / 2) * i / steps;
    profile.add([
      rf * (1 - math.cos(phi)),
      rf + rf * math.sin(phi),
      math.cos(phi),
      math.sin(phi),
    ]);
  }
  for (var i = 0; i <= steps; i++) {
    final phi = (math.pi / 2) * i / steps;
    profile.add([
      rk * (1 - math.cos(phi)),
      depth - rk + rk * math.sin(phi),
      math.cos(phi),
      math.sin(phi),
    ]);
  }
  final rows = <List<int>>[];
  for (final pr in profile) {
    final row = <int>[];
    for (var s = 0; s < outline.length; s++) {
      final o = outline[s], nn = normals[s];
      final p = vm.Vector3(o.x - nn.x * pr[0], o.y - nn.y * pr[0], pr[1]);
      final normal = vm.Vector3(nn.x * pr[2], nn.y * pr[2], pr[3])..normalize();
      row.add(b.vert(p, normal));
    }
    rows.add(row);
  }
  for (var r = 0; r + 1 < rows.length; r++) {
    for (var s = 0; s < outline.length; s++) {
      final s2 = (s + 1) % outline.length;
      b.tri(rows[r][s], rows[r + 1][s], rows[r][s2]);
      b.tri(rows[r][s2], rows[r + 1][s], rows[r + 1][s2]);
    }
  }
  return b.build();
}

double _srgbToLinear(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

/// A 0xRRGGBB sRGB colour as linear RGBA, for material factors.
vm.Vector4 linearColor(int hex, [double a = 1]) => vm.Vector4(
  _srgbToLinear(((hex >> 16) & 0xFF) / 255),
  _srgbToLinear(((hex >> 8) & 0xFF) / 255),
  _srgbToLinear((hex & 0xFF) / 255),
  a,
);
