/// Hero scenes: a few seconds of the app's own screens and parts on simple
/// objects (a phone, thick cards, coins, glass, rings), lit and filmed in
/// 3D and rendered offline in a browser (`lib/hero/`).
///
/// A scene file, `app_reels/hero/<name>.json`, names a mood (a preset that
/// sets the world, the lights, a layout and a camera move) and says what
/// goes on each object's face; anything else it gives overrides the
/// preset. This file reads and checks one, merges it with its preset, and
/// turns it into the job the renderer draws. Pure Dart, with no Flutter:
/// the command line uses it.
library;

import 'dart:convert';
import 'dart:io';

/// The frame sizes a scene can name, in pixels: BlaqReel's formats.
const heroSizes = {
  'wide': (1920, 1080),
  'vertical': (1080, 1920),
  'square': (1080, 1080),
  'portrait': (1080, 1350),
};

/// The moods: one preset each, in `lib/hero/presets/<mood>.json`.
const heroMoods = ['studio', 'orbit', 'desk', 'macro'];

/// The kinds of object a scene can hold.
const heroKinds = ['phone', 'card', 'coin', 'glass', 'ring'];

/// The eases a key can name, as the engine names them.
const heroEases = ['out', 'arrive', 'inOut', 'leave', 'linear', 'drift', 'pop'];

/// Samples per pixel for a full render, and for `--draft`.
const heroSpp = 128, heroDraftSpp = 16;

/// What each kind's `material` may set, and what each value is.
const _materials = <String, Map<String, String>>{
  'phone': {
    'color': 'colour',
    'metalness': 'num',
    'roughness': 'num',
    'glow': 'num',
    'screen': 'num',
  },
  'card': {
    'edge': 'colours',
    'metalness': 'num',
    'roughness': 'num',
    'clearcoat': 'num',
    'glow': 'num',
    'depth': 'num',
    'bevel': 'num',
    'radius': 'num',
    'faceRoughness': 'num',
  },
  'coin': {
    'color': 'colour',
    'metalness': 'num',
    'roughness': 'num',
    'clearcoat': 'num',
    'relief': 'num',
  },
  'glass': {
    'tint': 'colour',
    'attenuation': 'colour',
    'attenuationDistance': 'num',
    'thickness': 'num',
    'frost': 'num',
    'depth': 'num',
    'glow': 'num',
    'shape': 'shape',
  },
  'ring': {
    'color': 'colour',
    'glow': 'bool',
    'intensity': 'num',
    'base': 'num',
    'arc': 'num',
    'arcStart': 'num',
    'thickness': 'num',
    'roughness': 'num',
  },
};

/// What a scene's (or a preset's) `world` may tune.
const _worldKeys = <String, String>{
  'kind': 'world',
  'color': 'colour',
  'glow': 'colour',
  'floor': 'num',
  'wall': 'num',
  'curve': 'num',
  'env': 'num',
  'exposure': 'num',
  'bloom': 'num',
  'contact': 'num',
  'contactHeight': 'num',
  'key': 'vec3',
  'keyRadius': 'num',
  'keyIntensity': 'num',
  'halo': 'vec3',
  'haloIntensity': 'num',
  'wash': 'vec2',
  'washStrength': 'num',
};

final _hex = RegExp(r'^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$');
const _named = [
  'accent',
  'ink',
  'paper',
  'white',
  'black',
  'accent-deep',
  'accent-soft',
  'ink-soft',
  'paper-deep',
];

/// Whether [s] names a colour the renderer knows: `#rrggbb` (or `#rgb`),
/// a brand colour or a shade of one, or `mix(a, b, t)` of two of those.
bool isHeroColour(String s) {
  s = s.trim();
  final mix = RegExp(r'^mix\((.+),(.+),\s*([0-9.]+)\s*\)$').firstMatch(s);
  if (mix != null) {
    final t = double.tryParse(mix.group(3)!);
    return t != null &&
        t >= 0 &&
        t <= 1 &&
        isHeroColour(mix.group(1)!) &&
        isHeroColour(mix.group(2)!);
  }
  return _hex.hasMatch(s) || _named.contains(s);
}

/// A scene that does not read, with every problem found.
class HeroSceneError implements Exception {
  /// Where the scene came from, for the message.
  final String source;

  /// What is wrong, each as `path: problem`.
  final List<String> problems;

  /// An error.
  const HeroSceneError(this.source, this.problems);

  @override
  String toString() =>
      '$source has ${problems.length == 1 ? 'a problem' : '${problems.length} problems'}:\n'
      '${problems.map((p) => '  - $p').join('\n')}';
}

/// A hero scene, read, checked and merged with its preset for one frame
/// size.
class HeroScene {
  /// The scene's name: its file's, without `.json`.
  final String name;

  /// Its mood, which picked the preset.
  final String mood;

  /// How long it runs, in seconds.
  final double length;

  /// Frames per second.
  final int fps;

  /// The frame, in pixels.
  final (int, int) pixels;

  /// The format's name for folders and files (`wide`), or `<w>x<h>`.
  final String format;

  /// Whether the background is left clear (only the objects and their
  /// shadows drawn), for laying over a reel's ground.
  final bool transparent;

  /// Samples per pixel for a full render.
  final int spp;

  /// The world: its `kind` and any tuning.
  final Map<String, Object?> world;

  /// The camera: `keys`.
  final Map<String, Object?> camera;

  /// The focus: `target` (an object's id) or `distance`, and `aperture`.
  final Map<String, Object?> focus;

  /// The objects, merged with the preset's: `id`, `kind`, `face`, `back`,
  /// `size`, `material`, `keys`, `float`.
  final List<Map<String, Object?>> objects;

  /// The preset's objects left out because nothing was given for their
  /// face.
  final List<String> leftOut;

  /// A scene.
  const HeroScene({
    required this.name,
    required this.mood,
    required this.length,
    required this.fps,
    required this.pixels,
    required this.format,
    required this.transparent,
    required this.spp,
    required this.world,
    required this.camera,
    required this.focus,
    required this.objects,
    this.leftOut = const [],
  });

  /// How many frames it takes.
  int get frames => (length * fps).round();

  /// Whether the frame is tall enough to use the preset's tall layout.
  bool get tall => pixels.$1 / pixels.$2 < 0.9;

  /// Reads [json] (a scene file's contents) as scene [name], merged with
  /// its mood's preset from [presets], for [format] (a format name, or
  /// null for the scene's own `size`). Throws [HeroSceneError] listing
  /// every problem, with [source] naming the file.
  factory HeroScene.parse(
    Object? json, {
    required String name,
    required Map<String, Map<String, Object?>> presets,
    String? format,
    String? source,
  }) {
    final src = source ?? 'app_reels/hero/$name.json';
    final problems = <String>[];
    if (json is! Map) throw HeroSceneError(src, ['the file is not an object']);
    final scene = json.cast<String, Object?>();
    _checkTop(scene, '', problems, scene: true);
    final mood = scene['mood'];
    if (mood == null) {
      problems.add('mood: missing; one of ${heroMoods.join(', ')}');
    } else if (mood is! String || !presets.containsKey(mood)) {
      problems.add(
        'mood: "$mood" is not a mood; one of ${presets.keys.join(', ')}',
      );
    }
    // The frame decides whether the tall layouts apply.
    (int, int)? pixels;
    var formatName = format;
    if (format != null) {
      if (!heroSizes.containsKey(format)) {
        problems.add(
          'format: "$format" is not one of ${heroSizes.keys.join(', ')}',
        );
      } else {
        pixels = heroSizes[format];
      }
    } else {
      final size = scene['size'] ?? 'wide';
      if (size is String && heroSizes.containsKey(size)) {
        pixels = heroSizes[size];
        formatName = size;
      } else if (size is List &&
          size.length == 2 &&
          size.every((x) => x is int && x >= 16 && x <= 4096)) {
        pixels = (size[0] as int, size[1] as int);
        formatName = '${size[0]}x${size[1]}';
      } else {
        problems.add(
          'size: a format (${heroSizes.keys.join(', ')}) or [width, height] '
          'in pixels, 16 to 4096',
        );
      }
    }
    if (problems.isNotEmpty) throw HeroSceneError(src, problems);
    final preset = presets[mood]!;
    final tall = pixels!.$1 / pixels.$2 < 0.9;
    var merged = _overlay({}, _withoutTall(preset));
    if (tall && preset['tall'] is Map) {
      merged = _overlay(merged, (preset['tall']! as Map).cast());
    }
    merged = _overlay(merged, _withoutTall(scene));
    if (tall && scene['tall'] is Map) {
      merged = _overlay(merged, (scene['tall']! as Map).cast());
    }

    final fps = (merged['fps'] as num?)?.toInt() ?? 30;
    final length = (merged['length'] as num?)?.toDouble() ?? 4;
    final q = merged['quality'];
    final spp = q is num
        ? q.toInt()
        : q is Map && q['spp'] is num
        ? (q['spp']! as num).toInt()
        : heroSpp;

    // Objects that need a picture and were given none are left out; one
    // the scene added itself must have one.
    final objects = <Map<String, Object?>>[];
    final leftOut = <String>[];
    final ownIds = {
      for (final o in (scene['objects'] as List?) ?? const [])
        if (o is Map && o['id'] is String) o['id'] as String,
    };
    final presetIds = {
      for (final o in (preset['objects'] as List?) ?? const [])
        if (o is Map) o['id'],
    };
    for (final (i, o) in ((merged['objects'] as List?) ?? const []).indexed) {
      final m = (o as Map).cast<String, Object?>();
      final kind = m['kind'];
      final id = m['id'];
      if (kind is! String || !heroKinds.contains(kind)) {
        problems.add(
          'objects: "$id" needs a kind, one of ${heroKinds.join(', ')}',
        );
        continue;
      }
      final needsFace =
          kind == 'phone' ||
          kind == 'card' ||
          (kind == 'glass' && (m['material'] as Map?)?['shape'] != 'cube');
      if (needsFace && m['face'] == null) {
        if (presetIds.contains(id) && !ownIds.contains(id)) {
          leftOut.add('$id');
        } else {
          problems.add(
            'objects: "$id" (a $kind) needs a face: '
            '${kind == 'phone' ? 'a screen id' : 'a part, "screen/PartName"'}',
          );
        }
        continue;
      }
      if (m['material'] is Map) {
        _checkMaterial(
          (m['material']! as Map).cast(),
          kind,
          'objects: "$id".material',
          problems,
        );
      }
      if (m['size'] is! num || (m['size']! as num) <= 0) {
        problems.add('objects: "$id" needs a size above 0');
      }
      final keys = m['keys'];
      if (keys is! List || keys.isEmpty) {
        problems.add('objects: "$id" needs at least one key');
      }
      objects.add(m..remove('off'));
      if (i > 200) break;
    }
    final camera = (merged['camera'] as Map?)?.cast<String, Object?>() ?? {};
    if (camera['keys'] is! List || (camera['keys']! as List).isEmpty) {
      problems.add('camera: needs keys, at least one with "pos" and "look"');
    } else {
      final first = ((camera['keys']! as List).first as Map);
      if (first['pos'] == null || first['look'] == null) {
        problems.add('camera.keys[0]: needs "pos" and "look"');
      }
    }
    final focus = (merged['focus'] as Map?)?.cast<String, Object?>() ?? {};
    var target = focus['target'];
    // The preset's own focus on an object left out for want of a picture
    // (an app with no parts yet) moves to the phone, or the first object;
    // a target the scene names itself must be there.
    final ownTarget = (scene['focus'] as Map?)?['target'] != null;
    if (target != null &&
        !ownTarget &&
        leftOut.contains(target) &&
        objects.isNotEmpty) {
      target = objects.firstWhere(
        (o) => o['kind'] == 'phone',
        orElse: () => objects.first,
      )['id'];
      focus['target'] = target;
      merged['focus'] = focus;
    }
    if (target != null && !objects.any((o) => o['id'] == target)) {
      problems.add(
        'focus.target: no object "$target"'
        '${leftOut.contains(target) ? ' (it was left out: give it a face)' : ''}; '
        'objects are ${objects.map((o) => o['id']).join(', ')}',
      );
    }
    final world = (merged['world'] as Map?)?.cast<String, Object?>() ?? {};
    if (problems.isNotEmpty) throw HeroSceneError(src, problems);
    return HeroScene(
      name: name,
      mood: mood! as String,
      length: length,
      fps: fps,
      pixels: pixels,
      format: formatName!,
      transparent: merged['transparent'] == true,
      spp: spp,
      world: world,
      camera: camera,
      focus: focus,
      objects: objects,
      leftOut: leftOut,
    );
  }

  /// Checks a preset as it is written, so a broken one says where.
  static List<String> checkPreset(Map<String, Object?> preset) {
    final problems = <String>[];
    _checkTop(preset, '', problems, scene: false);
    return problems;
  }
}

Map<String, Object?> _withoutTall(Map<String, Object?> m) => {
  for (final e in m.entries)
    if (e.key != 'tall') e.key: e.value,
};

/// [top] laid over [base]: objects merged by id (their `material` merged,
/// their `keys` replaced, `"off": true` removing one), `world` and `focus`
/// merged, anything else replaced.
Map<String, Object?> _overlay(
  Map<String, Object?> base,
  Map<String, Object?> top,
) {
  final out = {...base};
  for (final MapEntry(:key, :value) in top.entries) {
    switch (key) {
      case 'objects':
        final list = [
          for (final o in (out['objects'] as List?) ?? const [])
            {...(o as Map).cast<String, Object?>()},
        ];
        for (final o in (value as List?) ?? const []) {
          if (o is! Map) continue;
          final m = o.cast<String, Object?>();
          final i = list.indexWhere((x) => x['id'] == m['id']);
          if (m['off'] == true) {
            if (i >= 0) list.removeAt(i);
            continue;
          }
          if (i < 0) {
            list.add({...m});
            continue;
          }
          final merged = {...list[i], ...m};
          if (list[i]['material'] is Map && m['material'] is Map) {
            merged['material'] = {
              ...(list[i]['material']! as Map).cast<String, Object?>(),
              ...(m['material']! as Map).cast<String, Object?>(),
            };
          }
          list[i] = merged;
        }
        out['objects'] = list;
      case 'world' || 'focus':
        out[key] = {
          ...(out[key] as Map?)?.cast<String, Object?>() ?? const {},
          ...(value as Map?)?.cast<String, Object?>() ?? const {},
        };
      case 'camera':
        out[key] = {
          ...(out[key] as Map?)?.cast<String, Object?>() ?? const {},
          ...(value as Map?)?.cast<String, Object?>() ?? const {},
        };
      default:
        out[key] = value;
    }
  }
  return out;
}

bool _num(Object? x, [double lo = double.negativeInfinity, double? hi]) =>
    x is num && x >= lo && (hi == null || x <= hi);

bool _vec(Object? x, int n) =>
    x is List && x.length == n && x.every((e) => e is num);

void _unknown(
  Map<String, Object?> m,
  Iterable<String> known,
  String path,
  List<String> problems,
) {
  for (final k in m.keys) {
    if (!known.contains(k)) {
      problems.add(
        '${path.isEmpty ? '' : '$path.'}$k: not a key here; '
        'known: ${known.join(', ')}',
      );
    }
  }
}

void _checkValue(String type, Object? v, String path, List<String> problems) {
  switch (type) {
    case 'num':
      if (v is! num) problems.add('$path: a number');
    case 'bool':
      if (v is! bool) problems.add('$path: true or false');
    case 'colour':
      if (v is! String || !isHeroColour(v)) {
        problems.add(
          '$path: a colour: "#rrggbb", ${_named.join(', ')}, or '
          '"mix(a, b, t)"',
        );
      }
    case 'colours':
      if (v is! List ||
          v.length != 2 ||
          !v.every((c) => c is String && isHeroColour(c))) {
        problems.add('$path: two colours, ["accent", "accent-deep"]');
      }
    case 'shape':
      if (v != 'panel' && v != 'cube') problems.add('$path: "panel" or "cube"');
    case 'vec2':
      if (!_vec(v, 2)) problems.add('$path: [x, y]');
    case 'vec3':
      if (!_vec(v, 3)) problems.add('$path: [x, y, z]');
    case 'world':
      if (!const ['sweep', 'floor', 'desk', 'void'].contains(v)) {
        problems.add('$path: one of sweep, floor, desk, void');
      }
  }
}

/// Checks the shape of a scene or preset as written: types, ranges and
/// unknown keys, each problem with its path.
void _checkTop(
  Map<String, Object?> m,
  String path,
  List<String> problems, {
  required bool scene,
}) {
  const top = [
    'mood',
    'length',
    'fps',
    'size',
    'transparent',
    'objects',
    'camera',
    'focus',
    'quality',
    'world',
    'tall',
    'note',
  ];
  _unknown(m, top, path, problems);
  String at(String k) => path.isEmpty ? k : '$path.$k';
  if (m['length'] != null && !_num(m['length'], 0.05, 60)) {
    problems.add('${at('length')}: seconds, 0.05 to 60');
  }
  if (m['fps'] != null && !(m['fps'] is int && _num(m['fps'], 1, 120))) {
    problems.add('${at('fps')}: a whole number, 1 to 120');
  }
  if (m['transparent'] != null && m['transparent'] is! bool) {
    problems.add('${at('transparent')}: true or false');
  }
  final q = m['quality'];
  if (q != null) {
    final spp = q is Map ? q['spp'] : q;
    if (!(spp is int && spp >= 1 && spp <= 4096)) {
      problems.add('${at('quality')}: {"spp": 1 to 4096}');
    }
    if (q is Map) _unknown(q.cast(), const ['spp'], at('quality'), problems);
  }
  final world = m['world'];
  if (world != null) {
    if (world is! Map) {
      problems.add('${at('world')}: an object');
    } else {
      final w = world.cast<String, Object?>();
      _unknown(w, _worldKeys.keys, at('world'), problems);
      for (final e in w.entries) {
        final type = _worldKeys[e.key];
        if (type != null) {
          _checkValue(type, e.value, at('world.${e.key}'), problems);
        }
      }
    }
  }
  final focus = m['focus'];
  if (focus != null) {
    if (focus is! Map) {
      problems.add('${at('focus')}: an object');
    } else {
      final f = focus.cast<String, Object?>();
      _unknown(
        f,
        const ['target', 'aperture', 'distance'],
        at('focus'),
        problems,
      );
      if (f['target'] != null && f['target'] is! String) {
        problems.add('${at('focus.target')}: an object\'s id');
      }
      if (f['aperture'] != null && !_num(f['aperture'], 0, 1)) {
        problems.add('${at('focus.aperture')}: the lens radius, 0 to 1 units');
      }
      if (f['distance'] != null && !_num(f['distance'], 0.05)) {
        problems.add('${at('focus.distance')}: units from the camera');
      }
    }
  }
  final camera = m['camera'];
  if (camera != null) {
    if (camera is! Map) {
      problems.add('${at('camera')}: an object with "keys"');
    } else {
      final c = camera.cast<String, Object?>();
      _unknown(c, const ['keys', 'aspect'], at('camera'), problems);
      if (c['aspect'] != null && !_num(c['aspect'], 0.1, 10)) {
        problems.add(
          '${at('camera.aspect')}: the width over the height it is framed for',
        );
      }
      _checkKeys(c['keys'], at('camera.keys'), problems, camera: true);
    }
  }
  final objects = m['objects'];
  if (objects != null) {
    if (objects is! List) {
      problems.add('${at('objects')}: a list');
    } else {
      final seen = <String>{};
      for (final (i, o) in objects.indexed) {
        final p = '${at('objects')}[$i]';
        if (o is! Map) {
          problems.add('$p: an object');
          continue;
        }
        _checkObject(o.cast(), p, problems, seen);
      }
    }
  }
  final tall = m['tall'];
  if (tall != null) {
    if (tall is! Map) {
      problems.add('${at('tall')}: an object');
    } else {
      final t = tall.cast<String, Object?>();
      _unknown(
        t,
        const ['objects', 'camera', 'focus', 'world'],
        at('tall'),
        problems,
      );
      _checkTop(t, at('tall'), problems, scene: scene);
    }
  }
}

void _checkObject(
  Map<String, Object?> o,
  String path,
  List<String> problems,
  Set<String> seen,
) {
  _unknown(
    o,
    const [
      'id',
      'kind',
      'face',
      'back',
      'size',
      'material',
      'keys',
      'float',
      'off',
      'holes',
      'from',
    ],
    path,
    problems,
  );
  final from = o['from'];
  if (from != null &&
      (from is! String || (o['kind'] != null && o['kind'] != 'card'))) {
    problems.add(
      '$path.from: on a card, the id of the phone whose screen it rises '
      'out of',
    );
  }
  final holes = o['holes'];
  if (holes != null &&
      (holes is! List ||
          holes.any((h) => h is! String || !h.contains('/')) ||
          (o['kind'] != null && o['kind'] != 'phone'))) {
    problems.add(
      '$path.holes: on a phone, its own screen\'s parts that have left it '
      '("home/WalletSummaryCard")',
    );
  }
  final id = o['id'];
  if (id is! String || id.isEmpty) {
    problems.add('$path.id: a name for the object, unique in the scene');
  } else if (!seen.add(id)) {
    problems.add('$path.id: "$id" is used twice');
  }
  final kind = o['kind'];
  if (kind != null && (kind is! String || !heroKinds.contains(kind))) {
    problems.add('$path.kind: one of ${heroKinds.join(', ')}');
  }
  for (final k in ['face', 'back']) {
    if (o[k] != null && (o[k] is! String || (o[k]! as String).isEmpty)) {
      problems.add('$path.$k: a screen id, "screen/PartName" or "logo/name"');
    }
  }
  if (o['size'] != null && !_num(o['size'], 0.01, 100)) {
    problems.add('$path.size: in units of 10 cm, above 0');
  }
  if (o['off'] != null && o['off'] is! bool) {
    problems.add('$path.off: true or false');
  }
  final f = o['float'];
  if (f != null) {
    if (f is Map) {
      _unknown(f.cast(), const ['amp', 'speed'], '$path.float', problems);
      if (!_num(f['amp'], 0, 2) ||
          (f['speed'] != null && !_num(f['speed'], 0, 10))) {
        problems.add('$path.float: {"amp": units, "speed": cycles a second}');
      }
    } else if (!_num(f, 0, 2)) {
      problems.add('$path.float: a bob in units, or {"amp", "speed"}');
    }
  }
  final mat = o['material'];
  if (mat != null && mat is! Map) {
    problems.add('$path.material: an object');
  }
  // What the material sets is checked once merged with the preset's,
  // when the object's kind is known.
  _checkKeys(o['keys'], '$path.keys', problems, camera: false);
}

void _checkMaterial(
  Map<String, Object?> m,
  String kind,
  String path,
  List<String> problems,
) {
  final allowed = _materials[kind]!;
  _unknown(m, allowed.keys, path, problems);
  for (final e in m.entries) {
    final type = allowed[e.key];
    if (type != null) _checkValue(type, e.value, '$path.${e.key}', problems);
  }
}

void _checkKeys(
  Object? keys,
  String path,
  List<String> problems, {
  required bool camera,
}) {
  if (keys == null) return;
  if (keys is! List) {
    problems.add('$path: a list of keys');
    return;
  }
  final known = camera
      ? const ['at', 'pos', 'look', 'fov', 'roll', 'ease']
      : const ['at', 'pos', 'rot', 'scale', 'show', 'ease'];
  double? last;
  for (final (i, k) in keys.indexed) {
    final p = '$path[$i]';
    if (k is! Map) {
      problems.add('$p: an object with "at"');
      continue;
    }
    final m = k.cast<String, Object?>();
    _unknown(m, known, p, problems);
    final at = m['at'];
    if (!_num(at, 0)) {
      problems.add('$p.at: seconds from the start, 0 or more');
    } else {
      if (last != null && (at! as num) < last) {
        problems.add('$p.at: keys go in time order ($at comes after $last)');
      }
      last = (at! as num).toDouble();
    }
    for (final v in ['pos', 'rot', 'look']) {
      if (m[v] != null && !_vec(m[v], 3)) problems.add('$p.$v: [x, y, z]');
    }
    if (m['scale'] != null && !_num(m['scale'], 0) && !_vec(m['scale'], 3)) {
      problems.add('$p.scale: a number, or [x, y, z]');
    }
    if (m['show'] != null && !_num(m['show'], 0, 1)) {
      problems.add('$p.show: 0 (hidden) to 1');
    }
    if (m['fov'] != null && !_num(m['fov'], 5, 120)) {
      problems.add('$p.fov: degrees, 5 to 120');
    }
    if (m['roll'] != null && !_num(m['roll'])) {
      problems.add('$p.roll: degrees');
    }
    if (m['ease'] != null && !heroEases.contains(m['ease'])) {
      problems.add('$p.ease: one of ${heroEases.join(', ')}');
    }
  }
}

/// The app's screens as the catalogue drew them
/// (`<out>/studio/catalogue/`): each screen's picture, its logical size,
/// and its parts' rects; and the logos.
class HeroCatalogue {
  /// The catalogue's folder.
  final String dir;

  /// Its `map.json`.
  final Map<String, Object?> map;

  /// A catalogue.
  const HeroCatalogue(this.dir, this.map);

  /// The catalogue in [dir], or null when it has not been drawn.
  static HeroCatalogue? load(String dir) {
    final f = File('$dir/map.json');
    if (!f.existsSync()) return null;
    return HeroCatalogue(
      dir,
      (jsonDecode(f.readAsStringSync()) as Map).cast<String, Object?>(),
    );
  }

  List<Map<String, Object?>> get _screens => [
    for (final s in (map['screens'] as List?) ?? const [])
      (s as Map).cast<String, Object?>(),
  ];

  /// The screens' ids.
  List<String> get ids => [
    for (final s in _screens) '${s['id'] ?? s['scene']}',
  ];

  /// The logos' names.
  List<String> get logos => [
    ...((map['logos'] as Map?)?.keys.map((k) => '$k') ?? const <String>[]),
  ];

  /// The phone the pictures were drawn for (`map.json`'s `device`: width,
  /// height, radius, bezel, padding, pixelRatio); null for an older map.
  Map<String, Object?>? get device {
    final d = map['device'];
    if (d is! Map) return null;
    final w = d['width'], h = d['height'];
    if (w is! num || h is! num) return null;
    return {
      ...d.cast<String, Object?>(),
      'width': w.toDouble(),
      'height': h.toDouble(),
    };
  }

  /// Screen [id]'s size in the reel's units, from the map; null when the
  /// map does not say.
  List<double>? screenSize(String id) {
    final s = _screens
        .where((x) => '${x['id'] ?? x['scene']}' == id)
        .firstOrNull;
    final w = s?['width'], h = s?['height'];
    return w is num && h is num ? [w.toDouble(), h.toDouble()] : null;
  }

  /// What [face] puts on a [kind]: a picture and, for a part, where to
  /// crop it. Throws a [FormatException] saying what is there instead.
  HeroFace resolve(String face, {required String kind}) {
    if (face.startsWith('logo/')) {
      final name = face.substring(5);
      if (!logos.contains(name)) {
        throw FormatException(
          '"$face": no logo "$name"; the catalogue has '
          '${logos.isEmpty ? 'none' : logos.join(', ')}',
        );
      }
      if (kind != 'coin') {
        throw FormatException('"$face": a logo goes on a coin, not a $kind');
      }
      return HeroFace(face, '$dir/logo-$name-ink.png', 'logo');
    }
    if (kind == 'coin') {
      throw FormatException('"$face": a coin takes a logo, "logo/mark"');
    }
    final slash = face.indexOf('/');
    final id = slash < 0 ? face : face.substring(0, slash);
    final s = _screens
        .where((x) => '${x['id'] ?? x['scene']}' == id)
        .firstOrNull;
    if (s == null) {
      throw FormatException(
        '"$face": no screen "$id" in the catalogue; it has ${ids.join(', ')}',
      );
    }
    final file = '$dir/${s['image']}';
    if (slash < 0) {
      // A component is a picture of the piece alone: crop nothing, but
      // treat it as a part.
      final component = s['kind'] == 'component';
      if (kind == 'phone' && component) {
        throw FormatException('"$face" is a component; a phone shows a screen');
      }
      return HeroFace(face, file, component ? 'part' : 'screen');
    }
    if (kind == 'phone') {
      throw FormatException(
        '"$face": a phone shows a whole screen ("$id"), not a part',
      );
    }
    var partName = face.substring(slash + 1);
    var nth = 1;
    final hash = partName.lastIndexOf('#');
    if (hash > 0) {
      nth = int.tryParse(partName.substring(hash + 1)) ?? 0;
      partName = partName.substring(0, hash);
      if (nth < 1) throw FormatException('"$face": "#n" counts from 1');
    }
    final parts = [
      for (final p in (s['parts'] as List?) ?? const [])
        (p as Map).cast<String, Object?>(),
    ];
    final named = parts.where((p) => p['name'] == partName).toList();
    if (named.length < nth) {
      final names = parts.map((p) => p['name']).toSet().join(', ');
      throw FormatException(
        named.isEmpty
            ? '"$face": no part "$partName" on "$id"; its parts are '
                  '${names.isEmpty ? 'none' : names}'
            : '"$face": "$id" has only ${named.length} "$partName"',
      );
    }
    final rect = [
      for (final x in named[nth - 1]['rect']! as List) (x as num).toDouble(),
    ];
    final size = pngSize(File(file));
    if (size == null) throw FormatException('"$face": cannot read $file');
    return HeroFace(
      face,
      file,
      'part',
      crop: cropRect(
        rect,
        logical: (
          (s['width']! as num).toDouble(),
          (s['height']! as num).toDouble(),
        ),
        pixels: size,
      ),
    );
  }
}

/// A picture for an object's face: the file, how to use it (`screen`,
/// `part` or `logo`), for a part cropped from a screen, the crop, and for a
/// screen, the places its lifted parts left ([holes]).
class HeroFace {
  /// The face as the scene names it.
  final String name;

  /// The picture.
  final String file;

  /// `screen`, `part` or `logo`.
  final String kind;

  /// `[x, y, w, h]` in the picture's pixels, for a part cut from a screen.
  final List<int>? crop;

  /// Boxes `[x, y, w, h]` in the picture's pixels where parts of a screen
  /// have lifted off it: drawn as empty slots in the page's own colour, so a
  /// card rising out of a phone is not also still on its screen.
  final List<List<int>> holes;

  /// A face.
  const HeroFace(
    this.name,
    this.file,
    this.kind, {
    this.crop,
    this.holes = const [],
  });
}

/// A part's [rect] (`[left, top, width, height]` in the screen's logical
/// pixels, as `map.json` gives it) in the pixels of a picture of the
/// screen: the picture is [pixels] for a screen of [logical], so a 4×
/// catalogue's picture is four times the screen. Edges are rounded to the
/// nearest pixel and kept inside the picture.
List<int> cropRect(
  List<double> rect, {
  required (double, double) logical,
  required (int, int) pixels,
}) {
  final sx = pixels.$1 / logical.$1, sy = pixels.$2 / logical.$2;
  int clampX(num v) => v.round().clamp(0, pixels.$1);
  int clampY(num v) => v.round().clamp(0, pixels.$2);
  final x0 = clampX(rect[0] * sx), y0 = clampY(rect[1] * sy);
  final x1 = clampX((rect[0] + rect[2]) * sx);
  final y1 = clampY((rect[1] + rect[3]) * sy);
  return [x0, y0, (x1 - x0).clamp(1, pixels.$1), (y1 - y0).clamp(1, pixels.$2)];
}

/// A PNG's width and height in pixels, from its header; null if [file] is
/// not a PNG.
(int, int)? pngSize(File file) {
  if (!file.existsSync()) return null;
  final raf = file.openSync();
  try {
    final b = raf.readSync(24);
    if (b.length < 24 || b[0] != 0x89 || b[1] != 0x50) return null;
    int u32(int i) =>
        (b[i] << 24) | (b[i + 1] << 16) | (b[i + 2] << 8) | b[i + 3];
    return (u32(16), u32(20));
  } finally {
    raf.closeSync();
  }
}

/// The phone a catalogue without its own `device` was drawn for: a 393×852
/// screen with corners of 55 inside a 12-unit bezel.
const heroDeviceRadius = 55.0, heroDeviceBezel = 12.0;

/// How much larger a superellipse of exponent 3 must be than Flutter's
/// continuous corner of the same radius to draw the same curve: measured off
/// a captured screen's corners (radius 55, extent 78).
const heroCornerExtent = 78 / 55;

/// What the renderer draws: [scene] with its faces found in [catalogue],
/// in [brand]'s colours. `job` is the page's `GET job`; `textures` the
/// pictures behind its `tex/<i>` addresses, in order.
({Map<String, Object?> job, List<String> textures}) heroJob(
  HeroScene scene,
  HeroCatalogue catalogue, {
  required Map<String, Object?> brand,
  bool draft = false,
  String source = '',
}) {
  final problems = <String>[];
  final files = <String>[];
  final textures = <Map<String, Object?>>[];
  final ids = <String, String>{};
  String? texture(HeroFace f, {bool glass = false}) {
    final key = '${f.name}|$glass|${f.holes}';
    final known = ids[key];
    if (known != null) return known;
    final id = 't${textures.length}';
    ids[key] = id;
    files.add(f.file);
    textures.add({
      'id': id,
      'url': 'tex/${files.length - 1}',
      'kind': f.kind,
      if (f.crop != null) 'crop': f.crop,
      if (f.holes.isNotEmpty) 'holes': f.holes,
      if (glass) 'glass': true,
    });
    return id;
  }

  final objects = <Map<String, Object?>>[];
  for (final o in scene.objects) {
    final kind = o['kind']! as String;
    var face = o['face'] as String?;
    if (kind == 'coin' && face == null && catalogue.logos.contains('mark')) {
      face = 'logo/mark';
    }
    final out = {...o};
    for (final (key, value) in [
      ('face', face),
      ('back', o['back'] as String?),
    ]) {
      if (value == null) continue;
      try {
        final f = catalogue.resolve(value, kind: kind);
        var picked = f;
        // A phone whose parts have lifted off shows where they were.
        final holes = key == 'face' && kind == 'phone'
            ? [
                for (final h in (o['holes'] as List?) ?? const [])
                  if ('$h'.startsWith('$value/'))
                    catalogue.resolve('$h', kind: 'card').crop!
                  else
                    throw FormatException(
                      'holes: "$h" is not on the phone\'s screen "$value"',
                    ),
              ]
            : const <List<int>>[];
        if (holes.isNotEmpty) {
          picked = HeroFace(f.name, f.file, f.kind, holes: holes);
        }
        // A card shows a screen as a part of itself: the whole picture.
        if (f.kind == 'screen' && kind != 'phone') {
          final size = pngSize(File(f.file));
          picked = HeroFace(
            f.name,
            f.file,
            'part',
            crop: size == null ? null : [0, 0, size.$1, size.$2],
          );
        }
        out[key] = texture(picked, glass: kind == 'glass');
      } on FormatException catch (e) {
        problems.add('objects: "${o['id']}".$key: ${e.message}');
      }
    }
    if (kind == 'coin' && face == null) out.remove('face');
    // A card that rises out of a phone sits first exactly where its part is
    // on that phone's screen: its slot, as fractions of the screen.
    final from = o['from'];
    if (from is String && face != null) {
      final phone = scene.objects.where((x) => x['id'] == from).firstOrNull;
      final screen = phone?['face'] as String?;
      if (phone == null || phone['kind'] != 'phone' || screen == null) {
        problems.add(
          'objects: "${o['id']}".from: no phone "$from" with a face',
        );
      } else if (!face.startsWith('$screen/')) {
        problems.add(
          'objects: "${o['id']}".from: its face "$face" is not on '
          '"$from"\'s screen "$screen"',
        );
      } else {
        try {
          final f = catalogue.resolve(face, kind: 'card');
          final size = pngSize(File(f.file))!;
          final c = f.crop!;
          out['slot'] = [
            (c[0] + c[2] / 2) / size.$1,
            (c[1] + c[3] / 2) / size.$2,
            c[2] / size.$1,
            c[3] / size.$2,
          ];
        } on FormatException catch (e) {
          problems.add('objects: "${o['id']}".from: ${e.message}');
        }
      }
    }
    objects.add(out);
  }
  if (problems.isNotEmpty) {
    throw HeroSceneError(source.isEmpty ? scene.name : source, problems);
  }
  final phoneFace = scene.objects
      .where((o) => o['kind'] == 'phone' && o['face'] is String)
      .map((o) => o['face']! as String)
      .firstOrNull;
  final phoneScreen = phoneFace == null
      ? null
      : catalogue.screenSize(phoneFace);
  // The catalogue's phone: its pictures are drawn for it, so the 3D phone is
  // built to it, and a picture that does not fit its screen is a problem,
  // never stretched.
  final dv = catalogue.device;
  final screen = dv == null
      ? phoneScreen
      : [dv['width']! as double, dv['height']! as double];
  if (dv != null && phoneFace != null) {
    final f = catalogue.resolve(phoneFace, kind: 'phone');
    final px = pngSize(File(f.file));
    if (px != null) {
      final want = screen![0] / screen[1], got = px.$1 / px.$2;
      if ((got - want).abs() / want > 0.005) {
        throw HeroSceneError(source.isEmpty ? scene.name : source, [
          'objects: the phone shows "$phoneFace", a ${px.$1}×${px.$2} picture, '
              'but the device\'s screen is ${screen[0]}×${screen[1]}: draw '
              'the catalogue again for this device',
        ]);
      }
    }
  }
  final (w, h) = scene.pixels;
  return (
    job: {
      'version': 1,
      'name': scene.name,
      'mood': scene.mood,
      'size': [w, h],
      'fps': scene.fps,
      'frames': scene.frames,
      'spp': draft
          ? (scene.spp < heroDraftSpp ? scene.spp : heroDraftSpp)
          : scene.spp,
      'transparent': scene.transparent,
      'brand': brand,
      'world': scene.world,
      'camera': scene.camera,
      'focus': scene.focus,
      'objects': objects,
      // The phone the reel draws in 2D, so a 3D shot shows the same one: the
      // screen in the reel's units (its first phone's screen), its corners
      // and the bezel round it.
      'device': {
        'screen': screen ?? const [393.0, 852.0],
        'radius':
            ((dv?['radius'] as num?)?.toDouble() ?? heroDeviceRadius) *
            heroCornerExtent,
        'bezel': (dv?['bezel'] as num?)?.toDouble() ?? heroDeviceBezel,
      },
      'textures': textures,
    },
    textures: files,
  );
}
