/// What a spec asks of the beats: the `beats` key (snap scene changes to the
/// music) and the `music` map's `offset` and `endOnBeat`. Pure Dart, so the
/// command line, the studio and the engine read a spec the same way.
library;

import 'grid.dart';

/// What a scene change snaps to.
enum BeatUnit {
  /// The nearest beat.
  beat,

  /// The nearest bar start.
  bar,
}

/// Where in a transition a pack reel's scene change is felt.
enum BeatAt {
  /// Where it starts: the whoosh sounds.
  start,

  /// Halfway: one scene gives way to the other.
  middle,

  /// Where it ends: the new scene has landed. The default.
  end,
}

/// How near a beat a narrated scene change must be to move onto it, in
/// seconds: about the most a viewer takes for the same moment.
const narratedWithin = 0.12;

/// The same for a music-led reel, whose cuts are not tied to words.
const packWithin = 0.15;

/// The widest tolerance accepted, in seconds.
const widestWithin = 0.5;

/// What a spec asks of the beats.
class BeatSetup {
  /// What scene changes snap to; null when they stay where they are.
  final BeatUnit? snap;

  /// How far a scene change may move to reach a beat, in seconds.
  final double within;

  /// For a music-led reel: which moment of a transition lands on the beat.
  final BeatAt at;

  /// `music.offset: "auto"`: start the music so that a bar starts on the
  /// first scene change.
  final bool autoOffset;

  /// `music.offset: <seconds>`: how far into the file the reel starts.
  final double offset;

  /// `music.endOnBeat`: start the music so that a bar starts as the end
  /// card arrives (a narrated reel).
  final bool endOnBeat;

  /// A setup.
  const BeatSetup({
    this.snap,
    this.within = packWithin,
    this.at = BeatAt.end,
    this.autoOffset = false,
    this.offset = 0,
    this.endOnBeat = false,
  });

  /// Nothing asked.
  static const none = BeatSetup();

  /// Whether the spec needs the music's beats: to snap, or to place the
  /// music on them.
  bool get wantsGrid => snap != null || autoOffset || endOnBeat;

  /// Reads [spec]. A narrated reel ([narrated]) snaps within
  /// [narratedWithin] unless told otherwise; a music-led one within
  /// [packWithin].
  ///
  /// `"beats": true`, or `{"snap": "beat" | "bar", "within": seconds,
  /// "at": "start" | "middle" | "end"}`; `"beatSync"` is the same key for a
  /// pack, whose `beats` lists its scenes; `"music": {"offset": "auto" |
  /// seconds, "endOnBeat": true}`. Throws a [FormatException] saying what is
  /// accepted for anything else.
  factory BeatSetup.fromSpec(
    Map<String, Object?> spec, {
    bool narrated = false,
  }) {
    final fallback = narrated ? narratedWithin : packWithin;
    BeatUnit? snap;
    var within = fallback;
    var at = BeatAt.end;
    // A pack's `beats` is the list of its scenes, so there the option is
    // `beatSync`; `beats` as a switch or a map is the same thing for a
    // narrated reel.
    final key = spec.containsKey('beatSync') ? 'beatSync' : 'beats';
    final beats = spec[key];
    if (beats == true) {
      snap = BeatUnit.beat;
    } else if (beats is Map) {
      snap = switch (beats['snap']) {
        null || 'beat' => BeatUnit.beat,
        'bar' => BeatUnit.bar,
        final other => throw FormatException(
          '"$key.snap" is "$other": use "beat" or "bar".',
        ),
      };
      final w = beats['within'];
      if (w != null) {
        if (w is! num || w <= 0) {
          throw FormatException(
            '"$key.within" is "$w": use a number of seconds above 0.',
          );
        }
        within = w.toDouble().clamp(0.01, widestWithin);
      }
      final a = beats['at'];
      if (a != null) {
        at = BeatAt.values.firstWhere(
          (v) => v.name == a,
          orElse: () => throw FormatException(
            '"$key.at" is "$a": use "start", "middle" or "end".',
          ),
        );
      }
    } else if (beats != null && beats != false && beats is! List) {
      throw FormatException(
        '"$key" is "$beats": use true, false, or {"snap": "beat" | "bar"}.',
      );
    }

    var auto = false;
    var offset = 0.0;
    var endOnBeat = false;
    final music = spec['music'];
    if (music is Map) {
      final o = music['offset'];
      if (o == 'auto') {
        auto = true;
      } else if (o is num) {
        offset = o.toDouble().clamp(0.0, 3600.0);
      } else if (o != null) {
        throw FormatException(
          '"music.offset" is "$o": use "auto" or a number of seconds.',
        );
      }
      endOnBeat = music['endOnBeat'] == true;
    }
    return BeatSetup(
      snap: snap,
      within: within,
      at: at,
      autoOffset: auto,
      offset: offset,
      endOnBeat: endOnBeat,
    );
  }
}

/// The music file a spec names: `"music": "path"` or `{"file": "path"}`.
/// Null when it names none (the app's own music from reel.yaml plays) or
/// turns the music off; see [specMusicOff].
String? specMusicFile(Map<String, Object?> spec) {
  final m = spec['music'];
  final file = m is Map ? m['file'] : m;
  return file is String && file != 'none' && file.isNotEmpty ? file : null;
}

/// Whether the spec turns the music off: `"music": "none"`.
bool specMusicOff(Map<String, Object?> spec) {
  final m = spec['music'];
  return m == 'none' || (m is Map && m['file'] == 'none');
}

/// [spec] with the music's [grid] in it, under `beatGrid`, for the narration
/// plan to snap to. The plan is pure: it reads no files, so whoever has the
/// grid hands it over this way. Not a key to write by hand.
Map<String, Object?> withBeatGrid(Map<String, Object?> spec, BeatGrid grid) => {
  ...spec,
  'beatGrid': grid.toJson(),
};
