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

String _at(double t) {
  final x = t < 0 ? 0.0 : t;
  final m = x ~/ 60;
  return '$m:${(x - m * 60).toStringAsFixed(1).padLeft(4, '0')}';
}

String _secs(double s) =>
    s == s.roundToDouble() ? '${s.toStringAsFixed(1)} s' : '$s s';

/// Anchors of up to this many words are written in capitals in the voice
/// script: the words an action lands on. A longer one (a sentence being
/// typed) is left as written.
const capitalWords = 3;

/// The voice script for a person in a booth or any voice model: each line
/// with its target window from [target] (an estimate at the pace asked for),
/// the screen it plays on, the words actions land on in capitals, and the
/// pauses. [title] heads it (`SAY IT · a Khumio walkthrough`).
String voiceScript(NarrationScript script, Timing target, {String title = ''}) {
  final out = <String>[
    title.isEmpty ? 'Voice script' : '$title · voice script',
    'Pace ${script.pace.round()} words a minute · about '
        '${target.length.round()} s · ${script.words.length} words',
    if ('${script.voice['tone'] ?? ''}'.trim().isNotEmpty)
      'Tone: ${'${script.voice['tone']}'.trim()}.',
    '',
  ];
  for (var l = 0; l < script.lines.length; l++) {
    final line = script.lines[l];
    final span = target.lineSpan(l);
    final said = line.say.replaceAllMapped(RegExp(r'\[([^\]]+)\]'), (m) {
      final label = m.group(1)!;
      return label.split(RegExp(r'\s+')).length <= capitalWords
          ? label.toUpperCase()
          : label;
    });
    out.add(
      '${(l + 1).toString().padLeft(2, '0')}  ${_at(span.s)}–${_at(span.e)}  '
      '(${(span.e - span.s).toStringAsFixed(1)} s)  ${line.screen.toUpperCase()}',
    );
    out.addAll([for (final row in _wrap(said, 58)) '    $row']);
    final cues = [
      for (final a in line.anchors)
        if (a.actions.isNotEmpty)
          '“${a.label.length < 24 ? a.label : '${a.label.substring(0, 22)}…'}” '
              '→ ${a.actions.map((x) => x.kind.name).join(', ')}',
    ];
    if (cues.isNotEmpty) out.add('    on ${cues.join(' · ')}');
    if (line.hold > 0) out.add('    pause ${_secs(line.hold)}');
    out.add('');
  }
  out.add(
    "CAPITALS: the word an action lands on. Lean on it a little; don't "
    'rush past it.',
  );
  return '${out.join('\n')}\n';
}

List<String> _wrap(String text, int width) {
  final rows = <String>[];
  var row = '';
  for (final w in text.split(RegExp(r'\s+'))) {
    if (w.isEmpty) continue;
    if (row.isEmpty) {
      row = w;
    } else if (row.length + 1 + w.length <= width) {
      row = '$row $w';
    } else {
      rows.add(row);
      row = w;
    }
  }
  if (row.isNotEmpty) rows.add(row);
  return rows;
}

/// The script as one block for a voice tool, a line to a row: [provider]
/// `elevenlabs` gets `<break time="0.3s" />` for each hold (v2 models) or,
/// with [tags] (v3 and later), `[short pause]` (`[long pause]` from a
/// second); others get plain lines.
String ttsText(
  NarrationScript script, {
  String provider = 'elevenlabs',
  bool tags = false,
}) {
  final out = <String>[];
  for (final line in script.lines) {
    final h = line.hold;
    final pause = h <= 0 || provider != 'elevenlabs'
        ? ''
        : tags
        ? (h >= 1 ? ' [long pause]' : ' [short pause]')
        : ' <break time="${h}s" />';
    out.add('${line.text}$pause');
  }
  return '${out.join('\n')}\n';
}
