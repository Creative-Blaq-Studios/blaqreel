// What writing the kit needs to know about the app's screens, read from
// its code in one go: each screen's constructor, the providers it and its
// feature's widgets read (with their kinds and types), where the app's own
// tests already override each one, the words on it, and the constructors
// of the types those providers give. A first film's host and kit took
// about thirty reads of one fact each; `blaq_reel screens` is one. Pure
// Dart, read with patterns rather than an analyzer: a reading aid, not a
// contract.
import 'dart:io';

import 'package:yaml/yaml.dart';

import 'app_fakes.dart' show fakeFolders;

/// A Dart file of the app (or of a package it depends on by path): its
/// path from the app's folder and its text.
typedef DartSource = ({String path, String text});

/// A class found in the sources: where it is, its header (what it
/// extends) and its body between the braces.
typedef DartClass = ({String name, String path, String header, String body});

/// A provider declared in the sources: its name, its kind as written
/// (`FutureProvider.autoDispose<List<JoinRequest>>`) and where.
typedef ProviderDecl = ({String name, String kind, String path});

/// A screen of the app and what staging it takes.
class AppScreen {
  /// The screen's class, its file, and its constructor as written
  /// (`JoinRequestScreen({String? memberId})`).
  AppScreen({
    required this.name,
    required this.path,
    required this.constructor,
    required this.reads,
    required this.words,
  });

  /// The class's name.
  final String name;

  /// Its file, from the app's folder.
  final String path;

  /// Its constructor, on one line, without the key.
  final String constructor;

  /// The providers the screen and its feature's widgets read, in order.
  final List<ProviderDecl> reads;

  /// Words written on it (the names a tap or a mark can use).
  final List<String> words;
}

const _widgetBases = {
  'StatelessWidget',
  'StatefulWidget',
  'ConsumerWidget',
  'ConsumerStatefulWidget',
  'HookWidget',
  'HookConsumerWidget',
  'StatefulHookWidget',
  'StatefulHookConsumerWidget',
};

/// Names that say nothing about the app's data.
const _coreTypes = {
  'List', 'Map', 'Set', 'Iterable', 'Future', 'FutureOr', 'Stream', //
  'String', 'int', 'double', 'num', 'bool', 'Object', 'Never', 'Null',
  'DateTime', 'Duration', 'Uri', 'Function', 'AsyncValue', 'Ref',
  'Widget', 'BuildContext', 'Key', 'Color', 'Uint8List', 'Record',
};

/// The folders the app's code is read from: its `lib/`, and the `lib/` of
/// each package its pubspec depends on by path (a shared package in a
/// monorepo), as paths from the app's folder.
List<String> sourceRoots(String appRoot) {
  final roots = ['lib'];
  final pubspec = File('$appRoot/pubspec.yaml');
  if (!pubspec.existsSync()) return roots;
  try {
    final yaml = loadYaml(pubspec.readAsStringSync());
    final deps = yaml is YamlMap ? yaml['dependencies'] : null;
    if (deps is YamlMap) {
      for (final v in deps.values) {
        if (v is YamlMap && v['path'] is String) {
          final lib =
              '${(v['path'] as String).replaceAll(RegExp(r'/$'), '')}'
              '/lib';
          if (Directory('$appRoot/$lib').existsSync()) roots.add(lib);
        }
      }
    }
  } on YamlException {
    return roots;
  }
  return roots;
}

/// Every Dart file under [roots] (paths from [appRoot]), generated files
/// left out.
List<DartSource> readSources(String appRoot, List<String> roots) {
  final out = <DartSource>[];
  for (final root in roots) {
    final d = Directory('$appRoot/$root');
    if (!d.existsSync()) continue;
    for (final e in d.listSync(recursive: true, followLinks: false)) {
      if (e is! File || !e.path.endsWith('.dart')) continue;
      if (RegExp(r'\.(g|freezed|gr|config|mocks)\.dart$').hasMatch(e.path)) {
        continue;
      }
      if (out.length >= 6000) return out;
      try {
        out.add((
          path: '$root${e.path.substring(d.path.length)}',
          text: e.readAsStringSync(),
        ));
      } on FileSystemException {
        continue;
      }
    }
  }
  return out;
}

/// The text from [open] (an opening bracket in [text]) to its match,
/// inclusive; brackets inside strings and comments are skipped.
String balanced(String text, int open) {
  final o = text[open];
  final c = switch (o) {
    '(' => ')',
    '{' => '}',
    '[' => ']',
    '<' => '>',
    _ => throw ArgumentError('not an opening bracket: $o'),
  };
  var depth = 0;
  var i = open;
  while (i < text.length) {
    final ch = text[i];
    if (ch == '/' && i + 1 < text.length && text[i + 1] == '/') {
      final end = text.indexOf('\n', i);
      i = end < 0 ? text.length : end;
      continue;
    }
    if (ch == '/' && i + 1 < text.length && text[i + 1] == '*') {
      final end = text.indexOf('*/', i + 2);
      i = end < 0 ? text.length : end + 2;
      continue;
    }
    if (o != '<' && (ch == "'" || ch == '"')) {
      i = _stringEnd(text, i);
      continue;
    }
    if (ch == o) depth++;
    if (ch == c) {
      depth--;
      if (depth == 0) return text.substring(open, i + 1);
    }
    i++;
  }
  return text.substring(open);
}

int _stringEnd(String text, int start) {
  final q = text[start];
  final triple =
      start + 2 < text.length && text[start + 1] == q && text[start + 2] == q;
  final close = triple ? '$q$q$q' : q;
  var i = start + close.length;
  while (i < text.length) {
    if (text[i] == r'\') {
      i += 2;
      continue;
    }
    if (!triple && text[i] == '\n') return i;
    if (text.startsWith(close, i)) return i + close.length;
    i++;
  }
  return text.length;
}

final _classHead = RegExp(
  r'^(?:(?:abstract|final|sealed|base|interface|mixin)\s+)*class\s+(\w+)',
  multiLine: true,
);

/// The classes declared in [sources], by name (the first of a name wins).
Map<String, DartClass> indexClasses(List<DartSource> sources) {
  final out = <String, DartClass>{};
  for (final s in sources) {
    for (final m in _classHead.allMatches(s.text)) {
      final brace = s.text.indexOf('{', m.end);
      if (brace < 0) continue;
      final header = s.text.substring(m.end, brace);
      if (header.contains(';')) continue;
      out.putIfAbsent(
        m.group(1)!,
        () => (
          name: m.group(1)!,
          path: s.path,
          header: header.replaceAll(RegExp(r'\s+'), ' ').trim(),
          body: balanced(s.text, brace),
        ),
      );
    }
  }
  return out;
}

final _providerHead = RegExp(
  r'^(?:final|const|late\s+final)\s+(\w+Provider)\s*=\s*([\w.]+)',
  multiLine: true,
);
final _generated = RegExp(
  r'@[Rr]iverpod(?:\([^)]*\))?\s+(?:class\s+(\w+)\s+extends\s+_\$\w+'
  r'|([\w<>?, ]+?)\s+(\w+)\s*\()',
);

/// The providers declared in [sources], by name: `final xProvider = …`, and
/// riverpod_generator's `@riverpod` classes and functions.
Map<String, ProviderDecl> indexProviders(
  List<DartSource> sources,
  Map<String, DartClass> classes,
) {
  final out = <String, ProviderDecl>{};
  for (final s in sources) {
    for (final m in _providerHead.allMatches(s.text)) {
      var kind = m.group(2)!;
      if (m.end < s.text.length && s.text[m.end] == '<') {
        kind += balanced(s.text, m.end);
      }
      out.putIfAbsent(
        m.group(1)!,
        () => (
          name: m.group(1)!,
          kind: kind.replaceAll(RegExp(r'\s+'), ' '),
          path: s.path,
        ),
      );
    }
    if (!s.text.contains('iverpod')) continue;
    for (final m in _generated.allMatches(s.text)) {
      if (m.group(1) != null) {
        final name = m.group(1)!;
        final body = classes[name]?.body ?? '';
        final built = RegExp(
          r'([\w<>?, ]+?)\s+build\s*\(',
        ).firstMatch(body)?.group(1)?.trim();
        final id = '${_lowerFirst(name)}Provider';
        out.putIfAbsent(
          id,
          () => (
            name: id,
            kind: '@riverpod $name${built == null ? '' : ' → $built'}',
            path: s.path,
          ),
        );
      } else {
        final id = '${m.group(3)!}Provider';
        out.putIfAbsent(
          id,
          () => (
            name: id,
            kind: '@riverpod → ${m.group(2)!.trim()}',
            path: s.path,
          ),
        );
      }
    }
  }
  return out;
}

String _lowerFirst(String s) =>
    s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);

/// The unnamed constructor of [c] on one line, the key left out and each
/// `this.x` given its field's type: `Card({required String title})`. Its
/// first named or factory constructor when it has no unnamed one.
String constructorOf(DartClass c) {
  final body = c.body;
  final head = RegExp(
    '(?:const\\s+|factory\\s+)?${RegExp.escape(c.name)}(\\.\\w+)?\\s*\\(',
  );
  RegExpMatch? found;
  for (final m in head.allMatches(body)) {
    // A constructor starts its line (after spaces and `const`/`factory`).
    final lineStart = body.lastIndexOf('\n', m.start) + 1;
    if (body.substring(lineStart, m.start).trim().isNotEmpty) continue;
    if (m.group(1) == null) {
      found = m;
      break;
    }
    found ??= m;
  }
  if (found == null) return '${c.name}()';
  final params = balanced(body, found.end - 1);
  var text = params
      .replaceAll(RegExp(r'//[^\n]*'), '')
      .replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '')
      .replaceAll(RegExp(r'\s+'), ' ');
  text = text
      .replaceAll(
        RegExp(r'(?:super\.key|Key\?? key)(?:\s*=\s*[^,})\]]+)?,?\s*'),
        '',
      )
      .replaceAllMapped(RegExp(r',\s*([})\]])'), (m) => m.group(1)!)
      .replaceAll(RegExp(r'\(\s*\{\s*\}\s*\)'), '()')
      .replaceAll('( ', '(')
      .replaceAll('{ ', '{')
      .replaceAll(' }', '}');
  // `this.x` and `required this.x` take the field's type; a parameter that
  // gives its own type (`List<Widget> this.children`) keeps it.
  text = text.replaceAllMapped(
    RegExp(r'([({,]\s*(?:required\s+)?)this\.(\w+)'),
    (m) {
      final type = fieldType(body, m.group(2)!);
      return '${m.group(1)}${type == null ? '' : '$type '}${m.group(2)}';
    },
  );
  text = text.replaceAll(' this.', ' ');
  return '${c.name}${found.group(1) ?? ''}$text';
}

/// The declared type of the field [name] in a class [body]: `final
/// String? name;` gives `String?`.
String? fieldType(String body, String name) {
  final n = RegExp.escape(name);
  final declared =
      RegExp(
        '^\\s*(?:late\\s+)?(?:final|var)\\s+([\\w<>?, .]+?)\\s+$n\\s*[;=]',
        multiLine: true,
      ).firstMatch(body) ??
      RegExp(
        '^\\s*(?:late\\s+)?([A-Z][\\w<>?, .]*?|int|double|num|bool)\\s+$n\\s*;',
        multiLine: true,
      ).firstMatch(body);
  return declared?.group(1)?.trim();
}

/// The app's own type names in [text] (a type as written), core names
/// left out.
List<String> typeNames(String text, Map<String, DartClass> classes) => [
  for (final m in RegExp(r'\b[A-Z]\w*').allMatches(text))
    if (!_coreTypes.contains(m.group(0)) && classes.containsKey(m.group(0)))
      m.group(0)!,
];

/// The folder a screen's own widgets live in: the path up to `/views/`, or
/// the screen file's folder's parent.
String featureDir(String path) {
  final views = path.indexOf('/views/');
  if (views > 0) return path.substring(0, views);
  final parts = path.split('/')..removeLast();
  if (parts.length > 2) parts.removeLast();
  return parts.join('/');
}

/// [screen]'s file and the view files it imports from its own feature
/// folder (its widgets, not its controllers or repositories), followed
/// through their imports.
List<DartSource> featureFiles(
  DartSource screen,
  Map<String, DartSource> byPath,
  String appName,
) {
  final dir = '${featureDir(screen.path)}/';
  final seen = <String>{screen.path};
  final out = <DartSource>[screen];
  final queue = [screen];
  final import = RegExp(
    r'''^\s*(?:import|part)\s+['"]([^'"]+)['"]''',
    multiLine: true,
  );
  while (queue.isNotEmpty) {
    final s = queue.removeLast();
    for (final m in import.allMatches(s.text)) {
      final uri = m.group(1)!;
      String? path;
      if (uri.startsWith('package:$appName/')) {
        path = 'lib/${uri.substring('package:$appName/'.length)}';
      } else if (!uri.contains(':')) {
        path = _normalise(
          '${s.path.substring(0, s.path.lastIndexOf('/'))}/$uri',
        );
      }
      if (path == null ||
          !path.startsWith(dir) ||
          !_isView(path, dir) ||
          isScreenFile(path)) {
        continue;
      }
      if (!seen.add(path)) continue;
      final next = byPath[path];
      if (next == null) continue;
      out.add(next);
      queue.add(next);
    }
  }
  return out;
}

/// Whether [path] holds a screen of its own: in a `screens/` or `pages/`
/// folder, or named `…_screen.dart` or `…_page.dart`. A screen that opens
/// another imports it, and the other's widgets are not drawn on this one:
/// trial 5 lifted scan review's `_RecordCard` from receipt review, which
/// only imports it.
bool isScreenFile(String path) =>
    RegExp(r'/(?:screens|pages)/').hasMatch(path) ||
    RegExp(r'_(?:screen|page)\.dart$').hasMatch(path);

/// Whether [path] in the feature folder [dir] is a view: under `views/`
/// or `widgets/`, or beside the screen in a feature with neither.
bool _isView(String path, String dir) {
  final rest = path.substring(dir.length);
  return rest.contains('views/') ||
      rest.contains('widgets/') ||
      !RegExp(
        r'(controllers?|repositor(y|ies)|services?|models?|data|'
        r'providers?|api)/',
      ).hasMatch(rest);
}

String _normalise(String path) {
  final out = <String>[];
  for (final p in path.split('/')) {
    if (p == '.' || p.isEmpty) continue;
    if (p == '..' && out.isNotEmpty) {
      out.removeLast();
    } else {
      out.add(p);
    }
  }
  return out.join('/');
}

/// A provider read by a view: `ref.watch(xProvider`, `ref.read(…`,
/// `ref.listen(…`, with or without a type argument.
final _reads = RegExp(
  r'\bref\s*\.\s*(?:watch|read|listen|invalidate)\s*(?:<[^>(]*>)?\s*\(\s*'
  r'(\w+Provider)\b',
);

final _literal = RegExp(r"""(?<![\w$])(['"])([^'"$\\\n]{2,90})\1""");

/// Words written on a screen in [texts]: string literals that read as
/// words (a capital or a space, no path, key or code), at most [most].
List<String> screenWords(Iterable<String> texts, {int most = 14}) {
  // Every candidate first, then the phrases (an example sentence, a title)
  // before single words: ten month names once filled the list, and the
  // example sentence that named a real shop was cut.
  // Example text first (in quote marks, or with a figure in a sentence:
  // where an app names real shops), then phrases, then single words.
  final all = _wordsIn(texts);
  bool example(String w) =>
      RegExp('[“”"]').hasMatch(w) ||
      (w.contains(' ') && RegExp(r'\d').hasMatch(w));
  final examples = all.where(example).toList();
  final phrases = all.where((w) => w.contains(' ') && !example(w)).toList();
  final single = all.where((w) => !w.contains(' ') && !example(w)).toList();
  return [...examples, ...phrases, ...single].take(most).toList();
}

List<String> _wordsIn(Iterable<String> texts) {
  final out = <String>{};
  for (final text in texts) {
    final code = text
        .split('\n')
        .where((l) {
          final t = l.trimLeft();
          return !t.startsWith('import ') &&
              !t.startsWith('export ') &&
              !t.startsWith('part ') &&
              !t.startsWith('//') &&
              !t.startsWith('@');
        })
        .join('\n');
    for (final m in _literal.allMatches(code)) {
      final w = m.group(2)!.trim();
      if (w.length < 2 || !RegExp(r'[A-Za-z]').hasMatch(w)) continue;
      if (!RegExp(r'[A-Z ]').hasMatch(w)) continue;
      if (RegExp(r'[/_{}<>=;]|^\w+\.\w+$|^[a-z]+[A-Z]\w*$').hasMatch(w)) {
        continue;
      }
      out.add(w);
      if (out.length >= 200) return out.toList();
    }
  }
  return out.toList();
}

final _opens = RegExp(
  r'\b(?:show\w*Dialog|showModalBottomSheet|showCupertinoModalPopup|'
  r'showGeneralDialog|\w*(?:Alert|Dialog|Sheet|Popup|Modal)\w*\.show\w*)'
  r'\s*(?:<[^>(]*>)?\s*\(',
);

/// The widgets a film can lift, show alone or turn into another, in
/// [texts] (a screen's file and its feature's widgets): the classes they
/// construct whose names end like a component (a card, a tile, a row, a
/// chart, a gauge, a meter, a bar, a panel, a summary, a banner, a badge, a
/// chip, a button), in order of first use, with a count when used more
/// than once (`AppCard ×3`), [most] at most. Flutter's own (`Card`,
/// `ListTile`, `AppBar`, `ElevatedButton`) are left out: name the app's.
List<String> screenParts(Iterable<String> texts, {int most = 14}) {
  final made = RegExp(
    r'(?<![\w.])(?:const\s+|new\s+)?([A-Z_][A-Za-z0-9_]*?'
    r'(?:Card|Tile|Row|Chart|Gauge|Meter|Bar|Panel|Summary|Banner|Badge|'
    r'Chip|Button|Btn))(?:<[^>()]*>)?(?:\.(\w+))?\(',
  );
  final declared = RegExp(r'class\s+([A-Z_]\w*)');
  final counts = <String, int>{};
  // `SayItSummary.word(…)` calls a static method and builds nothing: the
  // static methods of the classes [texts] declare.
  final statics = <String, Set<String>>{};
  for (final t in texts) {
    for (final c in RegExp(r'class\s+([A-Z_]\w*)').allMatches(t)) {
      final s = staticMethodsOf(t, c.group(1)!);
      if (s.isNotEmpty) (statics[c.group(1)!] ??= {}).addAll(s);
    }
  }
  for (final text in texts) {
    // A widget named in a comment is not built.
    final t = text.replaceAll(RegExp(r'//.*$', multiLine: true), '');
    for (final m in made.allMatches(t)) {
      final name = m.group(1)!;
      if (_flutterParts.contains(name)) continue;
      if (statics[name]?.contains(m.group(2)) ?? false) continue;
      counts[name] = (counts[name] ?? 0) + 1;
    }
    // A widget's own constructor (`const FooCard({super.key, …})`) is a
    // declaration, not a use.
    for (final c in declared.allMatches(t)) {
      final name = c.group(1)!;
      final own = RegExp(
        '^\\s*(?:const\\s+)?${RegExp.escape(name)}\\s*\\(\\s*\\{?\\s*(?:super\\.key|this\\.|Key\\?|required)',
        multiLine: true,
      ).allMatches(t).length;
      if (counts.containsKey(name)) {
        counts[name] = counts[name]! - own;
        if (counts[name]! <= 0) counts.remove(name);
      }
    }
  }
  return [
    for (final e in counts.entries.take(most))
      e.value > 1 ? '${e.key} ×${e.value}' : e.key,
  ];
}

/// The static methods the class [type] declares in [text]; empty when
/// [text] does not declare it.
Set<String> staticMethodsOf(String text, String type) {
  final own = classOf(type).firstMatch(text);
  if (own == null) return const {};
  final brace = text.indexOf('{', own.end);
  if (brace < 0) return const {};
  return {
    for (final m in RegExp(
      r'\bstatic\s+(?:[\w<>?,\s]+?\s+)?(\w+)\s*(?:<[^>()]*>)?\(',
    ).allMatches(balanced(text, brace)))
      m.group(1)!,
  };
}

/// The line that declares the class [type].
RegExp classOf(String type) => RegExp(
  r'^(?:(?:abstract|final|sealed|base|interface)\s+)*class\s+' +
      RegExp.escape(type) +
      r'\b',
  multiLine: true,
);

const _flutterParts = {
  'AppBar', 'SliverAppBar', 'SnackBar', 'TabBar', 'BottomAppBar', //
  'NavigationBar', 'BottomNavigationBar', 'SearchBar', 'ButtonBar',
  'ListTile', 'CheckboxListTile', 'SwitchListTile', 'RadioListTile',
  'ExpansionTile', 'GridTile', 'ElevatedButton', 'TextButton',
  'OutlinedButton', 'FilledButton', 'IconButton', 'FloatingActionButton',
  'BackButton', 'CloseButton', 'DropdownButton', 'PopupMenuButton',
  'ToggleButton', 'SegmentedButton', 'MenuItemButton', 'RawMaterialButton',
  'CupertinoButton', 'ActionChip', 'FilterChip', 'ChoiceChip', 'InputChip',
  'RawChip', 'LinearProgressBar', 'Scrollbar', 'RawScrollbar',
  'CupertinoNavigationBar', 'CupertinoTabBar', 'TableRow', 'DataRow',
  'MaterialBanner', 'ProgressBar',
};

/// The dialogs and sheets [files] can open, each named by the first words
/// after its call (its title, most often) and where it is, with the
/// function it is opened in and the conditions that return before it
/// (`not when prefs.sharesFigures`: the fake that keeps it shut). A seam's
/// in-between state can set one off over the film (a question shown before
/// its answer, and the app asked for consent). At most [most].
List<String> screenDialogs(List<DartSource> files, {int most = 6}) {
  final out = <String>[];
  for (final f in files) {
    for (final m in _opens.allMatches(f.text)) {
      final line = '\n'.allMatches(f.text.substring(0, m.start)).length + 1;
      final after = f.text.substring(
        m.end,
        (m.end + 500).clamp(0, f.text.length),
      );
      final title = _dialogTitle(after);
      final guard = dialogGuard(f.text, m.start);
      out.add(
        '${title.isEmpty ? m.group(0)!.replaceAll(RegExp(r'\s*\($'), '') : '"${title.first}"'}'
        ' (${f.path}:$line'
        '${guard.function == null ? '' : ', in ${guard.function}'}'
        '${guard.unless.isEmpty ? '' : ', not when ${guard.unless.join(' or ')}'}'
        '${guard.providers.isEmpty ? '' : ': fake ${guard.providers.join(' and ')} so it holds'})',
      );
      if (out.length >= most) return out;
    }
  }
  return out;
}

/// A dialog's name, from the text after its call: its `title:`, else the
/// first words in it, in order (not ranked as a screen's words are, which
/// would pick a sentence from its body).
List<String> _dialogTitle(String after) {
  final t = RegExp(
    r'''title\s*:\s*(['"])([^'"\n]{2,90})\1''',
  ).firstMatch(after);
  if (t != null) return [t.group(2)!.trim()];
  final first = _wordsIn([after]);
  return first.isEmpty ? const [] : [first.first];
}

/// The function in [text] a call at [at] is made in, and the conditions
/// that return before the call in it (`if (prefs.sharesFigures) return
/// true;` gives `prefs.sharesFigures`).
({String? function, List<String> unless, List<String> providers}) dialogGuard(
  String text,
  int at,
) {
  final before = text.substring(0, at);
  final head = RegExp(
    r'^[ \t]*(?:static\s+)?(?:Future<[^\n]*?>|FutureOr<[^\n]*?>|void|bool|'
    r'[A-Z][\w]*(?:<[^\n]*?>)?\??)\s+(\w+)\s*\(',
    multiLine: true,
  ).allMatches(before).lastOrNull;
  final body = head == null
      ? before.substring((before.length - 600).clamp(0, before.length))
      : before.substring(head.end);
  final unless = [
    for (final g in RegExp(
      r'\bif\s*\((.{1,80}?)\)\s*\{?\s*return\b',
    ).allMatches(body))
      g.group(1)!.trim(),
  ];
  // Where each condition's value comes from: a provider read into it.
  final providers = <String>[];
  for (final u in unless) {
    final name = RegExp(r'^!?\s*(\w+)').firstMatch(u)?.group(1);
    if (name == null) continue;
    final read = RegExp(
      '\\b${RegExp.escape(name)}\\s*=\\s*(?:await\\s+)?ref\\s*\\.\\s*'
      '(?:read|watch)\\s*\\(\\s*(\\w+Provider)',
    ).firstMatch(body);
    final provider = read?.group(1);
    if (provider != null && !providers.contains(provider)) {
      providers.add(provider);
    }
  }
  return (function: head?.group(1), unless: unless, providers: providers);
}

/// The dialogs [files] open on their own, unless a condition holds: each
/// one's title, the conditions and the providers they come from (a seam's
/// in-between state set one off in three timed runs: a question shown
/// before its answer, and the app asked for consent over the film).
List<({String title, List<String> unless, List<String> providers})>
guardedDialogs(List<DartSource> files) {
  final out = <({String title, List<String> unless, List<String> providers})>[];
  for (final f in files) {
    for (final m in _opens.allMatches(f.text)) {
      final guard = dialogGuard(f.text, m.start);
      if (guard.providers.isEmpty) continue;
      final after = f.text.substring(
        m.end,
        (m.end + 500).clamp(0, f.text.length),
      );
      final title = _dialogTitle(after);
      out.add((
        title: title.isEmpty ? 'a dialog' : '"${title.first}"',
        unless: guard.unless,
        providers: guard.providers,
      ));
    }
  }
  return out;
}

/// A list of overrides the app's tests share (`List<Override> appOverrides(…)`,
/// `final demoOverrides = <Override>[…]`): its name, how
/// it is called, where it is, and the providers it fakes (with those of the
/// lists it spreads).
typedef OverrideList = ({
  String name,
  String call,
  String path,
  int line,
  Set<String> fakes,
});

final _listFunction = RegExp(
  r'^(?:List|Iterable)<Override>\s+(\w+)\s*(\([^)]*\))?\s*(?:=>|\{)',
  multiLine: true,
);
final _listVariable = RegExp(
  r'^(?:final|const)\s+(?:(?:List|Iterable)<Override>\s+)?(\w*[Oo]verrides)\s*=',
  multiLine: true,
);
final _overridden = RegExp(
  r'\b(\w+Provider)\b(?:\s*\([^)]*\))?\s*\.\s*override\w*\s*\(',
);

/// The override lists in [fakes] that fake two providers or more, most
/// first: the host puts them in its `ProviderScope`, and a screen needs
/// only what they leave out. (Runs 7 and 8 built their hosts on Khumio's
/// `appOverrides` and `marketingOverrides`.)
List<OverrideList> overrideLists(List<DartSource> fakes) {
  final found =
      <({String name, String call, String path, int line, String body})>[];
  for (final s in fakes) {
    for (final m in [
      ..._listFunction.allMatches(s.text),
      ..._listVariable.allMatches(s.text),
    ]) {
      final open = s.text.indexOf(RegExp(r'[\[{(]'), m.end - 1);
      if (open < 0) continue;
      final body = balanced(s.text, open);
      final params = m.groupCount > 1 ? m.group(2) : null;
      found.add((
        name: m.group(1)!,
        call: params == null
            ? m.group(1)!
            : '${m.group(1)}${params.replaceAll(RegExp(r'\s+'), ' ')}',
        path: s.path,
        line: '\n'.allMatches(s.text.substring(0, m.start)).length + 1,
        body: body,
      ));
    }
  }
  Set<String> own(String body) => {
    for (final m in _overridden.allMatches(body)) m.group(1)!,
  };
  final out = <OverrideList>[];
  for (final f in found) {
    final fakes = own(f.body);
    // A list that spreads another (`...appOverrides(session)`) fakes what
    // that one does too.
    for (final g in found) {
      if (g.name != f.name &&
          RegExp(
            '\\.\\.\\.?\\s*${RegExp.escape(g.name)}\\b',
          ).hasMatch(f.body)) {
        fakes.addAll(own(g.body));
      }
    }
    // A private list (`_accountData`) cannot be imported by the host.
    if (fakes.length < 2 || f.name.startsWith('_')) continue;
    out.add((
      name: f.name,
      call: f.call,
      path: f.path,
      line: f.line,
      fakes: fakes,
    ));
  }
  out.sort((a, b) => b.fakes.length.compareTo(a.fakes.length));
  return out;
}

/// The providers each provider in [sources] reads where it is declared
/// (`ref.watch(…)` in its body, or in its notifier class's), by name.
Map<String, Set<String>> providerDeps(
  List<DartSource> sources,
  Map<String, DartClass> classes,
) {
  final out = <String, Set<String>>{};
  Set<String> readsIn(String text) => {
    for (final m in _reads.allMatches(text)) m.group(1)!,
  };
  for (final s in sources) {
    for (final m in _providerHead.allMatches(s.text)) {
      var at = m.end;
      if (at < s.text.length && s.text[at] == '<') {
        at += balanced(s.text, at).length;
      }
      final open = s.text.indexOf('(', at);
      if (open < 0 || open - at > 40) continue;
      final body = balanced(s.text, open);
      final deps = readsIn(body);
      // A notifier's state comes from its class (`Foo.new`, `() => Foo()`).
      for (final c in RegExp(r'\b([A-Z]\w*)(?:\.new|\s*\()').allMatches(body)) {
        if (classes[c.group(1)!] case final k?) deps.addAll(readsIn(k.body));
      }
      out.putIfAbsent(m.group(1)!, () => deps);
    }
  }
  for (final c in classes.values) {
    if (!RegExp(r'extends\s+_\$').hasMatch(c.header)) continue;
    out.putIfAbsent('${_lowerFirst(c.name)}Provider', () => readsIn(c.body));
  }
  return out;
}

/// What [reads] still need faked when [faked] are, as the providers at the
/// root of it: a provider that only works out its value from others that
/// are faked (or are, in turn) needs nothing, and neither does one that
/// holds a screen's own state with no reads (a `StateProvider`, a
/// `Notifier` that reads nothing). A read that is short only because
/// something it reads is gives that one instead (fake the clock, and the
/// month's totals worked out from it follow). What is left reaches past
/// the app: a repository, a platform, a clock.
List<String> stillToFake(
  List<String> reads,
  Set<String> faked,
  Map<String, Set<String>> deps,
  Map<String, ProviderDecl> providers,
) {
  final memo = <String, bool>{};
  bool ok(String id, Set<String> seen) {
    if (faked.contains(id)) return true;
    if (memo[id] case final known?) return known;
    if (!seen.add(id)) return false;
    final d = deps[id] ?? const <String>{};
    final kind = providers[id]?.kind ?? '';
    final result = d.isEmpty
        ? RegExp(
            r'^(StateProvider|StateNotifierProvider|NotifierProvider|'
            r'ChangeNotifierProvider)\b',
          ).hasMatch(kind)
        : d.every((x) => ok(x, seen));
    memo[id] = result;
    return result;
  }

  final out = <String>[];
  void roots(String id, Set<String> seen) {
    if (ok(id, <String>{}) || !seen.add(id)) return;
    final short = [
      for (final d in deps[id] ?? const <String>{})
        if (!ok(d, <String>{})) d,
    ];
    if (short.isEmpty) {
      if (!out.contains(id)) out.add(id);
      return;
    }
    for (final d in short) {
      roots(d, seen);
    }
  }

  for (final id in reads) {
    roots(id, <String>{});
  }
  return out;
}

/// The screen in [all] that [word] names best: its name without
/// `Screen`/`Page` equal to the word (any case, `-` and `_` ignored), else
/// the shortest name that holds it, else the first whose path does.
DartClass? bestScreen(String word, List<DartClass> all) {
  String flat(String s) => s.toLowerCase().replaceAll(RegExp(r'[-_ ]'), '');
  final w = flat(word);
  String bare(DartClass c) =>
      flat(c.name).replaceFirst(RegExp(r'(screen|page)$'), '');
  final exact = all.where((c) => bare(c) == w);
  if (exact.isNotEmpty) return exact.first;
  final named = all.where((c) => flat(c.name).contains(w)).toList()
    ..sort((a, b) => a.name.length.compareTo(b.name.length));
  if (named.isNotEmpty) return named.first;
  return all.where((c) => flat(c.path).contains(w)).firstOrNull;
}

/// A screen's name as a label: `JoinRequestScreen` gives `Join request`.
String screenLabel(String name) {
  final bare = name.replaceFirst(RegExp(r'(Screen|Page)$'), '');
  final words = RegExp(
    r'[A-Z]+(?![a-z])|[A-Z]?[a-z]+|\d+',
  ).allMatches(bare).map((m) => m.group(0)!).toList();
  if (words.isEmpty) return name;
  return [
    words.first,
    for (final w in words.skip(1))
      w.length > 1 && w == w.toUpperCase() ? w : w.toLowerCase(),
  ].join(' ');
}

/// Where the app's tests and harness ([fakes], paths and texts) override
/// [provider]: how many times, and the first line that does.
({int count, String? first}) overridesOf(
  String provider,
  List<DartSource> fakes,
) {
  final pattern = RegExp(
    '\\b${RegExp.escape(provider)}(?:\\([^)]*\\))?'
    r'\s*\.\s*override\w*\s*\(',
  );
  var count = 0;
  String? first;
  for (final s in fakes) {
    for (final m in pattern.allMatches(s.text)) {
      count++;
      if (first == null) {
        final line = '\n'.allMatches(s.text.substring(0, m.start)).length + 1;
        final start = s.text.lastIndexOf('\n', m.start) + 1;
        var end = s.text.indexOf('\n', m.start);
        if (end < 0) end = s.text.length;
        var code = s.text.substring(start, end).trim();
        if (code.length > 110) code = '${code.substring(0, 107)}...';
        first = '${s.path}:$line  $code';
      }
    }
  }
  return (count: count, first: first);
}

/// The app's screen classes in [classes]: widgets named `…Screen` or
/// `…Page`, in path order.
List<DartClass> screenClasses(Map<String, DartClass> classes) {
  final out = [
    for (final c in classes.values)
      if (RegExp(r'(Screen|Page)$').hasMatch(c.name) &&
          c.path.startsWith('lib/') &&
          !c.name.startsWith('_') &&
          _widgetBases.any(
            (b) => RegExp('extends\\s+$b\\b').hasMatch(c.header),
          ))
        c,
  ];
  out.sort((a, b) => a.path.compareTo(b.path));
  return out;
}

/// Whether [c] matches any of [words] (in its name or its path, any case,
/// `-` and `_` ignored).
bool screenMatches(DartClass c, List<String> words) {
  if (words.isEmpty) return true;
  String flat(String s) => s.toLowerCase().replaceAll(RegExp(r'[-_ ]'), '');
  final hay = '${flat(c.name)} ${flat(c.path)}';
  return words.any((w) => hay.contains(flat(w)));
}

/// How many of a screen's reads `screens` gives in full.
const fullReads = 8;

/// What `blaq_reel screens [words]` prints for the app at [appRoot]: with
/// no [words], every screen on a line; with words, those screens in full,
/// and the types their providers give. With [kit], each word names one
/// screen (its best match) and a kit to start from follows: the `screens:`
/// map, keyed by the words, with only what the app's shared override
/// lists leave to fake.
String describeScreens(String appRoot, List<String> words, {bool kit = false}) {
  final roots = sourceRoots(appRoot);
  final sources = readSources(appRoot, roots);
  final byPath = {for (final s in sources) s.path: s};
  final classes = indexClasses(sources);
  final providers = indexProviders(sources, classes);
  final appName = _appName(appRoot);
  final all = screenClasses(classes);
  final b = StringBuffer();
  if (words.isEmpty) {
    b.writeln(
      '${all.length} screens in ${roots.join(', ')}. Name some '
      '(`screens wallet budgets`) for what each reads, its words, and '
      'where the app\'s tests override it.',
    );
    for (final c in all) {
      b.writeln('  ${constructorOf(c)}  ${c.path}');
    }
    return b.toString();
  }
  final named = <String, DartClass>{
    if (kit)
      for (final w in words) w: ?bestScreen(w, all),
  };
  final picked = kit
      ? {...named.values}.toList()
      : [
          for (final c in all)
            if (screenMatches(c, words)) c,
        ];
  if (picked.isEmpty) {
    b.writeln(
      'No screen matches ${words.join(', ')}: '
      '`dart run blaq_reel screens` lists them all.',
    );
    return b.toString();
  }
  final fakes = _fakeSources(appRoot);
  final lists = overrideLists(fakes);
  final faked = {for (final l in lists) ...l.fakes};
  final deps = providerDeps(sources, classes);
  // What a screen reads that no shared list fakes: the kit's to fake.
  final leftOver = <DartClass, List<String>>{};
  // The dialogs a screen opens on its own unless a fake says otherwise.
  final shut =
      <
        DartClass,
        List<({String title, List<String> unless, List<String> providers})>
      >{};
  final types = <String>[];
  void addTypes(String text) {
    for (final t in typeNames(text, classes)) {
      final c = classes[t]!;
      if (types.contains(t) ||
          RegExp(
            r'(Controller|Notifier|Repository|Api|Client|Service|Screen|Page)$',
          ).hasMatch(t) ||
          _widgetBases.any((w) => c.header.contains(w)) ||
          RegExp(r'\w(\.\w+)?\(\)$|\._\w*\(').hasMatch(constructorOf(c))) {
        continue;
      }
      types.add(t);
    }
  }

  b.writeln(
    '${picked.length} of ${all.length} screens. "reads" are the providers '
    'the screen and its own widgets read: override them in the kit '
    '(the app\'s tests already do where it says so).',
  );
  b.writeln(
    'Read each screen\'s words for a real company, shop or brand name '
    '(the app\'s own example text counts: "Spent 760 at <a real shop>"): '
    'the film must not show one, so keep it off screen.',
  );
  if (lists.isNotEmpty) {
    b
      ..writeln()
      ..writeln(
        'The app\'s tests share these override lists: put them in the '
        'host\'s ProviderScope (overrides: [...${lists.first.name}(…), …]), '
        'and each screen needs only the reads they leave out:',
      );
    for (final l in lists) {
      b.writeln(
        '  ${l.call}  ${l.path}:${l.line}  (fakes ${l.fakes.length} '
        'providers)',
      );
    }
  }
  for (final c in picked) {
    final source = byPath[c.path]!;
    final files = featureFiles(source, byPath, appName);
    final read = <String>[];
    for (final f in files) {
      for (final m in _reads.allMatches(f.text)) {
        final id = m.group(1)!;
        if (providers.containsKey(id) && !read.contains(id)) read.add(id);
      }
    }
    final made = constructorOf(c);
    addTypes(made);
    b
      ..writeln()
      ..writeln('${c.name}  ${c.path}')
      ..writeln('  new:   $made');
    if (read.isEmpty) {
      b.writeln('  reads: no providers (its data comes in its constructor)');
    }
    // The first [fullReads] in full (the screen's own file reads first);
    // the rest by name: a screen of many widgets read twenty, and the
    // whole answer ran to 26k tokens.
    leftOver[c] = stillToFake(read, faked, deps, providers);
    shut[c] = guardedDialogs(files);
    for (final (i, id) in read.take(fullReads).indexed) {
      final p = providers[id]!;
      addTypes(p.kind);
      final by = [
        for (final l in lists)
          if (l.fakes.contains(id)) '${l.name}(…)',
      ];
      b.writeln(
        '  ${i == 0 ? 'reads:' : '      '} $id  ${p.kind}  (${p.path})',
      );
      if (by.isNotEmpty) {
        b.writeln('           faked by ${by.join(' and ')}');
        continue;
      }
      final o = overridesOf(id, fakes);
      b.writeln(
        o.count == 0
            ? '           the app\'s tests: never overridden'
            : '           the app\'s tests (${o.count}×): ${o.first}',
      );
    }
    if (read.length > fullReads) {
      b.writeln(
        '  also reads: ${read.skip(fullReads).join(', ')} (one more `screens '
        '<its name>` only if the screen needs one of these faked)',
      );
    }
    final said = screenWords(files.map((f) => f.text), most: 10);
    if (said.isNotEmpty) {
      b.writeln('  words: ${said.map((w) => '"$w"').join(', ')}');
    }
    final parts = screenParts(files.map((f) => f.text));
    if (parts.isNotEmpty) {
      b.writeln(
        '  parts: ${parts.join(', ')} (what part, alone, becomes and '
        '[part-n] can name; #n counts them on the screen as drawn)',
      );
    }
    final asks = screenDialogs(files);
    if (asks.isNotEmpty) {
      b.writeln(
        '  opens: ${asks.join(', ')}: keep these shut in the film '
        '(the fakes give the answer)',
      );
    }
  }
  // The types, and the app's types their fields name, once each.
  // The types the reads give, and (while there are few) the app's types
  // their fields name.
  final first = types.length;
  for (var i = 0; i < first && types.length < 16; i++) {
    addTypes(constructorOf(classes[types[i]]!));
  }
  if (types.isNotEmpty) {
    b
      ..writeln()
      ..writeln('The types they give (their constructors):');
    for (final t in types) {
      final c = classes[t]!;
      b.writeln('  ${constructorOf(c)}  ${c.path}');
    }
  }
  if (kit) {
    b
      ..writeln()
      ..write(
        kitDraft(
          named,
          appName: appName,
          riverpod: _riverpodOf(appRoot),
          leftOver: leftOver,
          shut: shut,
          providers: providers,
          missing: [
            for (final w in words)
              if (!named.containsKey(w)) w,
          ],
        ),
      );
  }
  return b.toString();
}

/// The kit `screens --kit` drafts: imports, then the `screens:` map for
/// `app_reels/kit.dart` (init wrote its type, palette and the rest), each
/// screen under the word that named it, labelled from its name, its
/// required arguments marked to fill, and a `ProviderScope` listing (as
/// comments) only what [leftOver] says no shared list fakes.
String kitDraft(
  Map<String, DartClass> named, {
  required String appName,
  required String? riverpod,
  required Map<DartClass, List<String>> leftOver,
  required Map<String, ProviderDecl> providers,
  Map<
        DartClass,
        List<({String title, List<String> unless, List<String> providers})>
      >
      shut =
      const {},
  List<String> missing = const [],
}) {
  final b = StringBuffer()
    ..writeln(
      'A kit to start from: these imports and this `screens:` map go in '
      'app_reels/kit.dart (init wrote its type and palette). Fill what it '
      'marks /* … */, fake what each scope lists, and keep the brief\'s ids.',
    );
  if (missing.isNotEmpty) {
    b.writeln('No screen matches: ${missing.join(', ')}.');
  }
  b
    ..writeln()
    ..writeln('```dart');
  final scoped =
      riverpod != null &&
      (leftOver.values.any((l) => l.isNotEmpty) ||
          shut.values.any((l) => l.isNotEmpty));
  if (scoped) b.writeln("import 'package:$riverpod/$riverpod.dart';");
  for (final path in {for (final c in named.values) c.path}..toList()) {
    if (path.startsWith('lib/')) {
      b.writeln("import 'package:$appName/${path.substring(4)}';");
    }
  }
  b
    ..writeln()
    ..writeln('  screens: {');
  for (final MapEntry(key: id, value: c) in named.entries) {
    final args = _requiredArgs(constructorOf(c));
    final make = args.isEmpty
        ? 'const ${c.name}()'
        : '${c.name}(${args.map((a) => '${a.name}: /* ${a.type} */').join(', ')})';
    final left = riverpod == null ? const <String>[] : leftOver[c] ?? const [];
    final keep = riverpod == null
        ? const <
            ({String title, List<String> unless, List<String> providers})
          >[]
        : shut[c] ?? const [];
    b.writeln("    '$id': ReelScreen(");
    if (left.isEmpty && keep.isEmpty) {
      b.writeln('      $make,');
    } else {
      b
        ..writeln('      ProviderScope(')
        ..writeln('        overrides: [');
      for (final d in keep) {
        b.writeln(
          '          // KEEP SHUT: ${d.title} opens over the film unless '
          '${d.unless.join(' or ')}: fake ${d.providers.join(' and ')} so it '
          'holds',
        );
      }
      // The rest on one line, as a hint: in the timed runs none of them
      // needed a fake, and a line each sent the agent checking each.
      final rest = [
        for (final id in left)
          if (!keep.any((d) => d.providers.contains(id))) id,
      ];
      if (rest.isNotEmpty) {
        b.writeln(
          '          // the shared lists leave ${rest.join(', ')}: most need '
          'nothing; fake one only if a still shows it failing',
        );
      }
      b
        ..writeln('        ],')
        ..writeln('        child: $make,')
        ..writeln('      ),');
    }
    b
      ..writeln("      label: '${screenLabel(c.name)}',")
      ..writeln('    ),');
  }
  b
    ..writeln('  },')
    ..writeln('```');
  return b.toString();
}

/// The required parameters in a constructor as `screens` writes it
/// (`Foo({required String id, int n = 0})` gives `id`: `String`), named or
/// positional.
List<({String name, String type})> _requiredArgs(String constructor) {
  final open = constructor.indexOf('(');
  if (open < 0) return const [];
  final inner = constructor.substring(open + 1, constructor.length - 1);
  final out = <({String name, String type})>[];
  final named = inner.indexOf('{');
  final positional = named < 0 ? inner : inner.substring(0, named);
  for (final p in positional.split(',')) {
    final m = RegExp(r'^\s*(.+?)\s+(\w+)\s*$').firstMatch(p);
    if (m != null && !p.contains('[')) {
      out.add((name: m.group(2)!, type: m.group(1)!));
    }
  }
  if (named >= 0) {
    for (final m in RegExp(
      r'required\s+([^,}]+?)\s+(\w+)\s*(?=[,}])',
    ).allMatches(inner.substring(named))) {
      out.add((name: m.group(2)!, type: m.group(1)!));
    }
  }
  return out;
}

/// The Riverpod package the app uses (hooks_riverpod, else
/// flutter_riverpod), or null for none.
String? _riverpodOf(String appRoot) {
  try {
    final yaml = loadYaml(File('$appRoot/pubspec.yaml').readAsStringSync());
    final deps = yaml is YamlMap ? yaml['dependencies'] : null;
    if (deps is! YamlMap) return null;
    for (final p in ['hooks_riverpod', 'flutter_riverpod']) {
      if (deps.containsKey(p)) return p;
    }
  } on Object {
    return null;
  }
  return null;
}

String _appName(String appRoot) {
  try {
    final yaml = loadYaml(File('$appRoot/pubspec.yaml').readAsStringSync());
    if (yaml is YamlMap && yaml['name'] is String) {
      return yaml['name'] as String;
    }
  } on Object {
    return '';
  }
  return '';
}

/// The app's test files, its shared harness, fakes and fixtures first, so
/// the example override shown is one the kit can reuse.
List<DartSource> _fakeSources(String appRoot) {
  int rank(DartSource s) =>
      RegExp(
        r'harness|support|fixture|fake|golden|shot|demo|seed',
      ).hasMatch(s.path.toLowerCase())
      ? 0
      : 1;
  return _testSources(appRoot)..sort((a, b) {
    final r = rank(a).compareTo(rank(b));
    return r != 0 ? r : a.path.compareTo(b.path);
  });
}

List<DartSource> _testSources(String appRoot) {
  final out = <DartSource>[];
  for (final folder in fakeFolders) {
    final d = Directory('$appRoot/$folder');
    if (!d.existsSync()) continue;
    for (final e in d.listSync(recursive: true, followLinks: false)) {
      if (e is! File || !e.path.endsWith('.dart')) continue;
      if (out.length >= 3000) return out;
      try {
        out.add((
          path: e.path.substring(appRoot.length + 1),
          text: e.readAsStringSync(),
        ));
      } on FileSystemException {
        continue;
      }
    }
  }
  return out;
}
