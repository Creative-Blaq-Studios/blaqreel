/// Numbers heard as digits, spoken as words: whisper writes "760" for "seven
/// hundred and sixty", and a script says the words.
library;

import '../../src/narration/model.dart';
import 'numbers_more.dart';

export 'numbers_more.dart' show numberWordsIn, spokenNumberLanguages;

const _ones = [
  'zero',
  'one',
  'two',
  'three',
  'four',
  'five',
  'six',
  'seven',
  'eight',
  'nine',
  'ten',
  'eleven',
  'twelve',
  'thirteen',
  'fourteen',
  'fifteen',
  'sixteen',
  'seventeen',
  'eighteen',
  'nineteen',
];

const _tens = [
  '',
  '',
  'twenty',
  'thirty',
  'forty',
  'fifty',
  'sixty',
  'seventy',
  'eighty',
  'ninety',
];

/// [n] (0 to 999,999,999) as the words a person says, the British way:
/// 760 is "seven hundred and sixty". A hyphen joins tens and ones, as in
/// "twenty-four".
List<String> numberWords(int n) {
  if (n < 20) return [_ones[n]];
  if (n < 100) {
    return [
      n % 10 == 0 ? _tens[n ~/ 10] : '${_tens[n ~/ 10]}-${_ones[n % 10]}',
    ];
  }
  if (n < 1000) {
    final rest = n % 100;
    return [
      _ones[n ~/ 100],
      'hundred',
      if (rest > 0) ...['and', ...numberWords(rest)],
    ];
  }
  for (final (unit, name) in [(1000000, 'million'), (1000, 'thousand')]) {
    if (n >= unit) {
      final rest = n % unit;
      return [
        ...numberWords(n ~/ unit),
        name,
        if (rest > 0) ...[if (rest < 100) 'and', ...numberWords(rest)],
      ];
    }
  }
  return [_ones[0]];
}

/// [words] with each whole number written in digits (`760`, `12,480`) spoken
/// out: it becomes the words of [numberWords] (or, for another [language],
/// of [numberWordsIn]), sharing the number's time between them by length.
/// Anything else stays as heard, and so does a number in a language BlaqReel
/// cannot spell out: alignment then spreads the script's words for it
/// between their neighbours.
List<HeardWord> spellOutNumbers(
  List<HeardWord> words, {
  String language = 'en',
}) {
  final out = <HeardWord>[];
  final lang = language.split('-').first;
  // Thousands are grouped with a comma in English, a point or a space in
  // most of Europe.
  final digits = lang == 'en'
      ? RegExp(r'^(\d{1,3}(?:,\d{3})+|\d{1,9})([.,;:!?]*)$')
      : RegExp(r'^(\d{1,3}(?:[.\u00a0\u202f ]\d{3})+|\d{1,9})([.,;:!?]*)$');
  for (final w in words) {
    final m = digits.firstMatch(w.w);
    final n = m == null
        ? null
        : int.parse(m.group(1)!.replaceAll(RegExp(r'[^0-9]'), ''));
    final spoken = n == null
        ? null
        : lang == 'en'
        ? numberWords(n)
        : numberWordsIn(lang, n);
    if (spoken == null) {
      out.add(w);
      continue;
    }
    final total = spoken.fold<int>(0, (n, s) => n + s.length + 1);
    var at = w.s;
    for (final s in spoken) {
      final d = (w.e - w.s) * (s.length + 1) / total;
      out.add(HeardWord(s, at, at + d));
      at += d;
    }
  }
  return out;
}
