import 'package:flutter/material.dart';

import 'reel.dart';

/// The app's ink, drawn the same in every launch.
///
/// Material's sparkle ink ([InkSparkle.splashFactory], which an app may set
/// in its theme) seeds each splash's turbulence from a random number
/// outside a debug build, so a tap's sparkle came out a level or two
/// different from one render to the next, and `repeat` flagged the frames
/// after every tap. Inside the host's wrap, under the app's own theme, a
/// theme that uses it is given [InkSparkle.constantTurbulenceSeedSplashFactory]
/// instead: the same sparkle, from a fixed seed. Any other ink is left as
/// the app draws it.
class SteadyInk extends StatelessWidget {
  /// The app's screen, or a part of it, with its ink made steady.
  const SteadyInk({super.key, required this.child});

  /// What is drawn.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!identical(theme.splashFactory, InkSparkle.splashFactory)) {
      return child;
    }
    return Theme(
      data: theme.copyWith(
        splashFactory: InkSparkle.constantTurbulenceSeedSplashFactory,
      ),
      child: child,
    );
  }
}

/// [host]'s wrap round [child], its ink made steady ([SteadyInk]): how
/// every screen and part a reel draws is put in the app.
Widget steadyWrap(ReelHost host, Widget child) =>
    host.wrap(SteadyInk(child: child));
