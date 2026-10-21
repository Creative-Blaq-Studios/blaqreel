// The Sound lanes of the film timeline (step 5), on the film's clock:
//
// - Music: each clip with its waveform, its fades drawn as ramps and its
//   level dipping under the voice-over. Drag it to move it, its ends to
//   trim it, the small squares at its top corners to set its fades.
// - Cues: a marker per cue (a typing cue's clicks as ticks after it). A
//   suggested cue has a dashed guide at the moment it came from, and snaps
//   back onto it within 8 points (hold ⌘ to place it freely). Suggestions
//   the film does not hold show hollow: click one to restore it.
// - Voice: each line as a bar as long as its take (a guess, dimmed, until
//   it is voiced), its words ticked in it. Drag it to move it.
//
// A click picks a sound for the inspector (sound_panel.dart).
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../doc/film.dart';
import '../../sound/plan.dart';
import '../../sound/suggest.dart';
import 'controller.dart';
import 'sound_edit.dart';
import 'ui.dart';

/// The three Sound lanes, with their names in a column [names] wide, at
/// [pps] points a film second.
class SoundLanes extends StatefulWidget {
  /// The lanes of [ctrl]'s film.
  const SoundLanes({
    super.key,
    required this.ctrl,
    required this.pps,
    required this.names,
  });

  /// The editor.
  final EditorController ctrl;

  /// Points a second.
  final double pps;

  /// The names column's width.
  final double names;

  @override
  State<SoundLanes> createState() => _SoundLanesState();
}

class _SoundLanesState extends State<SoundLanes> {
  SoundEditor get _ed => soundEditorOf(widget.ctrl);
  FilmDoc get _film => widget.ctrl.film;
  double _x(double t) => t * widget.pps;

  double _from = 0, _to = 0, _fade = 0;

  @override
  Widget build(BuildContext context) {
    final placed = _film.sounds;
    return Column(
      key: const ValueKey('lane-sound'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _row('Music', 'lane-music', 30, [
          for (final p in placed)
            if (p.clip is MusicClip) _music(p),
        ]),
        _row('Cues', 'lane-cues', 18, [
          for (final s in _ed.missing) _ghost(s),
          for (final p in placed)
            if (p.clip is CueClip) ..._cue(p),
          if (_ed.snapNote != null)
            Positioned(
              right: 4,
              top: 2,
              child: Text(
                'Snapped to ${_ed.snapNote} · ⌘ to place freely',
                style: const TextStyle(color: St.butter, fontSize: 9),
              ),
            ),
        ]),
        _row('Voice', 'lane-voice', 18, [
          for (final p in placed)
            if (p.clip is VoiceClip) _voice(p),
        ]),
      ],
    );
  }

  Widget _row(String name, String key, double h, List<Widget> children) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: SizedBox(
          height: h,
          child: Row(
            children: [
              SizedBox(
                width: widget.names,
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
                  child: Stack(clipBehavior: Clip.hardEdge, children: children),
                ),
              ),
            ],
          ),
        ),
      );

  SoundRef _ref(PlacedSound p) => SoundRef(p.kind, p.scene, p.index);

  bool _on(SoundRef r) => widget.ctrl.selected == 'sound' && _ed.picked == r;

  // ── Music ────────────────────────────────────────────────────────────

  Widget _music(PlacedSound p) {
    final m = p.clip as MusicClip;
    final r = _ref(p);
    final off = _ed.offset(p.scene);
    final end = off + _ed.musicEnd(p.scene, m);
    final x0 = _x(p.start), w = math.max(8.0, _x(end) - x0);
    final on = _on(r);
    final duck = _duckOf(m);
    Widget handle(String side) => DragBox(
      key: ValueKey('music-${r.id}-$side'),
      cursor: SystemMouseCursors.resizeLeftRight,
      onStart: () {
        _from = m.from;
        _to = end - off;
        widget.ctrl.beginEdit();
        _ed.pick(r);
      },
      onDrag: (dx) => side == 'head'
          ? _ed.trimMusicHead(r, _from + dx / widget.pps)
          : _ed.trimMusicTail(r, _to + dx / widget.pps),
      onEnd: widget.ctrl.endEdit,
      child: const SizedBox(width: 6, height: double.infinity),
    );
    Widget fade(String side) => DragBox(
      key: ValueKey('music-${r.id}-fade-$side'),
      cursor: SystemMouseCursors.resizeLeftRight,
      onStart: () {
        _fade = side == 'in' ? m.fadeIn : m.fadeOut;
        widget.ctrl.beginEdit();
        _ed.pick(r);
      },
      onDrag: (dx) => side == 'in'
          ? _ed.setFade(r, fadeIn: _fade + dx / widget.pps)
          : _ed.setFade(r, fadeOut: _fade - dx / widget.pps),
      onEnd: widget.ctrl.endEdit,
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: St.butter,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
    return Positioned(
      left: x0,
      width: w,
      top: 1,
      bottom: 1,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF1E2A2E),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: on ? St.accent : St.line),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: DragBox(
                key: ValueKey('music-${r.id}'),
                onStart: () {
                  _from = m.from;
                  widget.ctrl.beginEdit();
                  _ed.pick(r);
                },
                onDrag: (dx) => _ed.moveMusic(r, _from + dx / widget.pps),
                onEnd: widget.ctrl.endEdit,
                onTap: () => _ed.pick(r),
                child: CustomPaint(
                  painter: _Waveform(
                    peaks: _ed.peaks(m.file),
                    trimIn: m.trimIn,
                    seconds: end - p.start,
                    fadeIn: m.fadeIn,
                    fadeOut: m.fadeOut,
                    pps: widget.pps,
                    duck: [
                      for (final d in duck)
                        [
                          d.$1 - p.start,
                          d.$2 - p.start,
                          d.$3 - p.start,
                          d.$4 - p.start,
                        ],
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12, top: 1),
                    child: Text(
                      '♪ ${m.file.split('/').last} · ${m.gain}dB'
                      '${m.duck ? ' · ducks' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: St.fg,
                        fontSize: 8.5,
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(left: 0, top: 0, bottom: 0, child: handle('head')),
            Positioned(right: 0, top: 0, bottom: 0, child: handle('tail')),
            Positioned(
              left: math.min(w - 8, math.max(0, _x(m.fadeIn) - 4)),
              top: 0,
              child: fade('in'),
            ),
            Positioned(
              right: math.min(w - 8, math.max(0, _x(m.fadeOut) - 4)),
              top: 0,
              child: fade('out'),
            ),
          ],
        ),
      ),
    );
  }

  /// When music [m] is held down under the voice, in film seconds: (falls
  /// from, is down by, starts back, is back by).
  List<(double, double, double, double)> _duckOf(MusicClip m) {
    if (!m.duck) return const [];
    final lines = [
      for (final p in _film.sounds)
        if (p.clip case final VoiceClip v when _ed.take(v) != null)
          for (final w in _ed.take(v)!.words)
            (p.start + w.start, p.start + w.end),
    ];
    if (lines.isEmpty) return const [];
    lines.sort((a, b) => a.$1.compareTo(b.$1));
    final out = <(double, double, double, double)>[];
    var (a, b) = lines.first;
    for (final (s, e) in lines.skip(1)) {
      if (s - b < 0.95) {
        b = math.max(b, e);
      } else {
        out.add((a - 0.2, a, b, b + 0.5));
        (a, b) = (s, e);
      }
    }
    out.add((a - 0.2, a, b, b + 0.5));
    return out;
  }

  // ── Cues ─────────────────────────────────────────────────────────────

  List<Widget> _cue(PlacedSound p) {
    final c = p.clip as CueClip;
    final r = _ref(p);
    final off = p.scene < 0 ? 0.0 : _film.start(p.scene);
    final x = _x(p.start);
    final on = _on(r);
    final origin = _ed.originAt(p.scene, c);
    final times = cueTimes(_film, p.scene, c);
    return [
      if (origin != null)
        Positioned(
          left: _x(origin) - 0.5,
          top: 0,
          bottom: 0,
          child: const CustomPaint(
            painter: _Dashes(vertical: true),
            size: Size(1, double.infinity),
          ),
        ),
      if (origin != null && (_x(origin) - x).abs() > 1)
        Positioned(
          left: math.min(_x(origin), x),
          width: (_x(origin) - x).abs(),
          top: 8.5,
          height: 1,
          child: const CustomPaint(painter: _Dashes(vertical: false)),
        ),
      for (final t in times.skip(1))
        Positioned(
          left: _x(off + t),
          top: 6,
          height: 6,
          width: 1,
          child: ColoredBox(color: St.butter.withValues(alpha: 0.6)),
        ),
      Positioned(
        left: x - 4,
        top: 3,
        width: 8,
        height: 12,
        child: DragBox(
          key: ValueKey('cue-${r.id}'),
          cursor: SystemMouseCursors.resizeLeftRight,
          onStart: () {
            _from = p.start;
            widget.ctrl.beginEdit();
            _ed.pick(r);
          },
          onDrag: (dx) {
            _ed.moveCue(r, _from + dx / widget.pps, pps: widget.pps);
          },
          onEnd: () {
            widget.ctrl.endEdit();
            _ed.snapNote = null;
            setState(() {});
          },
          onTap: () => _ed.pick(r),
          child: Container(
            decoration: BoxDecoration(
              color: on ? St.accent : (c.auto ? St.butter : St.mint),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    ];
  }

  Widget _ghost(SuggestedCue s) {
    final x = _x(s.scene < 0 ? s.at : _film.start(s.scene) + s.at);
    return Positioned(
      left: x - 4,
      top: 3,
      width: 8,
      height: 12,
      child: Tap(
        key: ValueKey('cue-ghost-${s.origin}'),
        onTap: () => _ed.restore([s]),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(2),
            border: Border.all(color: St.butter.withValues(alpha: 0.7)),
          ),
        ),
      ),
    );
  }

  // ── Voice ────────────────────────────────────────────────────────────

  Widget _voice(PlacedSound p) {
    final v = p.clip as VoiceClip;
    final r = _ref(p);
    final take = _ed.take(v);
    final len = _ed.voiceLength(v);
    final on = _on(r);
    final busy = _ed.voicing.contains(SoundSources.takeKey(v));
    return Positioned(
      left: _x(p.start),
      width: math.max(10, _x(len)),
      top: 1,
      bottom: 1,
      child: DragBox(
        key: ValueKey('voice-${r.id}'),
        onStart: () {
          _from = p.start;
          widget.ctrl.beginEdit();
          _ed.pick(r);
        },
        onDrag: (dx) => _ed.moveVoice(r, _from + dx / widget.pps),
        onEnd: widget.ctrl.endEdit,
        onTap: () => _ed.pick(r),
        child: Container(
          decoration: BoxDecoration(
            color: take == null
                ? St.raise
                : St.accent.withValues(alpha: on ? 0.55 : 0.32),
            borderRadius: BorderRadius.circular(3),
            border: Border.all(
              color: on ? St.accent : (take == null ? St.line : St.accent),
            ),
          ),
          child: Stack(
            children: [
              if (take != null)
                for (final w in take.words)
                  Positioned(
                    left: _x(w.start),
                    top: 0,
                    bottom: 0,
                    width: 1,
                    child: ColoredBox(color: St.fg.withValues(alpha: 0.25)),
                  ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  '${busy
                      ? '… '
                      : take == null
                      ? '○ '
                      : ''}“${v.text}”',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: take == null ? St.fg2 : St.fg,
                    fontSize: 8.5,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A dashed line along its box.
class _Dashes extends CustomPainter {
  const _Dashes({required this.vertical});

  final bool vertical;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = St.butter.withValues(alpha: 0.7)
      ..strokeWidth = 1;
    final n = vertical ? size.height : size.width;
    for (var a = 0.0; a < n; a += 4) {
      final b = math.min(n, a + 2);
      vertical
          ? canvas.drawLine(Offset(0.5, a), Offset(0.5, b), paint)
          : canvas.drawLine(Offset(a, 0.5), Offset(b, 0.5), paint);
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => old.vertical != vertical;
}

/// A music clip's waveform, from its file's [peaks] (every 10 ms) starting
/// [trimIn] seconds in, for [seconds], with its fades as ramps and its
/// level line dipping where it ducks ([duck], seconds from its start).
class _Waveform extends CustomPainter {
  _Waveform({
    required this.peaks,
    required this.trimIn,
    required this.seconds,
    required this.fadeIn,
    required this.fadeOut,
    required this.pps,
    required this.duck,
  });

  final List<double>? peaks;
  final double trimIn, seconds, fadeIn, fadeOut, pps;
  final List<List<double>> duck;

  double _level(double t) {
    var g = 1.0;
    if (fadeIn > 0 && t < fadeIn) g *= t / fadeIn;
    if (fadeOut > 0 && t > seconds - fadeOut) g *= (seconds - t) / fadeOut;
    for (final d in duck) {
      final down = t <= d[0] || t >= d[3]
          ? 0.0
          : t < d[1]
          ? (t - d[0]) / (d[1] - d[0])
          : t <= d[2]
          ? 1.0
          : (d[3] - t) / (d[3] - d[2]);
      g *= 1 - 0.75 * down;
    }
    return g.clamp(0, 1).toDouble();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2 + 3;
    final half = size.height / 2 - 4;
    final p = peaks;
    if (p != null && p.isNotEmpty) {
      final bars = Paint()
        ..color = const Color(0xFF6FC3D6).withValues(alpha: 0.75)
        ..strokeWidth = 1;
      for (var x = 0.0; x < size.width; x += 2) {
        final t = x / pps;
        final i = ((trimIn + t) * 100).floor();
        if (i < 0 || i >= p.length) continue;
        var peak = 0.0;
        final span = math.max(1, (2 / pps * 100).ceil());
        for (var k = 0; k < span && i + k < p.length; k++) {
          peak = math.max(peak, p[i + k]);
        }
        final h = math.max(0.5, peak * half * _level(t));
        canvas.drawLine(Offset(x, mid - h), Offset(x, mid + h), bars);
      }
    }
    // The level: fades and ducking.
    final line = Path();
    for (var x = 0.0; x <= size.width; x += 2) {
      final y = mid + half - _level(x / pps) * (half * 2);
      x == 0 ? line.moveTo(x, y) : line.lineTo(x, y);
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = St.butter.withValues(alpha: 0.8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_Waveform old) =>
      old.peaks != peaks ||
      old.trimIn != trimIn ||
      old.seconds != seconds ||
      old.fadeIn != fadeIn ||
      old.fadeOut != fadeOut ||
      old.pps != pps ||
      old.duck.length != duck.length;
}
