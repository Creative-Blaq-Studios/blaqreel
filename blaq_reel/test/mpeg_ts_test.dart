import 'dart:io';
import 'dart:typed_data';

import 'package:blaq_reel/src/clock/mpeg_ts.dart';
import 'package:flutter_test/flutter_test.dart';

final _ffmpeg = () {
  try {
    return Process.runSync('ffmpeg', ['-version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}();

void main() {
  test('Given the bytes 1 to 9, when checked, then the MPEG-2 CRC-32 is '
      'the standard check value', () {
    expect(MpegTsWriter.crc32Mpeg('123456789'.codeUnits), 0x0376e6e7);
  });

  test('Given frames at 30 a second, when timed, then each is 3000 ticks '
      'of the 90 kHz clock after the last', () {
    final w = MpegTsWriter(30);
    expect(w.ptsOf(1) - w.ptsOf(0), 3000);
    expect(w.ptsOf(900) - w.ptsOf(0), 2700000);
  });

  test('Given an H.264 clip cut into frames, when written as a transport '
      'stream, then FFmpeg reads every frame back at its time', () async {
    final dir = Directory.systemTemp.createTempSync('blaq_reel_ts');
    addTearDown(() => dir.deleteSync(recursive: true));
    final raw = '${dir.path}/clip.h264';
    final made = await Process.run('ffmpeg', [
      '-y', '-loglevel', 'error', //
      '-f', 'lavfi', '-i', 'testsrc2=size=96x64:rate=30:duration=2',
      '-c:v', 'libx264', '-bf', '0', '-g', '30', '-pix_fmt', 'yuv420p',
      '-f', 'h264', raw,
    ]);
    expect(made.exitCode, 0, reason: '${made.stderr}');
    final frames = annexBFrames(File(raw).readAsBytesSync());
    expect(frames, hasLength(60));
    expect(
      frames.where(MpegTsWriter.isKeyFrame),
      hasLength(2),
      reason: 'a key frame every 30',
    );

    final w = MpegTsWriter(30);
    final ts = BytesBuilder(copy: false);
    for (final f in frames) {
      ts.add(w.frame(f));
    }
    final bytes = ts.takeBytes();
    expect(bytes.length % 188, 0);
    final file = '${dir.path}/clip.ts';
    File(file).writeAsBytesSync(bytes);

    final probe = await Process.run('ffprobe', [
      '-v', 'error', '-select_streams', 'v', //
      '-show_entries', 'packet=pts_time,flags', '-of', 'csv=p=0', file,
    ]);
    expect(probe.exitCode, 0, reason: '${probe.stderr}');
    final rows = '${probe.stdout}'.trim().split('\n');
    expect(rows, hasLength(60));
    final times = [for (final r in rows) double.parse(r.split(',')[0])];
    for (var n = 1; n < times.length; n++) {
      expect(times[n] - times[n - 1], closeTo(1 / 30, 1e-6));
    }
    expect(rows.first.split(',')[1], startsWith('K'));

    // Copied into an MP4, the frames are the same as the clip's own.
    final mp4 = '${dir.path}/clip.mp4';
    final copied = await Process.run('ffmpeg', [
      '-y', '-loglevel', 'error', //
      '-f', 'mpegts', '-i', file, '-c', 'copy', mp4,
    ]);
    expect(copied.exitCode, 0, reason: '${copied.stderr}');
    Future<String> hash(String f, List<String> input) async =>
        '${(await Process.run('ffmpeg', [
              '-loglevel', 'error', ...input, '-i', f, //
              '-f', 'framemd5', '-',
            ])).stdout}'
            .split('\n')
            .where((l) => !l.startsWith('#'))
            .map((l) => l.split(',').last)
            .join();
    expect(await hash(mp4, []), await hash(raw, ['-r', '30', '-f', 'h264']));
  }, skip: _ffmpeg ? null : 'ffmpeg is not installed');
}
