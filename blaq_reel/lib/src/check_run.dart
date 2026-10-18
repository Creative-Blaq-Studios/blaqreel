import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'check.dart';
import 'render.dart';
import 'scene.dart';
import 'stage.dart';
import 'time.dart';

/// How far the reel's clock moves between frames drawn on the way to a
/// moment, so the app's own animations and futures keep pace with it.
const _stride = Duration(milliseconds: 250);

/// How long before a press, and after it, the screen is looked at to see
/// whether the press changed it, in seconds. Looking before tells a screen
/// that is moving by itself from one the press moved.
const _pressBefore = 0.4, _pressAfter = 0.9;

/// What a check does at a moment, in the order it does it when they fall at
/// the same time: look at the screens, look for the parts an action names,
/// take the still, see what a press changed.
enum _Do { before, audit, shoot, after }

class _Step {
  final double t;
  final _Do what;
  final int moment;
  final CheckAction? action;

  _Step(this.t, this.what, this.moment, [this.action]);
}

/// Checks the mounted [r]'s reel: one still at every action's word time
/// (a narrated reel's own actions; a reel without a script has its taps
/// and named focuses), plus the first and last frames, saved in [dir] as
/// `NN-<action>-<t>s.png`, and everything the engine can tell is wrong
/// about them without anyone looking: a tap or focus whose part is not
/// on its screen, a press that changed nothing, the app stuck on its splash.
///
/// All of it is drawn in this one test process, moving forward through the
/// reel once, so it takes seconds where a render takes minutes. The
/// pictures are not the video's: the app is moved on in strides, not every
/// frame, so a long animation can be caught earlier or later than in the
/// render.
Future<CheckReport> runCheck(
  WidgetTester tester,
  ReelRenderer r, {
  required String dir,
  required String format,
}) async {
  final reel = r.reel;
  final stage = r.stage..renderScale = 1;
  final length = secondsOf(reel.playedLength);
  final frame = secondsOf(r.clock.frame);

  // The actions: the plan's, and any tap or focus the layers hold that the
  // plan does not name.
  final actions = [if (reel.narration case final plan?) ...checkActions(plan)];
  for (final found in _layerActions(reel)) {
    if (!actions.any(
      (a) => a.kind == found.kind && (a.at - found.at).abs() <= 0.08,
    )) {
      actions.add(found);
    }
  }
  final moments = checkMoments(actions, length: length, frame: frame);

  final out = Directory(dir)..createSync(recursive: true);
  for (final f in out.listSync().whereType<File>()) {
    final name = f.uri.pathSegments.last;
    if (name.endsWith('.png') ||
        name == 'index.html' ||
        name == 'report.json') {
      f.deleteSync();
    }
  }

  // Every step, in the order the reel plays.
  final steps = <_Step>[];
  for (var m = 0; m < moments.length; m++) {
    steps.add(_Step(moments[m].shot, _Do.shoot, m));
    for (final a in moments[m].actions) {
      if (a.kind != 'tap' && a.kind != 'focus') continue;
      // Just before it happens, while its part is still where it was.
      steps.add(_Step(a.at - 0.001, _Do.audit, m, a));
    }
    // Where a press is meant, the screen before it and after.
    final tap = moments[m].actions.where((a) => a.kind == 'tap').firstOrNull;
    if (tap != null) {
      steps.add(_Step(tap.at - _pressBefore, _Do.before, m, tap));
      steps.add(_Step(tap.at + _pressAfter, _Do.after, m, tap));
    }
  }
  steps.sort((a, b) {
    final c = a.t.compareTo(b.t);
    return c != 0 ? c : a.what.index.compareTo(b.what.index);
  });

  final findings = List.generate(moments.length, (_) => <CheckFinding>[]);
  final files = [
    for (var m = 0; m < moments.length; m++) checkFileName(m, moments[m]),
  ];
  void find(int m, String code, double at, String message) =>
      findings[m].add(CheckFinding(code, at, message));

  // What each screen was before a press, and the presses made.
  final before = <int, Map<(int, int), (int, int)>>{};
  final atPress = <int, Map<(int, int), (int, int)>>{};
  final pressed = <int, List<PartCheck>>{};
  final audited = <(String, int, int, int)>{};
  final onSplash = <String>{};
  final grace = reel.timeline.isEmpty
      ? 0.0
      : secondsOf(reel.played(reel.timeline.first.end)).clamp(0.0, 3.0);

  var now = Duration.zero;
  await r.seek(Duration.zero);

  Future<void> advanceTo(double seconds) async {
    final target = Duration(microseconds: (seconds * 1e6).round());
    while (now < target) {
      final next = now + _stride > target ? target : now + _stride;
      final from = reel.atVideo(now), to = reel.atVideo(next);
      await r.seek(to, step: to - from);
      now = next;
    }
  }

  for (final step in steps) {
    final t = step.t < 0 ? 0.0 : (step.t > length ? length : step.t);
    await advanceTo(t);
    final reelNow = reel.atVideo(now);
    final m = step.moment, action = step.action;
    switch (step.what) {
      case _Do.shoot:
        await r.save('$dir/${files[m]}');
        debugPrint('blaq_reel: check ${reel.name} ${files[m]}');
        if (t >= grace) {
          for (final layer in stage.splashLayers(reelNow)) {
            if (!onSplash.add(layer)) continue;
            find(
              m,
              CheckCode.splash,
              t,
              'the app is still on its splash ($layer) after the first '
              'scene',
            );
          }
        }
      case _Do.before:
        before[m] = await _prints(tester, stage, reel, reelNow);
      case _Do.audit:
        final when = reel.atVideo(_duration(action!.at));
        for (final pc in stage.checkParts(when)) {
          final id = (pc.kind, pc.scene, pc.layer, pc.at.inMicroseconds);
          if (!audited.add(id)) continue;
          final seconds = secondsOf(reel.played(pc.at));
          final target = _targetOf(moments[m], pc, seconds);
          final what = '${pc.press ? 'press' : pc.kind} on $target';
          if (!pc.found) {
            find(
              m,
              pc.kind == 'tap'
                  ? CheckCode.tapNotFound
                  : CheckCode.focusNotFound,
              seconds,
              '$what: the part was not found on screen',
            );
          } else if (!pc.onScreen) {
            find(
              m,
              pc.kind == 'tap'
                  ? CheckCode.tapOffScreen
                  : CheckCode.focusOffScreen,
              seconds,
              '$what: the part is off the screen',
            );
          } else if (pc.press) {
            pressed.putIfAbsent(m, () => []).add(pc);
          }
        }
        if (pressed.containsKey(m)) {
          atPress[m] = await _prints(tester, stage, reel, reelNow);
        }
      case _Do.after:
        final presses = pressed[m];
        if (presses == null) break;
        final was = before[m], at = atPress[m];
        final later = await _prints(tester, stage, reel, reelNow);
        for (final pc in presses) {
          final key = (pc.scene, pc.layer);
          final (a, b, c) = (was?[key], at?[key], later[key]);
          if (a == null || b == null || c == null) continue;
          // A screen that was changing before the press says nothing of it;
          // one that was moving only in what it draws (not in what it holds)
          // is judged by what it holds.
          if (a.$1 != b.$1) continue;
          final moving = a.$2 != b.$2;
          if (b.$1 != c.$1 || (!moving && b.$2 != c.$2)) continue;
          find(
            m,
            CheckCode.pressNoChange,
            secondsOf(reel.played(pc.at)),
            'press on ${_targetOf(moments[m], pc, secondsOf(reel.played(pc.at)))}'
            ' changed nothing: the screen is the same $_pressAfter s later',
          );
        }
    }
  }

  return CheckReport(
    reel: reel.name,
    format: format,
    length: length,
    stills: [
      for (var m = 0; m < moments.length; m++)
        CheckStill(
          n: m,
          file: files[m],
          name: moments[m].name,
          at: moments[m].at,
          shot: moments[m].shot,
          actions: moments[m].actions,
          findings: findings[m],
        ),
    ],
  );
}

/// What the plan calls the part [pc] looked for, from the action of
/// [moment] (of the same kind, nearest [seconds]) it came from; else the
/// screen's widget.
String _targetOf(CheckMoment moment, PartCheck pc, double seconds) {
  CheckAction? best;
  for (final a in moment.actions) {
    if (a.kind != pc.kind) continue;
    if (best == null || (a.at - seconds).abs() < (best.at - seconds).abs()) {
      best = a;
    }
  }
  return best?.target ?? pc.screen;
}

Duration _duration(double seconds) =>
    Duration(microseconds: (seconds * 1e6).round());

/// The taps and named focuses in [reel]'s layers, as actions on the
/// video's clock: for a reel with no script, and for any the script of a
/// narrated one does not name (an end card's button).
List<CheckAction> _layerActions(Reel reel) {
  final out = <CheckAction>[];
  for (final span in reel.timeline) {
    for (final layer in span.scene.layers) {
      final screen = '${span.scene.name}: ${layer.child.runtimeType}';
      for (final tap in layer.taps) {
        out.add(
          CheckAction(
            'tap',
            secondsOf(reel.played(span.start + tap.at)),
            target: screen,
            press: tap.press,
          ),
        );
      }
      for (final spot in layer.spotlights) {
        if (spot.where == null) continue;
        out.add(
          CheckAction(
            'focus',
            secondsOf(reel.played(span.start + spot.at)),
            target: screen,
          ),
        );
      }
    }
  }
  return out;
}

/// What each screen showing at [t] looks like: its structure (the widgets
/// and text on it) and a small picture of it, each as one number.
Future<Map<(int, int), (int, int)>> _prints(
  WidgetTester tester,
  ReelStageState stage,
  Reel reel,
  Duration t,
) async {
  final out = <(int, int), (int, int)>{};
  for (final span in reel.timeline) {
    if (!span.shows(t)) continue;
    for (var j = 0; j < span.scene.layers.length; j++) {
      if (!span.scene.layers[j].isScreen) continue;
      final key = (span.index, j);
      var pixels = 0;
      final boundary = stage.screenBoundary(key);
      if (boundary != null && !boundary.debugNeedsPaint) {
        pixels =
            await tester.runAsync(() async {
              final image = await boundary.toImage(pixelRatio: 0.25);
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.rawRgba,
              );
              image.dispose();
              return Object.hashAll(bytes!.buffer.asUint8List());
            }) ??
            0;
      }
      out[key] = (stage.structureOf(key), pixels);
    }
  }
  return out;
}
