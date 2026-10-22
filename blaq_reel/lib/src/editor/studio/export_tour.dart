// Step 6's walk through the export, scripted with real pointer events on
// a copy of the film: the Export row picked in Layers, the film seen in
// each of the four shapes, a scene nudged in 16:9 by typing into the
// Inspector, the Export dialog opened with its list of files, all but the
// chosen ones unticked, run (each in a launch of this same app, one at a
// time), its progress and its results. A picture of the window is kept
// for each step. `BLAQ_REEL_EXPORT_TOUR=<folder>` runs it; what it
// exports goes to `<folder>/export`, and `BLAQ_REEL_EXPORT_TOUR_JOBS`
// (ids, comma between) names what it runs.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../../clock/frame_clock.dart';
import '../../doc/film.dart';
import '../../export/queue.dart';
import 'tour_driver.dart';

/// The export tour.
class ExportTour extends TourDriver {
  /// The tour of [app].
  ExportTour(super.app);

  int _n = 0;

  Future<void> _step(String name) async {
    _n++;
    await shot('${'$_n'.padLeft(2, '0')}-$name');
  }

  Future<void> _tap(String key) async {
    await click((await box(ValueKey(key))).center);
    await idle();
    await frames(6);
  }

  /// Runs the tour, then quits.
  Future<void> run() async {
    try {
      await frames(20);
      await _step('open');
      await _tap('layer-export');
      await _step('export-inspector');
      for (final a in ExportAspect.values) {
        await _tap('export-preview-${a.word}');
        // The stage settles into its new frame.
        await frames(30);
        await _step('see-${a.word.replaceAll(':', 'x')}');
      }
      // Scene 2 nudged in 16:9: picked in the strip, typed in.
      await _tap('scene-card-1');
      await _tap('layer-export');
      await _tap('export-preview-16:9');
      await type(const ValueKey('export-nudge-x'), '-120');
      await idle();
      await type(const ValueKey('export-nudge-scale'), '115');
      await idle();
      // Into the scene, past the join, where the nudge shows.
      final ruler = await box(const ValueKey('ruler'));
      await click(
        Offset(
          ruler.left + ruler.width * 5 / ctrl.scene.duration,
          ruler.center.dy,
        ),
      );
      await idle();
      await frames(30);
      log['nudge'] = ctrl.nudgeOf(ExportAspect.wide, ctrl.scene.name)?.toJson();
      log['scriptHasNudge'] = ctrl.scriptText.contains('scale 115%');
      await _step('nudged-16x9');
      await _tap('export-open');
      await _step('dialog');
      final dialog = app.exportKey.currentState!;
      log['files'] = [for (final j in dialog.jobs) j.toJson()];
      final want =
          (Platform.environment['BLAQ_REEL_EXPORT_TOUR_JOBS'] ??
                  'layer-02-text-9x16')
              .split(',')
              .toSet();
      // Every file unticked by hand but the chosen ones.
      for (final j in dialog.jobs) {
        if (!want.contains(j.id)) await _tap('export-tick-${j.id}');
      }
      await _step('ticked');
      await _tap('export-run');
      var shots = 0;
      final watch = Stopwatch()..start();
      while (watch.elapsed < const Duration(minutes: 40)) {
        await FrameClock.realPause(const Duration(seconds: 2));
        await frames(2);
        final q = app.exportKey.currentState?.queue;
        if (q == null) continue;
        final running = q.runs.where((r) => r.state == JobState.running);
        if (running.isNotEmpty && running.first.progress > 0.4 && shots == 0) {
          shots++;
          await _step('rendering');
        }
        if (q.runs.isNotEmpty &&
            q.runs.every(
              (r) => r.state != JobState.running && r.state != JobState.waiting,
            )) {
          break;
        }
      }
      await frames(10);
      await _step('done');
      final q = app.exportKey.currentState!.queue!;
      log['runs'] = [
        for (final r in q.runs)
          {
            'id': r.job.id,
            'state': r.state.name,
            'message': r.message,
            'seconds': r.took.inMilliseconds / 1000,
            'probe': ?r.probe?.toJson(),
          },
      ];
      await _tap('export-close');
      await _step('closed');
    } on Object catch (e, st) {
      log['error'] = '$e\n$st';
    } finally {
      File(
        '$dir/export-tour.json',
      ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(log));
      exit(0);
    }
  }
}
