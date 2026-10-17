/// Rendered hero clips, as reels find them: where `blaq_reel hero render`
/// leaves a scene's frames, the record it keeps beside them, whether they
/// still match the scene, and the pass that turns a spec's `hero` entries
/// into the frames they play. Pure Dart, with no Flutter: the command line
/// and the engine both use it, and the engine never starts a browser.
library;

import 'dart:convert';
import 'dart:io';

import 'package:yaml/yaml.dart';

import '../palette/derive.dart';
import 'hash.dart';

/// Where a scene's frames go for [format]: `<out>/hero/<name>/<format>/`,
/// or `<format>-draft/` for a draft.
String heroFramesDir(
  String out,
  String name,
  String format, {
  bool draft = false,
}) => '$out/hero/$name/${draft ? '$format-draft' : format}';

/// The video beside them: `<out>/hero/<name>/<name>-<format>.mp4`.
String heroVideo(
  String out,
  String name,
  String format, {
  bool draft = false,
}) => '$out/hero/$name/$name-$format${draft ? '-draft' : ''}.mp4';

/// A frame's file name: `frame-0001.png` for frame 0.
String heroFrameName(int frame) =>
    'frame-${(frame + 1).toString().padLeft(4, '0')}.png';

/// The brand as the hero renderer uses it, from [reelsDir]'s reel.yaml:
/// `ink`, `accent` and `paper` as written.
Map<String, String> heroBrand(String reelsDir) {
  final f = File('$reelsDir/reel.yaml');
  if (!f.existsSync()) return const {};
  final doc = loadYaml(f.readAsStringSync());
  final b = doc is YamlMap ? doc['brand'] : null;
  if (b is! YamlMap) return const {};
  final out = {
    for (final k in ['ink', 'accent', 'paper'])
      if (b[k] != null) k: '${b[k]}',
  };
  // The app's palette, so a 3D world's floor and wall are the ground the
  // reel's looks stand on (the app's own neutrals), not the page pushed
  // toward the accent.
  final ink = parseHex(b['ink']), accent = parseHex(b['accent']);
  final paper = parseHex(b['paper']);
  if (ink != null && accent != null && paper != null) {
    final r = PaletteSource.fromBrand(
      ink: ink,
      accent: accent,
      paper: paper,
      page: parseHex(b['page']),
      card: parseHex(b['card']),
      inkSoft: parseHex(b['inkSoft']),
      onAccent: parseHex(b['onAccent']),
    ).roles();
    out.addAll({
      'base': hexOf(r.base),
      'base-deep': hexOf(r.baseDeep),
      'surface': hexOf(r.surface),
      'tint': hexOf(r.tint),
      'glow': hexOf(r.glow),
      for (final (i, c) in r.companions.indexed)
        i == 0 ? 'companion' : 'companion${i + 1}': hexOf(c),
    });
  }
  return out;
}

/// What a clip was made from, so a reel can tell whether it is stale: the
/// scene file's hash, the brand's, and each picture's.
Map<String, Object?> heroInputs({
  required File scene,
  required Map<String, String> brand,
  required List<String> textures,
}) => {
  'scene': hashFile(scene),
  'brand': hashString(jsonEncode(brand)),
  'textures': {for (final t in textures) t: hashFile(File(t))},
};

/// The record kept beside a clip's frames: `hero.json`.
class HeroManifest {
  /// The cache key: everything the frames depend on, the GPU included.
  final String key;

  /// The same without the GPU, to skip starting a browser when nothing
  /// changed on this machine.
  final String inputsKey;

  /// [heroInputs], for reels.
  final Map<String, Object?> inputs;

  /// The GPU that drew them.
  final String gpu;

  /// The machine that drew them.
  final String host;

  /// Frames per second.
  final int fps;

  /// How many frames there are.
  final int frames;

  /// Samples per pixel.
  final int spp;

  /// The frame, in pixels.
  final List<int> size;

  /// Whether every frame is there.
  final bool complete;

  /// Whether the background is clear.
  final bool transparent;

  /// How long a frame took on average, in milliseconds.
  final double msPerFrame;

  /// A record.
  const HeroManifest({
    required this.key,
    required this.inputsKey,
    required this.inputs,
    required this.gpu,
    required this.host,
    required this.fps,
    required this.frames,
    required this.spp,
    required this.size,
    required this.complete,
    this.transparent = false,
    this.msPerFrame = 0,
  });

  /// How long the clip runs, in seconds.
  double get length => frames / fps;

  /// Reads `hero.json` in [dir]; null when there is none or it does not
  /// read.
  static HeroManifest? read(String dir) {
    final f = File('$dir/hero.json');
    if (!f.existsSync()) return null;
    try {
      final j = (jsonDecode(f.readAsStringSync()) as Map)
          .cast<String, Object?>();
      return HeroManifest(
        key: '${j['key']}',
        inputsKey: '${j['inputsKey']}',
        inputs: (j['inputs'] as Map?)?.cast<String, Object?>() ?? const {},
        gpu: '${j['gpu']}',
        host: '${j['host']}',
        fps: (j['fps']! as num).toInt(),
        frames: (j['frames']! as num).toInt(),
        spp: (j['spp'] as num?)?.toInt() ?? 0,
        size: [
          for (final x in (j['size'] as List?) ?? const []) (x as num).toInt(),
        ],
        complete: j['complete'] == true,
        transparent: j['transparent'] == true,
        msPerFrame: (j['msPerFrame'] as num?)?.toDouble() ?? 0,
      );
    } on Object {
      return null;
    }
  }

  /// Writes it to `hero.json` in [dir].
  void write(String dir) => File('$dir/hero.json').writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert({
      'version': 1,
      'key': key,
      'inputsKey': inputsKey,
      'inputs': inputs,
      'gpu': gpu,
      'host': host,
      'fps': fps,
      'frames': frames,
      'spp': spp,
      'size': size,
      'complete': complete,
      'transparent': transparent,
      'msPerFrame': double.parse(msPerFrame.toStringAsFixed(1)),
    }),
  );
}

/// A hero clip a reel can not use yet, and the command that makes it.
class HeroClipError implements Exception {
  /// What is wrong and what to run.
  final String message;

  /// An error.
  const HeroClipError(this.message);

  @override
  String toString() => message;
}

/// A rendered clip, found for a reel.
class HeroClip {
  /// The folder of frames.
  final String dir;

  /// Its frames per second.
  final int fps;

  /// How many frames.
  final int frames;

  /// Whether these are draft frames (no full render was there).
  final bool draft;

  /// A clip.
  const HeroClip(this.dir, this.fps, this.frames, {this.draft = false});

  /// How long it runs, in seconds.
  double get length => frames / fps;
}

/// Why the clip in [dir] cannot be used for scene file [scene] and
/// [brand], or null when it can: missing, unfinished, or made from a
/// different scene, brand or pictures.
String? heroStale(String dir, File scene, Map<String, String> brand) {
  final m = HeroManifest.read(dir);
  if (m == null) return 'it has not been rendered';
  if (!m.complete) return 'its render did not finish';
  for (var i = 0; i < m.frames; i++) {
    if (!File('$dir/${heroFrameName(i)}').existsSync()) {
      return 'frame ${i + 1} is missing';
    }
  }
  final was = m.inputs;
  if (was['scene'] != hashFile(scene)) return 'the scene file changed';
  if (was['brand'] != hashString(jsonEncode(brand))) {
    return 'the brand colours changed';
  }
  final textures = (was['textures'] as Map?)?.cast<String, Object?>() ?? {};
  for (final MapEntry(:key, :value) in textures.entries) {
    if (hashFile(File(key)) != value) {
      return 'a picture it shows changed (${key.split('/').last})';
    }
  }
  return null;
}

/// The clip of scene [name] for [format]: the full render if it is there
/// and current, else a current draft. [root] is the app's folder, [out]
/// its output folder. Throws [HeroClipError] naming the command to run.
HeroClip findHeroClip({
  required String root,
  required String out,
  required String name,
  required String format,
}) {
  final scene = File('$root/app_reels/hero/$name.json');
  final command = 'dart run blaq_reel hero render $name --format $format';
  if (!scene.existsSync()) {
    throw HeroClipError(
      'No hero scene "$name": app_reels/hero/$name.json is missing.',
    );
  }
  final brand = heroBrand('$root/app_reels');
  final full = heroFramesDir(out, name, format);
  final why = heroStale(full, scene, brand);
  if (why == null) {
    final m = HeroManifest.read(full)!;
    return HeroClip(full, m.fps, m.frames);
  }
  final draft = heroFramesDir(out, name, format, draft: true);
  if (heroStale(draft, scene, brand) == null) {
    final m = HeroManifest.read(draft)!;
    return HeroClip(draft, m.fps, m.frames, draft: true);
  }
  // On one line: the render's log shows only the first line of an error.
  throw HeroClipError(
    'The hero clip "$name" ($format) cannot play: $why. '
    'Render it first: `$command`',
  );
}

/// Whether [spec] uses a hero clip anywhere: a `media` entry, `open`, or a
/// line's action.
bool usesHeroes(Map<String, Object?> spec) {
  bool inMedia(Object? m) =>
      m is List && m.any((x) => x is Map && x['hero'] != null);
  final open = spec['open'];
  if (open is Map && (open['hero'] != null || inMedia(open['media']))) {
    return true;
  }
  if (inMedia(spec['media'])) return true;
  final end = spec['end'];
  if (end is Map && inMedia(end['media'])) return true;
  // A pack's beats are its scenes; a narrated spec's `beats` is a switch.
  final beats = spec['beats'];
  for (final b in beats is List ? beats : const []) {
    if (b is Map && inMedia(b['media'])) return true;
  }
  for (final l in (spec['lines'] as List?) ?? const []) {
    final d = l is Map ? l['do'] : null;
    if (d is Map && d.values.any((a) => a is Map && a['hero'] != null)) {
      return true;
    }
  }
  return false;
}

/// [spec] with its hero clips found for [format] ([clip] finds one by
/// scene name; [findHeroClip] by default):
///
/// - a `media` entry `{"hero": "orbit", ...}` (in the spec, `open`, `end`
///   or a beat) plays the clip's frames once, from `at` for its length;
/// - `"open": {"hero": "orbit"}` opens on the clip, full frame, for its
///   length, before the voice (no logo unless `open.logo` names one);
/// - a line's `{"hero": "orbit"}` or `{"hero": {"scene", "box",
///   "behind"}}` action gets the clip's frames, rate and length, for the
///   plan.
///
/// Anything the clip can not supply stops with the command to run.
Map<String, Object?> resolveHeroes(
  Map<String, Object?> spec, {
  required String format,
  required HeroClip Function(String name) clip,
}) {
  Map<String, Object?> mediaOf(Map<String, Object?> m) {
    final c = clip('${m['hero']}');
    final at = (m['at'] as num?)?.toDouble() ?? 0;
    return {
      ...m,
      'frames': c.dir,
      'fps': c.fps,
      'until': (m['until'] as num?)?.toDouble() ?? at + c.length,
      'loop': false,
      'fit': m['fit'] ?? 'cover',
    }..remove('hero');
  }

  List<Object?>? media(Object? list) => list is List
      ? [
          for (final m in list)
            m is Map && m['hero'] != null ? mediaOf(m.cast()) : m,
        ]
      : null;

  final out = {...spec};
  if (out['media'] != null) out['media'] = media(out['media']);
  final end = out['end'];
  if (end is Map && end['media'] != null) {
    out['end'] = {...end.cast<String, Object?>(), 'media': media(end['media'])};
  }
  if (out['beats'] is List) {
    out['beats'] = [
      for (final b in out['beats']! as List)
        b is Map && b['media'] != null
            ? {...b.cast<String, Object?>(), 'media': media(b['media'])}
            : b,
    ];
  }
  final open = out['open'];
  if (open is Map) {
    final o = {...open.cast<String, Object?>()};
    if (o['media'] != null) o['media'] = media(o['media']);
    if (o['hero'] != null) {
      final c = clip('${o['hero']}');
      o['length'] = o['length'] ?? double.parse(c.length.toStringAsFixed(3));
      if (!o.containsKey('logo')) o['logo'] = null;
      o['media'] = [
        {
          'frames': c.dir,
          'fps': c.fps,
          'box': [0, 0, 100, 100],
          'fit': 'cover',
          'loop': false,
        },
        ...?(o['media'] as List?),
      ];
    }
    out['open'] = o;
  }
  if (out['lines'] is List) {
    out['lines'] = [
      for (final l in out['lines']! as List)
        if (l is Map && l['do'] is Map)
          {
            ...l.cast<String, Object?>(),
            'do': {
              for (final MapEntry(:key, :value)
                  in (l['do']! as Map).cast<String, Object?>().entries)
                key: value is Map && value['hero'] != null
                    ? {
                        ...value.cast<String, Object?>(),
                        'hero': () {
                          final h = value['hero'];
                          final m = h is Map
                              ? h.cast<String, Object?>()
                              : <String, Object?>{'scene': '$h'};
                          final c = clip('${m['scene']}');
                          return {
                            ...m,
                            'frames': c.dir,
                            'fps': c.fps,
                            'length': double.parse(c.length.toStringAsFixed(3)),
                          };
                        }(),
                      }
                    : value,
            },
          }
        else
          l,
    ];
  }
  return out;
}

/// The lengths of the hero scenes [spec] names, from their scene files
/// under [root] (`length`, or 4 s), for planning before anything is
/// rendered; a scene that does not read is left out.
Map<String, double> heroLengths(Map<String, Object?> spec, String root) {
  final names = <String>{};
  void media(Object? list) {
    if (list is! List) return;
    for (final m in list) {
      if (m is Map && m['hero'] != null) names.add('${m['hero']}');
    }
  }

  final open = spec['open'];
  if (open is Map) {
    if (open['hero'] != null) names.add('${open['hero']}');
    media(open['media']);
  }
  media(spec['media']);
  for (final l in (spec['lines'] as List?) ?? const []) {
    final d = l is Map ? l['do'] : null;
    if (d is! Map) continue;
    for (final a in d.values) {
      final h = a is Map ? a['hero'] : null;
      if (h is Map) names.add('${h['scene']}');
      if (h is String) names.add(h);
    }
  }
  return {
    for (final n in names)
      if (_lengthOf('$root/app_reels/hero/$n.json') case final double s) n: s,
  };
}

double? _lengthOf(String path) {
  final f = File(path);
  if (!f.existsSync()) return null;
  try {
    final j = jsonDecode(f.readAsStringSync());
    if (j is! Map) return null;
    return (j['length'] as num?)?.toDouble() ?? 4;
  } on FormatException {
    return null;
  }
}
