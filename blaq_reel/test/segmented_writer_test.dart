import 'dart:io';
import 'dart:typed_data';

import 'package:blaq_reel/src/clock/native_encoder.dart' show ClipWriter;
import 'package:blaq_reel/src/clock/segmented_writer.dart';
import 'package:flutter_test/flutter_test.dart';

/// A writer that keeps the bytes it is given in its file.
class _Bytes implements ClipWriter {
  _Bytes(this.path);
  @override
  final String path;
  final _out = BytesBuilder();
  @override
  String get kind => 'bytes';
  @override
  Future<void> add(Uint8List rgba) async => _out.add(rgba);
  @override
  Future<void> close() async => File(path).writeAsBytesSync(_out.takeBytes());
  @override
  Map<String, Object?> get stats => const {};
}

void main() {
  test('given scenes overlapping in a join, then the frames are cut where '
      'each starts and ends, so one set of scenes shows in each piece', () {
    // Scene a on 0-100, scene b on 90-200 (a 10-frame join)
    expect(segmentRanges([0, 90], [100, 200], 0, 200), [
      (from: 0, to: 90),
      (from: 90, to: 100),
      (from: 100, to: 200),
    ]);
    // A render of part of the film is cut within it
    expect(segmentRanges([0, 90], [100, 200], 95, 150), [
      (from: 95, to: 100),
      (from: 100, to: 150),
    ]);
  });

  test('given a segment drawn and noted, then the next writer keeps it, and '
      'what the film no longer uses goes', () async {
    final tmp = Directory.systemTemp.createTempSync('blaq_reel_segments');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final dir = '${tmp.path}/segments';
    File('$dir/old.mp4')
      ..createSync(recursive: true)
      ..writeAsStringSync('stale');

    // Given one segment drawn and noted
    final first = SegmentedClipWriter(
      '${tmp.path}/film.mp4',
      dir: dir,
      open: (f) async => _Bytes(f),
      ffmpeg: 'ffmpeg',
    );
    expect(first.kept('k1'), isNull);
    await first.begin('k1');
    await first.add(Uint8List.fromList([1, 2, 3]));
    first.note(
      ['h1'],
      [
        {'t': 0},
      ],
    );
    await first.close();
    expect(File('${tmp.path}/film.mp4').readAsBytesSync(), [1, 2, 3]);
    expect(first.stats, {'segmentsDrawn': 1, 'segmentsKept': 0});
    expect(File('$dir/old.mp4').existsSync(), isFalse);

    // Then the next render keeps it, with its hashes and checks
    final next = SegmentedClipWriter(
      '${tmp.path}/film2.mp4',
      dir: dir,
      open: (f) async => _Bytes(f),
      ffmpeg: 'ffmpeg',
    );
    expect(next.kept('k1'), {
      'hashes': ['h1'],
      'checks': [
        {'t': 0},
      ],
    });
    await next.reuse('k1');
    await next.close();
    expect(File('${tmp.path}/film2.mp4').readAsBytesSync(), [1, 2, 3]);
    expect(next.stats, {'segmentsDrawn': 0, 'segmentsKept': 1});
  });
}
