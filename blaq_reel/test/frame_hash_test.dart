import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:blaq_reel/src/clock/frame_hash.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a frame hashes the same natively as in Dart', () {
    final random = Random(7);
    for (final n in [0, 1, 63, 64, 65, 1000, 1080 * 1920 * 4]) {
      final bytes = Uint8List(n);
      for (var i = 0; i < n; i += 97) {
        bytes[i] = random.nextInt(256);
      }
      expect(
        frameSha256(bytes),
        sha256.convert(bytes).toString(),
        reason: '$n bytes',
      );
    }
    // A view into a larger buffer hashes its own bytes only.
    final big = Uint8List(100)..fillRange(0, 100, 7);
    final view = Uint8List.sublistView(big, 10, 50);
    expect(frameSha256(view), sha256.convert(view).toString());
  });

  test('on a Mac it is CommonCrypto, and fast', () {
    if (!Platform.isMacOS) return;
    expect(nativeFrameHash, isTrue);
    final frame = Uint8List(1080 * 1920 * 4);
    final w = Stopwatch()..start();
    for (var k = 0; k < 10; k++) {
      frameSha256(frame);
    }
    // About 5 ms a frame; Dart's took about 145.
    expect(w.elapsedMilliseconds / 10, lessThan(60));
  });
}
