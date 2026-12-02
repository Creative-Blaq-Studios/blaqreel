// The scan before a web build: the film's imports read from its launcher
// outwards, as a web compile would follow them, to find what stops that
// compile before a minute and a half is spent on it. A browser has no
// `dart:ffi`; an app that reaches it (a native database, say) does not
// compile, wherever in its packages the import sits. The scan names the
// line in the app's own code where the chain leaves for a package, which is
// where a web path (a conditional import) goes.
//
// Only what the launcher reaches counts: the host and the kit's screens,
// not the whole app. Reading the directives of a couple of thousand files
// takes about a second.
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

/// An `import`, `export` or `part` line of a Dart file.
class Directive {
  /// The line.
  const Directive({
    required this.kind,
    required this.uri,
    required this.line,
    this.when = const [],
    this.prefix,
    this.show = const [],
    this.hide = const [],
  });

  /// The name it is imported as (`as p`), or null.
  final String? prefix;

  /// The names it shows, and the names it hides; empty when it has no
  /// such list.
  final List<String> show, hide;

  /// `import`, `export` or `part`.
  final String kind;

  /// What it names when no condition holds.
  final String uri;

  /// Its conditions in order (`if (dart.library.io) 'x.dart'`): the key,
  /// the value it is compared with (`true` when none is written) and what
  /// it names when that holds.
  final List<({String key, String equals, String uri})> when;

  /// Its line in the file, from 1.
  final int line;
}

final _wordAt = RegExp(r'[A-Za-z_$][A-Za-z0-9_$]*');
final _condition = RegExp(r'''^\s*([\w.$]+)\s*(?:==\s*(['"])(.*?)\2)?\s*$''');

class _Reader {
  _Reader(this.s);
  final String s;
  var i = 0;

  bool get done => i >= s.length;

  bool at(String t) => s.startsWith(t, i);

  /// Past spaces and comments (block comments nest).
  void trivia() {
    while (i < s.length) {
      final c = s.codeUnitAt(i);
      if (c == 0x20 || c == 0x09 || c == 0x0a || c == 0x0d) {
        i++;
      } else if (at('//')) {
        final e = s.indexOf('\n', i);
        i = e < 0 ? s.length : e + 1;
      } else if (at('/*')) {
        var depth = 1;
        i += 2;
        while (i < s.length && depth > 0) {
          if (at('/*')) {
            depth++;
            i += 2;
          } else if (at('*/')) {
            depth--;
            i += 2;
          } else {
            i++;
          }
        }
      } else {
        break;
      }
    }
  }

  String? word() {
    final m = _wordAt.matchAsPrefix(s, i);
    if (m == null) return null;
    i = m.end;
    return m[0];
  }

  /// The string literal here (raw, single or triple quoted), or null.
  String? string() {
    var j = i;
    var raw = false;
    if (j + 1 < s.length &&
        s[j] == 'r' &&
        (s[j + 1] == "'" || s[j + 1] == '"')) {
      raw = true;
      j++;
    }
    if (j >= s.length) return null;
    final q = s[j];
    if (q != "'" && q != '"') return null;
    final close = s.startsWith(q * 3, j) ? q * 3 : q;
    j += close.length;
    final b = StringBuffer();
    while (j < s.length) {
      if (s.startsWith(close, j)) {
        i = j + close.length;
        return b.toString();
      }
      if (!raw && s[j] == r'\' && j + 1 < s.length) {
        b.write(s[j + 1]);
        j += 2;
        continue;
      }
      if (close.length == 1 && s[j] == '\n') break;
      b.write(s[j]);
      j++;
    }
    i = j;
    return b.toString();
  }

  /// Adjacent string literals, joined; null when none is here.
  String? strings() {
    final first = string();
    if (first == null) return null;
    final b = StringBuffer(first);
    while (true) {
      final back = i;
      trivia();
      final next = string();
      if (next == null) {
        i = back;
        return b.toString();
      }
      b.write(next);
    }
  }

  /// Past the next `;` that is not in a string or a comment.
  void pastSemicolon() {
    while (true) {
      trivia();
      if (done) return;
      if (at(';')) {
        i++;
        return;
      }
      if (string() == null) i++;
    }
  }

  /// Past a bracketed run that opens here, strings and comments skipped.
  void pastBrackets() {
    var depth = 0;
    while (true) {
      trivia();
      if (done) return;
      if (string() != null) continue;
      final c = s[i];
      i++;
      if (c == '(' || c == '[' || c == '{') depth++;
      if (c == ')' || c == ']' || c == '}') {
        depth--;
        if (depth <= 0) return;
      }
    }
  }
}

/// The `import`, `export` and `part` lines of the Dart file [source], in
/// order. Only the file's head is read: directives stand before every
/// declaration, so a line of code that looks like one, or one written
/// inside a string, is not taken for one.
List<Directive> directivesOf(String source) {
  final r = _Reader(source);
  final out = <Directive>[];
  if (source.startsWith('#!')) {
    final e = source.indexOf('\n');
    r.i = e < 0 ? source.length : e + 1;
  }
  var counted = 0, line = 1;
  int lineAt(int at) {
    for (; counted < at; counted++) {
      if (source.codeUnitAt(counted) == 0x0a) line++;
    }
    return line;
  }

  while (true) {
    r.trivia();
    if (r.done) break;
    if (r.at('@')) {
      // An annotation: `@a.b`, with arguments or without.
      r.i++;
      r.word();
      while (r.at('.')) {
        r.i++;
        r.word();
      }
      r.trivia();
      if (r.at('(')) r.pastBrackets();
      continue;
    }
    final start = r.i;
    var w = r.word();
    if (w == 'augment') {
      r.trivia();
      w = r.word();
    }
    if (w == 'library') {
      r.pastSemicolon();
      continue;
    }
    if (w != 'import' && w != 'export' && w != 'part') break;
    r.trivia();
    final back = r.i;
    final next = r.word();
    if (w == 'part' && next == 'of') {
      r.pastSemicolon();
      continue;
    }
    if (next != 'augment') r.i = back;
    r.trivia();
    final uri = r.strings();
    if (uri == null) {
      r.pastSemicolon();
      continue;
    }
    final when = <({String key, String equals, String uri})>[];
    String? prefix;
    final show = <String>[], hide = <String>[];
    var list = '';
    while (true) {
      r.trivia();
      if (r.done) break;
      if (r.at(';')) {
        r.i++;
        break;
      }
      if (r.string() != null) continue;
      final word = r.word();
      if (word == null) {
        r.i++;
        continue;
      }
      if (word == 'as') {
        r.trivia();
        prefix = r.word();
        continue;
      }
      if (word == 'show' || word == 'hide') {
        list = word;
        continue;
      }
      if (word != 'if') {
        if (list == 'show') show.add(word);
        if (list == 'hide') hide.add(word);
        continue;
      }
      r.trivia();
      if (!r.at('(')) continue;
      final open = r.i;
      r.pastBrackets();
      final m = _condition.firstMatch(source.substring(open + 1, r.i - 1));
      r.trivia();
      final target = r.strings();
      if (m != null && target != null) {
        when.add((key: m[1]!, equals: m[3] ?? 'true', uri: target));
      }
    }
    out.add(
      Directive(
        kind: w!,
        uri: uri,
        line: lineAt(start),
        when: when,
        prefix: prefix,
        show: show,
        hide: hide,
      ),
    );
  }
  return out;
}

/// The `dart:` libraries a web build has.
class WebLibraries {
  /// The libraries.
  const WebLibraries({required this.known, required this.conditional});

  /// Those a web build can import, by name (`io` for `dart:io`). `dart:io`
  /// and `dart:isolate` are among them: they compile, and throw when used.
  final Set<String> known;

  /// Those `dart.library.<name>` is true for in a conditional import.
  /// `dart:io` and `dart:isolate` are not: that is how a package picks its
  /// web side.
  final Set<String> conditional;

  /// What Flutter 3.47's web compiler has, for when the SDK's own list
  /// cannot be read.
  static const fallback = WebLibraries(
    known: {
      'async', 'collection', 'convert', 'core', 'developer', 'io', 'isolate', //
      'js', 'js_interop', 'js_interop_unsafe', 'js_util', 'math', 'typed_data',
      'html', 'indexed_db', 'svg', 'web_audio', 'web_gl', 'ui', 'ui_web',
    },
    conditional: {
      'async', 'collection', 'convert', 'core', 'developer', 'js', //
      'js_interop', 'js_interop_unsafe', 'js_util', 'math', 'typed_data',
      'html', 'indexed_db', 'svg', 'web_audio', 'web_gl', 'ui', 'ui_web',
    },
  );

  /// The list the Flutter SDK at [flutterRoot] compiles the web with (its
  /// `libraries.json`, the `dart2js` target); [fallback] when it is not
  /// there or does not read.
  static WebLibraries read(String flutterRoot) {
    final known = <String>{}, conditional = <String>{};
    void take(File file, String target, Set<String> seen) {
      if (!seen.add('${file.path}#$target') || !file.existsSync()) return;
      final j = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      final t = j[target];
      if (t is! Map) return;
      for (final inc in (t['include'] as List? ?? const [])) {
        if (inc is! Map) continue;
        final path = inc['path'];
        take(
          path is String ? File.fromUri(file.uri.resolve(path)) : file,
          '${inc['target']}',
          seen,
        );
      }
      final libs = t['libraries'];
      if (libs is! Map) return;
      for (final e in libs.entries) {
        final name = '${e.key}';
        final v = e.value;
        if (v is Map && v['supported'] == false) continue;
        known.add(name);
        if (v is Map && v['support_conditional_import'] == false) continue;
        conditional.add(name);
      }
    }

    try {
      take(
        File('$flutterRoot/bin/cache/flutter_web_sdk/libraries.json'),
        'dart2js',
        {},
      );
    } on Object {
      return fallback;
    }
    return known.contains('core')
        ? WebLibraries(known: known, conditional: conditional)
        : fallback;
  }
}

/// A place the film's code leaves for something a browser does not have.
class WebBlocker {
  /// The place.
  const WebBlocker({
    required this.library,
    required this.chain,
    this.file,
    this.line,
    this.imports,
    this.uses = const [],
    this.hint,
  });

  /// The names [file] takes from [imports], each with the lines that use
  /// it: what a web side has to give. Found by reading, so it can miss a
  /// name or add one; empty when none was found.
  final List<({String name, List<int> lines})> uses;

  /// What is known about a web side for [imports], in a sentence.
  final String? hint;

  /// The library a browser lacks: `dart:ffi`.
  final String library;

  /// The last of the app's own files on the way, against the app's folder:
  /// where a web path goes. Null when none of the app's code is on the way.
  final String? file;

  /// The line of [file] that imports [imports].
  final int? line;

  /// What that line imports, as it is written there.
  final String? imports;

  /// Every step from the film's launcher to [library].
  final List<String> chain;

  /// As JSON.
  Map<String, Object?> toJson() => {
    'library': library,
    'file': ?file,
    'line': ?line,
    'imports': ?imports,
    if (uses.isNotEmpty)
      'uses': [
        for (final u in uses) {'name': u.name, 'lines': u.lines},
      ],
    'hint': ?hint,
    'chain': chain,
  };
}

/// A line of the app's own code that reads `dart:io`'s `Platform`, which
/// compiles for the web and throws there when it runs.
class PlatformRead {
  /// The line.
  const PlatformRead(this.file, this.line, this.text);

  /// The file, against the app's folder.
  final String file;

  /// Its line, from 1.
  final int line;

  /// The line's text.
  final String text;

  /// As JSON.
  Map<String, Object?> toJson() => {'file': file, 'line': line, 'text': text};
}

/// What reading the film's imports found.
class WebScan {
  /// The findings.
  const WebScan({
    required this.blockers,
    required this.platformReads,
    required this.files,
    required this.ms,
    int? filesRead,
  }) : filesRead = filesRead ?? files;

  /// How many of [files] were opened now: the rest were read by an
  /// earlier scan and do not change.
  final int filesRead;

  /// What stops a web compile; empty when nothing does.
  final List<WebBlocker> blockers;

  /// Lines to check: they throw in a browser if the film runs them.
  final List<PlatformRead> platformReads;

  /// How many files the film's imports lead through.
  final int files;

  /// How long the reading took, in milliseconds.
  final int ms;

  /// Whether nothing stops a web compile.
  bool get ready => blockers.isEmpty;

  /// As JSON.
  Map<String, Object?> toJson() => {
    'ready': ready,
    'files': files,
    'filesRead': filesRead,
    'ms': ms,
    'blockers': [for (final b in blockers) b.toJson()],
    'platformReads': [for (final p in platformReads) p.toJson()],
  };

  /// One line: ready, or what blocks.
  String get headline {
    if (ready) {
      return 'This app compiles for the web: nothing the film reaches '
          'needs what a browser lacks.';
    }
    final libs = {for (final b in blockers) b.library}.join(' and ');
    return 'This app does not compile for the web yet: the film reaches '
        '$libs, which a browser does not have, in '
        '${blockers.length == 1 ? 'one place' : '${blockers.length} places'}.';
  }

  /// What blocks, for a person: each place with the line to change and
  /// the way there, then what to do. Empty when [ready].
  List<String> blockedLines() {
    if (ready) return const [];
    final out = <String>[headline];
    for (final b in blockers) {
      out.add('');
      if (b.file != null) {
        out.add(
          '  ${b.file}${b.line == null ? '' : ':${b.line}'} imports '
          '${b.imports ?? b.library}',
        );
      }
      if (b.uses.isNotEmpty) {
        out.add(
          '    it uses: ${[for (final u in b.uses) '${u.name} (line${u.lines.length == 1 ? '' : 's'} ${u.lines.join(', ')})'].join(', ')}',
        );
      }
      out.add('    the way there: ${_short(b.chain)}');
      if (b.hint != null) out.add('    ${b.hint}');
    }
    out
      ..add('')
      ..add(
        'Give ${blockers.length == 1 ? 'that import' : 'each of those imports'} '
        'a web path: move what uses it into a file of its own, write a '
        'second file with the same names that a browser can compile, and '
        'import the pair conditionally (`import \'x_native.dart\' if '
        '(dart.library.js_interop) \'x_web.dart\';`). Or render with '
        '--lane headless.',
      );
    return out;
  }

  /// The lines to check, for a person; at most [most] of them, then a
  /// count. Empty when there are none.
  List<String> platformLines({int most = 8}) {
    if (platformReads.isEmpty) return const [];
    final n = platformReads.length;
    return [
      '${n == 1 ? 'One line reads' : '$n lines read'} dart:io\'s Platform, '
          'which throws in a browser if the film runs '
          '${n == 1 ? 'it' : 'them'} (Flutter\'s defaultTargetPlatform works '
          'everywhere):',
      for (final p in platformReads.take(most))
        '  ${p.file}:${p.line}  ${p.text}',
      if (n > most) '  … and ${n - most} more (--json lists them all)',
    ];
  }

  static String _short(List<String> chain) {
    if (chain.length <= 9) return chain.join(' → ');
    return [...chain.take(5), '…', ...chain.skip(chain.length - 3)].join(' → ');
  }
}

class _Edge {
  _Edge(this.line, this.written, {this.to, this.dart, this.directive});
  final int line;
  final String written;

  /// The line it comes from.
  final Directive? directive;

  /// The file it leads to, or null for a `dart:` library.
  final Uri? to;

  /// The `dart:` library it names (`ffi`), or null for a file.
  final String? dart;
}

class _Package {
  _Package(this.name, this.root, this.lib);
  final String name;
  final Uri root, lib;
}

final _declaration = RegExp(
  r'^(?:(?:abstract|final|base|sealed|interface|mixin)\s+)*'
  r'(?:class|mixin|enum|typedef|extension type(?:\s+const)?)\s+([A-Za-z_$][\w$]*)',
  multiLine: true,
);
final _topLevelValue = RegExp(
  r'^(?:late\s+)?(?:final|const|var)\s+(?:[\w<>?,. ]+\s+)?([A-Za-z_$][\w$]*)\s*[=;]',
  multiLine: true,
);
final _topLevelFunction = RegExp(
  r'^(?:external\s+)?[A-Za-z_$][\w<>?,.\[\] ]*\s+(?:get\s+)?([A-Za-z_$][\w$]*)\s*(?:<[^>(]*>)?\(',
  multiLine: true,
);
final _topLevelGetter = RegExp(
  r'^(?:external\s+)?(?:[A-Za-z_$][\w<>?,.\[\] ]*\s+)?get\s+([A-Za-z_$][\w$]*)',
  multiLine: true,
);
const _notNames = {
  'if', 'for', 'while', 'switch', 'return', 'class', 'enum', 'mixin', //
  'typedef', 'extension', 'import', 'export', 'part', 'library', 'on',
  'get', 'set', 'operator', 'new', 'const', 'final', 'var', 'void',
};

/// The public top-level names the Dart file [source] declares: classes,
/// mixins, enums, typedefs, functions, getters and values. Read with
/// patterns from the lines that start at the margin, so it can miss one.
Set<String> declaredNames(String source) => {
  for (final pattern in [
    _declaration,
    _topLevelValue,
    _topLevelFunction,
    _topLevelGetter,
  ])
    for (final m in pattern.allMatches(source))
      if (!m[1]!.startsWith('_') && !_notNames.contains(m[1])) m[1]!,
};

/// What is known about a web side for the import [uri], in a sentence.
String webSideHint(String uri) {
  if (uri.startsWith('package:drift/native.dart')) {
    return 'drift has a web side: `package:drift/wasm.dart` (`WasmDatabase`, '
        'over `package:sqlite3/wasm.dart`). It loads `sqlite3.wasm` from '
        'beside the page, and only when a screen in the film reads the '
        'database.';
  }
  if (uri.startsWith('package:sqlite3/')) {
    return 'sqlite3 has a web side: `package:sqlite3/wasm.dart` '
        '(`WasmSqlite3`), which loads `sqlite3.wasm` from beside the page.';
  }
  if (uri.startsWith('dart:')) {
    return 'This file is native code itself: keep it as the native side, '
        'and import it conditionally where it is used, beside a web file '
        'that gives the same names.';
  }
  return 'A web side has to compile; it has to work only if the film calls '
      'it. Where the host already replaces this part, the same names '
      'throwing `UnsupportedError` is enough.';
}

final _platformRead = RegExp(
  r'\bPlatform\.(is[A-Z]\w*|operatingSystem\w*|environment|localeName|'
  r'numberOfProcessors|pathSeparator|localHostname|version|script|'
  r'executable\w*|resolvedExecutable|packageConfig|lineTerminator)\b',
);

/// Reads the imports a web compile of [entries] would follow and says what
/// stops it.
///
/// [root] is the app's folder; [entries] are files (the film's launcher,
/// or the host and the kit); [packageConfig] is the text of the
/// `package_config.json` the build resolves with, which stands at
/// [packageConfigAt]. A conditional import takes the side a web build
/// takes, as [libraries] has it. [read] reads a file's text (null when it
/// is not there); it defaults to the disk.
///
/// [kept] is what earlier scans read of the files that do not change (a
/// package from the pub cache, the Flutter SDK), by file: such a file's
/// imports are taken from it when they are there and added to it when
/// they are not, so a later scan opens only the app's own files. It holds
/// for one resolution of the app's packages: start an empty one when
/// `package_config.json` or [libraries] changes.
WebScan scanForWeb({
  required String root,
  required List<String> entries,
  required String packageConfig,
  required Uri packageConfigAt,
  WebLibraries libraries = WebLibraries.fallback,
  String? Function(Uri file)? read,
  Map<String, Object?>? kept,
}) {
  final watch = Stopwatch()..start();
  read ??= (f) {
    try {
      return File.fromUri(f).readAsStringSync();
    } on Object {
      return null;
    }
  };
  Uri dir(Uri u) => u.path.endsWith('/') ? u : u.replace(path: '${u.path}/');
  final rootUri = dir(Directory(root).absolute.uri);

  // The packages, each with its folder and its `lib/`.
  final packages = <String, _Package>{};
  final j = jsonDecode(packageConfig) as Map<String, Object?>;
  for (final p in (j['packages'] as List? ?? const [])) {
    if (p is! Map) continue;
    final at = dir(packageConfigAt.resolve('${p['rootUri']}'));
    packages['${p['name']}'] = _Package(
      '${p['name']}',
      at,
      dir(at.resolve('${p['packageUri'] ?? 'lib/'}')),
    );
  }
  final sdk = packages['flutter']?.root.resolve('../../'); // <sdk>/
  bool cached(Uri u) =>
      u.path.contains('/.pub-cache/') ||
      u.path.contains('/pub-cache/') ||
      u.path.contains('/Pub/Cache/') ||
      (sdk != null && u.path.startsWith(sdk.path));
  // The app's own code: its folder, and the packages it takes from folders
  // of their own. BlaqReel is not the app's, wherever it is taken from.
  final blaqReel = packages['blaq_reel']?.root.path;
  final ownRoots = [
    rootUri.path,
    for (final p in packages.values)
      if (p.name != 'blaq_reel' && !cached(p.root)) p.root.path,
  ];
  bool own(Uri f) =>
      (blaqReel == null || !f.path.startsWith(blaqReel)) &&
      !cached(f) &&
      ownRoots.any(f.path.startsWith);

  final byLib = packages.values.toList()
    ..sort((a, b) => b.lib.path.length.compareTo(a.lib.path.length));
  String label(Uri f) {
    if (f.path.startsWith(rootUri.path) &&
        (blaqReel == null || !f.path.startsWith(blaqReel))) {
      return Uri.decodeComponent(f.path.substring(rootUri.path.length));
    }
    for (final p in byLib) {
      if (f.path.startsWith(p.lib.path)) {
        return 'package:${p.name}/'
            '${Uri.decodeComponent(f.path.substring(p.lib.path.length))}';
      }
    }
    return f.toFilePath();
  }

  String pick(Directive d) {
    for (final c in d.when) {
      const prefix = 'dart.library.';
      final value =
          c.key.startsWith(prefix) &&
              libraries.conditional.contains(c.key.substring(prefix.length))
          ? 'true'
          : null;
      if (value == c.equals) return c.uri;
    }
    return d.uri;
  }

  Uri? resolve(Uri from, String uri) {
    if (uri.startsWith('package:')) {
      final slash = uri.indexOf('/');
      if (slash < 0) return null;
      final p = packages[uri.substring(8, slash)];
      return p?.lib.resolve(uri.substring(slash + 1));
    }
    try {
      return from.resolve(uri);
    } on FormatException {
      return null;
    }
  }

  // Outwards from the launcher, a file at a time.
  final parent = <Uri, Uri?>{};
  final edges = <Uri, List<_Edge>>{};
  final parts = <Uri, List<Uri>>{};
  final queue = Queue<Uri>();
  for (final e in entries) {
    final u = File(e).absolute.uri;
    if (parent.containsKey(u)) continue;
    parent[u] = null;
    queue.add(u);
  }
  var files = 0, fresh = 0;
  while (queue.isNotEmpty) {
    final f = queue.removeFirst();
    // A file that does not change (a package from the pub cache, the
    // Flutter SDK) is read once: its imports are kept from then on.
    final keeps = kept != null && cached(f);
    if (keeps ? kept['$f'] : null case final List<Object?> before) {
      files++;
      final mine = edges[f] = [];
      for (final e in before) {
        if (e is! List || e.length != 3) continue;
        final line = e[0] as int, written = '${e[1]}', to = '${e[2]}';
        if (to.startsWith('dart:')) {
          mine.add(_Edge(line, written, dart: to.substring(5)));
          continue;
        }
        final uri = Uri.parse(to);
        mine.add(_Edge(line, written, to: uri));
        if (!parent.containsKey(uri)) {
          parent[uri] = f;
          queue.add(uri);
        }
      }
      continue;
    }
    final text = read(f);
    if (text == null) continue;
    files++;
    fresh++;
    final mine = edges[f] = [];
    for (final d in directivesOf(text)) {
      final uri = pick(d);
      if (d.kind == 'part') {
        if (resolve(f, uri) case final p?) (parts[f] ??= []).add(p);
        continue;
      }
      if (uri.startsWith('dart:')) {
        mine.add(_Edge(d.line, uri, dart: uri.substring(5), directive: d));
        continue;
      }
      final to = resolve(f, uri);
      if (to == null) continue;
      mine.add(_Edge(d.line, uri, to: to, directive: d));
      if (!parent.containsKey(to)) {
        parent[to] = f;
        queue.add(to);
      }
    }
    if (keeps) {
      kept['$f'] = [
        for (final e in mine)
          [e.line, e.written, '${e.to ?? 'dart:${e.dart}'}'],
      ];
    }
  }

  // Back from every import of a library a browser lacks: for each file
  // that leads to one, the import to follow to get there soonest.
  bool lacks(_Edge e) =>
      e.dart != null &&
      !e.dart!.startsWith('_') &&
      !libraries.known.contains(e.dart);
  final toward = <Uri, _Edge>{};
  final into = <Uri, List<(Uri, _Edge)>>{};
  final back = Queue<Uri>();
  for (final MapEntry(key: f, value: es) in edges.entries) {
    for (final e in es) {
      if (e.to case final to?) {
        (into[to] ??= []).add((f, e));
      } else if (lacks(e) && !toward.containsKey(f)) {
        toward[f] = e;
        back.add(f);
      }
    }
  }
  while (back.isNotEmpty) {
    final f = back.removeFirst();
    for (final (from, e) in into[f] ?? const <(Uri, _Edge)>[]) {
      if (toward.containsKey(from)) continue;
      toward[from] = e;
      back.add(from);
    }
  }

  List<Uri> wayTo(Uri f) {
    final way = <Uri>[];
    for (Uri? at = f; at != null; at = parent[at]) {
      way.add(at);
    }
    return way.reversed.toList();
  }

  List<String> wayOn(_Edge e) {
    final way = <String>[];
    var at = e;
    while (at.to != null) {
      way.add(label(at.to!));
      final next = toward[at.to!];
      if (next == null) return way;
      at = next;
    }
    way.add('dart:${at.dart}');
    return way;
  }

  String libraryOf(_Edge e) {
    var at = e;
    while (at.to != null) {
      at = toward[at.to!]!;
    }
    return 'dart:${at.dart}';
  }

  // The names a library gives: its own top-level ones and its exports'.
  final declared = <Uri, Set<String>>{};
  Set<String> namesOf(Uri lib, [int depth = 0]) {
    if (declared[lib] case final known?) return known;
    final names = declared[lib] = <String>{};
    final text = read!(lib);
    if (text == null || depth > 6) return names;
    names.addAll(declaredNames(text));
    for (final d in directivesOf(text)) {
      final to = resolve(lib, pick(d));
      if (to == null) continue;
      if (d.kind == 'part') {
        if (read(to) case final part?) names.addAll(declaredNames(part));
      } else if (d.kind == 'export') {
        final theirs = namesOf(to, depth + 1);
        names.addAll(
          d.show.isNotEmpty
              ? theirs.where(d.show.contains)
              : theirs.where((n) => !d.hide.contains(n)),
        );
      }
    }
    return names;
  }

  // What a file takes from one of its imports, with the lines.
  List<({String name, List<int> lines})> usesOf(Uri f, _Edge e) {
    final d = e.directive;
    final text = read!(f);
    if (d == null || e.to == null || text == null) return const [];
    final names = d.show.isNotEmpty
        ? d.show.toSet()
        : namesOf(e.to!).where((n) => !d.hide.contains(n)).toSet();
    final lines = const LineSplitter().convert(text);
    final at = <String, List<int>>{};
    final word = d.prefix == null
        ? RegExp(r'(?<![\w.$])([A-Za-z_$][\w$]*)')
        : RegExp(
            '(?<![\\w.\$])${RegExp.escape(d.prefix!)}\\.([A-Za-z_\$][\\w\$]*)',
          );
    for (var n = 0; n < lines.length; n++) {
      final l = lines[n].trimLeft();
      if (l.startsWith('//') ||
          l.startsWith('*') ||
          l.startsWith('import ') ||
          l.startsWith('export ') ||
          l.startsWith('part ')) {
        continue;
      }
      for (final m in word.allMatches(lines[n])) {
        final name = m[1]!;
        if (d.prefix == null && !names.contains(name)) continue;
        final list = at[name] ??= [];
        if (list.length < 6 && (list.isEmpty || list.last != n + 1)) {
          list.add(n + 1);
        }
      }
    }
    return [for (final e in at.entries.take(12)) (name: e.key, lines: e.value)];
  }

  // Where the app's own code leaves for it: the place a web path goes.
  final found = <(int, WebBlocker)>[];
  final seen = <String>{};
  for (final f in toward.keys) {
    if (!own(f)) continue;
    for (final e in edges[f]!) {
      final leaves = e.to == null
          ? lacks(e)
          : toward.containsKey(e.to) && !own(e.to!);
      if (!leaves || !seen.add('$f ${e.to ?? e.dart}')) continue;
      final way = wayTo(f);
      found.add((
        way.length,
        WebBlocker(
          library: libraryOf(e),
          file: label(f),
          line: e.line,
          imports: e.written,
          uses: usesOf(f, e),
          hint: webSideHint(e.written),
          chain: [...way.map(label), ...wayOn(e)],
        ),
      ));
    }
  }
  if (found.isEmpty && toward.isNotEmpty) {
    // None of the app's code on the way: the chain alone.
    final f = toward.keys.firstWhere((f) => toward[f]!.to == null);
    final way = wayTo(f);
    found.add((
      way.length,
      WebBlocker(
        library: 'dart:${toward[f]!.dart}',
        chain: [...way.map(label), 'dart:${toward[f]!.dart}'],
      ),
    ));
  }
  found.sort((a, b) {
    final c = a.$1.compareTo(b.$1);
    return c != 0 ? c : '${a.$2.file}'.compareTo('${b.$2.file}');
  });

  // The app's own lines that read dart:io's Platform.
  final reads = <PlatformRead>[];
  for (final MapEntry(key: f, value: es) in edges.entries) {
    if (!own(f) || !es.any((e) => e.dart == 'io')) continue;
    for (final file in [f, ...?parts[f]]) {
      final text = read(file);
      if (text == null) continue;
      final lines = const LineSplitter().convert(text);
      for (var n = 0; n < lines.length; n++) {
        final l = lines[n].trim();
        if (l.startsWith('//') || l.startsWith('*') || l.startsWith('/*')) {
          continue;
        }
        if (l.contains('kIsWeb') || !_platformRead.hasMatch(l)) continue;
        reads.add(
          PlatformRead(
            label(file),
            n + 1,
            l.length > 110 ? '${l.substring(0, 110)}…' : l,
          ),
        );
      }
    }
  }
  reads.sort((a, b) {
    final c = a.file.compareTo(b.file);
    return c != 0 ? c : a.line.compareTo(b.line);
  });

  return WebScan(
    blockers: [for (final (_, b) in found) b],
    platformReads: reads,
    files: files,
    filesRead: fresh,
    ms: watch.elapsedMilliseconds,
  );
}
