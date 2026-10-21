// What can animate on a layer (decision Q4): where it is, how it is turned
// and sized, how much shows, a colour wash, a blur and its corners; and
// the camera's own orbit.
//
// Pure Dart (no dart:ui): this registry is also the scene script's list of
// words (lib/src/script/schema.dart), which the language server reads
// outside Flutter. Colours are handled as their packed 32-bit ARGB here;
// color.dart turns them into dart:ui colours.

/// One animatable property. Every value is a number: degrees for turns,
/// a factor for [scale] and [opacity] (1 is 100%), points for positions,
/// blurs and radii, world units for the camera's distance and target, and,
/// for [tint], a colour packed as its 32-bit ARGB value (see [packColor]).
enum Prop {
  /// Sideways, in points (right is positive).
  x(
    'x',
    'Position',
    'X',
    0,
    ['x'],
    PropValue.points,
    'Sideways, in points: right is positive.',
  ),

  /// Down the screen, in points (down is positive, as on the screen).
  y(
    'y',
    'Position',
    'Y',
    0,
    ['y'],
    PropValue.points,
    'Down the screen, in points: down is positive.',
  ),

  /// Toward the viewer, in points: a part's height above the glass.
  z(
    'z',
    'Position',
    'Z',
    0,
    ['z'],
    PropValue.points,
    'Toward the viewer, in points: the height above the glass.',
  ),

  /// A turn about the horizontal, in degrees (top away is positive).
  rotateX(
    'rotateX',
    'Rotation',
    'X',
    0,
    ['turn', 'x'],
    PropValue.angle,
    'A turn about the horizontal, in degrees: top away is positive.',
  ),

  /// A turn about the vertical, in degrees.
  rotateY(
    'rotateY',
    'Rotation',
    'Y',
    0,
    ['turn', 'y'],
    PropValue.angle,
    'A turn about the vertical, in degrees.',
  ),

  /// A turn in the plane, in degrees (clockwise is positive).
  rotateZ(
    'rotateZ',
    'Rotation',
    'Z',
    0,
    ['turn', 'z'],
    PropValue.angle,
    'A turn in the plane, in degrees: clockwise is positive.',
  ),

  /// Size, as a factor: 1 is as drawn.
  scale(
    'scale',
    'Scale',
    '',
    1,
    ['scale'],
    PropValue.percent,
    'Size, in percent: 100% is as drawn.',
  ),

  /// How much shows, 0 to 1.
  opacity(
    'opacity',
    'Opacity',
    '',
    1,
    ['opacity'],
    PropValue.percent,
    'How much shows: 0% is gone, 100% is all of it.',
  ),

  /// A colour washed over the layer; its alpha is how strong the wash is.
  tint(
    'tint',
    'Tint',
    '',
    0,
    ['tint'],
    PropValue.tint,
    'A colour washed over the layer, and how strong the wash is: tint #FF6B00 40%.',
  ),

  /// A blur, as a sigma in points.
  blur(
    'blur',
    'Blur',
    '',
    0,
    ['blur'],
    PropValue.points,
    'A blur, as its sigma in points.',
  ),

  /// Corner radius, in points; 0 leaves the layer's own corners.
  radius(
    'radius',
    'Corners',
    '',
    0,
    ['corners'],
    PropValue.points,
    'Corner radius in points; 0 keeps the layer\'s own corners.',
  ),

  /// The camera's turn about the phone, in degrees.
  yaw(
    'yaw',
    'Orbit',
    'Yaw',
    0,
    ['turn'],
    PropValue.angle,
    'The camera\'s turn about the phone, in degrees.',
  ),

  /// The camera's tilt above the phone, in degrees.
  pitch(
    'pitch',
    'Orbit',
    'Pitch',
    0,
    ['tilt'],
    PropValue.angle,
    'The camera\'s tilt above the phone, in degrees.',
  ),

  /// From the camera to what it looks at, in world units (1 = 100 pt).
  distance(
    'distance',
    'Orbit',
    'Distance',
    16,
    ['distance'],
    PropValue.units,
    'From the camera to what it looks at, in world units (1 is 100 points).',
  ),

  /// The camera's vertical field of view, in degrees.
  fov(
    'fov',
    'Lens',
    'FOV',
    35,
    ['fov'],
    PropValue.angle,
    'The camera\'s vertical field of view, in degrees.',
  ),

  /// What the camera looks at, sideways, in world units.
  targetX(
    'targetX',
    'Target',
    'X',
    0,
    ['aim', 'x'],
    PropValue.units,
    'What the camera looks at, sideways, in world units.',
  ),

  /// What the camera looks at, up, in world units.
  targetY(
    'targetY',
    'Target',
    'Y',
    0,
    ['aim', 'y'],
    PropValue.units,
    'What the camera looks at, up, in world units.',
  );

  const Prop(
    this.key,
    this.group,
    this.axis,
    this.identity,
    this.words,
    this.value,
    this.about,
  );

  /// How a scene file names it.
  final String key;

  /// The inspector row it sits on.
  final String group;

  /// Its name within the row (X, Y, Z), or empty when alone on its row.
  final String axis;

  /// Its value when nothing animates it.
  final double identity;

  /// How the scene script names it: `turn x`, `scale`, `aim y`.
  final List<String> words;

  /// What kind of value the script writes for it.
  final PropValue value;

  /// What it is, in a sentence (the script's hover help).
  final String about;

  /// The camera's own properties.
  static const camera = [yaw, pitch, distance, fov, targetX, targetY];

  /// What a layer on the stage can animate.
  static const layer = [
    x,
    y,
    z,
    rotateX,
    rotateY,
    rotateZ,
    scale,
    opacity,
    tint,
    blur,
    radius,
  ];

  /// The three position axes.
  static const position = [x, y, z];

  /// Whether its value is a colour.
  bool get isColor => this == tint;

  /// The property a scene file calls [key], or null.
  static Prop? byKey(String key) {
    for (final p in values) {
      if (p.key == key) return p;
    }
    return null;
  }

  /// The value [p] of the way from [a] to [b]. Colours mix channel by
  /// channel, clamped, so a spring's overshoot cannot wrap a channel.
  double lerp(double a, double b, double p) {
    if (!isColor) return a + (b - a) * p;
    final ca = a.round() & 0xFFFFFFFF, cb = b.round() & 0xFFFFFFFF;
    int ch(int shift) {
      final x = (ca >> shift) & 0xFF, y = (cb >> shift) & 0xFF;
      return (x + (y - x) * p).round().clamp(0, 255);
    }

    return ((ch(24) << 24) | (ch(16) << 16) | (ch(8) << 8) | ch(0)).toDouble();
  }

  /// [value] as the inspector shows it: percent for [scale] and [opacity].
  double shown(double value) =>
      this == scale || this == opacity ? value * 100 : value;

  /// The inverse of [shown].
  double fromShown(double value) =>
      this == scale || this == opacity ? value / 100 : value;

  /// The unit after a shown value.
  String get unit => switch (this) {
    scale || opacity => '%',
    rotateX || rotateY || rotateZ || yaw || pitch || fov => '°',
    _ => '',
  };
}

/// The kinds of value a property takes in the scene script.
enum PropValue {
  /// Screen points: `x -40`.
  points,

  /// World units (1 is 100 points): `distance 22.5`.
  units,

  /// Degrees: `turn z 45°`.
  angle,

  /// A factor written in percent: `scale 110%` is 1.1.
  percent,

  /// A colour and how strong it is: `tint #FF6B00 40%`.
  tint,
}

/// `#RRGGBB`, or `#RRGGBBAA` when not opaque, for a packed ARGB colour.
String argbHex(int argb) {
  String h(int v) => v.toRadixString(16).padLeft(2, '0').toUpperCase();
  final a = (argb >> 24) & 0xFF;
  return '#${h((argb >> 16) & 0xFF)}${h((argb >> 8) & 0xFF)}${h(argb & 0xFF)}'
      '${a == 255 ? '' : h(a)}';
}

/// Reads `#RRGGBB` or `#RRGGBBAA` into a packed ARGB colour; null when it
/// is neither.
int? tryParseArgbHex(String s) {
  var hex = s.startsWith('#') ? s.substring(1) : s;
  if (!RegExp(r'^[0-9a-fA-F]+$').hasMatch(hex)) return null;
  if (hex.length == 6) hex = '${hex}FF';
  if (hex.length != 8) return null;
  final rgba = int.parse(hex, radix: 16);
  return ((rgba & 0xFF) << 24) | (rgba >> 8);
}
