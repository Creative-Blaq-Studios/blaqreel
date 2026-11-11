// A film's frames written in segments, each kept under the key of what
// draws it, so the next render of the same film draws only the segments
// that changed and joins the rest unchanged. A fix to one scene after the
// first sheet redrew the whole film (60 to 85 s with motion blur); now it
// redraws that scene. Pure Dart (dart:io).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'native_encoder.dart' show ClipWriter;

/// A SHA-256 of [text], in hex: a segment's key.
String sha256Of(String text) => sha256.convert(utf8.encode(text)).toString();

/// A stretch of film frames, from [from] up to (not including) [to], with
/// the same scenes showing throughout: a segment of the render.
typedef FrameRange = ({int from, int to});

/// The frames [from] to [to] cut where a scene starts or ends ([starts]
/// and [ends], film frames): within each piece the same scenes show, so
/// one key covers it.
List<FrameRange> segmentRanges(
  List<int> starts,
  List<int> ends,
  int from,
  int to,
) {
  final cuts = <int>{
    from,
    to,
    for (final s in starts)
      if (s > from && s < to) s,
    for (final e in ends)
      if (e > from && e < to) e,
  }.toList()..sort();
  return [
    for (var i = 0; i + 1 < cuts.length; i++) (from: cuts[i], to: cuts[i + 1]),
  ];
}

/// Writes a film as segments in [dir], each an H.264 file named by its key
/// with a `<key>.json` beside it (the frames' hashes and checks), then joins
/// them into [path] without encoding again. A segment already there under
/// its key is used as it is.
class SegmentedClipWriter implements ClipWriter {
  /// Segments in [dir], joined into [path] by [ffmpeg]; [open] starts a
  /// writer for one segment's file.
  SegmentedClipWriter(
    this.path, {
    required this.dir,
    required this.open,
    required this.ffmpeg,
  }) {
    Directory(dir).createSync(recursive: true);
  }

  @override
  final String path;

  /// Where the segments are kept.
  final String dir;

  /// Starts a writer for one segment's file.
  final Future<ClipWriter> Function(String file) open;

  /// FFmpeg, to join the segments.
  final String ffmpeg;

  final _files = <String>[];
  ClipWriter? _current;
  String? _currentKey;
  int _drawn = 0, _kept = 0;

  String _video(String key) => '$dir/$key.mp4';
  String _meta(String key) => '$dir/$key.json';

  /// The hashes and checks kept for the segment [key], or null when it is
  /// not there whole (its video and its notes both).
  Map<String, Object?>? kept(String key) {
    final v = File(_video(key)), m = File(_meta(key));
    if (!v.existsSync() || !m.existsSync() || v.lengthSync() == 0) return null;
    try {
      final j = jsonDecode(m.readAsStringSync());
      return j is Map<String, Object?> ? j : null;
    } on FormatException {
      return null;
    }
  }

  /// Uses the segment [key] as it was kept.
  Future<void> reuse(String key) async {
    await _end();
    _files.add(_video(key));
    _kept++;
  }

  /// Starts drawing the segment [key]: the frames added from now go to it.
  Future<void> begin(String key) async {
    await _end();
    _current = await open('$dir/$key.part.mp4');
    _currentKey = key;
    _drawn++;
  }

  /// Notes the segment being drawn with its frames' [hashes] and [checks]:
  /// written beside it, it is kept only once its video is whole.
  void note(List<String> hashes, List<Map<String, Object?>> checks) {
    final key = _currentKey;
    if (key == null) return;
    File(
      '$dir/$key.json.part',
    ).writeAsStringSync(jsonEncode({'hashes': hashes, 'checks': checks}));
  }

  Future<void> _end() async {
    final c = _current, key = _currentKey;
    if (c == null || key == null) return;
    await c.close();
    File('$dir/$key.part.mp4').renameSync(_video(key));
    final meta = File('$dir/$key.json.part');
    if (meta.existsSync()) meta.renameSync(_meta(key));
    _files.add(_video(key));
    _current = null;
    _currentKey = null;
  }

  @override
  String get kind => 'ffmpeg, in segments';

  @override
  Future<void> add(Uint8List rgba) {
    final c = _current;
    if (c == null) throw StateError('no segment begun');
    return c.add(rgba);
  }

  @override
  Future<void> close() async {
    await _end();
    if (_files.length == 1) {
      File(_files.single).copySync(path);
    } else {
      final list = File('$dir/join.txt')
        ..writeAsStringSync(
          _files.map((f) => "file '${f.replaceAll("'", r"'\''")}'").join('\n'),
        );
      final r = await Process.run(ffmpeg, [
        '-y', '-loglevel', 'error', //
        '-f', 'concat', '-safe', '0',
        '-i', list.path,
        '-c', 'copy',
        '-movflags', '+faststart',
        path,
      ]);
      if (r.exitCode != 0) {
        throw StateError('joining the segments failed: ${r.stderr}');
      }
    }
    // What this film no longer uses goes.
    final used = {
      for (final f in _files) ...[
        f,
        f.replaceFirst(RegExp(r'\.mp4$'), '.json'),
      ],
    };
    for (final f in Directory(dir).listSync().whereType<File>()) {
      if (!used.contains(f.path)) f.deleteSync();
    }
  }

  @override
  Map<String, Object?> get stats => {
    'segmentsDrawn': _drawn,
    'segmentsKept': _kept,
  };
}
