// Step 7's scripted run, with real input and the real Claude: on a copy of
// the promo, a note pinned on the Say it transcript ("Make this card
// Butter, not black") is answered with a tint, seen on the canvas, undone
// and redone from the note; a box round two rows ("Too busy here, drop the
// second row") and a moment ("Hold here half a second longer") are
// answered with edits of their own; a nonsense note gets a polite
// "couldn't" and changes nothing; a note is resolved and one reopened;
// then the film is saved and read again, and the notes are still there.
// Pointer presses, hovers and drags go through the gesture binding; words
// arrive as the platform's text input sends them. A picture of the window
// is kept for each step. `BLAQ_REEL_NOTES_TOUR=<folder>` runs it.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../clock/frame_clock.dart';
import '../../doc/evaluate.dart';
import '../../doc/film.dart';
import '../../doc/prop.dart';
import '../../notes/notes_controller.dart';
import '../../notes/notes_overlay.dart';
import 'film_tour.dart';
import 'studio_app.dart';

/// The notes tour.
class NotesTour extends FilmTour {
  /// The tour of [app].
  NotesTour(super.app);

  /// The window's notes.
  NotesController get notes => app.notes;

  /// A point on the stage (its points) in the window.
  Future<Offset> onStage(Offset p) async {
    final e = find(const ValueKey('notes-overlay'));
    final ro = e?.findRenderObject();
    if (ro is! RenderBox) throw StateError('no notes overlay');
    return ro.localToGlobal(p);
  }

  /// The middle of layer [id] as drawn now, in the window.
  Future<Offset> layerMiddle(String id) async {
    final o = app.stageHandle.outline(id);
    if (o == null) throw StateError('$id is not drawn');
    var c = Offset.zero;
    for (final p in o) {
      c += p;
    }
    return onStage(c / o.length.toDouble());
  }

  /// A picture of the window in Canvas mode (the stage larger), then back
  /// to Split.
  Future<void> canvasShot(String name) async {
    app.setMode(PaneMode.canvas);
    await frames(6);
    await step(name);
    app.setMode(PaneMode.split);
    await frames(6);
  }

  /// Until Claude has answered every note, at most [limit].
  Future<double> claude({Duration limit = const Duration(minutes: 4)}) async {
    final w = Stopwatch()..start();
    await frames(3);
    while (notes.jobs.isNotEmpty && w.elapsed < limit) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (w.elapsedMilliseconds % 5000 < 260) await frames(1);
    }
    await idle();
    await frames(4);
    return w.elapsedMilliseconds / 1000;
  }

  /// The mean colour of [box] (stage points) on the stage now.
  Future<List<int>> meanColour(Rect box) async {
    final r = app.stageKey.currentContext?.findRenderObject();
    if (r is! RenderRepaintBoundary) return const [];
    final image = await r.toImage();
    final b = await image.toByteData();
    final w = image.width, h = image.height;
    image.dispose();
    final px = b!.buffer.asUint8List();
    var n = 0, sr = 0, sg = 0, sb = 0;
    for (
      var y = box.top.floor().clamp(0, h - 1);
      y < box.bottom.ceil().clamp(0, h);
      y++
    ) {
      for (
        var x = box.left.floor().clamp(0, w - 1);
        x < box.right.ceil().clamp(0, w);
        x++
      ) {
        final i = (y * w + x) * 4;
        sr += px[i];
        sg += px[i + 1];
        sb += px[i + 2];
        n++;
      }
    }
    if (n == 0) return const [];
    return [sr ~/ n, sg ~/ n, sb ~/ n];
  }

  Map<String, Object?> _noteLog(NoteRef ref) {
    final n = notes.note(ref);
    if (n == null) return {'missing': '$ref'};
    return {
      'ref': '$ref',
      ...n.toJson(),
      if (notes.errors[ref] != null) 'error': notes.errors[ref],
    };
  }

  String _notesJson() => jsonEncode([
    for (final n in ctrl.film.notes) n.toJson(),
    for (final s in ctrl.film.scenes) [for (final n in s.notes) n.toJson()],
  ]);

  /// Writes the note [text] into the composer, and asks Claude.
  Future<NoteRef?> write(String text) async {
    await type(const ValueKey('note-composer'), text, number: false);
    await frames(3);
    return notes.picked;
  }

  @override
  Future<void> run() async {
    try {
      await frames(20);
      app.setMode(PaneMode.split);
      await idle();
      await step('open');
      final film = ctrl.film;
      final sayIt = film.scenes.indexWhere((s) => s.name == 'say-it');
      final goals = film.scenes.indexWhere((s) => s.name == 'goals');
      final invite = film.scenes.indexWhere((s) => s.name == 'invite');
      log['scenes'] = [for (final s in film.scenes) s.name];

      // ── 1. A pin on the Say it transcript, at 6 s ───────────────────────
      await atFilm(film.start(sayIt) + 6);
      final transcript = ctrl.scene.parts.firstWhere(
        (p) => p.type == 'SayItTranscript',
      );
      log['playhead'] = {'scene': ctrl.scene.name, 't': ctrl.localT};
      await tap('note-tool-pin');
      await hover(await layerMiddle(transcript.id));
      await step('pin-tool-hover');
      await click(await layerMiddle(transcript.id));
      await idle();
      log['draft'] = notes.draft?.anchor.toJson();
      await step('pin-composer');
      await stagePicture('$dir/stage-pin-composer.png');
      final box = notes.sight!.layerBox(transcript.id)!;
      final colourBefore = await meanColour(box);
      final tintBefore = valueAt(transcript, Prop.tint, ctrl.localT);
      final sceneBefore = ctrl.film.encode();
      await stagePicture('$dir/stage-tint-before.png');
      final tint = await write('Make this card Butter, not black');
      await frames(6);
      await step('pin-asking');
      final tintSecs = await claude();
      await step('pin-answered');
      await stagePicture('$dir/stage-pin-answered.png');
      await canvasShot('pin-answered-canvas');
      final card = ctrl.scene.parts.firstWhere((p) => p.id == transcript.id);
      final tintAfter = valueAt(card, Prop.tint, ctrl.localT);
      final colourAfter = await meanColour(box);
      await stagePicture('$dir/stage-tint-after.png');
      final change = notes.note(tint!)?.change;
      log['tint'] = {
        'note': _noteLog(tint),
        'seconds': tintSecs,
        'tintBefore': tintBefore.toInt().toRadixString(16),
        'tintAfter': tintAfter.toInt().toRadixString(16),
        'cardColourBefore': colourBefore,
        'cardColourAfter': colourAfter,
        'litLines': ctrl.litLines.toList()..sort(),
        'litText': [
          for (final i in ctrl.litLines.toList()..sort())
            ctrl.scriptText.split('\n')[i],
        ],
        'undoLabel': ctrl.undoLabel,
        'status': ctrl.status,
      };
      // Undo from the note, then Redo from it.
      if (change != null) {
        await tap('note-undo-$change');
        await frames(4);
        log['tintUndone'] = {
          'tint': valueAt(
            ctrl.scene.parts.firstWhere((p) => p.id == transcript.id),
            Prop.tint,
            ctrl.localT,
          ).toInt().toRadixString(16),
          'sceneAsBefore':
              _withoutNotes(ctrl.film) == _withoutNotesText(sceneBefore),
          'cardColour': await meanColour(box),
          'replyKept': notes.note(tint)!.replies.length,
          'state': ctrl.changeState(change).name,
        };
        await step('pin-undone');
        await stagePicture('$dir/stage-pin-undone.png');
        await tap('note-redo-$change');
        await frames(4);
        log['tintRedone'] = {
          'tint': valueAt(
            ctrl.scene.parts.firstWhere((p) => p.id == transcript.id),
            Prop.tint,
            ctrl.localT,
          ).toInt().toRadixString(16),
          'cardColour': await meanColour(box),
          'state': ctrl.changeState(change).name,
        };
        await step('pin-redone');
        await stagePicture('$dir/stage-pin-redone.png');
      }

      // ── 2. A box round two rows, "drop the second row" ──────────────────
      // The rows under the transcript in Say it, as the stage has them.
      await atFilm(film.start(sayIt) + 7.6);
      final sight = notes.sight! as StageSight;
      final seen = [
        for (final w in sight.widgetsIn(sight.frame))
          (w, sight.scope.handle.screenOutline(w.slot, phoneId: w.phone)),
      ];
      // The list's rows: the row type the screen repeats most.
      final counts = <String, int>{};
      for (final (w, _) in seen) {
        if (w.kind.name == 'row') counts[w.type] = (counts[w.type] ?? 0) + 1;
      }
      final rowType = counts.isEmpty
          ? null
          : (counts.entries.toList()..sort((a, b) => b.value - a.value))
                .first
                .key;
      final rows = [
        for (final e in seen)
          if (e.$1.type == rowType) e,
      ];
      log['widgetsSeen'] = [
        for (final (w, o) in seen)
          '${w.type} #${w.index + 1} · ${w.kind.name} '
              '${o == null ? '' : _rect(o)}',
      ];
      log['rowsSeen'] = [
        for (final (w, o) in rows)
          '${w.type} #${w.index + 1} ${o == null ? '' : _rect(o)}',
      ];
      Rect region;
      if (rows.length >= 2) {
        Rect b(List<Offset>? o) => _bounds(o!);
        region = b(rows[0].$2).expandToInclude(b(rows[1].$2)).inflate(6);
      } else {
        final f = sight.frame;
        region = Rect.fromLTWH(
          f.left + f.width * 0.1,
          f.top + f.height * 0.58,
          f.width * 0.8,
          f.height * 0.16,
        );
      }
      await tap('note-tool-box');
      await drag(
        await onStage(region.topLeft),
        await onStage(region.bottomRight),
        steps: 12,
      );
      await idle();
      log['boxDraft'] = notes.draft?.anchor.toJson();
      await step('box-drawn');
      await stagePicture('$dir/stage-box-drawn.png');
      await canvasShot('box-drawn-canvas');
      final busyBefore = ctrl.film.encode();
      final busy = await write('Too busy here, drop the second row');
      await frames(4);
      await step('box-asking');
      final busySecs = await claude();
      await step('box-answered');
      await stagePicture('$dir/stage-box-answered.png');
      await canvasShot('box-answered-canvas');
      log['box'] = {
        'note': _noteLog(busy!),
        'seconds': busySecs,
        'changed': ctrl.film.encode() != busyBefore,
        'litText': [
          for (final i in ctrl.litLines.toList()..sort())
            ctrl.scriptText.split('\n')[i],
        ],
      };

      // ── 3. A moment in Say it: the hero card's hold, at 1.8 s ───────────
      await atFilm(film.start(sayIt) + 1.8);
      final holdBefore = ctrl.film.copy();
      await tap('note-tool-moment');
      await step('moment-composer');
      final hold = await write('Hold here half a second longer');
      await frames(4);
      final holdSecs = await claude();
      await step('moment-answered');
      await stagePicture('$dir/stage-moment-answered.png');
      final after = ctrl.film;
      log['moment'] = {
        'note': _noteLog(hold!),
        'seconds': holdSecs,
        'sceneLength': [
          holdBefore.scenes[sayIt].duration,
          after.scenes[sayIt].duration,
        ],
        'filmLength': [holdBefore.duration, after.duration],
        'litText': [
          for (final i in ctrl.litLines.toList()..sort())
            ctrl.scriptText.split('\n')[i],
        ],
      };

      // ── 4. Nonsense, in Goals ───────────────────────────────────────────
      await atFilm(ctrl.film.start(goals) + 3);
      final plainBefore = ctrl.film.encode();
      await tap('note-tool-moment');
      final odd = await write('Make it taste like a Tuesday in Paris');
      await frames(4);
      final oddSecs = await claude();
      await step('nonsense-answered');
      await stagePicture('$dir/stage-nonsense-answered.png');
      log['nonsense'] = {
        'note': _noteLog(odd!),
        'seconds': oddSecs,
        'sceneUnchanged':
            _withoutNotesText(ctrl.film.encode()) ==
            _withoutNotesText(plainBefore),
        'undoLabel': ctrl.undoLabel,
      };

      // ── 4b. Asked, then cancelled while Claude works ────────────────────
      final calmBefore = _withoutNotesText(ctrl.film.encode());
      await tap('note-tool-moment');
      final stop = await write('Make the goals scene twice as long');
      await frames(8);
      await FrameClock.realPause(const Duration(seconds: 2));
      await frames(2);
      await step('cancel-working');
      await tap('note-stop-${stop!.scene}-${stop.id}');
      await claude();
      await step('cancelled');
      log['cancel'] = {
        'note': _noteLog(stop),
        'sceneUnchanged': _withoutNotesText(ctrl.film.encode()) == calmBefore,
      };

      // ── 5. Resolve the tint note, then reopen the nonsense one ─────────
      notes.pick(tint);
      await idle();
      await tap('note-resolve-${tint.scene}-${tint.id}');
      notes.pick(odd);
      await idle();
      await tap('note-resolve-${odd.scene}-${odd.id}');
      await tap('note-resolve-${odd.scene}-${odd.id}');
      log['statuses'] = {
        'tint': notes.note(tint)?.status.word,
        'nonsense': notes.note(odd)?.status.word,
      };
      await step('resolved');

      // ── 6. Save, read again: the notes are still there ──────────────────
      final notesBefore = _notesJson();
      await tap('save');
      final saved = File(ctrl.path).readAsStringSync();
      await tap('reload');
      await frames(6);
      log['reload'] = {
        'notesSame': _notesJson() == notesBefore,
        'noteCount': [
          ctrl.film.notes.length,
          for (final s in ctrl.film.scenes) s.notes.length,
        ],
        'savedHasNoteLines': RegExp(
          r'^\s*note "',
          multiLine: true,
        ).allMatches(saved).length,
        'readsBackSame': FilmDoc.load(ctrl.path).encode() == ctrl.film.encode(),
      };
      ctrl.setScene(sayIt, at: 6);
      await idle();
      notes.pick(NoteRef(sayIt, tint.id));
      await idle();
      await step('reloaded');
      File('$dir/promo-notes.reel').writeAsStringSync(saved);
      log['answers'] = notes.answers;
      log['invite'] = invite;
      log['ok'] = true;
    } on Object catch (e, st) {
      log['error'] = '$e\n$st';
      log['answers'] = notes.answers;
    }
    File(
      '$dir/notes-tour.json',
    ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(log));
    debugPrint('blaq_reel editor: notes tour done: ${log['ok'] == true}');
    exit(log['ok'] == true ? 0 : 1);
  }

  static String _rect(List<Offset> o) {
    final r = _bounds(o);
    return '[${r.left.round()}, ${r.top.round()}, ${r.width.round()}, '
        '${r.height.round()}]';
  }

  static Rect _bounds(List<Offset> o) {
    var r = Rect.fromPoints(o.first, o.first);
    for (final p in o) {
      r = r.expandToInclude(Rect.fromPoints(p, p));
    }
    return r;
  }

  static String _withoutNotes(FilmDoc f) => _withoutNotesText(f.encode());

  static String _withoutNotesText(String json) {
    Object? strip(Object? v) => switch (v) {
      final Map<String, Object?> m => {
        for (final e in m.entries)
          if (e.key != 'notes') e.key: strip(e.value),
      },
      final List<Object?> l => [for (final x in l) strip(x)],
      _ => v,
    };
    return jsonEncode(strip(jsonDecode(json)));
  }
}
