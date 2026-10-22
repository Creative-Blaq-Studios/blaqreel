// Composites four straight-alpha RGBA frames (ground, phone, app, text),
// back to front, and compares the result with the normal frame.
// Usage: dart composite.dart <w> <h> <normal.rgba> <ground> <phone> <app> <text> [out.rgba]
import 'dart:io';
import 'dart:typed_data';

void main(List<String> a) {
  final w = int.parse(a[0]), h = int.parse(a[1]);
  final normal = File(a[2]).readAsBytesSync();
  final layers = [for (final p in a.sublist(3, 7)) File(p).readAsBytesSync()];
  final n = w * h;
  final out = Float64List(n * 4);
  for (final l in layers) {
    for (var i = 0; i < n; i++) {
      final al = l[i * 4 + 3] / 255.0;
      for (var c = 0; c < 3; c++) {
        out[i * 4 + c] = l[i * 4 + c] * al + out[i * 4 + c] * (1 - al);
      }
      out[i * 4 + 3] = al + out[i * 4 + 3] * (1 - al);
    }
  }
  var maxD = 0, sum = 0, over1 = 0, over2 = 0, over4 = 0;
  final img = Uint8List(n * 4);
  for (var i = 0; i < n; i++) {
    var pd = 0;
    for (var c = 0; c < 3; c++) {
      final v = out[i * 4 + c].round().clamp(0, 255);
      img[i * 4 + c] = v;
      final d = (v - normal[i * 4 + c]).abs();
      sum += d;
      if (d > pd) pd = d;
    }
    img[i * 4 + 3] = 255;
    if (pd > maxD) maxD = pd;
    if (pd > 1) over1++;
    if (pd > 2) over2++;
    if (pd > 4) over4++;
  }
  if (a.length > 7) File(a[7]).writeAsBytesSync(img);
  final pct = (int k) => (100 * k / n).toStringAsFixed(3);
  print('max $maxD, mean ${(sum / (n * 3)).toStringAsFixed(4)}, '
      '>1: ${pct(over1)}%, >2: ${pct(over2)}%, >4: ${pct(over4)}% of pixels');
}
