// A Transform for layers seen through the 3D camera that renders the same
// pixels on every launch.
//
// Why: Impeller draws text under a transform that is more than a
// translation and a scale by sampling its glyph atlas between texels. Each
// glyph is uploaded with a pixel of padding drawn into memory the engine
// never clears (the glyph's bitmap comes from tryAllocPixels, not zeroed),
// so a glyph's anti-aliased edge picks up whatever bytes that memory last
// held. Text under the camera's perspective therefore came out 1 to 3
// levels in 255 different from launch to launch
// (found when renders of one 3D scene differed). Flat text does not have the problem: its
// glyphs snap to pixels and are read at texel centres, which is why the
// step-1 clock proof repeated.
//
// So the child is drawn flat, pixel-aligned, into a layer of its own, and
// that finished picture is laid on the transform (an ImageFilter.matrix,
// as Transform does when given a filterQuality). The picture is drawn at a
// whole multiple of its points, as large as the transform shows it, so
// text keeps its detail when the camera brings a layer close.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// [child] painted through [transform] the way [Transform] paints it, but
/// drawn flat first and then laid on the transform, so its pixels do not
/// depend on the engine's glyph atlas. Use it for any layer the 3D camera
/// tilts.
///
/// Layout, hit testing and `getTransformTo` see [transform] (about
/// [alignment], as [Transform] has it) exactly.
class FlatTransform extends SingleChildRenderObjectWidget {
  /// The matrix, from the child's points to the parent's.
  final Matrix4 transform;

  /// Where in the child [transform] is applied about; null is its top left.
  final AlignmentGeometry? alignment;

  /// Paints [child] flat, then through [transform].
  const FlatTransform({
    super.key,
    required this.transform,
    this.alignment,
    super.child,
  });

  /// The most a flat picture is drawn larger than its points (×3: a 393 pt
  /// screen at 2 px a point is then 2,358 px across).
  static const maxOversample = 3;

  /// How many times larger than its points the flat picture is drawn: the
  /// most [m] enlarges any part of a [size] child, rounded up, from 1 to
  /// [maxOversample]. A whole number, so the picture's glyphs still snap to
  /// its pixels.
  ///
  /// [room] is the most the enlarged picture may span before the engine
  /// culls it. The engine culls what is drawn under the picture's filter to
  /// the clip above it as if the filter were not there, so a picture drawn
  /// larger than that clip loses whatever falls past it: a screen brought
  /// close drew without its right-hand values, its lower rows and its tab
  /// bar. So the picture is never drawn larger than fits; null is no limit.
  static int oversample(Matrix4 m, Size size, {Size? room}) {
    var most = 0.0;
    for (final p in [
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
      size.center(Offset.zero),
    ]) {
      most = math.max(most, _scaleAt(m, p));
    }
    if (!most.isFinite) return 1;
    var cap = maxOversample;
    if (room != null && size.width > 0 && size.height > 0) {
      final fits = math.min(room.width / size.width, room.height / size.height);
      cap = math.min(cap, fits.isFinite ? fits.floor() : cap);
    }
    // A hair over a whole number still counts as that number, so a layer
    // shown at its own size is not drawn twice as large for a rounding.
    return (most - 1e-3).ceil().clamp(1, math.max(1, cap));
  }

  /// How much [m] enlarges a short step from [p], across or down.
  static double _scaleAt(Matrix4 m, Offset p) {
    const d = 0.5;
    final o = MatrixUtils.transformPoint(m, p);
    final x = MatrixUtils.transformPoint(m, p + const Offset(d, 0));
    final y = MatrixUtils.transformPoint(m, p + const Offset(0, d));
    return math.max((x - o).distance, (y - o).distance) / d;
  }

  @override
  RenderFlatTransform createRenderObject(BuildContext context) =>
      RenderFlatTransform(
        transform: transform,
        alignment: alignment,
        textDirection: Directionality.maybeOf(context),
      );

  @override
  void updateRenderObject(
    BuildContext context,
    RenderFlatTransform renderObject,
  ) {
    renderObject
      ..transform = transform
      ..alignment = alignment
      ..textDirection = Directionality.maybeOf(context);
  }
}

/// Where [RenderFlatTransform] draws its flat picture: the child's point p
/// lands at `p × scale + offset` in this box's points.
///
/// Why: inside the pass a matrix image filter draws into, the engine limits
/// every nested pass, and culls every nested picture, to the stage's rect in
/// that pass's own points (`Canvas::GetLocalCoverageLimit` ends by cutting
/// to the size of the frame being rendered). The flat picture lives in those
/// points, so whatever of it falls past the stage loses its nested parts: a
/// 852-point screen in a 16:9 film (a 540-point stage) drew its lower cards
/// as empty boxes, at any angle. So a picture that would run past the stage
/// is drawn smaller, by the most that fits, and moved by whole points until
/// what the camera shows of it lies inside the stage; the transform it is
/// laid on takes both back out.
@immutable
class FlatPlacement {
  /// A placement.
  const FlatPlacement({required this.scale, this.offset = Offset.zero});

  /// How many times larger than its points the picture is drawn.
  final double scale;

  /// Where the child's top left is drawn, in this box's points: always
  /// whole points, so the picture stays on the pixel grid.
  final Offset offset;

  /// Fractional scales are whole numbers of these, so the engine's text
  /// (which rounds a scale to the nearest 1/200) is drawn at exactly the
  /// size of its glyphs in the atlas and still snaps to pixels.
  static const steps = 200;

  /// The flat picture of a [size] child, in this box's points.
  Rect rectOf(Size size) => offset & size * scale;

  /// The child's points to the flat picture's.
  Matrix4 get matrix => offset == Offset.zero
      ? Matrix4.diagonal3Values(scale, scale, 1)
      : (Matrix4.translationValues(offset.dx, offset.dy, 0)
          ..scaleByDouble(scale, scale, 1, 1));

  /// Where a [size] child drawn through [m] is drawn flat, given the [room]
  /// from this box's top left to the far corner of the clip above and that
  /// clip's rect [clip] in this box's points (see
  /// [RenderFlatTransform]).
  ///
  /// A child that fits the room is drawn at this box's top left,
  /// [FlatTransform.oversample] times its points, as it always was. One that
  /// does not is drawn by the largest scale (a whole number from 1 up to
  /// what [m] shows it at; below 1, a whole number of [steps]ths) at which
  /// the part of it [m] brings onto the clip fits the clip, moved by whole
  /// points so that part lies inside the clip.
  static FlatPlacement of(Matrix4 m, Size size, {Size? room, Rect? clip}) {
    final k = FlatTransform.oversample(m, size, room: room).toDouble();
    if (room == null ||
        clip == null ||
        size.isEmpty ||
        (size.width <= room.width && size.height <= room.height)) {
      return FlatPlacement(scale: k);
    }
    // What the clip shows of the child, in its own points: the child cut to
    // where it is in front of the eye, then to each edge of the clip (the
    // homography's rows x, y and w are linear, so every cut is a line).
    final s = m.storage;
    double x(Offset p) => s[0] * p.dx + s[4] * p.dy + s[12];
    double y(Offset p) => s[1] * p.dx + s[5] * p.dy + s[13];
    double w(Offset p) => s[3] * p.dx + s[7] * p.dy + s[15];
    final wc = w(size.center(Offset.zero));
    if (!(wc > 0)) return FlatPlacement(scale: k);
    var part = HorizonPlan._cut([
      Offset.zero,
      Offset(size.width, 0),
      Offset(size.width, size.height),
      Offset(0, size.height),
    ], (p) => w(p) - wc * 1e-4);
    for (final edge in <double Function(Offset)>[
      (p) => x(p) - clip.left * w(p),
      (p) => clip.right * w(p) - x(p),
      (p) => y(p) - clip.top * w(p),
      (p) => clip.bottom * w(p) - y(p),
    ]) {
      part = HorizonPlan._cut(part, edge);
    }
    if (part.length < 3) return FlatPlacement(scale: k);
    // A little round it for the filter's sampling, in whole points.
    final shown = HorizonPlan._bounds(
      part,
    ).inflate(2).intersect(Offset.zero & size);
    final src = Rect.fromLTRB(
      shown.left.floorToDouble(),
      shown.top.floorToDouble(),
      shown.right.ceilToDouble(),
      shown.bottom.ceilToDouble(),
    );
    if (src.isEmpty) return FlatPlacement(scale: k);
    // A point short each way: the move is rounded up to whole points.
    final fit = math.min(
      (clip.width - 1) / src.width,
      (clip.height - 1) / src.height,
    );
    final most = FlatTransform.oversample(m, size).toDouble();
    final double scale;
    if (fit >= 1) {
      scale = math.min(most, fit.floorToDouble());
    } else {
      final n = (fit * steps).floor();
      if (n < 1) return FlatPlacement(scale: k);
      scale = n / steps;
    }
    return FlatPlacement(
      scale: scale,
      offset: Offset(
        (clip.left - src.left * scale).ceilToDouble(),
        (clip.top - src.top * scale).ceilToDouble(),
      ),
    );
  }
}

/// How [RenderFlatTransform] lays a picture whose plane is seen so steeply
/// that its horizon (the line its far distance converges on) crosses the
/// clip above it: see [HorizonPlan.of].
///
/// Why: Impeller sizes the offscreen pass of a matrix image filter by
/// mapping the clip back through the filter's inverse
/// (`MatrixFilterContents::GetFilterSourceCoverage`, a plain
/// `TransformBounds` with no near-plane clipping). A clip corner past the
/// horizon has a negative w there and lands on the wrong side, so the pass
/// comes out too small: a phone hinged 68° or more away from the camera
/// lost most of its screen and showed the phone's back instead. So the
/// clip the engine sees there must lie wholly on the near side of the
/// horizon.
///
/// Two more things the engine does shape where that clip can go. It culls
/// a filter's picture whole when the picture misses the clips above as if
/// the filter were not there, so the clip must overlap the flat picture at
/// this box's top left. And inside a pass it limits every nested pass to
/// the screen's size in that pass's own points
/// (`Canvas::GetLocalCoverageLimit`), so a picture laid into a pass of its
/// own must land inside the stage's rect there. So the clip is the bounds
/// of what is shown when those clear the horizon and overlap the flat
/// picture; else the picture is laid into a pass of its own, moved (by
/// whole points, so its pixels map one to one) and, when a slanted horizon
/// cuts the corner of any rect round it, turned until the horizon is level;
/// and that pass is moved back.
@immutable
class HorizonPlan {
  /// A plan.
  const HorizonPlan({required this.clip, this.turn});

  /// The rect the laid picture is clipped to, in the space [turn] maps to:
  /// it holds all of the picture the clip above shows, and its every
  /// corner is on the near side of the horizon.
  final Rect clip;

  /// This box's points to the pass the picture is laid into, or null to
  /// lay it straight into this box's own.
  final Matrix4? turn;

  /// The least a corner of [clip] stays clear of the horizon, in points.
  static const margin = 1.0;

  /// The plan for a [size] layer drawn through [m], under a clip of
  /// [clip] (both in this box's points), its flat picture drawn over the
  /// rect [flat] (by default its own size at this box's top left; see
  /// [FlatPlacement]); or null when nothing needs doing: the clip is
  /// already clear of the horizon, or [m] has none.
  static HorizonPlan? of(Matrix4 m, Size size, Rect clip, {Rect? flat}) {
    final s = m.storage;
    double wAt(Offset p) => s[3] * p.dx + s[7] * p.dy + s[15];
    // The horizon: where the inverse of the 3 × 3 homography (rows x, y, w
    // of m; its z is unused) has w = 0, the third row of its adjugate.
    final n0 = s[1] * s[7] - s[5] * s[3];
    final n1 = s[4] * s[3] - s[0] * s[7];
    final n2 = s[0] * s[5] - s[4] * s[1];
    final len = math.sqrt(n0 * n0 + n1 * n1);
    final centre = size.center(Offset.zero);
    final wc = wAt(centre);
    if (!(len > 1e-12) || !len.isFinite || !(wc > 0)) return null;
    final seen = MatrixUtils.transformPoint(m, centre);
    final sign = (n0 * seen.dx + n1 * seen.dy + n2).sign;
    if (sign == 0) return null;
    // Points from the horizon, positive on the side the picture is on.
    double side(Offset q) => sign * (n0 * q.dx + n1 * q.dy + n2) / len;
    bool clear(Rect r) => [
      r.topLeft,
      r.topRight,
      r.bottomLeft,
      r.bottomRight,
    ].every((q) => side(q) >= margin);
    if (clear(clip)) return null;

    // What of the layer the clip shows: its part in front of the eye,
    // projected, then cut to the clip.
    var part = _cut([
      Offset.zero,
      Offset(size.width, 0),
      Offset(size.width, size.height),
      Offset(0, size.height),
    ], (p) => wAt(p) - wc * 1e-4);
    part = [for (final p in part) MatrixUtils.transformPoint(m, p)];
    for (final edge in <double Function(Offset)>[
      (p) => p.dx - clip.left,
      (p) => clip.right - p.dx,
      (p) => p.dy - clip.top,
      (p) => clip.bottom - p.dy,
    ]) {
      part = _cut(part, edge);
    }
    if (part.length < 3) return const HorizonPlan(clip: Rect.zero);

    final shown = _bounds(part);
    final picture = flat ?? Offset.zero & size;

    // Straight: the shown part's bounds, a little wider for anti-aliased
    // edges when the horizon allows.
    for (final r in [shown.inflate(2).intersect(clip), shown]) {
      if (!clear(r)) continue;
      if (r.overlaps(picture)) return HorizonPlan(clip: r);
      // Moved by whole points to the clip's top left, over the picture.
      return _settle(Matrix4.identity(), shown, side, clip, picture);
    }

    // Turned by the least angle that lays the horizon along an axis, so
    // a rect round the part can stay clear of it.
    final away = math.atan2(sign * n1, sign * n0);
    final a = -away - (math.pi / 2) * (-away / (math.pi / 2)).roundToDouble();
    final turn = Matrix4.rotationZ(a);
    final back = Matrix4.inverted(turn);
    double sideT(Offset q) => side(MatrixUtils.transformPoint(back, q));
    var b = _bounds([
      for (final p in part) MatrixUtils.transformPoint(turn, p),
    ]);
    // Off the horizon, which runs along x or y here; what is cut is a sliver
    // under a point thick at the far end, where the layer is foreshortened
    // to nothing.
    final e = [b.topLeft, b.topRight, b.bottomLeft, b.bottomRight];
    final gx = sideT(b.topLeft + const Offset(1, 0)) - sideT(b.topLeft);
    final gy = sideT(b.topLeft + const Offset(0, 1)) - sideT(b.topLeft);
    final worst = e.map(sideT).reduce(math.min);
    if (worst < margin) {
      final need = margin - worst;
      if (gy.abs() >= gx.abs()) {
        b = gy > 0
            ? Rect.fromLTRB(b.left, b.top + need / gy, b.right, b.bottom)
            : Rect.fromLTRB(b.left, b.top, b.right, b.bottom + need / gy);
      } else {
        b = gx > 0
            ? Rect.fromLTRB(b.left + need / gx, b.top, b.right, b.bottom)
            : Rect.fromLTRB(b.left, b.top, b.right + need / gx, b.bottom);
      }
    }
    if (b.isEmpty) return const HorizonPlan(clip: Rect.zero);
    return _settle(turn, b, side, clip, picture);
  }

  // Lays [b] (the shown part's bounds after [r]) at the top left of
  // [clip], where it overlaps the flat [picture] and lies inside the
  // stage's rect, shrunk only if it would not fit; null if no rect round it
  // clears the horizon.
  static HorizonPlan? _settle(
    Matrix4 r,
    Rect b,
    double Function(Offset) side,
    Rect clip,
    Rect picture,
  ) {
    // Shrunk only when it cannot fit the stage's rect as it is.
    final fit = math.min(
      1.0,
      math.min(clip.width / b.width, clip.height / b.height),
    );
    if (!(fit > 0)) return null;
    final w = b.width * fit, h = b.height * fit;
    for (final slack in [2.0, 0.0]) {
      // Whole points, so a pass that is only moved maps pixels one to one.
      final t = Offset(
        (clip.left - b.left * fit + math.min(slack, (clip.width - w) / 2))
            .ceilToDouble(),
        (clip.top - b.top * fit + math.min(slack, (clip.height - h) / 2))
            .ceilToDouble(),
      );
      final turn = Matrix4.translationValues(t.dx, t.dy, 0)
        ..scaleByDouble(fit, fit, 1, 1)
        ..multiply(r);
      final laid = Rect.fromLTWH(
        b.left * fit + t.dx,
        b.top * fit + t.dy,
        w,
        h,
      ).inflate(slack);
      if (!laid.overlaps(picture)) continue;
      final undo = Matrix4.inverted(turn);
      final corners = [
        laid.topLeft,
        laid.topRight,
        laid.bottomLeft,
        laid.bottomRight,
      ];
      if (corners.every(
        (q) => side(MatrixUtils.transformPoint(undo, q)) >= margin,
      )) {
        return HorizonPlan(clip: laid, turn: turn);
      }
    }
    return null;
  }

  static Rect _bounds(List<Offset> points) {
    var l = double.infinity, t = double.infinity;
    var r = -double.infinity, b = -double.infinity;
    for (final p in points) {
      l = math.min(l, p.dx);
      t = math.min(t, p.dy);
      r = math.max(r, p.dx);
      b = math.max(b, p.dy);
    }
    return Rect.fromLTRB(l, t, r, b);
  }

  // The convex polygon [poly] cut to where [inside] is not negative.
  static List<Offset> _cut(List<Offset> poly, double Function(Offset) inside) {
    final out = <Offset>[];
    for (var i = 0; i < poly.length; i++) {
      final p = poly[(i + poly.length - 1) % poly.length], q = poly[i];
      final dp = inside(p), dq = inside(q);
      if ((dp < 0) != (dq < 0)) {
        out.add(Offset.lerp(p, q, dp / (dp - dq))!);
      }
      if (dq >= 0) out.add(q);
    }
    return out;
  }
}

/// The render object of [FlatTransform]: a [RenderTransform] (so layout,
/// hit testing and paint transforms are Flutter's own) that paints its
/// child flat, where [FlatPlacement.of] puts it (most often at its top left,
/// [FlatTransform.oversample] times its points), and lays that picture on
/// the transform.
class RenderFlatTransform extends RenderTransform {
  /// The room from this box's top left to the far corner of the nearest
  /// clip above it, in this box's points: what the engine keeps of a
  /// picture drawn here. Null when nothing above clips.
  Size? _room() {
    for (var node = parent; node != null; node = node.parent) {
      if (node is RenderBox && _clips(node)) {
        final at = MatrixUtils.transformPoint(
          getTransformTo(node),
          Offset.zero,
        );
        return Size(node.size.width - at.dx, node.size.height - at.dy);
      }
    }
    return null;
  }

  /// The nearest clip above this box, in this box's points; null when
  /// nothing above clips or the way to it turns or tilts (so its rect is
  /// not a rect here).
  Rect? _clipRect() {
    for (var node = parent; node != null; node = node.parent) {
      if (node is RenderBox && _clips(node)) {
        final m = getTransformTo(node);
        final s = m.storage;
        if (s[1] != 0 || s[4] != 0 || s[3] != 0 || s[7] != 0) return null;
        final back = Matrix4.tryInvert(m);
        if (back == null) return null;
        return MatrixUtils.transformRect(back, Offset.zero & node.size);
      }
    }
    return null;
  }

  static bool _clips(RenderBox box) => switch (box) {
    RenderStack(:final clipBehavior) => clipBehavior != Clip.none,
    RenderClipRect() || RenderClipRRect() || RenderClipPath() => true,
    _ => false,
  };

  /// A flat-then-transformed child.
  RenderFlatTransform({
    required super.transform,
    super.alignment,
    super.textDirection,
  }) : super(filterQuality: FilterQuality.medium);

  final _scale = LayerHandle<TransformLayer>();
  final _clip = LayerHandle<ClipRectLayer>();
  final _moveBack = LayerHandle<ImageFilterLayer>();
  final _open = LayerHandle<ClipRectLayer>();

  // Far past anything drawn: a clip that keeps it all.
  static const _everywhere = Rect.fromLTRB(-1e6, -1e6, 1e6, 1e6);

  @override
  void dispose() {
    _scale.layer = null;
    _clip.layer = null;
    _moveBack.layer = null;
    _open.layer = null;
    super.dispose();
  }

  /// Whether what is painted is shown on a browser's own canvas and taken
  /// from there, rather than read back as a picture (the browser lane
  /// encoding in the page).
  ///
  /// Why it matters here: before a browser's engine paints to its canvas it
  /// measures the scene on a recording canvas, and there it clips what is
  /// under a matrix filter to the filter's bounds *after* the filter, in the
  /// points the picture is drawn in *before* it; every picture that misses
  /// that clip is then left out. The flat picture is drawn in one place and
  /// laid in another, so its pictures were culled by where the layer lands:
  /// a lifted part drew as nothing, and a phone lost its status bar and its
  /// lower buttons. A scene read back as a picture is not measured, which is
  /// why only the canvas showed it.
  ///
  /// So, when this is true, each filter is given room: a rect of nothing
  /// drawn under it, as large as what the filter must take to cover the
  /// flat picture ([canvasRoom]), which widens the filter's bounds until
  /// every picture of the flat picture is kept. A layer that cannot be given
  /// room (its horizon crosses the flat picture, or the room would be
  /// enormous) is counted in [canvasUnsure], and the frame is read back as a
  /// picture instead.
  static bool onCanvas = false;

  /// Whether a layer now painted may not show whole on a browser's canvas
  /// (see [onCanvas]): the frame is to be read back as a picture.
  static bool get canvasUnsure => _unsure.isNotEmpty;

  // The boxes whose last paint could not be given room.
  static final _unsure = <RenderFlatTransform>{};

  /// The most a filter's room may span, in points: past it the offscreen
  /// pass a browser makes for the filter would be too large to be worth it.
  static const mostRoom = 4096.0;

  /// The rect that a matrix filter of [m] must be given for its bounds to
  /// hold [target]: the bounds of every point [m] brings onto [target].
  /// Null when there is none worth drawing: [m] cannot be undone, part of
  /// [target] lies at or past the horizon of [m] (nothing in front of the
  /// eye lands there), or the rect would span more than [mostRoom].
  static Rect? canvasRoom(Matrix4 m, Rect target) {
    if (target.isEmpty || !target.isFinite) return null;
    final s = m.storage;
    final a = s[0], b = s[4], c = s[12];
    final d = s[1], e = s[5], f = s[13];
    final g = s[3], h = s[7], i = s[15];
    final det = a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g);
    if (det == 0 || !det.isFinite) return null;
    // The inverse of the 3 x 3 homography, up to det: its adjugate.
    final sign = det.sign;
    double x(Offset q) =>
        (e * i - f * h) * q.dx + (c * h - b * i) * q.dy + (b * f - c * e);
    double y(Offset q) =>
        (f * g - d * i) * q.dx + (a * i - c * g) * q.dy + (c * d - a * f);
    // Positive where q is where a point in front of the eye lands, and
    // nearing 0 at the horizon, where that point runs off to the distance.
    double w(Offset q) =>
        sign *
        ((d * h - e * g) * q.dx + (b * g - a * h) * q.dy + (a * e - b * d));
    final corners = [
      target.topLeft,
      target.topRight,
      target.bottomRight,
      target.bottomLeft,
    ];
    final ws = [for (final q in corners) w(q)];
    final most = ws.reduce(math.max);
    // A corner whose point is over 20 times as far as the nearest's is as
    // good as on the horizon.
    if (!(most > 0) || ws.any((v) => !(v > most / 20))) return null;
    var l = double.infinity, t = double.infinity;
    var r = -double.infinity, bottom = -double.infinity;
    for (var k = 0; k < 4; k++) {
      final px = sign * x(corners[k]) / ws[k],
          py = sign * y(corners[k]) / ws[k];
      l = math.min(l, px);
      t = math.min(t, py);
      r = math.max(r, px);
      bottom = math.max(bottom, py);
    }
    final room = Rect.fromLTRB(
      l.floorToDouble() - 1,
      t.floorToDouble() - 1,
      r.ceilToDouble() + 1,
      bottom.ceilToDouble() + 1,
    );
    if (!room.isFinite || room.longestSide > mostRoom) return null;
    return room;
  }

  @override
  void detach() {
    _unsure.remove(this);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    _unsure.remove(this);
    final effective = Matrix4.identity();
    applyPaintTransform(child, effective);
    final det = effective.determinant();
    if (det == 0 || !det.isFinite) {
      layer = null;
      _scale.layer = null;
      _clip.layer = null;
      _moveBack.layer = null;
      _open.layer = null;
      return;
    }
    final clip = _clipRect();
    final place = FlatPlacement.of(effective, size, room: _room(), clip: clip);
    final plan = clip == null
        ? null
        : HorizonPlan.of(effective, size, clip, flat: place.rectOf(size));
    if (plan == null) {
      _clip.layer = null;
      _moveBack.layer = null;
      _lay(context, offset, effective, place, clip);
      return;
    }
    // A clip of its own round where the picture lands, and at times a pass
    // of its own: a canvas culls the flat picture's parts against both.
    if (onCanvas) _unsure.add(this);
    final turn = plan.turn;
    final onto = turn == null ? effective : (turn.clone()..multiply(effective));
    void clipped(PaintingContext context, Offset offset) {
      _clip.layer = context.pushClipRect(
        true,
        offset,
        plan.clip,
        (context, offset) => _lay(context, offset, onto, place, null),
        oldLayer: _clip.layer,
      );
    }

    if (turn == null) {
      _moveBack.layer = null;
      clipped(context, offset);
      return;
    }
    // Laid into a pass of its own, moved, then moved back.
    final filter = ui.ImageFilter.matrix(
      _about(offset, Matrix4.inverted(turn)).storage,
      filterQuality: FilterQuality.medium,
    );
    final outer = _moveBack.layer ??= ImageFilterLayer();
    outer.imageFilter = filter;
    context.pushLayer(outer, clipped, offset);
  }

  // [m] (in this box's points) about the paint [offset].
  static Matrix4 _about(Offset offset, Matrix4 m) =>
      Matrix4.translationValues(offset.dx, offset.dy, 0)
        ..multiply(m)
        ..translateByDouble(-offset.dx, -offset.dy, 0, 1);

  // Paints the child flat where [place] puts it, and lays that picture on
  // [onto] (the child's points to this box's). [clip] is the clip above, in
  // this box's points, when it is a rect here.
  void _lay(
    PaintingContext context,
    Offset offset,
    Matrix4 onto,
    FlatPlacement place,
    Rect? clip,
  ) {
    final child = this.child!;
    // The picture is drawn larger or smaller by a pure scale and moved by
    // whole points (so it stays pixel-aligned), and the matrix it is laid
    // on takes both back out.
    final k = place.scale, t = place.offset;
    final back = onto.clone()..scaleByDouble(1 / k, 1 / k, 1, 1);
    if (t != Offset.zero) back.translateByDouble(-t.dx, -t.dy, 0, 1);
    final m = _about(offset, back);
    final filter = ui.ImageFilter.matrix(
      m.storage,
      filterQuality: FilterQuality.medium,
    );
    final ImageFilterLayer filterLayer;
    if (layer case final ImageFilterLayer l) {
      filterLayer = l..imageFilter = filter;
    } else {
      filterLayer = ImageFilterLayer(imageFilter: filter);
      layer = filterLayer;
    }
    // See [onCanvas]: room for what of the flat picture the clip above
    // keeps, which is all a canvas is asked to show of it.
    Rect? room;
    if (onCanvas) {
      var flat = place.rectOf(size);
      if (clip != null) flat = flat.intersect(clip);
      if (flat.width > 0 && flat.height > 0) {
        room = canvasRoom(m, flat.shift(offset));
        if (room == null) _unsure.add(this);
      }
    }
    context.pushLayer(filterLayer, (context, offset) {
      if (room != null) {
        context.canvas.drawRect(room, Paint()..color = const Color(0x00000000));
      }
      // A clip that cuts nothing, first: the engine holds a layer's image
      // filter back until a clip or a transform other than a move needs
      // it, and culls whatever it meets before then to the clip above as
      // if the filter were not there. At k = 1 the scale is no transform
      // at all, so every part of the picture lying past the stage in flat
      // points (rows below 540 of a screen in a 16:9 film) was dropped.
      _open.layer = context.pushClipRect(true, offset, _everywhere, (
        context,
        offset,
      ) {
        _scale.layer = context.pushTransform(
          true,
          offset,
          place.matrix,
          (context, offset) => context.paintChild(child, offset),
          oldLayer: _scale.layer,
        );
      }, oldLayer: _open.layer);
    }, offset);
  }
}
