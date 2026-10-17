/// Numbers as words in the languages a reel is most often translated into,
/// for matching a number whisper heard as digits to the words a script says.
library;

/// The languages [numberWordsIn] spells numbers out in.
const spokenNumberLanguages = ['fr', 'pt', 'es', 'de', 'it'];

/// [n] (0 to 999,999,999) as the words a person says in [lang] (`fr`, `pt`,
/// `es`, `de`, `it`; a region such as `pt-br` counts as its language), or
/// null for a language BlaqReel cannot spell numbers out in. Words joined by
/// a hyphen in writing (`vingt-deux`) or written as one (`zweiundzwanzig`)
/// are one word, as a script writes them.
List<String>? numberWordsIn(String lang, int n) {
  if (n < 0 || n > 999999999) return null;
  return switch (lang.split('-').first) {
    'fr' => _fr(n),
    'pt' => _pt(n),
    'es' => _es(n),
    'de' => _de(n).split(' '),
    'it' => _it(n).split(' '),
    _ => null,
  };
}

// ── French ────────────────────────────────────────────────────────────

const _frOnes = [
  'zéro', 'un', 'deux', 'trois', 'quatre', 'cinq', 'six', 'sept', 'huit', //
  'neuf', 'dix', 'onze', 'douze', 'treize', 'quatorze', 'quinze', 'seize',
];
const _frTens = [
  '', '', 'vingt', 'trente', 'quarante', 'cinquante', 'soixante', //
];

List<String> _fr(int n) {
  if (n < 17) return [_frOnes[n]];
  if (n < 20) return ['dix-${_frOnes[n - 10]}'];
  if (n < 70) {
    final t = _frTens[n ~/ 10], u = n % 10;
    if (u == 0) return [t];
    if (u == 1) return [t, 'et', 'un'];
    return ['$t-${_frOnes[u]}'];
  }
  if (n < 80) {
    final u = n - 60;
    if (u == 11) return ['soixante', 'et', 'onze'];
    return ['soixante-${_fr(u).join('-')}'];
  }
  if (n < 100) {
    final u = n - 80;
    if (u == 0) return ['quatre-vingts'];
    return ['quatre-vingt-${_fr(u).join('-')}'];
  }
  if (n < 1000) {
    final h = n ~/ 100, rest = n % 100;
    final head = h == 1 ? ['cent'] : [_frOnes[h], rest == 0 ? 'cents' : 'cent'];
    return [...head, if (rest > 0) ..._fr(rest)];
  }
  if (n < 1000000) {
    final k = n ~/ 1000, rest = n % 1000;
    // "Quatre-vingts" and "deux cents" lose their s before "mille".
    final head = k == 1 ? <String>[] : _fr(k).map(_frNoS).toList();
    return [...head, 'mille', if (rest > 0) ..._fr(rest)];
  }
  final m = n ~/ 1000000, rest = n % 1000000;
  return [
    ..._fr(m),
    m == 1 ? 'million' : 'millions',
    if (rest > 0) ..._fr(rest),
  ];
}

String _frNoS(String w) =>
    w == 'cents' || w == 'quatre-vingts' ? w.substring(0, w.length - 1) : w;

// ── Portuguese (Brazil; the European forms differ only for 16, 17, 19) ──

const _ptOnes = [
  'zero', 'um', 'dois', 'três', 'quatro', 'cinco', 'seis', 'sete', 'oito', //
  'nove', 'dez', 'onze', 'doze', 'treze', 'catorze', 'quinze', 'dezesseis',
  'dezessete', 'dezoito', 'dezenove',
];
const _ptTens = [
  '', '', 'vinte', 'trinta', 'quarenta', 'cinquenta', 'sessenta', //
  'setenta', 'oitenta', 'noventa',
];
const _ptHundreds = [
  '', 'cento', 'duzentos', 'trezentos', 'quatrocentos', 'quinhentos', //
  'seiscentos', 'setecentos', 'oitocentos', 'novecentos',
];

List<String> _pt(int n) {
  if (n < 20) return [_ptOnes[n]];
  if (n < 100) {
    final u = n % 10;
    return [
      _ptTens[n ~/ 10],
      if (u > 0) ...['e', _ptOnes[u]],
    ];
  }
  if (n < 1000) {
    if (n == 100) return ['cem'];
    final rest = n % 100;
    return [
      _ptHundreds[n ~/ 100],
      if (rest > 0) ...['e', ..._pt(rest)],
    ];
  }
  if (n < 1000000) {
    final k = n ~/ 1000, rest = n % 1000;
    // "e" joins the rest when it is under a hundred or a round hundred.
    final and = rest > 0 && (rest < 100 || rest % 100 == 0);
    return [
      if (k > 1) ..._pt(k),
      'mil',
      if (rest > 0) ...[if (and) 'e', ..._pt(rest)],
    ];
  }
  final m = n ~/ 1000000, rest = n % 1000000;
  final and = rest > 0 && (rest < 100 || rest % 100 == 0);
  return [
    ..._pt(m),
    m == 1 ? 'milhão' : 'milhões',
    if (rest > 0) ...[if (and) 'e', ..._pt(rest)],
  ];
}

// ── Spanish ─────────────────────────────────────────────────────────────

const _esOnes = [
  'cero', 'uno', 'dos', 'tres', 'cuatro', 'cinco', 'seis', 'siete', //
  'ocho', 'nueve', 'diez', 'once', 'doce', 'trece', 'catorce', 'quince',
  'dieciséis', 'diecisiete', 'dieciocho', 'diecinueve', 'veinte',
  'veintiuno', 'veintidós', 'veintitrés', 'veinticuatro', 'veinticinco',
  'veintiséis', 'veintisiete', 'veintiocho', 'veintinueve',
];
const _esTens = [
  '', '', '', 'treinta', 'cuarenta', 'cincuenta', 'sesenta', 'setenta', //
  'ochenta', 'noventa',
];
const _esHundreds = [
  '',
  'ciento',
  'doscientos',
  'trescientos',
  'cuatrocientos',
  'quinientos',
  'seiscientos',
  'setecientos',
  'ochocientos',
  'novecientos',
];

List<String> _es(int n) {
  if (n < 30) return [_esOnes[n]];
  if (n < 100) {
    final u = n % 10;
    return [
      _esTens[n ~/ 10],
      if (u > 0) ...['y', _esOnes[u]],
    ];
  }
  if (n < 1000) {
    if (n == 100) return ['cien'];
    final rest = n % 100;
    return [_esHundreds[n ~/ 100], if (rest > 0) ..._es(rest)];
  }
  if (n < 1000000) {
    final k = n ~/ 1000, rest = n % 1000;
    return [
      if (k > 1) ..._es(k).map((w) => w == 'uno' ? 'un' : w),
      'mil',
      if (rest > 0) ..._es(rest),
    ];
  }
  final m = n ~/ 1000000, rest = n % 1000000;
  return [
    ...(m == 1 ? ['un'] : _es(m)),
    m == 1 ? 'millón' : 'millones',
    if (rest > 0) ..._es(rest),
  ];
}

// ── German: one word up to a million ────────────────────────────────────

const _deOnes = [
  'null', 'eins', 'zwei', 'drei', 'vier', 'fünf', 'sechs', 'sieben', //
  'acht', 'neun', 'zehn', 'elf', 'zwölf', 'dreizehn', 'vierzehn',
  'fünfzehn', 'sechzehn', 'siebzehn', 'achtzehn', 'neunzehn',
];
const _deTens = [
  '', '', 'zwanzig', 'dreißig', 'vierzig', 'fünfzig', 'sechzig', //
  'siebzig', 'achtzig', 'neunzig',
];

String _de(int n) {
  if (n < 20) return _deOnes[n];
  if (n < 100) {
    final u = n % 10;
    final unit = u == 1 ? 'ein' : _deOnes[u];
    return u == 0 ? _deTens[n ~/ 10] : '${unit}und${_deTens[n ~/ 10]}';
  }
  String lead(int k) => k == 1 ? 'ein' : _de(k);
  if (n < 1000) {
    final rest = n % 100;
    return '${lead(n ~/ 100)}hundert${rest == 0 ? '' : _de(rest)}';
  }
  if (n < 1000000) {
    final rest = n % 1000;
    return '${lead(n ~/ 1000)}tausend${rest == 0 ? '' : _de(rest)}';
  }
  final m = n ~/ 1000000, rest = n % 1000000;
  return '${m == 1 ? 'eine Million' : '${_de(m)} Millionen'}'
      '${rest == 0 ? '' : ' ${_de(rest)}'}';
}

// ── Italian: one word ───────────────────────────────────────────────────

const _itOnes = [
  'zero', 'uno', 'due', 'tre', 'quattro', 'cinque', 'sei', 'sette', //
  'otto', 'nove', 'dieci', 'undici', 'dodici', 'tredici', 'quattordici',
  'quindici', 'sedici', 'diciassette', 'diciotto', 'diciannove',
];
const _itTens = [
  '', '', 'venti', 'trenta', 'quaranta', 'cinquanta', 'sessanta', //
  'settanta', 'ottanta', 'novanta',
];

String _it(int n) {
  if (n < 20) return _itOnes[n];
  if (n < 100) {
    final t = _itTens[n ~/ 10], u = n % 10;
    if (u == 0) return t;
    // The tens drop their vowel before uno and otto: ventuno, trentotto.
    final stem = u == 1 || u == 8 ? t.substring(0, t.length - 1) : t;
    return '$stem${u == 3 ? 'tré' : _itOnes[u]}';
  }
  if (n < 1000) {
    final h = n ~/ 100, rest = n % 100;
    return '${h == 1 ? '' : _itOnes[h]}cento${rest == 0 ? '' : _it(rest)}';
  }
  if (n < 1000000) {
    final k = n ~/ 1000, rest = n % 1000;
    return '${k == 1 ? 'mille' : '${_it(k)}mila'}'
        '${rest == 0 ? '' : _it(rest)}';
  }
  final m = n ~/ 1000000, rest = n % 1000000;
  return '${m == 1 ? 'un milione' : '${_it(m)} milioni'}'
      '${rest == 0 ? '' : ' ${_it(rest)}'}';
}
