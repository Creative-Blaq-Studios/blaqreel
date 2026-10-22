// The app's candidate features, by name: every public widget in lib/ named
// …Screen or …Page, with the area of the app it sits in (its folder under
// lib/features/, or the like), the first sentence of its doc comment, its
// route when the router or the screen names one, and the sheets and
// dialogs app_reels/inventory.json lists. Read from the source alone, so
// the agent can offer features by name before anything is built.
import 'dart:convert';
import 'dart:io';

import 'project.dart';

/// A place in the app a film could show.
class FeatureCandidate {
  /// A candidate.
  const FeatureCandidate({
    required this.id,
    required this.name,
    required this.area,
    required this.widget,
    required this.file,
    this.kind = 'screen',
    this.route,
    this.about,
    this.setup = false,
  });

  /// A kit id for it: its name in lower case, words joined by `-`.
  final String id;

  /// Its name in plain words: `SayItScreen` is "Say it".
  final String name;

  /// The part of the app it sits in, in plain words.
  final String area;

  /// The widget's class.
  final String widget;

  /// Its file, from the app's folder.
  final String file;

  /// `screen`, `sheet` or `dialog`.
  final String kind;

  /// Its router location, when one is found.
  final String? route;

  /// What it is, from its doc comment or the inventory; null when neither
  /// says.
  final String? about;

  /// Whether it is set-up or plumbing (signing in, a splash, settings), which
  /// a promo seldom shows.
  final bool setup;

  /// As JSON.
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'area': area,
    'kind': kind,
    'widget': widget,
    'file': file,
    'route': route,
    'about': about,
    'setup': setup,
  };
}

/// Folders that say nothing about the area.
const _generic = {
  'src', 'features', 'feature', 'modules', 'module', 'views', 'view', //
  'screens', 'screen', 'pages', 'page', 'ui', 'presentation', 'widgets',
  'routes', 'app',
};

/// Areas and names a promo seldom shows.
final _plumbing = RegExp(
  r'^(auth|login|log in|sign in|sign up|signin|signup|splash|shell|system|'
  r'settings|account|profile|errors?|debug|not found|reset password|'
  r'change (email|password)|delete account|verify email|choose password|'
  r'create account|welcome)$',
);

/// `SayItScreen` → `Say it`.
String featureName(String widget) {
  final base = widget.replaceFirst(RegExp(r'(Screen|Page|Sheet|Dialog)$'), '');
  final words = [
    for (final m in RegExp(
      r'[A-Z]+(?![a-z])|[A-Z]?[a-z]+|\d+',
    ).allMatches(base.isEmpty ? widget : base))
      m.group(0)!,
  ];
  if (words.isEmpty) return widget;
  return [
    words.first.length > 1 && words.first == words.first.toUpperCase()
        ? words.first
        : words.first[0].toUpperCase() + words.first.substring(1).toLowerCase(),
    for (final w in words.skip(1))
      w.length > 1 && w == w.toUpperCase() ? w : w.toLowerCase(),
  ].join(' ');
}

String _idOf(String name) => name
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-|-$'), '');

String _areaOf(String file) {
  // From the package's lib/: a shared package's `../ui/lib/x.dart` too.
  final at = file.lastIndexOf('lib/');
  final rel = at < 0 ? file : file.substring(at + 4);
  final dirs = rel.split('/')
    ..removeLast()
    ..removeWhere((d) => d == '.' || d == '..');
  final area = dirs.firstWhere(
    (d) => !_generic.contains(d.toLowerCase()),
    orElse: () => 'app',
  );
  final words = area.replaceAll(RegExp(r'[_-]+'), ' ').trim();
  return words.isEmpty
      ? 'App'
      : words[0].toUpperCase() + words.substring(1).toLowerCase();
}

/// The first sentence of the doc comment just above [index] in [text].
String? _docAbove(String text, int index) {
  final before = text.substring(0, index).split('\n')..removeLast();
  final doc = <String>[];
  for (final l in before.reversed) {
    final t = l.trim();
    if (t.startsWith('@')) continue;
    if (!t.startsWith('///')) break;
    doc.insert(0, t.substring(3).trim());
  }
  // The first paragraph only.
  final para = doc.takeWhile((l) => l.isNotEmpty).join(' ').trim();
  if (para.isEmpty) return null;
  final cleaned = para
      .replaceFirst(RegExp(r'^(Screen|Page)\s+\d+\s*[—–:-]\s*'), '')
      .replaceAll(RegExp(r'\[([^\]]+)\]'), r'$1')
      .replaceAll('`', '');
  final end = RegExp(r'[.!?](\s|$)').firstMatch(cleaned);
  final first = end == null ? cleaned : cleaned.substring(0, end.start + 1);
  return first.length > 120 ? '${first.substring(0, 117)}…' : first;
}

/// Every candidate feature in [project]'s `lib/` and its inventory, sorted
/// by area (set-up areas last), then by whether it has a route, then name.
List<FeatureCandidate> featureCandidates(Project project) {
  final root = project.root.path;
  final lib = Directory('$root/lib');
  final sources = <String, String>{};
  if (lib.existsSync()) {
    for (final f in lib.listSync(recursive: true).whereType<File>()) {
      final p = f.path;
      if (!p.endsWith('.dart') ||
          p.endsWith('.g.dart') ||
          p.endsWith('.freezed.dart')) {
        continue;
      }
      sources[p.substring(root.length + 1)] = f.readAsStringSync();
    }
  }

  // Routes: GoRoute(path: '…', … builder: … => Widget(…)), a MaterialApp's
  // routes map, and a screen's own `static const routeLocation = '…'`.
  final routes = <String, String>{};
  final consts = <String, String>{};
  final goRoute = RegExp(r'GoRoute\s*\(');
  final path = RegExp(r'''path:\s*(?:'([^']*)'|"([^"]*)"|(\w+)\.(\w+))''');
  final built = RegExp(r'=>\s*(?:const\s+)?([A-Z]\w*)\s*\(');
  final mapRoute = RegExp(
    r'''['"](/[^'"]*)['"]\s*:\s*\([^)]*\)\s*=>\s*(?:const\s+)?([A-Z]\w*)\s*\(''',
  );
  final home = RegExp(r'\bhome:\s*(?:const\s+)?([A-Z]\w*(?:Screen|Page))\s*\(');
  final screen = RegExp(
    r'^\s*(?:abstract\s+|final\s+|base\s+)*class\s+([A-Z]\w*(?:Screen|Page))\b[^{]*\bextends\s+\w+',
    multiLine: true,
  );
  final ownRoute = RegExp(
    r'''static\s+const\s+(?:String\s+)?(?:routeLocation|routePath|path)\s*=\s*['"]([^'"]+)['"]''',
  );
  for (final text in sources.values) {
    for (final c in screen.allMatches(text)) {
      final next = screen.firstMatch(text.substring(c.end));
      final body = text.substring(
        c.end,
        next == null ? text.length : c.end + next.start,
      );
      final r = ownRoute.firstMatch(body);
      if (r != null) consts[c.group(1)!] = r.group(1)!;
    }
  }
  for (final text in sources.values) {
    final starts = [for (final m in goRoute.allMatches(text)) m.end];
    for (var i = 0; i < starts.length; i++) {
      final end = i + 1 < starts.length ? starts[i + 1] : text.length;
      final chunk = text.substring(
        starts[i],
        end - starts[i] > 800 ? starts[i] + 800 : end,
      );
      final p = path.firstMatch(chunk);
      final w = built.firstMatch(chunk);
      if (p == null || w == null) continue;
      final location = p.group(1) ?? p.group(2) ?? consts[p.group(3)];
      if (location != null) routes.putIfAbsent(w.group(1)!, () => location);
    }
    for (final m in mapRoute.allMatches(text)) {
      routes.putIfAbsent(m.group(2)!, () => m.group(1)!);
    }
    // A MaterialApp's `home:` is the app's first screen, at `/`.
    for (final m in home.allMatches(text)) {
      routes.putIfAbsent(m.group(1)!, () => '/');
    }
  }

  // The inventory's words, by widget.
  final inventory = <String, Map<String, Object?>>{};
  final inv = File('${project.reels}/inventory.json');
  if (inv.existsSync()) {
    try {
      final doc = jsonDecode(inv.readAsStringSync());
      if (doc is Map && doc['items'] is List) {
        for (final i
            in (doc['items'] as List).whereType<Map<Object?, Object?>>()) {
          final kind = '${i['kind']}';
          if (kind == 'component') continue;
          inventory['${i['name']}'] = i.cast<String, Object?>();
        }
      }
    } on FormatException {
      // A broken inventory says nothing; the source still does.
    }
  }

  final out = <String, FeatureCandidate>{};
  FeatureCandidate make(
    String widget,
    String file,
    String kind,
    String? about,
    String? route,
  ) {
    final name = featureName(widget);
    final area = _areaOf(file);
    return FeatureCandidate(
      id: _idOf(name),
      name: name,
      area: area,
      widget: widget,
      file: file,
      kind: kind,
      route: route,
      about: about,
      setup:
          _plumbing.hasMatch(area.toLowerCase()) ||
          _plumbing.hasMatch(name.toLowerCase()),
    );
  }

  for (final MapEntry(key: file, value: text) in sources.entries) {
    for (final c in screen.allMatches(text)) {
      final widget = c.group(1)!;
      final i = inventory[widget];
      final about =
          (i?['description'] as String?) ??
          _docAbove(text, c.start + c.group(0)!.indexOf('class'));
      out[widget] = make(
        widget,
        file,
        'screen',
        about,
        routes[widget] ?? consts[widget] ?? (i?['route'] as String?),
      );
    }
  }
  for (final MapEntry(key: widget, value: i) in inventory.entries) {
    if (out.containsKey(widget) || widget.startsWith('_')) continue;
    out[widget] = make(
      widget,
      '${i['file'] ?? ''}',
      '${i['kind'] ?? 'screen'}',
      i['description'] as String?,
      i['route'] as String?,
    );
  }

  // Ids are unique: a second "Home" in another area is "home-<area>".
  final list = out.values.toList();
  final seen = <String, int>{};
  for (final f in list) {
    seen[f.id] = (seen[f.id] ?? 0) + 1;
  }
  final unique = [
    for (final f in list)
      seen[f.id]! > 1
          ? FeatureCandidate(
              id: '${f.id}-${_idOf(f.area)}',
              name: f.name,
              area: f.area,
              widget: f.widget,
              file: f.file,
              kind: f.kind,
              route: f.route,
              about: f.about,
              setup: f.setup,
            )
          : f,
  ];
  int rank(FeatureCandidate f) => f.setup ? 1 : 0;
  unique.sort((a, b) {
    final s = rank(a).compareTo(rank(b));
    if (s != 0) return s;
    final ar = a.area.compareTo(b.area);
    if (ar != 0) return ar;
    final r = (a.route == null ? 1 : 0).compareTo(b.route == null ? 1 : 0);
    return r != 0 ? r : a.name.compareTo(b.name);
  });
  return unique;
}

/// [found] as `blaq_reel brief --features` prints it: an area a heading,
/// a feature a line, the set-up ones last.
List<String> featureReport(String app, List<FeatureCandidate> found) {
  if (found.isEmpty) {
    return [
      'No …Screen or …Page widgets found in lib/. Read the router and lib/ '
          'yourself, or run `dart run blaq_reel inventory`.',
    ];
  }
  final out = <String>[
    'Features of $app, by area (read from lib/ and the router; nothing built):',
  ];
  String? area;
  var setup = false;
  for (final f in found) {
    if (f.setup && !setup) {
      setup = true;
      area = null;
      out.add(
        'Usually left out of a promo (setting up, signing in, settings):',
      );
    }
    if (f.area != area) {
      area = f.area;
      out.add(setup ? '  $area' : area);
    }
    final pad = setup ? '    ' : '  ';
    out.add(
      '$pad${f.id}: ${f.name}'
      '${f.kind == 'screen' ? '' : ' (${f.kind})'}'
      '${f.about == null ? '' : ' · ${f.about}'}'
      '  [${f.widget}${f.route == null ? '' : ', ${f.route}'}]',
    );
  }
  out.add(
    'Offer them by name, one multi-select question an area: three features '
    'and "You decide"; areas of one or two, together in one question '
    '(SKILL.md → step 4, round 2). Write each in plain words: what a person '
    'does there.',
  );
  return out;
}
