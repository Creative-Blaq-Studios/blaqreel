// Where an app's own tests already draw its screens with no backend: the
// test harness, its fakes and demo data, a store-screenshot set-up. The
// host is written from these, and finding them was most of the time a
// first film spent on the host. `init` prints the best few. Pure Dart.
import 'dart:io';

/// The folders searched, from the app's folder.
const fakeFolders = [
  'test',
  'integration_test',
  'patrol_test',
  'test_driver',
  'app_shots',
  'screenshots',
  'store',
  'tool',
];

/// How likely the file at [path] (from the app's folder) with [text] is
/// to be what draws the app's screens with fakes: 0 for not at all.
int fakeScore(String path, String text) {
  final p = path.toLowerCase();
  var score = 0;
  if (RegExp(
    r'/(support|helpers?|harness|fixtures?|fakes?|mocks?)(/|\.dart|_)',
  ).hasMatch(p)) {
    score += 2;
  }
  if (RegExp(r'harness|fake|mock|marketing|demo|sample|seed').hasMatch(p)) {
    score += 2;
  }
  if (RegExp(r'shot|screenshot|golden|store').hasMatch(p)) score += 2;
  if (!p.endsWith('_test.dart')) score += 1;
  if (text.contains('ProviderScope(') && text.contains('overrides')) {
    score += 2;
  }
  if (RegExp(r'\bclass \w*Fake|\bextends (Fake|Mock)\b').hasMatch(text)) {
    score += 1;
  }
  if (text.contains('MaterialApp(') || text.contains('MaterialApp.router(')) {
    score += 1;
  }
  return score;
}

/// The app's files most likely to draw its screens with fakes, best
/// first, at most [most], each scoring at least [least] and at most three
/// from one folder. A file the app's other tests import scores more (a
/// shared harness or fakes file), up to 3.
List<String> appFakes(String root, {int most = 6, int least = 5}) {
  final files = <String, String>{};
  for (final folder in fakeFolders) {
    final d = Directory('$root/$folder');
    if (!d.existsSync()) continue;
    for (final e in d.listSync(recursive: true, followLinks: false)) {
      if (e is! File || !e.path.endsWith('.dart')) continue;
      if (files.length >= 3000) break;
      try {
        files[e.path.substring(root.length + 1)] = e.readAsStringSync();
      } on FileSystemException {
        continue;
      }
    }
  }
  // How many files import each one (by its name: `support/fakes.dart`).
  final importers = <String, int>{};
  final import = RegExp(r"""^import\s+['"]([^'"]+)['"]""", multiLine: true);
  for (final text in files.values) {
    for (final m in import.allMatches(text)) {
      final name = m.group(1)!.split('/').last;
      importers[name] = (importers[name] ?? 0) + 1;
    }
  }
  final found = <({String path, int score})>[];
  for (final MapEntry(key: rel, value: text) in files.entries) {
    final used = importers[rel.split('/').last] ?? 0;
    final score =
        fakeScore('/$rel', text) +
        (used >= 10
            ? 3
            : used >= 3
            ? 2
            : used >= 1
            ? 1
            : 0);
    if (score >= least) found.add((path: rel, score: score));
  }
  found.sort((a, b) {
    final s = b.score.compareTo(a.score);
    return s != 0 ? s : a.path.compareTo(b.path);
  });
  final perFolder = <String, int>{};
  final out = <String>[];
  for (final f in found) {
    final folder = f.path.contains('/')
        ? f.path.substring(0, f.path.lastIndexOf('/'))
        : '';
    if ((perFolder[folder] ?? 0) >= 3) continue;
    perFolder[folder] = (perFolder[folder] ?? 0) + 1;
    out.add(f.path);
    if (out.length == most) break;
  }
  return out;
}
