// What a still is made from, as one key: `stills --changed` keeps a still
// from the last sheet whose key is the same, and draws only the rest.
//
// A frame of a film shows the film level (its size and rate, its grounds,
// its titles, the captions of its voice-over) and the scenes on it: one,
// or two through a join. A scene is drawn on its own clock from the frame
// it mounts on, and the only thing that reaches across from one scene to
// another is the join between them while both show (the camera a
// crossfade carries, a morph's two parts). So the key of frame n is the
// film level, n itself, and each scene showing on n with its first frame
// and the joins on either side of it, plus whatever the launch brings
// (the build, grounds swapped for it). Anything else in the script (notes,
// music, cue sounds, the export block, remarks, another scene) leaves it
// alone. Pure Dart over the film's model.
import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../doc/film.dart';
import '../doc/scene.dart' show writeTextJson;

/// Bumped when what a key covers changes, so no older key matches.
const stillKeyVersion = 1;

/// The key of film frame [n] of [film]: a SHA-256 of everything its
/// pixels are made from. [launch] is what the launch adds (the build's
/// identity, swapped grounds, the captions); keys made with a different
/// one never match.
String stillKey(FilmDoc film, int n, {Map<String, Object?> launch = const {}}) {
  final scenes = <Map<String, Object?>>[];
  for (var i = 0; i < film.scenes.length; i++) {
    final start = film.startFrame(i);
    if (n < start || n >= film.endFrame(i)) continue;
    scenes.add({
      'index': i,
      'start': start,
      'scene': sceneDrawn(film.scenes[i].toJson()),
      'joinBefore': i > 0 ? film.joins[i - 1].toJson() : null,
      'joinAfter': i < film.joins.length ? film.joins[i].toJson() : null,
    });
  }
  final made = {
    'v': stillKeyVersion,
    'launch': launch,
    'film': filmDrawn(film),
    'frame': n,
    'scenes': scenes,
  };
  return sha256.convert(utf8.encode(jsonEncode(made))).toString();
}

/// The film level as a frame draws it: its size, rate and length, its
/// grounds and its titles. Its name, notes, music, cues and export block
/// draw nothing (its voice-over draws captions, which the launch adds).
Map<String, Object?> filmDrawn(FilmDoc film) => {
  'size': [film.width, film.height],
  'fps': film.fps,
  'frames': film.frames,
  'grounds': [for (final g in film.grounds) g.toJson()],
  'titles': [for (final t in film.titles) writeTextJson(t)],
};

/// A scene's JSON as a frame draws it: without its notes, music and cue
/// sounds (its voice lines stay, for their captions).
Map<String, Object?> sceneDrawn(Map<String, Object?> json) => {...json}
  ..remove('notes')
  ..remove('music')
  ..remove('cues');
