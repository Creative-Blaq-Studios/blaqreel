// A film stepped a frame at a time on the frame clock, as a render draws
// it: what the scenes' action clips have done by a frame's time reaches
// their apps, the stage moves to it, and it settles; a scene first shown is
// found and read before the frame counts. One place for it, so the render
// app and a film drawn in a browser step a film the same way.
//
// Nothing here touches a file or a process, so it compiles for the web.
import 'package:flutter/widgets.dart';

import '../clock/frame_clock.dart';
import '../doc/film.dart';
import '../media.dart' show ReelImage;
import '../time.dart';
import 'film_stage.dart';

/// Steps a film's frames on the frame clock.
class FilmFrames {
  /// A stepper for [film], shown by a stage whose handle is [handle] and
  /// whose time is [time]. The film and the handle are read each frame: a
  /// stage mounted again has a new handle.
  FilmFrames({
    required this.film,
    required this.handle,
    required this.time,
    this.before,
    this.warn,
  });

  /// The film drawn.
  final FilmDoc Function() film;

  /// The stage's handle.
  final FilmStageHandle Function() handle;

  /// The stage's time.
  final ValueNotifier<Duration> time;

  /// Called before each frame is drawn: throws to stop the render (the
  /// command that asked for it went away).
  final void Function()? before;

  /// Hears a warning line for the render's log: a part left out because
  /// it matched nothing on its screen.
  final void Function(String line)? warn;

  /// The frame this run of frames started on: 0 for a film, and the first
  /// frame of a stills run, which starts where a later scene first shows.
  /// A scene that started before it (the one still leaving, at that join)
  /// is mounted without its own actions having played, so a part its
  /// screen draws only after them (a row made by what was typed) is not
  /// there. It is left out for those frames without a word: no still is
  /// taken while such a scene shows, and the film itself draws it.
  int runFrom = 0;

  /// The frame clock.
  FrameClock get clock => FrameClock.instance;

  /// How long a scene's due parts are looked for before one that matches
  /// nothing is left out.
  static const partWait = Duration(seconds: 10);

  /// Draws frame [n]: what its scenes' action clips have done by then
  /// reaches their apps, the stage moves to it, and it settles. A scene
  /// first shown on it is found and read first, then acted on again.
  ///
  /// [sub] draws it that many frames from its own moment (one of a motion
  /// blur's drawings). Returns how many times the frame was drawn again.
  Future<int> frame(int n, [double sub = 0]) async {
    before?.call();
    final film = this.film();
    // (Never before the film starts: the clock only runs forward, and the
    // first frame's earliest drawings would fall before 0 s.)
    var t =
        film.frameAt(n) +
        Duration(microseconds: (sub * 1e6 / film.fps).round());
    if (t < Duration.zero) t = Duration.zero;
    clock.inApp(() {
      handle().act(secondsOf(t));
      time.value = t;
    });
    await clock.step(t);
    var redraws = await clock.settle();
    // Pictures first shown on this frame (a device clip's frames) are
    // decoded before it is captured, so none is caught still blank.
    while (ReelImage.hasPending) {
      await ReelImage.decodePending();
      await clock.redraw();
      redraws += 1 + await clock.settle();
    }
    // A scene just mounted, or a part due at its lift on this frame that is
    // not found and read yet: found first, then acted on again.
    if (handle().takeMounted() || !handle().ready) {
      redraws += await ready();
      clock.inApp(() {
        handle().act(secondsOf(t));
        handle().refresh();
      });
      await clock.redraw();
      redraws += 1 + await clock.settle();
    }
    return redraws;
  }

  /// Draws the frame again until every scene showing has found its parts
  /// and read their grounds, then twice more so their copies are laid out.
  ///
  /// A part still matching no widget after [partWait] (and at least 30
  /// drawings, for a slow machine) is left out, with a warning, and the
  /// film goes on: every such part of a film is named in one render,
  /// where stopping named one a render. A stage that is still not ready
  /// after that (a ground never read, a phone never drawn) stops it.
  Future<int> ready() async {
    var redraws = 0;
    var gaveUp = false;
    var lateLeft = false;
    final watch = Stopwatch()..start();
    while (!handle().ready) {
      // See [runFrom]: nothing to wait for, and nothing to warn of.
      if (!lateLeft && redraws >= 3 && runFrom > 0) {
        lateLeft = true;
        final film = this.film();
        var left = 0;
        for (final i in handle().shown) {
          if (film.startFrame(i) < runFrom) {
            left += handle().scene(i)?.giveUp().length ?? 0;
          }
        }
        if (left > 0) continue;
      }
      final timedOut = watch.elapsed > partWait && redraws >= 30;
      // A scene mounted again (the warm-up's pass, then the film's)
      // waiting only for parts already left out leaves them out at once.
      if (timedOut || (!gaveUp && redraws >= 3 && _waitingOnlyForKnown())) {
        final film = this.film();
        final left = [
          for (final i in handle().shown)
            for (final w in handle().scene(i)?.giveUp() ?? const <String>[])
              (film.scenes[i].name, w),
        ];
        if (left.isNotEmpty && !gaveUp) {
          gaveUp = true;
          for (final (scene, why) in left) {
            if (_leftOut.add('$scene: $why')) {
              warn?.call(
                'warning: scene "$scene": $why, so it is left out of the '
                'film: check its type and #n against `screens`',
              );
            }
          }
          watch.reset();
          continue;
        }
        if (!timedOut) continue;
        // Only what is still missing, not every part of the scenes showing.
        final missing = [
          for (final i in handle().shown)
            for (final w in handle().scene(i)?.waitingFor() ?? const <String>[])
              '${film.scenes[i].name}: $w',
        ];
        throw StateError(
          'a scene never got ready in ${partWait.inSeconds} s: '
          '${missing.isEmpty ? 'the stage never said it was ready' : missing.join('; ')}',
        );
      }
      await FrameClock.realPause(const Duration(milliseconds: 4));
      await clock.redraw();
      redraws += 1 + await clock.settle();
    }
    for (var k = 0; k < 2; k++) {
      clock.inApp(handle().refresh);
      await clock.redraw();
      redraws += 1 + await clock.settle();
    }
    return redraws;
  }

  /// The parts left out so far, as `<scene>: <why>`: each is warned of
  /// once, and not waited for again.
  final _leftOut = <String>{};

  /// Whether every scene showing waits only for parts left out before.
  bool _waitingOnlyForKnown() {
    if (_leftOut.isEmpty) return false;
    final film = this.film();
    final waiting = [
      for (final i in handle().shown)
        for (final w in handle().scene(i)?.waitingFor() ?? const <String>[])
          '${film.scenes[i].name}: $w',
    ];
    return waiting.isNotEmpty && waiting.every(_leftOut.contains);
  }

  /// What frame [n] (at [t]) showed, for a render's report: the scenes on
  /// it and, for each part, where it was and whether it was found. [solo]
  /// is the one scene an export's clip draws.
  Map<String, Object?> check(int n, Duration t, {int? solo}) {
    final film = this.film();
    final s = secondsOf(t);
    final state = filmStateAt(film, s, solo: solo);
    List<List<double>>? quad(List<Offset>? q) => q == null
        ? null
        : [
            for (final p in q) [p.dx, p.dy],
          ];
    return {
      'frame': n,
      't': s,
      if (state.join != null) 'join': state.join,
      if (state.join != null) 'progress': state.progress,
      'scenes': [
        for (final sh in state.scenes)
          {
            'scene': film.scenes[sh.index].name,
            'local': sh.local,
            if (!sh.still) ...{
              'opacity': sh.opacity,
              'dx': sh.dx,
              'dy': sh.dy,
              'scale': sh.scale,
            },
            if (sh.carried.isNotEmpty) 'carried': sh.carried.toList(),
            'parts': {
              for (var i = 0; i < film.scenes[sh.index].parts.length; i++)
                film.scenes[sh.index].parts[i].id: () {
                  final h = handle().scene(sh.index);
                  final part = film.scenes[sh.index].parts[i];
                  final texts = h?.texts(i);
                  return {
                    'quad': quad(h?.quad(part.id)),
                    'same': texts == null ? null : texts.$1 == texts.$2,
                    // Matched to a widget on its screen yet.
                    'found': h?.kindOf(i) != null,
                    // Left out with a warning that named it: said once.
                    if (h?.leftOut(i) ?? false) 'leftOut': true,
                  };
                }(),
            },
          },
      ],
      if (state.morphs.isNotEmpty)
        'morphs': [
          for (final m in state.morphs)
            {
              'name': m.pair.name,
              'progress': m.progress,
              'from': quad(handle().scene(m.pair.join)?.quad(m.pair.from.id)),
              'to': quad(handle().scene(m.pair.join + 1)?.quad(m.pair.to.id)),
            },
        ],
    };
  }
}
