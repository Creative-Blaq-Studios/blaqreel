import 'package:flutter/widgets.dart';

import '../media.dart';
import '../time.dart';

/// A recording of the real app played inside a phone's screen, for a
/// while: a device clip on its word (see `docs/narration.md` → Device clips).
///
/// It is drawn in the screen itself, so it is masked to the screen's
/// corners, moves with the phone and the camera, and lies under the
/// fingertips and spotlights, and under the reel's own status bar: the
/// recording's bar was filled in when it was cut (`statusBand`).
class ScreenClip {
  /// The folder of frames.
  final String frames;

  /// The frames' rate as recorded.
  final double fps;

  /// When it starts, on the scene's clock.
  final Duration at;

  /// When it stops; it holds its last frame until then if its frames run
  /// out first.
  final Duration until;

  /// How far into the recording it starts, in seconds.
  final double from;

  /// How fast it plays: 1 as recorded, 1.25 a quarter faster.
  final double speed;

  /// How it fills the screen: [BoxFit.cover] (edge to edge, cropping a
  /// recording of another shape) or [BoxFit.contain] (the whole recording,
  /// on [backing]).
  final BoxFit fit;

  /// What shows round a contained recording.
  final Color backing;

  /// How long it fades in and out over the drawn screen: two frames, so
  /// the drawn screen and the recording never show through each other.
  final Duration fade;

  /// A clip in a screen.
  const ScreenClip({
    required this.frames,
    required this.at,
    required this.until,
    this.fps = 30,
    this.from = 0,
    this.speed = 1,
    this.fit = BoxFit.cover,
    this.backing = const Color(0xFF000000),
    this.fade = const Duration(milliseconds: 66),
  });

  /// The frame shown [t] after it started.
  String pathAt(Duration t) => Media(
    frames: frames,
    fps: fps * speed,
    loop: false,
  ).pathAt(t + Duration(microseconds: (from / speed * 1e6).round()));

  /// It drawn at [t] on its scene's clock, filling a screen; null outside
  /// its time.
  Widget? drawn(Duration t) {
    if (t < at || t > until) return null;
    final local = t - at;
    final fadeIn = fade == Duration.zero
        ? 1.0
        : progress(local, Duration.zero, fade, curve: Ease.out);
    final fadeOut = fade == Duration.zero
        ? 0.0
        : progress(t, until - fade, until, curve: Ease.leave);
    final image = ReelImage(pathAt(local), fit: fit);
    return Positioned.fill(
      child: IgnorePointer(
        child: Opacity(
          opacity: (fadeIn * (1 - fadeOut)).clamp(0, 1),
          child: fit == BoxFit.cover
              ? image
              : ColoredBox(color: backing, child: image),
        ),
      ),
    );
  }
}
