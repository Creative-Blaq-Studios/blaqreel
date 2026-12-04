import 'dart:typed_data';

import 'package:blaq_reel/src/clock/frame_diff.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Given two pictures of one frame, then only values apart by more '
      'than the margin count', () {
    // Given two 4-pixel pictures: one value 1 apart, one 40 apart
    final a = Uint8List.fromList(List.filled(16, 100));
    final b = Uint8List.fromList(a)
      ..[3] = 101
      ..[9] = 60;

    // Then
    expect(valuesApart(a, a), 0);
    expect(valuesApart(a, b), 1);
    expect(valuesApart(a, b, by: 0), 2);
  });

  test('Given pictures not on a 4-byte boundary, or of different lengths, '
      'then they are compared value by value, or wholly apart', () {
    // Given a view one byte into its buffer (no four-at-a-time reading)
    final whole = Uint8List(21);
    final a = Uint8List.view(whole.buffer, 1, 20);
    final b = Uint8List(20)..[19] = 200;

    // Then
    expect(valuesApart(a, b), 1);
    expect(valuesApart(Uint8List(8), Uint8List(12)), 12);
  });
}
