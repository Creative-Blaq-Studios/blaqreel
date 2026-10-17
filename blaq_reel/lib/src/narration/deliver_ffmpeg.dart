/// The FFmpeg half of delivering a video: chapters written into the MP4, a
/// poster image made from a still, and a loop's frames turned into an
/// animated WebP, a GIF and a silent MP4. Plain Dart over `dart:io`, so the
/// command line, the studio and the engine can all run it.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'deliver.dart';

/// Runs [exe] with [args] and returns what it wrote to stderr. Throws a
/// [ProcessException] with that text when it fails, or when it has not
/// finished after [timeout].
Future<String> runTool(
  String exe,
  List<String> args, {
  Duration timeout = const Duration(minutes: 5),
}) async {
  final p = await Process.start(exe, args);
  unawaited(p.stdin.close().catchError((Object _) {}));
  unawaited(p.stdout.drain<void>());
  final log = p.stderr.transform(utf8.decoder).join();
  var timedOut = false;
  final code = await p.exitCode.timeout(
    timeout,
    onTimeout: () {
      timedOut = true;
      p.kill(ProcessSignal.sigkill);
      return -1;
    },
  );
  final text = await log;
  if (code != 0) {
    throw ProcessException(
      exe,
      args,
      timedOut ? '$exe did not finish in ${timeout.inSeconds} s\n$text' : text,
      code,
    );
  }
  return text;
}

/// Writes [chapters] into the MP4 at [video] as chapter marks, which
/// players show on their timeline, for a video of [length] seconds. The
/// streams are copied, not encoded again; the file is replaced only once
/// the new one is whole.
Future<void> embedChapters(
  String video,
  List<Chapter> chapters,
  double length, {
  String ffmpeg = 'ffmpeg',
}) async {
  final dir = Directory.systemTemp.createTempSync('blaq_reel_chapters');
  // Beside the video, so the last step is a rename on one disk.
  final out = '$video.chapters.mp4';
  try {
    final meta = File('${dir.path}/chapters.ffmeta')
      ..writeAsStringSync(chaptersFfmetadata(chapters, length));
    await runTool(ffmpeg, [
      '-y',
      '-loglevel', 'error', //
      '-i', video,
      '-i', meta.path,
      '-map', '0',
      '-map_metadata', '0',
      '-map_chapters', '1',
      '-c', 'copy',
      '-movflags', '+faststart',
      out,
    ]);
    File(out).renameSync(video);
  } finally {
    dir.deleteSync(recursive: true);
    final left = File(out);
    if (left.existsSync()) left.deleteSync();
  }
}

/// Makes the JPEG at [jpg] from the PNG at [png], at high quality, scaled to
/// [width] x [height] when they are given.
Future<void> pngToJpeg(
  String png,
  String jpg, {
  int? width,
  int? height,
  String ffmpeg = 'ffmpeg',
}) => runTool(ffmpeg, [
  '-y',
  '-loglevel', 'error', //
  '-i', png,
  if (width != null && height != null) ...[
    '-vf',
    'scale=$width:$height:flags=lanczos',
  ],
  '-q:v', '2',
  '-frames:v', '1',
  '-update', '1',
  jpg,
]);

final _encoders = <String, Future<Set<String>>>{};

/// The encoders [ffmpeg] was built with, asked once.
Future<Set<String>> ffmpegEncoders(String ffmpeg) =>
    _encoders[ffmpeg] ??= () async {
      try {
        final r = await Process.run(ffmpeg, ['-hide_banner', '-encoders']);
        return {
          for (final l in '${r.stdout}'.split('\n'))
            if (RegExp(r'^\s*V\S*\s+(\S+)').firstMatch(l) case final m?) m[1]!,
        };
      } on ProcessException {
        return <String>{};
      }
    }();

final _img2webp = <bool>[];

/// Whether `img2webp` (from libwebp) can be run: the way to an animated
/// WebP when FFmpeg is built without libwebp, as Homebrew's is.
Future<bool> hasImg2webp() async {
  if (_img2webp.isNotEmpty) return _img2webp.first;
  try {
    final r = await Process.run('img2webp', ['-version']);
    _img2webp.add(r.exitCode == 0);
  } on ProcessException {
    _img2webp.add(false);
  }
  return _img2webp.first;
}

/// How an animated WebP can be made on this machine: `libwebp_anim` (FFmpeg
/// built with libwebp), `img2webp` (libwebp's own tool), or null.
Future<String?> webpEncoder(String ffmpeg) async {
  if ((await ffmpegEncoders(ffmpeg)).contains('libwebp_anim')) {
    return 'libwebp_anim';
  }
  return await hasImg2webp() ? 'img2webp' : null;
}

/// The files [encodeLoop] made, and what it could not.
class LoopFiles {
  /// The animated WebP, if it could be made.
  final String? webp;

  /// The GIF.
  final String gif;

  /// The silent MP4.
  final String mp4;

  /// Why something was left out.
  final List<String> notes;

  /// The files of a loop.
  const LoopFiles({
    this.webp,
    required this.gif,
    required this.mp4,
    this.notes = const [],
  });

  /// The files that exist, WebP first.
  List<String> get all => [?webp, gif, mp4];
}

/// Turns the frames `0000.png`, `0001.png`... in [frames] (a loop already
/// blended, in order) into the three loops, at [fps] frames a second: an
/// animated WebP at [webp], a GIF at [gif] (two passes, a palette made
/// from the frames themselves) and a silent MP4 at [mp4].
///
/// WebP comes from FFmpeg's `libwebp_anim` when it has it, else from
/// `img2webp`; with neither it is left out, with a note, and the other two
/// are still made.
Future<LoopFiles> encodeLoop(
  String frames, {
  required int fps,
  required String webp,
  required String gif,
  required String mp4,
  String ffmpeg = 'ffmpeg',
}) async {
  final input = [
    '-framerate', '$fps',
    '-start_number', '0', //
    '-i', '$frames/%04d.png',
  ];
  const quiet = ['-y', '-loglevel', 'error'];
  final notes = <String>[];

  // MP4: the same colour handling as the final, so the three agree.
  await runTool(ffmpeg, [
    ...quiet,
    ...input,
    '-vf',
    'pad=ceil(iw/2)*2:ceil(ih/2)*2,scale=out_color_matrix=bt709:out_range=tv,'
        'format=yuv420p',
    '-c:v',
    'libx264',
    '-preset',
    'slow',
    '-crf',
    '18',
    '-profile:v',
    'high',
    '-colorspace',
    'bt709',
    '-color_primaries',
    'bt709',
    '-color_trc',
    'bt709',
    '-color_range',
    'tv',
    '-movflags',
    '+faststart',
    '-an',
    mp4,
  ]);

  // GIF: a palette from all the frames, then the frames drawn with it. An
  // ordered (bayer) dither: it does not shimmer from frame to frame as an
  // error-spreading one does, and it is a third the size on a soft ground.
  final palette = '$frames/palette.png';
  await runTool(ffmpeg, [
    ...quiet,
    ...input,
    '-vf', 'palettegen=max_colors=256:stats_mode=full', //
    '-frames:v', '1',
    '-update', '1',
    palette,
  ]);
  await runTool(ffmpeg, [
    ...quiet,
    ...input,
    '-i', palette,
    '-lavfi', 'paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle', //
    '-loop', '0',
    gif,
  ]);

  // WebP, lossy: a screen recording is mostly flat colour and type, which
  // compress well even at a quality that keeps type sharp.
  String? madeWebp;
  switch (await webpEncoder(ffmpeg)) {
    case 'libwebp_anim':
      await runTool(ffmpeg, [
        ...quiet,
        ...input,
        '-c:v',
        'libwebp_anim',
        '-lossless',
        '0',
        '-q:v',
        '75',
        '-compression_level',
        '5',
        '-loop',
        '0',
        '-an',
        webp,
      ]);
      madeWebp = webp;
    case 'img2webp':
      final names =
          Directory(frames)
              .listSync()
              .whereType<File>()
              .map((f) => f.path)
              .where((p) => RegExp(r'/\d{4}\.png$').hasMatch(p))
              .toList()
            ..sort();
      await runTool('img2webp', [
        '-loop',
        '0',
        '-lossy',
        '-q',
        '75',
        '-m',
        '5',
        '-d',
        '${(1000 / fps).round()}',
        ...names,
        '-o',
        webp,
      ]);
      madeWebp = webp;
    default:
      notes.add(
        'no animated WebP: FFmpeg here is built without libwebp and '
        'img2webp is not installed (brew install webp)',
      );
  }
  return LoopFiles(webp: madeWebp, gif: gif, mp4: mp4, notes: notes);
}
