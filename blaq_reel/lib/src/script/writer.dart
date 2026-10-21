// Writes script lines as text, always the same way: two spaces for each
// step in, a line's own words, its values, then its clauses in the order
// the schema lists them, and a blank line before each camera, words,
// phone and part. So the same scene always gives the same file.
import '../doc/prop.dart' show argbHex;
import 'lexer.dart';
import 'numbers.dart';
import 'schema.dart';
import 'tree.dart';

/// [root] and everything under it, as the script's text.
String writeScript(ScriptLine root) {
  final out = StringBuffer();
  void line(ScriptLine l, int level, {required bool first}) {
    // A camera, words, the phone or a part stand apart, unless first in
    // their block.
    if (l.form.blankBefore && !first) out.writeln();
    out
      ..write('  ' * level)
      ..writeln(writeLine(l));
    for (var i = 0; i < l.children.length; i++) {
      line(l.children[i], level + 1, first: i == 0);
    }
  }

  line(root, 0, first: true);
  return out.toString();
}

/// One line's words, without its indent.
String writeLine(ScriptLine l) {
  final f = l.form;
  final words = <String>[...f.head];
  for (final s in f.args) {
    if (!l.values.containsKey(s.id)) continue;
    words.add(writeValue(s.kind, l.values[s.id]));
  }
  for (final c in f.clauses) {
    if (!l.values.containsKey(c.id)) continue;
    words
      ..addAll(c.words)
      ..add(writeValue(c.slot.kind, l.values[c.id]));
  }
  return words.join(' ');
}

/// A value of [kind] as the script writes it.
String writeValue(SlotKind kind, Object? v) => switch (kind) {
  SlotKind.text => quote(v! as String),
  SlotKind.name => isBareWord(v! as String) ? v as String : quote(v as String),
  SlotKind.time => '${fmtNum(v! as double)}s',
  SlotKind.angle => '${fmtNum(v! as double)}°',
  SlotKind.percent => '${fmtPercent(v! as double)}%',
  SlotKind.number => fmtNum(v! as double),
  SlotKind.integer => '$v',
  SlotKind.colour => argbHex(v! as int),
  SlotKind.colours =>
    (v! as List<int>).isEmpty
        ? 'none'
        : [for (final c in v as List<int>) argbHex(c)].join(' '),
  SlotKind.size => _size(v! as (int, int)),
  SlotKind.ordinal => '#$v',
  SlotKind.choice => v! as String,
  SlotKind.vector => [for (final n in v! as List<double>) fmtNum(n)].join(' '),
  SlotKind.tint => _tint(v! as int),
};

String _size((int, int) s) => '${s.$1}×${s.$2}';

String _tint(int argb) =>
    '${argbHex(argb | 0xFF000000)} ${fmtAlpha((argb >> 24) & 0xFF)}%';
