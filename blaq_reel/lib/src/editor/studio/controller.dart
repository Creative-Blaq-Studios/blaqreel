// The editor's state: the scene being edited, the playhead, what is
// selected, and every edit the panels make. The panels only read it and
// call it; the window acts on what it announces (a moment to show
// exactly, the scene saved or read again).
import 'dart:io';

import 'package:flutter/foundation.dart';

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
    _removeKeys(l, ref.group, ref.t);
    selectedKey = null;
    _changed();
  }

  /// Moves key [ref] (every key it names) to [to] seconds, snapped to a
  /// frame and kept clear of the keys either side of it on the same row.
  KeyRef moveKey(KeyRef ref, double to) {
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
    final p = _scene.layer(layerId)!.presets[i];
    p.at = snap(at).clamp(0, _scene.duration - 1 / _scene.fps).toDouble();
    _changed();
  }

  /// Sets preset [i]'s length on [layerId].
  void trimPreset(String layerId, int i, double length) {
    final p = _scene.layer(layerId)!.presets[i];
    p.length = (snap(p.at + length) - p.at)
        .clamp(2 / _scene.fps, _scene.duration)
        .toDouble();
    _changed();
  }

  /// Takes preset [i] off [layerId].
  void removePreset(String layerId, int i) {
    _scene.layer(layerId)!.presets.removeAt(i);
    selectedPreset = null;
    _changed();
  }

  /// Sets a key of a dropped preset (opened up to edit).
  void setPresetKey(DocKey key, {double? value, double? t, DocEase? ease}) {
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
    final a = _scene.layer(layerId)!.actions[i];
    a.at = snap(at).clamp(0, _scene.duration - a.length).toDouble();
    _changed();
  }

  /// Trims action [i] on [layerId] to run from [at] for [length].
  void trimAction(String layerId, int i, {double? at, double? length}) {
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
    _scene.layer(layerId)!.actions[i].text = text;
    _changed(actions: true);
  }

  /// Adds an action of [kind] to the selected layer at the playhead.
  void addAction(ActionKind kind) {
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
    l.leave = leave;
    _changed();
  }

  /// Sets when the selected part lifts.
  void setLift(double t) {
    final l = layer;
    if (l is! PartLayer) return;
    l.lift = snap(t);
    _changed();
  }

  /// Sets what the rest of the screen does while parts are lifted.
  void setFocus(ScreenFocus focus) {
    _scene.phone.focus = focus;
    _changed();
  }

  /// Shows or hides layer [id].
  void toggleVisible(String id) {
    final l = _scene.layer(id);
    if (l == null) return;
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
    l.text = text;
    l.name = '“$text”';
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
