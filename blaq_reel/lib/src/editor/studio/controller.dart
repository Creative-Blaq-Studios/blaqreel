// The editor's state: the scene being edited, the playhead, what is
// selected, and every edit the panels make. The panels only read it and
// call it; the window acts on what it announces (a moment to show
// exactly, the scene saved or read again).
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../../doc/action.dart';
import '../../doc/ease.dart';
import '../../doc/evaluate.dart';
import '../../doc/layers.dart';
import '../../doc/leave.dart';
import '../../doc/path.dart';
import '../../doc/preset.dart';
import '../../doc/prop.dart';
import '../../doc/scene.dart';
import '../../doc/track.dart';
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
  /// Editing [scene], saved at [path].
  EditorController({required this.path, required SceneDoc scene})
    : _scene = scene {
    selected = scene.parts.isNotEmpty ? scene.parts.first.id : scene.phone.id;
  }

  /// Where the scene is saved.
  final String path;

  /// The scene.
  SceneDoc get scene => _scene;
  SceneDoc _scene;

  /// The playhead.
  final time = ValueNotifier<Duration>(Duration.zero);

  /// Told whenever the scene itself changes (not the selection): the
  /// stage draws again.
  final edits = EditSignal();

  /// The playhead, in seconds.
  double get t => secondsOf(time.value);

  /// The selected layer's id.
  late String selected;

  /// The selected keyframe, if one was picked on the timeline.
  KeyRef? selectedKey;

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
  DocLayer get layer => _scene.layer(selected) ?? _scene.phone;

  /// The frame nearest [t], in seconds, inside the scene.
  double snap(double t) => _scene.snap(t.clamp(0, _scene.duration).toDouble());

  void _changed({bool actions = false}) {
    dirty = true;
    edits.ping();
    notifyListeners();
    if (actions) onSettle?.call(t);
  }

  // ── Selection and time ───────────────────────────────────────────────

  /// Tells the panels something changed that they show.
  void refresh() => notifyListeners();

  /// Selects layer [id].
  void select(String id) {
    if (selected == id) return;
    selected = id;
    selectedKey = null;
    selectedPreset = null;
    selectedAction = null;
    notifyListeners();
  }

  /// Moves the playhead to [t] (snapped to a frame).
  void scrub(double t) {
    final s = snap(t);
    time.value = s.s;
    notifyListeners();
  }

  /// The playhead let go at [t]: it moves there and the app is replayed so
  /// what shows is that frame exactly.
  void settle([double? at]) {
    if (at != null) scrub(at);
    onSettle?.call(t);
  }

  /// Plays from the playhead, or stops.
  void togglePlay() => onPlay?.call(!playing);

  /// Picks key [ref] and moves the playhead to it.
  void pickKey(KeyRef ref) {
    select(ref.layer);
    selectedKey = ref;
    selectedPreset = null;
    selectedAction = null;
    scrub(ref.t);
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

  double get _half => 0.5 / _scene.fps;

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

  /// Takes away the selected keyframe.
  void deleteSelectedKey() {
    final ref = selectedKey;
    if (ref == null) return;
    final l = _scene.layer(ref.layer);
    if (l == null) return;
    _record('Delete key');
    _removeKeys(l, ref.group, ref.t);
    selectedKey = null;
    _changed();
  }

  /// Moves key [ref] (every key it names) to [to] seconds, snapped to a
  /// frame and kept clear of the keys either side of it on the same row.
  KeyRef moveKey(KeyRef ref, double to) {
    _record('Move key in time');
    final l = _scene.layer(ref.layer)!;
    var target = snap(to);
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
    final l = _scene.layer(ref.layer)!;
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
    final l = _scene.layer(ref.layer)!;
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
    final at = t
        .clamp(0, (_scene.duration - 0.1).clamp(0, _scene.duration))
        .toDouble();
    l.presets.add(PresetUse.of(def, at));
    selectedPreset = l.presets.length - 1;
    selectedAction = null;
    selectedKey = null;
    status = '${def.name} on ${l.name} at ${at.toStringAsFixed(2)} s';
    _changed();
  }

  /// Moves preset [i] on [layerId] to start at [at].
  void movePreset(String layerId, int i, double at) {
    _record('Move preset');
    final p = _scene.layer(layerId)!.presets[i];
    p.at = snap(at).clamp(0, _scene.duration - 1 / _scene.fps).toDouble();
    _changed();
  }

  /// Sets preset [i]'s length on [layerId].
  void trimPreset(String layerId, int i, double length) {
    _record('Stretch preset');
    final p = _scene.layer(layerId)!.presets[i];
    p.length = (snap(p.at + length) - p.at)
        .clamp(2 / _scene.fps, _scene.duration)
        .toDouble();
    _changed();
  }

  /// Takes preset [i] off [layerId].
  void removePreset(String layerId, int i) {
    _record('Remove preset');
    _scene.layer(layerId)!.presets.removeAt(i);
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
  void moveAction(String layerId, int i, double at) {
    _record('Move clip');
    final a = _scene.layer(layerId)!.actions[i];
    a.at = snap(at).clamp(0, _scene.duration - a.length).toDouble();
    _changed();
  }

  /// Trims action [i] on [layerId] to run from [at] for [length].
  void trimAction(String layerId, int i, {double? at, double? length}) {
    _record('Trim clip');
    final a = _scene.layer(layerId)!.actions[i];
    final end = a.end;
    if (at != null) {
      a.at = snap(at).clamp(0, end - 2 / _scene.fps).toDouble();
      a.length = end - a.at;
    }
    if (length != null) {
      a.length = (snap(a.at + length) - a.at)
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
    _scene.layer(layerId)!.actions[i].text = text;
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
        length: kind == ActionKind.tap ? 0.15 : 1.2,
        text: kind == ActionKind.type ? 'Words to type' : '',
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

  /// Sets what the rest of the screen does while parts are lifted.
  void setFocus(ScreenFocus focus) {
    _record('Rest of the screen');
    _scene.phone.focus = focus;
    _changed();
  }

  /// Shows or hides layer [id].
  void toggleVisible(String id) {
    final l = _scene.layer(id);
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
  void _record(String label) {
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
    _undo.add(_Snapshot(_scene.encode(), label));
    if (_undo.length > 200) _undo.removeAt(0);
    _redo.clear();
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
        _undo.last.json == _scene.encode()) {
      _undo.removeLast();
    }
    _lastLabel = null;
  }

  /// Takes back the last edit.
  void undo() {
    if (_undo.isEmpty) return;
    final s = _undo.removeLast();
    _redo.add(_Snapshot(_scene.encode(), s.label));
    _restore(s.json);
    status = 'Undid: ${s.label}';
    notifyListeners();
  }

  /// Does the last undone edit again.
  void redo() {
    if (_redo.isEmpty) return;
    final s = _redo.removeLast();
    _undo.add(_Snapshot(_scene.encode(), s.label));
    _restore(s.json);
    status = 'Redid: ${s.label}';
    notifyListeners();
  }

  void _restore(String json) {
    final before = _actionsSig();
    _scene.assign(
      SceneDoc.fromJson((jsonDecode(json) as Map).cast<String, Object?>()),
    );
    if (_scene.layer(selected) == null) selected = _scene.phone.id;
    selectedKey = null;
    selectedPreset = null;
    selectedAction = null;
    _lastLabel = null;
    dirty = true;
    edits.ping();
    notifyListeners();
    // What the app was told may have changed: show the moment exactly.
    if (_actionsSig() != before) onSettle?.call(t);
  }

  String _actionsSig() => jsonEncode([
    for (final l in _scene.layers)
      [l.id, for (final a in l.actions) a.toJson()],
  ]);

  // ── The view camera ──────────────────────────────────────────────────

  /// A camera to look at the scene through that is not the shot's: null
  /// looks through the shot's camera. Orbiting the viewport moves it; the
  /// render never sees it.
  final view = ValueNotifier<CameraPose?>(null);

  /// The shot's camera at the playhead.
  CameraPose get shotCamera => cameraAt(_scene, t);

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
      c.track(p).set(t, value, tolerance: _half);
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
  PartLayer detach(String type, {int index = 0, PartKind? kind}) {
    _record('Detach $type');
    var n = 0;
    while (_scene.layer('part-$n') != null) {
      n++;
    }
    final at = snap(t);
    final part = PartLayer(
      id: 'part-$n',
      type: type,
      index: index,
      partKind: kind,
      lift: at,
      path: [PathKey(at, vm.Vector3.zero())],
    );
    _scene.parts.add(part);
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

  // ── Files ────────────────────────────────────────────────────────────

  /// Writes the scene to [path].
  void save() {
    _scene.save(path);
    dirty = false;
    status = 'Saved ${File(path).uri.pathSegments.last}';
    notifyListeners();
  }

  /// Reads the scene from [path] again, keeping the playhead and the
  /// selection where they still exist.
  void reload() {
    _scene = SceneDoc.load(path);
    _undo.clear();
    _redo.clear();
    view.value = null;
    if (_scene.layer(selected) == null) selected = _scene.phone.id;
    selectedKey = null;
    selectedPreset = null;
    selectedAction = null;
    dirty = false;
    status = 'Read ${File(path).uri.pathSegments.last}';
    notifyListeners();
    onReloaded?.call();
  }
}

/// The scene as it was before an edit.
class _Snapshot {
  _Snapshot(this.json, this.label);
  final String json;
  final String label;
}
