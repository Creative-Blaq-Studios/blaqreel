// The editor's side of sound (step 5): which sound is picked, the voice
// lines' takes and the music's waveforms as they are found, every edit to
// music, cues and voice-over (each one undo step, through
// EditorController.editSound), and hearing it: the mix is made again in
// the background after each edit, and Play plays it from the playhead.
//
// One per editor, made the first time it is asked for (soundEditorOf).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show HardwareKeyboard;

import '../../audio.dart' show LoudnessStats;
import '../../clock/frame_clock.dart';
import '../../doc/film.dart';
import '../../sfx.dart';
import '../../sound/captions.dart';
import '../../sound/mix.dart';
import '../../sound/plan.dart';
import '../../sound/suggest.dart';
import '../../sound/voice_takes.dart';
import 'controller.dart';

/// A sound in the film: the [index]th of its [kind] in scene [scene]'s
/// sound, or the film's when [scene] is -1.
@immutable
class SoundRef {
  /// A reference.
  const SoundRef(this.kind, this.scene, this.index);

  /// Music, a cue or a voice line.
  final SoundKind kind;

  /// Whose sound: a scene's index, -1 for the film's.
  final int scene;

  /// Which of them.
  final int index;

  @override
  bool operator ==(Object other) =>
      other is SoundRef &&
      other.kind == kind &&
      other.scene == scene &&
      other.index == index;

  @override
  int get hashCode => Object.hash(kind, scene, index);

  /// A key for a widget.
  String get id => '${kind.name}-$scene-$index';
}

final _editors = Expando<SoundEditor>('sound');

/// The sound editor of [ctrl], made on first use.
SoundEditor soundEditorOf(EditorController ctrl) =>
    _editors[ctrl] ?? SoundEditor(ctrl);

/// Words a second a line is guessed to take before it is voiced.
const _wordsPerSecond = 2.8;

/// The editor's sound: the pick, the takes and waveforms found, the edits
/// and the preview.
class SoundEditor extends ChangeNotifier {
  /// For [ctrl], with the app's folder [root] (the editor's working
  /// folder) and [ffmpeg].
  SoundEditor(this.ctrl, {String? root, String? ffmpeg})
    : root = root ?? Directory.current.path,
      ffmpeg = ffmpeg ?? _findFfmpeg() {
    // The editor's one: soundEditorOf finds it.
    _editors[ctrl] = this;
    _probe = SoundSources(root: this.root, ffmpeg: this.ffmpeg);
    ctrl.edits.addListener(_edited);
    _edited(ping: false);
  }

  /// Reads files' lengths, once each.
  late final SoundSources _probe;

  /// The app's zone, where work done off the clock comes back to.
  final Zone _home = Zone.current;

  /// The editor.
  final EditorController ctrl;

  /// The app's folder.
  final String root;

  /// FFmpeg.
  final String ffmpeg;

  FilmDoc get _film => ctrl.film;

  static String _findFfmpeg() {
    final set = Platform.environment['BLAQ_REEL_FFMPEG'];
    if (set != null && set.isNotEmpty) return set;
    const brew = '/opt/homebrew/bin/ffmpeg';
    return File(brew).existsSync() ? brew : 'ffmpeg';
  }

  /// The sound picked in the lanes, shown in the inspector.
  SoundRef? picked;

  /// What the last cue drag snapped to, for a moment after it.
  String? get snapNote =>
      _snapAt != null &&
          DateTime.now().difference(_snapAt!) <
              const Duration(milliseconds: 1500)
      ? _snap
      : null;
  set snapNote(String? note) {
    _snap = note;
    _snapAt = note == null ? null : DateTime.now();
  }

  String? _snap;
  DateTime? _snapAt;

  /// A line for the inspector: what voicing or the preview last said.
  String? message;

  /// The lines being voiced now, by [SoundSources.takeKey].
  final voicing = <String>{};

  final _takes = <String, VoiceTake?>{};
  final _peaks = <String, List<double>?>{};

  /// The captions of every line voiced, on the film's clock.
  CaptionTrack captions = CaptionTrack.none;

  // ── Reading ──────────────────────────────────────────────────────────

  /// The sound of scene [scene], or the film's for -1.
  DocSound soundOf(int scene) =>
      scene < 0 ? _film.sound : _film.scenes[scene].sound;

  /// Where scene [scene]'s clock starts on the film's (0 for the film).
  double offset(int scene) => scene < 0 ? 0 : _film.start(scene);

  /// The clip [r] names, or null when it is gone.
  Object? clip(SoundRef r) {
    if (r.scene >= _film.scenes.length) return null;
    final s = soundOf(r.scene);
    final list = switch (r.kind) {
      SoundKind.music => s.music,
      SoundKind.cue => s.cues,
      SoundKind.voice => s.voice,
    };
    return r.index < list.length ? list[r.index] : null;
  }

  /// The picked sound, if it is still there.
  Object? get pickedClip => picked == null ? null : clip(picked!);

  /// The take of [v], when it has been voiced (looked for on disk once).
  VoiceTake? take(VoiceClip v) {
    final key = SoundSources.takeKey(v);
    return _takes.putIfAbsent(
      key,
      () => cachedTake(
        root,
        _film.name,
        text: v.text,
        voice: v.voice,
        take: v.take,
      ),
    );
  }

  /// How long [v] runs: its take's length, or a guess from its words.
  double voiceLength(VoiceClip v) =>
      take(v)?.seconds ??
      math.max(0.6, lineWords(v.text).length / _wordsPerSecond);

  /// Where the film's sounds come from, with every take found so far
  /// (one set of sources, so each file's length is read once).
  SoundSources get sources {
    _probe.takes
      ..clear()
      ..addAll({
        for (final v in voiceLinesOf(_film))
          if (take(v) != null) SoundSources.takeKey(v): take(v)!,
      });
    return _probe;
  }

  /// The music file's loudness every 10 ms, 0 to 1, once read; null until
  /// then (it is read in the background, and the lanes drawn again).
  List<double>? peaks(String file) {
    final path = _probe.file(file);
    if (_peaks.containsKey(path)) return _peaks[path];
    _peaks[path] = null;
    unawaited(
      FrameClock.offClock(() async {
        final p = await readPeaks(ffmpeg, path);
        _home.run(() {
          _peaks[path] = p;
          _ping();
        });
      }),
    );
    return null;
  }

  /// The cue suggestions the film does not hold: Restore offers these.
  List<SuggestedCue> get missing => missingSuggestions(_film);

  /// When [c]'s origin happens, on the film's clock; null for a cue placed
  /// by hand, or whose origin is gone.
  double? originAt(int scene, CueClip c) {
    final o = c.origin;
    if (o == null) return null;
    final t = originTime(_film, scene, o);
    if (t == null) return null;
    return (o.startsWith('join-') ? 0 : offset(scene)) + t;
  }

  /// Built-in sounds, then the app's own in `app_reels/sound/`: what a
  /// cue can be swapped for.
  List<String> get cueChoices {
    final own = Directory('$root/app_reels/sound');
    final files = own.existsSync()
        ? [
            for (final f in own.listSync().whereType<File>())
              if (RegExp(r'\.(wav|m4a|mp3|aif|aiff|caf)$').hasMatch(f.path) &&
                  _seconds(f.path) < 4)
                'app_reels/sound/${f.uri.pathSegments.last}',
          ]
        : <String>[];
    files.sort();
    return [...Sfx.sources.keys, ...files];
  }

  /// Audio files in `app_reels/sound/` and `app_reels/media/`: music to add.
  List<String> get musicChoices {
    final out = <String>[];
    for (final d in ['app_reels/sound', 'app_reels/media', 'app_reels/music']) {
      final dir = Directory('$root/$d');
      if (!dir.existsSync()) continue;
      for (final f in dir.listSync().whereType<File>()) {
        if (RegExp(r'\.(m4a|mp3|wav|aif|aiff|flac|ogg)$').hasMatch(f.path) &&
            _seconds(f.path) >= 5) {
          out.add('$d/${f.uri.pathSegments.last}');
        }
      }
    }
    out.sort();
    return out;
  }

  double _seconds(String path) {
    try {
      return _probe.samplesIn(_probe.file(path), 1000) / 1000;
    } on Object {
      return 0;
    }
  }

  // ── Picking ──────────────────────────────────────────────────────────

  /// Picks [r] and shows the sound in the inspector.
  void pick(SoundRef? r) {
    picked = r;
    ctrl.select('sound');
    _ping();
  }

  // ── Music ────────────────────────────────────────────────────────────

  /// Adds [file] as music under the whole film.
  void addMusic(String file) {
    ctrl.editSound('Add music', () => _film.sound.music.add(MusicClip(file)));
    pick(SoundRef(SoundKind.music, -1, _film.sound.music.length - 1));
  }

  /// Where music [m] of scene [scene] ends on its clock: its `to`, else
  /// its file's end, else the clock's end.
  double musicEnd(int scene, MusicClip m) {
    if (m.to.isFinite) return m.to;
    final clockEnd = scene < 0 ? _film.duration : _film.scenes[scene].duration;
    final left = _seconds(m.file) - m.trimIn;
    final byFile = left > 0 ? m.from + left : clockEnd;
    final byTrim = m.trimOut == null ? byFile : m.from + m.trimOut! - m.trimIn;
    return math.min(clockEnd, math.min(byFile, byTrim));
  }

  /// Moves music [r] to start at [from] on its clock, keeping its length.
  void moveMusic(SoundRef r, double from) {
    final m = clip(r);
    if (m is! MusicClip) return;
    final f = _snapT(math.max(0, from));
    ctrl.editSound('Move the music', () {
      if (m.to.isFinite) m.to += f - m.from;
      m.from = f;
    });
  }

  /// Trims music [r]'s head to [from] on its clock: it starts later (or
  /// earlier), and the file is played from that much further in.
  void trimMusicHead(SoundRef r, double from) {
    final m = clip(r);
    if (m is! MusicClip) return;
    final end = musicEnd(r.scene, m);
    final f = _snapT(from.clamp(m.from - m.trimIn, end - 0.2).toDouble());
    ctrl.editSound('Trim the music', () {
      m.trimIn = math.max(0, m.trimIn + f - m.from);
      m.from = f;
    });
  }

  /// Trims music [r]'s tail to end at [to] on its clock.
  void trimMusicTail(SoundRef r, double to) {
    final m = clip(r);
    if (m is! MusicClip) return;
    final clockEnd = r.scene < 0
        ? _film.duration
        : _film.scenes[r.scene].duration;
    final t = _snapT(to.clamp(m.from + 0.2, clockEnd).toDouble());
    ctrl.editSound('Trim the music', () => m.to = t);
  }

  /// Sets music [r]'s fade in or out to [seconds].
  void setFade(SoundRef r, {double? fadeIn, double? fadeOut}) {
    final m = clip(r);
    if (m is! MusicClip) return;
    final len = musicEnd(r.scene, m) - m.from;
    ctrl.editSound('Fade the music', () {
      if (fadeIn != null) m.fadeIn = _round(fadeIn.clamp(0, len).toDouble());
      if (fadeOut != null) m.fadeOut = _round(fadeOut.clamp(0, len).toDouble());
    });
  }

  /// Sets music [r]'s level.
  void setMusicGain(SoundRef r, double gain) {
    final m = clip(r);
    if (m is MusicClip) {
      ctrl.editSound('Music level', () => m.gain = _round(gain));
    }
  }

  /// Turns music [r]'s ducking under voice-over on or off.
  void setDuck(SoundRef r, bool duck) {
    final m = clip(r);
    if (m is MusicClip) {
      ctrl.editSound(
        duck ? 'Duck the music' : 'Stop ducking',
        () => m.duck = duck,
      );
    }
  }

  // ── Cues ─────────────────────────────────────────────────────────────

  /// Moves cue [r] to [filmT] on the film's clock: onto its origin's
  /// moment when within 8 points ([pps] points a second; hold ⌘ for free),
  /// else onto the nearest frame.
  void moveCue(SoundRef r, double filmT, {double pps = 100}) {
    final c = clip(r);
    if (c is! CueClip) return;
    final origin = originAt(r.scene, c);
    var ft = filmT;
    snapNote = null;
    if (origin != null &&
        !HardwareKeyboard.instance.isMetaPressed &&
        (origin - filmT).abs() * pps <= 8) {
      ft = origin;
      snapNote = 'its ${_originWords(c.origin!)}';
    }
    final local = _film.snap(ft) - offset(r.scene);
    final clock = r.scene < 0 ? _film.duration : _film.scenes[r.scene].duration;
    final t = snapNote != null
        ? ft - offset(r.scene)
        : local.clamp(0, clock).toDouble();
    ctrl.editSound('Move a cue', () => c.at = _round(t));
  }

  static String _originWords(String o) => o.startsWith('join-')
      ? 'join'
      : o.endsWith('.lift')
      ? 'lift'
      : 'action';

  /// Swaps cue [r]'s sound for [what]: a built-in name or a file.
  void swapCue(SoundRef r, String what) {
    final c = clip(r);
    if (c is! CueClip) return;
    final builtIn = Sfx.sources.containsKey(what);
    ctrl.editSound('Swap a cue', () {
      c.sound = builtIn ? what : null;
      c.file = builtIn ? null : what;
    });
  }

  /// Sets cue [r]'s level.
  void setCueGain(SoundRef r, double gain) {
    final c = clip(r);
    if (c is CueClip) ctrl.editSound('Cue level', () => c.gain = _round(gain));
  }

  /// Deletes the sound [r] names.
  void delete(SoundRef r) {
    final s = soundOf(r.scene);
    ctrl.editSound('Delete ${_what(r.kind)}', () {
      switch (r.kind) {
        case SoundKind.music:
          s.music.removeAt(r.index);
        case SoundKind.cue:
          s.cues.removeAt(r.index);
        case SoundKind.voice:
          s.voice.removeAt(r.index);
      }
    });
    if (picked == r) picked = null;
    _ping();
  }

  static String _what(SoundKind k) => switch (k) {
    SoundKind.music => 'the music',
    SoundKind.cue => 'a cue',
    SoundKind.voice => 'a voice line',
  };

  /// Puts back the suggestions the film does not hold: [only] those, or
  /// all of them.
  void restore([List<SuggestedCue>? only]) {
    final add = only ?? missing;
    if (add.isEmpty) return;
    ctrl.editSound(
      add.length == 1 ? 'Restore a cue' : 'Suggest ${add.length} cues',
      () => addSuggestions(_film, add),
    );
    message = add.length == 1
        ? 'Restored the ${add.single.sound} from its ${_originWords(add.single.origin)}.'
        : 'Added ${add.length} suggested cues.';
    _ping();
  }

  // ── Voice-over ───────────────────────────────────────────────────────

  /// Adds a line of voice-over at the playhead, on the film's clock.
  void addVoice(String text) {
    final at = _round(_film.snap(ctrl.filmT));
    ctrl.editSound(
      'Add a voice line',
      () => _film.sound.voice.add(VoiceClip(text, at: at)),
    );
    pick(SoundRef(SoundKind.voice, -1, _film.sound.voice.length - 1));
  }

  /// Moves line [r] to start at [filmT] on the film's clock.
  void moveVoice(SoundRef r, double filmT) {
    final v = clip(r);
    if (v is! VoiceClip) return;
    final t = _film.snap(math.max(0, filmT)) - offset(r.scene);
    ctrl.editSound('Move a voice line', () => v.at = _round(math.max(0, t)));
  }

  /// Changes line [r]: what it says, who says it, its level, its captions.
  void setVoice(
    SoundRef r, {
    String? text,
    String? by,
    double? gain,
    bool? captions,
  }) {
    final v = clip(r);
    if (v is! VoiceClip) return;
    ctrl.editSound('Change a voice line', () {
      if (text != null) v.text = text;
      if (by != null) v.voice = by;
      if (gain != null) v.gain = _round(gain);
      if (captions != null) v.captions = captions;
    });
  }

  /// Voices line [v] (Kokoro unless it names another voice), or listens to
  /// its recording, in the background; the lanes and captions follow.
  Future<void> voiceIt(VoiceClip v) async {
    final key = SoundSources.takeKey(v);
    if (voicing.contains(key)) return;
    voicing.add(key);
    message = 'Voicing “${v.text}” with ${v.voice} …';
    _ping();
    await FrameClock.offClock(() async {
      String said;
      VoiceTake? got;
      try {
        got = await voiceTake(
          root,
          _film.name,
          text: v.text,
          voice: v.voice,
          take: v.take,
          ffmpeg: ffmpeg,
        );
        said =
            'Voiced in ${got.seconds.toStringAsFixed(1)} s by ${got.source}'
            '${got.publishable ? '' : ' (a draft: macOS voices may not be published)'}.';
      } on Object catch (e) {
        said = 'Could not voice it: $e';
      }
      _home.run(() {
        voicing.remove(key);
        if (got != null) _takes[key] = got;
        message = said;
        _edited();
      });
    });
  }

  /// Voices every line not voiced yet.
  Future<void> voiceAll() async {
    for (final v in voiceLinesOf(_film)) {
      if (take(v) == null) await voiceIt(v);
    }
  }

  // ── Hearing it ───────────────────────────────────────────────────────

  String get _previewDir => '$root/app_reels/out/sound';
  String? _mixed; // the preview mix's file, when made
  String? _mixedFor;
  String? _wanted;
  bool _mixing = false;
  Process? _player;
  int _mixRun = 0;

  /// Whether the mix of the film as it is now is ready to play.
  bool get previewReady => _mixed != null && _mixedFor == _wanted;

  /// Plays the film's sound from [filmT] (film seconds) through FFmpeg's
  /// `ffplay`, while the editor plays the picture. Nothing plays when the
  /// mix is not made yet; [message] says so.
  void play(double filmT) {
    stop();
    final wav = _mixed;
    if (wav == null) {
      message = _mixing
          ? 'The sound is still being mixed …'
          : 'Nothing to hear.';
      _ping();
      return;
    }
    final player = ffmpeg.endsWith('ffmpeg')
        ? '${ffmpeg.substring(0, ffmpeg.length - 6)}ffplay'
        : 'ffplay';
    unawaited(
      FrameClock.offClock(() async {
        try {
          final p = await Process.start(player, [
            '-nodisp',
            '-autoexit',
            '-loglevel',
            'quiet',
            '-ss',
            filmT.toStringAsFixed(3),
            wav,
          ]);
          _player = p;
          p.stdout.drain<void>().ignore();
          p.stderr.drain<void>().ignore();
        } on Object catch (e) {
          _home.run(() {
            message = 'Cannot play the sound ($player): $e';
            _ping();
          });
        }
      }),
    );
  }

  /// Whether the sound is being played now.
  bool get sounding => _player != null;

  /// The file Play plays, once mixed.
  String? get previewFile => _mixed;

  /// Stops the sound.
  void stop() {
    _player?.kill();
    _player = null;
  }

  void _edited({bool ping = true}) {
    captions = filmCaptions(_film, sources);
    _wanted = _signature();
    if (!previewReady) _scheduleMix();
    if (ping) _ping();
  }

  String _signature() => jsonEncode([
    _film.encode(),
    for (final v in voiceLinesOf(_film)) take(v)?.file,
  ]);

  void _scheduleMix() {
    final run = ++_mixRun;
    unawaited(
      FrameClock.offClock(() async {
        // Typing and dragging settle first.
        await Future<void>.delayed(const Duration(milliseconds: 700));
        if (run != _mixRun || _mixing || _disposed) return;
        final want = _wanted;
        _mixing = true;
        String? made;
        String? said;
        try {
          final plan = soundPlan(_film, sources);
          if (!plan.isEmpty) {
            Directory(_previewDir).createSync(recursive: true);
            final out = '$_previewDir/preview.wav';
            final part = '$_previewDir/preview.part.wav';
            final m = await Process.run(ffmpeg, measureArgs(plan));
            final r = await Process.run(
              ffmpeg,
              mixArgs(plan, part, measured: LoudnessStats.parse('${m.stderr}')),
            );
            if (r.exitCode == 0) {
              File(part).renameSync(out);
              made = out;
            } else {
              said = 'The sound could not be mixed: ${'${r.stderr}'.trim()}';
            }
          }
        } on Object catch (e) {
          said = 'The sound could not be mixed: $e';
        }
        _home.run(() {
          _mixing = false;
          _mixed = made;
          _mixedFor = want;
          if (said != null) message = said;
          if (_wanted != want) _scheduleMix();
          _ping();
        });
      }),
    );
  }

  bool _disposed = false;

  void _ping() {
    if (_disposed) return;
    notifyListeners();
    ctrl.refresh();
  }

  double _snapT(double t) => _round(_film.snap(t));

  static double _round(double v) => (v * 1e6).round() / 1e6;

  @override
  void dispose() {
    _disposed = true;
    _mixRun++;
    stop();
    ctrl.edits.removeListener(_edited);
    super.dispose();
  }
}

/// [path]'s loudness every 10 ms, 0 to 1 (the peak of each 10 ms of a
/// mono copy at 8 kHz): what the Music row draws.
Future<List<double>?> readPeaks(String ffmpeg, String path) async {
  try {
    final p = await Process.start(ffmpeg, [
      '-hide_banner',
      '-loglevel',
      'error',
      '-i',
      path,
      '-ac',
      '1',
      '-ar',
      '8000',
      '-f',
      's16le',
      '-',
    ]);
    final bytes = BytesBuilder(copy: false);
    p.stderr.drain<void>().ignore();
    await p.stdout.forEach(bytes.add);
    if (await p.exitCode != 0) return null;
    final b = bytes.takeBytes();
    final data = ByteData.sublistView(b);
    final out = <double>[];
    const per = 80; // 10 ms at 8 kHz
    for (var i = 0; i + 1 < b.length; i += per * 2) {
      var peak = 0;
      for (var k = 0; k < per && i + k * 2 + 1 < b.length; k++) {
        peak = math.max(peak, data.getInt16(i + k * 2, Endian.little).abs());
      }
      out.add(peak / 32768);
    }
    return out;
  } on Object {
    return null;
  }
}
