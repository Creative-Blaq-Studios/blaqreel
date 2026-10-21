// The colours a document holds, as dart:ui colours: packed into a property
// value (its 32-bit ARGB, which a double holds exactly) and written as
// `#RRGGBBAA`.
import 'dart:ui' show Color;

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
