// Motion blur's average on the GPU. A blurred frame is drawn eight times or
// more across its open shutter; each drawing used to be read back (8 MB at
// 1080×1920, about 22 ms) and averaged byte by byte in Dart. Here the
// drawings stay GPU images, a shader averages them eight at a time, and the
// frame is read back once.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'frame_capture.dart';

/// How a blurred frame's drawings are averaged.
enum BlurBlend {
  /// On the GPU, read back once ([GpuShutter]). The default.
  gpu,

  /// Each drawing read back and averaged in Dart ([averageFrames]): the
  /// first way, kept to compare against.
  cpu;

  /// The blend `BLAQ_REEL_BLUR_BLEND` names (`gpu`, `cpu`); null when unset
  /// or not a blend.
  static BlurBlend? parse(String? words) => switch (words?.trim()) {
    'gpu' => gpu,
    'cpu' => cpu,
    _ => null,
  };
}

/// The shutter shader (`lib/src/shaders/shutter.frag`): up to [slots]
/// drawings averaged by weight in one pass.
class GpuShutter {
  GpuShutter._(this._program);

  final ui.FragmentProgram _program;

  /// Drawings one pass averages.
  static const slots = 8;

  static GpuShutter? _loaded;
  static bool _tried = false;

  /// The shader, loaded once; null when it cannot be (the CPU average is
  /// then used).
  static Future<GpuShutter?> load() async {
    if (_tried) return _loaded;
    _tried = true;
    for (final key in const [
      'packages/blaq_reel/lib/src/shaders/shutter.frag',
      'lib/src/shaders/shutter.frag',
    ]) {
      try {
        return _loaded = GpuShutter._(await ui.FragmentProgram.fromAsset(key));
      } on Object {
        // The next key.
      }
    }
    return null;
  }

  /// [images] (one frame's drawings, all the same size) averaged by
  /// [weights] (the time each stands for), as a new image; the caller
  /// disposes [images] and the result. Eight are averaged in one pass; more
  /// are averaged eight at a time and the partial means averaged again by
  /// their summed weights, so a pixel is rounded once for up to eight
  /// drawings and twice for up to 64.
  Future<ui.Image> blend(List<ui.Image> images, List<double> weights) async {
    assert(images.isNotEmpty && images.length == weights.length);
    var total = weights.fold(0.0, (a, b) => a + b);
    final w = total > 0
        ? weights
        : List<double>.filled(weights.length, 1, growable: false);
    total = total > 0 ? total : weights.length.toDouble();
    if (images.length <= slots) return _pass(images, w, total);
    final partial = <ui.Image>[];
    final partialWeights = <double>[];
    try {
      for (var at = 0; at < images.length; at += slots) {
        final end = math.min(images.length, at + slots);
        final group = images.sublist(at, end);
        final gw = w.sublist(at, end);
        final sum = gw.fold(0.0, (a, b) => a + b);
        partial.add(await _pass(group, gw, sum > 0 ? sum : gw.length * 1.0));
        partialWeights.add(sum);
      }
      return await blend(partial, partialWeights);
    } finally {
      for (final p in partial) {
        p.dispose();
      }
    }
  }

  Future<ui.Image> _pass(
    List<ui.Image> images,
    List<double> weights,
    double total,
  ) async {
    final width = images.first.width, height = images.first.height;
    final shader = _program.fragmentShader();
    try {
      shader
        ..setFloat(0, width.toDouble())
        ..setFloat(1, height.toDouble());
      for (var k = 0; k < slots; k++) {
        shader.setFloat(2 + k, k < images.length ? weights[k] / total : 0);
        // A slot left empty samples the first drawing at no weight.
        shader.setImageSampler(k, k < images.length ? images[k] : images[0]);
      }
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawRect(
        Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        Paint()
          ..shader = shader
          ..blendMode = BlendMode.src,
      );
      final picture = recorder.endRecording();
      try {
        return await picture.toImage(width, height);
      } finally {
        picture.dispose();
      }
    } finally {
      shader.dispose();
    }
  }
}

/// The [RepaintBoundary] under [key] rasterized at [pixelRatio], kept on the
/// GPU: a drawing for [GpuShutter.blend]. The caller disposes it.
Future<ui.Image> captureImage(GlobalKey key, {double pixelRatio = 1}) =>
    boundaryOf(key).toImage(pixelRatio: pixelRatio);

/// [image]'s pixels read back as a [CapturedFrame] ([straight]: colour not
/// multiplied by alpha). [image] is left for the caller to dispose.
Future<CapturedFrame> readImage(ui.Image image, {bool straight = false}) async {
  final bytes = await image.toByteData(
    format: straight
        ? ui.ImageByteFormat.rawStraightRgba
        : ui.ImageByteFormat.rawRgba,
  );
  return CapturedFrame(
    image.width,
    image.height,
    bytes!.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    !straight,
  );
}

/// How far two frames of the same size are apart: the largest difference
/// in any channel of any pixel, and how many pixels differ at all. For the
/// check of the GPU blend against the CPU one.
({int most, int pixels}) frameDifference(CapturedFrame a, CapturedFrame b) {
  final p = a.rgba, q = b.rgba;
  var most = 0, pixels = 0;
  for (var i = 0; i < p.length; i += 4) {
    var off = false;
    for (var c = 0; c < 4; c++) {
      final d = (p[i + c] - q[i + c]).abs();
      if (d > 0) off = true;
      if (d > most) most = d;
    }
    if (off) pixels++;
  }
  return (most: most, pixels: pixels);
}

/// Whether [a] and [b] (opaque frames of one size) look the same: both
/// drawn at a quarter of their size, averaged, the second as a difference
/// over the first, no channel of any spot differs by more than
/// [tolerance] of 255. A motion blur draws a frame once when nothing on it
/// changed since the frame before: a still frame has nothing to smear,
/// and its seven other drawings were most of a blurred render's time.
/// Movement under a pixel or two is not seen, nor needs a smear.
Future<bool> looksSame(ui.Image a, ui.Image b, {int tolerance = 4}) async {
  if (a.width != b.width || a.height != b.height) return false;
  final w = math.max(1, (a.width / 4).ceil());
  final h = math.max(1, (a.height / 4).ceil());
  final src = Rect.fromLTWH(0, 0, a.width.toDouble(), a.height.toDouble());
  final dst = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder)
    ..drawImageRect(a, src, dst, Paint()..filterQuality = FilterQuality.medium)
    ..drawImageRect(
      b,
      src,
      dst,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..blendMode = BlendMode.difference,
    );
  final picture = recorder.endRecording();
  final small = await picture.toImage(w, h);
  picture.dispose();
  try {
    final bytes = await small.toByteData();
    if (bytes == null) return false;
    final data = bytes.buffer.asUint8List(
      bytes.offsetInBytes,
      bytes.lengthInBytes,
    );
    for (var i = 0; i + 2 < data.length; i += 4) {
      if (data[i] > tolerance ||
          data[i + 1] > tolerance ||
          data[i + 2] > tolerance) {
        return false;
      }
    }
    return true;
  } finally {
    small.dispose();
  }
}
