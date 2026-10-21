// The film in the editor (decisions Q7 and Q8): the scene strip along the
// top (pick, add, reorder, rename, duplicate and remove scenes, and pick
// the join between each pair), the film's lanes above the scene's own in
// the timeline (titles, the ground and music on the film's clock, and the
// scenes laid end to end, each with its own 0 s ruler), and the inspector's
// pieces for a scene's ground, a join, a title's span and a part's morph.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../doc/backdrop.dart';
import '../../doc/color.dart';
import '../../doc/ease.dart';
import '../../doc/film.dart';
import '../../doc/layers.dart';
import '../../spec.dart';
import 'controller.dart';
import 'export_panel.dart';
import '../../notes/notes_controller.dart';
import 'notes_panel.dart';
import 'sound_panel.dart';
import 'ui.dart';

/// Grounds to pick from in one click: a name and its colours, top to
/// bottom.
const groundSwatches = <(String, List<Color>)>[
  ('Butter', [Color(0xFFFFF6DC), Color(0xFFFFE3A3)]),
  ('Cool grey', [Color(0xFFE9ECF1), Color(0xFFCDD2DB)]),
  ('Mint', [Color(0xFFE6F4EC), Color(0xFFC5E4D3)]),
  ('Sky', [Color(0xFFE8F0FB), Color(0xFFC9D9F2)]),
  ('Blush', [Color(0xFFFBEDEA), Color(0xFFF2CFC8)]),
  ('Paper', [Color(0xFFF4F1EA), Color(0xFFE4DED2)]),
  ('Night', [Color(0xFF1B1C22), Color(0xFF0E0F13)]),
  ('Orange', [Color(0xFFFF8A3D), Color(0xFFFF6B00)]),
];

/// A small swatch of [g] (a slash for none).
class GroundSwatch extends StatelessWidget {
  /// A swatch [size] across.
  const GroundSwatch(this.g, {super.key, this.size = 16, this.on = false});

  /// The ground; null for none of its own.
  final Backdrop? g;

  /// How big.
  final double size;

  /// Whether it is the one chosen.
  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = g?.colours ?? const <Color>[];
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: on ? St.accent : St.line, width: on ? 2 : 1),
        gradient: c.isEmpty
            ? null
            : LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: c.length == 1 ? [c[0], c[0]] : c,
              ),
        color: c.isEmpty ? St.lane : null,
      ),
      child: g?.image != null
          ? const Center(
              child: Text(
                '▣',
                style: TextStyle(color: St.fg2, fontSize: 9, height: 1),
              ),
            )
          : c.isEmpty
          ? CustomPaint(painter: _Slash())
          : null,
    );
  }
}

class _Slash extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) => canvas.drawLine(
    Offset(size.width - 2, 2),
    Offset(2, size.height - 2),
    Paint()
      ..color = St.bad
      ..strokeWidth = 1.2,
  );

  @override
  bool shouldRepaint(_Slash old) => false;
}

// ── The scene strip ──────────────────────────────────────────────────────

/// The scene strip: every scene in order, the join between each pair,
/// and what can be done to the scene being edited.
class SceneStrip extends StatefulWidget {
  /// The strip for [ctrl]'s film, adding scenes from [kit]'s screens.
  const SceneStrip({super.key, required this.ctrl, required this.kit});

  /// The editor.
  final EditorController ctrl;

  /// The app's screens.
  final ReelKit kit;

  @override
  State<SceneStrip> createState() => SceneStripState();
}

/// The strip's state: whether it is picking a screen for a new scene, and
/// which scene's name is being typed.
class SceneStripState extends State<SceneStrip> {
  EditorController get _ctrl => widget.ctrl;

  /// Whether the strip shows the screens to start a new scene from.
  bool adding = false;

  /// The scene whose name is being typed, if one is.
  int? renaming;

  /// Whether the film's name is being typed.
  bool naming = false;

  @override
  Widget build(BuildContext context) {
    final film = _ctrl.film;
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: St.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: St.line),
      ),
      child: adding ? _screens() : _scenes(film),
    );
  }

  Widget _screens() => Row(
    children: [
      const Text('NEW SCENE ON', style: St.head),
      const SizedBox(width: 10),
      Expanded(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final e in widget.kit.screens.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Chip(
                    e.key,
                    key: ValueKey('new-scene-${e.key}'),
                    onTap: () {
                      setState(() => adding = false);
                      _ctrl.addScene(e.key);
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
      Btn('Cancel', onTap: () => setState(() => adding = false)),
    ],
  );

  Widget _scenes(FilmDoc film) => Row(
    children: [
      Tap(
        key: const ValueKey('film-name'),
        onDoubleTap: () => setState(() => naming = true),
        child: naming
            ? SizedBox(
                width: 150,
                child: WordsField(
                  key: const ValueKey('film-name-field'),
                  value: film.name,
                  lines: 1,
                  onDone: (v) {
                    setState(() => naming = false);
                    _ctrl.renameFilm(v);
                  },
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(film.isFilm ? 'FILM' : 'SCENES', style: St.head),
                  Text(
                    film.isFilm ? film.name : 'one scene',
                    style: const TextStyle(
                      color: St.fg2,
                      fontSize: 10.5,
                      fontFamily: St.mono,
                    ),
                  ),
                ],
              ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < film.scenes.length; i++) ...[
                if (i > 0) _join(film, i - 1),
                _card(film, i),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(width: 8),
      Btn(
        '◀',
        key: const ValueKey('scene-earlier'),
        onTap: _ctrl.sceneIndex > 0 ? () => _ctrl.moveScene(-1) : null,
      ),
      const SizedBox(width: 4),
      Btn(
        '▶',
        key: const ValueKey('scene-later'),
        onTap: _ctrl.sceneIndex < film.scenes.length - 1
            ? () => _ctrl.moveScene(1)
            : null,
      ),
      const SizedBox(width: 4),
      Btn(
        'Duplicate',
        key: const ValueKey('scene-duplicate'),
        onTap: _ctrl.duplicateScene,
      ),
      const SizedBox(width: 4),
      Btn(
        'Remove',
        key: const ValueKey('scene-remove'),
        onTap: film.scenes.length > 1 ? _ctrl.removeScene : null,
      ),
      const SizedBox(width: 4),
      Btn(
        '+ Scene',
        key: const ValueKey('scene-add'),
        primary: true,
        onTap: () => setState(() => adding = true),
      ),
    ],
  );

  Widget _card(FilmDoc film, int i) {
    final s = film.scenes[i];
    final on = i == _ctrl.sceneIndex;
    final phones = s.phones.map((p) => p.screen).join(' + ');
    return Tap(
      key: ValueKey('scene-card-$i'),
      onTap: () {
        if (renaming != null && renaming != i) setState(() => renaming = null);
        if (!on) _ctrl.setScene(i);
      },
      onDoubleTap: () {
        if (!on) _ctrl.setScene(i);
        setState(() => renaming = i);
      },
      child: Container(
        constraints: const BoxConstraints(minWidth: 150),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: on ? St.accent.withValues(alpha: 0.14) : St.raise,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: on ? St.accent : St.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GroundSwatch(s.ground, size: 22),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (renaming == i)
                  SizedBox(
                    width: 130,
                    child: WordsField(
                      key: const ValueKey('scene-name'),
                      value: s.name,
                      lines: 1,
                      onDone: (v) {
                        setState(() => renaming = null);
                        _ctrl.renameScene(v);
                      },
                    ),
                  )
                else
                  Text(
                    '${i + 1} · ${s.name}',
                    style: St.body.copyWith(
                      color: on ? St.fg : St.fg2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                if (renaming != i)
                  Text(
                    '${secs(s.duration)} · $phones',
                    style: const TextStyle(
                      color: St.fg3,
                      fontSize: 10,
                      fontFamily: St.mono,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _join(FilmDoc film, int j) {
    final join = film.joins[j];
    final morphs = film.morphsAt(j).length;
    final on = _ctrl.selected == 'join-$j';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Tap(
        key: ValueKey('join-chip-$j'),
        onTap: () => _ctrl.select('join-$j'),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          decoration: BoxDecoration(
            color: on ? St.accent : St.lane,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: on ? St.accent : St.line),
          ),
          child: Text(
            '${joinGlyph(join.kind)} ${join.kind.label}'
            '${join.isCut ? '' : ' ${join.length.toStringAsFixed(1)}s'}'
            '${join.kind == JoinKind.push ? ' ${join.way.word}' : ''}'
            '${morphs > 0 ? '  ⇄$morphs' : ''}',
            style: TextStyle(
              color: on ? const Color(0xFF111111) : St.fg2,
              fontSize: 10.5,
              fontFamily: St.mono,
            ),
          ),
        ),
      ),
    );
  }
}

/// The mark a join is drawn with.
String joinGlyph(JoinKind k) => switch (k) {
  JoinKind.cut => '|',
  JoinKind.crossfade => '⨯',
  JoinKind.push => '→',
  JoinKind.zoomThrough => '◎',
};

// ── The film's lanes ─────────────────────────────────────────────────────

/// The film's lanes, above the scene's own: the film's ruler and playhead,
/// its titles (clips to move and stretch, across scene boundaries), its
/// ground and its music, then the scenes laid end to end on the film's
/// clock, each with its own ruler from 0 s, and their joins.
class FilmTimeline extends StatefulWidget {
  /// The lanes of [ctrl]'s film.
  const FilmTimeline({super.key, required this.ctrl});

  /// The editor.
  final EditorController ctrl;

  @override
  State<FilmTimeline> createState() => FilmTimelineState();
}

const double _filmNames = 86;

/// The film lanes' state: the clip being dragged.
class FilmTimelineState extends State<FilmTimeline> {
  EditorController get _ctrl => widget.ctrl;

  double _w = 1;
  double _from = 0, _to = 0;

  /// What the last drag snapped to, if anything.
  String? snappedTo;

  double get _pps => _w / math.max(_ctrl.film.duration, 1e-6);

  /// Where film time [t] is across the lanes, in their points.
  double xOf(double t) => t * _pps;

  double _timeAt(double x) =>
      (x / _pps).clamp(0, _ctrl.film.duration).toDouble();

  /// [t], snapped to a scene's start or end within 8 points (hold ⌘ for
  /// none), else left to the editor's frame snap.
  double _snapEdge(double t) {
    snappedTo = null;
    if (HardwareKeyboard.instance.isMetaPressed) return t;
    final film = _ctrl.film;
    double? best;
    for (var i = 0; i < film.scenes.length; i++) {
      for (final (e, what) in [
        (film.start(i), 'the start of ${film.scenes[i].name}'),
        (film.end(i), 'the end of ${film.scenes[i].name}'),
      ]) {
        final d = (e - t).abs() * _pps;
        if (d <= 8 && (best == null || d < (best - t).abs() * _pps)) {
          best = e;
          snappedTo = what;
        }
      }
    }
    return best ?? t;
  }

  @override
  Widget build(BuildContext context) {
    final film = _ctrl.film;
    return Panel(
      padding: 8,
      child: LayoutBuilder(
        builder: (context, box) {
          _w = math.max(1, box.maxWidth - _filmNames);
          final t = _ctrl.filmT;
          return Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const SizedBox(
                        width: _filmNames,
                        child: Text('FILM LEVEL', style: St.head),
                      ),
                      Expanded(child: _ruler(film)),
                    ],
                  ),
                  const SizedBox(height: 3),
                  _lane('Titles', 'lane-titles', 18, [
                    for (final l in film.titles) _title(l),
                  ]),
                  _lane('Ground', 'lane-ground', 15, [_ground(film)]),
                  _lane('Sound', 'lane-sound', 15, [_sound(film)]),
                  const SizedBox(height: 3),
                  _lane('Scenes', 'lane-scenes', 29, [
                    for (var i = 0; i < film.scenes.length; i++)
                      _scene(film, i),
                    for (var j = 0; j < film.joins.length; j++) _join(film, j),
                  ]),
                ],
              ),
              // Notes, pinned over the film's ruler at their moments: a
              // click opens the note (and moves the playhead to it).
              for (final p in film.pinnedNotes)
                Positioned(
                  left: _filmNames + xOf(p.at) - 5,
                  top: 0,
                  child: Tap(
                    key: ValueKey('note-pin-${p.scene}-${p.note.id}'),
                    onTap: () => NotesController.of(
                      _ctrl,
                    ).pick(NoteRef(p.scene, p.note.id)),
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: p.note.status == NoteStatus.open
                            ? St.butter
                            : St.fg3,
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color:
                              NotesController.of(_ctrl).picked ==
                                  NoteRef(p.scene, p.note.id)
                              ? St.accent
                              : const Color(0xFF111111),
                        ),
                      ),
                    ),
                  ),
                ),
              // The playhead, through every lane.
              Positioned(
                left: _filmNames + xOf(t) - 0.75,
                top: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: Container(width: 1.5, color: St.accent),
                ),
              ),
              if (snappedTo != null)
                Positioned(
                  right: 4,
                  top: 0,
                  child: Text(
                    'Snapped to $snappedTo',
                    style: const TextStyle(color: St.butter, fontSize: 10),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _ruler(FilmDoc film) => Listener(
    key: const ValueKey('film-ruler'),
    behavior: HitTestBehavior.opaque,
    onPointerDown: (e) => _ctrl.scrubFilm(_timeAt(e.localPosition.dx)),
    onPointerMove: (e) => _ctrl.scrubFilm(_timeAt(e.localPosition.dx)),
    onPointerUp: (e) => _ctrl.settleFilm(_timeAt(e.localPosition.dx)),
    child: SizedBox(
      height: 16,
      child: CustomPaint(
        painter: _FilmRuler(film.duration, _pps, film.filmTicks),
        size: Size.infinite,
      ),
    ),
  );

  Widget _lane(String name, String key, double h, List<Widget> clips) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: SizedBox(
          height: h,
          child: Row(
            children: [
              SizedBox(
                width: _filmNames,
                child: Text(
                  name,
                  style: const TextStyle(color: St.fg2, fontSize: 10.5),
                ),
              ),
              Expanded(
                child: Container(
                  key: ValueKey(key),
                  decoration: BoxDecoration(
                    color: St.lane,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Stack(clipBehavior: Clip.hardEdge, children: clips),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _title(TextLayer l) {
    final end = l.to.isFinite ? l.to : _ctrl.film.duration;
    final on = _ctrl.selected == l.id;
    final x0 = xOf(l.from), x1 = xOf(end);
    Widget edge(String side) => DragBox(
      key: ValueKey('title-${l.id}-$side'),
      cursor: SystemMouseCursors.resizeLeftRight,
      onStart: () {
        _from = l.from;
        _to = end;
        _ctrl.beginEdit();
      },
      onDrag: (dx) {
        final t = _snapEdge((side == 'from' ? _from : _to) + dx / _pps);
        side == 'from'
            ? _ctrl.setTitleSpan(l.id, from: t, exact: snappedTo != null)
            : _ctrl.setTitleSpan(l.id, to: t, exact: snappedTo != null);
        setState(() {});
      },
      onEnd: () {
        _ctrl.endEdit();
        setState(() => snappedTo = null);
      },
      child: const SizedBox(width: 7, height: double.infinity),
    );
    return Positioned(
      left: x0,
      width: math.max(10, x1 - x0),
      top: 1,
      bottom: 1,
      child: Container(
        decoration: BoxDecoration(
          color: on ? St.accent : const Color(0xFFE8C66A),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: DragBox(
                key: ValueKey('title-${l.id}'),
                onStart: () {
                  _from = l.from;
                  _ctrl.beginEdit();
                  _ctrl.select(l.id);
                },
                onDrag: (dx) {
                  _ctrl.moveTitle(l.id, _from + dx / _pps);
                  setState(() {});
                },
                onEnd: _ctrl.endEdit,
                onTap: () => _ctrl.select(l.id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    'T  ${l.text}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF111111),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      height: 1.5,
                    ),
                  ),
                ),
              ),
            ),
            Positioned(left: 0, top: 0, bottom: 0, child: edge('from')),
            Positioned(right: 0, top: 0, bottom: 0, child: edge('to')),
          ],
        ),
      ),
    );
  }

  Widget _ground(FilmDoc film) {
    final g = film.grounds.isEmpty ? null : film.grounds.last;
    final on = _ctrl.selected == 'film-ground';
    return Positioned.fill(
      child: Tap(
        key: const ValueKey('film-ground-clip'),
        onTap: () => _ctrl.select('film-ground'),
        child: Container(
          margin: EdgeInsets.only(
            left: g == null ? 0 : xOf(g.from),
            right: g == null || !g.to.isFinite ? 0 : _w - xOf(g.to),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: on ? St.accent : St.line),
            gradient: g == null || g.look.colours.isEmpty
                ? null
                : LinearGradient(
                    colors: [
                      for (final c in g.look.colours) c.withValues(alpha: 0.5),
                      if (g.look.colours.length == 1)
                        g.look.colours.first.withValues(alpha: 0.5),
                    ],
                  ),
          ),
          child: Text(
            g == null
                ? 'Standard ground · behind scenes with none of their own'
                : 'Film ground ${g.look.words} · swappable at render',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: St.fg, fontSize: 9.5, height: 1.4),
          ),
        ),
      ),
    );
  }

  /// The film's sound and each scene's, on the film's clock: music as
  /// bars, voice-over as short bars, cues as ticks. Shown, not yet heard
  /// (step 5).
  Widget _sound(FilmDoc film) {
    final placed = film.sounds;
    return Positioned.fill(
      child: Tap(
        key: const ValueKey('sound-clip'),
        onTap: () => _ctrl.select('sound'),
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            if (placed.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  '♪ Sound: music, cues and voice-over · heard from step 5',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: St.fg3, fontSize: 9.5, height: 1.4),
                ),
              ),
            for (final p in placed)
              Positioned(
                left: xOf(p.start),
                width: switch (p.kind) {
                  SoundKind.cue => 3,
                  SoundKind.voice => 40,
                  SoundKind.music => math.max(
                    6,
                    xOf(p.end ?? film.duration) - xOf(p.start),
                  ),
                },
                top: p.kind == SoundKind.music ? 2 : 1,
                bottom: p.kind == SoundKind.music ? 2 : 1,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: switch (p.kind) {
                      SoundKind.music => St.raise,
                      SoundKind.voice => St.accent.withValues(alpha: 0.35),
                      SoundKind.cue => St.butter,
                    },
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: p.kind == SoundKind.cue
                      ? null
                      : Text(
                          switch (p.clip) {
                            final MusicClip m => '♪ ${m.file}',
                            final VoiceClip v => '“${v.text}”',
                            _ => '',
                          },
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: St.fg,
                            fontSize: 8.5,
                            height: 1.3,
                          ),
                        ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _scene(FilmDoc film, int i) {
    final s = film.scenes[i];
    final on = i == _ctrl.sceneIndex;
    final x0 = xOf(film.start(i)), x1 = xOf(film.end(i));
    return Positioned(
      left: x0,
      width: x1 - x0,
      top: i.isEven ? 0 : 3,
      bottom: i.isEven ? 3 : 0,
      child: Tap(
        key: ValueKey('film-scene-$i'),
        onTap: () {
          if (!on) _ctrl.setScene(i);
        },
        child: Container(
          decoration: BoxDecoration(
            color: on
                ? St.accent.withValues(alpha: 0.22)
                : St.raise.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: on ? St.accent : St.line),
          ),
          child: Stack(
            children: [
              // Its own clock: from 0 s at its start.
              Positioned.fill(
                child: CustomPaint(painter: _SceneRuler(s.duration, _pps)),
              ),
              Padding(
                // Clear of the join drawn over its start.
                padding: EdgeInsets.fromLTRB(
                  6 + (i > 0 ? math.max(16, xOf(film.end(i - 1)) - x0) : 0),
                  2,
                  4,
                  0,
                ),
                child: Text(
                  '${i + 1} · ${s.name} · ${secs(s.duration)}',
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  style: TextStyle(
                    color: on ? St.fg : St.fg2,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _join(FilmDoc film, int j) {
    final join = film.joins[j];
    final x0 = xOf(film.start(j + 1)), x1 = xOf(film.end(j));
    final on = _ctrl.selected == 'join-$j';
    final morphs = film.morphsAt(j);
    final w = math.max(16.0, x1 - x0);
    return Positioned(
      left: (x0 + x1) / 2 - w / 2,
      width: w,
      top: 6,
      bottom: 6,
      child: Tap(
        key: ValueKey('film-join-$j'),
        onTap: () => _ctrl.select('join-$j'),
        child: Container(
          decoration: BoxDecoration(
            color: on ? St.accent : St.butter,
            borderRadius: BorderRadius.circular(4),
          ),
          alignment: Alignment.center,
          child: Text(
            '${joinGlyph(join.kind)}${morphs.isEmpty ? '' : '⇄'}',
            style: const TextStyle(
              color: Color(0xFF111111),
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

extension on FilmDoc {
  /// A tick every second, labelled every [label] seconds.
  int get filmTicks => duration > 40 ? 10 : 5;
}

class _FilmRuler extends CustomPainter {
  _FilmRuler(this.duration, this.pps, this.label);
  final double duration, pps;
  final int label;

  @override
  void paint(Canvas canvas, Size size) {
    final tick = Paint()..color = St.fg3;
    for (var s = 0; s <= duration + 1e-9; s++) {
      final x = s * pps;
      final major = s % label == 0;
      canvas.drawLine(
        Offset(x, size.height - (major ? 7 : 3)),
        Offset(x, size.height),
        tick,
      );
      if (major) {
        final tp = TextPainter(
          text: TextSpan(
            text: '${s}s',
            style: const TextStyle(
              color: St.fg3,
              fontSize: 9,
              fontFamily: St.mono,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(x + 2, 0));
      }
    }
  }

  @override
  bool shouldRepaint(_FilmRuler old) =>
      old.duration != duration || old.pps != pps;
}

/// A scene block's own ruler: from 0 s at its start, a tick a second.
class _SceneRuler extends CustomPainter {
  _SceneRuler(this.duration, this.pps);
  final double duration, pps;

  @override
  void paint(Canvas canvas, Size size) {
    final tick = Paint()..color = St.fg3.withValues(alpha: 0.7);
    for (var s = 0; s <= duration + 1e-9; s++) {
      final x = s * pps;
      canvas.drawLine(
        Offset(x, size.height - (s % 2 == 0 ? 6 : 3)),
        Offset(x, size.height),
        tick,
      );
      if (s % 2 == 0 && x + 14 < size.width) {
        final tp = TextPainter(
          text: TextSpan(
            text: '${s}s',
            style: const TextStyle(
              color: St.fg3,
              fontSize: 8,
              fontFamily: St.mono,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(x + 1.5, size.height - 6 - tp.height));
      }
    }
  }

  @override
  bool shouldRepaint(_SceneRuler old) =>
      old.duration != duration || old.pps != pps;
}

// ── The inspector's pieces ───────────────────────────────────────────────

/// The inspector for a settings row: the scene's ground and length, the
/// film's ground, its music, or a join.
class SettingsInspector extends StatelessWidget {
  /// The settings [ctrl] has selected.
  const SettingsInspector({super.key, required this.ctrl});

  /// The editor.
  final EditorController ctrl;

  @override
  Widget build(BuildContext context) {
    final id = ctrl.selected;
    final film = ctrl.film;
    return Panel(
      padding: 12,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(right: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: switch (id) {
            'ground' => [
              _title('Scene · ${ctrl.scene.name}', 'its own clock, from 0 s'),
              const Head('Length'),
              NumberField(
                key: const ValueKey('scene-length'),
                value: ctrl.scene.duration,
                unit: ' s',
                step: 1 / film.fps,
                digits: 2,
                width: 90,
                min: 0.1,
                onChanged: ctrl.setSceneLength,
              ),
              const Head('Ground'),
              GroundPicker(
                ctrl: ctrl,
                value: ctrl.scene.ground,
                inherit: true,
                onPick: ctrl.setGround,
              ),
            ],
            'film-ground' => [
              _title('Film ground', 'behind every scene with none of its own'),
              const Head('Ground'),
              GroundPicker(
                ctrl: ctrl,
                value: film.grounds.isEmpty ? null : film.grounds.last.look,
                inherit: false,
                onPick: ctrl.setFilmGround,
              ),
              const Head('At render time'),
              const Text(
                'BLAQ_REEL_GROUNDS="film=#FFD97A #FFF3D1;goals=none" swaps '
                'the film\'s or a scene\'s ground for one render.',
                style: TextStyle(color: St.fg3, fontSize: 11),
              ),
            ],
            'sound' => [SoundInspector(ctrl: ctrl)],
            'export' => [ExportInspector(ctrl: ctrl)],
            'notes' => [NotesInspector(ctrl: ctrl)],
            _ when id.startsWith('join-') => [
              JoinInspector(ctrl: ctrl, join: int.parse(id.substring(5))),
            ],
            _ => const [],
          },
        ),
      ),
    );
  }

  /// A section's heading: [a], and [b] under it.
  static Widget title(String a, String b) => _title(a, b);

  static Widget _title(String a, String b) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        a,
        style: const TextStyle(
          color: St.fg,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
      Text(
        b,
        style: const TextStyle(
          color: St.fg3,
          fontSize: 10.5,
          fontFamily: St.mono,
        ),
      ),
    ],
  );
}

/// Picks a ground: the film's (for a scene), none, a swatch, two colours
/// of its own, or a picture from the app's media.
class GroundPicker extends StatelessWidget {
  /// A picker showing [value], calling [onPick].
  const GroundPicker({
    super.key,
    required this.ctrl,
    required this.value,
    required this.inherit,
    required this.onPick,
  });

  /// The editor.
  final EditorController ctrl;

  /// The ground now; null for the film's (or the standard one).
  final Backdrop? value;

  /// Whether "the film's" can be picked (a scene's ground).
  final bool inherit;

  /// Called with the ground picked.
  final ValueChanged<Backdrop?> onPick;

  @override
  Widget build(BuildContext context) {
    final v = value;
    final pictures = <String>[
      for (final dir in const ['app_reels/media', 'app_reels/grounds'])
        if (Directory(dir).existsSync())
          for (final f in Directory(dir).listSync())
            if (RegExp(
              r'\.(png|jpe?g|webp)$',
              caseSensitive: false,
            ).hasMatch(f.path))
              f.path,
    ]..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            Chip(
              inherit ? 'The film\'s' : 'Standard',
              key: const ValueKey('ground-inherit'),
              on: v == null,
              onTap: () => onPick(null),
            ),
            Chip(
              'None',
              key: const ValueKey('ground-none'),
              on: v != null && v.isNone,
              onTap: () => onPick(Backdrop.none),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var i = 0; i < groundSwatches.length; i++)
              Tap(
                key: ValueKey('ground-swatch-$i'),
                onTap: () => onPick(Backdrop(groundSwatches[i].$2)),
                child: Column(
                  children: [
                    GroundSwatch(
                      Backdrop(groundSwatches[i].$2),
                      size: 30,
                      on: v == Backdrop(groundSwatches[i].$2),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      groundSwatches[i].$1,
                      style: const TextStyle(color: St.fg3, fontSize: 9),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Colours, top to bottom',
          style: TextStyle(color: St.fg3, fontSize: 10.5),
        ),
        const SizedBox(height: 3),
        WordsField(
          key: const ValueKey('ground-colours'),
          value: v == null || v.image != null || v.isNone ? '' : v.words,
          lines: 1,
          onDone: (w) {
            try {
              onPick(Backdrop.parseWords(w));
            } on FormatException {
              ctrl
                ..status = 'A ground is # colours, like #FFF6DC #FFE3A3'
                ..refresh();
            }
          },
        ),
        if (pictures.isNotEmpty) ...[
          const SizedBox(height: 8),
          const Text(
            'A picture',
            style: TextStyle(color: St.fg3, fontSize: 10.5),
          ),
          const SizedBox(height: 3),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final p in pictures)
                Chip(
                  p.split('/').last,
                  key: ValueKey('ground-image-${p.split('/').last}'),
                  on: v?.image == p,
                  onTap: () => onPick(Backdrop(const [], image: p)),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// A join: its kind, how long its scenes overlap, which way a push goes,
/// its ease, a preview, and the parts that morph across it (with the ones
/// it offers to pair by itself).
class JoinInspector extends StatelessWidget {
  /// The inspector for join [join] of [ctrl]'s film.
  const JoinInspector({super.key, required this.ctrl, required this.join});

  /// The editor.
  final EditorController ctrl;

  /// Which join.
  final int join;

  @override
  Widget build(BuildContext context) {
    final film = ctrl.film;
    if (join >= film.joins.length) return const SizedBox.shrink();
    final j = film.joins[join];
    final a = film.scenes[join], b = film.scenes[join + 1];
    final pairs = film.morphsAt(join);
    final offers = film.pairable(join);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsInspector._title(
          'Join ${join + 1} · ${a.name} → ${b.name}',
          'from ${secs(film.start(join + 1))} on the film\'s clock',
        ),
        const Head('Kind'),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final k in JoinKind.values)
              Chip(
                '${joinGlyph(k)} ${k.label}',
                key: ValueKey('join-kind-${k.word}'),
                on: j.kind == k,
                onTap: () => ctrl.setJoin(join, kind: k),
              ),
          ],
        ),
        if (!j.isCut) ...[
          const Head('Overlap'),
          Row(
            children: [
              NumberField(
                key: const ValueKey('join-length'),
                value: j.length,
                unit: ' s',
                step: 1 / film.fps,
                digits: 2,
                width: 90,
                min: 1 / film.fps,
                max: math.min(a.duration, b.duration),
                onChanged: (v) => ctrl.setJoin(join, length: v),
              ),
              const SizedBox(width: 8),
              Text(
                '${film.joinFrames(join)} frames shared',
                style: const TextStyle(color: St.fg3, fontSize: 11),
              ),
            ],
          ),
          if (j.kind == JoinKind.push) ...[
            const Head('Way'),
            Wrap(
              spacing: 4,
              children: [
                for (final w in PushWay.values)
                  Chip(
                    w.word,
                    key: ValueKey('join-way-${w.word}'),
                    on: j.way == w,
                    onTap: () => ctrl.setJoin(join, way: w),
                  ),
              ],
            ),
          ],
          const Head('Ease'),
          Wrap(
            spacing: 4,
            children: [
              for (final e in DocEase.values)
                Chip(
                  e.label,
                  key: ValueKey('join-ease-${e.key}'),
                  on: j.ease == e,
                  onTap: () => ctrl.setJoin(join, ease: e),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Btn(
                'Preview the join',
                key: const ValueKey('join-preview'),
                onTap: () => ctrl.settleFilm(
                  film.start(join + 1) + film.joinFrames(join) / film.fps / 2,
                ),
              ),
            ],
          ),
        ],
        const Head('Morphs across it'),
        if (j.isCut)
          const Text(
            'A cut has no frames for a part to fly in: give the join a '
            'length to morph.',
            style: TextStyle(color: St.fg3, fontSize: 11),
          ),
        for (final m in pairs)
          _PairRow(
            key: ValueKey('pair-${m.name}'),
            text:
                '⇄ ${m.name}: ${a.name} · ${m.from.name} → ${b.name} · ${m.to.name}',
            onUnpair: () => ctrl.unpair(m.from),
          ),
        if (pairs.isEmpty && !j.isCut)
          const Text(
            'None yet. Pick a part in either scene to pair it with its '
            'partner, or take an offer below.',
            style: TextStyle(color: St.fg3, fontSize: 11),
          ),
        if (offers.isNotEmpty) ...[
          const Head('The same part is in both'),
          for (var i = 0; i < offers.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Chip(
                'Pair ${offers[i].$1.name} → ${offers[i].$2.name}',
                key: ValueKey('pair-auto-$i'),
                onTap: () => ctrl.pairMorph(join, offers[i].$1, offers[i].$2),
              ),
            ),
        ],
      ],
    );
  }
}

class _PairRow extends StatelessWidget {
  const _PairRow({super.key, required this.text, required this.onUnpair});
  final String text;
  final VoidCallback onUnpair;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: const TextStyle(color: St.butter, fontSize: 11.5),
          ),
        ),
        Tap(
          onTap: onUnpair,
          child: const Text(
            '✕ Unpair',
            style: TextStyle(color: St.fg3, fontSize: 11),
          ),
        ),
      ],
    ),
  );
}

/// A title's span on the film's clock: when it comes on and goes off, and
/// which scenes that covers.
class TitleSpan extends StatelessWidget {
  /// The span of [title].
  const TitleSpan({super.key, required this.ctrl, required this.title});

  /// The editor.
  final EditorController ctrl;

  /// The title.
  final TextLayer title;

  @override
  Widget build(BuildContext context) {
    final film = ctrl.film;
    final end = title.to.isFinite ? title.to : film.duration;
    final over = [
      for (var i = 0; i < film.scenes.length; i++)
        if (film.start(i) < end && film.end(i) > title.from)
          film.scenes[i].name,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Head('On the film\'s clock'),
        Row(
          children: [
            const SizedBox(width: 40, child: Text('From', style: St.body)),
            NumberField(
              key: const ValueKey('title-from'),
              value: title.from,
              unit: ' s',
              step: 1 / film.fps,
              digits: 2,
              width: 80,
              min: 0,
              max: film.duration,
              onChanged: (v) => ctrl.setTitleSpan(title.id, from: v),
            ),
            const SizedBox(width: 10),
            const SizedBox(width: 24, child: Text('to', style: St.body)),
            NumberField(
              key: const ValueKey('title-to'),
              value: end,
              unit: ' s',
              step: 1 / film.fps,
              digits: 2,
              width: 80,
              min: 0,
              max: film.duration,
              onChanged: (v) => ctrl.setTitleSpan(title.id, to: v),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Over ${over.join(' and ')}',
          style: const TextStyle(color: St.fg3, fontSize: 11),
        ),
      ],
    );
  }
}

/// A part's morphs: what it is paired with across the joins either side
/// of its scene, and the parts there to pair it with.
class MorphSection extends StatelessWidget {
  /// The morphs of [part], in the scene [ctrl] edits.
  const MorphSection({super.key, required this.ctrl, required this.part});

  /// The editor.
  final EditorController ctrl;

  /// The part.
  final PartLayer part;

  @override
  Widget build(BuildContext context) {
    final film = ctrl.film;
    final i = ctrl.sceneIndex;
    final pairs = ctrl.morphsOf(part);
    Widget partners(int join, int other, String label) {
      if (other < 0 || other >= film.scenes.length) {
        return const SizedBox.shrink();
      }
      final scene = film.scenes[other];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 6),
          Text(
            '$label ${scene.name}',
            style: const TextStyle(color: St.fg3, fontSize: 10.5),
          ),
          const SizedBox(height: 3),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final p in scene.parts)
                Chip(
                  '${p.name} (${p.id})',
                  key: ValueKey('morph-${other > i ? 'to' : 'from'}-${p.id}'),
                  on: part.morph != null && p.morph == part.morph,
                  onTap: () => other > i
                      ? ctrl.pairMorph(join, part, p)
                      : ctrl.pairMorph(join, p, part),
                ),
              if (scene.parts.isEmpty)
                const Text(
                  'no parts detached there yet',
                  style: TextStyle(color: St.fg3, fontSize: 11),
                ),
            ],
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Head('Morph'),
        for (final m in pairs)
          _PairRow(
            key: ValueKey('morph-pair-${m.name}'),
            text: m.from == part
                ? '⇄ flies into ${film.scenes[m.join + 1].name} · ${m.to.name}'
                : '⇄ flies in from ${film.scenes[m.join].name} · ${m.from.name}',
            onUnpair: () => ctrl.unpair(part),
          ),
        if (pairs.isEmpty)
          Text(
            part.morph == null
                ? 'Not paired. Pick its partner in the next or the last scene: '
                      'across the join it flies and resizes to the partner\'s '
                      'spot.'
                : 'Morphs as “${part.morph}”, with no partner beside it yet.',
            style: const TextStyle(color: St.fg3, fontSize: 11),
          ),
        if (i < film.joins.length) partners(i, i + 1, 'Into'),
        if (i > 0) partners(i - 1, i - 1, 'From'),
      ],
    );
  }
}

/// Wraps [color] as `#RRGGBB` for a field.
String hexOf(Color color) => colorHex(color);
