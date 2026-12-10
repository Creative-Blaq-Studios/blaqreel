// What a Flutter build read, kept beside the build, and the check of it
// against the files as they are now.
//
// A build is stale only when a file it read has changed. Walking every
// file of every package the app takes by path called a web build stale
// whenever any of BlaqReel's own files changed, its command line
// included, which the page never reads: a 40–150 s build for nothing.
// Flutter's depfiles say what the build read; those files are kept by
// package and path within it, with a hash of each, so a package that
// moves (BlaqReel taken from git at a new revision lands in a new folder)
// is checked by what its files hold, not by where they are.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// The files a build read, by package, with a hash of each; written once a
/// build is made, read before the next one.
class BuildInputs {
  /// Inputs as kept: [roots] maps each package's name to its folder when
  /// the build was made, [files] each package's name to its files' paths
  /// within it and their hashes. Files in no package are kept under `''`
  /// by their full path. [names] are every package's name then.
  const BuildInputs({
    required this.roots,
    required this.files,
    this.names = const [],
  });

  /// Every package the build could reach, by name, sorted: one added or
  /// taken away can change what the build writes itself (the web
  /// plugins' registrant), which no depfile lists.
  final List<String> names;

  /// The packages' folders when the build was made, by name.
  final Map<String, String> roots;

  /// The files the build read: by package name, then path within the
  /// package, to a hash of the file.
  final Map<String, Map<String, String>> files;

  /// How many files are kept.
  int get count => files.values.fold(0, (n, m) => n + m.length);

  /// The inputs read from the [depfiles] Flutter wrote, hashed now.
  /// [packages] are the packages' folders by name (a `package_config`'s);
  /// [extra] are files to keep as well (a package's `pubspec.yaml` the
  /// build reads without listing it). Files under any of [skip] are left
  /// out: Flutter's own SDK (its version is checked instead) and what the
  /// build writes itself. Null when no depfile reads.
  static BuildInputs? record({
    required List<String> depfiles,
    required Map<String, String> packages,
    List<String> extra = const [],
    List<String> skip = const [],
  }) {
    final paths = <String>{};
    var read = false;
    for (final d in depfiles) {
      final inputs = depfileInputs(d);
      if (inputs == null) continue;
      read = true;
      paths.addAll(inputs);
    }
    if (!read) return null;
    paths.addAll(extra);
    final byLength = _byLength(packages);
    final files = <String, Map<String, String>>{};
    for (final p in paths) {
      if (skip.any((s) => _under(p, s))) continue;
      final f = File(p);
      if (!f.existsSync()) continue;
      final (name, rel) = _place(p, byLength);
      (files[name] ??= {})[rel] = _hash(f);
    }
    return BuildInputs(
      names: packages.keys.toList()..sort(),
      roots: {
        for (final n in files.keys)
          if (n.isNotEmpty) n: packages[n]!,
      },
      files: files,
    );
  }

  /// Why a build that read these is stale now, or null when every file
  /// it read holds what it held. [packages] are the packages' folders now;
  /// [builtAt] is when the build was made: a file no newer, in the folder
  /// it was in, is taken as unchanged without being read. A package
  /// fetched by version from a registry (under a `hosted` folder) is never
  /// edited where it lies, so one still in its folder is not looked at.
  String? changed({
    required Map<String, String> packages,
    required DateTime builtAt,
  }) {
    if (names.isNotEmpty) {
      final now = packages.keys.toSet(), was = names.toSet();
      final added = now.difference(was), gone = was.difference(now);
      if (added.isNotEmpty) return 'the package ${added.first} was added';
      if (gone.isNotEmpty) return 'the package ${gone.first} is gone';
    }
    for (final MapEntry(key: name, value: kept) in files.entries) {
      final was = name.isEmpty ? '' : roots[name];
      final now = name.isEmpty ? '' : packages[name];
      if (now == null) return 'the package $name is gone';
      final moved = now != was;
      if (!moved && _hosted(now)) continue;
      for (final MapEntry(key: rel, value: hash) in kept.entries) {
        final path = name.isEmpty ? rel : _join(now, rel);
        final f = File(path);
        final FileStat st;
        try {
          st = f.statSync();
        } on Object {
          return '${_say(name, rel)} is gone';
        }
        if (st.type == FileSystemEntityType.notFound) {
          return '${_say(name, rel)} is gone';
        }
        if (!moved && !st.modified.isAfter(builtAt)) continue;
        if (_hash(f) != hash) return '${_say(name, rel)} changed';
      }
    }
    return null;
  }

  /// The inputs as JSON.
  Map<String, Object?> toJson() => {
    'names': names,
    'roots': roots,
    'files': files,
  };

  /// Inputs read back from [json]; null when it does not read as inputs.
  static BuildInputs? fromJson(Object? json) {
    if (json is! Map) return null;
    final roots = json['roots'], files = json['files'], names = json['names'];
    if (roots is! Map || files is! Map) return null;
    try {
      return BuildInputs(
        names: names is List ? names.cast<String>().toList() : const [],
        roots: Map<String, String>.from(roots),
        files: {
          for (final MapEntry(:key, :value) in files.entries)
            '$key': Map<String, String>.from(value as Map),
        },
      );
    } on Object {
      return null;
    }
  }

  /// Writes the inputs to [path].
  void save(String path) => File(path)
    ..createSync(recursive: true)
    ..writeAsStringSync(jsonEncode(toJson()));

  /// The inputs kept at [path]; null when there are none, or they do not
  /// read.
  static BuildInputs? load(String path) {
    try {
      return fromJson(jsonDecode(File(path).readAsStringSync()));
    } on Object {
      return null;
    }
  }

  static String _say(String name, String rel) =>
      name.isEmpty ? rel.split(RegExp(r'[/\\]')).last : '$name: $rel';

  static String _hash(File f) =>
      sha1.convert(f.readAsBytesSync()).toString().substring(0, 20);

  static bool _hosted(String root) =>
      RegExp(r'[/\\]hosted[/\\]').hasMatch(root);

  static bool _under(String path, String folder) {
    final f = folder.endsWith('/') || folder.endsWith(r'\')
        ? folder.substring(0, folder.length - 1)
        : folder;
    return path == f ||
        path.startsWith('$f/') ||
        path.startsWith('$f${Platform.pathSeparator}');
  }

  static String _join(String root, String rel) =>
      '$root${Platform.pathSeparator}$rel';

  /// The packages, the deepest folder first, so a package inside
  /// another's folder is found before it.
  static List<MapEntry<String, String>> _byLength(Map<String, String> p) =>
      p.entries.toList()
        ..sort((a, b) => b.value.length.compareTo(a.value.length));

  static (String, String) _place(
    String path,
    List<MapEntry<String, String>> byLength,
  ) {
    for (final MapEntry(key: name, value: root) in byLength) {
      if (_under(path, root) && path != root) {
        return (name, path.substring(root.length + 1));
      }
    }
    return ('', path);
  }
}

/// The files a build read, from the Make-style depfile Flutter writes
/// (`outputs: inputs`, a space in a path escaped with a backslash); null
/// when there is none, or it does not read.
List<String>? depfileInputs(String path) {
  final String text;
  try {
    text = File(path).readAsStringSync();
  } on Object {
    return null;
  }
  final colon = text.indexOf(': ');
  if (colon < 0) return null;
  final out = <String>[];
  final b = StringBuffer();
  final s = text.substring(colon + 2);
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (c == r'\' && i + 1 < s.length && s[i + 1] == ' ') {
      b.write(' ');
      i++;
    } else if (c == ' ' || c == '\n' || c == '\r') {
      if (b.isNotEmpty) out.add(b.toString());
      b.clear();
    } else {
      b.write(c);
    }
  }
  if (b.isNotEmpty) out.add(b.toString());
  return out.isEmpty ? null : out;
}
