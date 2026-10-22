import 'dart:math' as math;

import 'package:flutter/rendering.dart' hide Layer;
import 'package:flutter/widgets.dart';

/// The kinds of outline a part can be drawn in.
enum PartShapeKind {
  /// Continuous corners, the squircle iOS draws (`RoundedSuperellipseBorder`,
  /// `ClipRSuperellipse`).
  superellipse,

  /// Circular-arc corners (`RoundedRectangleBorder`, a `BoxDecoration`'s
  /// `borderRadius`, `ClipRRect`).
  rounded,

  /// A pill: corners as round as the short side allows.
  stadium,

  /// A circle.
  circle,

  /// Square corners.
  rect,
}

/// The outline a part is drawn in, read from the widget that draws it, so a
/// ring, brackets or a cutout round the part follow its real shape: round
/// round a round button, a squircle round a squircle card.
///
/// A shape is a kind and a corner [radius]; the box it fits is given when
/// the outline is made, so one shape serves a part wherever it moves.
class PartShape {
  /// How far a drawn box may differ from the part's, in either size, and
  /// still be the part's own outline.
  static const _fit = 2.0;

  /// What the outline is.
  final PartShapeKind kind;

  /// The corner radius as the part has it: what [PartShapeKind.superellipse]
  /// and [PartShapeKind.rounded] are drawn with; a pill's or circle's is
  /// half its short side, which its outline works out from the box it is
  /// drawn in.
  final double radius;

  /// A shape of [kind].
  const PartShape(this.kind, [this.radius = 0]);

  /// Continuous corners of [radius].
  const PartShape.superellipse(double radius)
    : this(PartShapeKind.superellipse, radius);

  /// The same shape with its corners [by] larger, for an outline drawn
  /// that far outside the part. Pills and circles follow their box.
  PartShape grown(double by) => switch (kind) {
    PartShapeKind.superellipse ||
    PartShapeKind.rounded => PartShape(kind, math.max(0, radius + by)),
    _ => this,
  };

  /// The outline in [rect], pushed out by [grow] on every side.
  Path pathIn(Rect rect, {double grow = 0}) {
    final r = rect.inflate(grow);
    final short = r.shortestSide / 2;
    return switch (kind) {
      PartShapeKind.rect => Path()..addRect(r),
      PartShapeKind.circle =>
        Path()..addOval(Rect.fromCircle(center: r.center, radius: short)),
      PartShapeKind.stadium =>
        Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(short))),
      PartShapeKind.rounded =>
        Path()..addRRect(
          RRect.fromRectAndRadius(
            r,
            Radius.circular(math.min(radius + grow, short)),
          ),
        ),
      PartShapeKind.superellipse =>
        Path()..addRSuperellipse(
          RSuperellipse.fromRectAndRadius(
            r,
            Radius.circular(math.min(radius + grow, short)),
          ),
        ),
    };
  }

  /// As JSON, for the catalogue's `map.json`.
  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'radius': double.parse(radius.toStringAsFixed(2)),
  };

  /// A shape as [toJson] wrote it; null when it is not one.
  static PartShape? fromJson(Object? json) {
    if (json is! Map) return null;
    final kind = PartShapeKind.values.where((k) => k.name == json['kind']);
    if (kind.isEmpty) return null;
    return PartShape(kind.first, (json['radius'] as num?)?.toDouble() ?? 0);
  }

  @override
  bool operator ==(Object other) =>
      other is PartShape && other.kind == kind && other.radius == radius;

  @override
  int get hashCode => Object.hash(kind, radius);

  @override
  String toString() => 'PartShape(${kind.name}, $radius)';

  /// The outline of the part [part] stands for: the outermost shape its
  /// widgets draw that fits the part's box to within a pixel or two, looking
  /// from the part inward, among what is on screen. Null when no widget in
  /// it draws one (a photo, bare text, a box with padding round its card),
  /// so the caller keeps its own guess.
  ///
  /// It reads a `DecoratedBox` / `Container` decoration (a `ShapeDecoration`
  /// or `BoxDecoration`), a `Material` or `PhysicalShape`, and the clips
  /// `ClipRRect`, `ClipRSuperellipse` and `ClipPath` with a
  /// `ShapeBorderClipper`.
  static PartShape? of(Element part) {
    final top = part.findRenderObject();
    if (top is! RenderBox || !top.hasSize) return null;
    PartShape? found;

    void visit(Element e) {
      if (found != null) return;
      final ro = e is RenderObjectElement ? e.renderObject : null;
      if (ro is RenderBox && ro.hasSize && ro.attached) {
        if (_fits(ro, top)) {
          found = _read(ro);
          if (found != null) return;
        } else if (ro.size.width < top.size.width - _fit ||
            ro.size.height < top.size.height - _fit) {
          // Smaller than the part: what is inside it is not the part's own
          // outline.
          return;
        }
      }
      e.debugVisitOnstageChildren(visit);
    }

    visit(part);
    return found;
  }

  /// The outline [box] itself draws or clips to, in its own box: a card's
  /// decoration, a `Material`'s shape, a clip. Null when it draws none.
  static PartShape? drawnBy(RenderBox box) => _read(box);

  /// Whether [ro] sits where [top] does and is as large, to within [_fit].
  static bool _fits(RenderBox ro, RenderBox top) {
    final r = MatrixUtils.transformRect(
      ro.getTransformTo(top),
      Offset.zero & ro.size,
    );
    final t = Offset.zero & top.size;
    return (r.left - t.left).abs() <= _fit &&
        (r.top - t.top).abs() <= _fit &&
        (r.right - t.right).abs() <= _fit &&
        (r.bottom - t.bottom).abs() <= _fit;
  }

  /// The outline [ro] draws or clips to, in its own box; null when it is
  /// not a box that draws one.
  static PartShape? _read(RenderBox ro) {
    final size = ro.size;
    if (ro is RenderDecoratedBox) {
      return _ofDecoration(ro.decoration, size);
    }
    // A transparent, unclipped box (a `Material` that only holds ink) draws
    // no outline.
    if (ro is RenderPhysicalShape) {
      return _shows(ro.color, ro.elevation, ro.clipBehavior)
          ? _ofClipper(ro.clipper, size)
          : null;
    }
    if (ro is RenderPhysicalModel) {
      if (!_shows(ro.color, ro.elevation, ro.clipBehavior)) return null;
      return ro.shape == BoxShape.circle
          ? _circle(size)
          : _ofRadius(ro.borderRadius, size, superellipse: false);
    }
    if (ro is RenderClipPath && ro.clipBehavior != Clip.none) {
      return _ofClipper(ro.clipper, size);
    }
    if (ro is RenderClipRRect &&
        ro.clipper == null &&
        ro.clipBehavior != Clip.none) {
      return _ofRadius(ro.borderRadius, size, superellipse: false);
    }
    if (ro is RenderClipRSuperellipse &&
        ro.clipper == null &&
        ro.clipBehavior != Clip.none) {
      return _ofRadius(ro.borderRadius, size, superellipse: true);
    }
    return null;
  }

  /// Whether a physical box with these draws or clips anything.
  static bool _shows(Color color, double elevation, Clip clip) =>
      color.a > 0 || elevation > 0 || clip != Clip.none;

  static PartShape? _ofDecoration(Decoration d, Size size) {
    if (d is ShapeDecoration) {
      final paints =
          (d.color?.a ?? 0) > 0 ||
          d.gradient != null ||
          d.image != null ||
          (d.shadows?.isNotEmpty ?? false) ||
          d.shape.dimensions != EdgeInsets.zero;
      return paints ? _ofBorder(d.shape, size) : null;
    }
    if (d is BoxDecoration) {
      // A line under a row is not the row's outline.
      final paints =
          (d.color?.a ?? 0) > 0 ||
          d.gradient != null ||
          d.image != null ||
          (d.boxShadow?.isNotEmpty ?? false) ||
          (d.border?.isUniform ?? false);
      if (!paints) return null;
      if (d.shape == BoxShape.circle) return _circle(size);
      return _ofRadius(d.borderRadius, size, superellipse: false);
    }
    return null;
  }

  static PartShape? _ofClipper(CustomClipper<Path>? c, Size size) =>
      c is ShapeBorderClipper ? _ofBorder(c.shape, size) : null;

  static PartShape? _ofBorder(ShapeBorder s, Size size) {
    if (s is RoundedSuperellipseBorder) {
      return _ofRadius(s.borderRadius, size, superellipse: true);
    }
    if (s is RoundedRectangleBorder) {
      return _ofRadius(s.borderRadius, size, superellipse: false);
    }
    if (s is StadiumBorder) return _pill(size);
    if (s is CircleBorder && s.eccentricity == 0) return _circle(size);
    return null;
  }

  /// A circle, when [size] is square; a circle drawn in a box that is not
  /// is a smaller circle than the box, which is not the part's outline.
  static PartShape? _circle(Size size) =>
      (size.width - size.height).abs() <= _fit
      ? PartShape(PartShapeKind.circle, size.shortestSide / 2)
      : null;

  /// A pill, or a circle when [size] is square.
  static PartShape _pill(Size size) => PartShape(
    (size.width - size.height).abs() <= _fit
        ? PartShapeKind.circle
        : PartShapeKind.stadium,
    size.shortestSide / 2,
  );

  /// The shape of four equal circular corners of [radius]: square, a pill
  /// when they are as round as the box allows, else a rounded or
  /// continuous-cornered rectangle. Null for corners that differ.
  static PartShape? _ofRadius(
    BorderRadiusGeometry? radius,
    Size size, {
    required bool superellipse,
  }) {
    if (radius == null) return const PartShape(PartShapeKind.rect);
    final r = radius.resolve(TextDirection.ltr);
    final corners = [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft];
    final first = corners.first;
    if (corners.any(
      (c) =>
          (c.x - first.x).abs() > 0.5 ||
          (c.y - first.y).abs() > 0.5 ||
          (c.x - c.y).abs() > 0.5,
    )) {
      return null;
    }
    if (first.x <= 0.5) return const PartShape(PartShapeKind.rect);
    final half = size.shortestSide / 2;
    if (superellipse) {
      return PartShape(PartShapeKind.superellipse, math.min(first.x, half));
    }
    return first.x >= half - 0.5
        ? _pill(size)
        : PartShape(PartShapeKind.rounded, first.x);
  }
}
