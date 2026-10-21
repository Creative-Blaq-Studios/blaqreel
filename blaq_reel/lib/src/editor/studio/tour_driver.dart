// What a scripted walk through the editor drives it with: real pointer
// events sent through the gesture binding (presses, drags, double clicks),
// words given to a field as the platform's text input gives them, waits
// for the app's replays, and pictures of the window.
import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../clock/frame_clock.dart';
import '../screen_mount.dart' show captureBoundary;
import 'controller.dart';
import 'studio_app.dart';

/// Drives [app] as a hand would, and keeps a log.
class TourDriver {
  /// A driver for [app].
  TourDriver(this.app);

  /// The window.
  final StudioAppState app;

  /// The editor's state.
  EditorController get ctrl => app.ctrl;

  /// Where pictures go.
  String get dir => app.widget.tourDir!;

  /// What was found, written out at the end.
  final log = <String, Object?>{};
  var _pointer = 1;

  /// Where the widget keyed [key] is on screen, scrolled into view first.
  Future<Rect> box(Key key) async {
    final e = find(key);
    if (e == null) throw StateError('nothing on screen has the key $key');
    if (Scrollable.maybeOf(e) != null) {
      FrameClock.instance.inApp(
        () => unawaited(Scrollable.ensureVisible(e, alignment: 0.5)),
      );
      await frames(3);
    }
    final ro = find(key)?.findRenderObject();
    if (ro is! RenderBox) {
      throw StateError('nothing on screen has the key $key');
    }
    // Both corners, so a box drawn scaled (the viewport fits the stage)
    // is where it shows.
    return Rect.fromPoints(
      ro.localToGlobal(Offset.zero),
      ro.localToGlobal(ro.size.bottomRight(Offset.zero)),
    );
  }

  /// The element keyed [key], if any is built.
  Element? find(Key key) {
    Element? found;
    void visit(Element e) {
      if (found != null) return;
      if (e.widget.key == key) {
        found = e;
        return;
      }
      e.visitChildElements(visit);
    }

    WidgetsBinding.instance.rootElement!.visitChildElements(visit);
    return found;
  }

  /// The first element whose widget's type is called [type].
  Element? findType(String type, {Element? within}) {
    Element? found;
    void visit(Element e) {
      if (found != null) return;
      if (e.widget.runtimeType.toString() == type) {
        found = e;
        return;
      }
      e.visitChildElements(visit);
    }

    (within ?? WidgetsBinding.instance.rootElement!).visitChildElements(visit);
    return found;
  }

  /// The next [n] frames.
  Future<void> frames(int n) async {
    for (var i = 0; i < n; i++) {
      await frame();
    }
  }

  /// The next frame; drawn without a vsync if one does not come (a covered
  /// window gets none).
  Future<void> frame() async {
    final b = SchedulerBinding.instance;
    FrameClock.instance.inApp(b.scheduleFrame);
    final drawn = await Future.any([
      b.endOfFrame.then((_) => true),
      Future<bool>.delayed(const Duration(milliseconds: 120), () => false),
    ]);
    if (!drawn && b.schedulerPhase == SchedulerPhase.idle) {
      FrameClock.instance.inApp(b.scheduleWarmUpFrame);
      await b.endOfFrame;
    }
  }

  /// Until any replay has finished, and a few frames after.
  Future<void> idle() async {
    await frames(3);
    while (app.replaying) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await frames(6);
  }

  void _send(PointerEvent e) => FrameClock.instance.inApp(
    () => GestureBinding.instance.handlePointerEvent(e),
  );

  /// A press and release at [at] (window points).
  Future<void> click(Offset at) async {
    final id = _pointer++;
    _send(PointerDownEvent(pointer: id, position: at));
    await frame();
    _send(PointerUpEvent(pointer: id, position: at));
    await frames(2);
  }

  /// Two clicks at [at], close together.
  Future<void> doubleClick(Offset at) async {
    for (var i = 0; i < 2; i++) {
      final id = _pointer++;
      _send(PointerDownEvent(pointer: id, position: at));
      await frame();
      _send(PointerUpEvent(pointer: id, position: at));
      await frame();
      // A double tap wants a breath between its taps (kDoubleTapMinTime).
      if (i == 0) await FrameClock.realPause(const Duration(milliseconds: 90));
    }
    await frames(2);
  }

  /// The pointer resting over [at], with no button down.
  Future<void> hover(Offset at) async {
    _send(PointerHoverEvent(position: at));
    await frames(2);
  }

  /// A press at [from], moved to [to] in [steps], and let go.
  Future<void> drag(Offset from, Offset to, {int steps = 14}) async {
    final id = _pointer++;
    _send(PointerDownEvent(pointer: id, position: from));
    await frame();
    for (var s = 1; s <= steps; s++) {
      final p = Offset.lerp(from, to, s / steps)!;
      _send(
        PointerMoveEvent(
          pointer: id,
          position: p,
          delta: (to - from) / steps.toDouble(),
        ),
      );
      await frame();
    }
    _send(PointerUpEvent(pointer: id, position: to));
    await frames(2);
  }

  /// A press at the first of [points], moved through the rest, and let go.
  Future<void> dragThrough(List<Offset> points) async {
    final id = _pointer++;
    _send(PointerDownEvent(pointer: id, position: points.first));
    await frame();
    for (var i = 1; i < points.length; i++) {
      _send(
        PointerMoveEvent(
          pointer: id,
          position: points[i],
          delta: points[i] - points[i - 1],
        ),
      );
      await frame();
    }
    _send(PointerUpEvent(pointer: id, position: points.last));
    await frames(2);
  }

  /// Types [text] into the field keyed [key] and presses Return: a double
  /// click opens a number to typing (a click focuses words), and the words
  /// arrive as the platform's text input sends them.
  Future<void> type(Key key, String text, {bool number = true}) async {
    final at = (await box(key)).center;
    if (number) {
      await doubleClick(at);
    } else {
      await click(at);
    }
    await frames(2);
    final field = _editable(find(key));
    if (field == null) throw StateError('no field to type into at $key');
    FrameClock.instance.inApp(() {
      field.updateEditingValue(
        TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        ),
      );
    });
    await frame();
    FrameClock.instance.inApp(() => field.performAction(TextInputAction.done));
    await frames(3);
  }

  static EditableTextState? _editable(Element? root) {
    EditableTextState? found;
    void visit(Element e) {
      if (found != null) return;
      if (e is StatefulElement && e.state is EditableTextState) {
        found = e.state as EditableTextState;
        return;
      }
      e.visitChildElements(visit);
    }

    root?.visitChildElements(visit);
    return found;
  }

  /// A picture of the window, as [name].png.
  Future<void> shot(String name) async {
    await frames(2);
    final file = await captureBoundary(
      app.shotKey,
      '$dir/$name.png',
      pixelRatio: 2,
    );
    log['shot:$name'] = {
      't': ctrl.t,
      'selected': ctrl.selected,
      'file': file.path,
    };
  }

  /// The stage's raw pixels.
  Future<List<int>?> stagePixels() async {
    final r = app.stageKey.currentContext?.findRenderObject();
    if (r is! RenderRepaintBoundary) return null;
    final image = await r.toImage();
    try {
      final b = await image.toByteData();
      return b?.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  /// A picture of the stage alone, at the render's raster.
  Future<void> stagePicture(String path) async {
    final boundary =
        app.stageKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final png = await image.toByteData(format: ImageByteFormat.png);
    image.dispose();
    File(path).writeAsBytesSync(png!.buffer.asUint8List());
  }
}
