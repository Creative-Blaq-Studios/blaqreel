import 'dart:convert';
import 'dart:io';

import '../src/hero/scene.dart' show pngSize;
import 'project.dart';

/// The studio's media bin: the app's logos, as the catalogue draws them, and
/// the pictures in `app_reels/media/`, for dragging onto a reel. A picture
/// dropped on the preview becomes an entry in the spec's `media`.
class MediaBin {
  /// The bin for [project], with the catalogue drawn into [catalogue].
  MediaBin(this.project, this.catalogue);

  /// The app.
  final Project project;

  /// Where the catalogue's pictures are (`<out>/studio/catalogue`).
  final String catalogue;

  /// `app_reels/media/`, where pictures are kept.
  String get dir => '${project.reels}/media';

  /// [dir] as a spec names it: from the app's folder.
  String get _rel {
    final root = project.root.absolute.path;
    final abs = Directory(dir).absolute.path;
    return abs.startsWith('$root/') ? abs.substring(root.length + 1) : dir;
  }

  static final _pictures = RegExp(r'\.(png|jpe?g|webp)$', caseSensitive: false);

  Map<String, Object?>? _logos() {
    final map = File('$catalogue/map.json');
    if (!map.existsSync()) return null;
    try {
      final logos = (jsonDecode(map.readAsStringSync()) as Map)['logos'];
      return logos is Map ? logos.cast<String, Object?>() : null;
    } on FormatException {
      return null;
    }
  }

  /// The logos (each in its dark and light ink, when drawn) and the
  /// pictures, for the editor's Media panel.
  Map<String, Object?> list() {
    final logos = <Map<String, Object?>>[];
    for (final MapEntry(:key, :value) in (_logos() ?? const {}).entries) {
      if (value is! Map) continue;
      for (final tone in const ['ink', 'paper']) {
        final id = 'logo-$key-$tone';
        if (!File('$catalogue/$id.png').existsSync()) continue;
        logos.add({
          'id': id,
          'name': '${key[0].toUpperCase()}${key.substring(1)}',
          'tone': tone == 'ink' ? 'dark' : 'light',
          'url': '/catalogue/$id.png',
          'w': value['width'],
          'h': value['height'],
        });
      }
    }
    final files = <Map<String, Object?>>[];
    final d = Directory(dir);
    if (d.existsSync()) {
      for (final f in d.listSync().whereType<File>()) {
        if (!_pictures.hasMatch(f.path)) continue;
        final name = f.uri.pathSegments.last;
        final size = pngSize(f);
        files.add({
          'name': name,
          'path': '$_rel/$name',
          'url': '/media/$name',
          if (size != null) 'w': size.$1,
          if (size != null) 'h': size.$2,
        });
      }
    }
    files.sort((a, b) => '${a['name']}'.compareTo('${b['name']}'));
    return {'logos': logos, 'files': files};
  }

  /// Keeps [bytes] as a picture named after [name] (made safe, and not over
  /// one already there), and says where it went.
  Map<String, Object?> upload(String name, List<int> bytes) {
    var base = name.split(RegExp(r'[\\/]')).last.toLowerCase();
    base = base.replaceAll(RegExp(r'[^a-z0-9._-]+'), '-');
    if (!_pictures.hasMatch(base)) base = '$base.png';
    final dot = base.lastIndexOf('.');
    final stem = base.substring(0, dot), ext = base.substring(dot);
    Directory(dir).createSync(recursive: true);
    var file = File('$dir/$base');
    for (var n = 2; file.existsSync(); n++) {
      file = File('$dir/$stem-$n$ext');
    }
    file.writeAsBytesSync(bytes);
    final saved = file.uri.pathSegments.last;
    final size = pngSize(file);
    return {
      'name': saved,
      'path': '$_rel/$saved',
      'url': '/media/$saved',
      if (size != null) 'w': size.$1,
      if (size != null) 'h': size.$2,
    };
  }

  /// Logo [id] (`logo-<name>-<ink>`) as a picture the reel can carry: its
  /// frames, the catalogue's drawing of it drawing itself, copied into
  /// `app_reels/media/brand/<id>/`. Null when the catalogue has no such
  /// logo.
  Map<String, Object?>? brand(String id) {
    final m = RegExp(r'^logo-([a-z0-9_]+)-(ink|paper)$').firstMatch(id);
    final logo = m == null ? null : (_logos() ?? const {})[m.group(1)];
    if (logo is! Map || !File('$catalogue/$id.png').existsSync()) return null;
    final frames = (logo['frames'] as num?)?.toInt() ?? 0;
    final to = Directory('$dir/brand/$id')..createSync(recursive: true);
    for (final f in to.listSync().whereType<File>()) {
      f.deleteSync();
    }
    var copied = 0;
    for (var n = 0; n < frames; n++) {
      final src = File('$catalogue/$id-$n.png');
      if (!src.existsSync()) continue;
      src.copySync('${to.path}/frame-${'$copied'.padLeft(3, '0')}.png');
      copied++;
    }
    if (copied == 0) {
      File('$catalogue/$id.png').copySync('${to.path}/frame-000.png');
    }
    return {
      'frames': '$_rel/brand/$id',
      'fps': logo['fps'] ?? 15,
      'w': logo['width'],
      'h': logo['height'],
    };
  }
}
