/// Listening to a track once and keeping what it heard: the track is decoded
/// by FFmpeg, analysed by [analyzeBeats], and the grid written beside the
/// track or under the app's `out` folder as `<track>.beats.json`, keyed by a
/// hash of the file so a changed track is heard again.
///
/// Pure Dart (it runs FFmpeg and reads files, nothing more), so the command
/// line, the studio and the engine all use it.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'analysis.dart';
import 'grid.dart';
import '../fnv.dart';

/// Why a track's beats could not be read: no such file, no FFmpeg, no sound.
class BeatsException implements Exception {
  /// What went wrong, and what to do.
  final String message;

  /// An exception.
  const BeatsException(this.message);

  @override
  String toString() => message;
}

/// A hash of the bytes of [path] and its length, as 16 hex digits. Not for
/// secrets: it only tells one file from another.
String fileHash(String path) {
  final file = File(path);
  if (!file.existsSync()) throw BeatsException('No track at $path.');
  var h = fnvOffset;
  final f = file.openSync();
  try {
    final size = f.lengthSync();
    final chunk = Uint8List(1 << 16);
    var read = f.readIntoSync(chunk);
    while (read > 0) {
      for (var i = 0; i < read; i++) {
        h ^= chunk[i];
        h *= fnvPrime;
      }
      read = f.readIntoSync(chunk);
    }
    h ^= size;
    h *= fnvPrime;
  } finally {
    f.closeSync();
  }
  String half(int x) => (x & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0');
  return half(h >>> 32) + half(h);
}

/// Where the beats of [track] are kept: beside it, or in [dir] when given.
String beatsCachePath(String track, {String? dir}) {
  final slash = track.lastIndexOf(RegExp(r'[/\\]'));
  final name = slash < 0 ? track : track.substring(slash + 1);
  final folder = dir ?? (slash < 0 ? '.' : track.substring(0, slash));
  return '$folder/$name.beats.json';
}

/// How much of a track is listened to, in seconds: a long recording is
/// not an hour of memory.
const _longest = 900;

/// Decodes [track] to mono samples at [beatSampleRate] with FFmpeg.
Float32List decodeTrack(String track, {String ffmpeg = 'ffmpeg'}) {
  if (!File(track).existsSync()) throw BeatsException('No track at $track.');
  final ProcessResult r;
  try {
    r = Process.runSync(ffmpeg, [
      '-hide_banner',
      '-loglevel',
      'error',
      '-nostdin',
      '-i',
      track,
      '-vn',
      '-ac',
      '1',
      '-ar',
      '$beatSampleRate',
      '-t',
      '$_longest',
      '-f',
      'f32le',
      '-',
    ], stdoutEncoding: null);
  } on ProcessException {
    throw BeatsException(
      'FFmpeg not found at "$ffmpeg". `dart run blaq_reel doctor` checks it.',
    );
  }
  if (r.exitCode != 0) {
    throw BeatsException(
      'FFmpeg could not read $track: ${'${r.stderr}'.trim()}',
    );
  }
  final raw = r.stdout as List<int>;
  final bytes = raw is Uint8List ? raw : Uint8List.fromList(raw);
  final n = bytes.length ~/ 4;
  if (n == 0) throw BeatsException('$track has no sound to listen to.');
  final view = ByteData.sublistView(bytes);
  final out = Float32List(n);
  for (var i = 0; i < n; i++) {
    out[i] = view.getFloat32(i * 4, Endian.little);
  }
  return out;
}

/// The beats of [track], from its cache in [cacheDir] (beside the track when
/// null) while the file is the one that was heard, else listened to now and
/// kept. [force] listens again whatever the cache says.
///
/// [decode] reads the track's samples; the default is [decodeTrack] with
/// [ffmpeg]. Throws a [BeatsException] when the track cannot be read. A
/// cache that cannot be written is not an error: the grid is returned
/// all the same.
BeatGrid loadBeatsSync(
  String track, {
  String ffmpeg = 'ffmpeg',
  String? cacheDir,
  bool force = false,
  Float32List Function(String track)? decode,
  void Function(String message)? log,
}) {
  final hash = fileHash(track);
  final slash = track.lastIndexOf(RegExp(r'[/\\]'));
  final name = slash < 0 ? track : track.substring(slash + 1);
  final cache = File(beatsCachePath(track, dir: cacheDir));
  if (!force && cache.existsSync()) {
    try {
      final grid = BeatGrid.fromJson(
        (jsonDecode(cache.readAsStringSync()) as Map).cast<String, Object?>(),
      );
      if (grid.hash == hash) return grid;
    } on Object {
      // Unreadable, or of another version: listen again.
    }
  }
  log?.call('Listening to $name…');
  final samples = (decode ?? (t) => decodeTrack(t, ffmpeg: ffmpeg))(track);
  // As the cache will give it back, to the millisecond: the first render and
  // the hundredth see the same beats.
  final grid = BeatGrid.fromJson(
    analyzeBeats(samples).forFile(name, hash).toJson(),
  );
  try {
    cache.parent.createSync(recursive: true);
    // Written whole, then put in place: a render and the studio listening to
    // the same track at once never read half a file.
    final part = File(
      '${cache.path}.${DateTime.now().microsecondsSinceEpoch}.part',
    )..writeAsStringSync(_pretty(grid.toJson()));
    part.renameSync(cache.path);
  } on FileSystemException {
    // Nowhere to keep it: it is heard again next time.
  }
  return grid;
}

/// [json] with each key on a line and each list on one.
String _pretty(Map<String, Object?> json) {
  final lines = [
    for (final e in json.entries)
      ' ${jsonEncode(e.key)}: ${jsonEncode(e.value)}',
  ];
  return '{\n${lines.join(',\n')}\n}\n';
}
