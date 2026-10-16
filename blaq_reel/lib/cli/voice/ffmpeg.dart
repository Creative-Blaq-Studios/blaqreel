/// The audio conversions voicing needs, done by the project's FFmpeg.
library;

import 'dart:io';

import '../project.dart';

/// Converts any sound FFmpeg reads to a mono 16-bit `.wav` at [rate].
Future<void> convertToWav(
  String ffmpeg,
  String input,
  String output, {
  required int rate,
}) async {
  final ProcessResult r;
  try {
    r = await Process.run(ffmpeg, [
      '-y',
      '-loglevel',
      'error',
      '-i',
      input,
      '-vn',
      '-ac',
      '1',
      '-ar',
      '$rate',
      '-c:a',
      'pcm_s16le',
      output,
    ]);
  } on ProcessException {
    throw CliError(
      'FFmpeg not found at "$ffmpeg". `dart run blaq_reel doctor` checks it.',
    );
  }
  if (r.exitCode != 0) {
    throw CliError('FFmpeg could not convert $input: ${'${r.stderr}'.trim()}');
  }
}
