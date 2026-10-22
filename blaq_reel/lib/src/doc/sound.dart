// What a film or a scene sounds like (step 5): music under it, cues at
// moments, and lines of voice-over. A film's sound is on the film's clock;
// a scene's on its own, and moves with the scene. Mixed under the render
// by lib/src/sound/, edited in the editor's Sound lanes.
//
//   music "media/bed.m4a" from 0s to 30s
//     trim 12s to 42s
//     gain -8dB
//     duck off
//   cue sound tap at 4.6s auto part-0.action-0
//   cue "media/whoosh.wav" at 9.2s gain -3dB
//   voice "Share a wallet with the people you live with." at 1.2s
//     by kokoro:af_bella
//     take "app_reels/voice/promo/1.wav"
//     captions off
//
// Pure Dart, so the mixer and the language server can read it. Where each
// sound falls on the film's clock is FilmDoc.sounds.

/// Music: [file] (from the app's folder), from [from] to [to] on its
/// clock, playing the file from [trimIn] (to [trimOut]), at [gain] dB,
/// faded in and out, and ducked under voice-over unless [duck] is off.
class MusicClip {
  /// A clip.
  MusicClip(
    this.file, {
    this.from = 0,
    this.to = double.infinity,
    this.trimIn = 0,
    this.trimOut,
    this.gain = defaultGain,
    this.fadeIn = defaultFadeIn,
    this.fadeOut = defaultFadeOut,
    this.duck = true,
  });

  /// The level music has when the script names none, in dB (a bed sits
  /// under the rest).
  static const defaultGain = -6.0;

  /// How long it fades in when the script names none, in seconds.
  static const defaultFadeIn = 0.6;

  /// How long it fades out when the script names none, in seconds.
  static const defaultFadeOut = 2.0;

  /// The audio file.
  String file;

  /// When it plays, in seconds on its clock (the film's or the scene's).
  double from, to;

  /// Where in the file it starts playing, in seconds of the file.
  double trimIn;

  /// Where in the file it stops, in seconds of the file; null plays on to
  /// [to] (or the file's end).
  double? trimOut;

  /// Its level, in dB.
  double gain;

  /// How long it fades in and out, in seconds.
  double fadeIn, fadeOut;

  /// Whether it dips under voice-over.
  bool duck;

  /// The clip as a file holds it.
  Map<String, Object?> toJson() => {
    'file': file,
    if (from != 0) 'from': _num(from),
    if (to.isFinite) 'to': _num(to),
    if (trimIn != 0) 'trimIn': _num(trimIn),
    if (trimOut != null) 'trimOut': _num(trimOut!),
    if (gain != defaultGain) 'gain': _num(gain),
    if (fadeIn != defaultFadeIn) 'fadeIn': _num(fadeIn),
    if (fadeOut != defaultFadeOut) 'fadeOut': _num(fadeOut),
    if (!duck) 'duck': false,
  };

  /// Reads [toJson]'s form.
  factory MusicClip.fromJson(Map<String, Object?> j) => MusicClip(
    j['file']! as String,
    from: _d(j['from']),
    to: j['to'] == null ? double.infinity : _d(j['to']),
    trimIn: _d(j['trimIn']),
    trimOut: j['trimOut'] == null ? null : _d(j['trimOut']),
    gain: _d(j['gain'], defaultGain),
    fadeIn: _d(j['fadeIn'], defaultFadeIn),
    fadeOut: _d(j['fadeOut'], defaultFadeOut),
    duck: j['duck'] as bool? ?? true,
  );
}

/// A sound at a moment: a [file] (from the app's folder) or one of the
/// built-in [sound]s (`Sfx.sources`: tap, tick, pop, rise, whoosh, chime),
/// at [at] seconds on its clock, at [gain] dB. A cue BlaqReel suggested
/// carries the [origin] it was suggested from; one placed by hand has none.
class CueClip {
  /// A cue of [file] or of the built-in [sound] (exactly one of them).
  CueClip({this.file, this.sound, required this.at, this.gain = 0, this.origin})
    : assert((file == null) != (sound == null), 'a file or a sound, not both');

  /// The audio file, or null for a built-in sound.
  String? file;

  /// The built-in sound's name, or null for a file.
  String? sound;

  /// When it plays, in seconds on its clock.
  double at;

  /// Its level, in dB from its own.
  double gain;

  /// What it was suggested from: `<layer id>.action-<n>` (the layer's nth
  /// app action, from 0), `<part id>.lift` (the part leaving the glass) or
  /// `join-<n>` (the film's nth join). Null for a
  /// cue placed by hand.
  String? origin;

  /// Whether BlaqReel suggested it (it came from an action or a join).
  bool get auto => origin != null;

  /// What plays: the file, or the built-in sound's name.
  String get what => file ?? sound!;

  /// The cue as a file holds it.
  Map<String, Object?> toJson() => {
    'file': ?file,
    'sound': ?sound,
    'at': _num(at),
    if (gain != 0) 'gain': _num(gain),
    'origin': ?origin,
  };

  /// Reads [toJson]'s form.
  factory CueClip.fromJson(Map<String, Object?> j) => CueClip(
    file: j['file'] as String?,
    sound: j['sound'] as String?,
    at: _d(j['at']),
    gain: _d(j['gain']),
    origin: j['origin'] as String?,
  );
}

/// A line of voice-over: [text] said from [at] seconds on its clock, by
/// [voice] (a provider and its voice, `kokoro:af_heart`), or the recorded
/// [take] when there is one, at [gain] dB, with captions unless
/// [captions] is off.
class VoiceClip {
  /// A line.
  VoiceClip(
    this.text, {
    required this.at,
    this.voice = defaultVoice,
    this.take,
    this.gain = 0,
    this.captions = true,
  });

  /// The voice a line has when the script names none: Kokoro, which runs
  /// on this computer and is free to publish.
  static const defaultVoice = 'kokoro:af_heart';

  /// What it says.
  String text;

  /// When it starts, in seconds on its clock.
  double at;

  /// Who says it: `<provider>:<voice>`.
  String voice;

  /// A recording of the line (from the app's folder), or null to voice it.
  String? take;

  /// Its level, in dB.
  double gain;

  /// Whether its words show as captions.
  bool captions;

  /// The line as a file holds it.
  Map<String, Object?> toJson() => {
    'text': text,
    'at': _num(at),
    if (voice != defaultVoice) 'voice': voice,
    'take': ?take,
    if (gain != 0) 'gain': _num(gain),
    if (!captions) 'captions': false,
  };

  /// Reads [toJson]'s form.
  factory VoiceClip.fromJson(Map<String, Object?> j) => VoiceClip(
    j['text']! as String,
    at: _d(j['at']),
    voice: j['voice'] as String? ?? defaultVoice,
    take: j['take'] as String?,
    gain: _d(j['gain']),
    captions: j['captions'] as bool? ?? true,
  );
}

/// A film's or a scene's sound: its music, its cues and its voice-over,
/// each in the order the script writes them.
class DocSound {
  /// Sound, empty when left out.
  DocSound({
    List<MusicClip>? music,
    List<CueClip>? cues,
    List<VoiceClip>? voice,
  }) : music = music ?? [],
       cues = cues ?? [],
       voice = voice ?? [];

  /// Music under it.
  final List<MusicClip> music;

  /// Sounds at moments.
  final List<CueClip> cues;

  /// Lines of voice-over.
  final List<VoiceClip> voice;

  /// Whether there is no sound at all.
  bool get isEmpty => music.isEmpty && cues.isEmpty && voice.isEmpty;

  /// The sound as a file holds it: `music`, `cues` and `voice`, each only
  /// when it has something.
  Map<String, Object?> toJson() => {
    if (music.isNotEmpty) 'music': [for (final m in music) m.toJson()],
    if (cues.isNotEmpty) 'cues': [for (final c in cues) c.toJson()],
    if (voice.isNotEmpty) 'voice': [for (final v in voice) v.toJson()],
  };

  /// Reads [toJson]'s keys from a film's or a scene's JSON [j].
  factory DocSound.fromJson(Map<String, Object?> j) => DocSound(
    music: [
      for (final m in j['music'] as List? ?? const [])
        MusicClip.fromJson((m! as Map).cast<String, Object?>()),
    ],
    cues: [
      for (final c in j['cues'] as List? ?? const [])
        CueClip.fromJson((c! as Map).cast<String, Object?>()),
    ],
    voice: [
      for (final v in j['voice'] as List? ?? const [])
        VoiceClip.fromJson((v! as Map).cast<String, Object?>()),
    ],
  );

  /// Makes this [other] in place.
  void assign(DocSound other) {
    music
      ..clear()
      ..addAll(other.music);
    cues
      ..clear()
      ..addAll(other.cues);
    voice
      ..clear()
      ..addAll(other.voice);
  }
}

/// What a placed sound is.
enum SoundKind {
  /// A [MusicClip].
  music,

  /// A [CueClip].
  cue,

  /// A [VoiceClip].
  voice,
}

/// A sound placed on the film's clock: the [index]th clip of its [kind] in
/// scene [scene]'s sound (-1 for the film's), from [start] to [end] film
/// seconds ([end] null where only the file or the voice can say: a cue, a
/// line not yet voiced, music with no end).
class PlacedSound {
  /// A placed sound.
  const PlacedSound(
    this.kind,
    this.scene,
    this.index,
    this.clip,
    this.start,
    this.end,
  );

  /// What it is.
  final SoundKind kind;

  /// Which scene's sound it is in; -1 for the film's.
  final int scene;

  /// Which clip of its kind there.
  final int index;

  /// The clip: a [MusicClip], [CueClip] or [VoiceClip].
  final Object clip;

  /// When it starts and ends, in film seconds.
  final double start;

  /// When it ends, in film seconds, when known.
  final double? end;
}

double _d(Object? v, [double fallback = 0]) =>
    v == null ? fallback : (v as num).toDouble();

/// [v] as a file writes it: a whole number without its `.0`, else rounded
/// to a millionth (as layers.dart's jsonNum, which needs Flutter).
num _num(double v) {
  final r = (v * 1e6).round() / 1e6;
  return r == r.roundToDouble() ? r.round() : r;
}
