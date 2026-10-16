/// Matching what was heard to what the script says, one line at a time.
library;

import '../../src/narration/model.dart';

/// [script]'s timing from the [heard] words of a take whose lines are known to
/// lie at [starts] to [ends] (seconds on the take's clock, one pair per line).
///
/// `alignToHeard` matches a whole script at once. Here the take was built
/// from separate lines, so each heard word is given to the line it was heard
/// in (the line whose stretch of the take holds its middle; between two
/// lines, the nearer), and each line is aligned alone. A word the model
/// misheard is then spread across its own line only, never into the pause or
/// the line beside it. Words are returned in the whole take's time.
Timing alignByLines(
  NarrationScript script,
  List<HeardWord> heard, {
  required List<double> starts,
  required List<double> ends,
  required String source,
  required double length,
  String? audio,
}) {
  final n = script.lines.length;
  assert(starts.length == n && ends.length == n);
  // Where one line's claim on a heard word gives way to the next's.
  final edge = [for (var i = 0; i + 1 < n; i++) (ends[i] + starts[i + 1]) / 2];
  final mine = List.generate(n, (_) => <HeardWord>[]);
  for (final h in heard) {
    final mid = (h.s + h.e) / 2;
    var line = 0;
    while (line < edge.length && mid >= edge[line]) {
      line++;
    }
    mine[line].add(h);
  }
  final words = <WordTime>[];
  var matched = 0;
  for (var i = 0; i < n; i++) {
    if (script.lines[i].words.isEmpty) continue;
    final at = starts[i];
    final local = [
      for (final h in mine[i])
        HeardWord(
          h.w,
          (h.s - at).clamp(0, double.infinity),
          (h.e - at).clamp(0, double.infinity),
        ),
    ];
    final t = alignToHeard(
      NarrationScript([script.lines[i]]),
      local,
      source: source,
      length: ends[i] - at,
    );
    matched += t.matched ?? 0;
    for (final w in t.words) {
      words.add(WordTime(w.w, w.s + at, w.e + at, i, w.index));
    }
  }
  return Timing(
    source: source,
    audio: audio,
    length: length,
    matched: matched,
    heard: heard.map((h) => h.w).join(' '),
    words: words,
  );
}
