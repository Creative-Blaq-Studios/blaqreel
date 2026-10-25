// Reads a scene script into lines (ScriptLine), checked against the one
// list of words (ReelSchema): which block each line is in comes from its
// indent, which line it is from its first words, and its values from the
// slots and clauses its form allows. Every problem has its place and, when
// the script can guess what was meant, a quick fix.
import '../doc/action.dart';
import '../doc/leave.dart';
import '../doc/words.dart' show heldParts, stretchIndex;
import 'lexer.dart';
import 'numbers.dart';
import 'schema.dart';
import 'tree.dart';

/// Reads [source].
ScriptDoc parseScript(String source) => _Parser(source).run();

/// A suggestion of what can come next at a point on a line.
class Suggestion {
  /// [label] (what is inserted), meaning [about].
  const Suggestion(this.label, this.about, {this.kind = SuggestionKind.word});

  /// The words.
  final String label;

  /// What they mean.
  final String about;

  /// What they are.
  final SuggestionKind kind;

  @override
  String toString() => 'Suggestion($label)';
}

/// What a suggestion is.
enum SuggestionKind {
  /// A line's first words.
  line,

  /// A clause's words.
  clause,

  /// A value from a list.
  value,

  /// Anything else.
  word,
}

/// The run of one line through its form: its values, the role of each
/// word, its problems, and (read up to a point) what could come next.
class LineRun {
  /// The line's form, once its first words are known.
  LineForm? form;

  /// Its values, by slot and clause id.
  final values = <String, Object?>{};

  /// Where each value is.
  final spans = <String, Span>{};

  /// Each word's role.
  final roles = <TokenRole>[];

  /// What is wrong.
  final problems = <Diagnostic>[];

  /// What could come next where the words ran out.
  List<Suggestion> next = const [];
}

/// Runs [tokens] through [block]: a line's form and values. With
/// [partial], the words are only those before a cursor, and [LineRun.next]
/// says what could follow them.
LineRun runLine(
  List<Token> tokens,
  BlockSchema block, {
  bool partial = false,
  Span? lineSpan,
}) {
  final run = LineRun();
  final endSpan = tokens.isEmpty
      ? (lineSpan ?? const Span(0, 0))
      : Span(tokens.last.span.end, tokens.last.span.end);
  // ── The first words: the longest head that matches ───────────────────
  LineForm? form;
  for (final f in block.forms) {
    if (f.head.length > tokens.length) continue;
    var ok = true;
    for (var k = 0; k < f.head.length; k++) {
      if (!tokens[k].isWord(f.head[k])) {
        ok = false;
        break;
      }
    }
    if (ok && (form == null || f.head.length > form.head.length)) form = f;
  }
  // A longer head still being typed wins in a partial run.
  if (partial) {
    final words = <String>[];
    for (final t in tokens) {
      if (t.kind != TokenKind.word) break;
      words.add(t.raw);
    }
    final longer = [
      for (final f in block.forms)
        if (f.head.length > words.length &&
            _startsWith(f.head, words) &&
            words.length >= (form?.head.length ?? 0) &&
            words.length == tokens.length)
          f,
    ];
    if (longer.isNotEmpty &&
        (form == null || words.length == form.head.length)) {
      run.next = [
        for (final f in longer)
          Suggestion(
            f.head.sublist(words.length).join(' '),
            f.about,
            kind: SuggestionKind.line,
          ),
        if (form != null) ..._afterHead(form),
      ];
      if (form == null) return run;
    }
  }
  if (form == null) {
    if (partial) return run;
    final first = tokens.first;
    if (first.kind != TokenKind.word) {
      run.problems.add(
        Diagnostic(
          first.span,
          'A line starts with a word. In ${block.about}, a line starts with '
          '${_list(block.forms.map((f) => f.label))}.',
        ),
      );
      run.roles.add(TokenRole(first.span, Role.error));
      return run;
    }
    // Part of a longer head?
    final starts = [
      for (final f in block.forms)
        if (f.head.length > 1 && f.head.first == first.raw) f,
    ];
    if (starts.isNotEmpty &&
        tokens.length > 1 &&
        tokens[1].kind == TokenKind.word) {
      final both = first.span.to(tokens[1].span);
      final guess = closest('${first.raw} ${tokens[1].raw}', [
        for (final f in starts) f.label,
      ]);
      if (guess != null) {
        run.problems.add(
          Diagnostic(
            both,
            'Unknown “${first.raw} ${tokens[1].raw}” in ${block.about}. '
            'Did you mean $guess?',
            fix: TextFix(both, guess, 'Change to $guess'),
          ),
        );
        run.roles.add(TokenRole(both, Role.error));
        return run;
      }
    }
    if (starts.isNotEmpty) {
      run.problems.add(
        Diagnostic(
          tokens.length > 1 ? tokens[1].span : first.span,
          '“${first.raw}” goes on: ${_list(starts.map((f) => f.label))}.',
        ),
      );
      run.roles.add(TokenRole(first.span, Role.error));
      return run;
    }
    final labels = [for (final f in block.forms) f.label];
    final two = tokens.length > 1 && tokens[1].kind == TokenKind.word
        ? '${first.raw} ${tokens[1].raw}'
        : null;
    var guess = two == null ? null : closest(two, labels);
    var span = guess == null ? first.span : first.span.to(tokens[1].span);
    guess ??= closest(first.raw, labels);
    if (guess == null || !guess.contains(' ')) span = first.span;
    run.problems.add(
      Diagnostic(
        span,
        guess != null
            ? 'Unknown “${first.raw}” in ${block.about}. Did you mean $guess?'
            : 'Unknown “${first.raw}” in ${block.about}: a line there starts '
                  'with ${_list(labels)}.',
        fix: guess == null ? null : TextFix(span, guess, 'Change to $guess'),
      ),
    );
    run.roles.add(TokenRole(first.span, Role.error));
    return run;
  }
  run.form = form;
  for (var k = 0; k < form.head.length; k++) {
    run.roles.add(TokenRole(tokens[k].span, Role.keyword, form.about));
  }
  var i = form.head.length;
  // ── Its own values ───────────────────────────────────────────────────
  for (final slot in form.args) {
    if (i >= tokens.length) {
      if (partial) {
        run.next = [
          ..._slotSuggestions(slot),
          if (slot.optional) ..._clauseSuggestions(form, run.values),
        ];
        return run;
      }
      if (!slot.optional) {
        run.problems.add(
          Diagnostic(
            tokens.isEmpty ? endSpan : tokens.last.span,
            '“${form.label}” needs ${slot.example}: '
            '${slot.about.toLowerCase().replaceFirst(RegExp(r'\.$'), '')}.',
          ),
        );
        return run;
      }
      break;
    }
    // An optional value never takes a word that starts one of the line's
    // clauses (`appear bloom at 0.2s`: at is the clause).
    if (slot.optional &&
        (!_fits(slot, tokens[i]) ||
            form.clauses.any((c) => tokens[i].isWord(c.words.first)))) {
      continue;
    }
    final read = _readSlot(slot, tokens, i, run, noun: slot.id);
    if (read < 0) return run;
    i = read;
    // A list of words can go on: offer the rest of it, then the clauses.
    if (partial && i >= tokens.length && slot.kind == SlotKind.choices) {
      final have = run.values[slot.id]! as List<String>;
      run.next = [
        for (final c in slot.choices)
          if (!have.contains(c.word))
            Suggestion(c.word, c.about, kind: SuggestionKind.value),
        ..._clauseSuggestions(form, run.values),
      ];
      return run;
    }
  }
  // ── Its clauses ──────────────────────────────────────────────────────
  while (i < tokens.length) {
    final t = tokens[i];
    final open = [
      for (final c in form.clauses)
        if (!run.values.containsKey(c.id)) c,
    ];
    if (t.kind != TokenKind.word) {
      run.problems.add(
        Diagnostic(
          t.span,
          form.clauses.isEmpty
              ? '“${form.label}” takes nothing more here.'
              : 'Expected ${_list(open.map((c) => c.label))} here, not '
                    '“${t.raw}”.',
        ),
      );
      run.roles.add(TokenRole(t.span, Role.error));
      return run;
    }
    Clause? clause;
    for (final c in form.clauses) {
      if (i + c.words.length > tokens.length) continue;
      var ok = true;
      for (var k = 0; k < c.words.length; k++) {
        if (!tokens[i + k].isWord(c.words[k])) {
          ok = false;
          break;
        }
      }
      if (ok && (clause == null || c.words.length > clause.words.length)) {
        clause = c;
      }
    }
    if (clause == null) {
      final goesOn = [
        for (final c in open)
          if (c.words.length > 1 && c.words.first == t.raw) c,
      ];
      if (partial && i == tokens.length - 1 && goesOn.isNotEmpty) {
        run.roles.add(TokenRole(t.span, Role.keyword, goesOn.first.about));
        run.next = [
          for (final c in goesOn)
            Suggestion(
              c.words.sublist(1).join(' '),
              c.about,
              kind: SuggestionKind.clause,
            ),
        ];
        return run;
      }
      if (goesOn.isNotEmpty) {
        run.problems.add(
          Diagnostic(
            i + 1 < tokens.length ? t.span.to(tokens[i + 1].span) : t.span,
            '“${t.raw}” goes on: ${_list(goesOn.map((c) => c.label))}.',
          ),
        );
        run.roles.add(TokenRole(t.span, Role.error));
        return run;
      }
      final used = [
        for (final c in form.clauses)
          if (run.values.containsKey(c.id) && c.words.first == t.raw) c,
      ];
      if (used.isNotEmpty) {
        run.problems.add(
          Diagnostic(
            t.span,
            '“${used.first.label}” is set twice on this line.',
          ),
        );
        run.roles.add(TokenRole(t.span, Role.error));
        return run;
      }
      final labels = [for (final c in open) c.label];
      final guess = closest(t.raw, labels);
      run.problems.add(
        Diagnostic(
          t.span,
          form.clauses.isEmpty
              ? '“${form.label}” takes nothing more, not “${t.raw}”.'
              : guess != null
              ? 'Unknown “${t.raw}” after “${form.label}”. Did you mean $guess?'
              : 'Unknown “${t.raw}” after “${form.label}”: it takes '
                    '${_list(labels)}.',
          fix: guess == null
              ? null
              : TextFix(t.span, guess, 'Change to $guess'),
        ),
      );
      run.roles.add(TokenRole(t.span, Role.error));
      return run;
    }
    if (run.values.containsKey(clause.id)) {
      run.problems.add(
        Diagnostic(t.span, '“${clause.label}” is set twice on this line.'),
      );
      return run;
    }
    for (var k = 0; k < clause.words.length; k++) {
      run.roles.add(TokenRole(tokens[i + k].span, Role.keyword, clause.about));
    }
    i += clause.words.length;
    if (i >= tokens.length) {
      if (partial) {
        run.next = _slotSuggestions(clause.slot);
        return run;
      }
      run.problems.add(
        Diagnostic(
          tokens[i - 1].span,
          '“${clause.label}” needs ${clause.slot.example}.',
        ),
      );
      return run;
    }
    final read = _readSlot(
      clause.slot,
      tokens,
      i,
      run,
      id: clause.id,
      noun: clause.id,
    );
    if (read < 0) return run;
    i = read;
  }
  if (partial) {
    run.next = _clauseSuggestions(form, run.values);
    return run;
  }
  for (final c in form.clauses) {
    if (c.required && !run.values.containsKey(c.id)) {
      run.problems.add(
        Diagnostic(
          tokens.first.span.to(tokens.last.span),
          '“${form.label}” needs “${c.label}”: ${c.about.toLowerCase()}',
        ),
      );
    }
  }
  return run;
}

List<Suggestion> _afterHead(LineForm form) => [
  if (form.args.isNotEmpty) ..._slotSuggestions(form.args.first),
  if (form.args.isEmpty || form.args.first.optional)
    ..._clauseSuggestions(form, const {}),
];

List<Suggestion> _slotSuggestions(Slot slot) => [
  for (final c in slot.choices)
    Suggestion(c.word, c.about, kind: SuggestionKind.value),
];

List<Suggestion> _clauseSuggestions(LineForm form, Map<String, Object?> have) {
  // A key line of a part offers its path first, or its looks, not both.
  final path = have.containsKey('move');
  final looks = have.keys.any((k) => _looks.contains(k));
  return [
    for (final c in form.clauses)
      if (!have.containsKey(c.id) &&
          !(path && c.prop != null) &&
          !(looks && _pathClauses.contains(c.id)))
        Suggestion(c.label, c.about, kind: SuggestionKind.clause),
  ];
}

const _pathClauses = {'move', 'bend', 'in', 'out'};
const _looks = {
  'rotateX',
  'rotateY',
  'rotateZ',
  'scale',
  'opacity',
  'tint',
  'blur',
  'radius',
};

bool _startsWith(List<String> head, List<String> words) {
  if (words.length > head.length) return false;
  for (var k = 0; k < words.length; k++) {
    if (head[k] != words[k]) return false;
  }
  return true;
}

/// Whether [t] could start a value of [slot] (for an optional one).
bool _fits(Slot slot, Token t) => switch (slot.kind) {
  SlotKind.text => t.kind == TokenKind.text,
  SlotKind.ordinal => t.kind == TokenKind.hash,
  SlotKind.name => t.kind == TokenKind.word || t.kind == TokenKind.text,
  SlotKind.colour ||
  SlotKind.tint ||
  SlotKind.colours => t.kind == TokenKind.hash,
  SlotKind.choice || SlotKind.choices => t.kind == TokenKind.word,
  _ => t.kind == TokenKind.number,
};

final _hex = RegExp(r'^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$');
final _sizeUnit = RegExp(r'^[x×]([0-9]+)$');
final _aspectUnit = RegExp(r'^:([0-9]+)$');

/// Reads [slot]'s value from [tokens] at [i] into [run], under [id] (the
/// slot's own id when null). The index after it, or -1 on a problem.
int _readSlot(
  Slot slot,
  List<Token> tokens,
  int i,
  LineRun run, {
  String? id,
  required String noun,
}) {
  final key = id ?? slot.id;
  final t = tokens[i];
  void role(Role r, [Token? tok]) =>
      run.roles.add(TokenRole((tok ?? t).span, r, slot.about));
  int fail(String message, {TextFix? fix, Span? span}) {
    run.problems.add(Diagnostic(span ?? t.span, message, fix: fix));
    run.roles.add(TokenRole(span ?? t.span, Role.error, slot.about));
    return -1;
  }

  int put(Object? value, Span span, Role r) {
    run.values[key] = value;
    run.spans[key] = span;
    role(r);
    return i + 1;
  }

  switch (slot.kind) {
    case SlotKind.text:
      if (t.kind == TokenKind.text) return put(t.value, t.span, Role.text);
      if (t.kind == TokenKind.word) {
        return fail(
          'Put the words in quotes: "${t.raw}".',
          fix: TextFix(t.span, quote(t.raw), 'Put it in quotes'),
        );
      }
      return fail('Expected ${slot.example}, not “${t.raw}”.');
    case SlotKind.name:
      if (t.kind == TokenKind.word) return put(t.raw, t.span, Role.name);
      if (t.kind == TokenKind.text) return put(t.value, t.span, Role.name);
      return fail('Expected ${slot.example}, not “${t.raw}”.');
    case SlotKind.time:
      if (t.kind != TokenKind.number) {
        return fail('Expected ${slot.example}, not “${t.raw}”.');
      }
      if (t.unit == 's') {
        return put(double.parse(t.value!), t.span, Role.number);
      }
      if (t.unit.isEmpty) {
        return fail(
          'Write the time with its unit: ${t.raw}s.',
          fix: TextFix(t.span, '${t.raw}s', 'Add the s'),
        );
      }
      return fail(
        '“${t.raw}” is not a time: times are in seconds, like ${t.value}s.',
        fix: TextFix(t.span, '${t.value}s', 'Change to ${t.value}s'),
      );
    case SlotKind.angle:
      if (t.kind != TokenKind.number) {
        return fail('Expected ${slot.example}, not “${t.raw}”.');
      }
      if (t.unit.isEmpty || t.unit == '°' || t.unit == 'deg') {
        return put(double.parse(t.value!), t.span, Role.number);
      }
      return fail(
        '“${t.raw}” is not an angle: angles are in degrees, like ${t.value}°.',
        fix: TextFix(t.span, '${t.value}°', 'Change to ${t.value}°'),
      );
    case SlotKind.percent:
      if (t.kind != TokenKind.number) {
        return fail('Expected ${slot.example}, not “${t.raw}”.');
      }
      if (t.unit == '%') {
        return put(percentToFactor(t.value!), t.span, Role.number);
      }
      return fail(
        'Write it as a percent: ${t.value}%.',
        fix: TextFix(t.span, '${t.value}%', 'Change to ${t.value}%'),
      );
    case SlotKind.number:
      if (t.kind != TokenKind.number) {
        return fail('Expected ${slot.example}, not “${t.raw}”.');
      }
      if (t.unit.isEmpty) {
        return put(double.parse(t.value!), t.span, Role.number);
      }
      return fail(
        '“${t.raw}” should be a plain number: ${t.value}.',
        fix: TextFix(t.span, t.value!, 'Change to ${t.value}'),
      );
    case SlotKind.integer:
      if (t.kind == TokenKind.number && t.unit.isEmpty) {
        final n = int.tryParse(t.value!);
        if (n != null) return put(n, t.span, Role.number);
      }
      return fail('Expected ${slot.example}, not “${t.raw}”.');
    case SlotKind.colour:
      if (t.kind == TokenKind.hash && _hex.hasMatch(t.raw)) {
        return put(_argb(t.raw), t.span, Role.colour);
      }
      return fail(
        'A colour is # and six hex digits (eight with its alpha), like '
        '#FF6B00, not “${t.raw}”.',
      );
    case SlotKind.colours:
      if (t.isWord('none')) {
        run.values[key] = <int>[];
        run.spans[key] = t.span;
        role(Role.choice);
        return i + 1;
      }
      final out = <int>[];
      var j = i;
      while (j < tokens.length && tokens[j].kind == TokenKind.hash) {
        if (!_hex.hasMatch(tokens[j].raw)) {
          run.problems.add(
            Diagnostic(
              tokens[j].span,
              'A colour is # and six hex digits (eight with its alpha), like '
              '#E9ECF1, not “${tokens[j].raw}”.',
            ),
          );
          return -1;
        }
        out.add(_argb(tokens[j].raw));
        role(Role.colour, tokens[j]);
        j++;
      }
      if (out.isEmpty) {
        return fail('Expected ${slot.example}, not “${t.raw}”.');
      }
      run.values[key] = out;
      run.spans[key] = t.span.to(tokens[j - 1].span);
      return j;
    case SlotKind.size:
      final m = _sizeUnit.firstMatch(t.unit);
      final w = t.kind == TokenKind.number ? int.tryParse(t.value!) : null;
      if (m != null && w != null) {
        return put((w, int.parse(m.group(1)!)), t.span, Role.number);
      }
      return fail('Expected ${slot.example}, not “${t.raw}”.');
    case SlotKind.ordinal:
      final n = t.kind == TokenKind.hash
          ? int.tryParse(t.raw.substring(1))
          : null;
      if (n != null && n >= 1) return put(n, t.span, Role.number);
      return fail('Which match is # and a number from 1, like #2.');
    case SlotKind.choice:
      if (t.kind == TokenKind.word) {
        final c = slot.choice(t.raw);
        if (c != null) {
          run.values[key] = c.word;
          run.spans[key] = t.span;
          run.roles.add(TokenRole(t.span, Role.choice, c.about));
          return i + 1;
        }
      }
      final words = [for (final c in slot.choices) c.word];
      final guess = t.kind == TokenKind.word ? closest(t.raw, words) : null;
      final what = _nouns[noun] ?? noun;
      return fail(
        guess != null
            ? 'Unknown $what “${t.raw}”. Did you mean $guess?'
            : 'Unknown $what “${t.raw}”: write one of ${_list(words)}.',
        fix: guess == null ? null : TextFix(t.span, guess, 'Change to $guess'),
      );
    case SlotKind.vector:
      final out = <double>[];
      var j = i;
      while (out.length < 3 &&
          j < tokens.length &&
          tokens[j].kind == TokenKind.number) {
        if (tokens[j].unit.isNotEmpty) {
          run.problems.add(
            Diagnostic(
              tokens[j].span,
              '“${tokens[j].raw}” should be a plain number: ${tokens[j].value}.',
              fix: TextFix(
                tokens[j].span,
                tokens[j].value!,
                'Change to ${tokens[j].value}',
              ),
            ),
          );
          return -1;
        }
        out.add(double.parse(tokens[j].value!));
        role(Role.number, tokens[j]);
        j++;
      }
      if (out.length < 3) {
        return fail(
          'This needs three numbers, x y z, like 0 -10 120.',
          span: j > i ? t.span.to(tokens[j - 1].span) : t.span,
        );
      }
      run.values[key] = out;
      run.spans[key] = t.span.to(tokens[j - 1].span);
      return j;
    case SlotKind.decibels:
      if (t.kind != TokenKind.number) {
        return fail('Expected ${slot.example}, not “${t.raw}”.');
      }
      if (t.unit == 'dB') {
        return put(double.parse(t.value!), t.span, Role.number);
      }
      if (t.unit.isEmpty) {
        return fail(
          'Write the level with its unit: ${t.raw}dB.',
          fix: TextFix(t.span, '${t.raw}dB', 'Add the dB'),
        );
      }
      return fail(
        '“${t.raw}” is not a level: levels are in decibels, like '
        '${t.value}dB.',
        fix: TextFix(t.span, '${t.value}dB', 'Change to ${t.value}dB'),
      );
    case SlotKind.aspect:
      final m = _aspectUnit.firstMatch(t.unit);
      if (t.kind == TokenKind.number &&
          m != null &&
          int.tryParse(t.value!) != null) {
        final w = '${t.value}:${m.group(1)}';
        final c = slot.choice(w);
        if (slot.choices.isEmpty || c != null) {
          run.values[key] = w;
          run.spans[key] = t.span;
          run.roles.add(TokenRole(t.span, Role.choice, c?.about ?? slot.about));
          return i + 1;
        }
        return fail(
          'Unknown shape “$w”: write one of '
          '${_list(slot.choices.map((c) => c.word))}.',
        );
      }
      return fail('Expected ${slot.example}, not “${t.raw}”.');
    case SlotKind.choices:
      final words = [for (final c in slot.choices) c.word];
      final what = _nouns[noun] ?? noun;
      final out = <String>[];
      var j = i;
      while (j < tokens.length && tokens[j].kind == TokenKind.word) {
        final tok = tokens[j];
        // With no list of its own, it takes names: the kit's icons.
        final c = slot.choices.isEmpty
            ? Choice(tok.raw, slot.about)
            : slot.choice(tok.raw);
        if (c == null) {
          final guess = closest(tok.raw, words);
          // Not one of them, nor a slip of one: what follows the list.
          if (guess == null) break;
          run.problems.add(
            Diagnostic(
              tok.span,
              'Unknown $what “${tok.raw}”. Did you mean $guess?',
              fix: TextFix(tok.span, guess, 'Change to $guess'),
            ),
          );
          run.roles.add(TokenRole(tok.span, Role.error, slot.about));
          return -1;
        }
        if (out.contains(c.word)) {
          run.problems.add(
            Diagnostic(tok.span, '“${c.word}” is named twice on this line.'),
          );
          run.roles.add(TokenRole(tok.span, Role.error, slot.about));
          return -1;
        }
        out.add(c.word);
        run.roles.add(TokenRole(tok.span, Role.choice, c.about));
        j++;
      }
      if (out.isEmpty) {
        return fail('Expected ${slot.example}, not “${t.raw}”.');
      }
      run.values[key] = out;
      run.spans[key] = t.span.to(tokens[j - 1].span);
      return j;
    case SlotKind.tint:
      if (t.kind != TokenKind.hash || !_hex.hasMatch(t.raw)) {
        return fail(
          'A tint is a colour and how strong it is, like #FF6B00 40%, not '
          '“${t.raw}”.',
        );
      }
      var argb = _argb(t.raw);
      role(Role.colour);
      var j = i + 1;
      var end = t.span;
      if (j < tokens.length &&
          tokens[j].kind == TokenKind.number &&
          tokens[j].unit == '%') {
        if (t.raw.length == 9) {
          run.problems.add(
            Diagnostic(
              tokens[j].span,
              'This colour has its alpha already: give it six digits, or no '
              'percent.',
            ),
          );
          return -1;
        }
        final a = alphaOf(double.parse(tokens[j].value!));
        argb = (a << 24) | (argb & 0xFFFFFF);
        role(Role.number, tokens[j]);
        end = tokens[j].span;
        j++;
      }
      run.values[key] = argb;
      run.spans[key] = t.span.to(end);
      return j;
  }
}

const _nouns = {
  'ease': 'ease',
  'leave': 'look',
  'kind': 'kind',
  'focus': 'setting',
  'duck': 'setting',
  'captions': 'setting',
  'sound': 'sound',
  'quality': 'quality',
  'codec': 'codec',
  'layers': 'layer',
  'status': 'status',
};

int _argb(String hex) {
  var h = hex.substring(1);
  if (h.length == 6) h = '${h}FF';
  final rgba = int.parse(h, radix: 16);
  return ((rgba & 0xFF) << 24) | (rgba >> 8);
}

String _list(Iterable<String> words) {
  final w = words.toSet().toList();
  if (w.isEmpty) return 'nothing';
  if (w.length == 1) return w.first;
  return '${w.sublist(0, w.length - 1).join(', ')} or ${w.last}';
}

/// The one of [options] closest to [word] in spelling, when close enough
/// to be a slip: one letter off in a short word, two in a longer, or the
/// start of it.
String? closest(String word, Iterable<String> options) {
  String? best;
  var bestD = 1 << 30;
  final w = word.toLowerCase();
  for (final o in options) {
    final d = _distance(w, o.toLowerCase());
    if (d < bestD) {
      bestD = d;
      best = o;
    }
  }
  if (best == null) return null;
  final limit = w.length <= 4 ? 1 : (w.length <= 8 ? 2 : 3);
  if (bestD <= limit) return best;
  for (final o in options) {
    if (w.length >= 3 && o.toLowerCase().startsWith(w)) return o;
  }
  return null;
}

int _distance(String a, String b) {
  if (a == b) return 0;
  var prev = List<int>.generate(b.length + 1, (j) => j);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      cur[j] = [
        prev[j] + 1,
        cur[j - 1] + 1,
        prev[j - 1] + cost,
      ].reduce((x, y) => x < y ? x : y);
      // A swap of two letters counts as one slip.
      if (i > 1 &&
          j > 1 &&
          a[i - 1] == b[j - 2] &&
          a[i - 2] == b[j - 1] &&
          prev[j - 2] + 1 < cur[j]) {
        cur[j] = prev[j - 2] + 1;
      }
    }
    prev = cur;
  }
  return prev[b.length];
}

/// An open block on the way down the file: the line that opened it, its
/// level, and which block its indented lines are in.
class _Open {
  _Open(this.level, this.block, this.line);
  final int level;
  final String block;
  final ScriptLine? line;
}

class _Parser {
  _Parser(this.source);
  final String source;
  final diagnostics = <Diagnostic>[];

  ScriptDoc run() {
    final lexed = lex(source);
    final lines = List<ScriptLine?>.filled(lexed.length, null);
    final roles = List<List<TokenRole>>.generate(lexed.length, (_) => []);
    final blockOf = List<String?>.filled(lexed.length, null);
    final roots = <ScriptLine>[];
    final stack = <_Open>[];
    // Lines whose own lines are skipped, because the line could not be read.
    int? skipBelow;
    for (final l in lexed) {
      if (l.problem != null) {
        diagnostics.add(Diagnostic(l.problem!.$2, l.problem!.$1));
      }
      if (l.comment || l.tokens.isEmpty) continue;
      if (l.indent.isOdd) {
        diagnostics.add(
          Diagnostic(
            Span(l.start, l.start + l.indent),
            'Indent by two spaces for each step in.',
          ),
        );
      }
      final level = l.indent ~/ 2;
      if (skipBelow != null) {
        if (level > skipBelow) continue;
        skipBelow = null;
      }
      while (stack.isNotEmpty && stack.last.level >= level) {
        stack.removeLast();
      }
      final parentLevel = stack.isEmpty ? -1 : stack.last.level;
      final span = l.tokens.first.span.to(l.tokens.last.span);
      if (level > parentLevel + 1) {
        diagnostics.add(
          Diagnostic(
            span,
            parentLevel < 0
                ? 'Nothing is indented this far: a script starts with its '
                      'scene line, against the left edge.'
                : 'This line is indented too far: it belongs under nothing '
                      'above it.',
          ),
        );
        skipBelow = level - 1;
        continue;
      }
      final blockId = stack.isEmpty ? 'root' : stack.last.block;
      blockOf[l.index] = blockId;
      final block = ReelSchema.block(blockId);
      final r = runLine(l.tokens, block, lineSpan: span);
      roles[l.index] = r.roles;
      diagnostics.addAll(r.problems);
      final form = r.form;
      if (form == null) {
        skipBelow = level;
        continue;
      }
      final line = ScriptLine(
        form,
        values: r.values,
        spans: r.spans,
        line: l.index,
        span: span,
      );
      lines[l.index] = line;
      final parent = stack.isEmpty ? null : stack.last.line;
      if (parent == null) {
        roots.add(line);
      } else {
        parent.children.add(line);
      }
      if (form.opens != null) stack.add(_Open(level, form.opens!, line));
    }
    final root = roots.isEmpty ? null : roots.first;
    _check(roots, lexed);
    if (root != null) _targets(root);
    return ScriptDoc(
      source: source,
      lexed: lexed,
      root: root,
      lines: lines,
      diagnostics: diagnostics,
      roles: roles,
      blockOf: blockOf,
    );
  }

  // ── What the words alone cannot say ──────────────────────────────────

  void _check(List<ScriptLine> roots, List<LexLine> lexed) {
    if (roots.isEmpty) {
      final first = lexed.where((l) => l.tokens.isNotEmpty).firstOrNull;
      if (diagnostics.isEmpty) {
        diagnostics.add(
          Diagnostic(
            first == null ? const Span(0, 0) : first.tokens.first.span,
            'A script starts with its scene line: scene "name" 5s.',
          ),
        );
      }
      return;
    }
    for (final extra in roots.skip(1)) {
      diagnostics.add(
        Diagnostic(extra.span, 'A file holds one scene; this is a second.'),
      );
    }
    final root = roots.first;
    _onceAndOrder(root);
    if (root.form.id == 'film') {
      _film(root);
    } else {
      _scene(root);
      _oneBurst(root);
    }
  }

  /// A film: its scenes (named once each, each checked as a scene), the
  /// joins between them, its titles, and its morphs' partners.
  void _film(ScriptLine film) {
    final scenes = film.childrenOf('scene').toList();
    if (scenes.isEmpty) {
      diagnostics.add(
        Diagnostic(
          film.span,
          'A film needs a scene: add a line “scene "name" 5s” under it.',
        ),
      );
    }
    final names = <String, ScriptLine>{};
    for (final sc in scenes) {
      final name = sc.values['name'] as String?;
      if (name == null) continue;
      final had = names[name];
      if (had != null) {
        diagnostics.add(
          Diagnostic(
            sc.spans['name'] ?? sc.span,
            'Two scenes are called “$name” (the other is on line '
            '${had.line + 1}): give each its own name.',
          ),
        );
      } else {
        names[name] = sc;
      }
      for (final id in const ['size', 'fps']) {
        final l = sc.child(id);
        if (l != null) {
          diagnostics.add(
            Diagnostic(
              l.span,
              'In a film every scene has the film\'s $id: write it under '
              'film, not here.',
            ),
          );
        }
      }
      _scene(sc, inFilm: true);
    }
    _notes(film, null);
    _export(film.child('export'), names.keys.toSet());
    // Joins sit between two scenes, one at a time.
    var seenScene = false;
    ScriptLine? pending;
    for (final l in film.children) {
      if (l.form.id == 'scene') {
        seenScene = true;
        pending = null;
      } else if (l.form.id.startsWith('join:')) {
        if (!seenScene) {
          diagnostics.add(
            Diagnostic(
              l.span,
              'A join goes between two scenes: there is no scene before '
              'this one.',
            ),
          );
        } else if (pending != null) {
          diagnostics.add(
            Diagnostic(
              l.span,
              'Two joins in a row (the other is on line ${pending.line + 1}): '
              'a join goes between two scenes.',
            ),
          );
        }
        pending = l;
        final f = l.values['for'];
        if (f is double && f <= 0 && l.form.id != 'join:cut') {
          diagnostics.add(
            Diagnostic(
              l.spans['for']!,
              'A join this short is a cut: give it a length, or write cut.',
              severity: Severity.warning,
            ),
          );
        }
      }
    }
    if (pending != null) {
      diagnostics.add(
        Diagnostic(
          pending.span,
          'A join goes between two scenes: there is no scene after this one.',
        ),
      );
    }
    final titles = <String, ScriptLine>{};
    var n = 0;
    for (final t in film.childrenOf('title')) {
      final id = t.child('id')?.str('id') ?? 'title-$n';
      n++;
      final had = titles[id];
      if (had != null) {
        diagnostics.add(
          Diagnostic(
            t.child('id')?.span ?? t.span,
            'Two titles have the id “$id” (the other is on line '
            '${had.line + 1}).',
          ),
        );
      } else {
        titles[id] = t;
      }
      _layer(t, null, keysWithCorners: false);
    }
    // An iris or a wipe opens out of a part of the scene before it.
    ScriptLine? before;
    for (final l in film.children) {
      if (l.form.id == 'scene') {
        before = l;
        continue;
      }
      if (l.form.id != 'join:iris' && l.form.id != 'join:wipe') continue;
      final key = l.form.id == 'join:iris' ? 'part' : 'from';
      final name = l.values[key];
      if (name is! String) continue;
      var n = 0;
      final ids = <String>{};
      for (final ph in before?.childrenOf('phone') ?? const <ScriptLine>[]) {
        for (final part in ph.childrenOf('part')) {
          ids.add(part.child('id')?.str('id') ?? 'part-$n');
          n++;
        }
      }
      // A wipe can grow from words too (from the sparkle they hold).
      if (l.form.id == 'join:wipe') {
        var w = 0;
        for (final t in before?.children ?? const <ScriptLine>[]) {
          if (!ReelSchema.overFrame.contains(t.form.id)) continue;
          ids.add(t.child('id')?.str('id') ?? 'text-$w');
          w++;
        }
      }
      if (!ids.contains(name)) {
        diagnostics.add(
          Diagnostic(
            l.spans[key] ?? l.span,
            'The scene before has nothing called “$name”: an iris opens out '
            'of a part of the scene before it, a wipe out of a part or its '
            'words, by id.',
            severity: Severity.warning,
          ),
        );
      }
    }
    _oneBurst(film);
    _variety(film);
    // A morph name wants a partner in a scene next to it.
    for (var i = 0; i < scenes.length; i++) {
      for (final ph in scenes[i].childrenOf('phone')) {
        for (final part in ph.childrenOf('part')) {
          final m = part.child('morph');
          final name = m?.values['morph'] as String?;
          if (m == null || name == null) continue;
          bool has(int k) =>
              k >= 0 &&
              k < scenes.length &&
              scenes[k]
                  .childrenOf('phone')
                  .expand((p) => p.childrenOf('part'))
                  .any((q) => q.child('morph')?.values['morph'] == name);
          if (!has(i - 1) && !has(i + 1)) {
            diagnostics.add(
              Diagnostic(
                m.spans['morph'] ?? m.span,
                'No part in the scene before or after morphs as “$name”: '
                'give its partner the same morph name.',
                severity: Severity.warning,
              ),
            );
          }
        }
      }
    }
  }

  /// The variety rules the script can see in a film (`TECHNIQUES.md` →
  /// Variety): a join of one kind a third time in a row, a second dolly
  /// zoom, and words revealed the same way in three scenes in a row are
  /// warnings.
  void _variety(ScriptLine film) {
    void warn(ScriptLine at, String message) => diagnostics.add(
      Diagnostic(at.span, message, severity: Severity.warning),
    );
    String? lastJoin;
    var joinRun = 0;
    String? lastReveal;
    var revealRun = 0;
    var dollies = 0;
    void dolly(ScriptLine l) {
      for (final d
          in l.childrenOf('camera').expand((c) => c.childrenOf('dolly'))) {
        dollies++;
        if (dollies == 2) {
          warn(d, 'A dolly zoom is once a film, at most: it wears off fast.');
        }
      }
    }

    for (final l in film.children) {
      final id = l.form.id;
      if (id.startsWith('join:') && id != 'join:cut') {
        joinRun = id == lastJoin ? joinRun + 1 : 1;
        lastJoin = id;
        if (joinRun == 3) {
          warn(
            l,
            'A third ${id.substring(5)} in a row: vary how scenes change '
            '(a cut, a push, a blur, a morph).',
          );
        }
      } else if (id == 'scene') {
        dolly(l);
        final reveal = l
            .childrenOf('text')
            .map((t) => t.child('reveal')?.values['reveal'])
            .whereType<String>()
            .firstOrNull;
        if (reveal == null) continue;
        revealRun = reveal == lastReveal ? revealRun + 1 : 1;
        lastReveal = reveal;
        if (revealRun == 3) {
          warn(
            l.childrenOf('text').first,
            'Words revealed by $reveal in a third scene in a row: vary '
            'how they arrive.',
          );
        }
      }
    }
  }

  /// One celebration a film: every `burst` after the first is a warning;
  /// so is a second light leading in (`reveal light`).
  void _oneBurst(ScriptLine root) {
    var seen = false, lit = false;
    void walk(ScriptLine l) {
      if (l.form.id == 'reveal' && l.values['reveal'] == 'light') {
        if (lit) {
          diagnostics.add(
            Diagnostic(
              l.span,
              'A light leads in once a film: keep one, where the film opens.',
              severity: Severity.warning,
            ),
          );
        }
        lit = true;
      }
      if (l.form.id == 'burst') {
        if (seen) {
          diagnostics.add(
            Diagnostic(
              l.span,
              'A film celebrates once: keep one burst, on its one true '
              'completion.',
              severity: Severity.warning,
            ),
          );
        }
        seen = true;
      }
      for (final c in l.children) {
        walk(c);
      }
    }

    walk(root);
  }

  /// A scene: its phones, its layers' ids (once each in the scene), each
  /// layer's keys, a part's path.
  void _scene(ScriptLine scene, {bool inFilm = false}) {
    final length = scene.values['length'] as double?;
    final export = scene.child('export');
    if (inFilm && export != null) {
      diagnostics.add(
        Diagnostic(
          export.span,
          'A film is exported as a whole: write export under film, not '
          'here.',
        ),
      );
    } else if (export != null) {
      _export(export, {?scene.values['name'] as String?});
    }
    _sound(scene, length);
    final phones = scene.childrenOf('phone').toList();
    if (phones.isEmpty) {
      diagnostics.add(
        Diagnostic(
          scene.span,
          'A scene needs its phone: add a line “phone <screen>” under it.',
        ),
      );
    }
    final ground = scene.child('ground'), image = scene.child('ground-image');
    if (ground != null && image != null) {
      diagnostics.add(
        Diagnostic(
          image.span,
          'There is a “ground” line here already (line ${ground.line + 1}): '
          'a scene stands on one ground.',
        ),
      );
    }
    final ids = <String, ScriptLine>{};
    void id(ScriptLine owner, String value) {
      final had = ids[value];
      if (had != null) {
        diagnostics.add(
          Diagnostic(
            owner.child('id')?.span ?? owner.span,
            'Two layers have the id “$value” (the other is on line '
            '${had.line + 1}).',
          ),
        );
      } else {
        ids[value] = owner;
      }
    }

    var texts = 0;
    for (final t in scene.children.where(
      (c) => ReelSchema.overFrame.contains(c.form.id),
    )) {
      id(t, t.child('id')?.str('id') ?? 'text-$texts');
      texts++;
      _layer(t, length, keysWithCorners: false);
    }
    var parts = 0;
    // The parts of the phone drawn last: the ones its words can hold.
    var top = <String>{};
    final allParts = <String>{};
    final allBecomes = <ScriptLine>[];
    for (var k = 0; k < phones.length; k++) {
      final phone = phones[k];
      id(
        phone,
        phone.child('id')?.str('id') ?? (k == 0 ? 'phone' : 'phone-$k'),
      );
      _layer(phone, length, keysWithCorners: false);
      top = {};
      final becomes = <ScriptLine>[];
      for (final p in phone.childrenOf('part')) {
        final pid = p.child('id')?.str('id') ?? 'part-$parts';
        id(p, pid);
        top.add(pid);
        parts++;
        _layer(p, length);
        _path(p);
        _leaveOriginal(p);
        final b = p.child('becomes');
        if (b != null) becomes.add(b);
      }
      allBecomes.addAll(becomes);
      allParts.addAll(top);
    }
    // A part converges on another part; it flows into words or a logo.
    for (final ph in phones) {
      for (final p in ph.childrenOf('part')) {
        for (final (line, want, what) in const [
          ('converge', 'part', 'a part of the scene'),
          ('flows-into', 'over', 'words or a logo of the scene'),
          ('flows-out', 'over', 'words or a logo of the scene'),
        ]) {
          final l = p.child(line);
          final target = l?.values['target'];
          if (l == null || target is! String) continue;
          final form = ids[target]?.form.id;
          final ok = want == 'part'
              ? form == 'part'
              : ReelSchema.overFrame.contains(form);
          if (ok) continue;
          diagnostics.add(
            Diagnostic(
              l.spans['target'] ?? l.span,
              'Nothing here is called “$target”: it goes to $what, by id.',
              severity: Severity.warning,
            ),
          );
        }
      }
    }
    // A part becomes another part of the scene (of another phone, a
    // hand-off).
    for (final b in allBecomes) {
      final into = b.values['into'];
      if (into is String && !allParts.contains(into)) {
        diagnostics.add(
          Diagnostic(
            b.spans['into'] ?? b.span,
            'No part here is called “$into”: a part becomes another part of '
            'the scene, by its id (part-1).',
            severity: Severity.warning,
          ),
        );
      }
    }
    for (final t in scene.children.where(
      (c) => ReelSchema.overFrame.contains(c.form.id),
    )) {
      // A figure's plays belong to it: a ring works round an icon, a clock
      // runs, a curve draws.
      for (final (line, on, what) in const [
        ('working', 'icon', 'turns a ring round an icon'),
        ('light', 'icon', 'lights a row of icons in turn'),
        ('run', 'clock', 'runs a clock'),
        ('draw', 'curve', 'draws a curve'),
        ('into', 'ribbon', 'straightens a ribbon onto a part'),
        ('dock', 'logo', 'docks a logo into a part'),
      ]) {
        final l = t.child(line);
        if (l == null || t.form.id == on) continue;
        diagnostics.add(
          Diagnostic(
            l.span,
            '“$line” $what: on ${t.form.id == 'text' ? 'words' : 'a ${t.form.id}'} '
            'it does nothing.',
            severity: Severity.warning,
          ),
        );
      }
      final appear = t.child('appear');
      if (appear != null &&
          appear.values['appear'] == 'from' &&
          appear.values['from'] == null) {
        diagnostics.add(
          Diagnostic(
            appear.span,
            '“appear from” names the layer the logo grows out of: appear '
            'from text-0.',
            severity: Severity.warning,
          ),
        );
      }
      for (final line in ['into', 'dock']) {
        final l = t.child(line);
        final target = l?.values['target'];
        if (l != null && target is String && ids[target]?.form.id != 'part') {
          diagnostics.add(
            Diagnostic(
              l.spans['target'] ?? l.span,
              'No part here is called “$target”: it goes into a part of the '
              'scene, by id (part-0).',
              severity: Severity.warning,
            ),
          );
        }
      }
      final callout = t.child('callout');
      final target = callout?.values['target'];
      if (callout != null && target is String && ids[target] == null) {
        diagnostics.add(
          Diagnostic(
            callout.spans['target'] ?? callout.span,
            'No layer here is called “$target”: a callout points at a part, a '
            'phone or other words of the scene, by id (part-0).',
            severity: Severity.warning,
          ),
        );
      }
      final words = t.values['text'];
      if (words is! String) continue;
      final stretch = t.child('stretch');
      final letter = stretch?.values['letter'];
      if (stretch != null &&
          letter is String &&
          stretchIndex(words, letter) < 0) {
        diagnostics.add(
          Diagnostic(
            stretch.spans['letter'] ?? stretch.span,
            'The words have no “$letter” to stretch: name a letter they hold.',
            severity: Severity.warning,
          ),
        );
      }
      for (final held in heldParts(words)) {
        if (top.contains(held)) continue;
        diagnostics.add(
          Diagnostic(
            t.spans['text'] ?? t.span,
            ids[held]?.form.id == 'part'
                ? 'The words hold “$held”, a part of a phone drawn behind '
                      'another: a line holds parts of the phone drawn last.'
                : 'The words hold “$held”, but no part here has that id: '
                      'name a part of the phone by its id, [part-0].',
            severity: Severity.warning,
          ),
        );
      }
    }
    final camera = scene.child('camera');
    if (camera != null) {
      _keys(camera, length);
      for (final f in camera.childrenOf('follow')) {
        final part = f.values['part'];
        if (part is String && ids[part]?.form.id != 'part') {
          diagnostics.add(
            Diagnostic(
              f.spans['part'] ?? f.span,
              'No part here is called “$part”: the camera follows a part, by '
              'its id (part-0).',
              severity: Severity.warning,
            ),
          );
        }
      }
      for (final f in camera.childrenOf('focus-on')) {
        final on = f.values['on'];
        if (on is String && !ids.containsKey(on)) {
          diagnostics.add(
            Diagnostic(
              f.spans['on'] ?? f.span,
              'No layer here is called “$on”: focus on the phone, a part or '
              'words by their id (phone, part-0, text-1).',
              severity: Severity.warning,
            ),
          );
        }
      }
    }
    _notes(scene, length, layers: {...ids.keys, 'camera'});
  }

  /// A scene's sound: nothing set to start after the scene ends.
  void _sound(ScriptLine scene, double? length) {
    if (length == null) return;
    for (final c in scene.children) {
      final at = switch (c.form.id) {
        'music' => c.spans['from'],
        'cue' || 'cue-sound' || 'voice' => c.spans['at'],
        _ => null,
      };
      final t = switch (c.form.id) {
        'music' => c.values['from'],
        _ => c.values['at'],
      };
      if (at != null && t is double && t > length) {
        _late(at, 'It starts', length);
      }
    }
  }

  /// An export: each shape once, its nudges naming scenes there are, each
  /// scene nudged once per shape.
  void _export(ScriptLine? export, Set<String> scenes) {
    if (export == null) return;
    final blur = export.child('motion-blur');
    if (blur != null) {
      final shutter = blur.values['shutter'];
      if (shutter is double && (shutter <= 0 || shutter > 360)) {
        diagnostics.add(
          Diagnostic(
            blur.spans['shutter'] ?? blur.span,
            'A shutter is open for more than 0° and at most 360° of a frame.',
          ),
        );
      }
      final samples = blur.values['samples'];
      if (samples is int && (samples < 2 || samples > 32)) {
        diagnostics.add(
          Diagnostic(
            blur.spans['samples'] ?? blur.span,
            'A frame is drawn 2 to 32 times for its motion blur.',
          ),
        );
      }
    }
    final shapes = <String, ScriptLine>{};
    for (final f in export.childrenOf('format')) {
      final a = f.values['aspect'] as String?;
      if (a == null) continue;
      final had = shapes[a];
      if (had != null) {
        diagnostics.add(
          Diagnostic(
            f.spans['aspect'] ?? f.span,
            'There is a $a format here already (line ${had.line + 1}).',
          ),
        );
      } else {
        shapes[a] = f;
      }
      final nudged = <String, ScriptLine>{};
      for (final n in f.childrenOf('scene')) {
        final name = n.values['scene'] as String?;
        if (name == null) continue;
        if (!scenes.contains(name)) {
          diagnostics.add(
            Diagnostic(
              n.spans['scene'] ?? n.span,
              'No scene is called “$name”: a nudge names one of the '
              'film\'s scenes.',
              severity: Severity.warning,
            ),
          );
        }
        final had = nudged[name];
        if (had != null) {
          diagnostics.add(
            Diagnostic(
              n.span,
              '“$name” is nudged here already (line ${had.line + 1}).',
            ),
          );
        } else {
          nudged[name] = n;
        }
      }
    }
    for (final o in export.childrenOf('output-layers')) {
      final name = o.values['scene'] as String?;
      if (name != null && !scenes.contains(name)) {
        diagnostics.add(
          Diagnostic(
            o.spans['scene'] ?? o.span,
            'No scene is called “$name”: layers are of one of the film\'s '
            'scenes, or of the whole film.',
            severity: Severity.warning,
          ),
        );
      }
    }
    final fps = export.child('fps')?.values['fps'];
    if (fps is int && fps <= 0) {
      diagnostics.add(
        Diagnostic(
          export.child('fps')!.spans['fps']!,
          'An export needs at least one frame a second.',
        ),
      );
    }
  }

  /// The notes of [owner] (a film or a scene): ids once each, one anchor
  /// each, a layer anchor naming a layer there is ([layers], when known).
  void _notes(ScriptLine owner, double? length, {Set<String>? layers}) {
    final ids = <String, ScriptLine>{};
    var n = 0;
    final titles = owner.childrenOf('title').toList();
    final known =
        layers ??
        {
          for (var k = 0; k < titles.length; k++)
            titles[k].child('id')?.str('id') ?? 'title-$k',
        };
    for (final note in owner.childrenOf('note')) {
      final id = note.child('id')?.str('id') ?? 'note-$n';
      n++;
      final had = ids[id];
      if (had != null) {
        diagnostics.add(
          Diagnostic(
            note.child('id')?.span ?? note.span,
            'Two notes have the id “$id” (the other is on line '
            '${had.line + 1}).',
          ),
        );
      } else {
        ids[id] = note;
      }
      final anchors = [
        for (final c in note.children)
          if (c.form.id == 'on' || c.form.id == 'box' || c.form.id == 'moment')
            c,
      ];
      for (final extra in anchors.skip(1)) {
        diagnostics.add(
          Diagnostic(
            extra.span,
            'This note is pinned already (line ${anchors.first.line + 1}): a '
            'note is pinned to one layer, box or moment.',
          ),
        );
      }
      final on = note.child('on');
      final layer = on?.values['layer'] as String?;
      if (layer != null && !known.contains(layer)) {
        diagnostics.add(
          Diagnostic(
            on!.spans['layer'] ?? on.span,
            owner.form.id == 'film'
                ? 'No title is called “$layer”: a film\'s note is pinned to '
                      'one of its titles (a scene\'s layers take notes in '
                      'the scene).'
                : 'No layer in this scene is called “$layer”.',
            severity: Severity.warning,
          ),
        );
      }
      for (final c in anchors) {
        final s = c.spans['at'];
        final at = c.values['at'];
        if (s != null && at is double && length != null && at > length) {
          _late(s, 'It is pinned', length);
        }
      }
      final box = note.child('box');
      if (box != null &&
          ((box.values['w'] as double? ?? 1) <= 0 ||
              (box.values['h'] as double? ?? 1) <= 0)) {
        diagnostics.add(
          Diagnostic(
            box.span,
            'A box needs a width and a height above 0.',
            severity: Severity.warning,
          ),
        );
      }
    }
  }

  /// Lines a block may hold once, held twice.
  void _onceAndOrder(ScriptLine parent) {
    final seen = <String, ScriptLine>{};
    for (final c in parent.children) {
      if (c.form.once) {
        final had = seen[c.form.id];
        if (had != null) {
          diagnostics.add(
            Diagnostic(
              c.span,
              'There is a “${c.form.label}” line here already (line '
              '${had.line + 1}).',
            ),
          );
        }
        seen[c.form.id] = c;
      }
      if (c.form.opens != null) _onceAndOrder(c);
    }
  }

  void _layer(ScriptLine l, double? length, {bool keysWithCorners = true}) {
    _keys(l, length);
    if (!keysWithCorners) {
      for (final k in l.childrenOf('at')) {
        final s = k.spans['radius'];
        if (s != null) {
          diagnostics.add(
            Diagnostic(
              s,
              l.form.id == 'phone'
                  ? 'The phone keeps its own corners: this does nothing.'
                  : 'Words have no corners to round: this does nothing.',
              severity: Severity.warning,
            ),
          );
        }
      }
    }
    final lift = l.child('lift');
    if (lift != null &&
        lift.has('lift') &&
        length != null &&
        lift.dbl('lift') > length) {
      _late(lift.spans['lift']!, 'It lifts', length);
    }
    for (final c in l.children) {
      if (c.form.opens == 'preset') {
        final none = c.child('none');
        if (none != null && c.childrenOf('at').isNotEmpty) {
          diagnostics.add(
            Diagnostic(
              none.span,
              '“no keys” cannot sit with keys: take one or the other away.',
            ),
          );
        }
        for (final k in c.childrenOf('at')) {
          final t = k.values['t'] as double?;
          if (t != null && (t < 0 || t > 1)) {
            diagnostics.add(
              Diagnostic(
                k.spans['t']!,
                'A preset\'s keys run from 0% to 100% of it.',
                severity: Severity.warning,
              ),
            );
          }
        }
      }
      final at = c.values['at'];
      if (at is double &&
          length != null &&
          at > length &&
          c.form.opens != 'part') {
        _late(c.spans['at']!, 'It starts', length);
      }
    }
    final shows = l.child('shows');
    if (shows != null &&
        shows.has('to') &&
        shows.has('from') &&
        shows.dbl('to') < shows.dbl('from')) {
      diagnostics.add(
        Diagnostic(
          shows.spans['to']!,
          'It goes off before it comes on.',
          severity: Severity.warning,
        ),
      );
    }
  }

  void _keys(ScriptLine l, double? length) {
    for (final k in l.childrenOf('at')) {
      final t = k.values['t'] as double?;
      if (t != null && length != null && t > length) {
        _late(k.spans['t']!, 'This key is', length);
      }
    }
  }

  void _late(Span span, String what, double length) => diagnostics.add(
    Diagnostic(
      span,
      '$what after the scene ends (${fmtNum(length)}s).',
      severity: Severity.warning,
    ),
  );

  /// A part's `at` lines: a path key, or a key of its looks, not both; and
  /// the path in time order.
  void _path(ScriptLine part) {
    double? last;
    ScriptLine? lastLine;
    for (final k in part.childrenOf('at')) {
      final path = k.has('move');
      if (path) {
        final looks = [
          for (final id in _looks)
            if (k.has(id)) id,
        ];
        if (looks.isNotEmpty) {
          diagnostics.add(
            Diagnostic(
              k.spans[looks.first]!,
              'A line with move is a key of the path; put turns, scale and '
              'the look on an “at” line of their own.',
            ),
          );
        }
        final t = k.values['t'] as double?;
        if (t != null && last != null && t <= last) {
          diagnostics.add(
            Diagnostic(
              k.spans['t']!,
              'The path\'s keys go in time order: this one is at '
              '${fmtNum(t)}s, not after the one on line ${lastLine!.line + 1} '
              '(${fmtNum(last)}s).',
            ),
          );
        }
        if (t != null) {
          last = t;
          lastLine = k;
        }
      } else {
        for (final id in const ['bend', 'in', 'out']) {
          if (k.has(id)) {
            diagnostics.add(
              Diagnostic(
                k.spans[id]!,
                '“$id” bends the path, so it goes on a line with move.',
              ),
            );
          }
        }
      }
    }
  }

  /// A part that moves off its slot while leaving its original shows
  /// twice: the original stays and the copy flies.
  void _leaveOriginal(ScriptLine part) {
    final leave = part.child('leave');
    if (leave?.values['leave'] != LeaveBehind.original.word) return;
    final moves = part.childrenOf('at').any((k) {
      final v = k.values['move'];
      return v is List<double> && v.any((x) => x != 0);
    });
    if (!moves) return;
    diagnostics.add(
      Diagnostic(
        leave!.spans['leave']!,
        'This part moves off its slot, so its original stays and the screen '
        'shows it twice: leave ghost or gap, or keep it in its slot.',
        severity: Severity.warning,
      ),
    );
  }

  /// What each line points at.
  void _targets(ScriptLine root) {
    if (root.form.id != 'film') {
      _sceneTargets(root, 0);
      return;
    }
    root.target = const ScriptTarget(TargetKind.film, '', scene: -1);
    var scene = 0, join = 0, titles = 0;
    for (final c in root.children) {
      switch (c.form.id) {
        case 'scene':
          _sceneTargets(c, scene++);
        case 'title':
          _layerTargets(c, c.child('id')?.str('id') ?? 'title-$titles', -1);
          titles++;
        case final f when f.startsWith('join:'):
          // A join before the first scene belongs to none; else it hands
          // the scene before it over to the next.
          c.target = ScriptTarget(
            TargetKind.join,
            '',
            index: scene == 0 ? null : join++,
            scene: -1,
          );
        default:
          c.target = const ScriptTarget(TargetKind.film, '', scene: -1);
      }
    }
    _soundAndNoteTargets(root, -1);
  }

  /// What a film's or a scene's sound, export and note lines point at,
  /// and the lines indented under them.
  void _soundAndNoteTargets(ScriptLine owner, int scene) {
    void all(ScriptLine l, ScriptTarget t) {
      l.target = t;
      for (final c in l.children) {
        all(c, t);
      }
    }

    var music = 0, cues = 0, voice = 0, notes = 0;
    for (final c in owner.children) {
      switch (c.form.id) {
        case 'music':
          all(
            c,
            ScriptTarget(
              TargetKind.sound,
              'music',
              index: music++,
              scene: scene,
            ),
          );
        case 'cue' || 'cue-sound':
          all(
            c,
            ScriptTarget(TargetKind.sound, 'cue', index: cues++, scene: scene),
          );
        case 'voice':
          all(
            c,
            ScriptTarget(
              TargetKind.sound,
              'voice',
              index: voice++,
              scene: scene,
            ),
          );
        case 'export':
          all(c, ScriptTarget(TargetKind.export, '', scene: scene));
        case 'note':
          final id = c.child('id')?.str('id') ?? 'note-$notes';
          all(
            c,
            ScriptTarget(TargetKind.note, id, index: notes++, scene: scene),
          );
      }
    }
  }

  void _sceneTargets(ScriptLine scene, int index) {
    scene.target = ScriptTarget(TargetKind.scene, '', scene: index);
    for (final c in scene.children) {
      c.target = ScriptTarget(TargetKind.scene, '', scene: index);
    }
    final camera = scene.child('camera');
    if (camera != null) _layerTargets(camera, 'camera', index);
    var texts = 0;
    for (final t in scene.children.where(
      (c) => ReelSchema.overFrame.contains(c.form.id),
    )) {
      _layerTargets(t, t.child('id')?.str('id') ?? 'text-$texts', index);
      texts++;
    }
    var parts = 0, k = 0;
    for (final phone in scene.childrenOf('phone')) {
      _layerTargets(
        phone,
        phone.child('id')?.str('id') ?? (k == 0 ? 'phone' : 'phone-$k'),
        index,
      );
      k++;
      for (final p in phone.childrenOf('part')) {
        _layerTargets(p, p.child('id')?.str('id') ?? 'part-$parts', index);
        parts++;
      }
    }
    _soundAndNoteTargets(scene, index);
  }

  void _layerTargets(ScriptLine l, String id, int scene) {
    l.target = ScriptTarget(TargetKind.layer, id, scene: scene);
    var presets = 0, actions = 0;
    for (final c in l.children) {
      final f = c.form;
      if (f.id == 'at') {
        final t = c.values['t'] as double?;
        c.target = ScriptTarget(
          c.has('move') ? TargetKind.path : TargetKind.key,
          id,
          t: t,
          scene: scene,
        );
      } else if (f.opens == 'preset') {
        c.target = ScriptTarget(
          TargetKind.preset,
          id,
          index: presets++,
          scene: scene,
        );
        for (final k in c.children) {
          k.target = c.target;
        }
      } else if (ActionKind.values.any((k) => k.key == f.id)) {
        c.target = ScriptTarget(
          TargetKind.action,
          id,
          index: actions++,
          scene: scene,
        );
      } else if (f.opens == null) {
        c.target = ScriptTarget(TargetKind.layer, id, scene: scene);
      }
    }
  }
}
