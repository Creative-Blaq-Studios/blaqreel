// Help while writing a script, for the editor's Script pane and the
// language server alike: what can be typed at a point (autocomplete), what
// a word means (hover), and the fixes for a problem. All of it from the
// one list of words (schema.dart), through the same parser.
import 'lexer.dart';
import 'parser.dart';
import 'schema.dart';
import 'tree.dart';

/// What autocomplete offers at a point: [items], each replacing [replace].
class Completion {
  /// Suggestions for the words in [replace].
  const Completion(this.replace, this.items);

  /// The words being typed, which a chosen item replaces.
  final Span replace;

  /// What can go there.
  final List<Suggestion> items;
}

/// What autocomplete offers at [offset] in [source] (read as [doc], or
/// read afresh).
Completion complete(String source, int offset, {ScriptDoc? doc}) {
  final d = doc ?? parseScript(source);
  final none = Completion(Span(offset, offset), const []);
  final li = d.lineAt(offset);
  final l = d.lexed[li];
  if (l.comment) return none;
  final col = offset - l.start;
  final level = (col < l.indent ? col : l.indent) ~/ 2;
  final block = _blockFor(d, li, level);
  if (block == null) return none;
  final before = <Token>[];
  var prefix = '';
  var from = offset;
  for (final t in l.tokens) {
    if (t.span.end < offset) {
      before.add(t);
    } else if (t.span.start < offset && t.span.end >= offset) {
      if (t.kind == TokenKind.word || t.kind == TokenKind.junk) {
        prefix = source.substring(t.span.start, offset);
        from = t.span.start;
      } else {
        // In the middle of a number or a text: nothing to offer.
        return none;
      }
    } else if (t.span.end == offset) {
      before.add(t);
    }
  }
  final run = runLine(before, ReelSchema.block(block), partial: true);
  final p = prefix.toLowerCase();
  final items = [
    for (final s in run.next)
      if (s.label.toLowerCase().startsWith(p)) s,
  ];
  return Completion(Span(from, offset), items);
}

/// The block the line [li] would be in at [level] steps in.
String? _blockFor(ScriptDoc d, int li, int level) {
  if (level == 0) return 'root';
  for (var k = li - 1; k >= 0; k--) {
    final l = d.lexed[k];
    if (l.comment || l.tokens.isEmpty) continue;
    final at = l.indent ~/ 2;
    if (at > level - 1) continue;
    if (at < level - 1) return null;
    return d.lines[k]?.form.opens;
  }
  return null;
}

/// What the word at [offset] means, and where it is; null over nothing.
({Span span, String title, String about})? hover(
  String source,
  int offset, {
  ScriptDoc? doc,
}) {
  final d = doc ?? parseScript(source);
  final li = d.lineAt(offset);
  for (final r in d.roles[li]) {
    if (offset >= r.span.start && offset < r.span.end && r.about.isNotEmpty) {
      return (
        span: r.span,
        title: source.substring(r.span.start, r.span.end),
        about: r.about,
      );
    }
  }
  return null;
}

/// The problems at [offset] that have a quick fix.
List<Diagnostic> fixesAt(ScriptDoc doc, int offset) => [
  for (final p in doc.diagnostics)
    if (p.fix != null && p.span.touches(offset)) p,
];
