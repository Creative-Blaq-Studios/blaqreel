/// The timing rules of device clips: how fast one plays to fit its line,
/// and where a raw recording is cut. Pure Dart with no `dart:io`, so the
/// plan can use it.
library;

import 'dart:math' as math;

/// The slowest a clip is played to fit its line: slower reads as slow
/// motion.
const clipSpeedMin = 0.75;

/// The fastest a clip is played to fit its line: faster reads as a skip.
const clipSpeedMax = 1.5;

/// How long a clip is taken to run before it is recorded.
const clipLength = 4.0;

/// The frame rate clips are kept at.
const clipFps = 30;

/// How fast a clip of [length] seconds plays, as its action's `speed` asks
/// ([speed]: `"fit"`, a rate, or null for 1), to fill [span] seconds (from
/// its start to the end of its line's last word).
///
/// `fit` stretches or squeezes it to the span, but never beyond
/// [clipSpeedMin]–[clipSpeedMax]; when that is not enough, `note` says what
/// would have been needed and how far the clip runs past the line (or
/// stops short of it). A rate is used as given, between 0.25 and 4.
({double speed, String? note}) clipSpeed(
  Object? speed, {
  required double length,
  required double span,
}) {
  if (speed is num) return (speed: speed.toDouble().clamp(0.25, 4), note: null);
  if (speed != 'fit' || length <= 0) return (speed: 1, note: null);
  if (span <= 0.05) {
    return (speed: 1, note: 'the line has no time left after the anchor');
  }
  final want = length / span;
  final got = want.clamp(clipSpeedMin, clipSpeedMax).toDouble();
  if ((got - want).abs() < 1e-6) return (speed: _r(want), note: null);
  final runs = length / got - span;
  return (
    speed: got,
    note:
        'fitting the ${_s(length)} clip to the line\'s ${_s(span)} needs '
        '${want.toStringAsFixed(2)}×; it plays at ${got.toStringAsFixed(2)}× '
        '(BlaqReel keeps speed between $clipSpeedMin× and $clipSpeedMax×), '
        '${runs > 0 ? 'running ${_s(runs)} past the line' : 'ending ${_s(-runs)} before the line does'}',
  );
}

String _s(double s) => '${s.toStringAsFixed(1)} s';

double _r(double x) => (x * 1000).roundToDouble() / 1000;

/// A stretch of a recording with nothing moving, in seconds.
typedef Still = ({double s, double e});

/// The still stretches FFmpeg's `freezedetect` reported in its [log]
/// (`lavfi.freezedetect.freeze_start: 1.2` … `freeze_end: 3.4`); one still
/// at the end runs to [length].
List<Still> parseFreezes(String log, double length) {
  final out = <Still>[];
  double? start;
  for (final m in RegExp(r'freeze_(start|end):\s*([0-9.]+)').allMatches(log)) {
    final v = double.parse(m.group(2)!);
    if (m.group(1) == 'start') {
      start = v;
    } else if (start != null) {
      out.add((s: start, e: v));
      start = null;
    }
  }
  if (start != null) out.add((s: start, e: length));
  return out;
}

/// Where to cut a raw recording of [length] seconds so it starts as the
/// app starts moving and ends once it settles.
///
/// [flowStart] is when the flow's first clip step acted, and [flowEnd] when
/// its last step ended, on the recording's clock (null for a recording made
/// by hand). [still] is where nothing moved ([parseFreezes]).
///
/// The clocks are only a guide: a simulator under load (Maestro reading the
/// screen) stamps its frames late by a second or more, so the cut goes by
/// what moved. It starts [lead] seconds before the screen first moves after
/// being still at [flowStart] (less [slack], for that lateness), so the
/// clip opens on the screen as it was; with no flow, before the recording
/// first moves. It ends [tail] seconds after the screen settles for good
/// (the still stretch the recording ends on). With no still screen to go
/// by, it is cut at [flowStart] and [settle] seconds after [flowEnd].
({double from, double to}) clipTrim({
  required double length,
  double? flowStart,
  double? flowEnd,
  List<Still> still = const [],
  double lead = 0.3,
  double tail = 0.5,
  double settle = 1.5,
  double slack = 1.0,
}) {
  final lo = (flowStart ?? 0).clamp(0.0, length).toDouble();
  final hi = (flowEnd ?? length).clamp(lo, length).toDouble();
  // The last still stretch, if the recording ends on one.
  final last = still.isNotEmpty && still.last.e >= length - 0.05
      ? still.last
      : null;
  var moves = lo;
  for (final s in still) {
    if (identical(s, last)) break;
    if (flowStart == null) {
      // A recording made by hand starts where it first moves.
      if (s.s <= 1e-6) moves = s.e;
      break;
    }
    if (s.e > lo - slack) {
      moves = s.e;
      break;
    }
  }
  final from = math.max(0.0, moves - lead);
  final settles = last != null && last.s > moves ? last.s : null;
  var to = settles != null
      ? settles + tail
      : flowEnd == null
      ? length
      : hi + settle;
  to = math.min(length, math.max(to, from + 0.5));
  return (from: _r(from), to: _r(to));
}
