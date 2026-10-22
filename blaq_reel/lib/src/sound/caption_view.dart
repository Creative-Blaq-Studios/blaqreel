// A caption on the frame (step 5): the phrase being said, in the app's
// body type, on a dark pill near the foot of the frame, the word being
// said lit. Drawn flat (no camera), so it repeats to the byte.
import 'package:flutter/widgets.dart';

import '../reel_type.dart';
import 'captions.dart';

/// How captions look.
class CaptionLook {
  /// A look.
  const CaptionLook({
    this.size = 21,
    this.weight = 700,
    this.ink = const Color(0xFFFFFFFF),
    this.lit = const Color(0xFFFFD97A),
    this.pill = const Color(0xD9111114),
    this.fromFoot = 150,
  });

  /// The words' size, in the frame's points (the frame is 540 wide).
  final double size;

  /// Their weight.
  final int weight;

  /// The words' colour, and the colour of the word being said.
  final Color ink, lit;

  /// The pill behind them.
  final Color pill;

  /// How far the caption's middle sits above the frame's foot, in points:
  /// clear of the controls platforms draw over the bottom of a video.
  final double fromFoot;
}

/// [now]'s phrase on a [frame] centred in [box].
class CaptionOnFrame extends StatelessWidget {
  /// A caption.
  const CaptionOnFrame({
    super.key,
    required this.now,
    required this.frame,
    required this.box,
    this.type,
    this.look = const CaptionLook(),
  });

  /// What shows.
  final CaptionNow now;

  /// The frame's size, in points.
  final Size frame;

  /// The room the frame is centred in.
  final Size box;

  /// The app's type (its body face sets the words).
  final ReelType? type;

  /// How it looks.
  final CaptionLook look;

  @override
  Widget build(BuildContext context) {
    final face = (type ?? ReelType.bundled).face('body');
    TextStyle style(Color c) =>
        face.style(size: look.size, weight: look.weight, color: c);
    final words = now.phrase.words;
    final top = (box.height - frame.height) / 2 + frame.height - look.fromFoot;
    final left = (box.width - frame.width) / 2;
    return Positioned(
      left: left + 28,
      width: frame.width - 56,
      top: top - 40,
      height: 80,
      child: IgnorePointer(
        child: Opacity(
          opacity: now.opacity,
          child: Center(
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: look.pill,
                shape: RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 9,
                ),
                child: Text.rich(
                  TextSpan(
                    children: [
                      for (var i = 0; i < words.length; i++)
                        TextSpan(
                          text: i == 0 ? words[i].word : ' ${words[i].word}',
                          style: style(i == now.lit ? look.lit : look.ink),
                        ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
