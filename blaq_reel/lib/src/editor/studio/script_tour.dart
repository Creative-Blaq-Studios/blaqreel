// Step 3's scripted run, with real input: pointer presses and drags, the
// wheel, a trackpad pinch, keys held, and words typed one character at a
// time as the platform's text input sends them. It walks the script and
// the canvas both ways (drag the transcript and see its line change; type
// in the script and see the canvas change; mistype an ease and take the
// quick fix; autocomplete a look; click lines; undo), then the viewport's
// zoom, the tint, and the timeline's zoom, snapping and multi-select.
// It writes a picture of the window at each step and `script-tour.json`,
// and quits. Run with BLAQ_REEL_SCRIPT_TOUR=<folder>.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../clock/frame_clock.dart';
import '../../doc/scene.dart';
import 'controller.dart';
import 'script_pane.dart';
import 'tour_driver.dart';

/// The walk through the script.
class ScriptTour extends TourDriver {
  /// The walk in [app]'s window.
  ScriptTour(super.app);

  ScriptPaneState get _pane => app.scriptKey.currentState!;

  var _id = 900;

  void _send(PointerEvent e) => FrameClock.instance.inApp(
    () => GestureBinding.instance.handlePointerEvent(e),
  );

  void _key(
    LogicalKeyboardKey logical,
    PhysicalKeyboardKey physical,
    bool down,
  ) => FrameClock.instance.inApp(
    () => HardwareKeyboard.instance.handleKeyEvent(
      down
          ? KeyDownEvent(
              physicalKey: physical,
              logicalKey: logical,
              timeStamp: Duration.zero,
            )
          : KeyUpEvent(
              physicalKey: physical,
              logicalKey: logical,
              timeStamp: Duration.zero,
            ),
    ),
  );

  /// Holds Shift down while [body] runs.
  Future<void> _withShift(Future<void> Function() body) async {
    _key(LogicalKeyboardKey.shiftLeft, PhysicalKeyboardKey.shiftLeft, true);
    try {
      await body();
    } finally {
      _key(LogicalKeyboardKey.shiftLeft, PhysicalKeyboardKey.shiftLeft, false);
    }
  }

  /// The wheel turned at [at] by [dy] (negative is up: zoom in).
  Future<void> wheel(Offset at, double dy) async {
    _send(PointerScrollEvent(position: at, scrollDelta: Offset(0, dy)));
    await frames(2);
  }

  /// A two-finger pinch on the trackpad at [at], to [scale].
  Future<void> pinch(Offset at, double scale, {int steps = 6}) async {
    final id = _id++;
    _send(PointerPanZoomStartEvent(pointer: id, position: at));
    await frame();
    for (var s = 1; s <= steps; s++) {
      _send(
        PointerPanZoomUpdateEvent(
          pointer: id,
          position: at,
          scale: 1 + (scale - 1) * s / steps,
        ),
      );
      await frame();
    }
    _send(PointerPanZoomEndEvent(pointer: id, position: at));
    await frames(2);
  }

  /// A drag with the middle button.
  Future<void> middleDrag(Offset from, Offset to, {int steps = 10}) async {
    final id = _id++;
    _send(
      PointerDownEvent(
        pointer: id,
        position: from,
        buttons: kMiddleMouseButton,
      ),
    );
    await frame();
    for (var s = 1; s <= steps; s++) {
      _send(
        PointerMoveEvent(
          pointer: id,
          position: Offset.lerp(from, to, s / steps)!,
          delta: (to - from) / steps.toDouble(),
          buttons: kMiddleMouseButton,
        ),
      );
      await frame();
    }
    _send(PointerUpEvent(pointer: id, position: to));
    await frames(2);
  }

  // ── The script, by hand ──────────────────────────────────────────────

  RenderBox get _area =>
      _pane.areaKey.currentContext!.findRenderObject()! as RenderBox;

  /// Where character [offset] of the script is, in the window (the middle
  /// of its line, just inside the character's left edge).
  Offset charAt(int offset) => _area.localToGlobal(
    _pane.where(offset) + const Offset(1.5, ScriptStyle.line / 2),
  );

  /// Clicks the script just after character [offset] (before the one at
  /// it), which puts the caret there.
  Future<void> caretAt(int offset) async {
    await click(charAt(offset) - const Offset(1, 0));
    await frames(2);
  }

  /// Clicks past the end of the script's line holding [offset].
  Future<void> caretAtEndOf(int offset) async {
    final text = _pane.text.text;
    final end = text.indexOf('\n', offset);
    final line = charAt(end < 0 ? text.length : end);
    await click(line + const Offset(40, 0));
    await frames(2);
  }

  EditableTextState get _field => _pane.editableTextKey.currentState!;

  /// Types [s] at the caret, one character at a time, as the platform's
  /// text input sends each.
  Future<void> typeChars(String s) async {
    for (final ch in s.split('')) {
      final v = _pane.text.value;
      final at = v.selection.extentOffset;
      final next = v.text.replaceRange(at, at, ch);
      FrameClock.instance.inApp(
        () => _field.updateEditingValue(
          TextEditingValue(
            text: next,
            selection: TextSelection.collapsed(offset: at + 1),
          ),
        ),
      );
      await frame();
    }
    await frames(2);
  }

  /// Deletes [n] characters before the caret, one at a time.
  Future<void> backspace(int n) async {
    for (var i = 0; i < n; i++) {
      final v = _pane.text.value;
      final at = v.selection.extentOffset;
      FrameClock.instance.inApp(
        () => _field.updateEditingValue(
          TextEditingValue(
            text: v.text.replaceRange(at - 1, at, ''),
            selection: TextSelection.collapsed(offset: at - 1),
          ),
        ),
      );
      await frame();
    }
    await frames(2);
  }

  /// Until what was typed has reached the scene (the pane's short pause).
  Future<void> settleTyping() async {
    final watch = Stopwatch()..start();
    while (_pane.pending && watch.elapsed < const Duration(seconds: 5)) {
      await FrameClock.realPause(const Duration(milliseconds: 40));
      await frame();
    }
    log['typingSettledMs'] = watch.elapsedMilliseconds;
    await idle();
  }

  String _lineOf(String text, String needle) {
    final i = text.indexOf(needle);
    if (i < 0) return '';
    final a = text.lastIndexOf('\n', i) + 1;
    final b = text.indexOf('\n', i);
    return text.substring(a, b < 0 ? text.length : b);
  }

  Offset _window(Offset stage) =>
      (find(const ValueKey('handles'))!.findRenderObject()! as RenderBox)
          .localToGlobal(stage);

  /// Runs it, then quits.
  Future<void> run() async {
    try {
      await frames(20);
      await idle();
      log['file'] = ctrl.path;
      log['opened'] = {
        'mode': app.mode.name,
        'scriptReads': ctrl.script.ok,
        'lines': '\n'.allMatches(ctrl.scriptText).length,
      };
      await shot('01-open-split');

      // ── The viewport: Fit, the wheel, a pinch, a pan ─────────────────
      await click((await box(const ValueKey('mode-canvas'))).center);
      await idle();
      String zoomText() =>
          'zoom ${ctrl.zoom.toStringAsFixed(3)} pan '
          '${ctrl.pan.dx.toStringAsFixed(1)},${ctrl.pan.dy.toStringAsFixed(1)}';
      log['viewportFit'] = zoomText();
      await shot('02-canvas-fit');
      final part = ctrl.scene.parts.first;
      ctrl.settle(2.8);
      await idle();
      final card = app.stageHandle.outline(part.id);
      final cardAt = card == null
          ? (await box(const ValueKey('handles'))).center
          : _window(card.reduce((a, b) => a + b) / card.length.toDouble());
      for (var k = 0; k < 4; k++) {
        await wheel(cardAt, -120);
      }
      final afterWheel = ctrl.zoom;
      await pinch(cardAt, 1.25);
      log['viewportZoom'] = {
        'wheelTo': afterWheel,
        'pinchTo': ctrl.zoom,
        'cardStaysUnderPointer': card == null
            ? null
            : (_window(card.reduce((a, b) => a + b) / card.length.toDouble()) -
                      cardAt)
                  .distance,
      };
      await shot('03-zoomed');
      final view = await box(const ValueKey('viewport'));
      final panFrom = ctrl.pan;
      await middleDrag(view.center, view.center + const Offset(-160, 120));
      log['viewportPan'] = [
        [panFrom.dx, panFrom.dy],
        [ctrl.pan.dx, ctrl.pan.dy],
      ];
      await shot('04-panned');
      await click((await box(const ValueKey('zoom-fit'))).center);
      await frames(4);
      log['viewportBackToFit'] = zoomText();

      // ── The tint row ──────────────────────────────────────────────────
      await click((await box(ValueKey('layer-${part.id}'))).center);
      await idle();
      await click((await box(ValueKey('tint-swatch-${part.id}'))).center);
      await frames(3);
      await click((await box(const ValueKey('tint-FF6B00'))).center);
      await idle();
      await type(ValueKey('v-${part.id}-tint-strength'), '40');
      await idle();
      log['tint'] = {
        'line': _lineOf(ctrl.scriptText, 'tint #'),
        'value': ctrl.scene.parts.first.tracks.values
            .where((t) => t.prop.isColor)
            .map((t) => t.keys.map((k) => k.value.round().toRadixString(16)))
            .join(),
      };
      await shot('05-tint');
      await click((await box(const ValueKey('undo'))).center);
      await idle();
      await click((await box(const ValueKey('undo'))).center);
      await idle();
      log['tintUndone'] = !ctrl.scriptText.contains('tint #');

      // ── Canvas → script: drag the transcript ─────────────────────────
      await click((await box(const ValueKey('mode-split'))).center);
      await idle();
      ctrl.settle(2.8);
      await idle();
      final before = _lineOf(ctrl.scriptText, 'at 2.8s move');
      final outline = app.stageHandle.outline(part.id)!;
      final centre = _window(
        outline.reduce((a, b) => a + b) / outline.length.toDouble(),
      );
      // A press on the part itself drags it in the plane facing the camera.
      await drag(centre, centre + const Offset(-36, -28), steps: 16);
      await frames(4);
      final afterLine = _lineOf(ctrl.scriptText, 'at 2.8s move');
      final lit = ctrl.litLines.toList();
      log['dragTranscript'] = {
        'before': before.trim(),
        'after': afterLine.trim(),
        'litLines': [for (final l in lit) l + 1],
        'paneShowsIt':
            _pane.text.text == ctrl.scriptText &&
            _pane.text.text.contains(afterLine),
        'litIsThatLine': lit.contains(
          ctrl.script.lineAt(ctrl.scriptText.indexOf('at 2.8s move')),
        ),
      };
      await shot('06-dragged-line-lit');
      await idle();

      // ── Script → canvas: type a change ────────────────────────────────
      final stageBefore = await stagePixels();
      var text = _pane.text.text;
      final target = text.indexOf('at 4.4s move 30 -200 230');
      final z = target + 'at 4.4s move 30 -200 '.length;
      await caretAt(z + 3);
      await backspace(3);
      await typeChars('300');
      await settleTyping();
      ctrl.settle(4.6);
      await idle();
      final stageAfter = await stagePixels();
      var differ = 0;
      if (stageBefore != null && stageAfter != null) {
        for (var i = 0; i < stageBefore.length && i < stageAfter.length; i++) {
          if ((stageBefore[i] - stageAfter[i]).abs() > 16) differ++;
        }
      }
      log['typedChange'] = {
        'line': _lineOf(ctrl.scriptText, 'at 4.4s').trim(),
        'pathZ': ctrl.scene.parts.first.path.last.at.z,
        'stageBytesChanged': differ,
      };
      await shot('07-typed-canvas-follows');

      // ── "ease smoth": the underline, the message, the quick fix ───────
      text = _pane.text.text;
      await caretAtEndOf(text.indexOf('at 4.4s move'));
      await typeChars(' ease smoth');
      await settleTyping();
      final problem = ctrl.script.errors.firstOrNull;
      log['smoth'] = {
        'message': problem?.message,
        'where': problem == null ? null : ctrl.script.where(problem.span.start),
        'underlined': problem == null
            ? null
            : ctrl.scriptText.substring(problem.span.start, problem.span.end),
        'boxShown': find(const ValueKey('script-problem')) != null,
        'quickFix': problem?.fix?.label,
        'sceneUnchanged': ctrl.scene.parts.first.path.last.ease == null,
      };
      await shot('08-smoth-underlined');
      await click((await box(const ValueKey('script-fix'))).center);
      await settleTyping();
      log['smothFixed'] = {
        'line': _lineOf(ctrl.scriptText, 'at 4.4s').trim(),
        'reads': ctrl.script.ok,
        'ease': ctrl.scene.parts.first.path.last.ease?.key,
      };
      await shot('09-quick-fixed');

      // ── Autocomplete after "leave " ───────────────────────────────────
      text = _pane.text.text;
      await caretAtEndOf(text.indexOf('lift at 1.2s'));
      await typeChars('\n      leave ');
      await frames(3);
      log['completeAfterLeave'] = [for (final s in _pane.items) s.label];
      log['completePopupShown'] =
          find(const ValueKey('script-complete')) != null;
      await shot('10-complete-leave');
      await click((await box(const ValueKey('complete-ghost'))).center);
      await settleTyping();
      log['completed'] = {
        'line': _lineOf(ctrl.scriptText, 'leave ').trim(),
        'leave': ctrl.scene.parts.first.leave?.key,
      };
      await shot('11-completed');

      // ── Lines ↔ selection ─────────────────────────────────────────────
      text = _pane.text.text;
      await caretAt(text.indexOf('type "Fynbos') + 2);
      await idle();
      log['lineClick'] = {
        'selected': ctrl.selected,
        'action': ctrl.selectedAction,
      };
      await caretAt(text.indexOf('at 1.2s turn') + 2);
      await idle();
      log['lineClickCamera'] = {
        'selected': ctrl.selected,
        'key': '${ctrl.selectedKey?.layer} ${ctrl.selectedKey?.t}',
        'playhead': ctrl.t,
      };
      await shot('12-line-picks-camera-key');
      await click((await box(ValueKey('layer-${part.id}'))).center);
      await idle();
      final picked = ctrl.linesForSelection();
      log['canvasPicksLine'] = {
        'layerLine': picked.layer == null ? null : picked.layer! + 1,
        'text': picked.layer == null
            ? null
            : ctrl.scriptText.split('\n')[picked.layer!].trim(),
      };

      // ── Undo across both ──────────────────────────────────────────────
      await click((await box(const ValueKey('undo'))).center);
      await idle();
      log['undoScriptEdit'] = {
        'leaveLineGone': !ctrl.scriptText.contains('leave ghost'),
        'leave': ctrl.scene.parts.first.leave?.key,
        'paneMatches': _pane.text.text == ctrl.scriptText,
      };
      await click((await box(const ValueKey('redo'))).center);
      await idle();
      log['redo'] = ctrl.scene.parts.first.leave?.key;
      await shot('13-undo-redo');

      // ── The timeline: zoom, snap, several keys ────────────────────────
      // Zoomed about the playhead at 3.2 s, so 2.8 s and 3.6 s show.
      ctrl.settle(3.2);
      await idle();
      await click((await box(const ValueKey('tl-zoom-in'))).center);
      await frames(2);
      await click((await box(const ValueKey('tl-zoom-in'))).center);
      await frames(3);
      final ruler = await box(const ValueKey('ruler'));
      await _withShift(() => wheel(ruler.center + const Offset(0, 40), 60));
      log['timelineZoom'] =
          (find(const ValueKey('tl-zoom-label'))!.widget as Text).data;
      await shot('14-timeline-zoomed');
      // Snap: drag the transcript's middle key toward the clip's end.
      final times = EditorController.keyTimes(ctrl.scene.parts.first);
      final mid = times.indexWhere((t) => t > 2 && t < 4);
      final key = await box(ValueKey('key-${part.id}-all-$mid'));
      final tl = app.timelineKey.currentState!;
      final pps = ruler.width * tl.zoom / ctrl.scene.duration;
      final from = times[mid];
      // Aim 3 points short of the clip's end (3.6 s): it should snap on.
      final aim = key.center + Offset((3.6 - from) * pps - 3, 0);
      final id = _id++;
      _send(PointerDownEvent(pointer: id, position: key.center));
      await frame();
      for (var s = 1; s <= 12; s++) {
        _send(
          PointerMoveEvent(
            pointer: id,
            position: Offset.lerp(key.center, aim, s / 12)!,
            delta: (aim - key.center) / 12,
          ),
        );
        await frame();
      }
      log['snapDuringDrag'] = ctrl.snappedTo == null
          ? null
          : {'t': ctrl.snappedTo!.t, 'to': ctrl.snappedTo!.to};
      await shot('15-snapping');
      _send(PointerUpEvent(pointer: id, position: aim));
      await idle();
      log['snappedKey'] = EditorController.keyTimes(ctrl.scene.parts.first);
      // Several keys: shift-click two camera keys, then box-select.
      await click((await box(const ValueKey('tl-fit'))).center);
      await frames(3);
      await click((await box(const ValueKey('key-camera-all-0'))).center);
      await _withShift(
        () async =>
            click((await box(const ValueKey('key-camera-all-1'))).center),
      );
      log['shiftPicked'] = ctrl.selectedKeys.length;
      // A box over the transcript's row, from before its first key to past
      // its second.
      final row = await box(ValueKey('key-${part.id}-all-0'));
      final row2 = await box(ValueKey('key-${part.id}-all-1'));
      final start = Offset(row.left - 14, row.top - 4);
      final end = Offset(row2.right + 10, row.bottom + 4);
      final bid = _id++;
      _send(PointerDownEvent(pointer: bid, position: start));
      await frame();
      for (var s = 1; s <= 10; s++) {
        _send(
          PointerMoveEvent(
            pointer: bid,
            position: Offset.lerp(start, end, s / 10)!,
            delta: (end - start) / 10,
          ),
        );
        await frame();
      }
      await shot('16-box-select');
      _send(PointerUpEvent(pointer: bid, position: end));
      await frames(3);
      final boxed = ctrl.selectedKeys.map((k) => k.t).toList()..sort();
      log['boxPicked'] = boxed;
      final timesBefore = EditorController.keyTimes(ctrl.scene.parts.first);
      final k0 = await box(ValueKey('key-${part.id}-all-0'));
      await drag(
        k0.center,
        k0.center + Offset(0.2 * ruler.width / ctrl.scene.duration, 0),
      );
      await idle();
      log['movedTogether'] = {
        'before': timesBefore,
        'after': EditorController.keyTimes(ctrl.scene.parts.first),
      };
      await shot('17-moved-together');

      // ── Save, read back ───────────────────────────────────────────────
      await click((await box(const ValueKey('save'))).center);
      await idle();
      final saved = File(ctrl.path).readAsStringSync();
      log['savedIsScript'] = saved == ctrl.scriptText;
      log['savedReadsAsScene'] =
          SceneDoc.fromScript(saved).encode() == ctrl.scene.encode();
      await click((await box(const ValueKey('mode-script'))).center);
      await idle();
      await shot('18-script-only');
      await click((await box(const ValueKey('mode-split'))).center);
      await idle();
      File('$dir/say_it-after-tour.reel').writeAsStringSync(saved);
      log['ok'] = true;
    } on Object catch (e, st) {
      log['error'] = '$e\n$st';
    }
    File(
      '$dir/script-tour.json',
    ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(log));
    debugPrint('blaq_reel editor: script tour done: ${jsonEncode(log)}');
    exit(log['ok'] == true ? 0 : 1);
  }
}
