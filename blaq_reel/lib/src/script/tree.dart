// A scene script, read: each line's form and values, its indented lines,
// what it points at in the scene (a layer, a key, a preset, a clip), the
// role of every word on it (for highlighting and hover help), and what is
// wrong, with where and how to fix it.
import 'lexer.dart';
import 'schema.dart';

/// How bad a problem is.
enum Severity {
  /// The script cannot be read until it is fixed.
  error,

  /// It reads, but something in it does nothing or looks wrong.
  warning,
}

/// A change to the text that fixes a problem.
class TextFix {
  /// Replaces [span] with [text]; shown as [label].
  const TextFix(this.span, this.text, this.label);

  /// What it replaces.
  final Span span;

  /// What with.
  final String text;

  /// What the fix says it does: "Change to smooth".
  final String label;

  /// [source] with the fix made.
  String apply(String source) =>
      source.replaceRange(span.start, span.end, text);
}

/// A problem with the script, at [span].
class Diagnostic {
  /// A problem.
  const Diagnostic(
    this.span,
    this.message, {
    this.severity = Severity.error,
    this.fix,
  });

  /// Where.
  final Span span;

  /// What, in a sentence.
  final String message;

  /// How bad.
  final Severity severity;

  /// A quick fix, when there is one.
  final TextFix? fix;

  @override
  String toString() => '${severity.name} ${span.start}-${span.end}: $message';
}

/// What a word on a line is, for highlighting.
enum Role {
  /// A line's own word or a clause's: `at`, `ease`, `turn x`.
  keyword,

  /// A word from a list: `smooth`, `ghost`.
  choice,

  /// A number, a time, an angle, a percent, a size.
  number,

  /// Words in quotes.
  text,

  /// A colour.
  colour,

  /// A name: a screen, a widget's type, an id.
  name,

  /// Something that does not belong.
  error,
}

/// One word on a line, what it is and what it means.
class TokenRole {
  /// [span] plays [role], meaning [about].
  const TokenRole(this.span, this.role, [this.about = '']);

  /// Where.
  final Span span;

  /// What it is.
  final Role role;

  /// Its help, for hover.
  final String about;
}

/// What a line points at in the scene.
enum TargetKind {
  /// The layer itself (its first line, or one of its settings).
  layer,

  /// A keyframe of the layer's own (an `at` line).
  key,

  /// A key of a part's path (an `at … move` line).
  path,

  /// A preset dropped on the layer.
  preset,

  /// An action clip on the layer's row.
  action,

  /// The scene itself, or a key inside a preset.
  scene,

  /// A film's own setting: its frame, its ground, its music.
  film,

  /// The join between two scenes of a film ([ScriptTarget.index] is which).
  join,

  /// A sound: [ScriptTarget.layer] is `music`, `cue` or `voice`, and
  /// [ScriptTarget.index] which of those in its film's or scene's sound.
  sound,

  /// The film's export, or a line in it.
  export,

  /// A note pin: [ScriptTarget.layer] is its id, [ScriptTarget.index] its
  /// place among its film's or scene's notes.
  note,
}

/// What a line points at: layer [layer] of scene [scene], and the key at
/// [t], or preset or clip [index].
class ScriptTarget {
  /// A target.
  const ScriptTarget(
    this.kind,
    this.layer, {
    this.t,
    this.index,
    this.scene = 0,
  });

  /// What it is.
  final TargetKind kind;

  /// The layer's id; empty for the scene.
  final String layer;

  /// For a key, when.
  final double? t;

  /// For a preset or a clip, which one on the layer; for a join, which.
  final int? index;

  /// Which scene of the film (0 in a lone scene's file); -1 for the film
  /// level (its titles and settings).
  final int scene;

  @override
  String toString() =>
      'ScriptTarget($kind, $layer, t: $t, index: $index, scene: $scene)';
}

/// One line of the script, read.
class ScriptLine {
  /// A line of [form], with [values] by slot and clause id.
  ScriptLine(
    this.form, {
    Map<String, Object?>? values,
    List<ScriptLine>? children,
    this.line = -1,
    this.span = const Span(0, 0),
    Map<String, Span>? spans,
  }) : values = values ?? {},
       children = children ?? [],
       spans = spans ?? {};

  /// What kind of line it is.
  final LineForm form;

  /// Its values: a slot's under its id, a clause's under the clause's id.
  /// Numbers are doubles (integers ints), names and texts strings, a
  /// choice its word, a colour its packed ARGB int, colours a list of
  /// them, a size `(w, h)`, a vector a list of three doubles.
  final Map<String, Object?> values;

  /// The lines indented under it.
  final List<ScriptLine> children;

  /// Which line of the file it is, from 0 (-1 when built, not read).
  final int line;

  /// Where its words are in the file.
  final Span span;

  /// Where each value is in the file, by the same ids as [values].
  final Map<String, Span> spans;

  /// What it points at in the scene; set once the whole file is read.
  ScriptTarget? target;

  /// Whether [id] has a value.
  bool has(String id) => values.containsKey(id);

  /// Value [id] as a double.
  double dbl(String id) => (values[id]! as num).toDouble();

  /// Value [id] as a string.
  String str(String id) => values[id]! as String;

  /// The indented lines of form [id].
  Iterable<ScriptLine> childrenOf(String id) =>
      children.where((c) => c.form.id == id);

  /// The first indented line of form [id], or null.
  ScriptLine? child(String id) {
    for (final c in children) {
      if (c.form.id == id) return c;
    }
    return null;
  }
}

/// A script, read: its first line, every line, and its problems.
class ScriptDoc {
  /// A read script.
  ScriptDoc({
    required this.source,
    required this.lexed,
    required this.root,
    required this.lines,
    required this.diagnostics,
    required this.roles,
    required this.blockOf,
  });

  /// The text it was read from.
  final String source;

  /// Each line of the file, as written.
  final List<LexLine> lexed;

  /// The `scene` (or `film`) line, holding everything; null when the file
  /// has none.
  final ScriptLine? root;

  /// Every line read, by its line in the file (null for blank lines,
  /// notes and lines that could not be read).
  final List<ScriptLine?> lines;

  /// What is wrong.
  final List<Diagnostic> diagnostics;

  /// Every word's role, by line.
  final List<List<TokenRole>> roles;

  /// For each line of the file, the block it sits in (by indent), or null.
  final List<String?> blockOf;

  /// Whether nothing stops it being read.
  bool get ok => !diagnostics.any((d) => d.severity == Severity.error);

  /// The errors alone.
  Iterable<Diagnostic> get errors =>
      diagnostics.where((d) => d.severity == Severity.error);

  /// Which line [offset] falls on.
  int lineAt(int offset) {
    for (final l in lexed) {
      if (offset <= l.end) return l.index;
    }
    return lexed.length - 1;
  }

  /// `line:column` (from 1) for [offset].
  String where(int offset) {
    final l = lexed[lineAt(offset)];
    return '${l.index + 1}:${offset - l.start + 1}';
  }
}
