// A frame's SHA-256, the way a render's report and `stills.json` record
// it, fast: through macOS's CommonCrypto (`CC_SHA256`, which uses the
// chip's SHA instructions) where it is there, else package:crypto. Both
// give the same digest; the native one takes a few milliseconds for a
// 1080×1920 frame where the Dart one took about 145 (a render spent more
// time hashing its frames than drawing them).
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

@Native<Pointer<Uint8> Function(Pointer<Uint8>, Uint32, Pointer<Uint8>)>(
  symbol: 'CC_SHA256',
  isLeaf: true,
)
external Pointer<Uint8> _ccSha256(
  Pointer<Uint8> data,
  int len,
  Pointer<Uint8> md,
);

bool? _nativeWorks;

/// Whether frames are hashed natively here (CommonCrypto), not in Dart.
bool get nativeFrameHash => _nativeWorks ??= _tryNative();

bool _tryNative() {
  if (!Platform.isMacOS && !Platform.isIOS) return false;
  try {
    final probe = Uint8List.fromList('abc'.codeUnits);
    return _native(probe) == crypto.sha256.convert(probe).toString();
  } on Object {
    return false;
  }
}

String _native(Uint8List bytes) {
  final digest = Uint8List(32);
  _ccSha256(bytes.address, bytes.length, digest.address);
  final b = StringBuffer();
  for (final v in digest) {
    b.write(v.toRadixString(16).padLeft(2, '0'));
  }
  return '$b';
}

/// [bytes]' SHA-256 as lowercase hex: the same as
/// `sha256.convert(bytes).toString()` from package:crypto.
String frameSha256(Uint8List bytes) =>
    // CC_SHA256 takes a 32-bit length.
    nativeFrameHash && bytes.length < 0xFFFFFFFF
    ? _native(bytes)
    : crypto.sha256.convert(bytes).toString();
