// A scene as a document: the frame, its clock, and its layers. Kept as
// JSON on disk today (the shot format of step 1, extended); every field
// maps onto a line of the plain-words script that will replace it (Q9):
//
//   scene say-it-lift · 1080×1920 · 30 fps · 5 s · screen say-it-live
//   camera
//     at 0 s: yaw -40, pitch 24, distance 30, target y 0.6
//     at 1.2 s, cinematic: yaw -22, pitch 8, distance 22.5
//   part SayItTranscript, a card, lifts at 1.2 s leaving a ghost
//     path: at 1.2 s 0 0 0 out 0 -10 120 · at 2.8 s -40 -110 170 …
//     pop at 1.2 s for 0.5 s
//     type "Fynbos Market R842 …" into speech at 1.8 s for 1.8 s
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Color;

import 'action.dart';
import 'color.dart';
import 'ease.dart';
import 'ghost.dart';
import 'layers.dart';
import 'leave.dart';
import 'path.dart';
import 'preset.dart';
import 'prop.dart';
import 'scene_script.dart';
import 'track.dart';

/// A scene: one of the app's screens live on the phone, the camera, the
/// parts lifted off the screen, words over the frame, on one clock.
class SceneDoc {
  /// Its name: the file names of what it renders.
  String name;

  /// The frame, in pixels.
  int width, height;

  /// Frames per second.
  int fps;

  /// How long, in seconds.
  double duration;

  /// The ground behind the phone, top to bottom; none in a see-through
  /// render.
  final List<Color> background;

  /// The camera.
  final CameraLayer camera;

  /// The phone and its screen.
  final PhoneLayer phone;

  /// The parts detached from the screen, in the order they were picked.
  final List<PartLayer> parts;

  /// Words over the frame, back to front.
  final List<TextLayer> texts;

  /// A scene.
  SceneDoc({
    required this.name,
    required this.width,
    required this.height,
    required this.fps,
    required this.duration,
    required this.camera,
    required this.phone,
    List<PartLayer>? parts,
    List<TextLayer>? texts,
    List<Color>? background,
  }) : parts = parts ?? [],
       texts = texts ?? [],
       background =
           background ?? [const Color(0xFFEDEFF3), const Color(0xFFD5D9E1)];

  /// The scene file format this writes. The first shot files had none: in
  /// them, every camera key set every camera value.
  static const format = 2;

  /// Every layer, in the order the editor lists them: the camera, words,
  /// the phone, then its parts.
  List<DocLayer> get layers => [camera, ...texts, phone, ...parts];

  /// The layer called [id], or null.
  DocLayer? layer(String id) {
    for (final l in layers) {
      if (l.id == id) return l;
    }
    return null;
  }

  /// The kit's screen the phone shows.
  String get screen => phone.screen;

  /// How many frames it has.
  int get frames => (duration * fps).round();

  /// When frame [n] is drawn, in seconds.
  double frameTime(int n) => n / fps;

  /// When frame [n] is drawn.
  Duration frameAt(int n) => Duration(microseconds: (n * 1e6 / fps).round());

  /// [t] moved to the frame nearest it.
  double snap(double t) => (t * fps).round() / fps;

  /// Reads a scene file: the step-1 shot shape, or this format's.
  factory SceneDoc.fromJson(Map<String, Object?> j) {
    final legacy = (j['format'] as num?) == null;
    final size = (j['size']! as List).cast<num>();
    final phoneJson = _map(j['phone']);
    final parts = <PartLayer>[];
    final rawParts = j['parts'] as List? ?? const [];
    for (var i = 0; i < rawParts.length; i++) {
      parts.add(_readPart(_map(rawParts[i])!, i));
    }
    // The first format typed through the shot, not a part: the words now
    // sit on the first part's row (the one they are typed into).
    final typing = _map(j['typing']);
    if (typing != null) {
      final from = _d(typing['from']), to = _d(typing['to']);
      final clip = ActionClip(
        kind: ActionKind.type,
        cue: typing['cue']! as String,
        text: typing['text']! as String,
        at: from,
        length: to - from,
      );
      if (parts.isNotEmpty) parts.first.actions.add(clip);
    }
    final texts = <TextLayer>[];
    final rawTexts = j['texts'] as List? ?? const [];
    for (var i = 0; i < rawTexts.length; i++) {
      texts.add(_readText(_map(rawTexts[i])!, i));
    }
    return SceneDoc(
      name: j['name']! as String,
      width: size[0].toInt(),
      height: size[1].toInt(),
      fps: (j['fps'] as num? ?? 30).toInt(),
      duration: _d(j['duration']),
      background: [
        for (final c
            in j['background'] as List? ?? const ['#EDEFF3', '#D5D9E1'])
          parseColorHex(c as String),
      ],
      camera: CameraLayer(
        tracks: readKeys(
          j['camera'] as List?,
          Prop.camera,
          fill: legacy,
          ease: legacy ? DocEase.cinematic : DocEase.smooth,
        ),
      ),
      phone: PhoneLayer(
        screen: j['screen']! as String,
        name: phoneJson?['name'] as String?,
        focus: ScreenFocus.parse(phoneJson?['focus'] as String?),
        visible: phoneJson?['visible'] as bool? ?? true,
        tracks: readKeys(phoneJson?['keys'] as List?, Prop.layer),
        presets: _readPresets(phoneJson?['presets'] as List?),
        actions: _readActions(phoneJson?['actions'] as List?),
      ),
      parts: parts,
      texts: texts,
    );
  }

  /// Reads the scene file at [path]: a script (`.reel`, the project), or
  /// JSON (any format, read to import it).
  factory SceneDoc.load(String path) {
    final text = File(path).readAsStringSync();
    if (isScript(path)) return sceneFromScript(text, file: path);
    return SceneDoc.fromJson((jsonDecode(text) as Map).cast<String, Object?>());
  }

  /// Reads a scene script (see scene_script.dart); throws a
  /// [ScriptException] when it cannot be read.
  factory SceneDoc.fromScript(String source) => sceneFromScript(source);

  /// Whether [path] names a scene script rather than JSON.
  static bool isScript(String path) => path.endsWith('.reel');

  /// The scene as its plain-words script.
  String toScript() => sceneToScript(this);

  /// The scene file's JSON.
  Map<String, Object?> toJson() {
    final phoneJson = <String, Object?>{
      if (phone.name != phone.screen) 'name': phone.name,
      if (!phone.visible) 'visible': false,
      if (phone.focus != ScreenFocus.unchanged) 'focus': phone.focus.key,
      if (phone.tracks.values.any((t) => !t.isEmpty))
        'keys': writeKeys(phone.tracks),
      if (phone.presets.isNotEmpty) 'presets': _writePresets(phone.presets),
      if (phone.actions.isNotEmpty)
        'actions': [for (final a in phone.actions) a.toJson()],
    };
    return {
      'format': format,
      'name': name,
      'screen': phone.screen,
      'size': [width, height],
      'fps': fps,
      'duration': jsonNum(duration),
      'background': [for (final c in background) colorHex(c)],
      'camera': writeKeys(camera.tracks),
      if (phoneJson.isNotEmpty) 'phone': phoneJson,
      'parts': [for (final p in parts) _writePart(p)],
      if (texts.isNotEmpty) 'texts': [for (final t in texts) _writeText(t)],
    };
  }

  /// The scene file's text, as [save] writes it.
  String encode() =>
      '${const JsonEncoder.withIndent('  ').convert(toJson())}\n';

  /// Writes the scene to [path]: as its script for a `.reel` (keeping the
  /// notes the file has), else as JSON.
  void save(String path) => isScript(path)
      ? saveSceneScript(this, path)
      : File(path).writeAsStringSync(encode());

  /// Makes this scene [other] in place (an undo step put back), keeping
  /// this object, its camera and its phone, so whatever holds the scene
  /// draws the change without being given a new one. [other] is used up:
  /// its parts and words become this scene's.
  void assign(SceneDoc other) {
    name = other.name;
    width = other.width;
    height = other.height;
    fps = other.fps;
    duration = other.duration;
    background
      ..clear()
      ..addAll(other.background);
    void layer(DocLayer to, DocLayer from) {
      to
        ..name = from.name
        ..visible = from.visible;
      to.tracks
        ..clear()
        ..addAll(from.tracks);
      to.presets
        ..clear()
        ..addAll(from.presets);
      to.actions
        ..clear()
        ..addAll(from.actions);
    }

    layer(camera, other.camera);
    layer(phone, other.phone);
    phone
      ..screen = other.phone.screen
      ..focus = other.phone.focus;
    parts
      ..clear()
      ..addAll(other.parts);
    texts
      ..clear()
      ..addAll(other.texts);
  }

  /// A copy with nothing shared.
  SceneDoc copy() => SceneDoc.fromJson(
    (jsonDecode(jsonEncode(toJson())) as Map).cast<String, Object?>(),
  );
}

PartLayer _readPart(Map<String, Object?> j, int i) {
  final type = j['type']! as String;
  final g = _map(j['ghost']);
  return PartLayer(
    id: j['id'] as String? ?? 'part-$i',
    type: type,
    name: j['name'] as String?,
    index: (j['index'] as num? ?? 0).toInt(),
    partKind: PartKind.tryParse(j['kind'] as String?),
    lift: _d(j['lift']),
    leave: LeaveBehind.tryParse(j['leave'] as String?),
    ghost: g == null
        ? null
        : GhostLook(
            opacity: _d(g['opacity'], 0.28),
            blur: _d(g['blur'], 1.5),
            saturation: _d(g['saturation'], 0.15),
            patch: g['patch'] == null
                ? null
                : parseColorHex(g['patch']! as String),
          ),
    shadow: _d(j['shadow'], 0.18),
    path: [
      for (final k in j['path'] as List? ?? const [])
        PathKey.fromJson(_map(k)!),
    ],
    visible: j['visible'] as bool? ?? true,
    tracks: readKeys(j['keys'] as List?, const [
      Prop.rotateX,
      Prop.rotateY,
      Prop.rotateZ,
      Prop.scale,
      Prop.opacity,
      Prop.tint,
      Prop.blur,
      Prop.radius,
    ]),
    presets: _readPresets(j['presets'] as List?),
    actions: _readActions(j['actions'] as List?),
  );
}

Map<String, Object?> _writePart(PartLayer p) {
  final g = p.ghost;
  return {
    'id': p.id,
    'type': p.type,
    if (p.name != p.type) 'name': p.name,
    if (p.index != 0) 'index': p.index,
    if (p.partKind != null) 'kind': p.partKind!.key,
    if (!p.visible) 'visible': false,
    'lift': jsonNum(p.lift),
    if (p.leave != null) 'leave': p.leave!.key,
    'shadow': jsonNum(p.shadow),
    'ghost': {
      'opacity': jsonNum(g.opacity),
      'blur': jsonNum(g.blur),
      'saturation': jsonNum(g.saturation),
      if (g.patch != null) 'patch': colorHex(g.patch!),
    },
    'path': [for (final k in p.path) k.toJson()],
    if (p.tracks.values.any((t) => !t.isEmpty)) 'keys': writeKeys(p.tracks),
    if (p.presets.isNotEmpty) 'presets': _writePresets(p.presets),
    if (p.actions.isNotEmpty)
      'actions': [for (final a in p.actions) a.toJson()],
  };
}

TextLayer _readText(Map<String, Object?> j, int i) => TextLayer(
  id: j['id'] as String? ?? 'text-$i',
  text: j['text']! as String,
  name: j['name'] as String?,
  size: _d(j['size'], 44),
  weight: (j['weight'] as num? ?? 800).toInt(),
  color: j['color'] == null
      ? const Color(0xFF111114)
      : parseColorHex(j['color']! as String),
  from: _d(j['from']),
  to: j['to'] == null ? double.infinity : _d(j['to']),
  visible: j['visible'] as bool? ?? true,
  tracks: readKeys(j['keys'] as List?, Prop.layer),
  presets: _readPresets(j['presets'] as List?),
  actions: _readActions(j['actions'] as List?),
);

Map<String, Object?> _writeText(TextLayer t) => {
  'id': t.id,
  'text': t.text,
  if (t.name != '“${t.text}”') 'name': t.name,
  'size': jsonNum(t.size),
  'weight': t.weight,
  'color': colorHex(t.color),
  'from': jsonNum(t.from),
  if (t.to.isFinite) 'to': jsonNum(t.to),
  if (!t.visible) 'visible': false,
  if (t.tracks.values.any((tr) => !tr.isEmpty)) 'keys': writeKeys(t.tracks),
  if (t.presets.isNotEmpty) 'presets': _writePresets(t.presets),
  if (t.actions.isNotEmpty) 'actions': [for (final a in t.actions) a.toJson()],
};

/// Reads `[{"name": "Pop", "at": 1.2, "length": 0.5}]`; a preset whose keys
/// were edited carries them too, as `"keys"` in [writeKeys]'s form on its
/// own 0-to-1 clock.
List<PresetUse> _readPresets(List<Object?>? json) => [
  for (final raw in json ?? const <Object?>[])
    () {
      final j = _map(raw)!;
      final name = j['name']! as String;
      final def = Presets.named(name);
      final keys = j['keys'] == null
          ? def?.copyKeys() ?? <Prop, List<DocKey>>{}
          : {
              for (final e in readKeys(j['keys'] as List?, Prop.layer).entries)
                e.key: e.value.keys,
            };
      return PresetUse(
        name: def?.name ?? name,
        at: _d(j['at']),
        length: _d(j['length'], def?.length ?? 0.5),
        keys: keys,
      );
    }(),
];

List<Map<String, Object?>> _writePresets(List<PresetUse> presets) => [
  for (final p in presets)
    {
      'name': p.name,
      'at': jsonNum(p.at),
      'length': jsonNum(p.length),
      if (!p.isStock)
        'keys': writeKeys({
          for (final e in p.keys.entries) e.key: PropTrack(e.key, e.value),
        }),
    },
];

List<ActionClip> _readActions(List<Object?>? json) => [
  for (final raw in json ?? const <Object?>[]) ActionClip.fromJson(_map(raw)!),
];

Map<String, Object?>? _map(Object? v) =>
    v == null ? null : (v as Map).cast<String, Object?>();

double _d(Object? v, [double fallback = 0]) =>
    v == null ? fallback : (v as num).toDouble();
