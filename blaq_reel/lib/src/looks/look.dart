/// A look, as the engine draws it: everything a narrated reel's look
/// decides, as data and painters. `narrated.dart` reads these and nothing
/// else about a look, so a new look is a new file, not a new branch there.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../backdrop.dart';
import '../format.dart';
import '../packs/brand.dart';
import '../scene.dart';
import 'catalogue.dart';
import 'mix.dart';

export 'catalogue.dart';
export 'mix.dart';

/// [b] saying whether it is [light], so words on it go dark or light: for
/// a pack's ground that leaves it to the pack.
Backdrop withLight(Backdrop b, bool light) => Backdrop(
  top: b.top,
  bottom: b.bottom,
  glows: b.glows,
  vignette: b.vignette,
  floor: b.floor,
  motion: b.motion,
  light: light,
  image: b.image,
  imageDim: b.imageDim,
);

/// The brand's ink or paper, whichever reads better on [bg]: for the words
/// on an accent pill or card.
Color readableOn(Color bg, Brand brand) {
  double contrast(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
  }

  return contrast(brand.ink, bg) >= contrast(brand.paper, bg)
      ? brand.ink
      : brand.paper;
}

/// What a look's builder is given besides the brand: the frame, and the
/// spec's own `ground` when this look is the reel's.
class LookContext {
  /// The frame being drawn.
  final Format format;

  /// The spec's own ground, set over the reel's look; null for none.
  final Backdrop? ground;

  /// A context.
  const LookContext({required this.format, this.ground});

  /// Whether the frame is taller than it is wide (9:16, 4:5).
  bool get tall => format.isTall;
}

/// A look's colours: what the reel sits on, and what reads on it.
class LookTokens {
  /// What the reel sits on.
  final Backdrop ground;

  /// The type, the phone's body unless the device says, the dim of a focus.
  final Color ink;

  /// Anchors' marks, the step label, the typing caret.
  final Color accent;

  /// A second colour, for props and the step label's box.
  final Color secondary;

  /// Behind the spoken line on a plate, and behind cards.
  final Color plate;

  /// The box typed words appear in, and their colour.
  final Color typeBox, typeInk;

  /// The band under anchor words; null is [accent].
  final Color? marker;

  /// The ink of words on a pill or card in [accent]; null is [ink].
  final Color? onAccent;

  /// How much the plate frosts what is behind it (a blur sigma, 0 none),
  /// and how round its corners are (a fraction of the type's size).
  final double plateBlur, plateRadius;

  /// Colours.
  const LookTokens({
    required this.ground,
    required this.ink,
    required this.accent,
    required this.secondary,
    required this.plate,
    required this.typeBox,
    required this.typeInk,
    this.marker,
    this.onAccent,
    this.plateBlur = 0,
    this.plateRadius = 0,
  });

  /// Whether the type is dark on a light ground.
  bool get light => ground.light ?? true;

  /// These colours with some changed.
  LookTokens copyWith({
    Backdrop? ground,
    Color? ink,
    Color? accent,
    Color? secondary,
    Color? plate,
    Color? typeBox,
    Color? typeInk,
  }) => LookTokens(
    ground: ground ?? this.ground,
    ink: ink ?? this.ink,
    accent: accent ?? this.accent,
    secondary: secondary ?? this.secondary,
    plate: plate ?? this.plate,
    typeBox: typeBox ?? this.typeBox,
    typeInk: typeInk ?? this.typeInk,
    marker: marker,
    onAccent: onAccent,
    plateBlur: plateBlur,
    plateRadius: plateRadius,
  );
}

/// A number for each frame shape: 16:9, 9:16, 1:1 and 4:5.
class LookSizes {
  /// For each shape.
  final double wide, vertical, square, portrait;

  /// Sizes.
  const LookSizes({
    this.wide = 1,
    this.vertical = 1,
    this.square = 1,
    this.portrait = 1,
  });

  /// The same for every shape.
  const LookSizes.all(double v)
    : wide = v,
      vertical = v,
      square = v,
      portrait = v;

  /// The one for [format].
  double of(Format format) {
    final s = format.logical, a = s.height / s.width;
    if (a > 1.5) return vertical;
    if (a > 1.1) return portrait;
    if (a > 0.8) return square;
    return wide;
  }
}

/// Where the spoken line sits when a look puts it somewhere other than its
/// caption move does (Clean Studio's: beside the phone a third of the way
/// down in wide frames, on a plate at the foot in tall ones; a pill's: under
/// the phone).
class LookPlace {
  /// Where it sits in the frame's safe area; null keeps the caption move's
  /// own.
  final Alignment? align;

  /// How far it is moved, as fractions of the frame: from [align] when that
  /// is given, else from where the caption move puts it.
  final Offset offset;

  /// How wide it runs, as a fraction of the safe area's width; null keeps
  /// the layout's.
  final double? width;

  /// Whether it sits on a plate; null keeps the layout's (a plate in tall
  /// frames).
  final bool? plate;

  /// How its rows line up.
  final TextAlign textAlign;

  /// A place.
  const LookPlace({
    this.align,
    this.offset = Offset.zero,
    this.width,
    this.plate,
    this.textAlign = TextAlign.left,
  });
}

/// A look's type: its faces, weight, case, tracking and sizes.
class LookType {
  /// The display face; null uses the brand's.
  final String? display;

  /// The text face (the step label); null uses the brand's.
  final String? text;

  /// The spoken line's weight, 100 to 900.
  final double weight;

  /// Set in capitals.
  final bool upper;

  /// Letter spacing, in ems.
  final double tracking;

  /// Line height.
  final double height;

  /// The spoken line's size, against the frame's own (1 as Clean Studio).
  final LookSizes size;

  /// The step label's weight.
  final double labelWeight;

  /// Whether a step label is shown above the line.
  final bool label;

  /// A soft glow behind the type, in this colour; null for none.
  final Color? glow;

  /// Where the spoken line sits, when not where the layout puts it.
  final LookPlace? place;

  /// A look's type.
  const LookType({
    this.display,
    this.text,
    this.weight = 700,
    this.upper = false,
    this.tracking = -0.01,
    this.height = 1.13,
    this.size = const LookSizes(),
    this.labelWeight = 700,
    this.label = true,
    this.glow,
    this.place,
  });

  /// The spoken line's style at [size] in [color], from [brand]'s faces
  /// unless this type has its own.
  TextStyle line(Brand brand, double size, Color color) {
    final w = weight.round();
    return brand
        .words(size, color, tracking: tracking)
        .copyWith(
          fontFamily: display ?? brand.display,
          fontWeight: FontWeight.values[(w ~/ 100 - 1).clamp(0, 8)],
          fontVariations: [FontVariation('wght', weight)],
          height: height,
          shadows: glow == null
              ? null
              : [Shadow(color: glow!, blurRadius: size * 0.6)],
        );
  }

  /// The step label's style at [size] in [color].
  TextStyle small(Brand brand, double size, Color color) => brand
      .small(size, color, weight: labelWeight)
      .copyWith(
        fontFamily: text ?? brand.text,
        letterSpacing: size * 0.14,
        height: 1,
      );

  /// [s] as this type sets it.
  String cased(String s) => upper ? s.toUpperCase() : s;
}

/// The phone: its body, shadow, size and pose, and how the pose drifts.
class LookDevice {
  /// The body's colour; null is the look's ink.
  final Color? body;

  /// How strong its shadow on the ground is, 1 as Clean Studio, 0 none.
  final double shadow;

  /// A glow round its edges in this colour, as Dark Glow's; null none.
  final Color? glow;

  /// Its size, against the frame's own (1 as Clean Studio).
  final double scale;

  /// Its pose in degrees: lean (top away), swing (right away), spin.
  final double tilt, turn, roll;

  /// How far it sways about that pose, in degrees, and seconds per sway.
  final double sway, period;

  /// Where its centre sits in the frame, as fractions of it (0.5, 0.5 is the
  /// middle); null keeps the layout's: right of centre in wide frames, high
  /// in tall ones.
  final Offset? at;

  /// The phone.
  const LookDevice({
    this.body,
    this.shadow = 1,
    this.glow,
    this.scale = 1,
    this.at,
    this.tilt = 0,
    this.turn = 0,
    this.roll = 0,
    this.sway = 0,
    this.period = 9,
  });
}

/// The camera's habits: how it drifts, how far it closes in on an action,
/// and how much it blurs what is out of focus.
class LookCamera {
  /// The zoom it drifts from and to over the reel, against the frame's
  /// (Clean Studio's drift: 0.995 to 1.015).
  final double driftFrom, driftTo;

  /// How far a focus closes in (×1.55) and a lift (×1.28).
  final double focusZoom, liftZoom;

  /// How high a lifted part rises toward the camera, in world units.
  final double liftHeight;

  /// How dark the rest goes under a focus, 0 to 1.
  final double dim;

  /// The colour the rest of the screen goes under a focus, a lift or a tip's
  /// spotlight; null is the look's ink (a pale wash in a dark look).
  final Color? scrim;

  /// Depth blur: how soft things go outside the sharp band (0 none), and
  /// the band's half-depth. A close look's screen softens under a lift.
  final double aperture, depth;

  /// A camera.
  const LookCamera({
    this.driftFrom = 0.995,
    this.driftTo = 1.015,
    this.focusZoom = 1.55,
    this.liftZoom = 1.28,
    this.liftHeight = 60,
    this.dim = 0.26,
    this.scrim,
    this.aperture = 0,
    this.depth = 0,
  });
}

/// A control a line names: an anchor whose words make something happen on
/// the screen (a tap, a focus, a lift, typing, a tip), as a look's props
/// see it.
class LookControl {
  /// The anchor's words, as written between the brackets.
  final String label;

  /// When they are said, on the reel's clock.
  final double s, e;

  /// A control.
  const LookControl(this.label, this.s, this.e);
}

/// One line of a narrated script as a look's props see it: when it is on
/// screen, what it says, the step it belongs to and the controls it names.
/// Every time is in seconds on the reel's clock.
class LookLine {
  /// Its place in the script.
  final int i;

  /// When it comes on screen and when the next takes its place.
  final double s, e;

  /// When its first word is said.
  final double said;

  /// What it says, without brackets.
  final String text;

  /// The number of the chapter it belongs to, from 1; 0 for the lines
  /// before the first chapter.
  final int step;

  /// That chapter's name; null when there is none.
  final String? chapter;

  /// Whether a chapter starts with this line.
  final bool opens;

  /// The controls it names, in the order they are said.
  final List<LookControl> controls;

  /// When its first tap or typing begins (a fingertip shows 0.45 s before
  /// it); null when it has none.
  final double? tap;

  /// A line.
  const LookLine({
    required this.i,
    required this.s,
    required this.e,
    required this.said,
    required this.text,
    this.step = 0,
    this.chapter,
    this.opens = false,
    this.controls = const [],
    this.tap,
  });
}

/// What a look's props painter is told about the frame it paints.
class LookFrame {
  /// The look whose props these are.
  final Look look;

  /// Seconds on the reel's clock.
  final double t;

  /// How present the look is, 0 to 1: props fade in and out with it.
  final double strength;

  /// Where the phone is in the frame, at rest.
  final Rect phone;

  /// The script's lines, for props that draw what is said (a step card, a
  /// title card): empty when the reel has none.
  final List<LookLine> lines;

  /// A frame.
  const LookFrame({
    required this.look,
    required this.t,
    required this.strength,
    required this.phone,
    this.lines = const [],
  });

  /// The line on screen at [t]: the last whose turn has come, so before the
  /// first and after the last it is the nearest; null when [lines] is empty.
  LookLine? get line {
    LookLine? at;
    for (final l in lines) {
      if (l.s <= t + 1e-6) at = l;
    }
    return at ?? (lines.isEmpty ? null : lines.first);
  }

  /// How many chapters the script has.
  int get steps => lines.fold(0, (n, l) => math.max(n, l.step));
}

/// Paints a look's props onto the whole frame.
typedef LookPainter = void Function(Canvas canvas, Size stage, LookFrame frame);

/// A look's signature elements, painted flat in the frame: [behind] the
/// phone (rings, blobs, shapes, panels) and in [front] of it (under the
/// words). Fades with the look when it changes.
class LookProps {
  /// Painted behind the phone.
  final LookPainter? behind;

  /// Painted over the phone, under the words.
  final LookPainter? front;

  /// Props.
  const LookProps({this.behind, this.front});

  /// No props.
  static const none = LookProps();

  /// Whether there is anything to paint.
  bool get isEmpty => behind == null && front == null;
}

/// What an end card is drawn from: the look, the spec's card, and the
/// reel's screens.
class LookEndCard {
  /// The end card's look.
  final Look look;

  /// The app's colours and faces.
  final Brand brand;

  /// The frame.
  final Format format;

  /// The logo, built from the card's clock; null for none.
  final Widget Function(Duration t)? logo;

  /// The logo's box.
  final Size logoSize;

  /// The logo's size, 1 as drawn, and where it is moved to (fractions of
  /// the frame).
  final double logoScale;

  /// See [logoScale].
  final Offset logoOffset;

  /// A line under the logo, an address under that.
  final String? line, url;

  /// How long the card holds.
  final Duration length;

  /// The reel's screens, for a card that fans them.
  final List<Widget> screens;

  /// Drawn over the top of each screen.
  final Widget? statusBar;

  /// The card's own scene as another look (Glass Layers) would draw it,
  /// for looks that use that card.
  final Scene Function() glass;

  /// A card.
  const LookEndCard({
    required this.look,
    required this.brand,
    required this.format,
    required this.logo,
    required this.logoSize,
    required this.line,
    required this.url,
    required this.length,
    required this.screens,
    required this.glass,
    this.logoScale = 1,
    this.logoOffset = Offset.zero,
    this.statusBar,
  });
}

/// Draws a look's end card as a scene. The plan's chime plays as it comes,
/// so a card's scene carries no cues of its own.
typedef LookEnd = Scene Function(LookEndCard card);

/// Glass Layers' end card: the logo over the reel's screens fanned in
/// depth, its line and address rising under it.
Scene glassEndCard(LookEndCard card) => card.glass();

/// One look: its colours, type, device, camera, moves, props and end card.
/// Built by the look's builder for a brand and a frame; see
/// `lookRegistry`.
class Look {
  /// Its entry: id, name, moves by default.
  final LookInfo info;

  /// Its colours.
  final LookTokens tokens;

  /// Its type.
  final LookType type;

  /// The phone.
  final LookDevice device;

  /// The camera's habits.
  final LookCamera camera;

  /// What it does: hand, focus, reveal, transition, captions.
  final LookMoves moves;

  /// Its signature elements.
  final LookProps props;

  /// Its end card.
  final LookEnd end;

  /// A look; its [moves] are its entry's unless given.
  Look({
    required this.info,
    required this.tokens,
    this.type = const LookType(),
    this.device = const LookDevice(),
    this.camera = const LookCamera(),
    LookMoves? moves,
    this.props = LookProps.none,
    this.end = glassEndCard,
  }) : moves = moves ?? info.moves;

  /// Its id.
  String get id => info.id;

  /// Whether its type is dark on a light ground.
  bool get light => tokens.light;

  /// This look with some parts changed.
  Look copyWith({
    LookTokens? tokens,
    LookType? type,
    LookDevice? device,
    LookCamera? camera,
    LookMoves? moves,
    LookProps? props,
    LookEnd? end,
  }) => Look(
    info: info,
    tokens: tokens ?? this.tokens,
    type: type ?? this.type,
    device: device ?? this.device,
    camera: camera ?? this.camera,
    moves: moves ?? this.moves,
    props: props ?? this.props,
    end: end ?? this.end,
  );

  /// This look with [slot] (one of `lookSlots`) taken from [from].
  Look borrow(String slot, Look from) {
    LookMoves moved({
      HandMove? hand,
      FocusMove? focus,
      RevealMove? reveal,
      TransitionMove? transition,
      CaptionMove? captions,
      bool? tips,
    }) => LookMoves(
      hand: hand ?? moves.hand,
      focus: focus ?? moves.focus,
      reveal: reveal ?? moves.reveal,
      transition: transition ?? moves.transition,
      captions: captions ?? moves.captions,
      tips: tips ?? moves.tips,
    );
    return switch (slot) {
      'camera' => copyWith(camera: from.camera),
      'reveal' => copyWith(moves: moved(reveal: from.moves.reveal)),
      'transition' => copyWith(moves: moved(transition: from.moves.transition)),
      'focus' => copyWith(moves: moved(focus: from.moves.focus)),
      'hand' => copyWith(
        moves: moved(hand: from.moves.hand, tips: from.moves.tips),
      ),
      'captions' => copyWith(moves: moved(captions: from.moves.captions)),
      'ground' => copyWith(tokens: from.tokens, props: from.props),
      'type' => copyWith(type: from.type),
      'device' => copyWith(device: from.device),
      _ => throw ArgumentError.value(slot, 'slot', 'not one of $lookSlots'),
    };
  }

  /// This look on [ground] (a spec's own): the ground replaced, and the
  /// type and plate turned to read on it when it says whether it is light.
  Look onGround(Backdrop ground, Brand brand) {
    const white = Color(0xFFFFFFFF), black = Color(0xFF000000);
    Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
    final light = ground.light;
    if (light == null) return copyWith(tokens: tokens.copyWith(ground: ground));
    return copyWith(
      tokens: tokens.copyWith(
        ground: ground,
        ink: light ? brand.ink : brand.paper,
        plate: light
            ? mix(brand.paper, white, 0.6).withValues(alpha: 0.94)
            : mix(brand.ink, black, 0.2).withValues(alpha: 0.9),
      ),
    );
  }
}
