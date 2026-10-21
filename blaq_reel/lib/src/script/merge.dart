// When the canvas changes the scene, the script is written afresh from it.
// This keeps what only the text had: notes (`// …` lines), each kept just
// above the line it sat above. It also says which lines are new or
// changed, so the editor can light them up.

/// The script [fresh] (written from the scene) with the notes of [old]
/// kept in, and the lines (from 0, in the result) that are not in [old].
({String text, Set<int> changed}) mergeNotes(String old, String fresh) {
  final a = _lines(old);
  final b = _lines(fresh);
  // Notes in the old text, by the old line they sit above.
  final content = <String>[];
  final notesBefore = <int, List<String>>{};
  var pending = <String>[];
  for (final l in a) {
    if (l.trimLeft().startsWith('//')) {
      pending.add(l);
      continue;
    }
    if (pending.isNotEmpty) {
      notesBefore[content.length] = pending;
      pending = [];
    }
    content.add(l);
  }
  final trailing = pending;
  final match = _lcs(content, b);
  final out = <String>[];
  final changed = <int>{};
  // Notes whose line went away wait for the next line that stays.
  final carry = <String>[];
  var ai = 0;
  for (var bi = 0; bi < b.length; bi++) {
    final from = match[bi];
    if (from != null) {
      while (ai <= from) {
        carry.addAll(notesBefore[ai] ?? const []);
        ai++;
      }
      out.addAll(carry);
      carry.clear();
    } else if (carry.isEmpty &&
        notesBefore.containsKey(ai) &&
        _sameLine(b[bi], ai < content.length ? content[ai] : null)) {
      // A changed line in the old one's place keeps its notes.
      carry.addAll(notesBefore[ai]!);
      notesBefore.remove(ai);
      out.addAll(carry);
      carry.clear();
    }
    if (from == null) changed.add(out.length);
    out.add(b[bi]);
  }
  while (ai < content.length) {
    carry.addAll(notesBefore[ai] ?? const []);
    ai++;
  }
  out
    ..addAll(carry)
    ..addAll(trailing);
  var text = out.join('\n');
  if (fresh.endsWith('\n') && !text.endsWith('\n')) text = '$text\n';
  return (text: text, changed: changed);
}

/// Whether [fresh] looks like a rewrite of [old]: the same indent and the
/// same first word.
bool _sameLine(String fresh, String? old) {
  if (old == null) return false;
  String head(String s) => s.trimLeft().split(' ').first;
  int indent(String s) => s.length - s.trimLeft().length;
  return indent(fresh) == indent(old) && head(fresh) == head(old);
}

List<String> _lines(String s) {
  final l = s.split('\n');
  if (l.isNotEmpty && l.last.isEmpty) l.removeLast();
  return l;
}

/// For each line of [b], the line of [a] it is matched to (a longest
/// common run of lines), or null.
List<int?> _lcs(List<String> a, List<String> b) {
  final out = List<int?>.filled(b.length, null);
  // The same lines at the start and the end match as they are.
  var lo = 0;
  while (lo < a.length && lo < b.length && a[lo] == b[lo]) {
    out[lo] = lo;
    lo++;
  }
  var ea = a.length, eb = b.length;
  while (ea > lo && eb > lo && a[ea - 1] == b[eb - 1]) {
    ea--;
    eb--;
    out[eb] = ea;
  }
  final n = ea - lo, m = eb - lo;
  if (n == 0 || m == 0) return out;
  final dp = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      dp[i][j] = a[lo + i] == b[lo + j]
          ? dp[i + 1][j + 1] + 1
          : (dp[i + 1][j] > dp[i][j + 1] ? dp[i + 1][j] : dp[i][j + 1]);
    }
  }
  var i = 0, j = 0;
  while (i < n && j < m) {
    if (a[lo + i] == b[lo + j]) {
      out[lo + j] = lo + i;
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      i++;
    } else {
      j++;
    }
  }
  return out;
}
