// The text side of a change Claude asks for: a list of exact
// find-and-replace edits on the `.reel` text (each find must be there
// exactly once), the lines a change touched (to light them), and the
// script as Claude is shown it (the notes' own lines left out, since a
// note is not Claude's to rewrite). Pure Dart.

/// One edit: the exact text [find], once in the script, becomes [replace].
class ScriptEdit {
  /// An edit.
  const ScriptEdit(this.find, this.replace);

  /// Reads `{"find": …, "replace": …}`.
  factory ScriptEdit.fromJson(Map<String, Object?> j) =>
      ScriptEdit(j['find'] as String? ?? '', j['replace'] as String? ?? '');

  /// The text as it is now, exactly (indents and line breaks too).
  final String find;

  /// What it becomes.
  final String replace;

  /// The edit as JSON.
  Map<String, Object?> toJson() => {'find': find, 'replace': replace};
}

/// [text] with [edits] made in order, or why they could not be: an edit
/// whose find is empty, missing or there more than once is refused, and
/// so is the whole change.
({String? text, String? error}) applyEdits(
  String text,
  List<ScriptEdit> edits,
) {
  var out = text;
  for (var i = 0; i < edits.length; i++) {
    final e = edits[i];
    final which = edits.length == 1 ? 'The edit' : 'Edit ${i + 1}';
    if (e.find.isEmpty) {
      // An empty find with text to add means "add at the end".
      if (e.replace.isEmpty) continue;
      out = out.endsWith('\n') || out.isEmpty
          ? '$out${e.replace}'
          : '$out\n${e.replace}';
      continue;
    }
    final at = out.indexOf(e.find);
    if (at < 0) {
      return (text: null, error: '$which looks for text the script lacks');
    }
    if (out.indexOf(e.find, at + 1) >= 0) {
      return (
        text: null,
        error: '$which matches more than one place in the script',
      );
    }
    out = out.replaceRange(at, at + e.find.length, e.replace);
  }
  return (text: out, error: null);
}

/// The lines (from 0) of [next] that are not in [old]: a longest common
/// run of lines matched, the rest new or changed.
Set<int> changedLines(String old, String next) {
  final a = _lines(old), b = _lines(next);
  var lo = 0;
  while (lo < a.length && lo < b.length && a[lo] == b[lo]) {
    lo++;
  }
  var ea = a.length, eb = b.length;
  while (ea > lo && eb > lo && a[ea - 1] == b[eb - 1]) {
    ea--;
    eb--;
  }
  final n = ea - lo, m = eb - lo;
  final changed = <int>{};
  if (m == 0) return changed;
  if (n == 0) return {for (var j = lo; j < eb; j++) j};
  final dp = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      dp[i][j] = a[lo + i] == b[lo + j]
          ? dp[i + 1][j + 1] + 1
          : (dp[i + 1][j] >= dp[i][j + 1] ? dp[i + 1][j] : dp[i][j + 1]);
    }
  }
  var i = 0, j = 0;
  while (j < m) {
    if (i < n && a[lo + i] == b[lo + j]) {
      i++;
      j++;
    } else if (i < n && dp[i + 1][j] >= dp[i][j + 1]) {
      i++;
    } else {
      changed.add(lo + j);
      j++;
    }
  }
  return changed;
}

/// [text] without its notes' own blocks: each `note "…"` line and the
/// lines indented under it. What Claude is shown, so it edits the scene
/// and never a note.
String withoutNoteBlocks(String text) {
  final lines = text.split('\n');
  final out = <String>[];
  int? noteIndent;
  for (final l in lines) {
    final trimmed = l.trimLeft();
    final indent = l.length - trimmed.length;
    if (noteIndent != null) {
      if (trimmed.isEmpty || indent > noteIndent) continue;
      noteIndent = null;
    }
    if (trimmed.startsWith('note ') || trimmed == 'note') {
      noteIndent = indent;
      continue;
    }
    out.add(l);
  }
  return out.join('\n');
}

List<String> _lines(String s) {
  final l = s.split('\n');
  if (l.isNotEmpty && l.last.isEmpty) l.removeLast();
  return l;
}
