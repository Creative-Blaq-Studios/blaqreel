/// The engine side of narration: a narrated spec (one with `lines`) built
/// into a [Reel] from its plan, the app's kit and a look.
///
/// The plan (`plan.dart`) says when everything happens; this draws it. The
/// voice's lines play on one stretch of the reel, so the spoken line and the
/// camera run unbroken while the app's screens push in turn inside one
/// phone; an intro may come before, and the end card after.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../audio.dart';
import '../backdrop.dart';
import '../camera.dart';
import '../format.dart';
import '../layer.dart';
import '../media.dart';
import '../motion.dart';
import '../moves/counter.dart';
import '../moves/cursor.dart';
import '../moves/diagram.dart';
import '../moves/diagram_build.dart';
import '../moves/move.dart';
import '../moves/pill.dart';
import '../packs/brand.dart';
import '../packs/glass_layers.dart';
import '../scene.dart';
import '../spec.dart';
import '../time.dart';
import '../words.dart';
import '../looks/look.dart';
import '../looks/registry.dart';
import 'deliver.dart';
import 'languages.dart';
import 'model.dart';
import 'plan.dart';
import 'variants.dart';

/// Where the command line keeps a narrated reel's word times, relative to
/// the app's folder: `app_reels/voice/<reel>/timing.json`.
String timingPath(String reel) => 'app_reels/voice/$reel/timing.json';

/// The word times for [reel], read synchronously (reels are built inside a
/// widget test, where awaited disk reads hang); null when there are none
/// or they cannot be read.
Timing? loadTiming(String reel, {String? path}) {
  final file = File(path ?? timingPath(reel));
  if (!file.existsSync()) return null;
  try {
    final json = jsonDecode(file.readAsStringSync());
    return json is Map ? Timing.fromJson(json.cast<String, Object?>()) : null;
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  }
}

/// Where things sit in each frame: the phone (its zoom and where its centre
/// is), the spoken line, the step label, and how much the camera's zooms
/// are damped (a phone that fills a tall frame needs less).
class _Layout {
  final double zoom;
  final Offset pan;
  final Alignment lineAlign;
  final Offset lineOffset;
  final double lineWidth;
  final double lineSize;
  final bool plate;
  final Offset labelOffset;
  final double labelSize;
  final double damp;

  const _Layout({
    required this.zoom,
    required this.pan,
    required this.lineAlign,
    required this.lineOffset,
    required this.lineWidth,
    required this.lineSize,
    required this.plate,
    required this.labelOffset,
    required this.labelSize,
    required this.damp,
  });

  factory _Layout.of(Format format) {
    final stage = format.logical;
    final aspect = stage.height / stage.width;
    // 9:16: the phone above, the line on a plate below it.
    if (aspect > 1.5) {
      return _Layout(
        zoom: 0.48 * stage.width / 393,
        pan: Offset(0, -stage.height * 0.128),
        lineAlign: Alignment.bottomLeft,
        lineOffset: Offset.zero,
        lineWidth: 0.95,
        lineSize: stage.width * 0.056,
        plate: true,
        labelOffset: const Offset(0, -0.045),
        labelSize: stage.width * 0.029,
        damp: 0.45,
      );
    }
    // 4:5: the same, the phone a little smaller.
    if (aspect > 1.1) {
      return _Layout(
        zoom: 0.6 * stage.height / 852,
        pan: Offset(0, -stage.height * 0.13),
        lineAlign: Alignment.bottomLeft,
        lineOffset: Offset.zero,
        lineWidth: 0.95,
        lineSize: stage.width * 0.05,
        plate: true,
        labelOffset: const Offset(0, -0.03),
        labelSize: stage.width * 0.025,
        damp: 0.6,
      );
    }
    // 1:1: the phone right, the line beside it.
    if (aspect > 0.8) {
      return _Layout(
        zoom: 0.72 * stage.height / 852,
        pan: Offset(stage.width * 0.25, 0),
        lineAlign: Alignment.topLeft,
        lineOffset: const Offset(0, 0.33),
        lineWidth: 0.44,
        lineSize: stage.width * 0.044,
        plate: false,
        labelOffset: const Offset(0, 0.25),
        labelSize: stage.width * 0.022,
        damp: 0.6,
      );
    }
    // 16:9: the phone right of centre, the line large on the left.
    return _Layout(
      zoom: 0.2226 * stage.width / 393,
      pan: Offset(stage.width * 0.1713, 0),
      lineAlign: Alignment.topLeft,
      lineOffset: const Offset(0, 0.36),
      lineWidth: 0.466,
      lineSize: stage.width * 0.035,
      plate: false,
      labelOffset: const Offset(0, 0.29),
      labelSize: stage.width * 0.0125,
      damp: 1,
    );
  }
}

/// The layout of a poster image with a title ([PosterStyle.titled]): the
/// title takes the left of the frame (the top in tall ones, see
/// [posterSide]), and the phone is a little larger than in the video,
/// pushed to the other side. Only the phone's zoom and place matter: the
/// poster has no spoken line, and its title is set over it afterwards.
_Layout _posterLayout(Format format) {
  final video = _Layout.of(format);
  final stage = format.logical;
  // How tall the phone is, as a part of the frame's height (852 is the
  // phone's height in its own units).
  double zoomFor(double part) => part * stage.height / 852;
  final aspect = stage.height / stage.width;
  late final double part;
  late final Offset pan;
  switch (posterSide(
    format.pixels.width.round(),
    format.pixels.height.round(),
  )) {
    case PosterSide.top:
      part = aspect > 1.5 ? 0.66 : 0.68;
      // The phone sits on the foot of the frame, below the title.
      pan = Offset(0, (0.985 - part / 2 - 0.5) * stage.height);
    case PosterSide.left:
      part = aspect > 0.8 ? 0.8 : 0.93;
      pan = Offset(stage.width * (aspect > 0.8 ? 0.26 : 0.215), 0);
  }
  return _Layout(
    zoom: zoomFor(part),
    pan: pan,
    lineAlign: video.lineAlign,
    lineOffset: video.lineOffset,
    lineWidth: video.lineWidth,
    lineSize: video.lineSize,
    plate: video.plate,
    labelOffset: video.labelOffset,
    labelSize: video.labelSize,
    damp: video.damp,
  );
}

/// A narrated reel: the spec's script, timed by [timing] (or the estimate
/// when it is missing or no longer fits), drawn with [kit]'s screens in the
/// looks the plan's `looks` bands name (see `LookMix`; Clean Studio when the
/// spec names none). Each band's [Look] decides what follows; this class
/// has no look of its own.
///
/// - The plan's scenes are the kit's screens on one phone, each arriving
///   on its `go` by the look's transition (a push over 0.42 s, a zoom
///   through, a cut).
/// - `tap` presses a part or a point, `type` types into a real field (a
///   part) or draws the words into a box as they are said, `focus` closes
///   the camera in (the look's zoom, ×1.55 in Clean Studio) with the rest
///   dimmed, `lift` raises a part or a cut of the screen (×1.28), `scroll`
///   scrolls the screen's list. In 9:16 the zooms are damped to 0.45 of the
///   way.
/// - The spoken line sits as the look's captions put it (beside the phone,
///   on a plate under it in tall frames, on a pill, on cards), each word
///   lighting as it is said, anchors marked in the accent; a step label
///   above it from the line's chapter.
/// - When the look changes, the ground, the phone's body and the camera
///   blend over 0.5 s centred on the line that brings it, and the type and
///   moves change with that line.
/// - The end card is the spec's `end`, drawn by the end look's card, faded
///   in on `go: "end"`.
/// - The take plays as one [VoiceLine]; the music ducks under the plan's
///   `speech`; the plan's `sfx` are the cues; [Reel.captions] are the
///   plan's captions.
class NarratedReel {
  /// The spec, as read.
  final Map<String, Object?> spec;

  /// The app's screens and logos.
  final ReelKit kit;

  /// The app's colours and faces.
  final Brand brand;

  /// The frame.
  final Format format;

  /// The word times, from `timing.json`; null for none yet.
  final Timing? timing;

  /// Frames per second.
  final int fps;

  /// Frames blended per output frame.
  final int motionBlur;

  /// The spec's own ground, over the look's.
  final Backdrop? ground;

  /// A music bed.
  final Music? music;

  /// `all`, `effects` (no music) or `silent`.
  final String sound;

  /// Pictures over the whole reel.
  final List<Media> media;

  /// A hand for the taps.
  final TapHand? hand;

  /// The intro's logo, built from its clock; with [openLines], what plays
  /// before the voice.
  final Widget Function(Duration t)? open;

  /// The intro logo's box.
  final Size openSize;

  /// Lines the intro says before its logo.
  final List<String> openLines;

  /// How they arrive.
  final Reveal openReveal;

  /// How they look.
  final GlassWords? openWords;

  /// Where the intro's logo sits, moved from its place.
  final Offset openLogoOffset;

  /// The intro logo's size.
  final double openLogoScale;

  /// Whether the intro's logo zooms in.
  final bool openLogoZoom;

  /// Pictures in the intro.
  final List<Media> openMedia;

  /// The end card; its length is the plan's.
  final GlassEnd? end;

  /// The intro's logo by colour: given, it is drawn in the type's colour on
  /// the intro's look (ink on light, paper on dark) in place of [open].
  final Widget Function(Duration t, Color color)? openLogo;

  /// The end card's logo by colour, the same way, in place of [end]'s.
  final Widget Function(Duration t, Color color)? endLogo;

  /// Set to draw a poster image's frame instead of a video's: no spoken
  /// line, and with a title no step label, the phone laid out beside it.
  final PosterStyle? poster;

  /// A narrated reel.
  const NarratedReel({
    required this.spec,
    required this.kit,
    required this.brand,
    this.format = Format.vertical,
    this.timing,
    this.fps = 30,
    this.motionBlur = 1,
    this.ground,
    this.music,
    this.sound = 'all',
    this.media = const [],
    this.hand,
    this.open,
    this.openSize = const Size(220, 220),
    this.openLines = const [],
    this.openReveal = Reveal.words,
    this.openWords,
    this.openLogoOffset = Offset.zero,
    this.openLogoScale = 1,
    this.openLogoZoom = false,
    this.openMedia = const [],
    this.end,
    this.openLogo,
    this.endLogo,
    this.poster,
  });

  /// How long the intro and the voice overlap, as the one hands over.
  static const _introOverlap = Duration(milliseconds: 800);

  /// How long the end card takes to fade in.
  static const _endFade = Duration(milliseconds: 420);

  /// The plan this reel is drawn from, for [format].
  Map<String, Object?> plan(String name) => narrationPlan(
    spec,
    timing,
    format: format.name,
    name: name,
    labels: {for (final e in kit.screens.entries) e.key: e.value.label},
  );

  /// A render's choice of one look for the whole reel, over the spec's:
  /// `--dart-define=BLAQ_REEL_LOOK=` and the look's id (`blaq_reel looks
  /// --narrated` sets it, to compare looks). Empty for none.
  static const _override = String.fromEnvironment('BLAQ_REEL_LOOK');

  /// [spec] in the look [id] alone: every other choice of look left out.
  static Map<String, Object?> wearing(Map<String, Object?> spec, String id) => {
    for (final e in spec.entries)
      if (!const {'look', 'chapters', 'borrow'}.contains(e.key))
        e.key: switch (e.key) {
          'lines' => [
            for (final l in (e.value as List? ?? const []))
              if (l is Map)
                ({...l}
                  ..remove('look')
                  ..remove('borrow'))
              else
                l,
          ],
          'end' when e.value is Map => {...(e.value! as Map)}..remove('look'),
          'formats' when e.value is Map => {
            for (final f in (e.value! as Map).entries)
              f.key: f.value is Map
                  ? ({...(f.value as Map)}
                      ..remove('look')
                      ..remove('borrow'))
                  : f.value,
          },
          _ => e.value,
        },
    'look': id,
  };

  /// The reel.
  Reel build(String name) {
    // A comparison render wears one look throughout; a Glass Layers ground's
    // name (the same define) is not a look and is left to the packs.
    if (_override.isNotEmpty &&
        lookRegistry.containsKey(_override) &&
        (spec['look'] != _override ||
            LookMix.of(spec).named.any((n) => n.id != _override))) {
      return NarratedReel(
        spec: wearing(spec, _override),
        kit: kit,
        brand: brand,
        format: format,
        timing: timing,
        fps: fps,
        motionBlur: motionBlur,
        ground: ground,
        music: music,
        sound: sound,
        media: media,
        hand: hand,
        open: open,
        openSize: openSize,
        openLines: openLines,
        openReveal: openReveal,
        openWords: openWords,
        openLogoOffset: openLogoOffset,
        openLogoScale: openLogoScale,
        openLogoZoom: openLogoZoom,
        openMedia: openMedia,
        end: end,
        openLogo: openLogo,
        endLogo: endLogo,
      ).build(name);
    }
    final script = NarrationScript.fromSpec(spec)!;
    final used = usableTiming(script, timing);
    final p = plan(name);
    final layout = poster?.titled == true
        ? _posterLayout(format)
        : _Layout.of(format);
    final beats = LookBeats.fromPlan(p);
    double n(Object? x) => (x! as num).toDouble();
    List<Map<String, Object?>> list(String key) =>
        (p[key]! as List).cast<Map<String, Object?>>();

    // ── The looks, from the plan's bands ─────────────────────────────────
    final mix = LookMix.of(spec, format: format.name)..check(lookRegistry.keys);
    final ctx = LookContext(format: format, ground: ground);
    final parts = <String, Look>{}, built = <String, Look>{};
    Look lookOf(LookPick pick) => built[pick.key] ??= buildPick(
      pick,
      brand,
      ctx,
      reelLook: mix.reel.look,
      cache: parts,
    );
    final bands = [
      for (final b in list('looks'))
        _Band(
          n(b['s']),
          n(b['e']),
          LookPick(
            '${b['look']}',
            (b['borrow'] as Map?)?.cast<String, String>() ?? const {},
          ),
          '${b['part']}',
        ),
    ];
    for (final b in bands) {
      b.look = lookOf(b.pick);
    }
    final looks = _Looks(bands);

    final intro = n(p['intro']);
    final length = n(p['length']);
    final planScenes = list('scenes');
    final endIndex = planScenes.indexWhere((s) => s['screen'] == 'end');
    final endAt = endIndex < 0 ? length : n(planScenes[endIndex]['s']);
    // The voice's stretch runs from the intro's end; its clock is the
    // video's less the intro.
    Duration local(double t) => (t - intro).s;
    double reelTime(Duration t) => t.inMicroseconds / 1e6 + intro;
    final bodyLength = local(endAt) + (endIndex < 0 ? Duration.zero : _endFade);
    final bodyLooks = {
      for (final b in bands)
        if (b.part != 'Intro' && b.part != 'End card') b.look!,
    };
    final introLook = looks.at(0);
    final endLook = looks.at(length - 1e-3);

    // ── Where each look puts the phone ───────────────────────────────────
    // A look that fills the frame scales the screen until it covers it, and
    // rests it on a part of the screen; the rest are the format's.
    final stageSize = format.logical;
    final phoneSize = Device.iphone.size;
    final cover = math.max(
      stageSize.width / phoneSize.width,
      stageSize.height / phoneSize.height,
    );
    double zoomOf(Look l) =>
        (l.device.fill ? cover : layout.zoom) * l.device.scale;
    Offset panOf(Look l) {
      if (!l.device.fill) return layout.pan;
      final slack = math.max(
        0.0,
        (phoneSize.height * zoomOf(l) - stageSize.height) / 2,
      );
      return Offset(0, -l.device.fillAlign * slack);
    }

    // ── Looks that hold the phone back until the payoff ──────────────────
    // The stretches of the voice in which the product is out of the frame.
    final holds = <(double, double)>[];
    for (final b in bands) {
      if (b.part == 'Intro' || b.part == 'End card') continue;
      if (b.look!.device.arrive != LookArrival.payoff) continue;
      final to = math.min(b.e, math.max(beats.payoff, b.s));
      if (to - b.s < 0.05) continue;
      if (holds.isNotEmpty && b.s - holds.last.$2 < 0.01) {
        holds.last = (holds.last.$1, to);
      } else {
        holds.add((b.s, to));
      }
    }
    bool held(double t) => holds.any((h) => t >= h.$1 - 0.25 && t < h.$2);

    // The phone's presence over the voice's clock: out as a look that holds
    // it back takes over, back with a pop when the payoff comes.
    Track? presence, pop;
    if (holds.isNotEmpty) {
      Track chain(double rest, double away, Curve into) {
        var t = holds.first.$1 - intro < 0.3
            ? Track.from(away)
            : Track.from(rest);
        for (final (from, to) in holds) {
          var a = local(from);
          if (a < t.end) a = t.end;
          final b = local(to);
          if (t.end >= a - 250.ms) {
            t = t.hold(a);
          } else {
            t = t.hold(a - 250.ms).to(a + 250.ms, away, Ease.inOut);
          }
          t = t.hold(b).to(b + 650.ms, rest, into);
        }
        return t;
      }

      presence = chain(1, 0, Ease.out);
      pop = chain(1, 0.8, Ease.pop);
    }

    // ── The screens, one layer each, taking turns in one phone ───────────
    final screens = [
      for (final s in planScenes)
        if (s['screen'] != 'end') s,
    ];
    final actions = list('actions');
    // Product diagrams: while one shows, the phone makes room beside it and
    // the camera does not close in on it.
    final drawn = [
      for (final a in actions)
        if (a['kind'] == 'diagram') a,
    ];
    final windows = [
      for (final a in drawn) (n(a['t']), n(a['e']) + diagramLeave),
    ];
    int sceneAt(double t) {
      for (var k = screens.length - 1; k >= 0; k--) {
        if (t >= n(screens[k]['s']) - 1e-6) return k;
      }
      return 0;
    }

    double damp(double z) => 1 + (z - 1) * layout.damp;
    Rect rectOf(Object? box) {
      final b = [for (final x in box! as List) (x as num).toDouble()];
      return Rect.fromLTWH(b[0], b[1], b[2], b[3]);
    }

    Pick pick(Object? part) =>
        ReelSpec.pick((part! as Map).cast<String, Object?>());
    final device = Device.iphone.unshadowed;
    const push = Duration(milliseconds: 420);
    // What taps a screen: `"hand": "cursor"` (a desktop pointer that clicks
    // and types), a picture (`"hand": {…}`, the reel's), else the hand of
    // the look in force as the screen arrives.
    Pointer? pointerAt(double t) {
      final h = spec['hand'];
      if (h is Map) return null;
      final look = looks.at(t);
      if (h != 'cursor' && look.moves.hand != HandMove.cursor) return null;
      return Pointer(outline: look.tokens.ink, ripple: look.tokens.ink);
    }

    // A screen's corners and edge are the look's in force as it arrives.
    Device deviceOf(Look l) =>
        device.shaped(radius: l.device.radius, edge: !l.device.bare);
    final layers = <Layer>[
      // The phone's body and shadow, drawn once under every screen, in the
      // colours of the look in force. A look that shows the screen alone
      // draws none.
      Layer.timed(
        (t) {
          final (a, b, f) = looks.blend(reelTime(t));
          LookDevice d(Look l) => l.device;
          Color body(Look l) => d(l).body ?? l.tokens.ink;
          double drawn(Look l) => d(l).bare ? 0 : 1;
          double radius(Look l) => (d(l).radius ?? device.radius) + 8.6;
          final glowA = d(a).glow, glowB = d(b).glow;
          return _PhoneBody(
            color: f >= 1 ? body(b) : Color.lerp(body(a), body(b), f)!,
            radius: f >= 1 ? radius(b) : _lerp(radius(a), radius(b), f),
            shadow: f >= 1 ? d(b).shadow : _lerp(d(a).shadow, d(b).shadow, f),
            glow: glowB ?? glowA,
            glowStrength: (glowA == null ? 0 : 1 - f) + (glowB == null ? 0 : f),
            visible: f >= 1 ? drawn(b) : _lerp(drawn(a), drawn(b), f),
          );
        },
        size: device.size + const Offset(17.2, 17.2),
        motion: presence == null ? null : Motion(opacity: presence, scale: pop),
      ),
    ];
    final usedScreens = <ReelScreen>[];
    // How each screen arrives: the move of the look in force as it does.
    TransitionMove arrival(int k) =>
        looks.at(n(screens[k]['s'])).moves.transition;
    final lifted = <(Duration, Duration)>[];
    final screenLayers = <int>[];
    for (var k = 0; k < screens.length; k++) {
      final sc = screens[k];
      final id = '${sc['screen']}';
      final rs =
          kit.screens[id] ??
          (throw FormatException('No screen "$id" in the kit'));
      if (!usedScreens.contains(rs)) usedScreens.add(rs);
      final s = local(n(sc['s'])), e = local(n(sc['e']));
      final first = k == 0, last = k == screens.length - 1;
      final inMove = first ? TransitionMove.push : arrival(k);
      final outMove = last ? TransitionMove.push : arrival(k + 1);
      final (opacity, slide, scale) = _turns(
        s: s,
        e: e,
        first: first,
        last: last,
        inMove: inMove,
        outMove: outMove,
        push: push,
      );

      final taps = <Tap>[];
      final typing = <TypeText>[];
      final lifts = <Lift>[];
      final spots = <Spotlight>[];
      final boxes = <TypeBox>[];
      final moves = <ScreenMove>[];
      var scroll = Track.from(0);
      var scrolled = false;
      for (final a in actions) {
        final kind = a['kind'];
        final t = n(a['t']);
        if (kind == 'go' || sceneAt(t) != k) continue;
        // With the product out of the frame, what would play on it is
        // left out; the screen still scrolls and is typed into, so it is
        // as it should be when it arrives.
        if (held(t) &&
            kind != 'scroll' &&
            !(kind == 'type' && a['into'] is! List)) {
          continue;
        }
        final look = looks.at(t);
        final tk = look.tokens;
        final face = TextStyle(
          fontFamily: look.type.text ?? brand.text,
          fontWeight: FontWeight.w700,
        );
        final at = local(t);
        final box = a['box'];
        final part = a['part'];
        switch (kind) {
          case 'tap':
            final press = a['press'] == true;
            taps.add(
              part != null
                  ? Tap(
                      where: pick(part),
                      at: at,
                      press: press,
                      sound: null,
                      ink: tk.ink,
                    )
                  : Tap.onScreen(
                      Offset(
                        ((box! as List)[0] as num).toDouble(),
                        ((box as List)[1] as num).toDouble(),
                      ),
                      at: at,
                      press: press,
                      sound: null,
                      ink: tk.ink,
                    ),
            );
          case 'type':
            final into = a['into'];
            final words = (a['words'] as List? ?? const [])
                .cast<Map<String, Object?>>();
            final text = '${a['text'] ?? ''}';
            if (into is List && into.length == 4) {
              boxes.add(
                TypeBox(
                  box: rectOf(into),
                  words: [
                    for (final w in words) (local(n(w['t'])), '${w['w']}'),
                  ],
                  background: tk.typeBox,
                  color: tk.typeInk,
                  caret: tk.accent,
                  style: TextStyle(
                    fontFamily: look.type.text ?? brand.text,
                    fontWeight: FontWeight.w600,
                    height: 1.28,
                  ),
                ),
              );
            } else {
              // Into a real field, key by key, over the words it is said
              // with.
              final said = words.isEmpty
                  ? 1.2
                  : n(words.last['t']) - n(words.first['t']) + 0.3;
              final each = (said * 1000 / math.max(1, text.length))
                  .clamp(35, 110)
                  .round();
              typing.add(
                TypeText(
                  where: into is Map ? pick(into) : null,
                  text: text,
                  at: at,
                  perCharacter: Duration(milliseconds: each),
                ),
              );
            }
          case 'focus':
            // The action's style: its own, the spec's `focusStyle`, else
            // the look's (the plan has worked it out).
            final style = FocusMove.values.firstWhere(
              (m) => m.name == a['style'],
              orElse: () => look.moves.focus,
            );
            final spot = style == FocusMove.spot;
            final calm = inDiagram(t, windows);
            spots.add(
              Spotlight(
                where: part == null ? null : pick(part),
                box: box is List && box.length == 4 ? rectOf(box) : null,
                at: at,
                until: local(n(a['e'] ?? t + 1)),
                zoom: calm ? 1 : damp(look.camera.focusZoom),
                // A poster keeps the zoom and the ring but not the dim: a
                // still greyed round one part reads as a dull picture.
                dim: poster != null
                    ? 0
                    : spot
                    ? math.max(0.55, look.camera.dim)
                    : look.camera.dim,
                ring: spot ? 0 : 4.5,
                color: tk.ink,
                brackets: style == FocusMove.brackets ? tk.accent : null,
                pull: calm ? 0 : look.camera.pull,
                keepCovered: look.device.fill,
                rest: look.camera.rest,
              ),
            );
          case 'lift':
            final until = local(n(a['e'] ?? t + 1.5));
            final height = look.camera.liftHeight;
            lifted.add((at, until));
            final rise = Motion(
              z: Track.from(0)
                  .hold(at)
                  .to(at + 450.ms, height)
                  .hold(until)
                  .to(until + 300.ms, 0),
              y: Track.from(
                0,
              ).hold(at).to(at + 450.ms, -10).hold(until).to(until + 300.ms, 0),
              // Only while it is up: the copy sits exactly on the screen.
              opacity: Track([
                const Keyframe(Duration.zero, 0, ease: Ease.linear),
                Keyframe(at - 1.ms, 0, ease: Ease.linear),
                Keyframe(at, 1, ease: Ease.linear),
                Keyframe(until + 300.ms, 1, ease: Ease.linear),
                Keyframe(until + 301.ms, 0, ease: Ease.linear),
              ]),
            );
            final cut = box is List && box.length == 4 ? rectOf(box) : null;
            lifts.add(
              cut != null
                  ? Lift.box(cut, motion: rise, shadow: 0.3)
                  : Lift(
                      where: pick(part),
                      motion: rise,
                      radius: kit.liftRadius,
                      shadow: 0.3,
                    ),
            );
            spots.add(
              Spotlight(
                where: cut == null ? pick(part) : null,
                box: cut,
                at: at,
                until: until,
                zoom: inDiagram(t, windows) ? 1 : damp(look.camera.liftZoom),
                dim: poster != null ? 0 : 0.32,
                cut: false,
                color: tk.ink,
                fadeIn: 450.ms,
                fadeOut: 300.ms,
                pull: inDiagram(t, windows) ? 0 : look.camera.pull,
                keepCovered: look.device.fill,
                rest: look.camera.rest,
              ),
            );
          case 'scroll':
            scroll = scroll.hold(at).to(at + 800.ms, n(a['to'] ?? 0));
            scrolled = true;
          case 'count':
            final cut = box is List && box.length == 4 ? rectOf(box) : null;
            if (cut == null && part == null) break;
            final done = n(a['e'] ?? t + countMin);
            moves.add(
              CountUp(
                where: cut == null ? pick(part) : null,
                box: cut,
                at: at,
                end: local(done),
                until: a['hold'] is num ? local(done + n(a['hold'])) : null,
                from: n(a['from'] ?? 0),
                to: n(a['to'] ?? 0),
                decimals: (a['decimals'] as num?)?.toInt() ?? 2,
                group: '${a['group'] ?? ','}',
                point: '${a['point'] ?? '.'}',
                prefix: '${a['prefix'] ?? ''}',
                suffix: '${a['suffix'] ?? ''}',
                background: _hex(a['bg']),
                color: _hex(a['color']),
                style: face,
              ),
            );
          case 'pill':
            final spot = a['at'];
            final place = PillPlace.values.where((p) => p.name == a['place']);
            moves.add(
              PillPop(
                where: part == null ? null : pick(part),
                // With nowhere named, over the middle of the screen.
                box: part != null
                    ? null
                    : spot is List && spot.length == 4
                    ? rectOf(spot)
                    : spot is List && spot.length == 2
                    ? Rect.fromLTWH(n(spot[0]), n(spot[1]), 0, 0)
                    : const Rect.fromLTWH(0.5, 0.45, 0, 0),
                at: at,
                until: local(n(a['e'] ?? t + 2)),
                text: '${a['text'] ?? ''}',
                tick: a['tick'] == true,
                glow: a['glow'] != false,
                place: place.isEmpty ? PillPlace.above : place.first,
                fill: tk.ink,
                ink: tk.typeInk,
                accent: tk.accent,
                style: face,
              ),
            );
        }
      }
      final shown = presence == null ? opacity : opacity.times(presence);
      final popped = pop == null
          ? scale
          : (scale == null ? pop : scale.times(pop));
      screenLayers.add(layers.length);
      layers.add(
        Layer.screen(
          rs.widget,
          device: deviceOf(looks.at(n(sc['s']))),
          statusBar: kit.statusBar,
          motion: popped == null
              ? Motion(opacity: shown)
              : Motion(opacity: shown, scale: popped),
          slide: slide,
          taps: taps,
          typing: typing,
          lifts: lifts,
          spotlights: spots,
          boxes: boxes,
          moves: moves,
          pointer: pointerAt(n(sc['s'])),
          scrolls: [
            ...rs.scrolls,
            if (scrolled) Scroll(offset: scroll),
          ],
        ),
      );
    }

    // ── The spoken line and the step label ───────────────────────────────
    // (A poster image's frame has no spoken line caught mid-sentence.)
    final lines = poster == null
        ? list('lines')
        : const <Map<String, Object?>>[];
    final words = <Words>[];
    // Where each line sits, for the looks' props.
    final lineBoxes = <Rect>[];
    for (var l = 0; l < lines.length; l++) {
      final line = lines[l];
      final ws = (line['words']! as List).cast<Map<String, Object?>>();
      if (ws.isEmpty) continue;
      // On screen for the plan's window, leaving in the last 0.15 s of it.
      final show = (line['show']! as Map).cast<String, Object?>();
      final at = n(show['s']);
      if (at >= endAt) {
        lineBoxes.add(Rect.zero);
        continue;
      }
      final turn = n(show['e']);
      final until = turn >= endAt - 1e-3 ? null : turn - 0.15;
      final spoken = _spoken(
        looks.at(at),
        layout,
        _marked(script.lines[l], [for (final w in ws) '${w['w']}']),
        [for (final w in ws) local(n(w['s']))],
        at: local(at),
        until: until == null ? null : local(until),
      );
      words.addAll(spoken);
      lineBoxes.add(_boxOf(spoken.first));
    }
    // (A poster image with a title has no step label either.)
    final chapters = poster?.titled == true
        ? const <Map<String, Object?>>[]
        : list('chapters');
    for (var c = 0; c < chapters.length; c++) {
      final at = n(chapters[c]['t']);
      if (at >= endAt) continue;
      final look = looks.at(math.max(intro, at + 0.3));
      if (!look.type.label) continue;
      final next = c + 1 < chapters.length ? n(chapters[c + 1]['t']) : null;
      final tk = look.tokens;
      // On a plate (tall frames), in whichever of ink and paper reads on it.
      final ink = layout.plate
          ? _readableOn(tk.plate, over: tk.ground)
          : tk.ink;
      words.add(
        Words(
          // In the reel's language: `ÉTAPE 02` in French.
          '{${stepWord(specLanguage(spec))} '
          '${'${chapters[c]['n']}'.padLeft(2, '0')}}   '
          '${'${chapters[c]['name']}'.toUpperCase()}',
          at: local(math.max(intro, at)),
          // Gone (it leaves over 450 ms) before the next label rises in.
          until: next == null || next >= endAt ? null : local(next - 0.5),
          reveal: Reveal.fade,
          rise: 300.ms,
          style: look.type.small(brand, layout.labelSize, ink),
          accent: tk.accent,
          marker: true,
          markerBox: true,
          markerColor: ink,
          align: Alignment.topLeft,
          textAlign: TextAlign.left,
          offset: layout.labelOffset,
          // Over the phone when the camera closes in, in tall frames.
          plate: layout.plate ? tk.plate : null,
        ),
      );
    }

    // ── Product diagrams, beside the phone ───────────────────────────────
    final rooms = <(double, double, DiagramRoom)>[];
    final diagrams = <FrameDiagram>[];
    final unseen = <String, int>{};
    // The layer holding [id] at [t]: the last time it came before then,
    // else its first; a screen the reel never shows is laid out unseen.
    int layerOf(String id, double t) {
      var best = -1;
      for (var k = 0; k < screens.length; k++) {
        if (screens[k]['screen'] != id) continue;
        if (best < 0 || n(screens[k]['s']) <= t + 1e-6) best = k;
      }
      if (best >= 0) return screenLayers[best];
      return unseen[id] ??= () {
        final rs =
            kit.screens[id] ??
            (throw FormatException('No screen "$id" in the kit'));
        layers.add(
          Layer.screen(
            rs.widget,
            device: deviceOf(looks.at(t)),
            statusBar: kit.statusBar,
            motion: Motion(opacity: Track.from(0)),
          ),
        );
        return layers.length - 1;
      }();
    }

    for (final a in drawn) {
      final t = n(a['t']), e = n(a['e']);
      final look = looks.at(t);
      final zoom = zoomOf(look);
      final from = local(t), to = local(e + diagramLeave);
      // Worked out as it is drawn, when the words' type has loaded.
      final room = LiveRoom(
        () => diagramRoom(
          stage: stageSize,
          safe: format.safe,
          phone: Rect.fromCenter(
            center: stageSize.center(Offset.zero) + panOf(look),
            width: device.size.width * zoom,
            height: device.size.height * zoom,
          ),
          avoid: [
            for (final w in words)
              if (w.at <= to && (w.until == null || w.until! >= from))
                _boxOf(w),
          ],
          // A look with props of its own round the phone gets a panel.
          panel: !look.props.isEmpty,
        ),
      );
      rooms.add((t, e, room));
      diagrams.add(
        diagramFromPlan(
          a,
          local: local,
          layerOf: layerOf,
          pick: ReelSpec.pick,
          room: room,
          style: DiagramStyle.of(look, brand, size: layout.labelSize * 1.15),
          phoneScale: zoom * room.scale,
        ),
      );
    }

    // ── The camera: each look's drift, pose and depth, blended ───────────
    final drift = {
      for (final l in bodyLooks)
        l: Track.from(
          zoomOf(l) * l.camera.driftFrom,
        ).to(bodyLength, zoomOf(l) * l.camera.driftTo, Ease.linear),
    };
    // Lifted parts are where the focus goes, on looks with depth blur.
    var focus = Track.from(0);
    var liftedAny = false;
    for (final (at, until) in lifted) {
      focus = focus
          .hold(at)
          .to(at + 450.ms, 1)
          .hold(until)
          .to(until + 300.ms, 0);
      liftedAny = true;
    }
    CameraPose poseOf(Look l, Duration t) {
      final d = l.device, c = l.camera;
      final w = d.period <= 0
          ? 0.0
          : 2 * math.pi * (t.inMicroseconds / 1e6) / d.period;
      final f = liftedAny ? focus.at(t) : 0.0;
      // A look that punches in as the screen changes: out over a third of a
      // second after each cut.
      final punch = c.kick == 0
          ? 0.0
          : c.kick *
                (1 -
                    Ease.out.transform(
                      (beats.sinceCut(reelTime(t)) / 0.34).clamp(0.0, 1.0),
                    ));
      // Room for a diagram: the phone shrinks and moves aside.
      final (made, room) = roomAt(reelTime(t), rooms);
      return CameraPose(
        tilt: d.tilt + d.sway * 0.5 * math.sin(w * 0.7),
        turn: d.turn + d.sway * math.sin(w),
        roll: d.roll,
        zoom:
            (drift[l] ?? drift.values.first).at(t) *
            (1 + punch) *
            (room == null ? 1 : 1 + (room.scale - 1) * made),
        pan: panOf(l) + (room == null ? Offset.zero : room.shift * made),
        focus: c.liftHeight * f,
        aperture: c.aperture,
        depth: c.depth,
        distance: c.distance,
      );
    }

    final body = Scene(
      name: 'voice',
      length: bodyLength,
      camera: Camera.of((t) {
        final (a, b, f) = looks.blend(reelTime(t));
        if (f >= 1) return poseOf(b, t);
        final pa = poseOf(a, t), pb = poseOf(b, t);
        return CameraPose(
          tilt: _lerp(pa.tilt, pb.tilt, f),
          turn: _lerp(pa.turn, pb.turn, f),
          roll: _lerp(pa.roll, pb.roll, f),
          zoom: _lerp(pa.zoom, pb.zoom, f),
          pan: Offset.lerp(pa.pan, pb.pan, f)!,
          focus: _lerp(pa.focus, pb.focus, f),
          aperture: _lerp(pa.aperture, pb.aperture, f),
          depth: _lerp(pa.depth, pb.depth, f),
          distance: pa.distance == null && pb.distance == null
              ? null
              : _lerp(pa.distance ?? 1100, pb.distance ?? 1100, f),
        );
      }),
      layers: layers,
      words: words,
      diagrams: diagrams,
      art: [
        for (final l in bodyLooks)
          for (final (painter, front) in [
            (l.props.behind, false),
            (l.props.front, true),
          ])
            if (painter != null)
              FrameArt((canvas, stage, t) {
                final rt = reelTime(t);
                final strength = looks.presence(l, rt);
                if (strength <= 0) return;
                final pose = poseOf(l, t);
                painter(
                  canvas,
                  stage,
                  LookFrame(
                    look: l,
                    t: rt,
                    strength: strength,
                    phone: Rect.fromCenter(
                      center: stage.center(Offset.zero) + pose.pan,
                      width: device.size.width * pose.zoom,
                      height: device.size.height * pose.zoom,
                    ),
                    beats: beats,
                    lineBoxes: lineBoxes,
                  ),
                );
              }, front: front),
      ],
      cues: [
        for (final c in list('sfx'))
          if (n(c['t']) >= intro) Cue(local(n(c['t'])), '${c['sound']}'),
      ],
    );

    // ── Intro and end card ───────────────────────────────────────────────
    Widget Function(Duration)? logoIn(
      Widget Function(Duration t, Color color)? builder,
      Widget Function(Duration t)? given,
      Look look,
    ) => builder == null
        ? given
        : (t) => builder(t, look.light ? brand.ink : brand.paper);
    GlassLayers pack(Look look, {GlassEnd? end, Duration? openLength}) =>
        GlassLayers(
          brand: brand,
          format: format,
          fps: fps,
          look: look.light ? GlassLook.studio : GlassLook.ink,
          ground: look.tokens.ground,
          statusBar: kit.statusBar,
          open: logoIn(openLogo, open, look),
          openSize: openSize,
          openLength: openLength ?? 2.s,
          openLines: openLines,
          openReveal: openReveal,
          openWords: openWords,
          openLogoOffset: openLogoOffset,
          openLogoScale: openLogoScale,
          openLogoZoom: openLogoZoom,
          openMedia: openMedia,
          beats: [
            for (final s in usedScreens)
              if (!s.isComponent) GlassBeat('', screen: s.widget),
          ],
          end: end,
        );

    final scenes = <Scene>[];
    final transitions = <Transition>[];
    if (intro > 0) {
      scenes.add(
        pack(introLook, openLength: intro.s + _introOverlap).openScene(),
      );
      transitions.add(
        const Transition.zoomThrough(length: _introOverlap, sound: null),
      );
    }
    scenes.add(body);
    if (endIndex >= 0) {
      final endLength = (length - endAt).s;
      final card = end;
      Scene endScene;
      if (card != null) {
        final logo = logoIn(endLogo, card.logo, endLook)!;
        final fitted = GlassEnd(
          logo: logo,
          logoSize: card.logoSize,
          line: card.line,
          url: card.url,
          fan: card.fan,
          length: endLength,
          lineWords: card.lineWords,
          urlWords: card.urlWords,
          logoOffset: card.logoOffset,
          logoScale: card.logoScale,
          blur: card.blur,
          logoZoom: card.logoZoom,
          media: card.media,
        );
        final drawn = endLook.end(
          LookEndCard(
            look: endLook,
            brand: brand,
            format: format,
            logo: logo,
            logoSize: card.logoSize,
            logoScale: card.logoScale,
            logoOffset: card.logoOffset,
            line: card.line,
            url: card.url,
            length: endLength,
            screens: [
              for (final s in usedScreens)
                if (!s.isComponent) s.widget,
            ],
            statusBar: kit.statusBar,
            glass: () => pack(endLook, end: fitted).endScene(fitted),
          ),
        );
        // The plan's chime plays as the card comes; not the card's own.
        endScene = Scene(
          name: 'end',
          length: endLength,
          camera: drawn.camera,
          layers: drawn.layers,
          words: drawn.words,
          media: drawn.media.isEmpty ? card.media : drawn.media,
          art: drawn.art,
        );
      } else {
        endScene = Scene(
          name: 'end',
          length: endLength,
          camera: Camera.still(const CameraPose()),
        );
      }
      scenes.add(endScene);
      transitions.add(const Transition.fade(length: _endFade));
    }

    // Hero clips on their words: once, from the anchor for their length,
    // full frame or in a box, in front of the reel or behind it.
    final heroes = [
      for (final a in actions)
        if (a['kind'] == 'hero' && a['frames'] is String)
          Media(
            frames: a['frames']! as String,
            fps: n(a['fps'] ?? 30),
            box: a['box'] is List
                ? rectOf(a['box'])
                : const Rect.fromLTWH(0, 0, 1, 1),
            at: n(a['t']).s,
            until: n(a['e']).s,
            behind: a['behind'] == true,
            fit: a['box'] is List ? BoxFit.contain : BoxFit.cover,
            loop: false,
          ),
    ];

    final take = used.timing.audio;
    final voiced = take != null && !used.stale && sound != 'silent';
    // The music starts where the plan put it, when it synced to its beats.
    final synced = (p['beats'] as Map?)?.cast<String, Object?>();
    final bed = music;
    final placed = bed != null && synced?['offset'] is num
        ? bed.withOffset((synced!['offset']! as num).s)
        : bed;
    if (synced != null) {
      debugPrint(
        'blaq_reel: beats: ${synced['bpm']} BPM; moved ${synced['moved']} '
        'screen changes; the music starts ${synced['offset']} s in',
      );
    }
    return Reel(
      name: name,
      format: format,
      fps: fps,
      backdrop: looks.ground(),
      scenes: scenes,
      transitions: transitions,
      motionBlur: motionBlur,
      media: [...media, ...heroes],
      hand: hand,
      captions: captionCues(script, used.timing, offset: intro),
      soundtrack: Soundtrack(
        music: sound == 'all' ? placed : null,
        voice: [
          if (voiced)
            VoiceLine(intro.s, take, script.lines.map((l) => l.text).join(' ')),
        ],
        cues: sound != 'silent',
        cueGain: -9,
        speech: [
          for (final s in list('speech'))
            (start: n(s['s']).s, end: n(s['e']).s),
        ],
      ),
    );
  }

  /// The spoken line [text] (anchors in braces), each word said at its
  /// time in [times], drawn as [look]'s captions put it.
  List<Words> _spoken(
    Look look,
    _Layout layout,
    String text,
    List<Duration> times, {
    required Duration at,
    required Duration? until,
  }) {
    final tk = look.tokens;
    final size = layout.lineSize * look.type.size.of(format);
    final cased = look.type.cased(text);
    switch (look.moves.captions) {
      case CaptionMove.beside:
      case CaptionMove.plate:
        final plate = layout.plate || look.moves.captions == CaptionMove.plate;
        return [
          Words(
            cased,
            at: at,
            until: until,
            reveal: Reveal.spoken,
            times: times,
            style: look.type.line(brand, size, tk.ink),
            accent: tk.ink,
            marker: true,
            markerColor: tk.marker ?? tk.accent,
            align: layout.lineAlign,
            textAlign: TextAlign.left,
            maxWidth: layout.lineWidth,
            offset: layout.lineOffset,
            plate: plate ? tk.plate : null,
            plateBlur: plate ? tk.plateBlur : 0,
            plateRadius: plate ? tk.plateRadius : 0,
          ),
        ];
      case CaptionMove.pill:
        final bg = tk.accent;
        final ink = tk.onAccent ?? _readableOn(bg);
        return [
          Words(
            cased,
            at: at,
            until: until,
            reveal: Reveal.spoken,
            times: times,
            unspoken: 0.35,
            style: look.type.line(brand, size * 0.8, ink),
            accent: ink,
            align: layout.plate ? Alignment.bottomCenter : layout.lineAlign,
            textAlign: layout.plate ? TextAlign.center : TextAlign.left,
            maxWidth: layout.lineWidth,
            offset: layout.plate ? Offset.zero : layout.lineOffset,
            plate: bg,
            plateRadius: 0.7,
          ),
        ];
      case CaptionMove.over:
        // Large over the foot of the frame, on the look's own scrim: no
        // plate, and the key words in the accent.
        return [
          Words(
            cased,
            at: at,
            until: until,
            reveal: Reveal.spoken,
            times: times,
            unspoken: 0.3,
            style: look.type.line(brand, size, tk.ink),
            accent: tk.accent,
            align: Alignment.bottomLeft,
            textAlign: TextAlign.left,
            maxWidth: layout.plate ? layout.lineWidth : 0.9,
          ),
        ];
      case CaptionMove.cards:
        // A few words at a time: a card ends at a comma or full stop, or
        // after three words; anchor words keep their braces.
        final ws = cased.split(' ');
        final cards = <(int, int)>[];
        var from = 0;
        var depth = 0;
        for (var i = 0; i < ws.length; i++) {
          depth += '{'.allMatches(ws[i]).length - '}'.allMatches(ws[i]).length;
          final stop = RegExp(r'[,.;:!?]\}?$').hasMatch(ws[i]);
          if (i == ws.length - 1 || (depth == 0 && (stop || i - from >= 2))) {
            cards.add((from, i + 1));
            from = i + 1;
          }
        }
        final out = <Words>[];
        for (var c = 0; c < cards.length; c++) {
          final (a, b) = cards[c];
          var chunk = ws.sublist(a, b).join(' ');
          // A card that opens or closes inside an anchor gets its own brace.
          final opens = '{'.allMatches(chunk).length;
          final closes = '}'.allMatches(chunk).length;
          if (closes > opens) chunk = '{$chunk';
          if (opens > closes) chunk = '$chunk}';
          final keyCard = chunk.contains('{');
          final bg = keyCard ? tk.accent : tk.plate;
          final ink = keyCard
              ? (tk.onAccent ?? _readableOn(bg))
              : _readableOn(bg);
          final start = c == 0 ? at : times[a] - 120.ms;
          final end = c + 1 < cards.length
              ? times[cards[c + 1].$1] - 120.ms
              : until;
          out.add(
            Words(
              chunk.replaceAll('{', '').replaceAll('}', ''),
              at: start < at ? at : start,
              until: end == null ? null : end - 150.ms,
              reveal: Reveal.words,
              stagger: 70.ms,
              rise: 320.ms,
              style: look.type.line(brand, size, ink),
              accent: ink,
              align: layout.plate ? Alignment.bottomCenter : layout.lineAlign,
              textAlign: layout.plate ? TextAlign.center : TextAlign.left,
              maxWidth: layout.lineWidth,
              offset: layout.plate ? Offset.zero : layout.lineOffset,
              plate: bg,
              plateRadius: 0.22,
            ),
          );
        }
        return out;
    }
  }

  /// Where [w] sits in the frame as the stage lays it out: aligned inside
  /// the safe area, moved by its offset, with its plate's padding.
  Rect _boxOf(Words w) {
    final stage = format.logical, safe = format.safe;
    final area = Rect.fromLTRB(
      stage.width * safe.left,
      stage.height * safe.top,
      stage.width * (1 - safe.right),
      stage.height * (1 - safe.bottom),
    );
    final fitted = w.fitted(area.width * w.maxWidth);
    var size = WordsPainter.layout(fitted, area.width * w.maxWidth).size;
    if (w.plate != null) {
      final em = w.style.fontSize ?? 40;
      size += Offset(em * 0.56, em * 0.3);
    }
    final at = w.align.inscribe(size, area).topLeft;
    return (at +
            Offset(w.offset.dx * stage.width, w.offset.dy * stage.height)) &
        size;
  }

  /// The brand's ink or paper, whichever reads better on [bg] (laid over
  /// [over]'s foot when it is see-through).
  Color _readableOn(Color bg, {Backdrop? over}) {
    if (bg.a < 1 && over != null) bg = Color.alphaBlend(bg, over.bottom);
    double contrast(Color a, Color b) {
      final x = a.computeLuminance(), y = b.computeLuminance();
      return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
    }

    return contrast(brand.ink, bg) >= contrast(brand.paper, bg)
        ? brand.ink
        : brand.paper;
  }

  /// How a screen comes and goes inside the phone: its opacity, its slide
  /// across (a push), and its scale (a zoom through; null for none), from
  /// [s] (it arrives by [inMove]) to [e] (the next arrives by [outMove]).
  static (Track, Track, Track?) _turns({
    required Duration s,
    required Duration e,
    required bool first,
    required bool last,
    required TransitionMove inMove,
    required TransitionMove outMove,
    required Duration push,
  }) {
    // A morph is the push until the morph move is drawn.
    bool pushes(TransitionMove m) =>
        m == TransitionMove.push || m == TransitionMove.morph;
    final opacity = Track([
      Keyframe(Duration.zero, first ? 1 : 0, ease: Ease.linear),
      if (!first)
        if (inMove == TransitionMove.cut) ...[
          Keyframe(s - 1.ms, 0, ease: Ease.linear),
          Keyframe(s, 1, ease: Ease.linear),
        ] else ...[
          Keyframe(s, 0, ease: Ease.linear),
          Keyframe(s + push, 1),
        ],
      if (!last)
        if (pushes(outMove)) ...[
          // In over the push, out once the next has pushed in over it.
          Keyframe(e + push, 1, ease: Ease.linear),
          Keyframe(e + push + 1.ms, 0, ease: Ease.linear),
        ] else if (outMove == TransitionMove.cut) ...[
          Keyframe(e, 1, ease: Ease.linear),
          Keyframe(e + 1.ms, 0, ease: Ease.linear),
        ] else ...[
          Keyframe(e, 1, ease: Ease.linear),
          Keyframe(e + push, 0),
        ],
    ]);
    final slide = Track([
      Keyframe(
        Duration.zero,
        first || !pushes(inMove) ? 0 : 0.09,
        ease: Ease.linear,
      ),
      if (!first && pushes(inMove)) ...[
        Keyframe(s, 0.09, ease: Ease.linear),
        Keyframe(s + push, 0),
      ],
      if (!last && pushes(outMove)) ...[
        Keyframe(e, 0, ease: Ease.linear),
        Keyframe(e + push, -0.06),
      ],
    ]);
    final zoomIn = !first && inMove == TransitionMove.zoomThrough;
    final zoomOut = !last && outMove == TransitionMove.zoomThrough;
    if (!zoomIn && !zoomOut) return (opacity, slide, null);
    final scale = Track([
      Keyframe(Duration.zero, zoomIn ? 0.86 : 1, ease: Ease.linear),
      if (zoomIn) ...[
        Keyframe(s, 0.86, ease: Ease.linear),
        Keyframe(s + push, 1, ease: Ease.out),
      ],
      if (zoomOut) ...[
        Keyframe(e, 1, ease: Ease.linear),
        Keyframe(e + push, 1.18, ease: Ease.inOut),
      ],
    ]);
    return (opacity, slide, scale);
  }

  /// The words of [line] as said ([words]), with its short anchors (up to
  /// four words) in braces so they take the marker; a longer one, a
  /// sentence being typed, is left plain.
  static String _marked(NarratedLine line, List<String> words) {
    final open = <int>{}, close = <int>{};
    for (final a in line.anchors) {
      if (a.last - a.first >= 4) continue;
      open.add(a.first);
      close.add(a.last);
    }
    return [
      for (var i = 0; i < words.length; i++)
        '${open.contains(i) ? '{' : ''}${words[i]}'
            '${close.contains(i) ? '}' : ''}',
    ].join(' ');
  }
}

double _lerp(double a, double b, double t) => a + (b - a) * t;

/// One of the plan's look bands, with the look it names built.
class _Band {
  final double s, e;
  final LookPick pick;
  final String part;
  Look? look;

  _Band(this.s, this.e, this.pick, this.part);
}

/// The looks in force over a reel's clock, from the plan's bands: which
/// one at a moment, and how two blend as one hands over to the next over
/// [fade] centred on the change.
class _Looks {
  final List<_Band> bands;

  /// How long one look takes to hand over to the next, in seconds.
  static const fade = 0.5;

  _Looks(this.bands);

  int _index(double t) {
    for (var k = bands.length - 1; k > 0; k--) {
      if (t >= bands[k].s - 1e-6) return k;
    }
    return 0;
  }

  /// The look in force at [t] (seconds on the reel's clock).
  Look at(double t) => bands[_index(t)].look!;

  /// The look handing over at [t], the one taking over, and how far over
  /// it is (1 when the change is done, or there is none).
  (Look, Look, double) blend(double t) {
    for (var k = bands.length - 1; k > 0; k--) {
      final at = bands[k].s;
      if (t < at - fade / 2) continue;
      final a = bands[k - 1].look!, b = bands[k].look!;
      if (identical(a, b) || t >= at + fade / 2) return (b, b, 1);
      final p = ((t - (at - fade / 2)) / fade).clamp(0.0, 1.0);
      return (a, b, Curves.easeInOutCubic.transform(p));
    }
    final first = bands.first.look!;
    return (first, first, 1);
  }

  /// How present [look] is at [t], 0 to 1.
  double presence(Look look, double t) {
    final (a, b, p) = blend(t);
    return (identical(a, look) ? 1 - p : 0) + (identical(b, look) ? p : 0);
  }

  /// The reel's ground: the first band's, handing over to each later one
  /// that differs.
  Backdrop ground() {
    final first = bands.first.look!.tokens.ground;
    final then = <(Duration, Backdrop)>[];
    var last = first;
    for (final b in bands.skip(1)) {
      final g = b.look!.tokens.ground;
      if (identical(g, last)) continue;
      then.add((b.s.s, g));
      last = g;
    }
    return Backdrop.sequence(first, then, fade: (fade * 1000).round().ms);
  }
}

/// A `#RRGGBB` colour from a spec; null for anything else.
Color? _hex(Object? v) {
  if (v is! String || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(v)) return null;
  return Color(0xFF000000 | int.parse(v.substring(1), radix: 16));
}

/// The phone around the screens: a body a little larger than them, in
/// [color], with its shadow on the ground ([shadow] times as strong) and,
/// for a look that has one, a [glow] round its edges. Painted with blurs of
/// its own rather than a `BoxShadow`, which a widget test draws solid.
class _PhoneBody extends StatelessWidget {
  final Color color;
  final double radius;
  final double shadow;
  final Color? glow;
  final double glowStrength;
  final double visible;

  const _PhoneBody({
    required this.color,
    required this.radius,
    this.shadow = 1,
    this.glow,
    this.glowStrength = 0,
    this.visible = 1,
  });

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _BodyPainter(color, radius, shadow, glow, glowStrength, visible),
  );
}

class _BodyPainter extends CustomPainter {
  final Color color;
  final double radius;
  final double shadow;
  final Color? glow;
  final double glowStrength;
  final double visible;

  const _BodyPainter(
    this.color,
    this.radius,
    this.shadow,
    this.glow,
    this.glowStrength,
    this.visible,
  );

  @override
  void paint(Canvas canvas, Size size) {
    if (visible <= 0) return;
    if (visible < 1) {
      canvas.saveLayer(
        Offset.zero & size,
        Paint()..color = Color.fromRGBO(0, 0, 0, visible),
      );
      _paintBody(canvas, size);
      canvas.restore();
    } else {
      _paintBody(canvas, size);
    }
  }

  void _paintBody(Canvas canvas, Size size) {
    final body = RSuperellipse.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    Paint blurred(Color c, double blur) => Paint()
      ..color = c
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur * 0.57735 + 0.5);
    if (shadow > 0) {
      for (final (dy, blur, alpha) in const [
        (42.0, 88.0, 0.26),
        (9.0, 21.0, 0.16),
      ]) {
        canvas.drawRSuperellipse(
          body.shift(Offset(0, dy)),
          blurred(
            const Color(
              0xFF17181A,
            ).withValues(alpha: (alpha * shadow).clamp(0.0, 1.0)),
            blur,
          ),
        );
      }
    }
    final g = glow;
    if (g != null && glowStrength > 0) {
      // Dark Glow's edge: a wide soft halo and a tight bright rim.
      for (final (spread, blur, alpha) in const [
        (6.0, 90.0, 0.55),
        (1.0, 14.0, 0.9),
      ]) {
        canvas.drawRSuperellipse(
          RSuperellipse.fromRectAndRadius(
            (Offset.zero & size).inflate(spread),
            Radius.circular(radius + spread),
          ),
          blurred(g.withValues(alpha: alpha * glowStrength), blur),
        );
      }
    }
    canvas.drawRSuperellipse(body, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_BodyPainter old) =>
      old.color != color ||
      old.radius != radius ||
      old.shadow != shadow ||
      old.glow != glow ||
      old.glowStrength != glowStrength ||
      old.visible != visible;
}
