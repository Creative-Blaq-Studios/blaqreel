// Step 4's film, built by hand, scripted: from a seed of one scene (the
// Invite screen on its phone, nothing else), the promo is made in the
// editor with real pointer events and words typed as the platform's text
// input sends them: grounds picked per scene, camera keys typed into the
// Inspector, widgets detached from the screens (one from a second phone),
// scenes added and renamed from the scene strip, joins picked, a title put
// on the film level and stretched across a scene boundary, the invite card
// paired to morph into the next scene, lines typed into the Script pane,
// the join previewed by scrubbing across it, then saved (and rendered).
// A picture of the window is kept for each step. `BLAQ_REEL_FILM_TOUR=
// <folder>` runs it; the film is saved as app_reels/shots/promo.reel.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../../doc/film.dart';
import '../../doc/film_evaluate.dart';
import '../../doc/layers.dart';
import 'script_tour.dart';

/// The film tour.
class FilmTour extends ScriptTour {
  /// The tour of [app].
  FilmTour(super.app);

  /// The seed it starts from: the Invite screen on its phone, alone.
  static const seed = '''scene "invite" 10s
  size 1080×1920
  fps 30

  camera

  phone invite
''';

  /// Where the film is saved.
  static const file = 'app_reels/shots/promo.reel';

  /// The words Say it hears (step 1's).
  static const words =
      "Fynbos Market R842 for groceries, Kloof Street Café R186, and Sipho's "
      'salary came in, R28,500';

  int _n = 0;

  /// A picture of the window, numbered in order.
  Future<void> step(String name) async {
    _n++;
    await shot('${'$_n'.padLeft(2, '0')}-$name');
  }

  /// Clicks the widget keyed [key], and waits for any replay.
  Future<void> tap(String key) async {
    await click((await box(ValueKey(key))).center);
    await idle();
  }

  /// Moves the scene's playhead to [t] with a click on its ruler.
  Future<void> at(double t) async {
    final ruler = await box(const ValueKey('ruler'));
    final x = ruler.left + ruler.width * t / ctrl.scene.duration;
    await click(
      Offset(x.clamp(ruler.left + 0.5, ruler.right - 0.5), ruler.center.dy),
    );
    await idle();
  }

  /// Moves the film's playhead to [t] with a click on the film's ruler.
  Future<void> atFilm(double t, {bool settle = true}) async {
    final ruler = await box(const ValueKey('film-ruler'));
    final x = ruler.left + ruler.width * t / ctrl.film.duration;
    await click(
      Offset(x.clamp(ruler.left + 0.5, ruler.right - 0.5), ruler.center.dy),
    );
    await idle();
  }

  /// Types camera values into the Inspector at the playhead: turn, tilt,
  /// distance and aim y (aim x when given), keying the rows they are on.
  Future<void> camera(
    double yaw,
    double pitch,
    double distance,
    double aimY, {
    double? aimX,
    bool cinematic = false,
  }) async {
    await tap('layer-camera');
    await type(const ValueKey('v-camera-yaw'), _w(yaw));
    await type(const ValueKey('v-camera-pitch'), _w(pitch));
    await type(const ValueKey('v-camera-distance'), _w(distance));
    if (!ctrl.keyedHere('Target')) await tap('diamond-camera-Target');
    if (aimX != null) await type(const ValueKey('v-camera-targetX'), _w(aimX));
    await type(const ValueKey('v-camera-targetY'), _w(aimY));
    if (!ctrl.keyedHere('Lens')) await tap('diamond-camera-Lens');
    if (cinematic) await tap('ease-cinematic');
    await idle();
  }

  static String _w(double v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

  /// The centre of the app's widget [type] on phone [phone]'s screen, in
  /// the window.
  Offset onPhone(String phone, String screen, String type) {
    final stage = find(ValueKey('$phone:$screen'))!;
    final e = findType(type, within: stage);
    final box = e!.findRenderObject()! as RenderBox;
    return box.localToGlobal(box.size.center(Offset.zero));
  }

  /// Detaches the first [type] on phone [phone] at the playhead.
  Future<PartLayer> detachOn(String phone, String screen, String type) async {
    await tap('layer-$phone');
    await tap('detach');
    final at = onPhone(phone, screen, type);
    await hover(at);
    await click(at);
    await frames(3);
    await step('detach-$type');
    await tap('detach-$type-0');
    return ctrl.scene.parts.last;
  }

  /// Sets part [p]'s position at the playhead by typing x, y, z.
  Future<void> moveTo(PartLayer p, double x, double y, double z) async {
    await tap('layer-${p.id}');
    await type(ValueKey('v-${p.id}-x'), _w(x));
    await type(ValueKey('v-${p.id}-y'), _w(y));
    await type(ValueKey('v-${p.id}-z'), _w(z));
    await idle();
  }

  /// Types [more] at the end of the script's line that holds [needle].
  Future<void> addToLine(String needle, String more) async {
    final text = ctrl.scriptText;
    final i = text.indexOf(needle);
    if (i < 0) throw StateError('no line holds “$needle”');
    await caretAtEndOf(i);
    await typeChars(more);
    await settleTyping();
  }

  /// Runs the tour, writes `film-tour.json`, and quits.
  @override
  Future<void> run() async {
    try {
      await frames(20);
      await step('seed');

      // ── Scene 1: the Invite screen, standing on butter ──────────────
      await tap('layer-ground');
      await tap('ground-swatch-0');
      await step('invite-ground');
      await at(0);
      await camera(28, 14, 31, 0.3, cinematic: true);
      await at(3.5);
      await camera(12, 4, 25, 0.55, cinematic: true);
      await at(10);
      await camera(0, 0, 23, 0.8);
      await step('invite-camera');
      await at(0);
      final card = await detachOn('phone', 'invite', 'AppCard');
      log['inviteCard'] = card.id;
      await step('invite-card-detached');

      // ── Scene 2: Say it, from the strip; the file becomes a film ────
      await tap('scene-add');
      await step('new-scene-screens');
      await tap('new-scene-say-it-live');
      await doubleClick((await box(const ValueKey('scene-card-1'))).center);
      await type(const ValueKey('scene-name'), 'say-it', number: false);
      await idle();
      await doubleClick((await box(const ValueKey('film-name'))).center);
      await type(
        const ValueKey('film-name-field'),
        'khumio-promo',
        number: false,
      );
      await idle();
      await tap('layer-ground');
      await type(const ValueKey('scene-length'), '12');
      await tap('ground-swatch-1');
      await step('say-it-added');
      await at(0);
      await camera(0, 0, 23, 0.8);
      await at(2.4);
      await tap('layer-camera');
      await tap('diamond-camera-Orbit');
      await tap('diamond-camera-Target');
      await at(4);
      await camera(-22, 8, 22.5, 0.9, aimX: 0.15, cinematic: true);
      await step('say-it-camera');
      // The transcript lifts and types, as in step 1, 2.8 s later.
      await at(4);
      final transcript = await detachOn(
        'phone',
        'say-it-live',
        'SayItTranscript',
      );
      await at(5.6);
      await moveTo(transcript, -40, -110, 170);
      await at(7.2);
      await moveTo(transcript, 30, -200, 230);
      await at(4.6);
      await tap('add-type');
      await type(
        ValueKey('action-text-${transcript.id}-0'),
        words,
        number: false,
      );
      await idle();
      await type(ValueKey('action-length-${transcript.id}-0'), '1.8');
      await idle();
      // Its bends, typed into the script.
      await addToLine('at 4s move 0 0 0', ' out 0 -10 120');
      await addToLine('at 5.6s move -40 -110 170', ' bend 70 -60 40');
      await addToLine('at 7.2s move 30 -200 230', ' in -40 30 -20');
      await at(5.6);
      await step('say-it-transcript');
      // The invite card as the hero: a second phone, the Invite screen,
      // in front, its card detached, the phone hidden.
      await at(0);
      await tap('add-phone');
      await tap('new-phone-invite');
      await step('second-phone');
      final hero = await detachOn('phone-1', 'invite', 'AppCard');
      await tap('eye-phone-1');
      await at(0);
      await moveTo(hero, 0, 0, 300);
      await type(ValueKey('v-${hero.id}-scale'), '175');
      await at(1.8);
      await moveTo(hero, 0, 0, 300);
      await at(2.8);
      await moveTo(hero, 0, -1500, 300);
      await tap('ease-cinematic');
      await at(0.4);
      await step('say-it-hero');

      // ── Scene 3: Goals ──────────────────────────────────────────────
      await tap('scene-add');
      await tap('new-scene-goals');
      await tap('layer-ground');
      await type(const ValueKey('scene-length'), '9.4');
      await tap('ground-swatch-2');
      await at(0);
      await camera(-24, 10, 27, 0.4, cinematic: true);
      await at(4);
      await camera(-8, 4, 23, 0.7, cinematic: true);
      await at(9.4);
      await camera(6, 2, 22, 0.8);
      await at(1.6);
      final goal = await detachOn('phone', 'goals', '_LeadGoalCard');
      await at(3.2);
      await moveTo(goal, 0, -40, 150);
      await tap('ease-spring');
      await at(9.4);
      await moveTo(goal, 0, -50, 160);
      await addToLine('at 1.6s move 0 0 0', ' out 0 -20 80');
      await at(2.4);
      await tap('add-text');
      await type(
        const ValueKey('words-text-0'),
        'Goals you reach together.',
        number: false,
      );
      await at(0);
      await type(const ValueKey('v-text-0-y'), '-390');
      await at(3.5);
      await step('goals');

      // ── The joins ───────────────────────────────────────────────────
      await tap('join-chip-0');
      await tap('join-kind-crossfade');
      await step('join-crossfade');
      await tap('join-chip-1');
      await tap('join-kind-push');
      await type(const ValueKey('join-length'), '0.6');
      await idle();
      await step('join-push');

      // ── The film level: its ground, and a title across two scenes ───
      await tap('layer-film-ground');
      await tap('ground-swatch-5');
      await atFilm(0.8);
      await tap('add-title');
      await type(
        const ValueKey('words-title-0'),
        'Share a wallet. Then just say it.',
        number: false,
      );
      await idle();
      await step('title-added');
      final title = ctrl.film.titles.single;
      final lanes =
          (find(const ValueKey('lane-titles'))!.findRenderObject()!
              as RenderBox);
      final pps = lanes.size.width / ctrl.film.duration;
      final edge = await box(const ValueKey('title-title-0-to'));
      await drag(edge.center, edge.center + Offset((13.6 - title.to) * pps, 0));
      await idle();
      log['titleSpan'] = [title.from, title.to];
      await step('title-stretched');
      await atFilm(13.0);
      await tap('layer-title-0');
      await tap('preset-Fade out');
      await step('title-fade-out');

      // ── The morph: the invite card into the hero's spot ─────────────
      await tap('scene-card-0');
      await tap('layer-${card.id}');
      await step('morph-offer');
      await tap('morph-to-${hero.id}');
      log['morphs'] = [for (final m in ctrl.film.morphs) '$m'];
      await step('morph-paired');

      // ── Preview the join: scrub across it ───────────────────────────
      await tap('join-chip-0');
      await tap('join-preview');
      await step('join-preview');
      final s1 = ctrl.film.start(1);
      final k = ctrl.film.joinFrames(0) / ctrl.film.fps;
      final scrub = <Map<String, Object?>>[];
      for (final (i, f) in [(0, 0.0), (1, 0.33), (2, 0.66), (3, 1.0)]) {
        final t = s1 + (k - 1 / ctrl.film.fps) * f;
        await atFilm(t);
        final st = evaluateFilm(ctrl.film, ctrl.filmT);
        scrub.add({
          't': ctrl.filmT,
          'scenes': [for (final s in st.scenes) s.index],
          'morph': st.morphs.isEmpty ? null : st.morphs.single.progress,
          'quadFrom': _quad(st, true),
          'quadTo': _quad(st, false),
        });
        await step('scrub-join-$i');
      }
      log['scrubAcrossJoin'] = scrub;
      await atFilm(20.85);
      await step('scrub-push');

      // ── Save; read back ─────────────────────────────────────────────
      await tap('save');
      final saved = File(ctrl.path).readAsStringSync();
      final back = FilmDoc.fromScript(saved);
      log['savedEqualsEdited'] = back.encode() == ctrl.film.encode();
      log['frames'] = ctrl.film.frames;
      log['seconds'] = ctrl.film.duration;
      log['scenes'] = [
        for (var i = 0; i < ctrl.film.scenes.length; i++)
          {
            'name': ctrl.film.scenes[i].name,
            'start': ctrl.film.start(i),
            'length': ctrl.film.scenes[i].duration,
          },
      ];
      log['joins'] = [for (final j in ctrl.film.joins) j.toJson()];
      final target = app.widget.target;
      if (target != null && File(target).existsSync() && target != ctrl.path) {
        log['sameAsTarget'] = FilmDoc.load(target).encode() == back.encode();
      }
      await step('saved');
      final renderToo =
          const String.fromEnvironment('BLAQ_REEL_TOUR_RENDER') == '1' ||
          Platform.environment['BLAQ_REEL_TOUR_RENDER'] == '1';
      if (renderToo) {
        final watch = Stopwatch()..start();
        await click((await box(const ValueKey('render'))).center);
        await frames(3);
        await step('rendering');
        while (app.rendering && watch.elapsed < const Duration(minutes: 20)) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
        await frames(3);
        log['render'] = {
          'status': ctrl.status,
          'seconds': watch.elapsedMilliseconds / 1000,
        };
        await step('rendered');
      }
      log['ok'] = true;
    } on Object catch (e, st) {
      log['error'] = '$e\n$st';
      try {
        await shot('zz-error');
      } on Object {
        // The picture is a courtesy.
      }
    }
    File(
      '$dir/film-tour.json',
    ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(log));
    debugPrint('blaq_reel editor: film tour done: ${jsonEncode(log)}');
    exit(log['ok'] == true ? 0 : 1);
  }

  List<List<double>>? _quad(FilmState st, bool from) {
    if (st.morphs.isEmpty) return null;
    final m = st.morphs.single;
    final h = app.filmHandle.scene(from ? m.pair.join : m.pair.join + 1);
    final q = h?.quad(from ? m.pair.from.id : m.pair.to.id);
    return q == null
        ? null
        : [
            for (final p in q) [p.dx, p.dy],
          ];
  }
}
