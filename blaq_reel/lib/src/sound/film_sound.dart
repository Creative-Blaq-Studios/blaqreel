// A film's sound, made and laid under its frames (step 5). The render
// calls [FilmSound.prepare] before its first frame (every voice line
// voiced and listened to, so captions can be drawn), and [FilmSound.lay]
// once the frames are encoded.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../audio.dart' show LoudnessStats;
import '../doc/film.dart';
import 'captions.dart';
import 'mix.dart';
import 'plan.dart';
import 'voice_takes.dart';

/// A film's sound: where it comes from, and its captions.
class FilmSound {
  FilmSound._(this.film, this.src, this.captions, this.notes);

  /// The film.
  final FilmDoc film;

  /// Its files and voice takes.
  final SoundSources src;

  /// Its captions, on the film's clock.
  final CaptionTrack captions;

  /// What preparing it said worth keeping (a draft voice, a line that
  /// could not be voiced).
  final List<String> notes;

  /// Voices every line of [film] that is not voiced yet (in [root]'s
  /// `app_reels/voice/film/<film>/lines/`) and reads the rest. A line
  /// that cannot be voiced (Kokoro not set up, say) is left silent, with a
  /// note saying why, rather than stopping the render. A line voiced but
  /// not timed (whisper.cpp missing for a recording or a voice other than
  /// Kokoro) plays, its captions estimated, with a note.
  static Future<FilmSound> prepare(
    FilmDoc film, {
    required String root,
    String ffmpeg = 'ffmpeg',
    void Function(String message)? log,
  }) async {
    final src = SoundSources(root: root, ffmpeg: ffmpeg);
    final notes = <String>[];
    for (final v in voiceLinesOf(film)) {
      try {
        final take = await voiceTake(
          root,
          film.name,
          text: v.text,
          voice: v.voice,
          take: v.take,
          ffmpeg: ffmpeg,
          log: log,
        );
        src.takes[SoundSources.takeKey(v)] = take;
        if (take.estimated) {
          notes.add(
            '“${v.text}” plays with word times estimated from its sound, '
            'so its captions may be a little off (`doctor` → Narration '
            'says what would time it).',
          );
        }
        if (!take.publishable) {
          notes.add(
            '“${v.text}” is said by ${take.source}: macOS voices are for '
            'drafts only (a personal-use licence).',
          );
        }
      } on Object catch (e) {
        notes.add('“${v.text}” was not voiced: $e');
      }
    }
    for (final n in notes) {
      log?.call(n);
    }
    return FilmSound._(film, src, filmCaptions(film, src), notes);
  }

  /// The plan of the mix.
  MixPlan get plan => soundPlan(film, src);

  Future<_Mixed?>? _mixing;

  /// Mixes the sound into `<name>.sound.wav` beside [video] (the film's
  /// MP4, which need not exist yet), and returns that file's path; null
  /// when the film has nothing to hear. Done once: [lay] uses the same
  /// mix, so a render can mix while its frames are drawn and lay the mix
  /// in the clip as it is written.
  Future<String?> mix(String video) async => (await _mix(video))?.wav;

  Future<_Mixed?> _mix(String video) => _mixing ??= () async {
    final plan = this.plan;
    if (plan.isEmpty) return null;
    final ffmpeg = src.ffmpeg;
    final wav = '${video.substring(0, video.lastIndexOf('.'))}.sound.wav';
    final watch = Stopwatch()..start();
    final measure = await Process.run(ffmpeg, measureArgs(plan));
    final measured = LoudnessStats.parse('${measure.stderr}');
    await _run(ffmpeg, mixArgs(plan, wav, measured: measured));
    final after = await Process.run(ffmpeg, measureArgs(_wavPlan(wav, plan)));
    return _Mixed(
      wav,
      measured,
      LoudnessStats.parse('${after.stderr}'),
      _pcmOfWav(File(wav).readAsBytesSync()),
      watch.elapsedMilliseconds,
    );
  }();

  /// Mixes the sound (see [mix]) and lays it under [video] (the frames
  /// alone, an MP4), in place: [video] ends with the frames as they were
  /// and the sound. With [laid], [video] already has the mix under its
  /// frames, and is only checked. Returns what the render's report keeps:
  /// the plan's counts, the loudness, and the SHA-256 of the mix's PCM and
  /// of the PCM decoded back from [video]. Null when the film has nothing
  /// to hear: [video] is left silent.
  Future<Map<String, Object?>?> lay(
    String video, {
    void Function(String message)? log,
    bool laid = false,
  }) async {
    final m = await _mix(video);
    if (m == null) return null;
    final plan = this.plan;
    final ffmpeg = src.ffmpeg;
    final watch = Stopwatch()..start();
    if (!laid) {
      final frames = '${video.substring(0, video.lastIndexOf('.'))}.frames.mp4';
      File(video).renameSync(frames);
      try {
        await _run(ffmpeg, muxArgs(frames, m.wav, video));
      } on Object {
        File(frames).renameSync(video);
        rethrow;
      }
      File(frames).deleteSync();
    }
    final decoded = await _decode(ffmpeg, video);
    log?.call(
      'sound: ${plan.music.length} music, ${plan.cues.length} cue sounds, '
      '${plan.voice.length} voice lines, mixed in ${m.ms} ms and '
      '${laid ? 'laid as the frames were written' : 'laid in ${watch.elapsedMilliseconds} ms'}',
    );
    final measured = m.measured, out = m.out;
    return {
      'samples': plan.length,
      'rate': plan.rate,
      'music': plan.music.length,
      'cueSounds': plan.cues.length,
      'voiceLines': plan.voice.length,
      'duck': [
        for (final d in plan.duckStretches)
          [d.downAt, d.lowAt, d.lowUntil, d.upAt],
      ],
      'captions': [
        for (final p in captions.phrases)
          {'text': p.text, 'from': p.from, 'to': p.to},
      ],
      'voices': {
        for (final e in src.takes.entries)
          e.value.source: e.value.file.split('/').last,
      },
      'notes': notes,
      'loudnessBefore': measured == null
          ? null
          : {'lufs': measured.integrated, 'peak': measured.truePeak},
      'loudness': out == null
          ? null
          : {'lufs': out.integrated, 'peak': out.truePeak},
      'mix': m.wav,
      'mixPcmSha256': sha256.convert(m.pcm).toString(),
      'mixSamples': m.pcm.length ~/ 4,
      'pcmSha256': sha256.convert(decoded).toString(),
      'pcmSamples': decoded.length ~/ 4,
    };
  }

  /// A plan that plays [wav] alone, to measure the finished mix.
  static MixPlan _wavPlan(String wav, MixPlan like) => MixPlan(
    length: like.length,
    rate: like.rate,
    cues: [MixCue(file: wav, at: 0)],
    cueGain: 0,
  );

  static Future<void> _run(String ffmpeg, List<String> args) async {
    final r = await Process.run(ffmpeg, args);
    if (r.exitCode != 0) {
      throw ProcessException(ffmpeg, args, '${r.stderr}', r.exitCode);
    }
  }

  /// The PCM [file]'s sound decodes to: 16-bit stereo at 48 kHz.
  static Future<List<int>> _decode(String ffmpeg, String file) async {
    final p = await Process.start(ffmpeg, decodeArgs(file));
    final bytes = BytesBuilder(copy: false);
    final err = StringBuffer();
    await Future.wait([
      p.stdout.forEach(bytes.add),
      p.stderr.transform(utf8.decoder).forEach(err.write),
    ]);
    if (await p.exitCode != 0) {
      throw ProcessException(ffmpeg, decodeArgs(file), '$err', 1);
    }
    return bytes.takeBytes();
  }

  /// The samples in a WAV's `data` chunk.
  static List<int> _pcmOfWav(List<int> bytes) {
    var at = 12;
    while (at + 8 <= bytes.length) {
      final id = String.fromCharCodes(bytes.sublist(at, at + 4));
      final size =
          bytes[at + 4] |
          bytes[at + 5] << 8 |
          bytes[at + 6] << 16 |
          bytes[at + 7] << 24;
      if (id == 'data') {
        final end = at + 8 + size;
        return bytes.sublist(at + 8, end > bytes.length ? bytes.length : end);
      }
      at += 8 + size + (size.isOdd ? 1 : 0);
    }
    return const [];
  }
}

/// A film's mix, made: its file, its loudness before and after, its PCM
/// and how long it took.
class _Mixed {
  _Mixed(this.wav, this.measured, this.out, this.pcm, this.ms);

  final String wav;
  final LoudnessStats? measured, out;
  final List<int> pcm;
  final int ms;
}
