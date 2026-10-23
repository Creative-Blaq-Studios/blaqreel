// A part on its own, and the camera going into the screen (step 3 of the
// techniques plan): the moments a film leaves the device behind. A part
// `alone` stays while everything else of its phone (the body, the screen,
// the other parts) fades, and can come back to its context. `into screen`
// moves the camera until the phone's screen fills the frame and the body is
// gone, so the film goes on in the app itself; `out of screen` comes back.
//
// Pure Dart, as the script's words come from here: evaluate eases them.
import 'dart:math' as math;

import 'package:vector_math/vector_math.dart' as vm;

import 'ease.dart';

/// The phone's screen, in points: BlaqReel's `Device.size`, the 3D phone's
/// `PhoneSpec.screen`.
const screenPoints = (width: 393.0, height: 852.0);

/// A part going on alone: from [at], over [length], everything else of its
/// phone fades; from [until] (if given), over the same length, it all
/// comes back.
class AloneClip {
  /// A part alone from [at].
  const AloneClip({
    required this.at,
    this.length = defaultLength,
    this.until,
    this.centre = false,
  });

  /// How long the rest takes to fade, when a scene does not say: 0.6 s.
  static const defaultLength = 0.6;

  /// When the rest starts to fade, in seconds.
  final double at;

  /// How long it takes to go (and to come back), in seconds.
  final double length;

  /// When the rest starts to come back, or null for never.
  final double? until;

  /// Whether the part glides to the middle of its screen as the rest goes
  /// (and back to its slot as it returns).
  final bool centre;

  /// As a scene file holds it.
  Map<String, Object?> toJson() => {
    'at': at,
    if (length != defaultLength) 'for': length,
    'until': ?until,
    if (centre) 'centre': true,
  };

  /// Reads [toJson]'s form; null for null.
  static AloneClip? fromJson(Object? j) {
    if (j is! Map) return null;
    double? n(String k) => (j[k] as num?)?.toDouble();
    return AloneClip(
      at: n('at') ?? 0,
      length: n('for') ?? defaultLength,
      until: n('until'),
      centre: j['centre'] == true,
    );
  }
}

/// Which way the camera goes through the screen.
enum ScreenMoveKind {
  /// From its own framing into the screen, until the screen is the frame.
  into('into', 'into screen'),

  /// From the screen back out to its own framing.
  out('out', 'out of screen');

  const ScreenMoveKind(this.key, this.words);

  /// How a scene file's JSON writes it.
  final String key;

  /// How the scene script writes it.
  final String words;

  /// The kind called [key]; [into] for anything else.
  static ScreenMoveKind parse(String? key) =>
      values.firstWhere((k) => k.key == key, orElse: () => into);
}

/// How much of the frame the screen takes once the camera is in.
enum ScreenFit {
  /// The screen covers the frame: its width fills a tall frame, and what
  /// runs past the top and bottom is cut.
  fill('fill', 'the screen covers the frame'),

  /// The whole screen shows, as large as fits, the ground beside it.
  fit('fit', 'the whole screen shows, as large as fits');

  const ScreenFit(this.key, this.about);

  /// How a scene file writes it.
  final String key;

  /// What it does, in a few words (the script's hover help).
  final String about;

  /// The fit called [key]; [fill] for anything else.
  static ScreenFit parse(String? key) =>
      values.firstWhere((f) => f.key == key, orElse: () => fill);
}

/// The camera going into the first phone's screen, or out of it, from [at]
/// over [length], arriving along [ease].
class ScreenMove {
  /// A move.
  const ScreenMove({
    required this.kind,
    required this.at,
    required this.length,
    this.fit = ScreenFit.fill,
    this.ease = DocEase.cinematic,
    this.target = screen,
  });

  /// What it goes into: the first phone's [screen], or a part's id (a
  /// match cut goes into a part, cuts, and comes out of another).
  final String target;

  /// The target that is the first phone's screen.
  static const screen = 'screen';

  /// Into or out of the screen.
  final ScreenMoveKind kind;

  /// When it starts, and how long it takes, in seconds.
  final double at, length;

  /// How much of the frame the screen takes when in (a way out leaves as
  /// the way in before it came).
  final ScreenFit fit;

  /// How it travels.
  final DocEase ease;

  /// As a scene file holds it.
  Map<String, Object?> toJson() => {
    'kind': kind.key,
    'at': at,
    'for': length,
    if (fit != ScreenFit.fill) 'fit': fit.key,
    if (ease != DocEase.cinematic) 'ease': ease.key,
    if (target != screen) 'target': target,
  };

  /// Reads [toJson]'s form.
  static ScreenMove fromJson(Map<String, Object?> j) => ScreenMove(
    kind: ScreenMoveKind.parse(j['kind'] as String?),
    at: (j['at'] as num?)?.toDouble() ?? 0,
    length: (j['for'] as num?)?.toDouble() ?? 0.8,
    fit: ScreenFit.parse(j['fit'] as String?),
    ease: DocEase.parse(j['ease'] as String?, DocEase.cinematic),
    target: j['target'] as String? ?? screen,
  );
}

/// The camera that looks straight at a phone placed at [x], [y], [z]
/// (points), turned [rotateX], [rotateY] (degrees) and sized [scale], from
/// as close as makes its screen [fit] a frame of [aspect] (width over
/// height), with a vertical field of view of [fov] degrees: its turn and
/// tilt (degrees), distance and aim (world units, 1 = 100 pt).
///
/// The phone is turned as the stage turns it (y, then x, in the phone's own
/// axes); a turn about z cannot be followed by an orbit and is left as it
/// is.
({double yaw, double pitch, double distance, double targetX, double targetY})
screenFacing({
  required double x,
  required double y,
  required double z,
  required double rotateX,
  required double rotateY,
  required double scale,
  required double fov,
  required double aspect,
  ScreenFit fit = ScreenFit.fill,
}) {
  double rad(double d) => d * math.pi / 180;
  // The glass faces -z; the stage turns the phone by Ry(-ry) · Rx(rx).
  final normal =
      (vm.Matrix3.rotationY(-rad(rotateY))
            ..multiply(vm.Matrix3.rotationX(rad(rotateX))))
          .transformed(vm.Vector3(0, 0, -1));
  final yaw = math.atan2(normal.x, -normal.z);
  final pitch = math.asin(normal.y.clamp(-1.0, 1.0));
  const u = 0.01;
  final w = screenPoints.width * u * scale;
  final h = screenPoints.height * u * scale;
  // The frame's height seen at distance d is 2 d tan(fov / 2).
  final k = 2 * math.tan(rad(fov) / 2);
  final byWidth = w / (k * aspect), byHeight = h / k;
  final distance = fit == ScreenFit.fill
      ? math.min(byWidth, byHeight)
      : math.max(byWidth, byHeight);
  // The aim is the phone's centre as the glass sits at z 0: a phone moved
  // toward the viewer is that much nearer along the way the camera looks.
  final along = -z * u * normal.z;
  return (
    yaw: yaw * 180 / math.pi,
    pitch: pitch * 180 / math.pi,
    distance: distance + along,
    // The aim is in world units, world y up; the phone's y is down.
    targetX: x * u,
    targetY: -y * u,
  );
}
