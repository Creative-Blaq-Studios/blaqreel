import 'dart:io';
import 'dart:typed_data';

import 'package:blaq_reel/src/clock/native_encoder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ClipEncoder.parse', () {
    test('given native or ffmpeg, then that encoder; else null', () {
      expect(ClipEncoder.parse('native'), ClipEncoder.native);
      expect(ClipEncoder.parse('ffmpeg'), ClipEncoder.ffmpeg);
      expect(ClipEncoder.parse('x264'), isNull);
      expect(ClipEncoder.parse(null), isNull);
    });
  });

  group('NativeClipEncoder', () {
    test('given 30 frames on a Mac, when encoded and closed, then an MP4 '
        'is written', () async {
      if (!Platform.isMacOS) {
        markTestSkipped('the Mac encoder is only on macOS');
        return;
      }
      expect(await loadNativeClip(), isTrue, reason: '$nativeClipProblem');
      final dir = Directory.systemTemp.createTempSync('native_clip');
      addTearDown(() => dir.deleteSync(recursive: true));
      const w = 320, h = 240;
      final clip = NativeClipEncoder.open(
        '${dir.path}/clip.mp4',
        width: w,
        height: h,
        fps: 30,
      );
      final frame = Uint8List(w * h * 4);
      for (var f = 0; f < 30; f++) {
        for (var i = 0; i < frame.length; i += 4) {
          frame[i] = (i ~/ 4 + f * 9) % 256;
          frame[i + 1] = 90;
          frame[i + 2] = 200;
          frame[i + 3] = 255;
        }
        await clip.add(frame);
      }
      await clip.close();
      expect(clip.frames, 30);
      final bytes = File(clip.path).readAsBytesSync();
      // An MP4 opens with its ftyp box.
      expect(String.fromCharCodes(bytes.sublist(4, 8)), 'ftyp');
      expect(bytes.length, greaterThan(1000));
    });

    test(
      'given a frame of the wrong size, when added, then it is refused',
      () async {
        if (!Platform.isMacOS) {
          markTestSkipped('the Mac encoder is only on macOS');
          return;
        }
        expect(await loadNativeClip(), isTrue);
        final dir = Directory.systemTemp.createTempSync('native_clip');
        addTearDown(() => dir.deleteSync(recursive: true));
        final clip = NativeClipEncoder.open(
          '${dir.path}/clip.mp4',
          width: 64,
          height: 64,
          fps: 30,
        );
        expect(() => clip.add(Uint8List(10)), throwsArgumentError);
        await clip.add(Uint8List(64 * 64 * 4));
        await clip.close();
      },
    );
  });
}
