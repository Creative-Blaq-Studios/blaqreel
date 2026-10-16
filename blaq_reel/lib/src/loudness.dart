/// How loud a finished reel is: the master level a render is normalized to.
///
/// Pure Dart, so the command line (which must not import Flutter) can read
/// `--loudness` and `reel.yaml`'s `loudness` with the same rules the engine
/// uses.
library;

/// The master level reels are normalized to unless they say otherwise, in
/// LUFS: full on a phone, with room left under the platforms' own limiters.
const double standardLoudness = -16;

/// The master level for social platforms, in LUFS: about where YouTube,
/// Instagram, TikTok and the rest play at. Louder than [standardLoudness]
/// by 2 LU, so it is not turned down on upload.
const double socialLoudness = -14;

/// The quietest master level [parseLoudness] accepts, in LUFS. Outside
/// [minLoudness] and [maxLoudness] a number is a typo, not a choice.
const double minLoudness = -30;

/// The loudest master level [parseLoudness] accepts, in LUFS.
const double maxLoudness = -6;

/// Reads a loudness: a number of LUFS (`-14`, `-16.5`), or one of the words
/// `social` ([socialLoudness]) and `standard` or `default`
/// ([standardLoudness]).
///
/// Throws a [FormatException] saying what is accepted when [value] is
/// neither, or is outside [minLoudness] to [maxLoudness]. A YAML number (`-14`) or text
/// (`"-14"`, `social`) both work.
double parseLoudness(Object? value) {
  const accepted =
      'a number of LUFS from -30 to -6 (for example -14), or one of '
      '"social" (-14) and "standard" (-16)';
  if (value is num) return _inRange(value.toDouble(), value, accepted);
  final text = '$value'.trim().toLowerCase();
  switch (text) {
    case 'social':
      return socialLoudness;
    case 'standard' || 'default':
      return standardLoudness;
  }
  final number = double.tryParse(text.replaceFirst(RegExp(r'\s*lufs$'), ''));
  if (number == null) {
    throw FormatException('Loudness "$value" is not $accepted.');
  }
  return _inRange(number, value, accepted);
}

double _inRange(double lufs, Object? shown, String accepted) {
  if (lufs.isNaN || lufs < minLoudness || lufs > maxLoudness) {
    throw FormatException('Loudness "$shown" is not $accepted.');
  }
  return lufs;
}
