import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:blaq_reel/src/clock/frame_capture.dart';
import 'package:blaq_reel/src/clock/gpu_blend.dart';
import 'package:flutter_test/flutter_test.dart';

/// A frame of seeded noise, opaque or see-through, premultiplied.
CapturedFrame _noise(int seed, int w, int h, {bool opaque = true}) {
  final r = math.Random(seed);
  final p = Uint8List(w * h * 4);
  for (var i = 0; i < p.length; i += 4) {
    final a = opaque ? 255 : r.nextInt(256);
    for (var c = 0; c < 3; c++) {
      p[i + c] = (r.nextInt(256) * a / 255).round();
    }
    p[i + 3] = a;
  }
  return CapturedFrame(w, h, p, true);
}

Future<ui.Image> _image(CapturedFrame f) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(f.rgba);
  final descriptor = ui.ImageDescriptor.raw(
    buffer,
    width: f.width,
    height: f.height,
    pixelFormat: ui.PixelFormat.rgba8888,
  );
  final codec = await descriptor.instantiateCodec();
  final image = (await codec.getNextFrame()).image;
  codec.dispose();
  descriptor.dispose();
  buffer.dispose();
  return image;
}

void main() {
  group('BlurBlend.parse', () {
    test('given gpu or cpu, then that blend; given anything else, null', () {
      expect(BlurBlend.parse('gpu'), BlurBlend.gpu);
      expect(BlurBlend.parse(' cpu '), BlurBlend.cpu);
      expect(BlurBlend.parse('fast'), isNull);
      expect(BlurBlend.parse(null), isNull);
    });
  });

  group('frameDifference', () {
    test('given two frames one channel apart in two pixels, then 1 and 2', () {
      final a = _noise(1, 4, 4);
      final b = CapturedFrame(4, 4, Uint8List.fromList(a.rgba), true);
      b.rgba[0] = (b.rgba[0] + 1) % 256;
      b.rgba[9] = (b.rgba[9] + 1) % 256;
      final d = frameDifference(a, b);
      expect(d.pixels, 2);
      expect(d.most, anyOf(1, 255));
    });
  });

  group('GpuShutter', () {
    for (final (count, opaque) in [
      (8, true),
      (3, true),
      (20, true),
      (8, false),
    ]) {
      testWidgets('given $count ${opaque ? 'opaque' : 'see-through'} '
          'drawings with uneven weights, when blended on the GPU, then each '
          'channel is within 1 of the CPU average '
          '(2 when they are blended in two rounds)', (tester) async {
        await tester.runAsync(() async {
          final shutter = await GpuShutter.load();
          if (shutter == null) {
            markTestSkipped('no shader runtime here');
            return;
          }
          const w = 64, h = 48;
          final frames = [
            for (var k = 0; k < count; k++) _noise(k + 7, w, h, opaque: opaque),
          ];
          final weights = [
            for (var k = 0; k < count; k++) 0.5 + (k % 3) * 0.75,
          ];
          final images = [for (final f in frames) await _image(f)];
          final mean = await shutter.blend(images, weights);
          final gpu = await readImage(mean);
          mean.dispose();
          for (final i in images) {
            i.dispose();
          }
          final cpu = averageFrames(frames, weights);
          final d = frameDifference(gpu, cpu);
          expect(d.most, lessThanOrEqualTo(count > GpuShutter.slots ? 2 : 1));
        });
      });
    }
  });
}
