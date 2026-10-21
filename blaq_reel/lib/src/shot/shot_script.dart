// A shot, as data: what the editor's timeline will write. One of the app's
// screens live on a real 3D phone, the camera's keyframes, a part of the
// screen lifted off it along a curved path, the ghost it leaves, and words
// fed through the app's own seam, all on one clock.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Color, Size;

import 'package:flutter/animation.dart' show Curve;

import '../layer.dart';
import '../stage3d/stage_camera.dart';
import '../time.dart';
import 'shot_path.dart';

/// The camera at one moment: an orbit about the phone, in degrees and
/// world units (1 = 100 pt), reached from the key before along [ease].
class CameraKey {
  /// When, in seconds.
  final double t;

  /// Turn about the vertical (positive swings the camera to the phone's
  /// right), and tilt above it, in degrees.
  final double yaw, pitch;

  /// From the eye to the point looked at.
  final double distance;

  /// The vertical field of view, in degrees.
  final double fov;

  /// The point looked at, in world units from the phone's centre.
  final double targetX, targetY;

  /// The curve into this key.
  final Curve ease;

  /// A key.
  const CameraKey({
    required this.t,
    required this.yaw,
    required this.pitch,
    required this.distance,
    this.fov = 35,
    this.targetX = 0,
    this.targetY = 0,
    this.ease = Ease.cinematic,
  });

  /// Reads `{"t": 1.2, "yaw": -20, "pitch": 8, "distance": 18, "ease":
  /// "cinematic"}`.
  factory CameraKey.fromJson(Map<String, Object?> j) => CameraKey(
    t: _d(j['t']),
    yaw: _d(j['yaw']),
    pitch: _d(j['pitch']),
    distance: _d(j['distance'], 16),
    fov: _d(j['fov'], 35),
    targetX: _d(j['targetX']),
    targetY: _d(j['targetY']),
    ease: Ease.named(j['ease'] as String?),
  );
}

/// The words a part takes on: [text], a character at a time from [from] to
/// [to] seconds, fed to the host's seam called [cue] (`speech`: Say it's
/// recogniser), so the app makes of them what it would.
class ShotTyping {
  /// The seam, by the host's name for it.
  final String cue;

  /// Everything said, once it is all said.
  final String text;

  /// When the first and last characters land, in seconds.
  final double from, to;

  /// Typing.
  const ShotTyping({
    required this.cue,
    required this.text,
    required this.from,
    required this.to,
  });

  /// Reads `{"cue": "speech", "text": "...", "from": 1.8, "to": 3.6}`.
  factory ShotTyping.fromJson(Map<String, Object?> j) => ShotTyping(
    cue: j['cue']! as String,
    text: j['text']! as String,
    from: _d(j['from']),
    to: _d(j['to']),
  );

  /// What has been said by [t] seconds: nothing before [from], all of it
  /// from [to].
  String at(double t) {
    if (t < from) return '';
    if (t >= to || to <= from) return text;
    final n = ((t - from) / (to - from) * text.length).floor() + 1;
    return text.substring(0, n.clamp(0, text.length));
  }
}

/// What a lifted part leaves in its slot: a faded trace of itself over a
/// patch of the colour it sat on, so the screen still reads as whole.
class ShotGhost {
  /// How much of the part shows, 0 to 1.
  final double opacity;

  /// How soft it is, as a blur's sigma in points.
  final double blur;

  /// How much colour it keeps, 0 (grey) to 1.
  final double saturation;

  /// The patch's colour; null reads it off the screen beside the part.
  final Color? patch;

  /// A ghost.
  const ShotGhost({
    this.opacity = 0.28,
    this.blur = 1.5,
    this.saturation = 0.15,
    this.patch,
  });

  /// Reads `{"opacity": 0.28, "blur": 1.5, "saturation": 0.15}`.
  factory ShotGhost.fromJson(Map<String, Object?> j) => ShotGhost(
    opacity: _d(j['opacity'], 0.28),
    blur: _d(j['blur'], 1.5),
    saturation: _d(j['saturation'], 0.15),
    patch: _color(j['patch']),
  );
}

/// One part of the screen coming off it: found by [pick], lifted from
/// [lift] seconds along [path], with the [ghost] it leaves and a soft
/// shadow on the screen as dark as [shadow] at most.
class ShotPart {
  /// The part, as found in the screen.
  final Pick pick;

  /// What the script calls it (a widget type's name).
  final String name;

  /// When it leaves the glass.
  final double lift;

  /// Its course.
  final ShotPath path;

  /// What it leaves.
  final ShotGhost ghost;

  /// How dark its shadow on the screen gets, 0 for none.
  final double shadow;

  /// A part.
  const ShotPart({
    required this.pick,
    required this.name,
    required this.lift,
    required this.path,
    this.ghost = const ShotGhost(),
    this.shadow = 0.18,
  });

  /// Reads `{"type": "SayItTranscript", "lift": 1.2, "path": [...],
  /// "ghost": {...}, "shadow": 0.18}`.
  factory ShotPart.fromJson(Map<String, Object?> j) {
    final name = j['type']! as String;
    return ShotPart(
      pick: Pick.typeName(name),
      name: name,
      lift: _d(j['lift']),
      path: ShotPath.fromJson(j['path']! as List<Object?>),
      ghost: j['ghost'] == null
          ? const ShotGhost()
          : ShotGhost.fromJson((j['ghost']! as Map).cast<String, Object?>()),
      shadow: _d(j['shadow'], 0.18),
    );
  }
}

/// A whole shot.
class ShotScript {
  /// Its name: the file names of what it renders.
  final String name;

  /// The kit's screen it shows.
  final String screen;

  /// The frame, in pixels.
  final int width, height;

  /// Frames per second.
  final int fps;

  /// How long, in seconds.
  final double duration;

  /// The camera's keys, in time order.
  final List<CameraKey> camera;

  /// The parts that lift.
  final List<ShotPart> parts;

  /// Words fed to the app, if any.
  final ShotTyping? typing;

  /// The ground behind the phone, top to bottom; none in a see-through
  /// render.
  final List<Color> background;

  /// A shot.
  ShotScript({
    required this.name,
    required this.screen,
    required this.width,
    required this.height,
    required this.fps,
    required this.duration,
    required this.camera,
    this.parts = const [],
    this.typing,
    this.background = const [Color(0xFFEDEFF3), Color(0xFFD5D9E1)],
  });

  /// Reads a shot's JSON (see `app_reels/shots/*.json`).
  factory ShotScript.fromJson(Map<String, Object?> j) {
    final size = (j['size']! as List).cast<num>();
    return ShotScript(
      name: j['name']! as String,
      screen: j['screen']! as String,
      width: size[0].toInt(),
      height: size[1].toInt(),
      fps: (j['fps'] as num? ?? 30).toInt(),
      duration: _d(j['duration']),
      camera: [
        for (final k in j['camera']! as List)
          CameraKey.fromJson((k as Map).cast<String, Object?>()),
      ],
      parts: [
        for (final p in j['parts'] as List? ?? const [])
          ShotPart.fromJson((p as Map).cast<String, Object?>()),
      ],
      typing: j['typing'] == null
          ? null
          : ShotTyping.fromJson((j['typing']! as Map).cast<String, Object?>()),
      background: [
        for (final c in j['background'] as List? ?? const ['#EDEFF3', '#D5D9E1'])
          _color(c)!,
      ],
    );
  }

  /// Reads the shot in the JSON file at [path].
  factory ShotScript.load(String path) => ShotScript.fromJson(
    (jsonDecode(File(path).readAsStringSync()) as Map).cast<String, Object?>(),
  );

  /// How many frames it has.
  int get frames => (duration * fps).round();

  /// When frame [n] is drawn.
  Duration frameAt(int n) => Duration(microseconds: (n * 1e6 / fps).round());

  /// The logical size the stage is laid out at, for [pixelRatio].
  Size stageSize(double pixelRatio) =>
      Size(width / pixelRatio, height / pixelRatio);

  late final List<Track> _tracks = [
    for (final read in <double Function(CameraKey)>[
      (k) => k.yaw,
      (k) => k.pitch,
      (k) => k.distance,
      (k) => k.fov,
      (k) => k.targetX,
      (k) => k.targetY,
    ])
      Track([
        for (final k in camera) Keyframe(secondsToDuration(k.t), read(k), ease: k.ease),
      ]),
  ];

  /// The camera at [t].
  StageCamera cameraAt(Duration t) {
    final v = [for (final track in _tracks) track.at(t)];
    return StageCamera(
      yaw: radians(v[0]),
      pitch: radians(v[1]),
      distance: v[2],
      fovY: radians(v[3]),
      targetX: v[4],
      targetY: v[5],
    );
  }
}

/// [s] seconds as a duration.
Duration secondsToDuration(double s) =>
    Duration(microseconds: (s * 1e6).round());

double _d(Object? v, [double fallback = 0]) =>
    v == null ? fallback : (v as num).toDouble();

Color? _color(Object? v) {
  if (v == null) return null;
  var hex = (v as String).replaceFirst('#', '');
  if (hex.length == 6) hex = 'FF$hex';
  return Color(int.parse(hex, radix: 16));
}
