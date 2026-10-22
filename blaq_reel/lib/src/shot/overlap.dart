// Whether words on the frame cover a phone's screen: both are convex
// quads on the frame (a line of words turned by its pose, the screen
// through the camera), so they overlap unless some edge of either
// separates them.
import 'dart:math' as math;
import 'dart:ui';

/// How far convex polygons [a] and [b] (corners in order) run into each
/// other, in their points: the least overlap along any of their edges'
/// normals, 0 when they do not touch.
double overlapDepth(List<Offset> a, List<Offset> b) {
  if (a.length < 3 || b.length < 3) return 0;
  var least = double.infinity;
  for (final poly in [a, b]) {
    for (var i = 0; i < poly.length; i++) {
      final e = poly[(i + 1) % poly.length] - poly[i];
      final len = e.distance;
      if (len == 0) continue;
      final n = Offset(-e.dy / len, e.dx / len);
      double lo(List<Offset> p) =>
          p.map((q) => q.dx * n.dx + q.dy * n.dy).reduce(math.min);
      double hi(List<Offset> p) =>
          p.map((q) => q.dx * n.dx + q.dy * n.dy).reduce(math.max);
      final o = math.min(hi(a), hi(b)) - math.max(lo(a), lo(b));
      if (o <= 0) return 0;
      if (o < least) least = o;
    }
  }
  return least.isFinite ? least : 0;
}

/// Whether [words] (a quad each line) run more than [depth] points into
/// [screen].
bool wordsCover(
  List<Offset> screen,
  List<List<Offset>> words, {
  double depth = 2,
}) => words.any((w) => overlapDepth(screen, w) > depth);
