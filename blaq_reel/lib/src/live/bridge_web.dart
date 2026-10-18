import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// The editor's page, as the live preview sees it from inside its frame.
class StudioBridge {
  /// The bridge: it starts listening at once.
  StudioBridge() {
    web.window.addEventListener(
      'message',
      ((web.MessageEvent e) {
        final data = e.data;
        if (data == null || !data.isA<JSString>()) return;
        try {
          final json = jsonDecode((data as JSString).toDart);
          if (json is Map && json['blaq'] != null) {
            _messages.add(json.cast<String, Object?>());
          }
        } on FormatException {
          // Not ours.
        }
      }).toJS,
    );
  }

  final _messages = StreamController<Map<String, Object?>>.broadcast();

  /// Messages from the editor, decoded from JSON.
  Stream<Map<String, Object?>> get messages => _messages.stream;

  /// Posts [message] to the editor as JSON.
  void send(Map<String, Object?> message) {
    final to = web.window.parent ?? web.window;
    to.postMessage(jsonEncode(message).toJS, '*'.toJS);
  }

  /// The query of the preview's own address.
  Map<String, String> get query => Uri.base.queryParameters;

  /// Reads every file through the studio, with [root] as the app's folder:
  /// the reel reads its spec, its voice's timing, its pictures and its fonts
  /// as it does in a test, and each read becomes a request to the studio
  /// that served this page.
  void readFilesThroughStudio(String root) {
    IOOverrides.global = _StudioFiles(_norm(root, '/'));
  }
}

/// `/`-separated, absolute, with `.` and `..` resolved; [path] relative to
/// [root] unless it starts with `/`.
String _norm(String path, String root) {
  final whole = path.startsWith('/') ? path : '$root/$path';
  final parts = <String>[];
  for (final s in whole.split('/')) {
    if (s.isEmpty || s == '.') continue;
    if (s == '..') {
      if (parts.isNotEmpty) parts.removeLast();
    } else {
      parts.add(s);
    }
  }
  return '/${parts.join('/')}';
}

String _dirname(String path) {
  final i = path.lastIndexOf('/');
  return i <= 0 ? '/' : path.substring(0, i);
}

/// Files and folders read from the studio, synchronously, as `dart:io`
/// reads them. Each answer is kept: the studio's files do not change under
/// one build of a reel, and a new spec is posted rather than read.
final class _StudioFiles extends IOOverrides {
  _StudioFiles(this.root);

  /// The app's folder, where a relative path starts.
  final String root;

  final _bytes = <String, Uint8List?>{};
  final _types = <String, FileSystemEntityType>{};
  final _lists = <String, List<(String, bool)>>{};

  String abs(String path) => _norm(path, root);

  /// What the studio answers at `/api/fs` for [path], as bytes; null for a
  /// file that is not there (or may not be read).
  Uint8List? _get(String query) {
    final x = web.XMLHttpRequest();
    x.open('GET', '/api/fs?$query', false);
    // Bytes, not text: each character carries one byte in its low eight bits.
    x.overrideMimeType('text/plain; charset=x-user-defined');
    x.send();
    if (x.status != 200) return null;
    final s = x.responseText;
    final out = Uint8List(s.length);
    for (var i = 0; i < s.length; i++) {
      out[i] = s.codeUnitAt(i) & 0xff;
    }
    return out;
  }

  Uint8List? read(String path) {
    final p = abs(path);
    return _bytes.putIfAbsent(
      p,
      () => _get('p=${Uri.encodeQueryComponent(p)}'),
    );
  }

  FileSystemEntityType type(String path) {
    final p = abs(path);
    return _types.putIfAbsent(p, () {
      final got = _get('p=${Uri.encodeQueryComponent(p)}&type=1');
      return switch (got == null ? '' : utf8.decode(got)) {
        'file' => FileSystemEntityType.file,
        'directory' => FileSystemEntityType.directory,
        _ => FileSystemEntityType.notFound,
      };
    });
  }

  List<(String, bool)> list(String path) {
    final p = abs(path);
    return _lists.putIfAbsent(p, () {
      final got = _get('p=${Uri.encodeQueryComponent(p)}&list=1');
      if (got == null) return const [];
      return [
        for (final e in jsonDecode(utf8.decode(got)) as List)
          ('${(e as Map)['name']}', e['dir'] == true),
      ];
    });
  }

  @override
  File createFile(String path) => _File(this, path);

  @override
  Directory createDirectory(String path) => _Directory(this, path);

  @override
  Directory getCurrentDirectory() => _Directory(this, root);

  @override
  void setCurrentDirectory(String path) {}

  @override
  Directory getSystemTempDirectory() => _Directory(this, '/tmp');

  @override
  Future<FileSystemEntityType> fseGetType(String path, bool followLinks) async =>
      type(path);

  @override
  FileSystemEntityType fseGetTypeSync(String path, bool followLinks) =>
      type(path);

  @override
  Future<bool> fseIdentical(String path1, String path2) async =>
      abs(path1) == abs(path2);

  @override
  bool fseIdenticalSync(String path1, String path2) =>
      abs(path1) == abs(path2);
}

Never _cannot(String what, String path) => throw UnsupportedError(
  'The live preview reads files and does not $what them: $path',
);

class _File implements File {
  _File(this._fs, this.path);

  final _StudioFiles _fs;

  @override
  final String path;

  String get _abs => _fs.abs(path);

  Uint8List get _data =>
      _fs.read(path) ??
      (throw PathNotFoundException(path, const OSError('Not found', 2)));

  @override
  File get absolute => _File(_fs, _abs);

  @override
  bool get isAbsolute => path.startsWith('/');

  @override
  Uri get uri => Uri.file(_abs);

  @override
  Directory get parent => _Directory(_fs, _dirname(_abs));

  @override
  bool existsSync() => _fs.read(path) != null;

  @override
  Future<bool> exists() async => existsSync();

  @override
  Uint8List readAsBytesSync() => _data;

  @override
  Future<Uint8List> readAsBytes() async => _data;

  @override
  String readAsStringSync({Encoding encoding = utf8}) =>
      encoding.decode(_data);

  @override
  Future<String> readAsString({Encoding encoding = utf8}) async =>
      readAsStringSync(encoding: encoding);

  @override
  List<String> readAsLinesSync({Encoding encoding = utf8}) =>
      const LineSplitter().convert(readAsStringSync(encoding: encoding));

  @override
  Future<List<String>> readAsLines({Encoding encoding = utf8}) async =>
      readAsLinesSync(encoding: encoding);

  @override
  int lengthSync() => _data.length;

  @override
  Future<int> length() async => lengthSync();

  @override
  DateTime lastModifiedSync() => DateTime.fromMillisecondsSinceEpoch(0);

  @override
  Future<DateTime> lastModified() async => lastModifiedSync();

  @override
  void writeAsStringSync(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) => _cannot('write', path);

  @override
  void writeAsBytesSync(
    List<int> bytes, {
    FileMode mode = FileMode.write,
    bool flush = false,
  }) => _cannot('write', path);

  @override
  bool operator ==(Object other) => other is _File && other._abs == _abs;

  @override
  int get hashCode => _abs.hashCode;

  @override
  String toString() => "File: '$path'";

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      _cannot('${invocation.memberName}', path);
}

class _Directory implements Directory {
  _Directory(this._fs, this.path);

  final _StudioFiles _fs;

  @override
  final String path;

  String get _abs => _fs.abs(path);

  @override
  Directory get absolute => _Directory(_fs, _abs);

  @override
  bool get isAbsolute => path.startsWith('/');

  @override
  Uri get uri => Uri.directory(_abs);

  @override
  Directory get parent => _Directory(_fs, _dirname(_abs));

  @override
  bool existsSync() => _fs.type(path) == FileSystemEntityType.directory;

  @override
  Future<bool> exists() async => existsSync();

  @override
  void createSync({bool recursive = false}) {}

  @override
  Future<Directory> create({bool recursive = false}) async => this;

  @override
  List<FileSystemEntity> listSync({
    bool recursive = false,
    bool followLinks = true,
  }) {
    final out = <FileSystemEntity>[];
    void walk(String dir) {
      for (final (name, isDir) in _fs.list(dir)) {
        final p = '$dir/$name';
        if (isDir) {
          out.add(_Directory(_fs, p));
          if (recursive) walk(p);
        } else {
          out.add(_File(_fs, p));
        }
      }
    }

    walk(_abs);
    return out;
  }

  @override
  Stream<FileSystemEntity> list({
    bool recursive = false,
    bool followLinks = true,
  }) => Stream.fromIterable(
    listSync(recursive: recursive, followLinks: followLinks),
  );

  @override
  bool operator ==(Object other) =>
      other is _Directory && other._abs == _abs;

  @override
  int get hashCode => _abs.hashCode;

  @override
  String toString() => "Directory: '$path'";

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      _cannot('${invocation.memberName}', path);
}
