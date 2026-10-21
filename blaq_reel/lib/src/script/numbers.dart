// How the scene script writes numbers, so that reading one back gives the
// very same value a scene file holds: rounded to a millionth, as the JSON
// form rounds them, and never through arithmetic that could move the last
// bit (a percent is read by moving its decimal point in the text, not by
// dividing by 100).

/// [v] rounded to a millionth, as a scene file keeps it.
double roundMillionth(double v) {
  final r = (v * 1e6).round() / 1e6;
  return r == 0 ? 0 : r;
}

/// [v] as the script writes it: rounded to a millionth, no trailing zeros,
/// no `.0` on a whole number, no `-0`.
String fmtNum(double v) => _trim(roundMillionth(v).toStringAsFixed(6));

String _trim(String s) {
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    if (s.endsWith('.')) s = s.substring(0, s.length - 1);
  }
  return s == '-0' ? '0' : s;
}

/// [digits] (as a number is written: sign, digits, point) with its decimal
/// point moved [places] to the right (left when negative), as text.
String shiftPoint(String digits, int places) {
  var neg = false;
  var s = digits;
  if (s.startsWith('-')) {
    neg = true;
    s = s.substring(1);
  }
  final dot = s.indexOf('.');
  var whole = dot < 0 ? s : s.substring(0, dot);
  var frac = dot < 0 ? '' : s.substring(dot + 1);
  if (places > 0) {
    frac = frac.padRight(places, '0');
    whole = whole + frac.substring(0, places);
    frac = frac.substring(places);
  } else if (places < 0) {
    final n = -places;
    whole = whole.padLeft(n + 1, '0');
    frac = whole.substring(whole.length - n) + frac;
    whole = whole.substring(0, whole.length - n);
  }
  whole = whole.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  final out = _trim(frac.isEmpty ? whole : '$whole.$frac');
  return neg && out != '0' ? '-$out' : out;
}

/// A factor (1 is 100%) as the percent the script writes: `1.06` is
/// `106`, exactly, from the millionth the file keeps.
String fmtPercent(double factor) =>
    shiftPoint(roundMillionth(factor).toStringAsFixed(6), 2);

/// The factor a percent's digits stand for: `106` is 1.06, read exactly.
double percentToFactor(String digits) => double.parse(shiftPoint(digits, -2));

/// A colour's alpha (0 to 255) as the percent the script writes: to a
/// tenth, which is enough to give the same alpha back.
String fmtAlpha(int alpha) => fmtNum((alpha * 1000 / 255).round() / 10);

/// The alpha (0 to 255) a percent stands for.
int alphaOf(double percent) => (percent * 255 / 100).round().clamp(0, 255);
