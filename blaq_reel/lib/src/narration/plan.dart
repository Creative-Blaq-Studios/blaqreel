/// The plan of a narrated reel: every moment the engine draws, the studio
/// shows and the captions say, worked out once from the script and its
/// times. Pure Dart, so the studio (outside Flutter) and the engine agree to
/// the frame.
///
/// The shape is agreed in `docs/narration.md` (see
/// `docs/narration-plan.example.json`); the core workstream fills it in.
library;

import 'model.dart';

/// How far an action leads its word, in seconds: viewers notice a sound
/// 45 ms early or 125 ms late, so a tap lands just before the word.
const actionLead = 0.08;

/// The plan of [spec] (a narrated spec: it has `lines`) with [timing], for
/// [format] (`vertical`, `wide`, `square`, `portrait`), as the JSON the studio
/// reads: `length`, `timing`, `lines`, `scenes`, `actions`, `looks`,
/// `captions`, `speech`, `sfx`, `chapters`. Times are seconds on the video's
/// clock.
Map<String, Object?> narrationPlan(
  Map<String, Object?> spec,
  Timing timing, {
  String format = 'vertical',
}) => throw UnimplementedError(
  'narrationPlan: the core workstream fills this in',
);

/// The captions of [script] spoken at [timing]: each line split into cues of
/// at most two rows of 42 characters, breaking at full stops, on screen
/// from its first word to its last (and never over the next cue). [offset]
/// moves them onto the video's clock (an intro before the voice).
List<CaptionCue> captionCues(
  NarrationScript script,
  Timing timing, {
  double offset = 0,
}) =>
    throw UnimplementedError('captionCues: the core workstream fills this in');
