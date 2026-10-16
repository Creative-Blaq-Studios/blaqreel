/// What a narrated reel hands over besides the video: captions as `.srt` and
/// `.vtt`, the voice script with its timings for a person or a voice model,
/// and the text to paste into a voice tool. Pure Dart.
library;

import 'model.dart';

String _clock(Duration d, String sep) {
  final ms = d.inMilliseconds;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(ms ~/ 3600000)}:${two(ms ~/ 60000 % 60)}:${two(ms ~/ 1000 % 60)}'
      '$sep${(ms % 1000).toString().padLeft(3, '0')}';
}

/// [cues] as SubRip (`.srt`).
String captionsSrt(List<CaptionCue> cues) => [
  for (final (i, c) in cues.indexed)
    '${i + 1}\n${_clock(c.start, ',')} --> ${_clock(c.end, ',')}\n${c.text}\n',
].join('\n');

/// [cues] as WebVTT (`.vtt`).
String captionsVtt(List<CaptionCue> cues) => [
  'WEBVTT\n',
  for (final c in cues)
    '${_clock(c.start, '.')} --> ${_clock(c.end, '.')}\n${c.text}\n',
].join('\n');

/// The voice script for a person in a booth or any voice model: each line
/// with its target window from [target] (an estimate at the pace asked for),
/// the screen it plays on, the words actions land on in capitals, and the
/// pauses. The core workstream fills this in.
String voiceScript(
  NarrationScript script,
  Timing target, {
  String title = '',
}) =>
    throw UnimplementedError('voiceScript: the core workstream fills this in');

/// The script as one block for a voice tool: [provider] `elevenlabs` gets
/// `<break time="0.3s" />` for each hold (v2 models) or `[short pause]`
/// (v3 and later, [tags] true); others get plain lines. The core workstream
/// fills this in.
String ttsText(
  NarrationScript script, {
  String provider = 'elevenlabs',
  bool tags = false,
}) => throw UnimplementedError('ttsText: the core workstream fills this in');
