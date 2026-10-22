// Step 5's sound, put on the promo in the editor, scripted: with real
// pointer events and words typed as the platform's text input sends them,
// a music bed is added and its fade dragged, the suggested cues are taken,
// one is dragged off its action and back (it snaps), one swapped and
// swapped back, one deleted and restored from its hollow marker, a line of
// voice-over is added at the playhead, its words typed, and voiced by
// Kokoro; the playhead is moved into it to see its caption, Play is
// pressed to hear it, and the film is saved (and, with
// BLAQ_REEL_TOUR_RENDER=1, rendered). A picture of the window is kept for
// each step. `BLAQ_REEL_SOUND_TOUR=<folder>` runs it on the shot named.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../../doc/film.dart';
import '../../sound/plan.dart';
import '../../sound/voice_takes.dart';
import 'film_tour.dart';
import 'sound_edit.dart';

/// The sound tour.
class SoundTour extends FilmTour {
  /// The tour of [app].
  SoundTour(super.app);

  /// The bed it adds.
  static const bed = 'app_reels/sound/pad-31s.m4a';

  /// The line it adds.
  static const line = 'Share a wallet with the people you live with.';

  SoundEditor get _ed => soundEditorOf(ctrl);

  /// The centre of the widget keyed [key].
  Future<Offset> _at(String key) async => (await box(ValueKey(key))).center;

  /// The film-time width of a point on the film's lanes.
  Future<double> _secondsPerPoint() async {
    final ruler = await box(const ValueKey('film-ruler'));
    return ctrl.film.duration / ruler.width;
  }

  int _cueIndex(int scene, String origin) =>
      _ed.soundOf(scene).cues.indexWhere((c) => c.origin == origin);

  @override
  Future<void> run() async {
    try {
      await frames(20);
      await step('open');

      // ── The Sound row in Layers; the music bed ──────────────────────
      await tap('layer-sound');
      await step('sound-selected');
      await tap('add-music-$bed');
      await idle();
      // The waveform is read in the background.
      for (var i = 0; i < 100 && _ed.peaks(bed) == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      await frames(4);
      await step('music-added');
      final spp = await _secondsPerPoint();
      final fade = await _at('music-music--1-0-fade-in');
      await drag(fade, fade + Offset(1.0 / spp, 0));
      final m = ctrl.film.sound.music.single;
      log['music'] = m.toJson();
      await step('music-fade-in');

      // ── The suggested cues ──────────────────────────────────────────
      await tap('suggest-cues');
      log['suggested'] = [
        for (final p in ctrl.film.sounds)
          if (p.clip case final CueClip c)
            {'scene': p.scene, 'at': c.at, 'sound': c.what, 'origin': c.origin},
      ];
      await step('cues-suggested');

      // The typing's clicks, dragged 0.6 s late: off its action, with a
      // dashed line back to it.
      final k = _cueIndex(1, 'part-0.action-0');
      final key = 'cue-cue-1-$k';
      final from = await _at(key);
      await drag(from, from + Offset(0.6 / spp, 0));
      log['cueMovedTo'] = ctrl.film.scenes[1].sound.cues[k].at;
      await step('cue-dragged-off');
      // Dragged back to within a few points of it: it snaps on.
      final off = await _at(key);
      await drag(off, off - Offset(0.6 / spp - 3, 0));
      log['cueSnappedTo'] = ctrl.film.scenes[1].sound.cues[k].at;
      log['cueSnapNote'] = 'its action';
      await step('cue-snapped-back');

      // The second join's whoosh swapped for a chime, then back.
      final j = _cueIndex(-1, 'join-1');
      await tap('cue-cue--1-$j');
      await tap('swap-chime');
      log['swapped'] = ctrl.film.sound.cues[j].what;
      await step('cue-swapped');
      await tap('swap-whoosh');
      // Deleted, then restored from its hollow marker.
      await tap('cue-delete');
      log['missingAfterDelete'] = [for (final s in _ed.missing) s.origin];
      await step('cue-deleted');
      await tap('cue-ghost-join-1');
      log['missingAfterRestore'] = [for (final s in _ed.missing) s.origin];
      await step('cue-restored');

      // ── A line of voice-over at 1 s, voiced by Kokoro ───────────────
      await atFilm(1.0);
      await tap('add-voice');
      await type(const ValueKey('voice-text-voice--1-0'), line, number: false);
      await idle();
      await step('voice-typed');
      await tap('voice-it');
      final v = ctrl.film.sound.voice.single;
      final watch = Stopwatch()..start();
      while (_ed.take(v) == null &&
          watch.elapsed < const Duration(minutes: 3)) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      await frames(4);
      final take = _ed.take(v);
      log['voice'] = {
        'line': v.toJson(),
        'source': take?.source,
        'seconds': take?.seconds,
        'words': [
          for (final w in take?.words ?? const <TakeWord>[])
            [w.word, w.start, w.end],
        ],
        'voicedInSeconds': watch.elapsedMilliseconds / 1000,
        'message': _ed.message,
      };
      await step('voiced');

      // The caption on the frame, on a word.
      final word = take!.words[2];
      await atFilm(v.at + (word.start + word.end) / 2);
      final now = _ed.captions.at(ctrl.filmT);
      log['caption'] = {
        't': ctrl.filmT,
        'text': now?.phrase.text,
        'lit': now == null || now.lit < 0
            ? null
            : now.phrase.words[now.lit].word,
      };
      await step('caption');

      // ── Play, heard ─────────────────────────────────────────────────
      for (var i = 0; i < 200 && !_ed.previewReady; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      await atFilm(0.5);
      await tap('play');
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      log['play'] = {
        'previewReady': _ed.previewReady,
        'sounding': _ed.sounding,
        'file': _ed.previewFile,
      };
      await step('playing');
      await tap('play');
      await idle();

      // ── Save; read back ─────────────────────────────────────────────
      await tap('save');
      final saved = File(ctrl.path).readAsStringSync();
      final back = FilmDoc.fromScript(saved);
      log['savedEqualsEdited'] = back.encode() == ctrl.film.encode();
      log['soundLines'] = [
        for (final l in saved.split('\n'))
          if (RegExp(
            r'^\s*(music|cue|voice|trim|fade|gain|duck|by|captions)\b',
          ).hasMatch(l))
            l,
      ];
      log['plan'] = {
        'cueSounds': soundPlan(ctrl.film, _ed.sources).cues.length,
        'duck': [
          for (final d in soundPlan(ctrl.film, _ed.sources).duckStretches)
            [d.downAt, d.lowAt, d.lowUntil, d.upAt],
        ],
      };
      await step('saved');
      final renderToo =
          const String.fromEnvironment('BLAQ_REEL_TOUR_RENDER') == '1' ||
          Platform.environment['BLAQ_REEL_TOUR_RENDER'] == '1';
      if (renderToo) {
        final w = Stopwatch()..start();
        await click(await _at('render'));
        await frames(3);
        await step('rendering');
        while (app.rendering && w.elapsed < const Duration(minutes: 20)) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
        await frames(3);
        log['render'] = {
          'status': ctrl.status,
          'seconds': w.elapsedMilliseconds / 1000,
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
    _ed.stop();
    File(
      '$dir/sound-tour.json',
    ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(log));
    debugPrint('blaq_reel editor: sound tour done: ${jsonEncode(log)}');
    exit(log['ok'] == true ? 0 : 1);
  }
}
