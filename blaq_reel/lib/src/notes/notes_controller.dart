// Notes in the editor (decision Q10: Where A · Changes A): pin a note on a
// layer, drag a box round a region, or mark a moment, type what you want,
// and Claude edits the script behind it while you watch. The change lands
// at once as one undo step with an id, the note's thread says what Claude
// did, and Undo (in the top bar, or on the note) takes it back. Notes are
// kept in the scene (`note` blocks in the `.reel`), can be resolved and
// reopened. If Claude cannot be reached or its change does not read, the
// note keeps an error message and nothing changes.
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Rect;

import '../doc/evaluate.dart';
import '../doc/film.dart';
import '../doc/layers.dart';
import '../doc/color.dart';
import '../editor/studio/controller.dart';
import '../script/numbers.dart';
import '../script/tree.dart';
import '../shot/shot_stage.dart' show DetachCandidate;
import 'claude_prompt.dart';
import 'claude_runner.dart';
import 'script_edits.dart';

/// A tool for pinning a note.
enum NoteTool {
  /// None: the viewport edits as usual.
  none('', ''),

  /// Click a layer on the canvas to pin a note to it.
  pin('Pin on layer', 'Click a layer on the canvas to pin a note to it'),

  /// Drag a box round part of the frame.
  box('Box a region', 'Drag a box round part of the frame'),

  /// The moment at the playhead.
  moment('Mark a moment', 'Marks the moment at the playhead');

  const NoteTool(this.label, this.hint);

  /// Its button.
  final String label;

  /// What it does.
  final String hint;
}

/// Which note: the film's (scene -1) or a scene's, by id.
@immutable
class NoteRef {
  /// A reference.
  const NoteRef(this.scene, this.id);

  /// The scene (from 0), or -1 for the film level.
  final int scene;

  /// The note's id.
  final String id;

  @override
  bool operator ==(Object other) =>
      other is NoteRef && other.scene == scene && other.id == id;

  @override
  int get hashCode => Object.hash(scene, id);

  @override
  String toString() => '$scene/$id';
}

/// A note being written: where it will be pinned, waiting for its words.
class NoteDraft {
  /// A draft in [scene] (-1 for the film level), pinned by [anchor].
  const NoteDraft(this.scene, this.anchor);

  /// Its scene, or -1.
  final int scene;

  /// Where it is pinned.
  final NoteAnchor anchor;
}

/// What the canvas can tell about a box of the frame or a layer, from the
/// stage as it is drawn now. The viewport's overlay provides it.
abstract class NoteSight {
  /// The frame's box in the stage's points.
  Rect get frame;

  /// How many of the render's pixels make one of the stage's points.
  double get pixelRatio;

  /// The box layer [id] covers now, in the stage's points; null when it
  /// is not drawn.
  Rect? layerBox(String id);

  /// The app's widgets under [box] (stage points) on the screens, each
  /// once, the innermost first where they nest.
  List<DetachCandidate> widgetsIn(Rect box);
}

/// The changed layers to light on the canvas, for a moment after a change.
class NoteFlash {
  /// Layers [layers] of scene [scene] (titles with -1), lit from now.
  NoteFlash(this.scene, this.layers) : since = Stopwatch()..start();

  /// The scene.
  final int scene;

  /// The layers' ids.
  final Set<String> layers;

  /// Since when.
  final Stopwatch since;

  /// How long it shows.
  static const seconds = 2.6;
}

/// Claude at work on a note.
class NoteJob {
  NoteJob._(this.call, this.sceneName);

  /// The request.
  final ClaudeCall call;

  /// The note's scene, by name (so a scene moved meanwhile is still found).
  final String? sceneName;

  /// Seconds since it was sent.
  double get seconds => call.started.elapsedMilliseconds / 1000;
}

/// The notes of [ctrl]'s film, and Claude's work on them.
class NotesController extends ChangeNotifier {
  /// Notes for [ctrl].
  NotesController(this.ctrl, {ClaudeSetup? Function()? setup, String? author})
    : _setup = setup ?? ClaudeSetup.fromEnvironment,
      author =
          author ??
          Platform.environment['BLAQ_REEL_AUTHOR'] ??
          Platform.environment['USER'] ??
          'you';

  static final _of = Expando<NotesController>('notes');

  /// The notes of [ctrl], made the first time they are asked for.
  static NotesController of(EditorController ctrl) =>
      _of[ctrl] ??= NotesController(ctrl);

  /// Uses [notes] for [ctrl] (a test's, or the window's own set-up).
  static void attach(EditorController ctrl, NotesController notes) =>
      _of[ctrl] = notes;

  /// The editor.
  final EditorController ctrl;

  final ClaudeSetup? Function() _setup;

  /// Who the notes typed here are by.
  String author;

  /// Claude's name in a thread.
  static const claude = 'claude';

  /// What the canvas can tell; set by the viewport's overlay.
  NoteSight? sight;

  /// Starts Claude's request off the frame clock (the window sets this to
  /// the root zone, so the process's own timers are real while the clock
  /// is held).
  R Function<R>(R Function() body) offClock = _direct;

  /// Runs an edit in the app (the window sets this to the frame clock's
  /// app zone).
  void Function(void Function() body) inApp = _now;

  /// Called before Claude is asked: typing still waiting in the Script
  /// pane is sent to the scene.
  void Function()? beforeAsk;

  /// Called with the first line (from 0) of the scene a change touched,
  /// for the Script pane to scroll to it.
  void Function(int line)? reveal;

  static R _direct<R>(R Function() body) => body();
  static void _now(void Function() body) => body();

  /// The tool picked.
  NoteTool tool = NoteTool.none;

  /// The note being written, if one is.
  NoteDraft? draft;

  /// The note open in the panel.
  NoteRef? picked;

  /// Claude's requests under way, by note.
  final jobs = <NoteRef, NoteJob>{};

  /// Why a note's last request changed nothing, by note (shown in its
  /// thread until it is asked again; not saved).
  final errors = <NoteRef, String>{};

  /// What Claude answered for each request this session, oldest first
  /// (for a scripted run's log).
  final answers = <Map<String, Object?>>[];

  /// The layers a change touched, lit on the canvas for a moment.
  final flash = ValueNotifier<NoteFlash?>(null);

  Timer? _tick;
  int _changes = 0;

  FilmDoc get _film => ctrl.film;

  /// The notes of scene [scene], or the film's for -1.
  List<NotePin> notesOf(int scene) =>
      scene < 0 ? _film.notes : _film.scenes[scene].notes;

  /// The note [ref], or null.
  NotePin? note(NoteRef ref) {
    if (ref.scene >= _film.scenes.length) return null;
    for (final n in notesOf(ref.scene)) {
      if (n.id == ref.id) return n;
    }
    return null;
  }

  /// The notes the panel lists: the film's, then the scene being edited's.
  List<NoteRef> get shown => [
    if (_film.isFilm)
      for (final n in _film.notes) NoteRef(-1, n.id),
    for (final n in ctrl.scene.notes) NoteRef(ctrl.sceneIndex, n.id),
  ];

  // ── Tools and drafts ─────────────────────────────────────────────────

  /// Picks [t] (or puts it down when it is picked). Mark a moment marks
  /// the playhead at once.
  void setTool(NoteTool t) {
    if (t == NoteTool.moment) {
      tool = NoteTool.none;
      markMoment();
      return;
    }
    tool = tool == t ? NoteTool.none : t;
    if (tool != NoteTool.none && ctrl.detaching) ctrl.toggleDetach();
    notifyListeners();
  }

  /// A note pinned to layer [id], at the playhead: a title's on the film
  /// level (on the film's clock), else the scene's.
  void placePin(String id) {
    final title = _film.isFilm && _film.layer(id) != null;
    _startDraft(
      title ? -1 : ctrl.sceneIndex,
      NoteAnchor.layer(id, at: _round(title ? ctrl.filmT : ctrl.localT)),
    );
  }

  /// A note pinned to [box] (left, top, width, height in the frame's
  /// pixels) at the playhead, in the scene being edited.
  void placeBox(List<double> box) => _startDraft(
    ctrl.sceneIndex,
    NoteAnchor.region([
      for (final v in box) v.roundToDouble(),
    ], at: _round(ctrl.localT)),
  );

  /// A note pinned to the moment at the playhead, in the scene being
  /// edited.
  void markMoment() =>
      _startDraft(ctrl.sceneIndex, NoteAnchor.moment(_round(ctrl.localT)));

  void _startDraft(int scene, NoteAnchor anchor) {
    draft = NoteDraft(scene, anchor);
    tool = NoteTool.none;
    picked = null;
    ctrl.select('notes');
    notifyListeners();
  }

  /// Drops the note being written, and the tool.
  void cancelDraft() {
    draft = null;
    tool = NoteTool.none;
    notifyListeners();
  }

  /// The draft written: the note [text] is kept (in the scene, saved with
  /// it), and Claude is asked to act on it unless [ask] is false.
  NoteRef? submit(String text, {bool ask = true}) {
    final d = draft;
    final words = text.trim();
    if (d == null || words.isEmpty) return null;
    final list = notesOf(d.scene);
    final taken = {for (final n in list) n.id};
    var k = list.length;
    while (taken.contains('note-$k')) {
      k++;
    }
    list.add(
      NotePin(id: 'note-$k', text: words, author: author, anchor: d.anchor),
    );
    final ref = NoteRef(d.scene, 'note-$k');
    draft = null;
    picked = ref;
    ctrl.notesChanged();
    notifyListeners();
    if (ask) unawaited(this.ask(ref));
    return ref;
  }

  /// Opens note [ref] in the panel, and moves the playhead to its moment.
  void pick(NoteRef ref) {
    picked = ref;
    draft = null;
    final n = note(ref);
    ctrl.select('notes');
    final at = n?.anchor?.at;
    if (at != null) {
      if (ref.scene < 0) {
        ctrl.settleFilm(at);
      } else if (ref.scene != ctrl.sceneIndex) {
        ctrl.setScene(ref.scene, at: at);
      } else {
        ctrl.settle(at);
      }
    }
    notifyListeners();
  }

  // ── The thread ───────────────────────────────────────────────────────

  /// [text] added to note [ref]'s thread by its author; Claude is asked
  /// again (with the thread) unless [ask] is false.
  void reply(NoteRef ref, String text, {bool ask = true}) {
    final n = note(ref);
    final words = text.trim();
    if (n == null || words.isEmpty) return;
    n.replies.add(NoteReply(words, author: author));
    if (n.status == NoteStatus.resolved) n.status = NoteStatus.open;
    ctrl.notesChanged();
    notifyListeners();
    if (ask) unawaited(this.ask(ref));
  }

  /// Marks note [ref] done with, or open again.
  void setResolved(NoteRef ref, bool resolved) {
    final n = note(ref);
    if (n == null) return;
    n.status = resolved ? NoteStatus.resolved : NoteStatus.open;
    ctrl.notesChanged();
    ctrl.status = resolved ? 'Resolved ${n.id}' : 'Reopened ${n.id}';
    notifyListeners();
  }

  /// Where change [id] stands: applied, undone, or kept (the history no
  /// longer has it).
  ChangeState changeState(String id) => ctrl.changeState(id);

  /// Takes back change [id], when it is the last edit (else says what is
  /// on top of it).
  void undoChange(String id) {
    if (ctrl.undoChange == id) {
      ctrl.undo();
    } else {
      ctrl.status =
          'Undo the later edits first: “${ctrl.undoLabel ?? 'nothing'}” is on top';
      ctrl.refresh();
    }
    notifyListeners();
  }

  /// Makes change [id] again, when it is the last undone.
  void redoChange(String id) {
    if (ctrl.redoChange == id) {
      ctrl.redo();
    } else {
      ctrl.status = 'Redo the later undone edits first';
      ctrl.refresh();
    }
    notifyListeners();
  }

  // ── Claude ───────────────────────────────────────────────────────────

  /// Asks Claude to act on note [ref]: its words, what it is pinned to and
  /// what is there, its thread, and the script. Its edits are applied as
  /// one undo step and its summary goes into the thread; if it cannot,
  /// its polite reply does, and nothing changes.
  Future<void> ask(NoteRef ref) async {
    final n = note(ref);
    if (n == null || jobs.containsKey(ref)) return;
    errors.remove(ref);
    beforeAsk?.call();
    final setup = _setup();
    if (setup == null) {
      errors[ref] =
          'Claude could not be reached: the claude command was not found '
          '(set BLAQ_REEL_CLAUDE to its path). Nothing changed.';
      notifyListeners();
      return;
    }
    final String prompt;
    try {
      prompt = buildPrompt(
        brief(ref),
        withoutNoteBlocks(ctrl.scriptText),
        colours: namedColours,
      );
    } on Object catch (e) {
      errors[ref] =
          'The note could not be put to Claude ($e). Nothing changed.';
      notifyListeners();
      return;
    }
    final sceneName = ref.scene < 0 ? null : _film.scenes[ref.scene].name;
    final call = offClock(() => ClaudeCall.start(setup, prompt));
    jobs[ref] = NoteJob._(call, sceneName);
    _tick ??= Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => notifyListeners(),
    );
    ctrl.status = 'Claude is reading ${n.id} …';
    ctrl.refresh();
    notifyListeners();
    ClaudeAnswer? answer;
    String? failure;
    try {
      answer = await call.answer;
    } on ClaudeFailure catch (e) {
      failure = e.message;
    }
    inApp(() => _answered(ref, sceneName, answer, failure, prompt.length));
  }

  void _answered(
    NoteRef asked,
    String? sceneName,
    ClaudeAnswer? answer,
    String? failure,
    int promptChars,
  ) {
    jobs.remove(asked);
    if (jobs.isEmpty) {
      _tick?.cancel();
      _tick = null;
    }
    // The note's scene may have moved while Claude worked.
    var ref = asked;
    if (sceneName != null &&
        (ref.scene >= _film.scenes.length ||
            _film.scenes[ref.scene].name != sceneName)) {
      final i = _film.scenes.indexWhere((s) => s.name == sceneName);
      if (i >= 0) ref = NoteRef(i, ref.id);
    }
    final n = note(ref);
    final log = <String, Object?>{
      'note': '$ref',
      'text': n?.text,
      'promptChars': promptChars,
      if (answer != null) 'answer': answer.toJson(),
      'failure': ?failure,
    };
    answers.add(log);
    if (n == null) {
      notifyListeners();
      return;
    }
    if (answer == null) {
      errors[ref] = failure ?? 'Claude could not answer. Nothing changed.';
      ctrl.status = '${n.id}: ${errors[ref]}';
      ctrl.refresh();
      notifyListeners();
      return;
    }
    final summary = answer.summary.isEmpty
        ? (answer.changed ? 'Changed the scene.' : "I couldn't change that.")
        : answer.summary;
    if (!answer.changed || answer.edits.isEmpty) {
      n.replies.add(NoteReply(summary, author: claude));
      ctrl.notesChanged();
      ctrl.status = 'Claude on ${n.id}: $summary';
      log['applied'] = false;
      notifyListeners();
      return;
    }
    final edited = applyEdits(ctrl.scriptText, answer.edits);
    if (edited.text == null) {
      _refuse(ref, n, log, '${edited.error}');
      return;
    }
    final id = _newChange();
    final before = _notesSig(_film);
    final result = ctrl.applyScriptChange(
      edited.text!,
      label: 'Claude: ${_short(summary)}',
      change: id,
      prepare: (next) {
        if (_notesSig(next) != before) {
          return 'its edits touched the notes themselves';
        }
        final mine = ref.scene < 0
            ? next.notes
            : (ref.scene < next.scenes.length
                  ? next.scenes[ref.scene].notes
                  : const <NotePin>[]);
        for (final m in mine) {
          if (m.id == n.id) {
            m
              ..change = id
              ..replies.add(NoteReply(summary, author: claude, change: id));
          }
        }
        return null;
      },
    );
    if (result.error != null) {
      _refuse(ref, n, log, result.error!);
      return;
    }
    log['applied'] = true;
    log['change'] = id;
    log['litLines'] = (result.lines.toList()..sort());
    final touched = <int, Set<String>>{};
    for (final t in result.targets) {
      if (t.kind == TargetKind.note) continue;
      if (t.layer.isEmpty) continue;
      touched.putIfAbsent(t.scene, () => {}).add(t.layer);
    }
    log['touched'] = {
      for (final e in touched.entries) '${e.key}': e.value.toList(),
    };
    final first = [
      for (final i in result.lines)
        if (i < ctrl.script.lines.length &&
            ctrl.script.lines[i]?.target?.kind != TargetKind.note)
          i,
    ];
    if (first.isNotEmpty) reveal?.call(first.reduce((a, b) => a < b ? a : b));
    final here = touched[ctrl.sceneIndex] ?? touched[-1];
    if (here != null) {
      flash.value = NoteFlash(
        touched.containsKey(ctrl.sceneIndex) ? ctrl.sceneIndex : -1,
        here,
      );
    }
    ctrl.status = 'Claude on ${n.id}: $summary  (Undo takes it back)';
    ctrl.refresh();
    notifyListeners();
  }

  void _refuse(NoteRef ref, NotePin n, Map<String, Object?> log, String why) {
    errors[ref] =
        'Claude answered, but its change was not applied: $why. '
        'Nothing changed.';
    log['applied'] = false;
    log['refused'] = why;
    ctrl.status = '${n.id}: ${errors[ref]}';
    ctrl.refresh();
    notifyListeners();
  }

  /// Stops Claude's work on note [ref]; nothing changes.
  void cancel(NoteRef ref) {
    jobs[ref]?.call.cancel();
  }

  String _newChange() {
    final stamp = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
    return 'c-$stamp${_changes++}';
  }

  static String _notesSig(FilmDoc f) => [
    for (final n in f.notes) n.toJson(),
    for (final s in f.scenes)
      for (final n in s.notes) n.toJson(),
  ].toString();

  static String _short(String s) =>
      s.length <= 80 ? s : '${s.substring(0, 79)}…';

  static double _round(double t) => (t * 1000).round() / 1000;

  // ── What Claude is told ──────────────────────────────────────────────

  /// What Claude is told about note [ref]: its words, what it is pinned
  /// to, what the editor sees there, its thread, and its lines.
  NoteBrief brief(NoteRef ref) {
    final n = note(ref)!;
    final a = n.anchor;
    final film = _film;
    final scene = ref.scene < 0 ? null : film.scenes[ref.scene];
    final where = scene == null
        ? 'the film level (its clock runs ${_secs(film.duration)} across '
              'every scene)'
        : 'scene ${ref.scene + 1} “${scene.name}” '
              '(${_secs(scene.duration)} on its own clock)';
    final context = <String>[];
    final focus = <String>[];
    String anchor;
    final t = a?.at;
    final clock = scene == null ? "the film's clock" : "that scene's clock";
    final at = t == null ? 'all along' : 'at ${_secs(t)} on $clock';
    if (a == null) {
      anchor = 'the whole of $where';
    } else {
      switch (a.kind) {
        case AnchorKind.layer:
          final l = scene?.layer(a.layer!) ?? film.layer(a.layer!);
          anchor = l == null
              ? 'a layer called ${a.layer} that is no longer in $where, $at'
              : 'the layer ${_describe(l)} of $where, $at';
          if (l != null) {
            context.addAll(_values(l, t ?? 0));
            final box = sight?.layerBox(l.id);
            if (box != null) {
              context.add('It covers ${_frameBox(box)} of the frame.');
            }
            focus.addAll(_linesOf(ref.scene, {l.id}));
          }
        case AnchorKind.region:
          final b = a.box!;
          anchor = 'a box of the frame, ${_boxWords(b)}, in $where, $at';
          final s = sight;
          if (s != null && ref.scene == ctrl.sceneIndex) {
            final r = Rect.fromLTWH(
              s.frame.left + b[0] / s.pixelRatio,
              s.frame.top + b[1] / s.pixelRatio,
              b[2] / s.pixelRatio,
              b[3] / s.pixelRatio,
            );
            final layers = <String>{};
            for (final l in [...?scene?.layers, ...film.titles]) {
              final lb = s.layerBox(l.id);
              if (lb != null && lb.overlaps(r) && l is! CameraLayer) {
                layers.add(l.id);
                context.add(
                  'Layer ${_describe(l)} is in the box '
                  '(it covers ${_frameBox(lb)}).',
                );
              }
            }
            final widgets = s.widgetsIn(r);
            if (widgets.isNotEmpty) {
              context.add(
                "The app's own widgets under the box, top to bottom "
                '(a part names one as `part <type> [#n]`; rects are in '
                "the screen's points):",
              );
              for (final w in widgets.take(30)) {
                context.add(
                  '  ${w.type}${w.index > 0 ? ' #${w.index + 1}' : ''} · '
                  '${w.kind.name} · on phone ${w.phone} · '
                  'x ${w.slot.left.round()} y ${w.slot.top.round()} '
                  'w ${w.slot.width.round()} h ${w.slot.height.round()}',
                );
              }
            }
            focus.addAll(_linesOf(ref.scene, layers));
          } else {
            context.add(
              'The editor is showing another scene, so what is under the '
              'box is not known now.',
            );
          }
        case AnchorKind.moment:
          anchor = 'the moment ${_secs(t ?? 0)} of $where';
          if (scene != null) {
            context.add(
              'On the film\'s clock that is '
              '${_secs(film.start(ref.scene) + (t ?? 0))}; the scene runs '
              '${_secs(film.start(ref.scene))} to '
              '${_secs(film.start(ref.scene) + scene.duration)} there.',
            );
            context.addAll(_around(ref.scene, t ?? 0));
          }
      }
    }
    return NoteBrief(
      text: n.text,
      author: n.author,
      anchor: anchor,
      context: context,
      focus: focus,
      thread: n.replies.isEmpty
          ? const []
          : [
              '${n.author.isEmpty ? 'someone' : n.author}: ${n.text}',
              for (final r in n.replies)
                '${r.author.isEmpty ? 'someone' : r.author}: ${r.text}'
                    '${r.change == null ? '' : ' (change ${r.change}, ${ctrl.changeState(r.change!).name})'}',
            ],
    );
  }

  static String _describe(DocLayer l) {
    final kind = switch (l) {
      final PartLayer p =>
        'a ${p.partKind?.name ?? 'widget'} part `part ${p.type}'
            '${p.index > 0 ? ' #${p.index + 1}' : ''}` on phone ${p.phone}',
      final PhoneLayer p => 'a phone showing the screen ${p.screen}',
      TextLayer() => 'words',
      CameraLayer() => 'the camera',
      _ => 'a layer',
    };
    return '“${l.name}” (id ${l.id}, $kind)';
  }

  List<String> _values(DocLayer l, double t) {
    final out = <String>[];
    final vals = <String>[];
    for (final p in l.props) {
      final v = valueAt(l, p, t);
      if ((v - p.identity).abs() < 1e-9) continue;
      vals.add(
        p.isColor
            ? '${p.key} ${colorHex(unpackColor(v))}'
            : '${p.key} ${fmtNum((v * 1000).round() / 1000)}',
      );
    }
    out.add(
      vals.isEmpty
          ? 'At that moment it has every value at its default (no tint, '
                'full opacity and size).'
          : 'Its values then, presets in: ${vals.join(', ')}.',
    );
    if (l is PartLayer) {
      out.add(
        'It lifts off the glass at ${_secs(l.lift)}'
        '${t < l.lift ? ' (still on the glass then)' : ''}.',
      );
    }
    if (!l.visible) out.add('It is hidden.');
    return out;
  }

  List<String> _around(int scene, double t) {
    final s = _film.scenes[scene];
    final out = <String>[];
    for (final l in s.layers) {
      final keys = EditorController.keyTimes(
        l,
      ).where((k) => (k - t).abs() <= 1.5);
      if (keys.isNotEmpty) {
        out.add(
          '${l.name} (${l.id}) has keys at ${keys.map(_secs).join(', ')}.',
        );
      }
      for (final p in l.presets) {
        if (p.at - 1.5 <= t && t <= p.at + p.length + 1.5) {
          out.add(
            '${l.name} (${l.id}) plays ${p.name} from ${_secs(p.at)} for '
            '${_secs(p.length)}.',
          );
        }
      }
      for (final c in l.actions) {
        if (c.at - 1.5 <= t && t <= c.at + c.length + 1.5) {
          out.add(
            '${l.name} (${l.id}) has a ${c.kind.name} clip from ${_secs(c.at)} '
            'for ${_secs(c.length)}.',
          );
        }
      }
    }
    if (scene < _film.joins.length) {
      final j = _film.joins[scene];
      out.add(
        'The join after this scene is ${j.kind.name}'
        '${j.length > 0 ? ' for ${_secs(j.length)}' : ''}.',
      );
    }
    return out;
  }

  /// The script's lines (verbatim) about layers [ids] of scene [scene]:
  /// each layer's block.
  List<String> _linesOf(int scene, Set<String> ids) {
    final doc = ctrl.script;
    final text = ctrl.scriptText.split('\n');
    final out = <String>[];
    for (var i = 0; i < doc.lines.length && i < text.length; i++) {
      final tg = doc.lines[i]?.target;
      if (tg == null || tg.scene != scene || !ids.contains(tg.layer)) continue;
      if (tg.kind == TargetKind.note) continue;
      out.add(text[i]);
    }
    return out;
  }

  String _frameBox(Rect stageBox) {
    final s = sight!;
    final b = [
      (stageBox.left - s.frame.left) * s.pixelRatio,
      (stageBox.top - s.frame.top) * s.pixelRatio,
      stageBox.width * s.pixelRatio,
      stageBox.height * s.pixelRatio,
    ];
    return _boxWords(b);
  }

  String _boxWords(List<double> b) {
    final w = _film.width, h = _film.height;
    String pc(double v, int of) => '${(v / of * 100).round()}%';
    return 'x ${b[0].round()} y ${b[1].round()} w ${b[2].round()} '
        'h ${b[3].round()} in the $w×$h frame\'s pixels from its top left '
        '(${pc(b[0], w)} to ${pc(b[0] + b[2], w)} across, '
        '${pc(b[1], h)} to ${pc(b[1] + b[3], h)} down)';
  }

  /// Colours by name, as the editor's swatches call them.
  static const namedColours =
      'Butter #FFD97A (the app\'s accent), Orange #FF6B00, Indigo #6A7BFF, '
      'Mint #A7F3D0, Red #EF4444, White #FFFFFF, Grey #8A8A94, Ink #111114 '
      '(near black). Grounds, top to bottom: Butter #FFF6DC #FFE3A3, Cool '
      'grey #E9ECF1 #CDD2DB, Mint #E6F4EC #C5E4D3, Sky #E8F0FB #C9D9F2, '
      'Blush #FBEDEA #F2CFC8, Paper #F4F1EA #E4DED2, Night #1B1C22 #0E0F13.';

  @override
  void dispose() {
    _tick?.cancel();
    for (final j in jobs.values) {
      j.call.cancel();
    }
    flash.dispose();
    super.dispose();
  }
}

String _secs(double t) => '${fmtNum((t * 1000).round() / 1000)}s';
