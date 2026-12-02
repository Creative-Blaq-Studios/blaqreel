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

  /// The frame clock.
  FrameClock get clock => FrameClock.instance;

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
  Future<int> ready() async {
    var redraws = 0;
    final watch = Stopwatch()..start();
    while (!handle().ready) {
      if (watch.elapsed > const Duration(seconds: 20)) {
        final film = this.film();
        // Only what is still missing: the part that matched nothing, not
        // every part of the scenes showing.
        final missing = [
          for (final i in handle().shown)
            for (final w in handle().scene(i)?.waitingFor() ?? const <String>[])
              '${film.scenes[i].name}: $w',
        ];
        throw StateError(
          'a scene never found its parts in 20 s: '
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
