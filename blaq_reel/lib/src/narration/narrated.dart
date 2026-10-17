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
import '../moves/cta.dart';
import '../moves/morph.dart';
import '../moves/orbit.dart';
import '../packs/brand.dart';
import '../packs/glass_layers.dart';
import '../scene.dart';
import '../spec.dart';
import '../time.dart';
import '../words.dart';
import 'model.dart';
import 'plan.dart';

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

/// The colours a narrated reel is drawn in: its ground, the type, the
/// accent the anchors are marked in, the plate the line sits on in tall
/// frames, the box typed words appear in.
///
/// Looks arrive in a later wave; until then every narrated reel is drawn in
/// [NarratedLook.clean].
class NarratedLook {
  /// The look's id, as a spec names it.
  final String id;

  /// What the reel sits on.
  final Backdrop ground;

  /// The type, the phone's body, the spotlight's dim.
  final Color ink;

  /// Anchors' marks, the step label, the typing caret.
  final Color accent;

  /// Behind the spoken line in tall frames.
  final Color plate;

  /// The box typed words appear in, and their colour.
  final Color typeBox, typeInk;

  /// A look.
  const NarratedLook({
    required this.id,
    required this.ground,
    required this.ink,
    required this.accent,
    required this.plate,
    required this.typeBox,
    required this.typeInk,
  });

  /// Clean Studio: a pale paper ground with soft fields of the accent and a
  /// lilac, ink type, the phone in an ink body.
  factory NarratedLook.clean(Brand brand, {Backdrop? ground}) {
    const white = Color(0xFFFFFFFF);
    Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
    final paper = brand.paper;
    final dark = ground?.light == false;
    return NarratedLook(
      id: 'clean',
      ground:
          ground ??
          Backdrop(
            top: mix(paper, white, 0.35),
            bottom: mix(paper, const Color(0xFFE4E0F0), 0.55),
            vignette: 0.05,
            light: true,
            glows: [
              Glow(
                brand.accent.withValues(alpha: 0.62),
                center: const Alignment(0.66, -0.66),
                radius: 0.55,
                drift: const Offset(0.05, 0.04),
                period: 14,
              ),
              Glow(
                const Color(0xFFC9B8F0).withValues(alpha: 0.5),
                center: const Alignment(-0.78, 0.86),
                radius: 0.5,
                drift: const Offset(0.05, 0.03),
                period: 17,
              ),
              Glow(
                const Color(0xFFF2A65A).withValues(alpha: 0.14),
                center: const Alignment(0.1, 0.2),
                radius: 0.4,
                period: 12,
              ),
            ],
          ),
      ink: dark ? paper : brand.ink,
      accent: brand.accent,
      plate: dark
          ? mix(brand.ink, const Color(0xFF000000), 0.2).withValues(alpha: 0.9)
          : mix(paper, white, 0.6).withValues(alpha: 0.94),
      typeBox: brand.ink,
      typeInk: mix(paper, white, 0.7),
    );
  }

  /// Whether the type is dark on a light ground.
  bool get light => ground.light ?? true;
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

/// A narrated reel: the spec's script, timed by [timing] (or the estimate
/// when it is missing or no longer fits), drawn with [kit]'s screens.
///
/// - The plan's scenes are the kit's screens on one phone, each pushing in
///   over 0.42 s on its `go`.
/// - `tap` presses a part or a point, `type` types into a real field (a
///   part) or draws the words into a box as they are said, `focus` closes
///   the camera in (×1.55) with the rest dimmed, `lift` raises a part or a
///   cut of the screen (×1.28), `scroll` scrolls the screen's list. In 9:16
///   the zooms are damped to 0.45 of the way.
/// - The spoken line is large beside the phone (on a plate under it in tall
///   frames), each word lighting as it is said, anchors marked in the
///   accent; a step label above it from the line's chapter.
/// - The end card is the spec's `end`, faded in on `go: "end"`.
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

  /// The reel.
  Reel build(String name) {
    final script = NarrationScript.fromSpec(spec)!;
    final used = usableTiming(script, timing);
    final p = plan(name);
    final look = NarratedLook.clean(brand, ground: ground);
    final layout = _Layout.of(format);
    double n(Object? x) => (x! as num).toDouble();
    List<Map<String, Object?>> list(String key) =>
        (p[key]! as List).cast<Map<String, Object?>>();

    final intro = n(p['intro']);
    final length = n(p['length']);
    final planScenes = list('scenes');
    final endIndex = planScenes.indexWhere((s) => s['screen'] == 'end');
    final endAt = endIndex < 0 ? length : n(planScenes[endIndex]['s']);
    // The voice's stretch runs from the intro's end; its clock is the
    // video's less the intro.
    Duration local(double t) => (t - intro).s;
    // Folding into the end card's logo, the voice's stretch runs on while
    // the phone folds, and the card's own clock starts that much later.
    final endMorph = endIndex >= 0 && planScenes[endIndex]['via'] == 'morph';
    final cardDelay = endMorph ? endMorphCard.s : Duration.zero;
    final bodyLength =
        local(endAt) + (endIndex < 0 ? Duration.zero : _endFade) + cardDelay;
    final bodyZoom = Track.from(
      layout.zoom * 0.995,
    ).to(bodyLength, layout.zoom * 1.015, Ease.linear);
    final endLength = (length - endAt).s - cardDelay;
    final card = end;
    // A button on the end card, and the address it brings, if any.
    final cta = (p['end'] as Map?)?['cta'] as Map?;
    final unlifted = card == null
        ? null
        : GlassEnd(
            logo: card.logo,
            logoSize: card.logoSize,
            line: card.line,
            url: cta?['url'] as String? ?? card.url,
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
    final fitted = unlifted == null || cta == null
        ? unlifted
        : liftedCard(unlifted, ctaLift(format));

    // ── The screens, one layer each, taking turns in one phone ───────────
    final screens = [
      for (final s in planScenes)
        if (s['screen'] != 'end') s,
    ];
    final actions = list('actions');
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
    // A phone's navigation push: under way at once, a long settle.
    const pushEase = Cubic(0.32, 0.72, 0, 1);

    // ── Morphs: a go by morph, and the fold into the end card ────────────
    final bodySize = device.size + const Offset(17.2, 17.2);
    final morphs = <PhoneMorph>[
      for (final sc in screens.skip(1))
        if (sc['via'] == 'morph')
          PhoneMorph(at: local(n(sc['s'])), length: morphLength.s),
      if (endMorph)
        foldInto(
          GlassLayers(
            brand: brand,
            format: format,
            beats: const [],
            end: fitted,
          ).endScene(
            fitted ??
                GlassEnd(logo: (t) => const SizedBox(), logoSize: Size.zero),
          ),
          at: local(endAt),
          length: endMorphLength.s,
          settle: _endFade,
          body: CameraPose(
            zoom: bodyZoom.at(local(endAt) + endMorphLength.s),
            pan: layout.pan,
          ),
          phone: bodySize,
          stage: format.logical,
        ),
    ];
    final moves = PhoneMoves(morphs);
    final shown = moves.shown();

    final layers = <Layer>[
      // The phone's body and shadow, drawn once under every screen.
      Layer(
        _PhoneBody(color: look.ink, radius: device.radius + 8.6),
        size: bodySize,
        motion: moves.motion(opacity: shown),
      ),
    ];
    final usedScreens = <ReelScreen>[];
    // Orbits, drawn over the phone once its screens are in.
    final orbits = <Layer>[];
    final chipSize = format.isTall
        ? 25.0
        : format.logical.aspectRatio > 1.2
        ? 26.0
        : 24.0;
    for (var k = 0; k < screens.length; k++) {
      final sc = screens[k];
      final id = '${sc['screen']}';
      final rs =
          kit.screens[id] ??
          (throw FormatException('No screen "$id" in the kit'));
      if (!usedScreens.contains(rs)) usedScreens.add(rs);
      final s = local(n(sc['s'])), e = local(n(sc['e']));
      final first = k == 0, last = k == screens.length - 1;
      PhoneMorph? morphAt(Duration at) {
        for (final m in morphs) {
          if ((m.at - at).abs() < 2.ms) return m;
        }
        return null;
      }

      // A morph brings it in, or takes it away, under the accent.
      final into = first ? null : morphAt(s);
      final away = morphAt(last ? local(endAt) : e);
      // Pushed in whole from the right edge over the one before, which
      // moves a third of the way left and dims beneath it, and is gone
      // once covered. Never a crossfade: both stay opaque.
      final shows = into?.opened ?? s;
      final hides = away?.covered ?? e + push;
      final opacity = Track([
        Keyframe(Duration.zero, first ? 1 : 0, ease: Ease.linear),
        if (!first) ...[
          Keyframe(shows - 1.ms, 0, ease: Ease.linear),
          Keyframe(shows, 1, ease: Ease.linear),
        ],
        if (!last || away != null) ...[
          Keyframe(hides - 1.ms, 1, ease: Ease.linear),
          Keyframe(hides, 0, ease: Ease.linear),
        ],
      ]);
      final slide = Track([
        Keyframe(Duration.zero, first || into != null ? 0 : 1),
        if (!first && into == null) ...[
          Keyframe(s, 1, ease: Ease.linear),
          Keyframe(s + push, 0, ease: pushEase),
        ],
        if (!last && away == null) ...[
          Keyframe(e, 0, ease: Ease.linear),
          Keyframe(e + push, -0.3, ease: pushEase),
        ],
      ]);

      final taps = <Tap>[];
      final typing = <TypeText>[];
      final lifts = <Lift>[];
      final spots = <Spotlight>[];
      final boxes = <TypeBox>[];
      if (!last && away == null) {
        // Dimmed a little as the next covers it.
        spots.add(
          Spotlight(
            box: const Rect.fromLTWH(0, 0, 1, 1),
            at: e,
            until: e + push,
            zoom: 1,
            dim: 0.14,
            cut: false,
            color: const Color(0xFF000000),
            fadeIn: push,
            fadeOut: 1.ms,
          ),
        );
      }
      var scroll = Track.from(0);
      var scrolled = false;
      for (final a in actions) {
        final kind = a['kind'];
        final t = n(a['t']);
        if (kind == 'go' || sceneAt(t) != k) continue;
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
                      ink: look.ink,
                    )
                  : Tap.onScreen(
                      Offset(
                        ((box! as List)[0] as num).toDouble(),
                        ((box as List)[1] as num).toDouble(),
                      ),
                      at: at,
                      press: press,
                      sound: null,
                      ink: look.ink,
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
                  background: look.typeBox,
                  color: look.typeInk,
                  caret: look.accent,
                  style: TextStyle(
                    fontFamily: brand.text,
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
            spots.add(
              Spotlight(
                where: part == null ? null : pick(part),
                box: box is List && box.length == 4 ? rectOf(box) : null,
                at: at,
                until: local(n(a['e'] ?? t + 1)),
                zoom: damp(1.55),
                color: look.ink,
              ),
            );
          case 'lift':
            final until = local(n(a['e'] ?? t + 1.5));
            final rise = Motion(
              z: Track.from(
                0,
              ).hold(at).to(at + 450.ms, 60).hold(until).to(until + 300.ms, 0),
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
                zoom: damp(1.28),
                dim: 0.32,
                cut: false,
                color: look.ink,
                fadeIn: 450.ms,
                fadeOut: 300.ms,
              ),
            );
          case 'scroll':
            scroll = scroll.hold(at).to(at + 800.ms, n(a['to'] ?? 0));
            scrolled = true;
          case 'orbit':
            final around = a['around'];
            final orbit = Orbit(
              items: [
                for (final i
                    in (a['items'] as List? ?? const [])
                        .cast<Map<String, Object?>>())
                  (text: '${i['text']}', icon: i['icon'] as String?),
              ],
              lines: '${a['lines'] ?? 'dashed'}',
              at: at,
              until: local(n(a['e'] ?? t + 2)),
              around: around is Map ? pick(around) : null,
              point: around is List && around.length >= 2
                  ? Offset(
                      (around[0] as num).toDouble(),
                      (around[1] as num).toDouble(),
                    )
                  : null,
              size: chipSize,
              reach: format.isTall ? 0.84 : 0.95,
              accent: look.accent,
              ink: brand.ink,
              wire: look.ink,
              style: TextStyle(
                fontFamily: brand.text,
                fontWeight: FontWeight.w600,
                fontVariations: const [FontVariation('wght', 600)],
              ),
            );
            orbits.add(
              Layer.timed(
                (t) => OrbitView(
                  orbit: orbit,
                  t: t,
                  screen: rs.widget,
                  device: device.size,
                ),
                size: device.size,
                motion: moves.motion(),
              ),
            );
        }
      }
      layers.add(
        Layer.screen(
          rs.widget,
          device: device,
          // Drawn once over every screen (below), so it holds still.
          statusBar: null,
          motion: moves.motion(opacity: opacity),
          slide: slide,
          taps: taps,
          typing: typing,
          lifts: lifts,
          spotlights: spots,
          boxes: boxes,
          scrolls: [
            ...rs.scrolls,
            if (scrolled) Scroll(offset: scroll),
          ],
        ),
      );
    }

    // The status bar, once over all the screens: it stays put as they push.
    final bar = kit.statusBar;
    if (bar != null) {
      final at = Offset(0, (device.padding.top - device.size.height) / 2);
      layers.add(
        Layer(
          bar,
          size: Size(device.size.width, device.padding.top),
          position: at,
          motion: moves.motion(at: at, opacity: shown),
        ),
      );
    }
    layers.addAll(orbits);
    // The shape the phone morphs through, over it.
    if (morphs.isNotEmpty) {
      layers.add(
        Layer.timed(
          (t) => MorphShape(
            morphs: morphs,
            t: t,
            color: look.accent,
            radius: device.radius + 8.6,
          ),
          size: bodySize,
          motion: moves.motion(),
          // Folding into the end card, it stays whole through the fade
          // (the phone itself is hidden under it by then).
          carry: endMorph,
        ),
      );
    }

    // ── The spoken line and the step label ───────────────────────────────
    final lines = list('lines');
    final words = <Words>[];
    final lineStyle = brand
        .words(layout.lineSize, look.ink, tracking: -0.01)
        .copyWith(
          fontWeight: FontWeight.w700,
          fontVariations: const [FontVariation('wght', 700)],
          height: 1.13,
        );
    // An accent drawn as text (a swap) must read on what it sits on.
    final swapInk = readableOn(
      look.accent,
      layout.plate
          ? Color.alphaBlend(look.plate, look.ground.top)
          : look.ground.top,
    );
    for (var l = 0; l < lines.length; l++) {
      final line = lines[l];
      final ws = (line['words']! as List).cast<Map<String, Object?>>();
      if (ws.isEmpty) continue;
      final reveal = SpokenReveal.of(line['reveal'] as String?);
      // On screen for the plan's window, leaving in the last 0.15 s of it.
      final show = (line['show']! as Map).cast<String, Object?>();
      final at = n(show['s']);
      if (at >= endAt) continue;
      final turn = n(show['e']);
      // Folding into the end card, the last line clears the way first.
      final until = turn >= endAt - 1e-3
          ? (endMorph ? endAt : null)
          : turn - 0.15;
      words.add(
        Words(
          _marked(script.lines[l], [for (final w in ws) '${w['w']}']),
          at: local(at),
          until: until == null ? null : local(until),
          reveal: Reveal.spoken,
          times: [for (final w in ws) local(n(w['s']))],
          spokenReveal: reveal,
          style: lineStyle,
          accent: reveal == SpokenReveal.swap ? swapInk : look.ink,
          marker: true,
          markerColor: look.accent,
          align: layout.lineAlign,
          textAlign: TextAlign.left,
          maxWidth: layout.lineWidth,
          offset: layout.lineOffset,
          plate: layout.plate ? look.plate : null,
        ),
      );
    }
    final chapters = list('chapters');
    for (var c = 0; c < chapters.length; c++) {
      final at = n(chapters[c]['t']);
      if (at >= endAt) continue;
      final next = c + 1 < chapters.length ? n(chapters[c + 1]['t']) : null;
      words.add(
        Words(
          '{STEP ${'${chapters[c]['n']}'.padLeft(2, '0')}}   '
          '${'${chapters[c]['name']}'.toUpperCase()}',
          at: local(math.max(intro, at)),
          // Gone (it leaves over 450 ms) before the next label rises in.
          until: next == null || next >= endAt
              ? (endMorph ? local(endAt) : null)
              : local(next - 0.5),
          reveal: Reveal.fade,
          rise: 300.ms,
          style: brand
              .small(layout.labelSize, look.ink, weight: 700)
              .copyWith(letterSpacing: layout.labelSize * 0.14, height: 1),
          accent: look.accent,
          marker: true,
          markerBox: true,
          markerColor: look.ink,
          align: Alignment.topLeft,
          textAlign: TextAlign.left,
          offset: layout.labelOffset,
          // Over the phone when the camera closes in, in tall frames.
          plate: layout.plate ? look.plate : null,
        ),
      );
    }

    final body = Scene(
      name: 'voice',
      length: bodyLength,
      camera: Camera.tracks(
        // A slow drift, so a held shot is never quite still.
        zoom: bodyZoom,
        panX: Track.constant(layout.pan.dx),
        panY: Track.constant(layout.pan.dy),
      ),
      layers: layers,
      words: words,
      cues: [
        for (final c in list('sfx'))
          if (n(c['t']) >= intro) Cue(local(n(c['t'])), '${c['sound']}'),
      ],
    );

    // ── Intro and end card, as Glass Layers draws them ───────────────────
    GlassLayers pack({GlassEnd? end, Duration? openLength}) => GlassLayers(
      brand: brand,
      format: format,
      fps: fps,
      look: look.light ? GlassLook.studio : GlassLook.ink,
      ground: look.ground,
      statusBar: kit.statusBar,
      open: open,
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
      scenes.add(pack(openLength: intro.s + _introOverlap).openScene());
      transitions.add(
        const Transition.zoomThrough(length: _introOverlap, sound: null),
      );
    }
    scenes.add(body);
    if (endIndex >= 0) {
      Scene endScene;
      if (fitted != null) {
        var drawn = pack(end: fitted).endScene(fitted);
        if (endMorph) {
          drawn = foldedCard(drawn, settle: _endFade, color: look.accent);
        }
        if (cta != null) {
          drawn = withCta(
            drawn,
            format: format,
            text: '${cta['text']}',
            style: TextStyle(
              fontFamily: brand.text,
              fontSize: 0.046 * format.logical.shortestSide,
              fontWeight: FontWeight.w700,
              fontVariations: const [FontVariation('wght', 700)],
              letterSpacing: 0.1,
            ),
            color: look.accent,
            ink: ctaInk(look.accent, brand.ink),
            rise: ctaRise.s,
            press: ctaPress.s,
            line: fitted.line,
            url: fitted.url,
          );
        }
        // The plan's chime plays as the card comes; not the pack's own.
        endScene = Scene(
          name: 'end',
          length: endLength,
          camera: drawn.camera,
          layers: drawn.layers,
          words: drawn.words,
          media: drawn.media,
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

    final take = used.timing.audio;
    final voiced = take != null && !used.stale && sound != 'silent';
    return Reel(
      name: name,
      format: format,
      fps: fps,
      backdrop: look.ground,
      scenes: scenes,
      transitions: transitions,
      motionBlur: motionBlur,
      media: media,
      hand: hand,
      captions: captionCues(script, used.timing, offset: intro),
      soundtrack: Soundtrack(
        music: sound == 'all' ? music : null,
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

/// The phone around the screens: a body a little larger than them, in
/// [color], with its shadow on the ground. Painted with a blur of its own
/// rather than a `BoxShadow`, which a widget test draws solid.
class _PhoneBody extends StatelessWidget {
  final Color color;
  final double radius;

  const _PhoneBody({required this.color, required this.radius});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _BodyPainter(color, radius));
}

class _BodyPainter extends CustomPainter {
  final Color color;
  final double radius;

  const _BodyPainter(this.color, this.radius);

  @override
  void paint(Canvas canvas, Size size) {
    final body = RSuperellipse.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    for (final (dy, blur, alpha) in const [
      (42.0, 88.0, 0.26),
      (9.0, 21.0, 0.16),
    ]) {
      canvas.drawRSuperellipse(
        body.shift(Offset(0, dy)),
        Paint()
          ..color = const Color(0xFF17181A).withValues(alpha: alpha)
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            blur * 0.57735 + 0.5,
          ),
      );
    }
    canvas.drawRSuperellipse(body, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_BodyPainter old) =>
      old.color != color || old.radius != radius;
}
