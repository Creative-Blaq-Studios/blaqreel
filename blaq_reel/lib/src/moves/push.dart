import 'package:flutter/widgets.dart';

/// The soft shadow a screen casts on the one beneath as it pushes in from
/// the right, the way a phone's navigation push draws it: a dark band that
/// fades out to the left of its leading edge.
///
/// [ReelStageState] draws it just left of every slid screen (see
/// `Layer.screen(slide:)`); once the screen has arrived it sits outside the
/// device's corners and is clipped away.
class PushShadow extends StatelessWidget {
  /// How wide the shadow reaches, in the screen's units.
  static const width = 28.0;

  /// How dark it is at the edge.
  final double strength;

  /// A shadow.
  const PushShadow({super.key, this.strength = 0.24});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [
          const Color(0x00000000),
          const Color(0xFF000000).withValues(alpha: strength * 0.35),
          const Color(0xFF000000).withValues(alpha: strength),
        ],
        stops: const [0, 0.7, 1],
      ),
    ),
  );
}
