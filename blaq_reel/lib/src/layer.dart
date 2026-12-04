import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

import 'clips/screen_clip.dart';
import 'motion.dart';
import 'moves/cursor.dart';
import 'moves/move.dart';
import 'time.dart';

/// Whether a widget whose type prints as [drawn] is the type a film calls
/// [name].
///
/// The same name everywhere but in a browser build. There the compiler
/// tells two classes of one name (in different libraries) apart with a
/// number after it, `BudgetRow` and `BudgetRow0`, and which gets the number
/// is its choice. Both answer to `BudgetRow` there, as both do in every
/// other build, so a part named from the app's code is found in a browser
/// too.
bool isTypeNamed(String drawn, String name, {bool web = kIsWeb}) {
  if (drawn == name) return true;
  if (!web || drawn.length == name.length || !drawn.startsWith(name)) {
    return false;
  }
  for (var i = name.length; i < drawn.length; i++) {
    final c = drawn.codeUnitAt(i);
    if (c < 0x30 || c > 0x39) return false;
  }
  return true;
}

/// Picks a widget in a screen as drawn.
///
/// ```dart
/// Pick((w) => w is WalletSummaryCard && w.members.isNotEmpty)
/// Pick.type<SayItTranscript>()
/// Pick.typeName('_Answer')              // a private widget
/// Pick.text('Done')                     // a Text or RichText
/// Pick.type<AppCard>().containing(Pick.text('Total'))
/// Pick.type<SayItRow>().nth(1)
/// ```
///
/// Without [inner], the first match in the tree wins (or the [index]th).
/// With it, the innermost match that has [inner] somewhere inside it wins:
/// the card around a label, not the page around the card.
class Pick {
  /// Whether a widget matches.
  final bool Function(Widget widget) test;

  /// Something the match must contain.
  final Pick? inner;

  /// Which match, counting from 0 in tree order.
  final int index;

  /// A pick by any test.
  const Pick(this.test, {this.inner, this.index = 0});

  /// Widgets of type [T].
  static Pick type<T>() => Pick((w) => w is T);

  /// Widgets whose type is called [name], private ones included.
  static Pick typeName(String name) =>
      Pick((w) => isTypeNamed(w.runtimeType.toString(), name));

  /// Text that is [text], or contains it with [contains], ignoring case
  /// with [anyCase].
  static Pick text(String text, {bool contains = false, bool anyCase = false}) {
    bool same(String s) {
      final a = anyCase ? s.toLowerCase() : s;
      final b = anyCase ? text.toLowerCase() : text;
      return contains ? a.contains(b) : a == b;
    }

    return Pick(
      (w) =>
          (w is Text && same(w.data ?? w.textSpan?.toPlainText() ?? '')) ||
          (w is RichText && same(w.text.toPlainText())),
    );
  }

  /// The widget with [key].
  static Pick key(Key key) => Pick((w) => w.key == key);

  /// What the app names [label] for accessibility: a `Semantics` with that
  /// label. A button drawn as an icon has no text, but it has this.
  static Pick label(String label) =>
      Pick((w) => w is Semantics && w.properties.label == label);

  /// This pick, but only matches with [inner] inside them; the innermost
  /// wins.
  Pick containing(Pick inner) => Pick(test, inner: inner, index: index);

  /// This pick's [n]th match, from 0.
  Pick nth(int n) => Pick(test, inner: inner, index: n);
}

/// A phone's screen: its size in logical units, its corner radius, and what
/// its system bars cover.
class Device {
  /// The screen, in logical units.
  final Size size;

  /// The screen's corner radius.
  final double radius;

  /// What the status bar and home indicator cover.
  final EdgeInsets padding;

  /// Whether it is drawn as a phone: a shadow, corners, an edge. A piece of
  /// the app shown on its own has none ([Device.bare]).
  final bool frame;

  /// Whether a framed device casts its own shadow. Off where something
  /// else draws the phone's body and shadow once for several screens that
  /// take turns in it (a narrated reel's screens pushing in).
  final bool shadow;

  /// Whether a framed device has its thin lit edge. Off for a screen that
  /// fills the frame.
  final bool edge;

  /// The bezel round the screen, in the screen's units: the phone's body
  /// is the screen grown by this on every side, in 2D and in 3D alike.
  final double bezel;

  /// A device.
  const Device(
    this.size, {
    required this.radius,
    required this.padding,
    this.frame = true,
    this.shadow = true,
    this.edge = true,
    this.bezel = 12,
  });

  /// The phone's body: the screen and its bezel.
  Size get bodySize => Size(size.width + 2 * bezel, size.height + 2 * bezel);

  /// The body's corner radius: the screen's, grown by the bezel.
  double get bodyRadius => radius + bezel;

  /// The one description of this phone every renderer builds from: the
  /// screen a capture is drawn at (its size, insets and pixel ratio), its
  /// corners and the bezel round it. The catalogue writes it beside its
  /// pictures, so a 3D phone is the reel's phone and a picture that does not
  /// fit it is caught.
  Map<String, Object?> toJson() => {
    'width': size.width,
    'height': size.height,
    'radius': radius,
    'bezel': bezel,
    'padding': {'top': padding.top, 'bottom': padding.bottom},
    'pixelRatio': media.devicePixelRatio,
  };

  /// This device without its own shadow.
  Device get unshadowed => Device(
    size,
    radius: radius,
    padding: padding,
    frame: frame,
    shadow: false,
    edge: edge,
    bezel: bezel,
  );

  /// This device with its corners [radius] and its edge line as [edge] says.
  Device shaped({double? radius, bool? edge}) => Device(
    size,
    radius: radius ?? this.radius,
    padding: padding,
    frame: frame,
    shadow: shadow,
    edge: edge ?? this.edge,
    bezel: bezel,
  );

  /// No phone at all: a box of [size] that a piece of the app — a button, a
  /// card, a spinner — is laid out in, drawn on the ground as it is.
  const Device.bare(Size size)
    : this(size, radius: 0, padding: EdgeInsets.zero, frame: false, bezel: 0);

  /// A 6.1-inch iPhone with a Dynamic Island: 393×852.
  static const iphone = Device(
    Size(393, 852),
    radius: 55,
    padding: EdgeInsets.only(top: 59, bottom: 34),
  );

  /// What a screen drawn on this device reads from [MediaQuery].
  MediaQueryData get media => MediaQueryData(
    size: size,
    devicePixelRatio: 3,
    padding: padding,
    viewPadding: padding,
    textScaler: TextScaler.noScaling,
  );
}

/// Thickness for a layer, so it reads as a slab of glass when it turns:
/// [slices] copies of its outline, [depth] units deep behind it, in [color].
class Glass {
  /// How thick, in world units.
  final double depth;

  /// The edge's colour.
  final Color color;

  /// How many outlines draw the edge. More is smoother and slower.
  final int slices;

  /// A slab.
  const Glass({
    this.depth = 10,
    this.color = const Color(0x55FFFFFF),
    this.slices = 5,
  });
}

/// Any widget, placed in 3D: centred at [position] in the world, then moved
/// by its [motion].
///
/// A layer made with [Layer.screen] is one of the app's real screens: the
/// reel's host wraps it in the app's theme, fonts and demo data, it is drawn
/// at [Device.size] and clipped to the device's corners, and it can be acted
/// on — parts of it [lifts] off, a finger [taps] it, it [scrolls], text is
/// [typing] into it.
class Layer {
  /// The widget.
  final Widget child;

  /// The box it is laid out in.
  final Size size;

  /// Its centre, in world units from the world's centre.
  final Offset position;

  /// How it moves over its scene's time.
  final Motion motion;

  /// The device, for a screen; null for any other widget.
  final Device? device;

  /// Parts of the screen that leave it as layers of their own.
  final List<Lift> lifts;

  /// Fingers touching the screen.
  final List<Tap> taps;

  /// Scrolling the screen's scrollables.
  final List<Scroll> scrolls;

  /// Text typed into the screen's fields.
  final List<TypeText> typing;

  /// The camera closing in on parts of the screen, the rest dimmed.
  final List<Spotlight> spotlights;

  /// Words drawn into boxes over the screen as they are said.
  final List<TypeBox> boxes;

  /// Drawn over the screen for a while: figures counting, pills popping.
  final List<ScreenMove> moves;

  /// Recordings of the real app played in the screen for a while, over
  /// the app and its status bar (device clips).
  final List<ScreenClip> clips;

  /// What the app hears while this screen shows: words fed into one of the
  /// app's own seams on the reel's clock (see [Hearing]).
  final List<Hearing> hearing;

  /// A desktop pointer for the screen's taps and typing, in place of the
  /// fingertip; null for the fingertip.
  final Pointer? pointer;

  /// Moves the app across inside its device, as a fraction of the screen's
  /// width, over the scene's time: a push from one screen to the next while
  /// the phone stays put. Null keeps it still.
  final Track? slide;

  /// Drawn over the top of a screen, under its corners: the status bar.
  final Widget? statusBar;

  /// Stays on its course through the transition out of its scene instead of
  /// leaving with the rest of it.
  final bool carry;

  /// Thickness, so it reads as a slab when it turns.
  final Glass? glass;

  /// Corner radius, for its glass edge and shadow.
  final double radius;

  /// Builds the widget afresh for each moment of its scene, for widgets
  /// that animate by a value — a logo assembling, a number counting up.
  final Widget Function(Duration t)? builder;

  /// Stays out of the camera's depth of field: blurred only by its own
  /// motion. For set pieces — a floor, a frame — that should stay crisp.
  final bool ignoreFocus;

  /// A name the studio finds it by in a frame (`open.logo`): see
  /// [ReelMark]. Null for none.
  final String? mark;

  /// A widget in 3D.
  Layer(
    this.child, {
    required this.size,
    this.position = Offset.zero,
    Motion? motion,
    this.carry = false,
    this.glass,
    this.radius = 0,
    this.ignoreFocus = false,
    this.mark,
  }) : motion = motion ?? Motion(),
       builder = null,
       device = null,
       lifts = const [],
       taps = const [],
       scrolls = const [],
       typing = const [],
       spotlights = const [],
       boxes = const [],
       moves = const [],
       clips = const [],
       hearing = const [],
       pointer = null,
       slide = null,
       statusBar = null;

  /// A widget built from its scene's clock each frame: `builder(t)`.
  Layer.timed(
    Widget Function(Duration t) this.builder, {
    required this.size,
    this.position = Offset.zero,
    Motion? motion,
    this.carry = false,
    this.glass,
    this.radius = 0,
    this.ignoreFocus = false,
    this.mark,
  }) : motion = motion ?? Motion(),
       child = const SizedBox.shrink(),
       device = null,
       lifts = const [],
       taps = const [],
       scrolls = const [],
       typing = const [],
       spotlights = const [],
       boxes = const [],
       moves = const [],
       clips = const [],
       hearing = const [],
       pointer = null,
       slide = null,
       statusBar = null;

  /// One of the app's screens, as the host draws it, on [device].
  Layer.screen(
    this.child, {
    this.device = Device.iphone,
    this.position = Offset.zero,
    Motion? motion,
    this.lifts = const [],
    this.taps = const [],
    this.scrolls = const [],
    this.typing = const [],
    this.spotlights = const [],
    this.boxes = const [],
    this.moves = const [],
    this.clips = const [],
    this.hearing = const [],
    this.pointer,
    this.slide,
    this.statusBar,
    this.carry = false,
    this.glass,
  }) : size = device!.size,
       radius = device.radius,
       builder = null,
       ignoreFocus = false,
       mark = null,
       motion = motion ?? Motion();

  /// A piece of the app on its own — a button, a card, a spinner — at
  /// [size], with no phone around it. The host draws it as it draws a
  /// screen (the app's theme, fonts and demo data), so it can be tapped,
  /// typed into and lifted like one.
  Layer.component(
    Widget child, {
    required Size size,
    Offset position = Offset.zero,
    Motion? motion,
    List<Lift> lifts = const [],
    List<Tap> taps = const [],
    List<TypeText> typing = const [],
    bool carry = false,
  }) : this.screen(
         child,
         device: Device.bare(size),
         position: position,
         motion: motion,
         lifts: lifts,
         taps: taps,
         typing: typing,
         carry: carry,
       );

  /// Whether this is an app screen, or a piece of the app on its own.
  bool get isScreen => device != null;
}

/// A part of a screen that comes off it toward the camera as its own layer:
/// the real widget, found in the screen as drawn, cloned and placed exactly
/// over where it was, then moved by [motion] — `z` is its height above the
/// screen.
///
/// What it leaves behind is [hole] — the page colour, usually — and a shadow
/// on the screen that spreads and softens as it rises. Without a [hole], the
/// screen opens its layout instead: the place the part left shows as an
/// empty, softly sunk slot in the colour the screen has around it, and the
/// content next to the part's copy fades back a little, so nothing crowds it.
class Lift {
  /// Picks the widget to lift.
  final Pick where;

  /// How it moves, from where it sat. It does not fade when its screen does.
  final Motion motion;

  /// Drawn where the widget was, under its shadow. Null leaves the [slot]'s
  /// empty place instead.
  final Widget? hole;

  /// Whether the screen shows an empty slot where the part was, and clears
  /// the content near its copy, while it is up. Off leaves the original in
  /// place under the copy. A [hole] of its own is drawn instead of the slot.
  final bool slot;

  /// The lifted widget's corner radius, for its shadow and glass.
  final double radius;

  /// How dark the shadow is when fully risen, 0 to 1.
  final double shadow;

  /// The height at which the shadow is at its darkest.
  final double shadowHeight;

  /// Stays on its course through the transition out of its scene.
  final bool carry;

  /// Thickness, so it reads as a slab when it turns.
  final Glass? glass;

  /// A scan line passing over it, as if it were being read.
  final Sweep? sweep;

  /// A place on its screen to travel to, from the screen's centre, whatever
  /// the place it was found at: for moves that rearrange parts (a spread, a
  /// fan). Its [motion]'s `x` and `y` still add on top.
  final Offset? to;

  /// How far along the way to [to] it is, 0 to 1. Without one it is there
  /// from the start.
  final Track? travel;

  /// Where it is stacked among its screen's other lifted widgets, lowest
  /// drawn first, whatever their heights; null leaves it to its height.
  final int? layer;

  /// A cut of the screen to lift instead of a widget: a box in fractions of
  /// the screen, `left, top, width, height`. For screens with nothing to
  /// name there, or a part that is not one widget.
  final Rect? box;

  /// How far open the slot it leaves is, 0 to 1, moment by moment, whatever
  /// its [motion]'s opacity: for a part moved across or faded, which leaves
  /// its place without rising. Null works it out from how high it has risen
  /// and how far it has travelled.
  final Track? open;

  /// A lift.
  Lift({
    required this.where,
    Motion? motion,
    this.hole,
    this.slot = true,
    this.radius = 24,
    this.shadow = 0.35,
    this.shadowHeight = 140,
    this.carry = false,
    this.glass,
    this.sweep,
    this.to,
    this.travel,
    this.layer,
    this.open,
  }) : motion = motion ?? Motion(),
       box = null;

  /// A cut of the screen lifting: [box] in fractions of the screen, drawn
  /// from a second copy of the screen with its corners rounded to [radius].
  Lift.box(
    Rect this.box, {
    Motion? motion,
    this.slot = true,
    this.radius = 14,
    this.shadow = 0.35,
    this.shadowHeight = 140,
    this.carry = false,
    this.glass,
    this.open,
  }) : where = const Pick(_nothing),
       motion = motion ?? Motion(),
       hole = null,
       sweep = null,
       to = null,
       travel = null,
       layer = null;
}

bool _nothing(Widget _) => false;

/// The camera closing in on a part of a screen while the rest of it dims:
/// a focus, or the ground under a lifted part.
///
/// From [at] the camera eases in over 0.42 s to [zoom] about the part's
/// centre, pulling the part toward the middle as it goes; at [until] it
/// eases back over 0.45 s, or straight on to the next spotlight if that
/// follows within 0.3 s. Meanwhile the screen dims by [dim] in [color],
/// except the part itself when [cut] is on (a ring of [ring] marks it).
/// Zoom 1 dims without moving the camera, unless [pull] says how far to
/// follow the part.
class Spotlight {
  /// The part, as found in the screen; null when [box] is used.
  final Pick? where;

  /// The part as a box in fractions of the screen: `left, top, width,
  /// height`.
  final Rect? box;

  /// When it starts.
  final Duration at;

  /// When it lets go.
  final Duration until;

  /// How far the camera closes in, 1 not at all.
  final double zoom;

  /// How dark the rest of the screen goes, 0 to 1.
  final double dim;

  /// Whether the part stays lit (a focus) or the whole screen dims (under a
  /// lift, which rises above the dim).
  final bool cut;

  /// The dim's colour.
  final Color color;

  /// The width of the ring around a lit part; 0 for none.
  final double ring;

  /// The lit part's corner radius, for a part whose own shape is not found
  /// (or when [fitShape] is off), and for a [box].
  final double radius;

  /// Whether the cutout, the ring and the brackets take the part's own
  /// outline (a circle round a round button, a squircle round a squircle
  /// card) when the part's widgets draw one; off draws every part with
  /// [radius].
  final bool fitShape;

  /// Corner brackets in this colour close in on the lit part instead of
  /// its ring; null draws the ring.
  final Color? brackets;

  /// How long the dim takes to come.
  final Duration fadeIn;

  /// How long it takes to go, after [until].
  final Duration fadeOut;

  /// How far the part is pulled toward the middle, 0 to 1 (1 centres it);
  /// null pulls it by the zoom (72% of the way at 1.55). A pull follows the
  /// part even at zoom 1.
  final double? pull;

  /// Stops the pull where the screen's edge would show in the frame: for a
  /// screen that fills it.
  final bool keepCovered;

  /// Where the pulled part comes to rest, as fractions of the frame from
  /// its middle: `Offset(0, -0.15)` rests it a little above the middle,
  /// clear of words along the foot.
  final Offset rest;

  /// A spotlight.
  const Spotlight({
    this.where,
    this.box,
    required this.at,
    required this.until,
    this.zoom = 1.55,
    this.dim = 0.26,
    this.cut = true,
    this.color = const Color(0xFF17181A),
    this.ring = 4.5,
    this.radius = 12,
    this.fitShape = true,
    this.brackets,
    this.fadeIn = const Duration(milliseconds: 200),
    this.fadeOut = const Duration(milliseconds: 200),
    this.pull,
    this.keepCovered = false,
    this.rest = Offset.zero,
  }) : assert(where != null || box != null);

  /// How strongly the dim shows at [t], 0 to 1; let go at [until] instead
  /// of its own when the part left the screen sooner.
  double shownAt(Duration t, {Duration? until}) {
    final end = until ?? this.until;
    if (t < at || t > end + fadeOut) return 0;
    final inn = progress(t, at, at + fadeIn, curve: Ease.inOut);
    final out = 1 - progress(t, end, end + fadeOut, curve: Ease.inOut);
    return inn < out ? inn : out;
  }
}

/// Words drawn into a box over a screen as they are said: what someone
/// dictates appearing in the app, a word at a time, behind a caret until
/// the last.
class TypeBox {
  /// The box, in fractions of the screen: `left, top, width, height`.
  final Rect box;

  /// Each word and when it appears, on the scene's clock.
  final List<(Duration, String)> words;

  /// When the box goes; null keeps it.
  final Duration? until;

  /// The box's fill.
  final Color background;

  /// The words' colour.
  final Color color;

  /// The caret's colour.
  final Color caret;

  /// The words' face and weight; the size is fitted to the box.
  final TextStyle style;

  /// The largest the words get, in the screen's units.
  final double size;

  /// Whether the words sit in quotation marks, as something said.
  final bool quotes;

  /// The box's corner radius.
  final double radius;

  /// A typed box.
  const TypeBox({
    required this.box,
    required this.words,
    this.until,
    this.background = const Color(0xFF17181A),
    this.color = const Color(0xFFFFFFFF),
    this.caret = const Color(0xFFFFD97A),
    this.style = const TextStyle(fontWeight: FontWeight.w600, height: 1.28),
    this.size = 17,
    this.quotes = true,
    this.radius = 10,
  });

  /// The words shown at [t].
  List<String> shownAt(Duration t) => [
    for (final (at, w) in words)
      if (t >= at) w,
  ];
}

/// A scan line that passes down over a lifted widget from [at], taking
/// [length], with a glow trailing behind it: the widget being read.
class Sweep {
  /// When the line starts at the top.
  final Duration at;

  /// How long it takes to reach the bottom.
  final Duration length;

  /// Its colour.
  final Color color;

  /// A sweep.
  const Sweep({
    required this.at,
    this.length = const Duration(milliseconds: 1100),
    this.color = const Color(0xFFFFD97A),
  });
}

/// A fingertip touching a widget in a screen: it arrives, presses at [at],
/// ripples, and leaves.
///
/// With [press] set, the press is real: the renderer taps the app at that
/// moment, so a switch flips or a sheet opens exactly as it would on a
/// phone. Leave it off for anything that navigates through a router the
/// host does not have.
class Tap {
  /// Picks the widget to touch.
  final Pick where;

  /// When it presses.
  final Duration at;

  /// Whether the app receives the tap.
  final bool press;

  /// Where on the widget, as an alignment.
  final Alignment point;

  /// The sound cue at the press, or null for none.
  final String? sound;

  /// A place on the screen to touch instead of a widget, in fractions of
  /// the screen: for screens with nothing to name there.
  final Offset? spot;

  /// The fingertip's colour on light screens: it fills with this, a ring of
  /// it ripples out. Null draws the white fingertip, for dark ones.
  final Color? ink;

  /// A tap.
  const Tap({
    required this.where,
    required this.at,
    this.press = false,
    this.point = Alignment.center,
    this.sound = 'tap',
    this.ink,
  }) : spot = null;

  /// A tap on a place on the screen: [spot] in fractions of it, `x, y`.
  const Tap.onScreen(
    Offset this.spot, {
    required this.at,
    this.press = false,
    this.sound = 'tap',
    this.ink,
  }) : where = const Pick(_nothing),
       point = Alignment.center;

  /// When the finger first appears.
  Duration get arrives => at - 450.ms;

  /// When it has gone.
  Duration get leaves => at + 650.ms;
}

/// Scrolls a scrollable in a screen to [offset] over time — the real
/// scrollable, so lists build what scrolls into view.
class Scroll {
  /// Picks the scrollable. Defaults to the first vertical one.
  final Pick where;

  /// The scroll offset over the scene's time.
  final Track offset;

  /// A scroll.
  Scroll({Pick? where, required this.offset})
    : where = where ?? Pick(_vertical);

  static bool _vertical(Widget w) =>
      w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical;
}

/// Types [text] into a real text field in a screen, a character every
/// [perCharacter] from [at]. Each character is keyed in as a keyboard would:
/// through the field's input formatters, then its `onChanged`, so a money
/// field formats the figure and a search filters as it goes. A lifted copy
/// of the field types along with it.
class TypeText {
  /// Picks the field: an `EditableText` or anything above one.
  final Pick where;

  /// What is typed.
  final String text;

  /// When typing starts.
  final Duration at;

  /// Time between characters.
  final Duration perCharacter;

  /// The sound cue per character, or null for none.
  final String? sound;

  /// Typing.
  TypeText({
    Pick? where,
    required this.text,
    required this.at,
    this.perCharacter = const Duration(milliseconds: 55),
    this.sound,
  }) : where = where ?? Pick.type<EditableText>();

  /// How much has been typed at [t].
  String typedAt(Duration t) {
    if (t < at) return '';
    final n = (t - at).inMicroseconds ~/ perCharacter.inMicroseconds + 1;
    return text.substring(0, n.clamp(0, text.length));
  }

  /// When the last character lands.
  Duration get done => at + perCharacter * (text.length - 1);
}

/// Words the app hears over time: each event is everything heard so far, at
/// the moment it is heard, fed to the seam its host names [name] (a
/// [ReelHost.cues] entry). Because each event holds the whole text, a frame
/// drawn at any moment hands the app exactly what it would have by then.
class Hearing {
  /// The seam, by the name the host gives it: `speech`.
  final String name;

  /// Everything heard so far, and when, on the scene's clock.
  final List<(Duration, String)> events;

  /// A hearing.
  const Hearing(this.name, this.events);

  /// What has been heard by [t], or null before the first word.
  String? heardAt(Duration t) {
    String? out;
    for (final (at, text) in events) {
      if (at > t) break;
      out = text;
    }
    return out;
  }
}
