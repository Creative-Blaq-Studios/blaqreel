/// The last card of a look that paints its own world behind the logo.
library;

import 'package:flutter/widgets.dart';

import '../camera.dart';
import '../layer.dart';
import '../motion.dart';
import '../scene.dart';
import '../time.dart';
import '../words.dart';
import 'look.dart';

/// A look's last card, set as Dark Glow sets its own: the logo sharpening
/// out of a blur (from [blur], a sigma), its line coming letter by letter
/// and its address fading up under it, the camera drifting from [zoomFrom]
/// to [zoomTo]. [art] paints the look's world behind them all, on the
/// card's own clock.
Scene artEndCard(
  LookEndCard c, {
  List<FrameArt> art = const [],
  double blur = 10,
  double zoomFrom = 0.96,
  double zoomTo = 1.02,
}) {
  final l = c.length;
  final stage = c.format.logical;
  final wide = !c.format.isTall;
  final logo = c.logo;
  final tk = c.look.tokens;
  return Scene(
    name: 'end',
    length: l,
    camera: Camera.tracks(zoom: Track.from(zoomFrom).to(l, zoomTo)),
    art: art,
    layers: [
      if (logo != null)
        Layer.timed(
          logo,
          size: c.logoSize * c.logoScale,
          position: Offset(
            stage.width * c.logoOffset.dx,
            stage.height * (c.logoOffset.dy - 0.05 - c.lift),
          ),
          motion: Motion(
            blur: Track.from(blur).to(900.ms, 0, Ease.out),
            opacity: Track.from(0).to(700.ms, 1, Ease.out),
          ),
        ),
    ],
    words: [
      if (c.line != null)
        Words(
          c.line!,
          at: 600.ms,
          reveal: Reveal.letters,
          stagger: 30.ms,
          align: Alignment(0, wide ? 0.3 : 0.28),
          textAlign: TextAlign.center,
          maxWidth: 0.9,
          offset: Offset(0, -c.lift),
          accent: tk.accent,
          style: c.look.type.line(c.brand, wide ? 30 : 28, tk.ink),
        ),
      if (c.url != null)
        Words(
          c.url!,
          at: 900.ms,
          reveal: Reveal.fade,
          align: Alignment(0, wide ? 0.5 : 0.42),
          textAlign: TextAlign.center,
          style: c.brand.small(16, tk.accent, weight: 600),
        ),
    ],
  );
}
