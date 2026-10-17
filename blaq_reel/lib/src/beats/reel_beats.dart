/// Beat sync for a music-led reel (the packs): scene changes move onto the
/// nearest beat or bar within a tolerance, and the music can start so a bar
/// lands on the first scene change.
///
/// A narrated reel does this inside its plan instead (`plan_beats.dart`),
/// where it can keep every action before its word.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint;

import '../audio.dart';
import '../format.dart';
import '../scene.dart';
import '../time.dart';
import 'cache.dart';
import 'grid.dart';
import 'setup.dart';

/// The least a scene keeps to itself, between the transition that brings it
/// in and the one that takes it out, in seconds.
const _aloneAtLeast = 0.5;

/// The beats of [music], listened to once and kept under `<out>/beats`.
///
/// Null, with a line saying why on the render's log, when there is nothing
/// to hear: no music, the placeholder pad, a missing file, no FFmpeg. The
/// render goes on without beat sync.
BeatGrid? beatGridFor(Music? music, ReelConfig config) {
  if (music == null) {
    debugPrint('blaq_reel: beats: the reel has no music, so nothing to sync');
    return null;
  }
  if (music.path == Music.pad) {
    debugPrint(
      'blaq_reel: beats: the music is the placeholder pad, which has no beat '
      '(point reel.yaml or the spec at a track)',
    );
    return null;
  }
  try {
    final grid = loadBeatsSync(
      music.path,
      ffmpeg: config.ffmpeg,
      cacheDir: '${config.out}/beats',
      log: (m) => debugPrint('blaq_reel: beats: $m'),
    );
    if (!grid.hasBeats) {
      debugPrint(
        'blaq_reel: beats: no beat in ${music.path}; scenes stay where they are',
      );
    }
    return grid;
  } on BeatsException catch (e) {
    debugPrint('blaq_reel: beats: $e Scenes stay where they are.');
    return null;
  }
}

/// [reel] with its scene changes on the beats of [grid] as [setup] asks, and
/// its music started where [setup] says.
///
/// A scene change is one moment of the transition into the next scene
/// ([BeatAt]: where it ends, by default). It moves to the nearest beat (or
/// bar start) within [BeatSetup.within], the scene before it growing or
/// shrinking and the scene after it taking the difference, so the length of
/// the reel and every other scene change stay where they were. A change that
/// would leave a scene less than half a second to itself stays where it is.
///
/// With `music.offset: "auto"` the music first starts at the file's first
/// bar start at or after the first scene change, so a bar lands on it.
/// Pace is respected: the beats are on the video's clock, which is where the
/// music plays.
Reel beatSynced(Reel reel, BeatSetup setup, BeatGrid grid) {
  final music = reel.soundtrack.music;
  if (music == null || !grid.hasBeats) return reel;
  final spans = reel.timeline;
  final n = spans.length;
  final frac = switch (setup.at) {
    BeatAt.start => 1.0,
    BeatAt.middle => 0.5,
    BeatAt.end => 0.0,
  };

  // Where each scene change falls, in reel time, in a reel built from
  // [lengths].
  List<Duration> points(Reel r) => [
    for (var i = 0; i + 1 < n; i++) _point(r, i, frac),
  ];
  var offset = setup.offset;
  final first = points(reel);
  var note = '';
  if (setup.autoOffset) {
    if (first.isEmpty) {
      note = 'no scene change to place the music on';
    } else {
      final at = _video(reel, first.first);
      final bar = grid.barAtOrAfter(at);
      if (bar == null) {
        note = 'the music has no bar start after the first scene change';
      } else {
        offset = bar - at;
      }
    }
  }
  final shifted = grid.shifted(offset);

  var out = reel;
  var moved = 0;
  if (setup.snap != null && first.isNotEmpty) {
    final bars = setup.snap == BeatUnit.bar;
    var targets = <double?>[
      for (final p in first)
        () {
          final now = _video(reel, p);
          final c = shifted.nearestWithin(
            now,
            now - setup.within,
            now + setup.within,
            bars: bars,
          );
          return c == null || (c - now).abs() < 0.0005 ? null : c;
        }(),
    ];
    List<Duration>? lengths;
    // A scene change that would crush a scene is dropped, and the rest are
    // worked out again.
    while (targets.any((t) => t != null)) {
      final solved = _solve(reel, targets, frac);
      lengths = solved.lengths;
      if (solved.crushed == null) break;
      lengths = null;
      final c = solved.crushed!;
      targets = [
        for (var i = 0; i < targets.length; i++)
          i == c - 1 || i == c ? null : targets[i],
      ];
    }
    if (lengths != null) {
      out = reel.copyWith(
        scenes: [
          for (var i = 0; i < n; i++) reel.scenes[i].withLength(lengths[i]),
        ],
      );
      moved = targets.where((t) => t != null).length;
    }
  }

  out = out.copyWith(
    soundtrack: out.soundtrack.copyWith(
      music: music.withOffset(Duration(microseconds: (offset * 1e6).round())),
    ),
  );
  debugPrint(
    'blaq_reel: beats: ${grid.bpm.toStringAsFixed(1)} BPM'
    '${grid.isConfident ? '' : ' (unsure)'}; moved $moved of '
    '${math.max(0, n - 1)} scene changes'
    '${setup.snap == null ? '' : ' onto the ${setup.snap!.name}'}'
    '${offset > 0 ? '; the music starts ${offset.toStringAsFixed(2)} s in' : ''}'
    '${note.isEmpty ? '' : '; $note'}',
  );
  return out;
}

/// When [at] on [r]'s clock comes in the video, in seconds.
double _video(Reel r, Duration at) => secondsOf(r.played(at));

/// Where the scene change after scene [i] of [r] falls, on its reel clock:
/// [frac] of the way back from the end of its transition.
Duration _point(Reel r, int i, double frac) =>
    r.timeline[i].end - r.timeline[i].exit!.length * frac;

/// The scene lengths that put every scene change with a target on it, and
/// leave every other change and the end of the reel where they fall in the
/// video. Lengths are in reel time; the reel's pace and steady scenes are
/// respected by measuring the result and correcting. [crushed] names a scene
/// left too short to be seen, if one is.
({List<Duration> lengths, int? crushed}) _solve(
  Reel reel,
  List<double?> targets,
  double frac,
) {
  final n = reel.scenes.length;
  final lengths = [for (final s in reel.scenes) s.length];
  final want = [
    for (var i = 0; i + 1 < n; i++)
      targets[i] ?? _video(reel, _point(reel, i, frac)),
  ];
  final end = _video(reel, reel.length);
  for (var pass = 0; pass < 6; pass++) {
    final r = reel.copyWith(
      scenes: [
        for (var i = 0; i < n; i++) reel.scenes[i].withLength(lengths[i]),
      ],
    );
    var worst = 0.0;
    for (var i = 0; i + 1 < n; i++) {
      final at = _point(r, i, frac);
      final off = want[i] - _video(r, at);
      worst = math.max(worst, off.abs());
      if (off.abs() < 0.0005) continue;
      final d = r.atVideo(Duration(microseconds: (want[i] * 1e6).round())) - at;
      lengths[i] += d;
      lengths[i + 1] -= d;
    }
    final over = end - _video(r, r.length);
    worst = math.max(worst, over.abs());
    if (over.abs() >= 0.0005) {
      lengths[n - 1] +=
          r.atVideo(Duration(microseconds: (end * 1e6).round())) - r.length;
    }
    if (worst < 0.0005) break;
  }
  for (var i = 0; i < n; i++) {
    final into = i == 0 ? Duration.zero : reel.timeline[i].enter!.length;
    final out = i == n - 1 ? Duration.zero : reel.timeline[i].exit!.length;
    if (secondsOf(lengths[i] - into - out) < _aloneAtLeast &&
        lengths[i] != reel.scenes[i].length) {
      return (lengths: lengths, crushed: i);
    }
  }
  return (lengths: lengths, crushed: null);
}
