import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// One captured frame: its pixels, row by row from the top left, four bytes
/// each (R, G, B, A).
class CapturedFrame {
  /// Width in pixels.
  final int width;

  /// Height in pixels.
  final int height;

  /// The pixels.
  final Uint8List rgba;

  /// Whether colour is multiplied by alpha already (the engine's
  /// `rawRgba`) or not (`rawStraightRgba`, what FFmpeg's `rgba` means).
  final bool premultiplied;

  /// A frame.
  const CapturedFrame(this.width, this.height, this.rgba, this.premultiplied);

  /// The pixel at ([x], [y]) as R, G, B, A.
  (int, int, int, int) pixel(int x, int y) {
    final i = (y * width + x) * 4;
    return (rgba[i], rgba[i + 1], rgba[i + 2], rgba[i + 3]);
  }
}

/// [frames] (the same size, all premultiplied or all not) averaged: the
/// drawings of one frame across an open shutter, each counted by its
/// [weights] (the time it stands for; even when left out). Colour not
/// multiplied by alpha is weighted by it, so a see-through edge does not
/// darken.
CapturedFrame averageFrames(
  List<CapturedFrame> frames, [
  List<double>? weights,
]) {
  final first = frames.first;
  if (frames.length == 1) return first;
  // Whole-number weights summing to about 4096, so the sums stay exact in
  // 32 bits and even weights give exactly the plain mean.
  final total = weights?.fold(0.0, (a, b) => a + b) ?? frames.length.toDouble();
  final w = [
    for (var k = 0; k < frames.length; k++)
      weights == null
          ? 1
          : (weights[k] / total * 4096).round().clamp(1, 1 << 20),
  ];
  final n = w.fold(0, (a, b) => a + b);
  final length = first.rgba.length;
  final out = Uint8List(length);
  if (first.premultiplied) {
    final sum = Uint32List(length);
    for (var k = 0; k < frames.length; k++) {
      final p = frames[k].rgba, wk = w[k];
      for (var i = 0; i < length; i++) {
        sum[i] += p[i] * wk;
      }
    }
    for (var i = 0; i < length; i++) {
      out[i] = (sum[i] + n ~/ 2) ~/ n;
    }
  } else {
    final sum = Uint32List(length);
    for (var k = 0; k < frames.length; k++) {
      final p = frames[k].rgba, wk = w[k];
      for (var i = 0; i < length; i += 4) {
        final a = p[i + 3] * wk;
        sum[i] += p[i] * a;
        sum[i + 1] += p[i + 1] * a;
        sum[i + 2] += p[i + 2] * a;
        sum[i + 3] += a;
      }
    }
    for (var i = 0; i < length; i += 4) {
      final a = sum[i + 3];
      if (a == 0) continue;
      out[i] = (sum[i] + a ~/ 2) ~/ a;
      out[i + 1] = (sum[i + 1] + a ~/ 2) ~/ a;
      out[i + 2] = (sum[i + 2] + a ~/ 2) ~/ a;
      out[i + 3] = (a + n ~/ 2) ~/ n;
    }
  }
  return CapturedFrame(first.width, first.height, out, first.premultiplied);
}

/// The boundary [key] is on, as drawn by the last frame.
RenderRepaintBoundary boundaryOf(GlobalKey key) {
  final r = key.currentContext?.findRenderObject();
  if (r is! RenderRepaintBoundary) {
    throw StateError('$key is not on a RepaintBoundary that has been laid out');
  }
  return r;
}

/// Rasterizes the [RepaintBoundary] under [key] at [pixelRatio] (pixels per
/// logical pixel of the boundary itself, whatever transforms are above it)
/// and reads the pixels back. [straight] reads colour not multiplied by
/// alpha: what a see-through video needs.
Future<CapturedFrame> captureFrame(
  GlobalKey key, {
  double pixelRatio = 1,
  bool straight = false,
}) async {
  final boundary = boundaryOf(key);
  final image = await boundary.toImage(pixelRatio: pixelRatio);
  try {
    final bytes = await image.toByteData(
      format: straight
          ? ui.ImageByteFormat.rawStraightRgba
          : ui.ImageByteFormat.rawRgba,
    );
    return CapturedFrame(
      image.width,
      image.height,
      Uint8List.sublistView(bytes!),
      !straight,
    );
  } finally {
    image.dispose();
  }
}
