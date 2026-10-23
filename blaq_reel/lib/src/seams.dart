// What a host's seams need again and again (section 3 of the Khumio
// findings): a film makes the app act through its seams, and the app's own
// code makes the change. A seam is a function a `type "<words>" into
// <seam>` line feeds the words typed so far, a character at a time.
//
// Every seam must be idempotent: BlaqReel plays a scene more than once (a
// warm-up pass, stills replayed from the scene's start) and tells each seam
// '' before a replay, so a seam sets its screen from the words so far and
// never applies a step on top of what is there.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'shot/touch_mark.dart';

/// Helpers for a host's seams: find the app's widgets, press and touch
/// them, type into its fields, hear words, and follow a value as it grows.
///
/// ```dart
/// final feed = ValueNotifier(false);
///
/// final host = ReelHost(
///   wrap: (screen) => ProviderScope(overrides: [
///     // The provider is built again whenever feed changes.
///     latestProvider.overrideWith(
///       (ref) => ReelSeams.follow(feed, (arrived) => arrived ? [r] : []),
///     ),
///   ], child: screen),
///   cues: {
///     'feed': (typed) => feed.value = typed.isNotEmpty,
///     'save': (typed) {
///       if (typed.isEmpty) return;
///       ReelSeams.press<AppBtn>(
///         (b) => b.onTap?.call(),
///         where: (b) => b.title == 'Save',
///       );
///     },
///     'note': (typed) => ReelSeams.typeInto(typed),
///     'speech': ReelSeams.speech.hear,
///   },
/// );
/// ```
abstract final class ReelSeams {
  /// Every element on stage whose widget is a [T] (and passes [where]),
  /// top to bottom.
  ///
  /// BlaqReel keeps copies of a screen's widgets (a lifted part, its
  /// ghost), so a widget can match more than once: the app's own is
  /// usually the first, and every copy shares its callbacks.
  static List<Element> find<T extends Widget>({bool Function(T)? where}) {
    final found = <Element>[];
    void visit(Element e) {
      final w = e.widget;
      if (w is T && (where == null || where(w))) found.add(e);
      e.visitChildElements(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildElements(visit);
    return found;
  }

  /// Presses the first [T] that passes [where] by calling [press] with it
  /// (`(b) => b.onTap?.call()`): the app's own callback decides what the
  /// press does. A touch mark is drawn on it (on whichever match is on a
  /// phone's screen). Returns whether one was found.
  ///
  /// A scene's `tap` presses through the app's gestures; use this for a
  /// press a seam makes itself, or one with no gesture to hit.
  static bool press<T extends Widget>(
    void Function(T widget) press, {
    bool Function(T)? where,
  }) {
    final found = find<T>(where: where);
    if (found.isEmpty) return false;
    ReelTouches.touch(found);
    press(found.first.widget as T);
    return true;
  }

  /// Draws a touch mark on the first [T] that passes [where] without
  /// pressing it. Returns whether one was found.
  static bool touch<T extends Widget>({bool Function(T)? where}) {
    final found = find<T>(where: where);
    ReelTouches.touch(found);
    return found.isNotEmpty;
  }

  /// Puts [typed] in the last field that passes [where] (the one most
  /// recently built, usually the one on show), its cursor at the end.
  /// Setting the words, not adding to them, keeps the seam idempotent.
  /// Returns whether a field was found.
  static bool typeInto(String typed, {bool Function(EditableText)? where}) {
    final fields = find<EditableText>(where: where);
    if (fields.isEmpty) return false;
    (fields.last.widget as EditableText).controller.value = TextEditingValue(
      text: typed,
      selection: TextSelection.collapsed(offset: typed.length),
    );
    return true;
  }

  /// A stream of [make] of [source]'s value: now, and again each time it
  /// changes. Override a stream provider with it (`StreamProvider`'s
  /// `overrideWith((ref) => ReelSeams.follow(…))`), and a seam that sets
  /// [source] makes the screen build again from the app's own code: a
  /// record arriving, meters filling, an answer in stages.
  static Stream<T> follow<S, T>(
    ValueListenable<S> source,
    T Function(S value) make,
  ) {
    late final StreamController<T> out;
    void changed() => out.add(make(source.value));
    out = StreamController<T>(
      onListen: () {
        out.add(make(source.value));
        source.addListener(changed);
      },
      onCancel: () => source.removeListener(changed),
    );
    return out.stream;
  }

  /// The words a recogniser hears: feed it from a `type … into speech`
  /// seam (`'speech': ReelSeams.speech.hear`) and adapt [ReelSpeech.heard]
  /// to the app's own speech source.
  static final speech = ReelSpeech();
}

/// What a recogniser has heard so far: [text], of which the first
/// [settled] characters are final and the rest still being decided.
@immutable
class ReelHeard {
  /// Words heard.
  const ReelHeard(this.text, this.settled);

  /// Everything heard so far.
  final String text;

  /// How many characters of [text] are final.
  final int settled;

  @override
  bool operator ==(Object other) =>
      other is ReelHeard && other.text == text && other.settled == settled;

  @override
  int get hashCode => Object.hash(text, settled);

  @override
  String toString() => 'ReelHeard("$text", $settled)';
}

/// Speech for a film: the words typed so far, heard as a recogniser
/// reports them, the last [unsettled] words still being decided.
class ReelSpeech {
  /// Speech whose last [unsettled] words are not final yet.
  ReelSpeech({this.unsettled = 2});

  /// How many of the last words are still being decided.
  final int unsettled;

  final _out = StreamController<ReelHeard>.broadcast();

  /// Everything heard, each time it changes.
  Stream<ReelHeard> get heard => _out.stream;

  /// The last thing heard (nothing at first).
  ReelHeard get now => _now;
  ReelHeard _now = const ReelHeard('', 0);

  /// Hears [typed]: the words so far, the whole of them each time (so the
  /// seam is idempotent; '' is silence).
  void hear(String typed) {
    final words = typed.split(' ');
    final settled = words.length > unsettled
        ? words.take(words.length - unsettled).join(' ').length
        : 0;
    _now = ReelHeard(typed, settled);
    _out.add(_now);
  }
}
