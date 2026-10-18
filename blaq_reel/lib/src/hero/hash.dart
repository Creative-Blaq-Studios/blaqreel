/// A small, stable hash for telling whether a hero clip's inputs changed:
/// 64-bit FNV-1a, written as 16 hex digits. Not for security; only for
/// noticing change, the same on every machine and every run.
library;

import 'dart:convert';
import 'dart:io';

import '../fnv.dart';

final _offset = fnvOffset;
const _prime = fnvPrime;

/// A running hash: add bytes, strings or files, then read [hex].
class HeroHash {
  var _h = _offset;

  /// Adds [bytes].
  void bytes(List<int> bytes) {
    var h = _h;
    for (final b in bytes) {
      h ^= b & 0xff;
      h *= _prime;
    }
    _h = h;
  }

  /// Adds [s] as UTF-8, then a separator, so `"ab" + "c"` and `"a" + "bc"`
  /// differ.
  void string(String s) {
    bytes(utf8.encode(s));
    bytes(const [0]);
  }

  /// Adds the contents of [file], or a marker when it is missing.
  void file(File file) {
    if (file.existsSync()) {
      bytes(file.readAsBytesSync());
    } else {
      string('<missing ${file.path}>');
    }
    bytes(const [0]);
  }

  /// The hash so far, as 16 hex digits.
  String get hex =>
      ((_h >> 32) & 0xffffffff).toRadixString(16).padLeft(8, '0') +
      (_h & 0xffffffff).toRadixString(16).padLeft(8, '0');
}

/// The hash of [s].
String hashString(String s) => (HeroHash()..string(s)).hex;

/// The hash of [file]'s contents.
String hashFile(File file) => (HeroHash()..file(file)).hex;
