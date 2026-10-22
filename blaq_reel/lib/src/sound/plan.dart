// A film's sound as the mixer takes it (step 5): every music clip, cue
// and voice line of FilmDoc.sounds placed on the film's clock in whole
// samples, its files found, its typing cues spread a click a letter, and
// its voice lines' speech stretches read from their words.
import 'dart:io';
import 'dart:math' as math;

import '../doc/action.dart';
import '../doc/film.dart';
import '../sfx.dart';
import 'captions.dart';
import 'mix.dart';
import 'suggest.dart';
import 'voice_takes.dart';

/// Where a film's sounds come from: the app's folder [root] (paths in the
/// script are from it), [ffmpeg] to make the built-in sounds and read how
/// long a file is, and the voice-over [takes] already made, by line.
class SoundSources {
  /// Sources.
  SoundSources({
    required this.root,
    this.ffmpeg = 'ffmpeg',
    Map<String, VoiceTake>? takes,
  }) : takes = takes ?? {};

  /// The app's folder.
  final String root;

  /// FFmpeg.
  final String ffmpeg;

  /// Each voice line's take, by [takeKey].
  final Map<String, VoiceTake> takes;

  /// What a line's take is kept under: what it says and who says it, so
  /// an undo that remakes the line finds it again.
  static String takeKey(VoiceClip v) => '${v.voice}\n${v.take}\n${v.text}';

  /// The take of [v], or null when it has not been voiced.
  VoiceTake? takeOf(VoiceClip v) => takes[takeKey(v)];

  /// [path] from the app's folder, made absolute.
  String file(String path) => path.startsWith('/') ? path : '$root/$path';

  /// The file a cue plays: its own, the app's `app_reels/sound/<name>.wav`
  /// for a built-in name, or the built-in made by FFmpeg into
  /// `app_reels/out/sound/` (once; a change to its recipe makes it again).
  String cueFile(CueClip c) {
    if (c.file != null) return file(c.file!);
    final name = c.sound!;
    final own = File('$root/app_reels/sound/$name.wav');
    if (own.existsSync()) return own.path;
    final recipe = Sfx.sources[name];
    if (recipe == null) {
      throw ArgumentError.value(name, 'sound', 'no such built-in sound');
    }
    return Sfx.resolve(
      name,
      '$root/app_reels/out/sound/${_hash(recipe)}',
      ffmpeg,
    );
  }

  final _lengths = <String, int>{};

  /// How many samples at [rate] [path] holds (read once per file).
  int samplesIn(String path, int rate) =>
      _lengths.putIfAbsent('$rate:$path', () {
        final probe = ffmpeg.endsWith('ffmpeg')
            ? '${ffmpeg.substring(0, ffmpeg.length - 6)}ffprobe'
            : 'ffprobe';
        final r = Process.runSync(probe, [
          '-v',
          'error',
          '-show_entries',
          'format=duration',
          '-of',
          'csv=p=0',
          path,
        ]);
        final s = double.tryParse('${r.stdout}'.trim());
        if (r.exitCode != 0 || s == null) {
          throw FileSystemException('Cannot read how long this sound is', path);
        }
        return (s * rate).floor();
      });
}

/// [film]'s sound, placed, for the mixer: what [mixArgs] mixes. Voice
/// lines with no take in [src] are left out (voice them first:
/// [voiceTake]); captions come from the same takes ([captionTrack]).
MixPlan soundPlan(FilmDoc film, SoundSources src, {int rate = 48000}) {
  // Exact for every frame rate that divides 48 kHz; rounded otherwise.
  final length = (film.frames * rate / film.fps).round();
  int at(double t) => (t * rate).round();
  final music = <MixMusic>[];
  final cues = <MixCue>[];
  final voice = <MixVoice>[];
  for (final s in film.sounds) {
    switch (s.clip) {
      case final MusicClip m:
        final file = src.file(m.file);
        final start = math.max(0, at(s.start));
        final trimIn = at(m.trimIn);
        final inFile = src.samplesIn(file, rate) - trimIn;
        var n = math.min(at(s.end ?? film.duration), length) - start;
        if (m.trimOut != null) n = math.min(n, at(m.trimOut!) - trimIn);
        n = math.min(n, inFile);
        if (n <= 0) continue;
        music.add(
          MixMusic(
            file: file,
            start: start,
            length: n,
            trimIn: trimIn,
            gain: m.gain,
            fadeIn: at(m.fadeIn),
            fadeOut: at(m.fadeOut),
            duck: m.duck,
          ),
        );
      case final CueClip c:
        final file = src.cueFile(c);
        for (final t in cueTimes(film, s.scene, c)) {
          final offset = s.start - c.at;
          final n = at(offset + t);
          if (n >= 0 && n < length) {
            cues.add(MixCue(file: file, at: n, gain: c.gain));
          }
        }
      case final VoiceClip v:
        final take = src.takeOf(v);
        if (take == null) continue;
        final n = at(s.start);
        if (n >= length) continue;
        voice.add(
          MixVoice(
            file: take.file,
            at: n,
            length: math.min(at(take.seconds), length - n),
            gain: v.gain,
            speech: [
              for (final w in take.words)
                (at(s.start + w.start), at(s.start + w.end)),
            ],
          ),
        );
    }
  }
  return MixPlan(
    length: length,
    rate: rate,
    music: music,
    cues: cues,
    voice: voice,
  );
}

/// When cue [c] of scene [scene] (-1: the film's) plays, on its own clock:
/// at its time, or, suggested from typing, once a letter from there.
List<double> cueTimes(FilmDoc film, int scene, CueClip c) {
  final origin = c.origin;
  if (origin != null && scene >= 0 && scene < film.scenes.length) {
    final found = originIn(film.scenes[scene], origin);
    if (found != null && found.$2 != null) {
      final a = found.$1.actions[found.$2!];
      if (a.kind == ActionKind.type && a.text.isNotEmpty) {
        return typingTimes(a, offset: c.at - a.at);
      }
    }
  }
  return [c.at];
}

/// The captions of [film]'s voice lines that have a take in [src].
CaptionTrack filmCaptions(FilmDoc film, SoundSources src) => captionTrack([
  for (final s in film.sounds)
    if (s.clip case final VoiceClip v when v.captions && src.takeOf(v) != null)
      (start: s.start, words: src.takeOf(v)!.words),
]);

/// Every voice line in [film], in the order [FilmDoc.sounds] places them.
List<VoiceClip> voiceLinesOf(FilmDoc film) => [
  for (final s in film.sounds)
    if (s.clip case final VoiceClip v) v,
];

String _hash(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0xFFFFFFFF;
  }
  return h.toRadixString(16).padLeft(8, '0');
}
