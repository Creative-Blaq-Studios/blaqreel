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
import 'alone.dart';
import 'become.dart';
import 'camera_moves.dart';
import 'group_moves.dart';
import 'focus.dart';
import 'backdrop.dart';
import 'color.dart';
import 'ease.dart';
import 'figures.dart';
import 'ghost.dart';
import 'layers.dart';
import 'leave.dart';
import 'notes.dart';
import 'part_moves.dart';
import 'path.dart';
import 'preset.dart';
import 'prop.dart';
import 'scene_script.dart';
import 'sound.dart';
import 'touch.dart';
import 'track.dart';
import 'words.dart';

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

  /// What the scene stands on; null takes the film's ground there (and a
  /// lone scene's, [Backdrop.standard]).
  Backdrop? ground;

  /// The ground's colours, top to bottom, as drawn when nothing else is
  /// given: [ground]'s, else [Backdrop.standard]'s.
  List<Color> get background => (ground ?? Backdrop.standard).colours;

  /// The camera.
  final CameraLayer camera;

  /// The phones, back to front, each with its own screen: the first is
  /// [phone].
  final List<PhoneLayer> phones;

  /// The first phone and its screen.
  PhoneLayer get phone => phones.first;

  /// The parts detached from the phones' screens, in the order they were
  /// picked; each names its phone ([PartLayer.phone]).
  final List<PartLayer> parts;

  /// Words over the frame, back to front.
  final List<TextLayer> texts;

  /// The scene's own sound, on its clock: music, cues and voice-over
  /// (step 5 plays it).
  final DocSound sound;

  /// Notes pinned to the scene, on its clock (step 7 acts on them).
  final List<NotePin> notes;

  /// In a view of one phone ([view]), the other phones' parts: not drawn
  /// here, but a part of theirs can become one of this phone's (a hand-off
  /// between phones). Empty otherwise; never saved.
  final List<PartLayer> elsewhere;

  /// In a view of one phone, the scene's other phones (not drawn here, but
  /// the camera may fly to them), and the id of its first phone, the one
  /// the camera's `into screen` means. Empty and null otherwise.
  final List<PhoneLayer> phonesElsewhere;

  /// The id of the scene's first phone, in a view of another; null when
  /// this is the scene itself.
  final String? leadId;

  /// The scene's first phone: whose screen the camera's `into screen`
  /// goes into, whichever phone this view draws.
  PhoneLayer get leadPhone =>
      leadId == null ? phone : phoneAnywhere(leadId!) ?? phone;

  /// The phone called [id], here or (in a view) elsewhere in the scene.
  PhoneLayer? phoneAnywhere(String id) {
    for (final p in [...phones, ...phonesElsewhere]) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// A scene.
  SceneDoc({
    required this.name,
    required this.width,
    required this.height,
    required this.fps,
    required this.duration,
    required this.camera,
    required PhoneLayer phone,
    List<PhoneLayer>? morePhones,
    List<PartLayer>? parts,
    List<TextLayer>? texts,
    List<Color>? background,
    Backdrop? ground,
    DocSound? sound,
    List<NotePin>? notes,
    this.elsewhere = const [],
    this.phonesElsewhere = const [],
    this.leadId,
  }) : phones = [phone, ...?morePhones],
       parts = parts ?? [],
       texts = texts ?? [],
       sound = sound ?? DocSound(),
       notes = notes ?? [],
       ground = ground ?? (background == null ? null : Backdrop(background)) {
    groupParts();
  }

  /// Puts the parts in their phones' order (keeping their order on each
  /// phone): how the script writes them, under each phone in turn.
  void groupParts() {
    if (phones.length < 2) return;
    final rank = {for (var k = 0; k < phones.length; k++) phones[k].id: k};
    final order = [for (var i = 0; i < parts.length; i++) (i, parts[i])]
      ..sort((x, y) {
        final c = (rank[x.$2.phone] ?? phones.length).compareTo(
          rank[y.$2.phone] ?? phones.length,
        );
        return c != 0 ? c : x.$1.compareTo(y.$1);
      });
    parts
      ..clear()
      ..addAll([for (final (_, p) in order) p]);
  }

  /// Adds [part] after the last part of its phone.
  void addPart(PartLayer part) {
    parts.add(part);
    groupParts();
  }

  /// The scene file format this writes. The first shot files had none: in
  /// them, every camera key set every camera value.
  static const format = 2;

  /// Every layer, in the order the editor lists them: the camera, words,
  /// then each phone followed by its parts.
  List<DocLayer> get layers => [
    camera,
    ...texts,
    for (final p in phones) ...[p, ...partsOf(p.id)],
  ];

  /// The parts detached from phone [phoneId]'s screen, in order.
  List<PartLayer> partsOf(String phoneId) => [
    for (final p in parts)
      if (p.phone == phoneId) p,
  ];

  /// The phone called [id], or null.
  PhoneLayer? phoneCalled(String id) {
    for (final p in phones) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// The phone [part] is detached from (the first, if its phone is gone).
  PhoneLayer phoneOf(PartLayer part) => phoneCalled(part.phone) ?? phone;

  /// The scene as one phone draws it: the same camera, [p] and its parts,
  /// and (with [words]) the words over the frame, sharing every layer with
  /// this scene, so an edit to either is an edit to both. The stage draws
  /// a scene of several phones as one of these per phone, back to front.
  SceneDoc view(PhoneLayer p, {bool words = true}) => SceneDoc(
    name: name,
    width: width,
    height: height,
    fps: fps,
    duration: duration,
    camera: camera,
    phone: p,
    parts: partsOf(p.id),
    elsewhere: [
      for (final x in parts)
        if (x.phone != p.id) x,
    ],
    phonesElsewhere: [
      for (final x in phones)
        if (x.id != p.id) x,
    ],
    leadId: phone.id,
    texts: words ? texts : [],
    ground: ground,
    sound: sound,
    notes: notes,
  );

  /// The id the next phone gets: `phone-1`, `phone-2`, … (the first free).
  String nextPhoneId() {
    var n = 1;
    while (phoneCalled('phone-$n') != null) {
      n++;
    }
    return 'phone-$n';
  }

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
    final size = (j['size'] as List? ?? const [1080, 1920]).cast<num>();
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
      // Step 1's shots always named their ground; a scene without one
      // stands on the film's.
      ground: j['ground'] != null
          ? Backdrop.fromJson(j['ground'])
          : j['background'] != null
          ? Backdrop.fromJson(j['background'])
          : legacy
          ? Backdrop.standard
          : null,
      camera: CameraLayer(
        tracks: readKeys(
          j['camera'] as List?,
          Prop.camera,
          fill: legacy,
          ease: legacy ? DocEase.cinematic : DocEase.smooth,
        ),
        screen: [
          for (final m in j['cameraScreen'] as List? ?? const [])
            ScreenMove.fromJson(_map(m)!),
        ],
        focus: [
          for (final m in j['cameraFocus'] as List? ?? const [])
            FocusMove.fromJson(_map(m)!),
        ],
        dolly: [
          for (final m in j['cameraDolly'] as List? ?? const [])
            DollyMove.fromJson(_map(m)!),
        ],
        follow: [
          for (final m in j['cameraFollow'] as List? ?? const [])
            FollowMove.fromJson(_map(m)!),
        ],
      ),
      // The first phone's own id, when the script gave it one (`id
      // track`): its parts name it, so it must come back the same.
      phone: _readPhone(
        j['screen']! as String,
        phoneJson,
        phoneJson?['id'] as String? ?? 'phone',
      ),
      morePhones: [
        for (final raw in j['phones'] as List? ?? const [])
          () {
            final m = _map(raw)!;
            return _readPhone(m['screen']! as String, m, m['id']! as String);
          }(),
      ],
      parts: parts,
      texts: texts,
      sound: DocSound.fromJson(j),
      notes: readNotesJson(j),
    );
  }

  /// Reads the scene file at [path]: a script (`.reel`, the project), or
  /// JSON (any format, read to import it). A film's file is read with
  /// FilmDoc.load.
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
    final phoneJson = {
      if (phone.id != 'phone') 'id': phone.id,
      ..._writePhone(phone),
    };
    final g = ground;
    return {
      'format': format,
      'name': name,
      'screen': phone.screen,
      'size': [width, height],
      'fps': fps,
      'duration': jsonNum(duration),
      if (g != null && g.image == null)
        'background': [for (final c in g.colours) colorHex(c)],
      // A picture, or a ground that moves, in full.
      if (g != null && (g.image != null || g.move != null))
        'ground': {
          ...g.toJson(),
          if (g.move != null) 'move': _numbers(g.move!.toJson()),
        },
      'camera': writeKeys(camera.tracks),
      if (camera.screen.isNotEmpty)
        'cameraScreen': [for (final m in camera.screen) _numbers(m.toJson())],
      if (camera.focus.isNotEmpty)
        'cameraFocus': [for (final m in camera.focus) _numbers(m.toJson())],
      if (camera.dolly.isNotEmpty)
        'cameraDolly': [for (final m in camera.dolly) _numbers(m.toJson())],
      if (camera.follow.isNotEmpty)
        'cameraFollow': [for (final m in camera.follow) _numbers(m.toJson())],
      if (phoneJson.isNotEmpty) 'phone': phoneJson,
      if (phones.length > 1)
        'phones': [
          for (final p in phones.skip(1))
            {'id': p.id, 'screen': p.screen, ..._writePhone(p)},
        ],
      'parts': [for (final p in parts) _writePart(p)],
      if (texts.isNotEmpty) 'texts': [for (final t in texts) _writeText(t)],
      ...sound.toJson(),
      if (notes.isNotEmpty) 'notes': [for (final n in notes) n.toJson()],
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
    ground = other.ground;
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
    camera.screen
      ..clear()
      ..addAll(other.camera.screen);
    camera.focus
      ..clear()
      ..addAll(other.camera.focus);
    camera.dolly
      ..clear()
      ..addAll(other.camera.dolly);
    camera.follow
      ..clear()
      ..addAll(other.camera.follow);
    // The first phone stays this object (its id may change); the others
    // become the other scene's.
    final first = other.phone;
    if (first.id == phone.id) {
      layer(phone, first);
      phone
        ..screen = first.screen
        ..focus = first.focus
        ..touches = first.touches
        ..touchColour = first.touchColour
        ..framed = first.framed;
      phone.groups
        ..clear()
        ..addAll(first.groups);
      phone.wipeIn = first.wipeIn;
      phones
        ..removeRange(1, phones.length)
        ..addAll(other.phones.skip(1));
    } else {
      phones
        ..clear()
        ..addAll(other.phones);
    }
    parts
      ..clear()
      ..addAll(other.parts);
    texts
      ..clear()
      ..addAll(other.texts);
    sound.assign(other.sound);
    notes
      ..clear()
      ..addAll(other.notes);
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
    phone: j['phone'] as String? ?? 'phone',
    morph: j['morph'] as String?,
    alone: AloneClip.fromJson(j['alone']),
    becomes: BecomeClip.fromJson(j['becomes']),
    copies: CopiesClip.fromJson(j['copies']),
    stepIn: StepIn.fromJson(j['stepIn']),
    label: PartLabel.fromJson(j['label']),
    converge: TargetClip.fromJson(j['converge']),
    flowsInto: TargetClip.fromJson(j['flowsInto']),
    flowsOut: TargetClip.fromJson(j['flowsOut']),
    index: (j['index'] as num? ?? 0).toInt(),
    partKind: PartKind.tryParse(j['kind'] as String?),
    lift: _d(j['lift']),
    leave: LeaveBehind.tryParse(j['leave'] as String?),
    ghost: g == null
        ? null
        : GhostLook(
            opacity: _d(g['opacity'], GhostLook.defaultOpacity),
            blur: _d(g['blur'], GhostLook.defaultBlur),
            saturation: _d(g['saturation'], GhostLook.defaultSaturation),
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
    if (p.phone != 'phone') 'phone': p.phone,
    if (p.morph != null) 'morph': p.morph,
    if (p.alone != null) 'alone': _numbers(p.alone!.toJson()),
    if (p.becomes != null) 'becomes': _numbers(p.becomes!.toJson()),
    if (p.copies != null) 'copies': _numbers(p.copies!.toJson()),
    if (p.stepIn != null) 'stepIn': _numbers(p.stepIn!.toJson()),
    if (p.label != null) 'label': _numbers(p.label!.toJson()),
    if (p.converge != null) 'converge': _numbers(p.converge!.toJson()),
    if (p.flowsInto != null) 'flowsInto': _numbers(p.flowsInto!.toJson()),
    if (p.flowsOut != null) 'flowsOut': _numbers(p.flowsOut!.toJson()),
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

PhoneLayer _readPhone(String screen, Map<String, Object?>? j, String id) =>
    PhoneLayer(
      screen: screen,
      id: id,
      name: j?['name'] as String?,
      focus: ScreenFocus.parse(j?['focus'] as String?),
      touches: TouchStyle.parse(j?['touches'] as String?),
      touchColour: j?['touchColour'] == null
          ? null
          : parseColorHex(j!['touchColour']! as String),
      touchLabel: j?['touchLabel'] as String?,
      framed: j?['frame'] != 'none',
      groups: [
        for (final g in j?['groups'] as List? ?? const [])
          GroupMove.fromJson(_map(g)!),
      ],
      wipeIn: WipeIn.fromJson(j?['wipeIn']),
      wireframe: WireClip.fromJson(j?['wireframe']),
      visible: j?['visible'] as bool? ?? true,
      tracks: readKeys(j?['keys'] as List?, Prop.layer),
      presets: _readPresets(j?['presets'] as List?),
      actions: _readActions(j?['actions'] as List?),
    );

Map<String, Object?> _writePhone(PhoneLayer p) => {
  if (p.name != p.screen) 'name': p.name,
  if (!p.visible) 'visible': false,
  if (p.focus != ScreenFocus.unchanged) 'focus': p.focus.key,
  if (p.touches != TouchStyle.press) 'touches': p.touches.key,
  if (p.touchColour != null) 'touchColour': colorHex(p.touchColour!),
  'touchLabel': ?p.touchLabel,
  if (!p.framed) 'frame': 'none',
  if (p.groups.isNotEmpty)
    'groups': [for (final g in p.groups) _numbers(g.toJson())],
  if (p.wipeIn != null) 'wipeIn': _numbers(p.wipeIn!.toJson()),
  if (p.wireframe != null) 'wireframe': _numbers(p.wireframe!.toJson()),
  if (p.tracks.values.any((t) => !t.isEmpty)) 'keys': writeKeys(p.tracks),
  if (p.presets.isNotEmpty) 'presets': _writePresets(p.presets),
  if (p.actions.isNotEmpty) 'actions': [for (final a in p.actions) a.toJson()],
};

/// Reads a text layer from a scene file's JSON (also a film's titles).
TextLayer readTextJson(
  Map<String, Object?> j,
  int i, {
  String prefix = 'text',
}) => _readText(j, i, prefix: prefix);

/// A text layer as a scene file's JSON (also a film's titles).
Map<String, Object?> writeTextJson(TextLayer t) => _writeText(t);

TextLayer _readText(Map<String, Object?> j, int i, {String prefix = 'text'}) =>
    TextLayer(
      id: j['id'] as String? ?? '$prefix-$i',
      text: j['text']! as String,
      name: j['name'] as String?,
      size: _d(j['size'], 44),
      weight: (j['weight'] as num? ?? 800).toInt(),
      font: j['font'] as String? ?? TextLayer.headline,
      color: j['color'] == null
          ? const Color(0xFF111114)
          : parseColorHex(j['color']! as String),
      from: _d(j['from']),
      to: j['to'] == null ? double.infinity : _d(j['to']),
      words: WordsLook.fromJson((j['words'] as Map?)?.cast<String, Object?>()),
      behind: j['behind'] == true,
      push: (j['push'] as num?)?.toDouble() ?? 0,
      logo: j['logo'] as String?,
      appear: LogoAppear.parse(j['appear'] as String?),
      appearAt: (j['appearAt'] as num?)?.toDouble(),
      figure: FigureKind.tryParse(j['figure'] as String?),
      working: FigurePlay.fromJson(j['working']),
      light: FigurePlay.fromJson(j['light']),
      run: FigurePlay.fromJson(j['run']),
      draw: FigurePlay.fromJson(j['draw']),
      callout: TargetClip.fromJson(j['callout']),
      into: TargetClip.fromJson(j['into']),
      dock: TargetClip.fromJson(j['dock']),
      appearFrom: j['appearFrom'] as String?,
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
  if (t.font != TextLayer.headline) 'font': t.font,
  'color': colorHex(t.color),
  'from': jsonNum(t.from),
  if (t.to.isFinite) 'to': jsonNum(t.to),
  if (!t.words.isPlain) 'words': t.words.toJson(),
  if (t.behind) 'behind': true,
  if (t.push != 0) 'push': jsonNum(t.push),
  'logo': ?t.logo,
  if (t.appear != LogoAppear.none) 'appear': t.appear.key,
  if (t.appearAt != null) 'appearAt': jsonNum(t.appearAt!),
  if (t.figure != null) 'figure': t.figure!.key,
  if (t.working != null) 'working': _numbers(t.working!.toJson()),
  if (t.light != null) 'light': _numbers(t.light!.toJson()),
  if (t.run != null) 'run': _numbers(t.run!.toJson()),
  if (t.draw != null) 'draw': _numbers(t.draw!.toJson()),
  if (t.callout != null) 'callout': _numbers(t.callout!.toJson()),
  if (t.into != null) 'into': _numbers(t.into!.toJson()),
  if (t.dock != null) 'dock': _numbers(t.dock!.toJson()),
  'appearFrom': ?t.appearFrom,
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

/// [j] with its numbers as a scene file writes them (to a millionth).
Map<String, Object?> _numbers(Map<String, Object?> j) => {
  for (final e in j.entries)
    e.key: switch (e.value) {
      final double v => jsonNum(v),
      final v => v,
    },
};
