/// SHA-1, to check a downloaded model against the checksum its publisher
/// lists. Not for secrets: only to know a file arrived whole.
library;

import 'dart:io';
import 'dart:typed_data';

/// The SHA-1 of [bytes], as 40 hex digits.
String sha1Hex(List<int> bytes) => (_Sha1()..add(bytes)).close();

/// The SHA-1 of the file at [path], read a megabyte at a time.
Future<String> sha1OfFile(String path) async {
  final h = _Sha1();
  await for (final chunk in File(path).openRead()) {
    h.add(chunk);
  }
  return h.close();
}

class _Sha1 {
  final _h = Uint32List.fromList([
    0x67452301,
    0xEFCDAB89,
    0x98BADCFE,
    0x10325476,
    0xC3D2E1F0,
  ]);
  final _block = Uint8List(64);
  final _w = Uint32List(80);
  var _fill = 0;
  var _length = 0;

  void add(List<int> data) {
    _length += data.length;
    var i = 0;
    while (i < data.length) {
      final n = (64 - _fill) < (data.length - i) ? 64 - _fill : data.length - i;
      _block.setRange(_fill, _fill + n, data, i);
      _fill += n;
      i += n;
      if (_fill == 64) {
        _compress();
        _fill = 0;
      }
    }
  }

  String close() {
    final bits = _length * 8;
    final pad = <int>[0x80];
    final rem = (_length + 1) % 64;
    pad.addAll(List.filled(rem <= 56 ? 56 - rem : 120 - rem, 0));
    for (var s = 56; s >= 0; s -= 8) {
      pad.add((bits >> s) & 0xFF);
    }
    final length = _length;
    add(pad);
    _length = length;
    return [for (final v in _h) v.toRadixString(16).padLeft(8, '0')].join();
  }

  static int _rotl(int x, int n) => ((x << n) | (x >> (32 - n))) & 0xFFFFFFFF;

  void _compress() {
    final w = _w;
    for (var t = 0; t < 16; t++) {
      w[t] =
          (_block[t * 4] << 24) |
          (_block[t * 4 + 1] << 16) |
          (_block[t * 4 + 2] << 8) |
          _block[t * 4 + 3];
    }
    for (var t = 16; t < 80; t++) {
      w[t] = _rotl(w[t - 3] ^ w[t - 8] ^ w[t - 14] ^ w[t - 16], 1);
    }
    var a = _h[0], b = _h[1], c = _h[2], d = _h[3], e = _h[4];
    for (var t = 0; t < 80; t++) {
      final int f, k;
      if (t < 20) {
        f = (b & c) | (~b & d);
        k = 0x5A827999;
      } else if (t < 40) {
        f = b ^ c ^ d;
        k = 0x6ED9EBA1;
      } else if (t < 60) {
        f = (b & c) | (b & d) | (c & d);
        k = 0x8F1BBCDC;
      } else {
        f = b ^ c ^ d;
        k = 0xCA62C1D6;
      }
      final temp = (_rotl(a, 5) + (f & 0xFFFFFFFF) + e + k + w[t]) & 0xFFFFFFFF;
      e = d;
      d = c;
      c = _rotl(b, 30);
      b = a;
      a = temp;
    }
    _h[0] = (_h[0] + a) & 0xFFFFFFFF;
    _h[1] = (_h[1] + b) & 0xFFFFFFFF;
    _h[2] = (_h[2] + c) & 0xFFFFFFFF;
    _h[3] = (_h[3] + d) & 0xFFFFFFFF;
    _h[4] = (_h[4] + e) & 0xFFFFFFFF;
  }
}
