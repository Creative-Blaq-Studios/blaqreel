// The editor's state: the scene being edited, the playhead, what is
// selected, and every edit the panels make. The panels only read it and
// call it; the window acts on what it announces (a moment to show
// exactly, the scene saved or read again).
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color, Offset;
import 'package:vector_math/vector_math.dart' as vm;

import '../../doc/action.dart';
import '../../doc/backdrop.dart';
import '../../doc/ease.dart';
import '../../doc/evaluate.dart';
import '../../doc/film.dart';
import '../../doc/film_script.dart';
import '../../doc/layers.dart';
import '../../doc/leave.dart';
import '../../doc/path.dart';
import '../../doc/preset.dart';
import '../../doc/prop.dart';
import '../../doc/scene.dart';
import '../../doc/scene_script.dart';
import '../../doc/touch.dart';
import '../../doc/track.dart';
import '../../notes/script_edits.dart';
import '../../script/merge.dart';
import '../../script/parser.dart';
import '../../script/tree.dart';
import '../../time.dart';

/// A keyframe (or the keyframes of one row) on a layer: every key of
/// [group]'s properties at [t] seconds, or with no group every key the
/// layer has at [t].
@immutable
class KeyRef {
  /// The layer.
  final String layer;

  /// The inspector row (a [Prop.group]); null for all of the layer's keys.
  final String? group;

  /// When.
  final double t;

  /// A reference.
  const KeyRef(this.layer, this.group, this.t);

  @override
  bool operator ==(Object other) =>
      other is KeyRef &&
      other.layer == layer &&
      other.group == group &&
      (other.t - t).abs() < 1e-9;

  @override
  int get hashCode => Object.hash(layer, group, (t * 1e6).round());
}

/// Rings whenever the scene is edited.
class EditSignal extends ChangeNotifier {
  /// Rings.
  void ping() => notifyListeners();
}

/// The editor's state, and the edits it makes.
class EditorController extends ChangeNotifier {
  /// Editing [film] (or a lone [scene], as a film of one), saved at
  /// [path].
  EditorController({
    required this.path,
    SceneDoc? scene,
    FilmDoc? film,
    String? script,
  }) : film = film ?? FilmDoc.of(scene!) {
    final first = this.film.scenes.first;
    selected = first.parts.isNotEmpty ? first.parts.first.id : first.phone.id;
    // The script pane shows the file as written (its notes too) when the
    // scene is a script; else the scene written as one.
    _setScript(script ?? _fileScript() ?? this.film.toScript());
    if (_scriptFresh() != scriptText) syncScriptFromScene(light: false);
    _savedStamp = _stamp();
  }

  String? _fileScript() {
    if (!SceneDoc.isScript(path)) return null;
    final f = File(path);
    return f.existsSync() ? f.readAsStringSync() : null;
  }

  /// Where the scene is saved.
  final String path;

  /// The film being edited: a lone scene's file is a film of one.
  FilmDoc film;

  /// Which of the film's scenes is being edited (its layers, its
  /// timeline, its script lines).
  int sceneIndex = 0;

  /// The scene being edited.
  SceneDoc get scene => film.scenes[sceneIndex];
  SceneDoc get _scene => scene;

  /// The playhead, on the scene's own clock.
  final time = ValueNotifier<Duration>(Duration.zero);

  /// Told whenever the scene itself changes (not the selection): the
  /// stage draws again.
  final edits = EditSignal();

  /// The playhead on the scene's own clock, in seconds.
  double get localT => secondsOf(time.value);

  /// The playhead on the film's clock, in seconds.
  double get filmT => film.start(sceneIndex) + localT;

  /// Whether the selected layer is on the film level (a title), whose keys
  /// are on the film's clock.
  bool get filmSelected => film.layer(selected) != null;

  /// The playhead on the selected layer's clock: the film's for a title,
  /// else the scene's.
  double get t => filmSelected ? filmT : localT;

  /// The layer called [id] in the scene, else on the film level.
  DocLayer? _find(String id) => _scene.layer(id) ?? film.layer(id);

  /// The selected layer's id.
  late String selected;

  /// The selected keyframe, if one was picked on the timeline.
  KeyRef? selectedKey;

  /// Every key picked on the timeline (shift-click or a box), which a drag
  /// of any of them moves together. Holds [selectedKey] too when several
  /// are picked.
  final Set<KeyRef> selectedKeys = {};

  /// The selected preset on the selected layer.
  int? selectedPreset;

  /// The selected action clip on the selected layer.
  int? selectedAction;

  /// Whether the scene has changed since it was read or saved.
  bool dirty = false;

  /// Whether it is playing.
  bool playing = false;

  /// Whether the viewport shows room either side of the frame. Off, the
  /// stage is the frame alone and the preview is the render's picture
  /// exactly; on, the 3D view is wider, which shifts its shadows a little.
  bool room = false;

  /// Shows or hides the room around the frame.
  void toggleRoom() {
    room = !room;
    notifyListeners();
  }

  /// A line for the status bar.
  String status = '';

  /// Asked to show the moment [t] exactly: the app replayed from the
  /// scene's start to it. The window sets this.
  void Function(double t)? onSettle;

  /// Asked to start or stop playing. The window sets this.
  void Function(bool play)? onPlay;

  /// Asked to show a scene read afresh. The window sets this.
  void Function()? onReloaded;

  /// The selected layer.
  DocLayer get layer => _find(selected) ?? _scene.phone;

  /// The frame nearest [t], in seconds, inside the scene.
  double snap(double t) => _scene.snap(t.clamp(0, _scene.duration).toDouble());

  /// The frame nearest [t] on the selected layer's clock (the film's for a
  /// title), inside it.
  double _snapHere(double t) =>
      filmSelected ? film.snap(t.clamp(0, film.duration).toDouble()) : snap(t);

  /// How long the selected layer's clock runs.
  double get _length => filmSelected ? film.duration : _scene.duration;

  void _changed({bool actions = false}) {
    dirty = true;
    film.tidy();
    syncScriptFromScene();
    edits.ping();
    notifyListeners();
    if (actions) onSettle?.call(localT);
  }

  // ── The script (decision Q9: the .reel file is the project) ──────────

  /// The scene's script as the Script pane shows it: written from the scene
  /// whenever the canvas or the inspector changes it (keeping the notes it
  /// had), and read into the scene as it is typed.
  String scriptText = '';

  /// [scriptText], read: its lines, what each points at, its problems.
  late ScriptDoc script;

  /// Lines (from 0) the last change from the canvas wrote, to light up.
  Set<int> litLines = {};

  /// Counts the times [scriptText] was rewritten from the scene (not
  /// typed): the pane takes the new text when it changes.
  final scriptVersion = ValueNotifier<int>(0);

  /// When the script was last rewritten from the scene, for the lit lines
  /// to fade.
  final scriptStamp = Stopwatch();

  void _setScript(String text) {
    scriptText = text;
    script = parseScript(text);
  }

  String _scriptFresh() => mergeNotes(scriptText, film.toScript()).text;

  /// Writes the scene into the script afresh (the notes stay), lighting
  /// the lines that changed unless [light] is false.
  void syncScriptFromScene({bool light = true}) {
    final m = mergeNotes(scriptText, film.toScript());
    if (m.text == scriptText) return;
    _setScript(m.text);
    litLines = light ? m.changed : {};
    scriptStamp
      ..reset()
      ..start();
    scriptVersion.value++;
  }

  /// The script was typed into: [text] is read, and when it reads without
  /// an error and says something new, the scene becomes what it says (one
  /// undo step for a run of typing). The text itself is left as typed.
  /// Whether the scene changed.
  bool editScript(String text) {
    if (text == scriptText) return false;
    _setScript(text);
    litLines = {};
    final root = script.root;
    if (!script.ok || root == null) {
      final first = script.errors.firstOrNull;
      status = first == null
          ? ''
          : 'Script ${script.where(first.span.start)}: ${first.message}';
      notifyListeners();
      return false;
    }
    final next = filmFromLines(root);
    if (next.encode() == film.encode()) {
      dirty = true;
      notifyListeners();
      return false;
    }
    _record('Edit the script');
    final before = _actionsSig();
    film.assign(next);
    _keepPlace();
    selectedKey = null;
    selectedKeys.clear();
    selectedPreset = null;
    selectedAction = null;
    dirty = true;
    status = 'Read the script into the scene';
    edits.ping();
    notifyListeners();
    if (_actionsSig() != before) onSettle?.call(localT);
    return true;
  }

  /// After the film was put back or read again: the scene and the
  /// selection kept where they still exist.
  void _keepPlace() {
    sceneIndex = sceneIndex.clamp(0, film.scenes.length - 1);
    if (localT > _scene.duration) time.value = _scene.duration.s;
    if (_find(selected) == null && !_isSetting(selected)) {
      selected = _scene.phone.id;
    }
  }

  /// Whether [id] names one of the editor's settings rows rather than a
  /// layer: the scene's ground, the film's ground, its sound, its export,
  /// its notes, a join.
  static bool _isSetting(String id) => isSetting(id);

  /// Whether [id] names one of the editor's settings rows rather than a
  /// layer: the scene's ground, the film's ground, the sound (the film's
  /// and the scene's), the export, the notes (the film's and the scene's),
  /// a join. Sound, export and notes are shown, not yet edited (steps 5–7).
  static bool isSetting(String id) =>
      id == 'ground' ||
      id == 'film-ground' ||
      id == 'sound' ||
      id == 'export' ||
      id == 'notes' ||
      id.startsWith('join-');

  /// What line [line] of the script points at, or the line above it that
  /// points at something.
  ScriptTarget? targetOf(int line) {
    for (var k = line; k >= 0 && k < script.lines.length; k--) {
      final l = script.lines[k];
      if (l?.target != null) return l!.target;
      final lex = script.lexed[k];
      if (lex.tokens.isNotEmpty || lex.comment) {
        if (k != line) return null;
      }
    }
    return null;
  }

  /// A click on line [line] of the script: its layer is selected, and its
  /// key, preset or clip picked (a key's moment shown).
  void selectFromLine(int line) {
    final target = targetOf(line);
    if (target == null) return;
    if (target.scene >= 0 &&
        target.scene != sceneIndex &&
        target.scene < film.scenes.length) {
      setScene(target.scene);
    }
    if (target.kind == TargetKind.join && target.index != null) {
      select('join-${target.index}');
      return;
    }
    final l = script.lines[line];
    if (l != null && (l.form.id == 'ground' || l.form.id == 'ground-image')) {
      select(target.scene < 0 ? 'film-ground' : 'ground');
      return;
    }
    switch (target.kind) {
      case TargetKind.sound:
        select('sound');
        return;
      case TargetKind.export:
        select('export');
        return;
      case TargetKind.note:
        select('notes');
        return;
      default:
    }
    if (target.layer.isEmpty) return;
    if (_find(target.layer) == null) return;
    switch (target.kind) {
      case TargetKind.key || TargetKind.path when target.t != null:
        pickKey(
          KeyRef(
            target.layer,
            target.kind == TargetKind.path ? 'Position' : null,
            target.t!,
          ),
        );
        settle();
      case TargetKind.preset when target.index != null:
        pickPreset(target.layer, target.index!);
      case TargetKind.action when target.index != null:
        pickAction(target.layer, target.index!);
      default:
        select(target.layer);
    }
  }

  /// The script's lines (from 0) for what is selected: the selected
  /// layer's own line, and the line of its picked key, preset or clip.
  ({int? layer, Set<int> picked}) linesForSelection() {
    int? layer;
    final picked = <int>{};
    final keys = {?selectedKey, ...selectedKeys};
    final here = filmSelected || selected == 'film-ground' ? -1 : sceneIndex;
    // Sound, the export and notes: the first of them, the film's or the
    // scene's.
    final shown = switch (selected) {
      'sound' => TargetKind.sound,
      'export' => TargetKind.export,
      'notes' => TargetKind.note,
      _ => null,
    };
    for (var i = 0; i < script.lines.length; i++) {
      final tg = script.lines[i]?.target;
      if (tg == null) continue;
      final f = script.lines[i]!.form.id;
      if (selected.startsWith('join-') &&
          tg.kind == TargetKind.join &&
          'join-${tg.index}' == selected) {
        layer ??= i;
      }
      if (shown != null &&
          tg.kind == shown &&
          (tg.scene == -1 || tg.scene == sceneIndex)) {
        layer ??= i;
      }
      if (tg.scene != here) continue;
      if ((selected == 'ground' || selected == 'film-ground') &&
          (f == 'ground' || f == 'ground-image')) {
        layer ??= i;
      }
      if (tg.kind == TargetKind.layer &&
          tg.layer == selected &&
          layer == null &&
          script.lines[i]!.form.opens != null) {
        layer = i;
      }
      if ((tg.kind == TargetKind.key || tg.kind == TargetKind.path) &&
          tg.t != null) {
        for (final k in keys) {
          if (k.layer == tg.layer &&
              (k.t - tg.t!).abs() < _half &&
              (k.group == null ||
                  (k.group == 'Position') == (tg.kind == TargetKind.path))) {
            picked.add(i);
          }
        }
      }
      if (tg.layer == selected &&
          ((tg.kind == TargetKind.preset && tg.index == selectedPreset) ||
              (tg.kind == TargetKind.action && tg.index == selectedAction))) {
        picked.add(i);
      }
    }
    return (layer: layer, picked: picked);
  }

  // ── Selection and time ───────────────────────────────────────────────

  /// Tells the panels something changed that they show.
  void refresh() => notifyListeners();

  /// Selects layer [id].
  void select(String id) {
    if (selected == id) return;
    selected = id;
    selectedKey = null;
    selectedKeys.clear();
    selectedPreset = null;
    selectedAction = null;
    notifyListeners();
  }

  /// Moves the playhead to [t] on the scene's clock (snapped to a frame).
  void scrub(double t) {
    final s = snap(t);
    time.value = s.s;
    notifyListeners();
  }

  /// The playhead let go at [t] on the scene's clock: it moves there and
  /// the app is replayed so what shows is that frame exactly.
  void settle([double? at]) {
    if (at != null) scrub(at);
    onSettle?.call(localT);
  }

  /// Moves the playhead to [ft] on the film's clock: the scene showing
  /// there (the incoming one, through a join) becomes the one edited,
  /// unless the scene edited now is one of the two a join shows.
  void scrubFilm(double ft) {
    final at = film.snap(ft.clamp(0, film.duration).toDouble());
    final n = (at * film.fps).round();
    final showing = [
      for (var i = 0; i < film.scenes.length; i++)
        if (film.startFrame(i) <= n && n < film.endFrame(i)) i,
    ];
    final i = showing.contains(sceneIndex) && showing.length > 1
        ? sceneIndex
        : film.sceneAt(at);
    if (i != sceneIndex) _enter(i);
    time.value = _scene.frameAt(
      (n - film.startFrame(i)).clamp(0, _scene.frames - 1),
    );
    notifyListeners();
  }

  /// The playhead let go at [ft] on the film's clock.
  void settleFilm(double ft) {
    scrubFilm(ft);
    onSettle?.call(localT);
  }

  /// The playhead moved on [l]'s own clock (the film's for a title).
  void _scrubHere(double at) => filmSelected ? scrubFilm(at) : scrub(at);

  void _enter(int i) {
    sceneIndex = i;
    selectedKey = null;
    selectedKeys.clear();
    selectedPreset = null;
    selectedAction = null;
    if (_scene.layer(selected) == null &&
        film.layer(selected) == null &&
        !selected.startsWith('join-') &&
        !isSetting(selected)) {
      selected = _scene.parts.isNotEmpty
          ? _scene.parts.first.id
          : _scene.phone.id;
    }
    view.value = null;
  }

  /// Edits scene [i]: its layers, timeline and lines, from [at] on its own
  /// clock (its start when left out).
  void setScene(int i, {double at = 0}) {
    if (i < 0 || i >= film.scenes.length) return;
    _enter(i);
    time.value = snap(at).s;
    notifyListeners();
    onSettle?.call(localT);
  }

  /// Plays from the playhead, or stops.
  void togglePlay() => onPlay?.call(!playing);

  /// Picks key [ref] and moves the playhead to it; with [add], adds it to
  /// the keys picked (or takes it out, if it was in), leaving the playhead.
  void pickKey(KeyRef ref, {bool add = false}) {
    if (add) {
      if (selectedKey != null) selectedKeys.add(selectedKey!);
      if (!selectedKeys.remove(ref)) selectedKeys.add(ref);
      selectedKey = selectedKeys.isEmpty ? null : selectedKeys.last;
      if (ref.layer != selected && selectedKeys.length == 1) {
        selected = ref.layer;
      }
      selectedPreset = null;
      selectedAction = null;
      notifyListeners();
      return;
    }
    if (ref.layer != selected) {
      selected = ref.layer;
      selectedPreset = null;
      selectedAction = null;
    }
    selectedKeys
      ..clear()
      ..add(ref);
    selectedKey = ref;
    selectedPreset = null;
    selectedAction = null;
    _scrubHere(ref.t);
    notifyListeners();
  }

  /// Picks preset [i] on layer [layerId].
  void pickPreset(String layerId, int i) {
    select(layerId);
    selectedPreset = i;
    selectedAction = null;
    selectedKey = null;
    notifyListeners();
  }

  /// Picks action clip [i] on layer [layerId].
  void pickAction(String layerId, int i) {
    select(layerId);
    selectedAction = i;
    selectedPreset = null;
    selectedKey = null;
    notifyListeners();
  }

  // ── Values and keys ──────────────────────────────────────────────────

  /// The selected layer's own value of [prop] at the playhead (before
  /// presets: what an edit changes).
  double value(Prop prop) => layer.baseAt(prop, t);

  /// The value with presets in, as drawn.
  double drawn(Prop prop) => valueAt(layer, prop, t);

  /// The props of [group] the selected layer has.
  List<Prop> propsOf(String group) => [
    for (final p in layer.props)
      if (p.group == group) p,
  ];

  /// The selected layer's inspector rows, in order.
  List<String> get groups => {for (final p in layer.props) p.group}.toList();

  /// Whether a key of [group] sits at the playhead (within half a frame).
  bool keyedHere(String group) =>
      keyTimes(layer, group).any((k) => (k - t).abs() < _half);

  /// Whether [group] has any keys.
  bool animated(String group) => keyTimes(layer, group).isNotEmpty;

  double get _half => 0.5 / film.fps;

  /// Every time [l] has a key of [group] (all its keys with no group).
  static List<double> keyTimes(DocLayer l, [String? group]) {
    final times = <double>{};
    for (final p in l.props) {
      if (group != null && p.group != group) continue;
      if (l is PartLayer && Prop.position.contains(p)) {
        for (final k in l.path) {
          times.add(k.t);
        }
        continue;
      }
      for (final k in l.tracks[p]?.keys ?? const <DocKey>[]) {
        times.add(k.t);
      }
    }
    return times.toList()..sort();
  }

  /// Sets [prop] to [value] at the playhead: the key there changes, or one
  /// is made.
  void setValue(Prop prop, double value) {
    _record('Change ${prop.group}');
    final l = layer;
    if (l is PartLayer && Prop.position.contains(prop)) {
      l.setPosition(prop, t, value, tolerance: _half);
    } else {
      l.track(prop).set(t, value, tolerance: _half);
    }
    _changed();
  }

  /// Keys every property of [group] at the playhead with the value it has
  /// now, or, if a key of it is there already, takes them away.
  void toggleKey(String group) {
    _record('Key $group');
    final l = layer;
    if (keyedHere(group)) {
      _removeKeys(l, group, t);
    } else {
      for (final p in propsOf(group)) {
        final v = l.baseAt(p, t);
        if (l is PartLayer && Prop.position.contains(p)) {
          l.setPosition(p, t, v, tolerance: _half);
        } else {
          l.track(p).set(t, v, tolerance: _half);
        }
      }
    }
    _changed();
  }

  void _removeKeys(DocLayer l, String? group, double at) {
    for (final p in l.props) {
      if (group != null && p.group != group) continue;
      if (l is PartLayer && Prop.position.contains(p)) {
        l.path.removeWhere((k) => (k.t - at).abs() < _half);
      } else {
        l.tracks[p]?.keys.removeWhere((k) => (k.t - at).abs() < _half);
      }
    }
  }

  /// Picks [refs] (a box drawn over the timeline), or adds them to what is
  /// picked with [add].
  void pickKeys(Iterable<KeyRef> refs, {bool add = false}) {
    if (!add) selectedKeys.clear();
    selectedKeys.addAll(refs);
    selectedKey = selectedKeys.isEmpty ? null : selectedKeys.first;
    selectedPreset = null;
    selectedAction = null;
    notifyListeners();
  }

  /// Takes away the selected keyframes.
  void deleteSelectedKey() {
    final refs = {?selectedKey, ...selectedKeys};
    if (refs.isEmpty) return;
    _record('Delete key');
    for (final ref in refs) {
      final l = _find(ref.layer);
      if (l != null) _removeKeys(l, ref.group, ref.t);
    }
    selectedKey = null;
    selectedKeys.clear();
    _changed();
  }

  // ── Snapping on the timeline ─────────────────────────────────────────

  /// Where [t] lands once snapped, and what it snapped to: another key, a
  /// preset's or a clip's edge, the playhead or the scene's ends, when one
  /// is within [tolerance] seconds; else the nearest whole frame. Keys at
  /// [ignore] (the ones being dragged) are not snapped to. With [free]
  /// (a modifier held), nothing snaps and [t] stays as it is.
  ({double t, String? to}) snapTime(
    double t, {
    double tolerance = 0,
    Set<(String, double)> ignore = const {},
    Set<(String, int)> ignoreClips = const {},
    bool free = false,
  }) {
    final clamped = t.clamp(0, _scene.duration).toDouble();
    if (free) return (t: clamped, to: null);
    double? best;
    String? what;
    void consider(double at, String name) {
      final d = (at - t).abs();
      if (d <= tolerance && (best == null || d < (best! - t).abs())) {
        best = at;
        what = name;
      }
    }

    consider(0, 'the start');
    consider(_scene.duration, 'the end');
    consider(localT, 'the playhead');
    for (final l in _scene.layers) {
      for (final k in keyTimes(l)) {
        if (ignore.any((i) => i.$1 == l.id && (i.$2 - k).abs() < _half)) {
          continue;
        }
        consider(k, 'a key of ${l.name}');
      }
      for (var i = 0; i < l.presets.length; i++) {
        if (ignoreClips.contains(('p:${l.id}', i))) continue;
        consider(l.presets[i].at, 'the start of ${l.presets[i].name}');
        consider(l.presets[i].end, 'the end of ${l.presets[i].name}');
      }
      for (var i = 0; i < l.actions.length; i++) {
        if (ignoreClips.contains(('a:${l.id}', i))) continue;
        consider(
          l.actions[i].at,
          'the start of a ${l.actions[i].kind.label} clip',
        );
        consider(
          l.actions[i].end,
          'the end of a ${l.actions[i].kind.label} clip',
        );
      }
    }
    if (best != null) return (t: best!, to: what);
    return (t: snap(clamped), to: null);
  }

  /// What the last timeline drag snapped to, and where (for its guide).
  ({double t, String to})? snappedTo;

  /// Notes what a drag snapped to (null when it snapped to nothing).
  void noteSnap(({double t, String? to}) s) {
    snappedTo = s.to == null ? null : (t: s.t, to: s.to!);
  }

  /// Moves every key [refs] names by [dt] seconds from where [from] says
  /// it was, together: their order on each row kept, none passing a key
  /// that is not moving, none before 0 or after the end. Returns the refs
  /// where they are now.
  List<KeyRef> moveKeysBy(Map<KeyRef, double> from, double dt) {
    _record('Move keys in time');
    // Each key object, and where it started.
    final tracks = <(DocKey, double)>[];
    final paths = <(PathKey, double)>[];
    final rows = <String, List<double>>{};
    for (final e in from.entries) {
      final ref = e.key;
      final l = _find(ref.layer);
      if (l == null) continue;
      for (final p in l.props) {
        if (ref.group != null && p.group != ref.group) continue;
        if (l is PartLayer && Prop.position.contains(p)) {
          for (final k in l.path) {
            if ((k.t - ref.t).abs() < _half && !paths.any((x) => x.$1 == k)) {
              paths.add((k, e.value + (k.t - ref.t)));
            }
          }
          continue;
        }
        for (final k in l.tracks[p]?.keys ?? const <DocKey>[]) {
          if ((k.t - ref.t).abs() < _half && !tracks.any((x) => x.$1 == k)) {
            tracks.add((k, e.value + (k.t - ref.t)));
          }
        }
      }
      rows.putIfAbsent('${ref.layer}/${ref.group}', () => []).add(e.value);
    }
    // How far they may go: not past the scene's ends, nor past a key on
    // their row that stays.
    var lo = -double.infinity, hi = double.infinity;
    final frame = 1 / _scene.fps;
    for (final (_, t0) in [...tracks, ...paths]) {
      lo = math.max(lo, -t0);
      hi = math.min(hi, _scene.duration - t0);
    }
    for (final e in from.entries) {
      final l = _find(e.key.layer);
      if (l == null) continue;
      final moving = rows['${e.key.layer}/${e.key.group}']!;
      for (final o in keyTimes(l, e.key.group)) {
        if (moving.any((m) => (m - o).abs() < _half)) continue;
        if (from.keys.any(
          (r) => r.layer == e.key.layer && (r.t - o).abs() < _half,
        )) {
          continue;
        }
        if (o < e.value) lo = math.max(lo, o + frame - e.value);
        if (o > e.value) hi = math.min(hi, o - frame - e.value);
      }
    }
    final d = dt.clamp(lo, math.max(lo, hi)).toDouble();
    for (final (k, t0) in tracks) {
      k.t = t0 + d;
    }
    for (final (k, t0) in paths) {
      k.t = t0 + d;
    }
    for (final l in _scene.layers) {
      for (final tr in l.tracks.values) {
        tr.sort();
      }
      if (l is PartLayer) l.path.sort((a, b) => a.t.compareTo(b.t));
    }
    final moved = [
      for (final e in from.entries)
        KeyRef(e.key.layer, e.key.group, e.value + d),
    ];
    final primary = selectedKey;
    selectedKeys
      ..clear()
      ..addAll(moved);
    if (primary != null) {
      final i = from.keys.toList().indexOf(primary);
      selectedKey = i >= 0 ? moved[i] : moved.first;
    }
    _changed();
    return moved;
  }

  /// Moves key [ref] (every key it names) to [to] seconds, snapped to a
  /// frame and kept clear of the keys either side of it on the same row.
  KeyRef moveKey(KeyRef ref, double to, {bool exact = false}) {
    _record('Move key in time');
    final l = _find(ref.layer)!;
    var target = exact ? to.clamp(0, _scene.duration).toDouble() : snap(to);
    final frame = 1 / _scene.fps;
    // The keys it moves must not pass a neighbour: a path's keys keep their
    // order.
    final others = keyTimes(
      l,
      ref.group,
    ).where((k) => (k - ref.t).abs() >= _half);
    for (final o in others) {
      if (o < ref.t && target <= o) target = o + frame;
      if (o > ref.t && target >= o) target = o - frame;
    }
    for (final p in l.props) {
      if (ref.group != null && p.group != ref.group) continue;
      if (l is PartLayer && Prop.position.contains(p)) {
        for (final k in l.path) {
          if ((k.t - ref.t).abs() < _half) k.t = target;
        }
        l.path.sort((a, b) => a.t.compareTo(b.t));
        continue;
      }
      final tr = l.tracks[p];
      if (tr == null) continue;
      for (final k in tr.keys) {
        if ((k.t - ref.t).abs() < _half) k.t = target;
      }
      tr.sort();
    }
    final moved = KeyRef(ref.layer, ref.group, target);
    if (selectedKey == ref) selectedKey = moved;
    if (selectedKeys.remove(ref)) selectedKeys.add(moved);
    time.value = target.s;
    _changed();
    return moved;
  }

  /// The keys an ease change acts on: the selected key, else the selected
  /// layer's keys at the playhead.
  KeyRef? get easeTarget {
    final k = selectedKey;
    if (k != null && k.layer == selected) return k;
    final here = keyTimes(layer).where((k) => (k - t).abs() < _half);
    return here.isEmpty ? null : KeyRef(selected, null, here.first);
  }

  /// The ease of [easeTarget]'s keys: the first one's; null when none.
  /// A path key on its own even timing reads as [DocEase.smooth].
  DocEase? get ease {
    final ref = easeTarget;
    if (ref == null) return null;
    for (final e in _keysOf(ref)) {
      return e;
    }
    return null;
  }

  Iterable<DocEase> _keysOf(KeyRef ref) sync* {
    final l = _find(ref.layer)!;
    for (final p in l.props) {
      if (ref.group != null && p.group != ref.group) continue;
      if (l is PartLayer && Prop.position.contains(p)) {
        for (final k in l.path) {
          if ((k.t - ref.t).abs() < _half) yield k.ease ?? DocEase.smooth;
        }
        continue;
      }
      for (final k in l.tracks[p]?.keys ?? const <DocKey>[]) {
        if ((k.t - ref.t).abs() < _half) yield k.ease;
      }
    }
  }

  /// Gives [easeTarget]'s keys [ease].
  void setEase(DocEase ease) {
    final ref = easeTarget;
    if (ref == null) return;
    _record('Ease ${ease.label}');
    final l = _find(ref.layer)!;
    final paths = <PathKey>{};
    for (final p in l.props) {
      if (ref.group != null && p.group != ref.group) continue;
      if (l is PartLayer && Prop.position.contains(p)) {
        for (final k in l.path) {
          if ((k.t - ref.t).abs() < _half) paths.add(k);
        }
        continue;
      }
      for (final k in l.tracks[p]?.keys ?? const <DocKey>[]) {
        if ((k.t - ref.t).abs() < _half) k.ease = ease;
      }
    }
    for (final k in paths) {
      k.ease = ease;
    }
    _changed();
  }

  // ── Presets ──────────────────────────────────────────────────────────

  /// Drops [def] on the selected layer at the playhead.
  void applyPreset(PresetDef def) {
    final l = layer;
    if (!l.takesPresets) return;
    _record('Drop ${def.name}');
    final at = t.clamp(0, (_length - 0.1).clamp(0, _length)).toDouble();
    l.presets.add(PresetUse.of(def, at));
    selectedPreset = l.presets.length - 1;
    selectedAction = null;
    selectedKey = null;
    status = '${def.name} on ${l.name} at ${at.toStringAsFixed(2)} s';
    _changed();
  }

  /// Moves preset [i] on [layerId] to start at [at].
  void movePreset(String layerId, int i, double at, {bool exact = false}) {
    _record('Move preset');
    final p = _find(layerId)!.presets[i];
    p.at = (exact ? at : _snapHere(at))
        .clamp(0, _length - 1 / film.fps)
        .toDouble();
    _changed();
  }

  /// Sets preset [i]'s length on [layerId].
  void trimPreset(String layerId, int i, double length, {bool exact = false}) {
    _record('Stretch preset');
    final p = _find(layerId)!.presets[i];
    p.length = ((exact ? p.at + length : _snapHere(p.at + length)) - p.at)
        .clamp(2 / film.fps, _length)
        .toDouble();
    _changed();
  }

  /// Takes preset [i] off [layerId].
  void removePreset(String layerId, int i) {
    _record('Remove preset');
    _find(layerId)!.presets.removeAt(i);
    selectedPreset = null;
    _changed();
  }

  /// Sets a key of a dropped preset (opened up to edit).
  void setPresetKey(DocKey key, {double? value, double? t, DocEase? ease}) {
    _record('Edit preset key');
    if (value != null) key.value = value;
    if (t != null) key.t = t.clamp(0, 1).toDouble();
    if (ease != null) key.ease = ease;
    final p = selectedPreset == null ? null : layer.presets[selectedPreset!];
    if (p != null) {
      for (final keys in p.keys.values) {
        keys.sort((a, b) => a.t.compareTo(b.t));
      }
    }
    _changed();
  }

  // ── Actions ──────────────────────────────────────────────────────────

  /// Moves action [i] on [layerId] to start at [at].
  void moveAction(String layerId, int i, double at, {bool exact = false}) {
    _record('Move clip');
    final a = _find(layerId)!.actions[i];
    a.at = (exact ? at : snap(at))
        .clamp(0, math.max(0, _scene.duration - a.length))
        .toDouble();
    _changed();
  }

  /// Trims action [i] on [layerId] to run from [at] for [length].
  void trimAction(
    String layerId,
    int i, {
    double? at,
    double? length,
    bool exact = false,
  }) {
    _record('Trim clip');
    final a = _find(layerId)!.actions[i];
    final end = a.end;
    double sn(double v) => exact ? v : snap(v);
    if (at != null) {
      a.at = sn(at).clamp(0, end - 2 / _scene.fps).toDouble();
      a.length = end - a.at;
    }
    if (length != null) {
      a.length = (sn(a.at + length) - a.at)
          .clamp(2 / _scene.fps, _scene.duration - a.at)
          .toDouble();
    }
    _changed();
  }

  /// The app's replay is due after a clip moved: the window shows the
  /// moment again, exactly.
  void actionsSettled() => onSettle?.call(t);

  /// Changes action [i]'s words on [layerId].
  void setActionText(String layerId, int i, String text) {
    _record('Change words');
    _find(layerId)!.actions[i].text = text;
    _changed(actions: true);
  }

  /// Adds an action of [kind] to the selected layer at the playhead.
  void addAction(ActionKind kind) {
    _record('Add ${kind.label}');
    final l = layer;
    l.actions.add(
      ActionClip(
        kind: kind,
        at: t,
        length: kind == ActionKind.tap || kind == ActionKind.touch ? 0.15 : 1.2,
        text: switch (kind) {
          ActionKind.type => 'Words to type',
          ActionKind.select || ActionKind.redact => 'Words on the screen',
          _ => '',
        },
        by: kind == ActionKind.scroll ? 240 : 0,
      ),
    );
    selectedAction = l.actions.length - 1;
    _changed(actions: true);
  }

  // ── Parts, the phone, words ──────────────────────────────────────────

  /// Sets what the selected part leaves (null: its kind's default).
  void setLeave(LeaveBehind? leave) {
    final l = layer;
    if (l is! PartLayer) return;
    _record('Leaves behind');
    l.leave = leave;
    _changed();
  }

  /// Sets when the selected part lifts.
  void setLift(double t) {
    final l = layer;
    if (l is! PartLayer) return;
    _record('Lift time');
    l.lift = snap(t);
    _changed();
  }

  /// Sets what the rest of the selected phone's screen does while its
  /// parts are lifted.
  void setFocus(ScreenFocus focus) {
    _record('Rest of the screen');
    final l = layer;
    (l is PhoneLayer ? l : _scene.phone).focus = focus;
    _changed();
  }

  /// Sets how a press shows on the selected phone's screen.
  void setTouches(TouchStyle style) {
    _record('Touches');
    final l = layer;
    (l is PhoneLayer ? l : _scene.phone).touches = style;
    _changed();
  }

  /// Sets the colour of the selected phone's touch marks (null: ink).
  void setTouchColour(Color? colour) {
    _record('Touch colour');
    final l = layer;
    (l is PhoneLayer ? l : _scene.phone).touchColour = colour;
    _changed();
  }

  /// Draws the selected phone's body round its screen, or not.
  void setFramed(bool framed) {
    _record('Frame');
    final l = layer;
    (l is PhoneLayer ? l : _scene.phone).framed = framed;
    _changed();
  }

  /// Shows or hides layer [id].
  void toggleVisible(String id) {
    final l = _find(id);
    if (l == null) return;
    _record('Show or hide');
    l.visible = !l.visible;
    _changed();
  }

  /// Records the kind of widget part [i] was found to be (it picks the
  /// part's default look) when none was set.
  void noteKind(int i, PartKind kind) {
    final p = _scene.parts[i];
    if (p.partKind != null) return;
    p.partKind = kind;
    // The script says what kind it is too, quietly (nothing was edited).
    syncScriptFromScene(light: false);
    notifyListeners();
    edits.ping();
  }

  /// Adds words over the frame, on from the playhead, and selects them.
  void addText() {
    _record('Add words');
    final n = _scene.texts.length;
    final text = TextLayer(
      id: 'text-$n',
      text: 'Spend, say it, done.',
      from: snap(t),
    )..track(Prop.y).set(0, -330);
    text.presets.add(PresetUse.of(Presets.riseIn, snap(t)));
    _scene.texts.add(text);
    select(text.id);
    _changed();
  }

  /// Sets the selected words.
  void setText(String text) {
    final l = layer;
    if (l is! TextLayer) return;
    _record('Change words');
    l.text = text;
    l.name = '“$text”';
    _changed();
  }

  // ── The film (decisions Q7, Q8) ──────────────────────────────────────

  /// Adds a scene after the one edited, its phone showing [screen], joined
  /// to the one before by a cut, and edits it. A lone scene's file becomes
  /// a film's.
  void addScene(String screen, {double length = 5}) {
    _record('Add a scene');
    final s = SceneDoc(
      name: film.freeName(screen),
      width: film.width,
      height: film.height,
      fps: film.fps,
      duration: length,
      camera: CameraLayer(),
      phone: PhoneLayer(screen: screen),
    );
    // Not the bare default (distance 16, the phone filling the frame), but
    // the starter's resting framing, which leaves room at the foot for
    // captions.
    for (final (prop, v) in [
      (Prop.yaw, 0.0),
      (Prop.pitch, 6.0),
      (Prop.distance, 23.5),
      (Prop.targetY, -0.45),
    ]) {
      s.camera.track(prop).set(0, v, ease: DocEase.cinematic);
    }
    _insertScene(s);
    status = 'Added the scene ${s.name}';
  }

  void _insertScene(SceneDoc s) {
    final at = sceneIndex + 1;
    film.scenes.insert(at, s);
    film.joins.insert(
      at - 1 < film.joins.length ? at - 1 : film.joins.length,
      SceneJoin(),
    );
    film.isFilm = true;
    film.tidy();
    _enter(at);
    selected = s.phone.id;
    time.value = Duration.zero;
    _changed(actions: true);
  }

  /// Adds a copy of the scene edited after it, and edits the copy.
  void duplicateScene() {
    _record('Duplicate the scene');
    final copy = SceneDoc.fromJson(
      (jsonDecode(jsonEncode(_scene.toJson())) as Map).cast<String, Object?>(),
    )..name = film.freeName('${_scene.name}-copy');
    // The copy's parts morph with nothing yet.
    for (final p in copy.parts) {
      p.morph = null;
    }
    _insertScene(copy);
    status = 'Duplicated the scene as ${copy.name}';
  }

  /// Takes the scene edited out of the film (a film keeps one at least).
  void removeScene() {
    if (film.scenes.length < 2) return;
    _record('Remove the scene');
    final i = sceneIndex;
    final name = _scene.name;
    film.scenes.removeAt(i);
    film.joins.removeAt(i < film.joins.length ? i : film.joins.length - 1);
    _enter(i.clamp(0, film.scenes.length - 1));
    selected = _scene.phone.id;
    time.value = Duration.zero;
    status = 'Removed the scene $name';
    _changed(actions: true);
  }

  /// Moves the scene edited [by] places along the film (−1 earlier, +1
  /// later). The joins stay between the same places.
  void moveScene(int by) {
    final i = sceneIndex, j = i + by;
    if (j < 0 || j >= film.scenes.length) return;
    _record('Move the scene');
    final s = film.scenes.removeAt(i);
    film.scenes.insert(j, s);
    sceneIndex = j;
    _changed(actions: true);
  }

  /// Renames the scene edited (a name another scene has gets a number).
  void renameScene(String name) {
    final n = name.trim();
    if (n.isEmpty || n == _scene.name) return;
    _record('Rename the scene');
    final old = _scene.name;
    _scene.name = '';
    _scene.name = film.freeName(n);
    status = 'Renamed $old to ${_scene.name}';
    _changed();
  }

  /// Renames the film (its renders are named after it).
  void renameFilm(String name) {
    final n = name.trim();
    if (n.isEmpty || n == film.name) return;
    _record('Rename the film');
    film
      ..name = n
      ..isFilm = true;
    status = 'The film is called $n';
    _changed();
  }

  /// Sets how long the scene edited runs.
  void setSceneLength(double seconds) {
    _record('Scene length');
    _scene.duration = math.max(2 / film.fps, film.snap(seconds));
    if (localT > _scene.duration) time.value = _scene.duration.s;
    _changed();
  }

  /// Sets join [j]: its kind, how long its two scenes overlap, which way a
  /// push goes and how it eases. A cut given a kind with no length takes
  /// 0.8 s.
  void setJoin(
    int j, {
    JoinKind? kind,
    double? length,
    PushWay? way,
    DocEase? ease,
  }) {
    if (j < 0 || j >= film.joins.length) return;
    _record('Join ${j + 1}');
    final join = film.joins[j];
    if (kind != null) {
      join.kind = kind;
      if (kind == JoinKind.cut) {
        join
          ..length = 0
          ..ease = DocEase.smooth;
      } else if (join.length <= 0) {
        join.length = 0.8;
      }
    }
    if (length != null && join.kind != JoinKind.cut) {
      join.length = math.max(1 / film.fps, film.snap(length));
    }
    if (way != null) join.way = way;
    if (ease != null && join.kind != JoinKind.cut) join.ease = ease;
    _changed(actions: true);
  }

  /// Sets what the scene edited stands on; null stands it on the film's.
  void setGround(Backdrop? ground) {
    _record('Scene ground');
    _scene.ground = ground;
    _changed();
  }

  /// Sets the film's ground, under every scene with none of its own, for
  /// the whole film; null for none (the standard ground).
  void setFilmGround(Backdrop? ground) {
    _record('Film ground');
    film.grounds
      ..clear()
      ..addAll([if (ground != null) FilmGround(ground)]);
    film.isFilm = true;
    _changed();
  }

  /// Adds a title on the film level from the playhead, four seconds long,
  /// rising in, and selects it.
  void addTitle([String text = 'A title across the scenes']) {
    _record('Add a title');
    var n = 0;
    while (film.layer('title-$n') != null) {
      n++;
    }
    final from = film.snap(filmT);
    final title = TextLayer(
      id: 'title-$n',
      text: text,
      from: from,
      to: math.min(film.duration, from + 4),
    )..track(Prop.y).set(0, 410);
    title.presets.add(PresetUse.of(Presets.riseIn, from));
    film.titles.add(title);
    film.isFilm = true;
    selected = title.id;
    selectedKey = null;
    selectedPreset = null;
    selectedAction = null;
    _changed();
  }

  /// Sets when title [id] comes on and goes off, on the film's clock; a
  /// drag across a scene boundary carries it into the next scene.
  void setTitleSpan(String id, {double? from, double? to, bool exact = false}) {
    final l = film.layer(id);
    if (l is! TextLayer) return;
    _record('Title span');
    double sn(double v) => exact ? v : film.snap(v);
    final frame = 1 / film.fps;
    final end = l.to.isFinite ? l.to : film.duration;
    if (from != null) l.from = sn(from).clamp(0, end - frame).toDouble();
    if (to != null) {
      l.to = sn(to).clamp(l.from + frame, film.duration).toDouble();
    }
    _changed();
  }

  /// Moves title [id] to come on at [from], keeping its length (its keys
  /// and presets go with it).
  void moveTitle(String id, double from, {bool exact = false}) {
    final l = film.layer(id);
    if (l is! TextLayer) return;
    _record('Move the title');
    final end = l.to.isFinite ? l.to : film.duration;
    final length = end - l.from;
    final at = (exact ? from : film.snap(from))
        .clamp(0, math.max(0, film.duration - length))
        .toDouble();
    final d = at - l.from;
    l.from = at;
    if (l.to.isFinite) l.to = at + length;
    for (final p in l.presets) {
      p.at += d;
    }
    // Its keys go with it; a lone key holds all along, wherever it sits.
    for (final tr in l.tracks.values) {
      if (tr.keys.length < 2) continue;
      for (final k in tr.keys) {
        k.t += d;
      }
    }
    _changed();
  }

  /// Pairs [a] (in scene [join]) with [b] (in the scene after it) to morph
  /// across the join: both take one morph name, the one either had, else
  /// a new one from the part's name.
  void pairMorph(int join, PartLayer a, PartLayer b) {
    _record('Pair a morph');
    unpairQuiet(a);
    unpairQuiet(b);
    final base = (a.name.isNotEmpty ? a.name : a.type)
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final taken = {
      for (final s in film.scenes)
        for (final p in s.parts) ?p.morph,
    };
    var name = base.isEmpty ? 'morph' : base;
    var n = 2;
    while (taken.contains(name)) {
      name = '$base-${n++}';
    }
    a.morph = name;
    b.morph = name;
    film.isFilm = true;
    status = '${a.name} morphs into ${b.name} across join ${join + 1}';
    _changed(actions: true);
  }

  /// Takes [p] out of its morph, and its partners with it.
  void unpair(PartLayer p) {
    _record('Unpair a morph');
    unpairQuiet(p);
    _changed(actions: true);
  }

  /// [unpair] with no undo step of its own.
  void unpairQuiet(PartLayer p) {
    final m = p.morph;
    if (m == null) return;
    for (final pair in film.morphs) {
      if (pair.from == p || pair.to == p) {
        pair.from.morph = null;
        pair.to.morph = null;
      }
    }
    p.morph = null;
  }

  /// The morphs part [p] of the scene edited is in: across the join into
  /// this scene and the join out of it.
  List<MorphPair> morphsOf(PartLayer p) => [
    for (final m in film.morphs)
      if (m.from == p || m.to == p) m,
  ];

  /// Adds a phone showing [screen] in front of the scene's others, and
  /// selects it.
  void addPhone(String screen) {
    _record('Add a phone');
    final p = PhoneLayer(screen: screen, id: _scene.nextPhoneId());
    _scene.phones.add(p);
    selected = p.id;
    _changed(actions: true);
  }

  // ── Export (step 6) ──────────────────────────────────────────────────

  /// The shape the viewport shows the film in, its nudges applied; null is
  /// the film's own frame.
  ExportAspect? preview;

  /// Opens the export dialog (the studio sets it).
  VoidCallback? openExport;

  /// Shows the film in shape [a] (null: its own frame).
  void previewIn(ExportAspect? a) {
    preview = a;
    edits.ping();
    notifyListeners();
  }

  /// The export's shape [a], or null when the export has none.
  ExportFormat? formatOf(ExportAspect a) {
    for (final f in film.export.formats) {
      if (f.aspect == a) return f;
    }
    return null;
  }

  /// The shape the viewport shows now, as the export holds it (a shape
  /// not in the export yet is shown as it would be, with no nudges).
  ExportFormat? get previewFormat {
    final a = preview;
    if (a == null) return null;
    return formatOf(a) ?? ExportFormat(a);
  }

  /// Changes the film's export by [change]: one undo step, [label].
  void editExport(String label, void Function(ExportDoc e) change) {
    _record(label);
    change(film.export);
    _changed();
  }

  /// Adds shape [a] to the export, or takes it out (and its nudges).
  void toggleShape(ExportAspect a) => editExport('Export shape', (e) {
    final had = formatOf(a);
    if (had != null) {
      e.formats.remove(had);
    } else {
      e.formats
        ..add(ExportFormat(a))
        ..sort((x, y) => x.aspect.index.compareTo(y.aspect.index));
    }
  });

  /// Nudges scene [scene]'s framing in shape [a] (adding the shape to the
  /// export if it is not there): [x] and [y] in the frame's points, sized
  /// by [scale]. All three at their rest take the nudge away.
  void nudge(ExportAspect a, String scene, double x, double y, double scale) =>
      editExport('Nudge framing', (e) {
        var f = formatOf(a);
        if (f == null) {
          f = ExportFormat(a);
          e.formats
            ..add(f)
            ..sort((p, q) => p.aspect.index.compareTo(q.aspect.index));
        }
        f.nudges.removeWhere((n) => n.scene == scene);
        if (x != 0 || y != 0 || scale != 1) {
          f.nudges.add(FrameNudge(scene, x: x, y: y, scale: scale));
          final order = {
            for (var i = 0; i < film.scenes.length; i++) film.scenes[i].name: i,
          };
          f.nudges.sort(
            (p, q) => (order[p.scene] ?? 1 << 20).compareTo(
              order[q.scene] ?? 1 << 20,
            ),
          );
        }
      });

  /// The nudge of scene [scene] in shape [a], or null.
  FrameNudge? nudgeOf(ExportAspect a, String scene) {
    for (final n in formatOf(a)?.nudges ?? const <FrameNudge>[]) {
      if (n.scene == scene) return n;
    }
    return null;
  }

  /// The export's output of kind [k] (and [codec], for a see-through
  /// film), or null.
  ExportOutput? outputOf(OutputKind k, {AlphaCodec? codec}) {
    for (final o in film.export.outputs) {
      if (o.kind == k && (codec == null || o.codec == codec)) return o;
    }
    return null;
  }

  /// Puts an output in the export, or takes it out.
  void toggleOutput(OutputKind k, {AlphaCodec codec = AlphaCodec.prores}) =>
      editExport('Export output', (e) {
        final had = outputOf(k, codec: k == OutputKind.alpha ? codec : null);
        if (had != null) {
          e.outputs.remove(had);
          return;
        }
        e.outputs.add(switch (k) {
          OutputKind.film => ExportOutput.film(),
          OutputKind.clips => ExportOutput.clips(),
          OutputKind.alpha => ExportOutput.alpha(codec),
          OutputKind.layers => ExportOutput.layers(ExportLayer.values),
        });
        e.outputs.sort((a, b) => a.kind.index.compareTo(b.kind.index));
      });

  /// Replaces the export's output [old] with [now], in its place.
  void replaceOutput(ExportOutput old, ExportOutput now, String label) =>
      editExport(label, (e) {
        final i = e.outputs.indexOf(old);
        if (i >= 0) e.outputs[i] = now;
      });

  /// Sets the export's quality.
  void setExportQuality(ExportQuality q) =>
      editExport('Export quality', (e) => e.quality = q);

  // ── Sound (step 5) ───────────────────────────────────────────────────

  /// An edit to the film's sound or a scene's, called [label]: one undo
  /// step (a drag between [beginEdit] and [endEdit] is one), then the
  /// script and the stage follow. The sound panels (sound_edit.dart) make
  /// every change through this.
  void editSound(String label, void Function() change) {
    _record(label);
    change();
    _changed();
  }

  // ── Undo and redo ────────────────────────────────────────────────────

  final _undo = <_Snapshot>[];
  final _redo = <_Snapshot>[];
  final _sinceEdit = Stopwatch();
  String? _lastLabel;
  int _gesture = 0;
  bool _gestureRecorded = false;

  /// How many steps can be undone.
  int get undoDepth => _undo.length;

  /// Whether there is an edit to undo, and to redo.
  bool get canUndo => _undo.isNotEmpty;

  /// Whether there is an undone edit to redo.
  bool get canRedo => _redo.isNotEmpty;

  /// What Undo would take back.
  String? get undoLabel => _undo.isEmpty ? null : _undo.last.label;

  /// What Redo would do again.
  String? get redoLabel => _redo.isEmpty ? null : _redo.last.label;

  /// Notes the scene as it is, before an edit called [label]: one undo
  /// step. Inside a gesture ([beginEdit] … [endEdit]) only its first edit
  /// is noted; outside one, a run of the same edit in quick succession (a
  /// number dragged, a key slid along the timeline) is one step.
  void _record(String label, {String? change}) {
    if (change != null) {
      // A change with an id (one Claude made for a note) is always a step
      // of its own, never folded into the edit before it.
      _sinceEdit.reset();
      _lastLabel = null;
      _undo.add(_Snapshot(film.encode(), label, change));
      if (_undo.length > 200) _undo.removeAt(0);
      _redo.clear();
      return;
    }
    if (_gesture > 0) {
      if (_gestureRecorded) return;
      _gestureRecorded = true;
    } else {
      final quick =
          _sinceEdit.isRunning && _sinceEdit.elapsedMilliseconds < 700;
      _sinceEdit
        ..reset()
        ..start();
      if (quick && label == _lastLabel && _undo.isNotEmpty) return;
    }
    _lastLabel = label;
    _undo.add(_Snapshot(film.encode(), label));
    if (_undo.length > 200) _undo.removeAt(0);
    _redo.clear();
  }

  /// The id of the change Undo would take back, if it has one.
  String? get undoChange => _undo.isEmpty ? null : _undo.last.change;

  /// The id of the change Redo would make again, if it has one.
  String? get redoChange => _redo.isEmpty ? null : _redo.last.change;

  /// Where the change called [id] stands in the history: in the scene (it
  /// can be undone), undone (it can be redone), or neither (the history
  /// was cleared by reading the file again, or it fell off the end).
  ChangeState changeState(String id) {
    if (_undo.any((s) => s.change == id)) return ChangeState.applied;
    if (_redo.any((s) => s.change == id)) return ChangeState.undone;
    return ChangeState.kept;
  }

  /// Makes the script [text] the scene, as one undo step called [label]
  /// with the id [change]: read with the parser first, and refused (the
  /// scene and the script untouched) when it has an error, cannot be read
  /// into a film, or changes nothing. The script is then written in its
  /// one way (keeping its notes), and the lines that changed light up.
  /// [prepare], when given, sees the film read from [text] before it is
  /// taken, and may refuse it (its message) or add to it (a note's reply,
  /// written in the same step). What came of it: an error, else the lines
  /// (from 0) that changed and what each points at.
  ({String? error, Set<int> lines, List<ScriptTarget> targets})
  applyScriptChange(
    String text, {
    required String label,
    required String change,
    String? Function(FilmDoc next)? prepare,
  }) {
    const none = <int>{};
    final ScriptDoc doc;
    try {
      doc = parseScript(text);
    } on Object catch (e) {
      // The parser should report every mistake; a crash is refused too.
      return (
        error: 'the script would not read ($e)',
        lines: none,
        targets: const <ScriptTarget>[],
      );
    }
    final root = doc.root;
    if (!doc.ok || root == null) {
      final e = doc.errors.firstOrNull;
      return (
        error: e == null
            ? 'the script would not read'
            : 'the script would not read (${doc.where(e.span.start)}: '
                  '${e.message})',
        lines: none,
        targets: const [],
      );
    }
    final FilmDoc next;
    try {
      next = filmFromLines(root);
    } on Object catch (e) {
      return (
        error: 'the script would not make a film ($e)',
        lines: none,
        targets: const [],
      );
    }
    if (next.encode() == film.encode()) {
      return (
        error: 'the edits change nothing in the scene',
        lines: none,
        targets: const [],
      );
    }
    final refused = prepare?.call(next);
    if (refused != null) {
      return (error: refused, lines: none, targets: const []);
    }
    final old = scriptText;
    _record(label, change: change);
    final before = _actionsSig();
    film.assign(next);
    _keepPlace();
    _setScript(mergeNotes(text, film.toScript()).text);
    litLines = changedLines(old, scriptText);
    scriptStamp
      ..reset()
      ..start();
    scriptVersion.value++;
    selectedKey = null;
    selectedKeys.clear();
    selectedPreset = null;
    selectedAction = null;
    dirty = true;
    status = label;
    edits.ping();
    notifyListeners();
    if (_actionsSig() != before) onSettle?.call(localT);
    return (
      error: null,
      lines: litLines,
      targets: [
        for (final i in litLines)
          if (i < script.lines.length && script.lines[i]?.target != null)
            script.lines[i]!.target!,
      ],
    );
  }

  /// A drag on the viewport begins: every edit until [endEdit] is one undo
  /// step.
  void beginEdit() {
    if (_gesture++ == 0) _gestureRecorded = false;
  }

  /// The drag is over. A drag that changed nothing leaves no step.
  void endEdit() {
    if (_gesture == 0) return;
    if (--_gesture > 0) return;
    if (_gestureRecorded &&
        _undo.isNotEmpty &&
        _undo.last.json == film.encode()) {
      _undo.removeLast();
    }
    _lastLabel = null;
  }

  /// Takes back the last edit.
  void undo() {
    if (_undo.isEmpty) return;
    final s = _undo.removeLast();
    _redo.add(_Snapshot(film.encode(), s.label, s.change));
    _restore(s.json);
    status = 'Undid: ${s.label}';
    notifyListeners();
  }

  /// Does the last undone edit again.
  void redo() {
    if (_redo.isEmpty) return;
    final s = _redo.removeLast();
    _undo.add(_Snapshot(film.encode(), s.label, s.change));
    _restore(s.json);
    status = 'Redid: ${s.label}';
    notifyListeners();
  }

  /// Notes are a conversation about the film, not a part of it: they are
  /// not undo steps ([notesChanged]), and undo and redo leave them as they
  /// are now (a reply saying what Claude did stays after its change is
  /// undone, and the note shows it undone).
  void notesChanged() {
    dirty = true;
    syncScriptFromScene(light: false);
    notifyListeners();
  }

  void _restore(String json) {
    final before = _actionsSig();
    final filmNotes = [...film.notes];
    final sceneNotes = {
      for (final s in film.scenes) s.name: [...s.notes],
    };
    film.assign(
      FilmDoc.fromJson((jsonDecode(json) as Map).cast<String, Object?>()),
    );
    film.notes
      ..clear()
      ..addAll(filmNotes);
    for (final s in film.scenes) {
      final kept = sceneNotes[s.name];
      if (kept == null) continue;
      s.notes
        ..clear()
        ..addAll(kept);
    }
    _keepPlace();
    syncScriptFromScene();
    selectedKey = null;
    selectedKeys.clear();
    selectedPreset = null;
    selectedAction = null;
    _lastLabel = null;
    dirty = true;
    edits.ping();
    notifyListeners();
    // What the app was told may have changed: show the moment exactly.
    if (_actionsSig() != before) onSettle?.call(localT);
  }

  String _actionsSig() => jsonEncode([
    sceneIndex,
    for (final s in film.scenes)
      for (final l in s.layers) [l.id, for (final a in l.actions) a.toJson()],
  ]);

  // ── The view camera ──────────────────────────────────────────────────

  /// A camera to look at the scene through that is not the shot's: null
  /// looks through the shot's camera. Orbiting the viewport moves it; the
  /// render never sees it.
  final view = ValueNotifier<CameraPose?>(null);

  /// The shot's camera at the playhead.
  CameraPose get shotCamera => cameraAt(_scene, localT);

  /// What the viewport looks through now.
  CameraPose get viewing => view.value ?? shotCamera;

  /// Turns the view camera [yaw] degrees about the vertical and tilts it
  /// [pitch] degrees, starting from the shot's camera if it was on it.
  void orbitView(double yaw, double pitch) {
    final v = viewing;
    view.value = _pose(
      v,
      yaw: v.yaw + yaw,
      pitch: (v.pitch + pitch).clamp(-89.0, 89.0).toDouble(),
    );
    notifyListeners();
  }

  /// Moves the view camera [factor] times as far away.
  void zoomView(double factor) {
    final v = viewing;
    view.value = _pose(
      v,
      distance: (v.distance * factor).clamp(4.0, 120.0).toDouble(),
    );
    notifyListeners();
  }

  /// Looks from straight in front, the right side or above (the view
  /// camera, as far away as the shot's).
  void viewFrom(String side) {
    final v = viewing;
    final (yaw, pitch) = switch (side) {
      'side' => (90.0, 0.0),
      'top' => (0.0, 80.0),
      _ => (0.0, 0.0),
    };
    view.value = _pose(v, yaw: yaw, pitch: pitch);
    notifyListeners();
  }

  /// Back to looking through the shot's camera.
  void backToShot() {
    view.value = null;
    notifyListeners();
  }

  /// Keys the shot's camera to what the view camera shows, at the
  /// playhead, and looks through the shot's camera again.
  void keyShotToView() {
    final v = view.value;
    if (v == null) return;
    _record('Key the camera to the view');
    final c = _scene.camera;
    for (final (p, value) in [
      (Prop.yaw, v.yaw),
      (Prop.pitch, v.pitch),
      (Prop.distance, v.distance),
      (Prop.fov, v.fov),
      (Prop.targetX, v.targetX),
      (Prop.targetY, v.targetY),
    ]) {
      c.track(p).set(localT, value, tolerance: _half);
    }
    view.value = null;
    _changed();
  }

  static CameraPose _pose(
    CameraPose v, {
    double? yaw,
    double? pitch,
    double? distance,
  }) => CameraPose(
    yaw: yaw ?? v.yaw,
    pitch: pitch ?? v.pitch,
    distance: distance ?? v.distance,
    fov: v.fov,
    targetX: v.targetX,
    targetY: v.targetY,
  );

  // ── Onion skin and detaching ─────────────────────────────────────────

  /// Whether the selected part shows faint copies of itself along its
  /// path.
  bool onion = false;

  /// Shows or hides the onion skin.
  void toggleOnion() {
    onion = !onion;
    notifyListeners();
  }

  /// Whether a click on the screen picks a widget to detach.
  bool detaching = false;

  /// Starts or stops picking a widget to detach.
  void toggleDetach() {
    detaching = !detaching;
    notifyListeners();
  }

  /// Detaches the [index]th widget of type [type] from the screen as a new
  /// part: it lifts at the playhead, from a first path key where it sat,
  /// and leaves what its [kind] leaves. The part is selected.
  PartLayer detach(
    String type, {
    int index = 0,
    PartKind? kind,
    String phone = 'phone',
  }) {
    _record('Detach $type');
    var n = 0;
    while (_scene.layer('part-$n') != null) {
      n++;
    }
    final at = snap(localT);
    final part = PartLayer(
      id: 'part-$n',
      type: type,
      phone: phone,
      index: index,
      partKind: kind,
      lift: at,
      path: [PathKey(at, vm.Vector3.zero())],
    );
    _scene.addPart(part);
    detaching = false;
    selected = part.id;
    selectedKey = null;
    selectedPreset = null;
    selectedAction = null;
    status = 'Detached $type: it lifts at ${at.toStringAsFixed(2)} s';
    _changed();
    return part;
  }

  // ── Direct manipulation (the viewport's handles) ─────────────────────

  /// [l]'s own position at [at] (before presets), in points.
  vm.Vector3 positionOf(DocLayer l, [double? at]) {
    final when = at ?? t;
    if (l is PartLayer) return l.positionAt(when);
    return vm.Vector3(
      l.baseAt(Prop.x, when),
      l.baseAt(Prop.y, when),
      l.baseAt(Prop.z, when),
    );
  }

  /// Puts [l] at [p] at the playhead: the key there moves, or one is made.
  void placeAt(DocLayer l, vm.Vector3 p) {
    _record('Move ${l.name}');
    if (l is PartLayer) {
      var k = l.pathKeyAt(t, tolerance: _half);
      if (k == null) {
        k = PathKey(snap(t), p.clone());
        l.path
          ..add(k)
          ..sort((a, b) => a.t.compareTo(b.t));
      } else {
        k.at = p.clone();
      }
    } else {
      for (final (prop, v) in [(Prop.x, p.x), (Prop.y, p.y), (Prop.z, p.z)]) {
        if (!l.props.contains(prop)) continue;
        if (!l.animates(prop) && v == prop.identity) continue;
        l.track(prop).set(t, v, tolerance: _half);
      }
    }
    _changed();
  }

  /// Moves path key [k] of [l] to [at] (its time stays).
  void movePathKey(PartLayer l, PathKey k, vm.Vector3 at) {
    _record('Move a key of ${l.name}');
    k.at = at.clone();
    _changed();
  }

  /// Bends [l]'s path at key [i]: the handle out of it ([out]) or into it
  /// becomes [handle] (relative to the key). A middle key's handles move
  /// together, mirrored, so the path stays smooth through it, unless
  /// [split] (Alt) sets the two sides apart; the first key has only its
  /// handle out and the last only its handle in.
  void bend(
    PartLayer l,
    int i, {
    required bool out,
    required vm.Vector3 handle,
    bool split = false,
  }) {
    _record('Bend the path of ${l.name}');
    final k = l.path[i];
    final first = i == 0, last = i == l.path.length - 1;
    if (split && k.handle != null) {
      k
        ..inHandle = -k.handle!
        ..outHandle = k.handle!.clone()
        ..handle = null;
    }
    final smooth =
        k.handle != null ||
        (!split &&
            !first &&
            !last &&
            k.inHandle == null &&
            k.outHandle == null);
    if (smooth) {
      k.handle = out ? handle.clone() : -handle;
    } else if (out) {
      k.outHandle = handle.clone();
    } else {
      k.inHandle = handle.clone();
    }
    _changed();
  }

  /// Sets [l]'s turn about [axis] (0 x, 1 y, 2 z) to [degrees] at the
  /// playhead.
  void turnTo(DocLayer l, int axis, double degrees) {
    final prop = const [Prop.rotateX, Prop.rotateY, Prop.rotateZ][axis];
    _record('Turn ${l.name}');
    l.track(prop).set(t, degrees, tolerance: _half);
    _changed();
  }

  /// Sets [l]'s size to [scale] (1 as drawn) at the playhead.
  void scaleTo(DocLayer l, double scale) {
    _record('Size ${l.name}');
    l.track(Prop.scale).set(t, math.max(0.05, scale), tolerance: _half);
    _changed();
  }

  // ── The viewport's zoom ──────────────────────────────────────────────

  /// How far the viewport is zoomed: 1 fits the frame in it.
  double zoom = 1;

  /// How far the zoomed frame is moved from the middle, in the viewport's
  /// points.
  Offset pan = Offset.zero;

  /// Zooms the viewport to [z] (fit times [z]), keeping the point [at]
  /// (viewport points, from its middle) where it is.
  void zoomViewport(double z, {Offset at = Offset.zero}) {
    final next = z.clamp(1.0, 8.0).toDouble();
    if (next == 1) {
      zoom = 1;
      pan = Offset.zero;
    } else {
      // The point under [at] stays under it.
      pan = at - (at - pan) * (next / zoom);
      zoom = next;
    }
    notifyListeners();
  }

  /// Moves the zoomed frame by [by] viewport points (only while zoomed).
  void panViewport(Offset by) {
    if (zoom <= 1) return;
    pan += by;
    notifyListeners();
  }

  /// Back to the whole frame fitted in the viewport.
  void fitViewport() => zoomViewport(1);

  // ── Files ────────────────────────────────────────────────────────────

  /// Writes the scene to [path]. A script is written from the scene, in
  /// its one way, keeping its notes; while the script has an error, its
  /// text is saved as typed (the file is the project), and the status
  /// says so.
  void save() {
    final name = File(path).uri.pathSegments.last;
    if (SceneDoc.isScript(path)) {
      if (!script.ok) {
        File(path).writeAsStringSync(scriptText);
        final e = script.errors.first;
        status =
            'Saved $name with a problem at ${script.where(e.span.start)}: '
            '${e.message}';
      } else {
        syncScriptFromScene(light: false);
        File(path).writeAsStringSync(scriptText);
        status = 'Saved $name';
      }
    } else {
      film.save(path);
      status = 'Saved $name';
    }
    _savedStamp = _stamp();
    dirty = false;
    notifyListeners();
  }

  /// Reads the scene from [path] again, keeping the playhead and the
  /// selection where they still exist. A script with an error is shown in
  /// the Script pane with its problems, and the scene stays as it was.
  void reload() {
    final name = File(path).uri.pathSegments.last;
    final FilmDoc next;
    final text = _fileScript();
    try {
      next = FilmDoc.load(path);
    } on ScriptException catch (e) {
      if (text != null) {
        _setScript(text);
        litLines = {};
        scriptVersion.value++;
      }
      _savedStamp = _stamp();
      status = '$name has a problem: ${'$e'.replaceFirst('$path ', '')}';
      notifyListeners();
      return;
    }
    film = next;
    _undo.clear();
    _redo.clear();
    view.value = null;
    _keepPlace();
    selectedKey = null;
    selectedKeys.clear();
    selectedPreset = null;
    selectedAction = null;
    dirty = false;
    _setScript(text ?? film.toScript());
    litLines = {};
    scriptVersion.value++;
    _savedStamp = _stamp();
    status = 'Read $name';
    notifyListeners();
    onReloaded?.call();
  }

  DateTime? _savedStamp;

  DateTime? _stamp() {
    final f = File(path);
    return f.existsSync() ? f.lastModifiedSync() : null;
  }

  /// Looks whether the file changed on disk (written by hand, or by
  /// Claude): read again when nothing here is unsaved, else say so. The
  /// window calls this every second. Whether it read the file.
  bool checkFile() {
    final now = _stamp();
    _savedStamp ??= now;
    if (now == null || now == _savedStamp) return false;
    final name = File(path).uri.pathSegments.last;
    if (dirty) {
      _savedStamp = now;
      status = '$name changed on disk: Read again to take it';
      notifyListeners();
      return false;
    }
    reload();
    status = '$name changed on disk, read again';
    notifyListeners();
    return true;
  }
}

/// Where a change with an id stands in the editor's history.
enum ChangeState {
  /// In the scene: Undo takes it back.
  applied,

  /// Undone: Redo makes it again.
  undone,

  /// Neither: kept in the scene, out of the history (the file was read
  /// again).
  kept,
}

/// The scene as it was before an edit, with the edit's label and, for a
/// change made for a note, its id.
class _Snapshot {
  _Snapshot(this.json, this.label, [this.change]);
  final String json;
  final String label;
  final String? change;
}
