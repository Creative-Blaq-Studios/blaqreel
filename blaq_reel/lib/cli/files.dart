import 'dart:io';

import '../src/narration/variants.dart';
import 'project.dart';

/// Opens [path] in its app: a video in the player, a folder in Finder.
Future<void> openFile(String path) async {
  if (Platform.isMacOS) {
    await Process.run('open', [path]);
  } else if (Platform.isWindows) {
    await Process.run('cmd', ['/c', 'start', '', path]);
  } else {
    await Process.run('xdg-open', [path]);
  }
}

/// Shows [path] in Finder (or Explorer, or the file manager), selected.
Future<void> revealFile(String path) async {
  if (Platform.isMacOS) {
    await Process.run('open', ['-R', path]);
  } else if (Platform.isWindows) {
    await Process.run('explorer', ['/select,', path]);
  } else {
    await Process.run('xdg-open', [File(path).parent.path]);
  }
}

/// A `file://` link to [path], which most terminals make clickable.
String fileLink(String path) => Uri.file(File(path).absolute.path).toString();

/// The formats a reel renders in, as they appear in file names.
const reelFormats = ['vertical', 'wide', 'square', 'portrait'];

/// A final video and the captions written beside it.
const renderExts = ['mp4', 'srt', 'vtt'];

/// What a render also makes beside a final: the poster image, the YouTube
/// chapters, and the loop (`-loop.webp`, `-loop.gif`, `-loop.mp4`).
const deliverExts = ['jpg', 'chapters.txt', 'webp', 'gif'];

/// The language tag in a file name, before its extension: `.fr`, `.pt-br`.
const _langPart = r'\.[a-z]{2,3}(?:-[a-z0-9]{2,8})?';

/// Whether [name] is a final of [reel]: `<reel>.mp4` in the app's own format,
/// `<reel>-<format>.mp4` in another, either with `-4k` before the extension,
/// and the files written beside them (with [exts] such as `srt`, `vtt`,
/// `jpg`, `chapters.txt`). With [loops], the loop of a final too:
/// `<reel>-<format>-loop.gif`, and `-loop.mp4` (a silent clip, not a final).
///
/// [reel] may name a variant (`promo.fr`, `promo.hook2`, `promo.fr.hook2`):
/// its files carry the hook after the format and the language last,
/// `promo-wide-hook2-4k.fr.mp4` (`ReelVariant.stem`). A reel's own name
/// matches only its own files; with [variants], every language and hook of
/// it too.
bool isRenderOf(
  String name,
  String reel, {
  List<String> exts = const ['mp4'],
  bool loops = false,
  bool variants = false,
}) {
  final v = ReelVariant.parse(reel);
  final hook = variants
      ? '(-hook\\d+)?'
      : v.hook == null
      ? ''
      : '-hook${v.hook}';
  final lang = variants
      ? '($_langPart)?'
      : v.lang == null
      ? ''
      : RegExp.escape('.${v.lang}');
  return RegExp(
    '^${RegExp.escape(v.reel)}(-(${reelFormats.join('|')}))?$hook(-4k)?'
    '${loops ? '(-loop)?' : ''}$lang'
    '\\.(${exts.map(RegExp.escape).join('|')})\$',
  ).hasMatch(name);
}

/// Orders the files of one reel's renders: each final, then what sits beside
/// it (captions, chapters, the poster image), then its loops.
int compareOutputs(String a, String b) {
  // What the file belongs to, and where it comes among its neighbours. A
  // language's files belong to its own final (`promo-wide.fr`).
  (String, int) key(String name) {
    final loop = RegExp('^(.*)-loop($_langPart)?\\.\\w+\$').firstMatch(name);
    if (loop != null) return ('${loop[1]}${loop[2] ?? ''}', 5);
    final m = RegExp('^(.*?)((?:$_langPart)?)\\.(.+)\$').firstMatch(name);
    if (m == null) return (name, 4);
    final rank = const {'mp4': 0, 'srt': 1, 'vtt': 2, 'chapters.txt': 3};
    return ('${m[1]}${m[2]}', rank[m[3]] ?? 4);
  }

  final x = key(a), y = key(b);
  final c = x.$1.compareTo(y.$1);
  if (c != 0) return c;
  return x.$2 != y.$2 ? x.$2.compareTo(y.$2) : a.compareTo(b);
}

/// One thing a cleanup would remove: a file or folder in the output folder,
/// its size, and why it can go.
class CleanItem {
  /// Its path.
  final String path;

  /// Its size in bytes (a folder's, all of it).
  final int bytes;

  /// Why it can go.
  final String why;

  /// An item.
  const CleanItem(this.path, this.bytes, this.why);

  /// As JSON for the studio.
  Map<String, Object?> toJson() => {'path': path, 'bytes': bytes, 'why': why};
}

/// What `blaq_reel clean` removes from [project]'s output folder: the
/// working files every render and page leaves behind (previews of scratch
/// reels, stills, the map, looks and storyboard pages, thumbnails, stray
/// files), and with [finals] the finished videos too, all but the [keep]
/// newest. What the studio needs to work (the catalogue, the reels'
/// timelines, their latest previews) stays.
List<CleanItem> cleanPlan(
  Project project, {
  bool finals = false,
  int keep = 1,
}) {
  final out = Directory(project.out);
  if (!out.existsSync()) return const [];
  final items = <CleanItem>[];
  int size(FileSystemEntity e) => e is File
      ? e.lengthSync()
      : e is Directory
      ? e
            .listSync(recursive: true)
            .whereType<File>()
            .fold(0, (n, f) => n + f.lengthSync())
      : 0;
  void add(FileSystemEntity e, String why) =>
      items.add(CleanItem(e.path, size(e), why));

  const pages = {
    'stills': 'stills',
    'map': 'the parts map',
    'looks': 'the grounds compared',
    'storyboard': 'the storyboard',
  };
  final videos = <File>[];
  final beside = <File>[];
  for (final e in out.listSync()) {
    final name = e.uri.pathSegments.where((s) => s.isNotEmpty).last;
    if (e is Directory && pages.containsKey(name)) {
      add(e, '${pages[name]}, made again when asked for');
    } else if (e is File) {
      if (name.endsWith('.silent.mp4')) {
        add(e, 'left over from mixing the sound');
      } else if (_besideStem(name) != null &&
          (!_loopMp4.hasMatch(name) || isLoopClip(out.path, name))) {
        beside.add(e);
      } else if (name.endsWith('.mp4')) {
        videos.add(e);
      } else if (name != 'last.log') {
        add(e, 'a loose file');
      }
    }
  }
  final studio = Directory('${project.out}/studio');
  if (studio.existsSync()) {
    for (final e in studio.listSync()) {
      final name = e.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (e is Directory && name == 'thumbs') {
        add(e, 'thumbnails, drawn again when shown');
      } else if (e is File &&
          (name.startsWith('_') || name.startsWith('look-'))) {
        add(e, 'a scratch render: a beat, the style or ground previews');
      } else if (e is File && name.endsWith('.silent.mp4')) {
        add(e, 'left over from mixing the sound');
      }
    }
  }
  final dropped = <String>{};
  if (finals) {
    videos.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    for (final v in videos.skip(keep)) {
      add(v, 'an older final');
      dropped.add(v.path.substring(0, v.path.length - '.mp4'.length));
    }
  }
  // What a render writes beside a video (captions, chapters, the poster
  // image) stays with it and goes with it. A loop belongs to the video at
  // either size.
  for (final c in beside) {
    final name = c.uri.pathSegments.last;
    final stem = '${c.parent.path}/${_besideStem(name)}';
    final loop = _loopName.firstMatch(name);
    final what = loop != null
        ? 'the loop'
        : name.endsWith('.jpg')
        ? 'the poster image'
        : name.endsWith('.chapters.txt')
        ? 'the chapters'
        : 'the captions';
    // A loop belongs to its final at either size: `promo-wide-loop.fr.gif`
    // to `promo-wide.fr.mp4` and `promo-wide-4k.fr.mp4`.
    final lang = loop?[2] ?? '';
    final finals = [
      for (final s in loop != null ? [stem, '$stem-4k'] : [stem])
        if (File('$s$lang.mp4').existsSync()) '$s$lang',
    ];
    if (finals.isEmpty) {
      add(c, '$what, whose video is gone');
    } else if (finals.every(dropped.contains)) {
      add(c, '$what of an older final');
    }
  }
  return items;
}

/// Whether [name], an MP4 in [dir], is a loop's silent clip
/// (`<final>-loop.mp4`) rather than a final of its own. It is when the video
/// it would be the loop of is there: a reel that happens to be named so,
/// with no such video, is a final.
bool isLoopClip(String dir, String name) {
  final m = _loopMp4.firstMatch(name);
  final lang = m?[2] ?? '';
  return m != null &&
      (File('$dir/${m[1]}$lang.mp4').existsSync() ||
          File('$dir/${m[1]}-4k$lang.mp4').existsSync());
}

/// A loop: `<final>-loop.<ext>`, a language before the extension.
final _loopName = RegExp('^(.*)-loop($_langPart)?\\.(?:webp|gif|mp4)\$');

/// A loop's silent clip, or a final whose reel's name ends in `-loop`.
final _loopMp4 = RegExp('^(.*)-loop($_langPart)?\\.mp4\$');

/// What a file written beside a final belongs to: the name of its video
/// without `.mp4`, and without any `-4k` or language for a loop, or null for
/// a file that is not one of those (captions `.srt` `.vtt`, the poster
/// `.jpg`, `.chapters.txt`, and a loop's `-loop.webp`, `.gif` and `.mp4`).
String? _besideStem(String name) {
  final loop = _loopName.firstMatch(name);
  if (loop != null) return loop[1];
  final m = RegExp(r'^(.*?)\.(?:srt|vtt|jpg|chapters\.txt)$').firstMatch(name);
  return m?[1];
}

/// Removes everything in [items]; returns the bytes freed.
int cleanUp(List<CleanItem> items) {
  var freed = 0;
  for (final i in items) {
    final type = FileSystemEntity.typeSync(i.path);
    if (type == FileSystemEntityType.notFound) continue;
    if (type == FileSystemEntityType.directory) {
      Directory(i.path).deleteSync(recursive: true);
    } else {
      File(i.path).deleteSync();
    }
    freed += i.bytes;
  }
  return freed;
}

/// [bytes] as people read them.
String readableSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
  return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
}

/// [d] as `9 min 56 s`, or `42 s` under a minute.
String readableDuration(Duration d) {
  final s = d.inSeconds;
  return s < 60 ? '$s s' : '${s ~/ 60} min ${s % 60} s';
}
