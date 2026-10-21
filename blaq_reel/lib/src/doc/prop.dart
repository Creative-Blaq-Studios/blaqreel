// What can animate on a layer (decision Q4): where it is, how it is turned
// and sized, how much shows, a colour wash, a blur and its corners; and
// the camera's own orbit.
import 'dart:ui' show Color;

/// One animatable property. Every value is a number: degrees for turns,
/// a factor for [scale] and [opacity] (1 is 100%), points for positions,
/// blurs and radii, world units for the camera's distance and target, and,
/// for [tint], a colour packed as its 32-bit ARGB value (see [packColor]).
enum Prop {
  /// Sideways, in points (right is positive).
  x('x', 'Position', 'X', 0),

  /// Down the screen, in points (down is positive, as on the screen).
  y('y', 'Position', 'Y', 0),

  /// Toward the viewer, in points: a part's height above the glass.
  z('z', 'Position', 'Z', 0),

  /// A turn about the horizontal, in degrees (top away is positive).
  rotateX('rotateX', 'Rotation', 'X', 0),

  /// A turn about the vertical, in degrees.
  rotateY('rotateY', 'Rotation', 'Y', 0),

  /// A turn in the plane, in degrees (clockwise is positive).
  rotateZ('rotateZ', 'Rotation', 'Z', 0),

  /// Size, as a factor: 1 is as drawn.
  scale('scale', 'Scale', '', 1),

  /// How much shows, 0 to 1.
  opacity('opacity', 'Opacity', '', 1),

  /// A colour washed over the layer; its alpha is how strong the wash is.
  tint('tint', 'Colour', '', 0),

  /// A blur, as a sigma in points.
  blur('blur', 'Blur', '', 0),

  /// Corner radius, in points; 0 leaves the layer's own corners.
  radius('radius', 'Corners', '', 0),

  /// The camera's turn about the phone, in degrees.
  yaw('yaw', 'Orbit', 'Yaw', 0),

  /// The camera's tilt above the phone, in degrees.
  pitch('pitch', 'Orbit', 'Pitch', 0),

  /// From the camera to what it looks at, in world units (1 = 100 pt).
  distance('distance', 'Orbit', 'Distance', 16),

  /// The camera's vertical field of view, in degrees.
  fov('fov', 'Lens', 'FOV', 35),

  /// What the camera looks at, sideways, in world units.
  targetX('targetX', 'Target', 'X', 0),

  /// What the camera looks at, up, in world units.
  targetY('targetY', 'Target', 'Y', 0);

  const Prop(this.key, this.group, this.axis, this.identity);

  /// How a scene file names it.
  final String key;

  /// The inspector row it sits on.
  final String group;

  /// Its name within the row (X, Y, Z), or empty when alone on its row.
  final String axis;

  /// Its value when nothing animates it.
  final double identity;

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
    final ca = unpackColor(a), cb = unpackColor(b);
    int ch(int x, int y) => (x + (y - x) * p).round().clamp(0, 255);
    return packColor(
      Color.fromARGB(
        ch(_a(ca), _a(cb)),
        ch(_r(ca), _r(cb)),
        ch(_g(ca), _g(cb)),
        ch(_b(ca), _b(cb)),
      ),
    );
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

int _a(Color c) => (c.a * 255).round();
int _r(Color c) => (c.r * 255).round();
int _g(Color c) => (c.g * 255).round();
int _b(Color c) => (c.b * 255).round();

/// [c] packed into a property value: its 32-bit ARGB, which a double holds
/// exactly.
double packColor(Color c) => c.toARGB32().toDouble();

/// A property value back to the colour it packs.
Color unpackColor(double v) => Color(v.round() & 0xFFFFFFFF);

/// `#RRGGBBAA` for [c] (the alpha last, as CSS writes it).
String colorHex(Color c) {
  String h(int v) => v.toRadixString(16).padLeft(2, '0').toUpperCase();
  final alpha = _a(c);
  return '#${h(_r(c))}${h(_g(c))}${h(_b(c))}${alpha == 255 ? '' : h(alpha)}';
}

/// Reads `#RRGGBB` or `#RRGGBBAA`.
Color parseColorHex(String s) {
  var hex = s.replaceFirst('#', '');
  if (hex.length == 6) hex = '${hex}FF';
  if (hex.length != 8) throw FormatException('not a colour', s);
  final rgba = int.parse(hex, radix: 16);
  return Color(((rgba & 0xFF) << 24) | (rgba >> 8));
}
