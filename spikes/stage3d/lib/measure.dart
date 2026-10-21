import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// p50/p90/max of a list of milliseconds.
class Stats {
  Stats(List<double> values)
    : n = values.length,
      p50 = _pct(values, 0.5),
      p90 = _pct(values, 0.9),
      p99 = _pct(values, 0.99),
      max = values.isEmpty ? double.nan : values.reduce(math.max),
      mean = values.isEmpty
          ? double.nan
          : values.reduce((a, b) => a + b) / values.length;

  final int n;
  final double p50, p90, p99, max, mean;

  static double _pct(List<double> v, double p) {
    if (v.isEmpty) return double.nan;
    final s = [...v]..sort();
    return s[((s.length - 1) * p).round()];
  }

  Map<String, Object> toJson() => {
    'n': n,
    'p50': _r(p50),
    'p90': _r(p90),
    'p99': _r(p99),
    'max': _r(max),
    'mean': _r(mean),
  };

  @override
  String toString() =>
      'p50 ${p50.toStringAsFixed(2)}  p90 ${p90.toStringAsFixed(2)}  '
      'p99 ${p99.toStringAsFixed(2)}  max ${max.toStringAsFixed(2)} ms (n=$n)';
}

double _r(double v) => v.isNaN ? -1 : (v * 1000).roundToDouble() / 1000;

/// An RGBA capture in logical pixels.
class Capture {
  Capture(this.bytes, this.width, this.height, this.pixelRatio);
  final Uint8List bytes;
  final int width, height;
  final double pixelRatio;

  static Future<Capture> of(ui.Image image, double pixelRatio) async {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    return Capture(
      data!.buffer.asUint8List(),
      image.width,
      image.height,
      pixelRatio,
    );
  }

  /// The weighted centroid, in logical pixels, of the pixels within
  /// [radius] logical px of [near] whose [channel] (0 red, 1 green) stands
  /// out from the other two. Null when nothing is found.
  ({ui.Offset at, int pixels})? centroid(
    ui.Offset near,
    int channel, {
    double radius = 18,
    int threshold = 40,
  }) {
    final cx = near.dx * pixelRatio, cy = near.dy * pixelRatio;
    final r = radius * pixelRatio;
    var sw = 0.0, sx = 0.0, sy = 0.0;
    var count = 0;
    for (
      var y = math.max(0, (cy - r).floor());
      y < math.min(height, (cy + r).ceil());
      y++
    ) {
      for (
        var x = math.max(0, (cx - r).floor());
        x < math.min(width, (cx + r).ceil());
        x++
      ) {
        final i = (y * width + x) * 4;
        final c = [bytes[i], bytes[i + 1], bytes[i + 2]];
        final others = channel == 0
            ? math.max(c[1], c[2])
            : math.max(c[0], c[2]);
        final w = (c[channel] - others).toDouble();
        if (w < threshold) continue;
        sw += w;
        sx += w * (x + 0.5);
        sy += w * (y + 0.5);
        count++;
      }
    }
    if (count == 0) return null;
    return (
      at: ui.Offset(sx / sw / pixelRatio, sy / sw / pixelRatio),
      pixels: count,
    );
  }
}
