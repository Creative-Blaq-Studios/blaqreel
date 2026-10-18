/// How a video is encoded: the codec FFmpeg is asked for and its settings.
class VideoEncoder {
  /// FFmpeg's name for the encoder.
  final String codec;

  /// The arguments that select it and set its quality, `-c:v` included.
  final List<String> args;

  /// An encoder.
  const VideoEncoder(this.codec, this.args);

  /// Whether the encoder runs on the machine's video hardware.
  bool get hardware => codec != 'libx264';
}

/// Whether the output of `ffmpeg -hide_banner -encoders` lists [codec] as a
/// video encoder.
bool hasVideoEncoder(String encoders, String codec) => RegExp(
  '^\\s*V\\S*\\s+${RegExp.escape(codec)}\\b',
  multiLine: true,
).hasMatch(encoders);

/// The encoder for a draft of [width]×[height] at [fps]: the Mac's hardware
/// H.264 encoder (`h264_videotoolbox`) when [encoders] (FFmpeg's list) has
/// it and [hardwareWorks] says it ran, else libx264 at `ultrafast`. Either
/// is much faster than a final's `slow` and a look that is only for finding
/// faults; finals never use this.
VideoEncoder draftEncoder(
  String encoders, {
  required int width,
  required int height,
  required int fps,
  bool hardwareWorks = true,
}) {
  if (hardwareWorks && hasVideoEncoder(encoders, 'h264_videotoolbox')) {
    // The hardware encoder takes a bitrate, not a quality: enough for a
    // clean look at this size.
    final kbps = (width * height * fps * 0.15 / 1000).round();
    return VideoEncoder('h264_videotoolbox', [
      '-c:v',
      'h264_videotoolbox',
      '-b:v',
      '${kbps < 800 ? 800 : kbps}k',
      '-profile:v',
      'high',
    ]);
  }
  return const VideoEncoder('libx264', [
    '-c:v',
    'libx264',
    '-preset',
    'ultrafast',
    '-crf',
    '28',
    '-profile:v',
    'high',
  ]);
}
