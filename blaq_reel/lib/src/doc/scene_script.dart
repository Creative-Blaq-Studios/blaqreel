// A scene as its plain-words script (decision Q9): the `.reel` file is the
// project. sceneToScript writes a scene as the script's lines, always the
// same way, leaving out whatever is at its default; sceneFromScript reads
// a script back into the very scene it was written from. JSON (format 2)
// stays only as a way in: a `.json` scene reads, and saves as `.reel`.
import 'dart:io';
import 'dart:ui' show Color;

import 'package:vector_math/vector_math.dart' as vm;

import '../script/merge.dart';
import '../script/numbers.dart';
import '../script/parser.dart';
import '../script/schema.dart';
import '../script/tree.dart';
import '../script/writer.dart';
import 'action.dart';
import 'backdrop.dart';
import 'ease.dart';
import 'ghost.dart';
import 'layers.dart';
import 'leave.dart';
import 'path.dart';
import 'preset.dart';
import 'prop.dart';
import 'scene.dart';
import 'track.dart';

/// A script that could not be read: its problems, the first one first.
class ScriptException implements Exception {
  /// The problems in [doc], read from [file].
  ScriptException(this.doc, {this.file});

  /// The script, read as far as it went.
  final ScriptDoc doc;

  /// Where it came from, if a file.
  final String? file;

  @override
  String toString() {
    final first = doc.errors.first;
    final n = doc.errors.length;
    return '${file ?? 'script'} ${doc.where(first.span.start)}: '
        '${first.message}${n > 1 ? ' (and ${n - 1} more)' : ''}';
  }
}

/// The ground a scene has when its file names none.
const defaultGround = [0xFFEDEFF3, 0xFFD5D9E1];

int _argb(Color c) => c.toARGB32();

bool _same(double a, double b) => roundMillionth(a) == roundMillionth(b);

/// [s] as its script.
String sceneToScript(SceneDoc s) => writeScript(sceneToLines(s));

/// [s] as the script's lines: a lone scene's file, or (with [inFilm]) one
/// scene of a film, whose frame and rate are the film's.
ScriptLine sceneToLines(SceneDoc s, {bool inFilm = false}) {
  final sb = ReelSchema.block('scene');
  final scene = ScriptLine(
    ReelSchema.block(inFilm ? 'film' : 'root').form('scene'),
    values: {'name': s.name, 'length': s.duration},
  );
  if (!inFilm) {
    scene.children
      ..add(ScriptLine(sb.form('size'), values: {'size': (s.width, s.height)}))
      ..add(ScriptLine(sb.form('fps'), values: {'fps': s.fps}));
  }
  final g = s.ground;
  if (g != null) scene.children.add(groundLine(sb, g));
  final camera = ScriptLine(sb.form('camera'));
  camera.children.addAll(
    _keyLines(ReelSchema.block('camera'), s.camera.tracks, Prop.camera),
  );
  scene.children.add(camera);
  for (var i = 0; i < s.texts.length; i++) {
    scene.children.add(textToLine(s.texts[i], i));
  }
  var part = 0;
  for (var k = 0; k < s.phones.length; k++) {
    final p = s.phones[k];
    final parts = s.partsOf(p.id);
    scene.children.add(_phone(p, k, parts, part));
    part += parts.length;
  }
  return scene;
}

/// [g] as a `ground` line of [b] (a scene's or the film's).
ScriptLine groundLine(
  BlockSchema b,
  Backdrop g, {
  Map<String, Object?>? more,
}) => g.image != null
    ? ScriptLine(b.form('ground-image'), values: {'image': g.image, ...?more})
    : ScriptLine(
        b.form('ground'),
        values: {
          'colours': [for (final c in g.colours) _argb(c)],
          ...?more,
        },
      );

/// The ground a `ground` or `ground image` line holds.
Backdrop groundOf(ScriptLine l) => l.form.id == 'ground-image'
    ? Backdrop(const [], image: l.str('image'))
    : Backdrop([for (final c in l.values['colours']! as List<int>) Color(c)]);

/// Words over the frame as a `text` line (with [title], a film's `title`
/// line, whose ids are `title-<n>`).
ScriptLine textToLine(TextLayer t, int i, {bool title = false}) {
  final b = ReelSchema.block('text');
  final l = ScriptLine(
    title
        ? ReelSchema.block('film').form('title')
        : ReelSchema.block('scene').form('text'),
    values: {'text': t.text},
  );
  final c = l.children;
  if (t.id != '${title ? 'title' : 'text'}-$i') {
    c.add(ScriptLine(b.form('id'), values: {'id': t.id}));
  }
  if (t.name != '“${t.text}”') {
    c.add(ScriptLine(b.form('name'), values: {'name': t.name}));
  }
  if (!_same(t.size, 44)) {
    c.add(ScriptLine(b.form('size'), values: {'size': t.size}));
  }
  if (t.weight != 800) {
    c.add(ScriptLine(b.form('weight'), values: {'weight': t.weight}));
  }
  if (_argb(t.color) != 0xFF111114) {
    c.add(ScriptLine(b.form('colour'), values: {'colour': _argb(t.color)}));
  }
  if (!_same(t.from, 0) || t.to.isFinite) {
    c.add(
      ScriptLine(
        b.form('shows'),
        values: {'from': t.from, if (t.to.isFinite) 'to': t.to},
      ),
    );
  }
  if (!t.visible) c.add(ScriptLine(b.form('hidden')));
  c
    ..addAll(_keyLines(b, t.tracks, Prop.layer))
    ..addAll(_presets(b, t.presets))
    ..addAll(_actions(b, t.actions));
  return l;
}

/// The id a scene's [k]th phone has when the script names none.
String phoneIdAt(int k) => k == 0 ? 'phone' : 'phone-$k';

ScriptLine _phone(PhoneLayer p, int k, List<PartLayer> parts, int first) {
  final b = ReelSchema.block('phone');
  final l = ScriptLine(
    ReelSchema.block('scene').form('phone'),
    values: {'screen': p.screen},
  );
  final c = l.children;
  if (p.id != phoneIdAt(k)) {
    c.add(ScriptLine(b.form('id'), values: {'id': p.id}));
  }
  if (p.name != p.screen) {
    c.add(ScriptLine(b.form('name'), values: {'name': p.name}));
  }
  if (!p.visible) c.add(ScriptLine(b.form('hidden')));
  if (p.focus != ScreenFocus.unchanged) {
    c.add(ScriptLine(b.form('focus'), values: {'focus': p.focus.key}));
  }
  c
    ..addAll(_keyLines(b, p.tracks, Prop.layer))
    ..addAll(_presets(b, p.presets))
    ..addAll(_actions(b, p.actions));
  for (var i = 0; i < parts.length; i++) {
    c.add(_part(parts[i], first + i));
  }
  return l;
}

ScriptLine _part(PartLayer p, int i) {
  final b = ReelSchema.block('part');
  final l = ScriptLine(
    ReelSchema.block('phone').form('part'),
    values: {'type': p.type, if (p.index != 0) 'match': p.index + 1},
  );
  final c = l.children;
  if (p.id != 'part-$i') c.add(ScriptLine(b.form('id'), values: {'id': p.id}));
  if (p.name != p.type) {
    c.add(ScriptLine(b.form('name'), values: {'name': p.name}));
  }
  if (p.partKind != null) {
    c.add(ScriptLine(b.form('kind'), values: {'kind': p.partKind!.key}));
  }
  if (p.morph != null) {
    c.add(ScriptLine(b.form('morph'), values: {'morph': p.morph}));
  }
  if (!p.visible) c.add(ScriptLine(b.form('hidden')));
  if (!_same(p.lift, 0)) {
    c.add(ScriptLine(b.form('lift'), values: {'lift': p.lift}));
  }
  if (p.leave != null) {
    c.add(ScriptLine(b.form('leave'), values: {'leave': p.leave!.word}));
  }
  if (!_same(p.shadow, 0.18)) {
    c.add(ScriptLine(b.form('shadow'), values: {'shadow': p.shadow}));
  }
  final g = p.ghost;
  if (!_same(g.opacity, 0.28) ||
      !_same(g.blur, 1.5) ||
      !_same(g.saturation, 0.15) ||
      g.patch != null) {
    c.add(
      ScriptLine(
        b.form('ghost'),
        values: {
          'opacity': g.opacity,
          if (!_same(g.blur, 1.5)) 'blur': g.blur,
          if (!_same(g.saturation, 0.15)) 'saturation': g.saturation,
          if (g.patch != null) 'patch': _argb(g.patch!),
        },
      ),
    );
  }
  // The path's keys and the keys of its looks, in time order, a path key
  // first where both fall at once.
  final at = b.form('at');
  final path = [
    for (final k in p.path)
      ScriptLine(
        at,
        values: {
          't': k.t,
          'move': _vec(k.at),
          if (k.handle != null) 'bend': _vec(k.handle!),
          if (k.inHandle != null) 'in': _vec(k.inHandle!),
          if (k.outHandle != null) 'out': _vec(k.outHandle!),
          if (k.ease != null) 'ease': k.ease!.key,
        },
      ),
  ];
  final looks = _keyLines(b, p.tracks, ReelSchema.partProps);
  var a = 0, k = 0;
  while (a < path.length || k < looks.length) {
    if (k >= looks.length ||
        (a < path.length && path[a].dbl('t') <= looks[k].dbl('t'))) {
      c.add(path[a++]);
    } else {
      c.add(looks[k++]);
    }
  }
  c
    ..addAll(_presets(b, p.presets))
    ..addAll(_actions(b, p.actions));
  return l;
}

List<double> _vec(vm.Vector3 v) => [v.x, v.y, v.z];

/// One `at` line per time and ease, holding every property keyed then, in
/// time order (as the JSON form groups them).
List<ScriptLine> _keyLines(
  BlockSchema b,
  Map<Prop, PropTrack> tracks,
  List<Prop> props,
) {
  final groups = <(double, DocEase), Map<String, Object?>>{};
  for (final p in props) {
    final tr = tracks[p];
    if (tr == null) continue;
    for (final k in tr.keys) {
      final g = groups.putIfAbsent((k.t, k.ease), () => {'t': k.t});
      g[p.key] = p.isColor ? (k.value.round() & 0xFFFFFFFF) : k.value;
    }
  }
  final order = groups.entries.toList();
  // Stable: equal times keep the order they were met in.
  final indexed = [for (var i = 0; i < order.length; i++) (i, order[i])]
    ..sort((x, y) {
      final c = x.$2.key.$1.compareTo(y.$2.key.$1);
      return c != 0 ? c : x.$1.compareTo(y.$1);
    });
  return [
    for (final (_, e) in indexed)
      ScriptLine(
        b.form('at'),
        values: {
          ...e.value,
          if (e.key.$2 != DocEase.smooth) 'ease': e.key.$2.key,
        },
      ),
  ];
}

List<ScriptLine> _presets(BlockSchema b, List<PresetUse> presets) => [
  for (final p in presets) _preset(b, p),
];

ScriptLine _preset(BlockSchema b, PresetUse p) {
  final def = Presets.named(p.name);
  final l = def != null
      ? ScriptLine(
          b.form('preset:${def.name.toLowerCase()}'),
          values: {'at': p.at, 'for': p.length},
        )
      : ScriptLine(
          b.form('preset'),
          values: {'name': p.name, 'at': p.at, 'for': p.length},
        );
  if (def == null || !p.isStock) {
    final pb = ReelSchema.block('preset');
    final keys = _keyLines(pb, {
      for (final e in p.keys.entries) e.key: PropTrack(e.key, e.value),
    }, Prop.layer);
    l.children.addAll(keys.isEmpty ? [ScriptLine(pb.form('none'))] : keys);
  }
  return l;
}

List<ScriptLine> _actions(BlockSchema b, List<ActionClip> actions) => [
  for (final a in actions)
    ScriptLine(
      b.form(a.kind.key),
      values: switch (a.kind) {
        ActionKind.type => {
          'text': a.text,
          if (a.cue != 'speech') 'into': a.cue,
          if (a.target.isNotEmpty) 'on': a.target,
          'at': a.at,
          'for': a.length,
        },
        ActionKind.tap => {
          if (a.target.isNotEmpty) 'target': a.target,
          'at': a.at,
          'for': a.length,
        },
        ActionKind.scroll => {
          if (a.target.isNotEmpty) 'target': a.target,
          'by': a.by,
          'at': a.at,
          'for': a.length,
        },
      },
    ),
];

// ── Reading ────────────────────────────────────────────────────────────

/// The scene [source] describes; throws a [ScriptException] when it
/// cannot be read, and a [FormatException] for a film's script (read it
/// with FilmDoc.fromScript).
SceneDoc sceneFromScript(String source, {String? file}) {
  final doc = parseScript(source);
  if (!doc.ok || doc.root == null) throw ScriptException(doc, file: file);
  if (doc.root!.form.id == 'film') {
    throw FormatException(
      '${file ?? 'The script'} is a film of scenes: open it as a film.',
    );
  }
  return sceneFromLines(doc.root!);
}

/// The scene the script's [scene] line holds (read without problems). In a
/// film, [size] and [fps] are the film's.
SceneDoc sceneFromLines(ScriptLine scene, {(int, int)? size, int? fps}) {
  final sized = size ?? scene.child('size')?.values['size'] as (int, int)?;
  final groundLine = scene.child('ground') ?? scene.child('ground-image');
  final camera = scene.child('camera');
  final phoneLines = scene.childrenOf('phone').toList();
  final texts = scene.childrenOf('text').toList();
  final phones = <PhoneLayer>[];
  final parts = <PartLayer>[];
  for (var k = 0; k < phoneLines.length; k++) {
    final l = phoneLines[k];
    final p = PhoneLayer(
      screen: l.str('screen'),
      id: l.child('id')?.str('id') ?? phoneIdAt(k),
      name: l.child('name')?.str('name'),
      focus: ScreenFocus.parse(l.child('focus')?.str('focus')),
      visible: l.child('hidden') == null,
      tracks: _readKeys(l, Prop.layer),
      presets: _readPresets(l),
      actions: _readActions(l),
    );
    phones.add(p);
    for (final pl in l.childrenOf('part')) {
      parts.add(_readPart(pl, parts.length, p.id));
    }
  }
  return SceneDoc(
    name: scene.str('name'),
    width: sized?.$1 ?? 1080,
    height: sized?.$2 ?? 1920,
    fps: fps ?? scene.child('fps')?.values['fps'] as int? ?? 30,
    duration: scene.dbl('length'),
    ground: groundLine == null ? null : groundOf(groundLine),
    camera: CameraLayer(
      tracks: camera == null ? null : _readKeys(camera, Prop.camera),
    ),
    phone: phones.first,
    morePhones: phones.skip(1).toList(),
    parts: parts,
    texts: [for (var i = 0; i < texts.length; i++) readTextLine(texts[i], i)],
  );
}

Map<Prop, PropTrack> _readKeys(ScriptLine owner, List<Prop> props) {
  final tracks = <Prop, PropTrack>{};
  for (final k in owner.childrenOf('at')) {
    if (k.has('move')) continue;
    final t = k.dbl('t');
    final ease = DocEase.parse(k.values['ease'] as String?);
    for (final p in props) {
      final v = k.values[p.key];
      if (v == null) continue;
      tracks
          .putIfAbsent(p, () => PropTrack(p))
          .keys
          .add(DocKey(t, (v as num).toDouble(), ease: ease));
    }
  }
  for (final tr in tracks.values) {
    tr.sort();
  }
  return tracks;
}

List<PresetUse> _readPresets(ScriptLine owner) => [
  for (final l in owner.children)
    if (l.form.opens == 'preset')
      () {
        final def = l.form.preset;
        final keys = l.children.isEmpty
            ? def?.copyKeys() ?? <Prop, List<DocKey>>{}
            : {
                for (final e in _readKeys(l, Prop.layer).entries)
                  e.key: e.value.keys,
              };
        return PresetUse(
          name: def?.name ?? l.str('name'),
          at: l.dbl('at'),
          length: l.dbl('for'),
          keys: keys,
        );
      }(),
];

List<ActionClip> _readActions(ScriptLine owner) => [
  for (final l in owner.children)
    if (l.form.id == 'type' || l.form.id == 'tap' || l.form.id == 'scroll')
      ActionClip(
        kind: ActionKind.parse(l.form.id),
        at: l.dbl('at'),
        length: l.dbl('for'),
        cue: l.values['into'] as String? ?? 'speech',
        text: l.values['text'] as String? ?? '',
        target: (l.values['on'] ?? l.values['target']) as String? ?? '',
        by: (l.values['by'] as double?) ?? 0,
      ),
];

PartLayer _readPart(ScriptLine l, int i, String phone) {
  final ghost = l.child('ghost');
  final leave = l.child('leave')?.str('leave');
  return PartLayer(
    id: l.child('id')?.str('id') ?? 'part-$i',
    type: l.str('type'),
    name: l.child('name')?.str('name'),
    phone: phone,
    morph: l.child('morph')?.str('morph'),
    index: ((l.values['match'] as int?) ?? 1) - 1,
    partKind: PartKind.tryParse(l.child('kind')?.str('kind')),
    lift: l.child('lift')?.dbl('lift') ?? 0,
    leave: leave == null
        ? null
        : LeaveBehind.values.firstWhere((x) => x.word == leave),
    ghost: ghost == null
        ? null
        : GhostLook(
            opacity: ghost.dbl('opacity'),
            blur: (ghost.values['blur'] as double?) ?? 1.5,
            saturation: (ghost.values['saturation'] as double?) ?? 0.15,
            patch: ghost.has('patch')
                ? Color(ghost.values['patch']! as int)
                : null,
          ),
    shadow: l.child('shadow')?.dbl('shadow') ?? 0.18,
    path: [
      for (final k in l.childrenOf('at'))
        if (k.has('move'))
          PathKey(
            k.dbl('t'),
            _v(k.values['move'])!,
            handle: _v(k.values['bend']),
            inHandle: _v(k.values['in']),
            outHandle: _v(k.values['out']),
            ease: DocEase.tryParse(k.values['ease'] as String?),
          ),
    ],
    visible: l.child('hidden') == null,
    tracks: _readKeys(l, ReelSchema.partProps),
    presets: _readPresets(l),
    actions: _readActions(l),
  );
}

vm.Vector3? _v(Object? v) {
  if (v == null) return null;
  final l = v as List<double>;
  return vm.Vector3(l[0], l[1], l[2]);
}

/// The words a `text` line holds (with [title], a film's `title` line).
TextLayer readTextLine(ScriptLine l, int i, {bool title = false}) {
  final shows = l.child('shows');
  final colour = l.child('colour')?.values['colour'] as int?;
  return TextLayer(
    id: l.child('id')?.str('id') ?? '${title ? 'title' : 'text'}-$i',
    text: l.str('text'),
    name: l.child('name')?.str('name'),
    size: l.child('size')?.dbl('size') ?? 44,
    weight: l.child('weight')?.values['weight'] as int? ?? 800,
    color: Color(colour ?? 0xFF111114),
    from: shows?.dbl('from') ?? 0,
    to: shows != null && shows.has('to') ? shows.dbl('to') : double.infinity,
    visible: l.child('hidden') == null,
    tracks: _readKeys(l, Prop.layer),
    presets: _readPresets(l),
    actions: _readActions(l),
  );
}

// ── Files ──────────────────────────────────────────────────────────────

/// Writes [s] to the script file [path], keeping the notes the file there
/// already has.
void saveSceneScript(SceneDoc s, String path) {
  final f = File(path);
  final fresh = sceneToScript(s);
  final text = f.existsSync()
      ? mergeNotes(f.readAsStringSync(), fresh).text
      : fresh;
  f.writeAsStringSync(text);
}

/// Imports the JSON scene file [json] (any format the editor reads) as the
/// script file [reel]: what `say_it.json` became `say_it.reel` with.
SceneDoc importSceneJson(String json, String reel) {
  final s = SceneDoc.load(json);
  File(reel).writeAsStringSync(sceneToScript(s));
  return s;
}
