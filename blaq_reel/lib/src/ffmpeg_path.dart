// Which FFmpeg the Mac app uses (a render, the editor's sound, an export's
// probe): the one the environment names, else reel.yaml's `ffmpeg`, else
// Homebrew's, else the one on the PATH. A Mac app opened from the Finder
// has no shell PATH, so the path reel.yaml keeps is what finds it there.
import 'dart:io';

import 'package:yaml/yaml.dart';

/// The FFmpeg to run for the app in [root] (the current folder when null):
/// `BLAQ_REEL_FFMPEG` from [environment], else `ffmpeg` in
/// `app_reels/reel.yaml` when that is a file there (or a bare name), else
/// `/opt/homebrew/bin/ffmpeg` when it is there, else `ffmpeg`.
String reelFfmpeg({String? root, Map<String, String>? environment}) {
  final env = environment ?? Platform.environment;
  final set = env['BLAQ_REEL_FFMPEG'];
  if (set != null && set.trim().isNotEmpty) return set.trim();
  final yaml = File('${root ?? Directory.current.path}/app_reels/reel.yaml');
  if (yaml.existsSync()) {
    try {
      final doc = loadYaml(yaml.readAsStringSync());
      final named = doc is YamlMap ? doc['ffmpeg'] : null;
      if (named is String && named.trim().isNotEmpty) {
        final f = named.trim();
        if (!f.contains('/') || File(f).existsSync()) return f;
      }
    } on YamlException {
      // A reel.yaml that does not read says nothing about FFmpeg.
    }
  }
  const brew = '/opt/homebrew/bin/ffmpeg';
  return File(brew).existsSync() ? brew : 'ffmpeg';
}
