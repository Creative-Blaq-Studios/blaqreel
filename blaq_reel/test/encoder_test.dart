import 'package:blaq_reel/src/encoder.dart';
import 'package:flutter_test/flutter_test.dart';

/// The head of `ffmpeg -hide_banner -encoders` on a Mac with the hardware
/// encoder.
const _mac = '''
Encoders:
 V..... = Video
 ------
 V....D libx264              libx264 H.264 / AVC / MPEG-4 AVC / MPEG-4 part 10 (codec h264)
 V....D h264_videotoolbox    VideoToolbox H.264 Encoder (codec h264)
 V....D hevc_videotoolbox    VideoToolbox H.265 Encoder (codec hevc)
 A....D aac                  AAC (Advanced Audio Coding)
''';

const _linux = '''
Encoders:
 V..... = Video
 ------
 V....D libx264              libx264 H.264 / AVC / MPEG-4 AVC / MPEG-4 part 10 (codec h264)
 V....D h264_nvenc           NVIDIA NVENC H.264 encoder (codec h264)
 A....D aac                  AAC (Advanced Audio Coding)
''';

void main() {
  VideoEncoder pick(String list, {bool works = true}) => draftEncoder(
    list,
    width: 960,
    height: 540,
    fps: 15,
    hardwareWorks: works,
  );

  test('Given ffmpeg lists the Mac encoder and it runs, when a draft picks '
      'one, then it is the hardware one with a bitrate', () {
    final e = pick(_mac);
    expect(e.codec, 'h264_videotoolbox');
    expect(e.hardware, isTrue);
    expect(e.args, containsAllInOrder(['-c:v', 'h264_videotoolbox', '-b:v']));
    // 960×540 at 15 fps: about a megabit and a bit
    final rate = e.args[e.args.indexOf('-b:v') + 1];
    expect(int.parse(rate.replaceAll('k', '')), inInclusiveRange(800, 2000));
  });

  test('Given ffmpeg has no hardware encoder, then a draft is libx264 '
      'ultrafast', () {
    final e = pick(_linux);
    expect(e.codec, 'libx264');
    expect(e.hardware, isFalse);
    expect(
      e.args,
      containsAllInOrder(['-c:v', 'libx264', '-preset', 'ultrafast']),
    );
  });

  test('Given the encoder is listed but a trial run failed, then a draft '
      'falls back to libx264', () {
    expect(pick(_mac, works: false).codec, 'libx264');
  });

  test('Given an encoder list, then only whole video encoder names match', () {
    expect(hasVideoEncoder(_mac, 'h264_videotoolbox'), isTrue);
    expect(hasVideoEncoder(_mac, 'libx264'), isTrue);
    // An audio encoder is not a video one, and a prefix is not a name
    expect(hasVideoEncoder(_mac, 'aac'), isFalse);
    expect(hasVideoEncoder(_mac, 'h264_video'), isFalse);
    expect(hasVideoEncoder('', 'libx264'), isFalse);
  });
}
