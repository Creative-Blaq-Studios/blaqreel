// The scene script's words, line by line: how far a line is indented, and
// the words, numbers, quoted text and colours on it, each with where it
// sits in the file. Pure Dart: the language server reads it outside
// Flutter.

/// A stretch of the file: from [start] to [end], offsets in UTF-16 code
/// units (what Dart strings and the language server protocol both count).
class Span {
  /// From [start] up to (not including) [end].
  const Span(this.start, this.end);

  /// Where it starts.
  final int start;

  /// Where it ends.
  final int end;

  /// How long it is.
  int get length => end - start;

  /// Whether [offset] falls inside it, or just after its end.
  bool touches(int offset) => offset >= start && offset <= end;

  /// From the start of this to the end of [other].
  Span to(Span other) => Span(start, other.end);

  @override
  bool operator ==(Object other) =>
      other is Span && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'Span($start, $end)';
}

/// What a token is.
enum TokenKind {
  /// A bare word: `at`, `ease`, `SayItTranscript`, `say-it-live`.
  word,

  /// A number, with whatever is written straight after it: `1.2s`, `18°`,
  /// `40%`, `-110`, `1080×1920`.
  number,

  /// Words in double quotes.
  text,

  /// `#` and what follows: a colour (`#FF6B00`) or a match (`#2`).
  hash,

  /// Anything else: an error.
  junk,
}

/// One token on a line.
class Token {
  /// A token of [kind] at [span], written [raw].
  const Token(this.kind, this.span, this.raw, {this.value, this.unit = ''});

  /// What it is.
  final TokenKind kind;

  /// Where it sits.
  final Span span;

  /// Its characters as written.
  final String raw;

  /// For text, the words with their escapes read; for a number, the digits
  /// (and sign and point) without the unit.
  final String? value;

  /// For a number, what follows the digits: `s`, `°`, `deg`, `%`, `×1920`.
  final String unit;

  /// Whether it is the bare word [w].
  bool isWord(String w) => kind == TokenKind.word && raw == w;

  @override
  String toString() => 'Token($kind, $raw)';
}

/// One line of the file, read.
class LexLine {
  /// Line [index], [indent] spaces in.
  LexLine({
    required this.index,
    required this.start,
    required this.end,
    required this.indent,
    required this.tokens,
    this.comment = false,
    this.problem,
  });

  /// Which line, from 0.
  final int index;

  /// Where the line starts and ends in the file (before its newline).
  final int start, end;

  /// How many spaces it starts with.
  final int indent;

  /// What is on it (none for a blank line or a note).
  final List<Token> tokens;

  /// Whether it is a note (`// …`), which nothing reads.
  final bool comment;

  /// What is wrong with how it is written, if anything (a tab, an
  /// unclosed quote), and where.
  final (String, Span)? problem;

  /// Whether nothing is on it.
  bool get blank => tokens.isEmpty && !comment;
}

final _wordStart = RegExp(r'[A-Za-z_]');
// A colon goes inside a word (`kokoro:af_heart`, a voice's id), not at its
// start.
final _wordChar = RegExp(r'[A-Za-z0-9_.:\-]');
final _digit = RegExp(r'[0-9]');

/// Reads [source] into lines.
List<LexLine> lex(String source) {
  final out = <LexLine>[];
  var start = 0;
  var index = 0;
  while (start <= source.length) {
    var end = source.indexOf('\n', start);
    if (end < 0) end = source.length;
    var lineEnd = end;
    if (lineEnd > start && source.codeUnitAt(lineEnd - 1) == 13) lineEnd--;
    out.add(_lexLine(source, index, start, lineEnd));
    index++;
    if (end >= source.length) break;
    start = end + 1;
  }
  return out;
}

LexLine _lexLine(String s, int index, int start, int end) {
  var i = start;
  (String, Span)? problem;
  while (i < end && (s[i] == ' ' || s[i] == '\t')) {
    if (s[i] == '\t' && problem == null) {
      problem = (
        'Indent with spaces, two for each step in, not a tab.',
        Span(i, i + 1),
      );
    }
    i++;
  }
  final indent = i - start;
  if (i + 1 < end && s[i] == '/' && s[i + 1] == '/') {
    return LexLine(
      index: index,
      start: start,
      end: end,
      indent: indent,
      tokens: const [],
      comment: true,
      problem: problem,
    );
  }
  final tokens = <Token>[];
  while (i < end) {
    final c = s[i];
    if (c == ' ' || c == '\t') {
      i++;
      continue;
    }
    final from = i;
    if (c == '"') {
      final buf = StringBuffer();
      i++;
      var closed = false;
      while (i < end) {
        final d = s[i];
        if (d == '\\' && i + 1 < end) {
          final e = s[i + 1];
          buf.write(switch (e) {
            'n' => '\n',
            't' => '\t',
            _ => e,
          });
          i += 2;
          continue;
        }
        if (d == '"') {
          closed = true;
          i++;
          break;
        }
        buf.write(d);
        i++;
      }
      if (!closed) {
        problem ??= ('These words have no closing quote.', Span(from, end));
      }
      tokens.add(
        Token(
          TokenKind.text,
          Span(from, i),
          s.substring(from, i),
          value: buf.toString(),
        ),
      );
      continue;
    }
    if (c == '#') {
      i++;
      while (i < end && RegExp(r'[0-9A-Za-z]').hasMatch(s[i])) {
        i++;
      }
      tokens.add(Token(TokenKind.hash, Span(from, i), s.substring(from, i)));
      continue;
    }
    final negative = c == '-' && i + 1 < end && _digit.hasMatch(s[i + 1]);
    if (_digit.hasMatch(c) || negative) {
      i++;
      while (i < end && _digit.hasMatch(s[i])) {
        i++;
      }
      if (i + 1 < end && s[i] == '.' && _digit.hasMatch(s[i + 1])) {
        i++;
        while (i < end && _digit.hasMatch(s[i])) {
          i++;
        }
      }
      final digits = s.substring(from, i);
      final unitFrom = i;
      while (i < end && s[i] != ' ' && s[i] != '\t' && s[i] != '"') {
        i++;
      }
      tokens.add(
        Token(
          TokenKind.number,
          Span(from, i),
          s.substring(from, i),
          value: digits,
          unit: s.substring(unitFrom, i),
        ),
      );
      continue;
    }
    if (_wordStart.hasMatch(c)) {
      i++;
      while (i < end && _wordChar.hasMatch(s[i])) {
        i++;
      }
      tokens.add(Token(TokenKind.word, Span(from, i), s.substring(from, i)));
      continue;
    }
    i++;
    while (i < end && s[i] != ' ' && s[i] != '\t' && s[i] != '"') {
      i++;
    }
    tokens.add(Token(TokenKind.junk, Span(from, i), s.substring(from, i)));
  }
  return LexLine(
    index: index,
    start: start,
    end: end,
    indent: indent,
    tokens: tokens,
    problem: problem,
  );
}

/// [text] in double quotes, with `"`, `\` and line breaks escaped.
String quote(String text) {
  final b = StringBuffer('"');
  for (final ch in text.split('')) {
    b.write(switch (ch) {
      '"' => r'\"',
      r'\' => r'\\',
      '\n' => r'\n',
      '\t' => r'\t',
      _ => ch,
    });
  }
  b.write('"');
  return b.toString();
}

/// Whether [s] can be written bare, as a word.
bool isBareWord(String s) =>
    s.isNotEmpty &&
    _wordStart.hasMatch(s[0]) &&
    s.split('').every(_wordChar.hasMatch);
