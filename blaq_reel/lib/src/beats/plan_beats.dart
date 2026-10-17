/// Beat sync for the narration plan: screen changes, look changes and the end
/// card move onto the nearest beat, where that costs the script nothing, and
/// the music can be started so a bar lands as the end card arrives.
///
/// The plan is pure and reads no files, so it is handed the music's beats
/// inside the spec, under `beatGrid` (see [withBeatGrid]). Nothing here moves
/// a spoken word, and no action moves past its word: a tap, a focus or a lift
/// is never touched, a screen change without a tap stays before the word it
/// is anchored to, and one that follows a tap stays after the press.
library;

import 'dart:math' as math;

import 'grid.dart';
import 'setup.dart';

/// The least a screen change that follows a tap stays after it, in seconds:
/// the press has to be seen to land.
const _afterTap = 0.25;

/// The least a screen change without a tap stays before the word it is
/// anchored to, in seconds.
const _beforeWord = 0.02;

/// The room two screen changes keep between them, at most: a push takes
/// 0.42 s.
const _pushRoom = 0.42;

double _r(double x) => (x * 1000).roundToDouble() / 1000;

double _t(Map<String, Object?> m) => (m['t']! as num).toDouble();

/// The beat sync of one narration plan.
class PlanBeats {
  /// What the spec asked.
  final BeatSetup setup;

  /// The music's beats, on the file's own clock.
  final BeatGrid track;

  /// The beats on the video's clock: [track] less [offset].
  BeatGrid grid;

  /// How far into the file the music starts, in seconds.
  double offset;

  /// What the reader should be told: why something was left as it was.
  final List<String> notes = [];

  final Map<double, Map<String, Object?>> _cuts = {};
  final Map<double, Map<String, Object?>> _looks = {};

  PlanBeats._(this.setup, this.track)
    : offset = setup.offset,
      grid = track.shifted(setup.offset);

  /// The beat sync [spec] asks for, or null when it asks for none or no beats
  /// were handed over (`beatGrid`).
  static PlanBeats? of(Map<String, Object?> spec) {
    final raw = spec['beatGrid'];
    if (raw is! Map) return null;
    final setup = BeatSetup.fromSpec(spec, narrated: true);
    if (!setup.wantsGrid) return null;
    final BeatGrid track;
    try {
      track = BeatGrid.fromJson(raw.cast<String, Object?>());
    } on Object {
      return null;
    }
    return PlanBeats._(setup, track);
  }

  /// Places the music and snaps the screen changes in [actions] (the plan's
  /// actions, with their `go`s), given the plan's [lines]: where the voice
  /// ends ([wordsEnd]), the silence after the last line ([hold]) and whether
  /// an end card follows the voice on its own ([endCard]).
  ///
  /// A moved `go` has its `t` changed and gains a `beat`.
  void arrange(
    List<Map<String, Object?>> actions,
    List<Map<String, Object?>> lines, {
    required double wordsEnd,
    required double hold,
    required bool endCard,
  }) {
    final gos = [
      for (final a in actions)
        if (a['kind'] == 'go') a,
    ]..sort((a, b) => _t(a).compareTo(_t(b)));
    final endGo = gos.where((g) => g['screen'] == 'end').firstOrNull;
    final endAt = endGo != null
        ? _t(endGo)
        : (endCard ? wordsEnd + hold + 0.4 : null);
    final first = gos.isEmpty ? null : _t(gos.first);
    _place(
      first == null ? endAt : (endAt == null ? first : math.min(first, endAt)),
      endAt,
    );
    if (setup.snap == BeatUnit.bar && !track.barsTrusted) {
      notes.add(
        'Bar starts in this music are a guess: snapping to bars is too.',
      );
    }
    if (setup.snap != null && grid.hasBeats) _snapGos(gos, actions, lines);
  }

  /// Chooses where in the file the music starts.
  void _place(double? firstChange, double? endAt) {
    double? target;
    var what = '';
    if (setup.endOnBeat) {
      target = endAt;
      what = 'the end card';
      if (target == null) notes.add('"endOnBeat" needs an end card.');
    } else if (setup.autoOffset) {
      target = firstChange;
      what = 'the first scene change';
      if (target == null) notes.add('"offset": "auto" needs a scene change.');
    }
    if (target != null) {
      final bar = track.barAtOrAfter(target);
      if (bar == null) {
        notes.add('The music has no bar start after $what to place it on.');
      } else {
        offset = bar - target;
        if (!track.barsTrusted) {
          notes.add(
            'Bar starts in this music are a guess, so the bar $what lands '
            'on may not be the one you hear.',
          );
        }
      }
    }
    grid = track.shifted(offset);
  }

  void _snapGos(
    List<Map<String, Object?>> gos,
    List<Map<String, Object?>> actions,
    List<Map<String, Object?>> lines,
  ) {
    double? prevNew, prevOld;
    for (final g in gos) {
      final t0 = _t(g);
      var now = t0;
      // The end card is placed by the music instead, if asked to be.
      final placed = g['screen'] == 'end' && setup.endOnBeat;
      if (!placed) {
        final l = g['line']! as int;
        final label = g['anchor'] as String?;
        final line = lines[l];
        // The word the screen change is about: its anchor's first, or, for
        // a line that cuts to its screen, the line's first.
        var word = (line['s']! as num).toDouble();
        if (label != null) {
          for (final a
              in (line['anchors']! as List).cast<Map<String, Object?>>()) {
            if (a['label'] == label) word = (a['s']! as num).toDouble();
          }
        }
        Map<String, Object?>? tap;
        if (label != null) {
          for (final a in actions) {
            if (a['kind'] == 'tap' && a['line'] == l && a['anchor'] == label) {
              tap = a;
            }
          }
        }
        var lo = math.max(0.0, t0 - setup.within);
        var hi = t0 + setup.within;
        if (tap != null) {
          lo = math.max(lo, _t(tap) + _afterTap);
        } else {
          hi = math.min(hi, word - _beforeWord);
        }
        if (prevNew != null) {
          lo = math.max(lo, prevNew + math.min(t0 - prevOld!, _pushRoom));
        }
        final c = hi < lo
            ? null
            : grid.nearestWithin(t0, lo, hi, bars: setup.snap == BeatUnit.bar);
        if (c != null && (c - t0).abs() > 0.0005) {
          now = c;
          g['t'] = _r(c);
          g['beat'] = _cuts[_r(c)] = _move(t0, c);
        }
      }
      prevNew = now;
      prevOld = t0;
    }
  }

  Map<String, Object?> _move(double was, double to) {
    final bar = grid.nearestBar(to);
    return {
      'was': _r(was),
      'n': grid.beatIndex(to) + 1,
      'bar': bar != null && (bar - to).abs() < 1e-6,
    };
  }

  /// Where the end card that follows the voice on its own arrives, given
  /// [at] by the plan and no earlier than [after]: on the nearest beat within
  /// the tolerance. Left alone when the music is placed by it instead.
  double end(double at, {required double after}) {
    if (setup.snap == null || setup.endOnBeat || !grid.hasBeats) return at;
    final c = grid.nearestWithin(
      at,
      math.max(after, at - setup.within),
      at + setup.within,
      bars: setup.snap == BeatUnit.bar,
    );
    if (c == null || (c - at).abs() <= 0.0005) return at;
    _cuts[_r(c)] = _move(at, c);
    return c;
  }

  /// Where a look change at [at] falls, no earlier than [after]: on the
  /// nearest beat within the tolerance.
  double look(double at, {required double after}) {
    if (setup.snap == null || !grid.hasBeats) return at;
    final c = grid.nearestWithin(
      at,
      math.max(after, at - setup.within),
      at + setup.within,
      bars: setup.snap == BeatUnit.bar,
    );
    if (c == null || (c - at).abs() <= 0.0005) return at;
    _looks[_r(c)] = _move(at, c);
    return c;
  }

  /// The move that put a screen change at [t] (the plan's rounded time), or
  /// null if it was not moved.
  Map<String, Object?>? cutMove(double t) => _cuts[t];

  /// The move that put a look change at [t], or null.
  Map<String, Object?>? lookMove(double t) => _looks[t];

  /// The summary the plan carries under `beats`: what was asked, what the
  /// music is, where it starts and how many things moved.
  Map<String, Object?> report() => {
    'snap': setup.snap?.name,
    'within': setup.within,
    'bpm': _r(track.bpm),
    'confidence': _r(track.confidence),
    'barConfidence': _r(track.barConfidence),
    'beatsPerBar': track.beatsPerBar,
    'offset': _r(offset),
    'endOnBeat': setup.endOnBeat,
    'moved': _cuts.length + _looks.length,
    'notes': [
      ...track.notes,
      if (!track.hasBeats) 'No beat was found in the music: nothing snaps.',
      ...notes,
    ],
  };
}
