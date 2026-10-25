// How a figure is written, read from a pattern or from the figure as the
// app shows it: a count on the screen and a count in words over the frame
// write their numbers the same way. Pure Dart.
import 'dart:math' as math;

/// How a figure is written: its prefix, grouping, decimals and suffix, read
/// from a pattern (`R#,##0.00`, `#%`) or from the figure as the app shows
/// it (`R1,028.50`).
class NumberLook {
  /// A look.
  const NumberLook({
    this.prefix = '',
    this.suffix = '',
    this.decimals = 0,
    this.grouping = false,
    this.decimal = '.',
    this.group = ',',
  });

  /// Before the digits.
  final String prefix;

  /// After them.
  final String suffix;

  /// How many digits after the point.
  final int decimals;

  /// Whether thousands are grouped.
  final bool grouping;

  /// The point and the grouping mark.
  final String decimal, group;

  /// [pattern] read: the run of digits, `#`, grouping marks and the point
  /// is the number; what is before and after it is the prefix and suffix.
  static NumberLook of(String pattern) {
    final m = RegExp(r'[#0-9](?:[#0-9,.  ]*[#0-9])?').firstMatch(pattern);
    if (m == null) return NumberLook(prefix: pattern);
    final digits = m.group(0)!;
    // The last of `.` and `,` with digits after it is the point, when there
    // are not three digits after it (that is grouping).
    var decimal = '.', group = ',', decimals = 0;
    final lastDot = digits.lastIndexOf('.'),
        lastComma = digits.lastIndexOf(',');
    final lastMark = math.max(lastDot, lastComma);
    if (lastMark >= 0) {
      final after = digits.length - lastMark - 1;
      final mark = digits[lastMark];
      final other = mark == '.' ? ',' : '.';
      final isPoint = after != 3 || digits.contains(other);
      if (isPoint) {
        decimal = mark;
        group = other;
        decimals = after;
      } else {
        group = mark;
        decimal = other;
      }
    }
    final grouping = digits
        .substring(
          0,
          decimals > 0 ? digits.lastIndexOf(decimal) : digits.length,
        )
        .contains(RegExp('[,.  ]'));
    if (digits.contains(' ') && grouping) group = ' ';
    return NumberLook(
      prefix: pattern.substring(0, m.start),
      suffix: pattern.substring(m.end),
      decimals: decimals,
      grouping: grouping,
      decimal: decimal,
      group: group,
    );
  }

  /// [v] written this way.
  String write(double v) {
    final neg = v < 0;
    final fixed = v.abs().toStringAsFixed(decimals);
    final parts = fixed.split('.');
    var whole = parts[0];
    if (grouping) {
      final b = StringBuffer();
      for (var i = 0; i < whole.length; i++) {
        if (i > 0 && (whole.length - i) % 3 == 0) b.write(group);
        b.write(whole[i]);
      }
      whole = b.toString();
    }
    final frac = decimals > 0 ? '$decimal${parts[1]}' : '';
    return '${neg ? '-' : ''}$prefix$whole$frac$suffix';
  }
}
