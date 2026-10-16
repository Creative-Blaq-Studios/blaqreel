import 'package:flutter/widgets.dart';

import '../layer.dart';

/// Something drawn over a screen for a while, on its part or beside it: a
/// figure counting up ([CountUp]), a pill popping in ([PillPop]).
///
/// The stage finds [where] in the screen (or reads [box]), and when the
/// move [readsScreen], what is under it: the colour behind the part and the
/// type its text is set in. It then calls [paint] each frame from [at] on.
abstract class ScreenMove {
  /// A move.
  const ScreenMove();

  /// The part it is drawn on or beside, found in the screen; null when
  /// [box] is used.
  Pick? get where;

  /// A box `left, top, width, height`, or a point (no width or height), in
  /// fractions of the screen: for screens with nothing to name there.
  Rect? get box;

  /// When it starts, on the scene's clock.
  Duration get at;

  /// When it has gone; null keeps it.
  Duration? get until;

  /// Whether it is drawn over the spotlights' dim (a callout), rather than
  /// on the screen under it (a change to the screen itself).
  bool get overDim;

  /// Whether it needs what is under its part: the colour behind it and the
  /// type of the text in it.
  bool get readsScreen => false;

  /// Draws it at [t] over a screen of [screen] size, its part at [target].
  void paint(Canvas canvas, Size screen, Duration t, MoveTarget target);
}

/// Where a [ScreenMove]'s part is in its screen, in the screen's own units,
/// and, when the move reads the screen, what is under it.
class MoveTarget {
  /// The part, or the box; a point has no width or height.
  final Rect rect;

  /// The colour the screen paints behind the part; null when none was found.
  final Color? ground;

  /// The style of the text in the part, as set; null when none was found.
  final TextStyle? style;

  /// Where that text sits.
  final Rect? textRect;

  /// How that text is aligned.
  final TextAlign align;

  /// A target.
  const MoveTarget(
    this.rect, {
    this.ground,
    this.style,
    this.textRect,
    this.align = TextAlign.start,
  });

  /// This target at [rect], keeping what was read under it.
  MoveTarget at(Rect rect) => MoveTarget(
    rect,
    ground: ground,
    style: style,
    textRect: textRect?.shift(rect.topLeft - this.rect.topLeft),
    align: align,
  );
}
