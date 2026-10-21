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
