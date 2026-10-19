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
import '../clips/screen_clip.dart';
import '../format.dart';
import '../layer.dart';
import '../media.dart';
import '../motion.dart';
import '../moves/counter.dart';
import '../moves/cta.dart';
import '../moves/cursor.dart';
import '../moves/diagram.dart';
import '../moves/diagram_build.dart';
import '../moves/morph.dart';
import '../moves/move.dart';
import '../moves/orbit.dart';
import '../moves/pill.dart';
import '../moves/tip.dart';
import '../packs/brand.dart';
import '../packs/glass_layers.dart';
import '../scene.dart';
import '../spec.dart';
import '../time.dart';
import '../words.dart';
import '../looks/look.dart';
import '../mark.dart';
import '../looks/registry.dart';
import 'deliver.dart';
import 'journey.dart';
import 'languages.dart';
import 'model.dart';
import 'motion_moves.dart';
import 'plan.dart';
import 'variants.dart';
import '../looks/colors.dart';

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
/// The notes about device clips already printed, so a reel built again
/// (for each format, for its poster) says each once.
final _clipNotes = <String>{};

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

  /// Where a part flying out of the phone to the spoken line lands, and
  /// where the cards of a fan settle (fractions of the stage).
  final Offset callout;
  final List<Offset> fan;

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
    required this.callout,
    required this.fan,
  });

  /// Where the phone sits for [look]: the layout's, or where the look says
  /// its centre goes, as a pan from the middle of the stage.
  Offset panFor(Look look, Format format) {
    final at = look.device.at;
    if (at == null) return pan;
    final stage = format.logical;
    return Offset((at.dx - 0.5) * stage.width, (at.dy - 0.5) * stage.height);
  }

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
        callout: const Offset(0.5, 0.66),
        fan: const [Offset(0.76, 0.3), Offset(0.24, 0.5), Offset(0.76, 0.56)],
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
        callout: const Offset(0.5, 0.72),
        fan: const [Offset(0.76, 0.3), Offset(0.24, 0.5), Offset(0.76, 0.56)],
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
        callout: const Offset(0.28, 0.8),
        fan: const [Offset(0.84, 0.3), Offset(0.88, 0.5), Offset(0.84, 0.7)],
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
      callout: const Offset(0.28, 0.8),
      fan: const [Offset(0.83, 0.3), Offset(0.86, 0.5), Offset(0.83, 0.7)],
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
    callout: video.callout,
    fan: video.fan,
  );
}

/// A narrated reel: the spec's script, timed by [timing] (or the estimate
/// when it is missing or no longer fits), drawn with [kit]'s screens in the
/// looks the plan's `looks` bands name (see `LookMix`; Clean Studio when the
/// spec names none). Each band's [Look] decides what follows; this class
/// has no look of its own.
///
/// - The plan's scenes are the kit's screens on one phone, each arriving
///   on its `go` by the scene's `via` (the go's own, else the look's): a
///   push over 0.42 s, a morph through a shape, a zoom through, a cut.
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
///   blend over 0.5 s centred on the line that brings it (a light ground
///   and a dark one by a wipe from the phone), and the type and moves
///   change with that line. A look with a grid pulls the camera back on
///   it as it comes in and at each chapter.
/// - The end card is the spec's `end`, drawn by the end look's card (on
///   its end colours), faded in on `go: "end"`, or folded into from the
///   phone; with `end.cta`, a button rises under its line.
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

  /// The app's name, for a look that stamps its mark on something.
  final String? app;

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

  /// How long the intro's logo holds after its lines (`open.logoFor`).
  final Duration? openLogoFor;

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
    this.app,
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
    this.openLogoFor,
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
  /// `--dart-define=BLAQ_REEL_NARRATED_LOOK=` and the look's id (`blaq_reel
  /// looks --narrated` sets it, to compare looks). Empty for none. Not
  /// BLAQ_REEL_LOOK, which the end card's Glass Layers reads as a ground.
  static const _override = String.fromEnvironment('BLAQ_REEL_NARRATED_LOOK');

  /// [spec] in the look [id] alone: every other choice of look left out
  /// ([specWearing]).
  static Map<String, Object?> wearing(Map<String, Object?> spec, String id) =>
      specWearing(spec, id);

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
        app: app,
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
        openLogoFor: openLogoFor,
        openMedia: openMedia,
        end: end,
        openLogo: openLogo,
        endLogo: endLogo,
      ).build(name);
    }
    final script = NarrationScript.fromSpec(spec)!;
    final p = plan(name);
    // The plan's reading speed, when it fitted the reel to its `length`.
    final fit = p['fit'] is Map ? (p['fit']! as Map)['cps'] : null;
    final used = usableTiming(
      script,
      timing,
      cps: fit is num ? fit.toDouble() : null,
    );
    final layout = poster?.titled == true
        ? _posterLayout(format)
        : _Layout.of(format);
    final beats = LookBeats.fromPlan(p);
    double n(Object? x) => (x! as num).toDouble();
    List<Map<String, Object?>> list(String key) =>
        (p[key]! as List).cast<Map<String, Object?>>();

    // ── The looks, from the plan's bands ─────────────────────────────────
    final mix = LookMix.of(spec, format: format.name)..check(lookRegistry.keys);
    final ctx = LookContext(format: format, ground: ground, app: app);
    final parts = <String, Look>{}, built = <String, Look>{};
    // The reel's own colours (`colors`), over every look it wears.
    final colors = ReelColors.of(spec['colors']);
    Look lookOf(LookPick pick) => built[pick.key] ??= () {
      final look = buildPick(
        pick,
        brand,
        ctx,
        reelLook: mix.reel.look,
        cache: parts,
      );
      return colors == null ? look : colors.on(look, brand);
    }();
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
      // The end card wears the look's end colours, when it has them.
      b.look = b.part == 'End card' ? lookOf(b.pick).ending : lookOf(b.pick);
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
    // Folding into the end card's logo, the voice's stretch runs on while
    // the phone folds, and the card's own clock starts that much later.
    final endMorph = endIndex >= 0 && planScenes[endIndex]['via'] == 'morph';
    final cardDelay = endMorph ? endMorphCard.s : Duration.zero;
    // The end card comes by a fade, or, when its look flies, by the camera
    // pushing on through the last screen.
    final endFlies =
        !endMorph && bands.last.look!.moves.transition == TransitionMove.fly;
    final endOverlap = endFlies ? _introOverlap : _endFade;
    final bodyLength =
        local(endAt) + (endIndex < 0 ? Duration.zero : endOverlap) + cardDelay;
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
    final phoneSize = kit.device.size;
    final cover = math.max(
      stageSize.width / phoneSize.width,
      stageSize.height / phoneSize.height,
    );
    double zoomOf(Look l) =>
        (l.device.fill ? cover : layout.zoom) * l.device.scale;
    Offset panOf(Look l) {
      if (!l.device.fill) return layout.panFor(l, format);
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
    final usedScreens = <ReelScreen>[];
    for (final sc in screens) {
      final id = '${sc['screen']}';
      final rs =
          kit.screens[id] ??
          (throw FormatException('No screen "$id" in the kit'));
      if (!usedScreens.contains(rs)) usedScreens.add(rs);
    }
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
    // The kit's phone: the size its screens are captured at, its corners
    // and its bezel, the same in every renderer.
    final device = kit.device.unshadowed;
    final bodySize = device.bodySize;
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

    // ── The end card, drawn first: a fold into it lands on its logo ──────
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
          openLogoFor: openLogoFor ?? 2.s,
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
    final endLength = (length - endAt).s - cardDelay;
    // A button on the end card, and the address it brings, if any.
    final cta = (p['end'] as Map?)?['cta'] as Map?;
    final card = endIndex < 0 ? null : end;
    // The card as its look draws it, before the fold and the button: where
    // its logo sits is where the fold lands.
    Scene? plainCard;
    String? cardUrl;
    if (card != null) {
      // Marked, so the studio can find it in a frame whatever the look.
      final bare = logoIn(endLogo, card.logo, endLook)!;
      Widget logo(Duration t) => ReelMark(id: 'end.logo', child: bare(t));
      cardUrl = cta?['url'] as String? ?? card.url;
      final lift = cta == null ? 0.0 : ctaLift(format);
      final fitted = GlassEnd(
        logo: logo,
        logoSize: card.logoSize,
        line: card.line,
        url: cardUrl,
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
      final glassCard = lift == 0 ? fitted : liftedCard(fitted, lift);
      plainCard = endLook.end(
        LookEndCard(
          look: endLook,
          brand: brand,
          format: format,
          logo: logo,
          logoSize: card.logoSize,
          logoScale: card.logoScale,
          logoOffset: card.logoOffset,
          line: card.line,
          url: cardUrl,
          length: endLength,
          lift: lift,
          screens: [
            for (final s in usedScreens)
              if (!s.isComponent) s.widget,
          ],
          statusBar: kit.statusBar,
          glass: () => pack(endLook, end: glassCard).endScene(glassCard),
        ),
      );
    }

    // ── The camera's drift, per look (the fold needs it to land) ─────────
    final drift = {
      for (final l in bodyLooks)
        l: Track.from(
          zoomOf(l) * l.camera.driftFrom,
        ).to(bodyLength, zoomOf(l) * l.camera.driftTo, Ease.linear),
    };
    double zoomAt(Duration t) {
      final (a, b, f) = looks.blend(reelTime(t));
      final za = (drift[a] ?? drift.values.first).at(t);
      final zb = (drift[b] ?? drift.values.first).at(t);
      return _lerp(za, zb, f);
    }

    // ── Morphs: a go by morph, and the fold into the end card ────────────
    final morphs = <PhoneMorph>[
      for (final sc in screens.skip(1))
        if (sc['via'] == 'morph')
          () {
            final look = looks.at(n(sc['s']));
            return PhoneMorph(
              at: local(n(sc['s'])),
              length: morphLength.s,
              color: look.tokens.accent,
              form: look.device.morph,
            );
          }(),
      if (endMorph)
        foldInto(
          plainCard ??
              Scene(
                name: 'end',
                length: endLength,
                camera: Camera.still(const CameraPose()),
              ),
          at: local(endAt),
          length: endMorphLength.s,
          settle: _endFade,
          body: CameraPose(
            zoom: zoomAt(local(endAt) + endMorphLength.s),
            pan: panOf(looks.at(endAt - 1e-3)),
          ),
          phone: bodySize,
          stage: format.logical,
          color: looks.at(endAt - 1e-3).tokens.accent,
        ),
    ];
    final phone = PhoneMoves(morphs);
    final shown = phone.shown();

    // A screen's corners and edge are the look's in force as it arrives.
    Device deviceOf(Look l) =>
        device.shaped(radius: l.device.radius, edge: !l.device.bare);
    // The phone's opacity and scale beside its morphs: out while a look
    // holds it back, back with a pop.
    Track gated(Track opacity) =>
        presence == null ? opacity : opacity.times(presence);
    // How each screen arrives: the plan's `via` (a go's own, else the
    // transition of the look in force at it), a push when it names none.
    TransitionMove arrival(int k) {
      final via = screens[k]['via'];
      return TransitionMove.values.firstWhere(
        (m) => m.name == via,
        orElse: () => TransitionMove.push,
      );
    }

    // One take: where a go flies, the screens wait along the path of the look
    // in force and the camera travels to each, so the body is laid out by a
    // journey.
    final journey = Journey.plan(
      [for (final s in screens) local(n(s['s']))],
      [
        for (var k = 0; k < screens.length; k++)
          k > 0 && arrival(k) == TransitionMove.fly
              ? looks.at(n(screens[k]['s'])).camera.path
              : null,
      ],
    );
    // Whether the look in force flies at a moment of the body.
    bool flyingAt(Duration t) =>
        looks.at(reelTime(t)).moves.transition == TransitionMove.fly;
    final flyingEverywhere = bands.every(
      (b) => b.look!.moves.transition == TransitionMove.fly,
    );
    // Where each spot on the path is as the camera travels, and how much of
    // it shows from afar.
    final onPath = <int, Motion>{};
    Motion pathOf(int spot) => onPath[spot] ??= journey!.motion(
      spot,
      seen: flyingEverywhere ? null : flyingAt,
      length: bodyLength,
    );
    // [path]'s place with the phone's own scale (a morph, a pop) and [opacity]
    // beside it.
    Motion flown(Motion path, {Track? opacity, Track? scale}) => Motion(
      x: path.x,
      y: path.y,
      z: path.z,
      blur: path.blur,
      opacity: opacity == null ? path.opacity : path.opacity.times(opacity),
      scale: phone.motion(scale: scale).scale,
    );
    // The phone's body and shadow, in the colours of the look in force. A
    // look that shows the screen alone draws none.
    Layer bodyLayer(Motion motion) => Layer.timed(
      (t) {
        final (a, b, f) = looks.blend(reelTime(t));
        LookDevice d(Look l) => l.device;
        Color body(Look l) => d(l).body ?? l.tokens.ink;
        double drawn(Look l) => d(l).bare ? 0 : 1;
        double radius(Look l) => (d(l).radius ?? device.radius) + device.bezel;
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
      size: bodySize,
      motion: motion,
    );
    // Drawn once under every screen, or, on a journey, under each spot's.
    final layers = <Layer>[
      if (journey == null)
        bodyLayer(phone.motion(opacity: gated(shown), scale: pop)),
    ];
    PhoneMorph? morphAt(Duration at) {
      for (final m in morphs) {
        if ((m.at - at).abs() < 2.ms) return m;
      }
      return null;
    }

    final lifted = <(Duration, Duration)>[];
    final screenLayers = <Layer>[];
    var fanned = 0;
    // Orbits, drawn over the phone once its screens are in.
    final orbits = <Layer>[];
    final chipSize = format.isTall
        ? 25.0
        : format.logical.aspectRatio > 1.2
        ? 26.0
        : 24.0;
    for (var k = 0; k < screens.length; k++) {
      final sc = screens[k];
      final rs = kit.screens['${sc['screen']}']!;
      final s = local(n(sc['s'])), e = local(n(sc['e']));
      final first = k == 0, last = k == screens.length - 1;
      final inMove = first ? TransitionMove.push : arrival(k);
      final outMove = last ? TransitionMove.push : arrival(k + 1);
      // A morph brings it in, or takes it away, under the accent.
      final into = first ? null : morphAt(s);
      final away = morphAt(last ? local(endAt) : e);
      // A screen the camera flies to or from takes no part in a push.
      final inFly = journey?.arrivesFlying(k) ?? false;
      final outFly = journey?.leavesFlying(k) ?? false;
      final (opacity, slide, scale) = _turns(
        s: s,
        e: e,
        first: first || inFly,
        last: last || outFly,
        inMove: into != null ? TransitionMove.morph : inMove,
        outMove: away != null ? TransitionMove.morph : outMove,
        into: into,
        away: away,
        push: push,
      );

      // Its place on the path, and a body under it where a new spot begins.
      final spotOf = journey?.spot[k];
      final path = spotOf == null ? null : pathOf(spotOf);
      if (path != null && (k == 0 || spotOf != journey!.spot[k - 1])) {
        layers.add(bodyLayer(flown(path, opacity: gated(shown), scale: pop)));
      }
      // A lifted part fades with its screen when the camera flies off.
      // Anything of it still lifted (a part that stays) is gone by the time
      // the next screen starts to arrive, rather than hanging over it.
      final leaving = e <= 120.ms
          ? Track.constant(1)
          : Track.from(1).hold(e - 120.ms).to(e, 0, Ease.linear);
      Track onShow(Track own) =>
          (path == null ? own : own.times(path.opacity)).times(leaving);
      // When the camera sets off for the next screen, if it flies there: a
      // focus lets go and a lifted part comes down a moment before.
      final departs = journey?.flights
          .where((f) => f.to == k + 1)
          .map((f) => f.start)
          .firstOrNull;
      Duration before(Duration until, Duration at, Duration lead) =>
          departs != null &&
              departs - lead > at + 350.ms &&
              departs - lead < until
          ? departs - lead
          : until;
      // A part leaving the screen for a place in the frame (a callout, a
      // card in a fan) lets the camera go: a focus still closed in would
      // carry where it lands off the frame.
      final leavers = [
        for (final a in actions)
          if (a['kind'] == 'lift' &&
              a['part'] != null &&
              sceneAt(n(a['t'])) == k &&
              looks.at(n(a['t'])).camera.lift != LiftStyle.rise &&
              !inDiagram(n(a['t']), windows))
            local(n(a['t'])),
      ];

      final taps = <Tap>[];
      final typing = <TypeText>[];
      final hearing = <Hearing>[];
      final lifts = <Lift>[];
      final spots = <Spotlight>[];
      final boxes = <TypeBox>[];
      final moves = <ScreenMove>[];
      if (!last && away == null && outMove == TransitionMove.push) {
        // Dimmed a little as the next pushes in over it.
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
      final clips = <ScreenClip>[];
      // Parts the spec moves, each with its moves, by what names it.
      final partMoves = <String, (Object?, List<MotionMove>)>{};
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
          case 'hear':
            // Everything heard so far, a word at a time, as the app's seam
            // takes it.
            final words = (a['words'] as List? ?? const [])
                .cast<Map<String, Object?>>();
            final heard = <String>[];
            hearing.add(
              Hearing('${a['cue'] ?? 'speech'}', [
                for (final w in words)
                  (local(n(w['t'])), (heard..add('${w['w']}')).join(' ')),
              ]),
            );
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
                until: leavers
                    .where((c) => c > at)
                    .fold(
                      before(local(n(a['e'] ?? t + 1)), at, 50.ms),
                      (u, c) => c - 20.ms < u ? c - 20.ms : u,
                    ),
                zoom: calm ? 1 : damp(look.camera.focusZoom),
                // A poster keeps the zoom and the ring but not the dim: a
                // still greyed round one part reads as a dull picture.
                dim: poster != null
                    ? 0
                    : spot
                    ? math.max(0.55, look.camera.dim)
                    : look.camera.dim,
                ring: spot ? 0 : 4.5,
                color: look.camera.scrim ?? tk.ink,
                brackets: style == FocusMove.brackets ? tk.accent : null,
                pull: calm ? 0 : look.camera.pull,
                keepCovered: look.device.fill,
                rest: look.camera.rest,
              ),
            );
          case 'lift':
            final until = before(local(n(a['e'] ?? t + 1.5)), at, 100.ms);
            // Its own motion where the spec gives it, else the look's.
            double? own(String key) => a[key] is num ? n(a[key]) : null;
            final height = own('z') ?? look.camera.liftHeight;
            lifted.add((at, until));
            // It rises where it sits; or flies out to the callout spot by the
            // spoken line; or fans out beside the phone, one card of a hand.
            // During a diagram a part rises where it sits: the diagram is
            // what is beside the phone.
            final style = inDiagram(t, windows)
                ? LiftStyle.rise
                : look.camera.lift;
            final fan = style == LiftStyle.fan;
            final place = switch (style) {
              LiftStyle.rise => null,
              LiftStyle.fly => layout.callout,
              LiftStyle.fan => layout.fan[fanned++ % layout.fan.length],
            };
            final sign = place != null && place.dx < 0.5 ? -1.0 : 1.0;
            final rising = own('rise') != null
                ? (own('rise')!.clamp(0.1, 5.0) * 1000).round().ms
                : style == LiftStyle.rise
                ? 450.ms
                : 620.ms;
            // Up quicker when it must be down again sooner.
            final over = until - at < rising && until > at
                ? until - at
                : rising;
            final back = style == LiftStyle.rise ? 300.ms : 350.ms;
            Track around(double to, [double rest = 0]) => Track.from(rest)
                .hold(at)
                .to(at + over, to, Ease.out)
                .hold(until)
                .to(until + back, rest);
            final rise = Motion(
              z: Track.from(
                0,
              ).hold(at).to(at + over, height).hold(until).to(until + back, 0),
              y: Track.from(
                0,
              ).hold(at).to(at + over, -10).hold(until).to(until + back, 0),
              scale: own('scale') != null
                  ? around(own('scale')!, 1)
                  : style == LiftStyle.rise
                  ? null
                  : around(fan ? 1.06 : 1.14, 1),
              tilt: own('tilt') == null ? null : around(own('tilt')!),
              roll: own('roll') != null
                  ? around(own('roll')!)
                  : fan
                  ? around(sign * 9)
                  : null,
              turn: own('turn') != null
                  ? around(own('turn')!)
                  : place == null
                  ? null
                  : around(sign * (fan ? 12 : 8)),
              // Only while it is up: the copy sits exactly on the screen.
              opacity: onShow(
                Track([
                  const Keyframe(Duration.zero, 0, ease: Ease.linear),
                  Keyframe(at - 1.ms, 0, ease: Ease.linear),
                  Keyframe(at, 1, ease: Ease.linear),
                  Keyframe(until + back, 1, ease: Ease.linear),
                  Keyframe(until + back + 1.ms, 0, ease: Ease.linear),
                ]),
              ),
              // On a flight it softens with the screen it left.
              blur: path?.blur,
            );
            final edge = look.camera.liftEdge;
            final glass = edge == null
                ? null
                : Glass(depth: 7, color: edge, slices: 4);
            final cut = box is List && box.length == 4 ? rectOf(box) : null;
            // Where, in the screen's own units from its centre.
            final to = place == null
                ? null
                : (Offset(
                            stageSize.width * place.dx,
                            stageSize.height * place.dy,
                          ) -
                          stageSize.center(Offset.zero) -
                          layout.pan) /
                      (layout.zoom * look.device.scale);
            lifts.add(
              cut != null
                  ? Lift.box(cut, motion: rise, shadow: 0.3, glass: glass)
                  : Lift(
                      where: pick(part),
                      motion: rise,
                      radius: kit.liftRadius,
                      shadow: 0.3,
                      glass: glass,
                      to: to,
                      travel: to == null ? null : around(1),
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
                color: look.camera.scrim ?? tk.ink,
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
          case 'move':
            final target =
                part ?? (box is List && box.length == 4 ? box : null);
            if (target == null) break;
            (partMoves[jsonEncode(target)] ??= (
              target,
              [],
            )).$2.add(MotionMove.of(a, kind: 'move', local: local));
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
          case 'clip':
            // A recording of the real app, in this screen from its word.
            final frames = a['frames'];
            if (frames is! String || frames.isEmpty) break;
            final note = 'clip "${a['flow'] ?? a['file']}": ${a['note']}';
            if (a['note'] != null && _clipNotes.add(note)) {
              debugPrint('blaq_reel: $note');
            }
            clips.add(
              ScreenClip(
                frames: frames,
                fps: n(a['fps'] ?? 30),
                at: at,
                until: local(n(a['e'])),
                from: n(a['from'] ?? 0),
                speed: n(a['speed'] ?? 1),
                fit: a['fit'] == 'frame' ? BoxFit.contain : BoxFit.cover,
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
                // In the type box's colours: ink on a light look, a dark
                // box on a dark one.
                fill: tk.typeBox,
                ink: tk.typeInk,
                accent: tk.accent,
                style: face,
              ),
            );
          case 'tip':
            final spot = a['at'];
            final side = TipPlace.values.where((p) => p.name == a['place']);
            final until = local(n(a['e'] ?? t + 2));
            // What it points at: a part, a box, a point, else the middle of
            // the screen.
            final target = part != null
                ? null
                : spot is List && spot.length == 4
                ? rectOf(spot)
                : spot is List && spot.length == 2
                ? Rect.fromLTWH(n(spot[0]), n(spot[1]), 0, 0)
                : const Rect.fromLTWH(0.5, 0.45, 0, 0);
            // A look that lights what it focuses lights the control a tip
            // names too (a part or a box, not a point), and dims the rest of
            // the screen round it; not where the anchor's own focus does.
            final focused = actions.any(
              (x) =>
                  x['kind'] == 'focus' &&
                  x['line'] == a['line'] &&
                  x['anchor'] == a['anchor'],
            );
            if (look.moves.focus == FocusMove.spot &&
                !focused &&
                (part != null || (target != null && target.width > 0))) {
              spots.add(
                Spotlight(
                  where: part == null ? null : pick(part),
                  box: target,
                  at: at,
                  until: until,
                  zoom: 1,
                  dim: math.max(0.5, look.camera.dim),
                  ring: 0,
                  color: look.camera.scrim ?? tk.ink,
                  fadeIn: 250.ms,
                  fadeOut: 250.ms,
                ),
              );
            }
            // In the colours of what the look draws over a screen (the box
            // typed words appear in).
            moves.add(
              TipPop(
                where: part == null ? null : pick(part),
                box: target,
                at: at,
                until: until,
                text: '${a['text'] ?? ''}',
                place: side.isEmpty ? TipPlace.auto : side.first,
                fill: tk.typeBox,
                ink: tk.typeInk,
                style: face,
              ),
            );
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
              accent: tk.accent,
              ink: brand.ink,
              wire: tk.ink,
              style: TextStyle(
                fontFamily: look.type.text ?? brand.text,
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
                motion: path == null ? phone.motion() : flown(path),
              ),
            );
        }
      }
      // Each moved part, one copy of it following all its moves.
      for (final (target, ms) in partMoves.values) {
        final m = motionOfPart(ms);
        final motion = Motion(
          x: m.x,
          y: m.y,
          z: m.z,
          tilt: m.tilt,
          turn: m.turn,
          roll: m.roll,
          scale: m.scale,
          opacity: onShow(m.opacity),
          blur: path?.blur,
        );
        final open = motionOpen(ms);
        lifts.add(
          target is List
              ? Lift.box(
                  rectOf(target),
                  motion: motion,
                  shadow: 0.3,
                  open: open,
                )
              : Lift(
                  where: pick(target),
                  motion: motion,
                  radius: kit.liftRadius,
                  shadow: 0.3,
                  open: open,
                ),
        );
      }
      final popped = pop == null
          ? scale
          : (scale == null ? pop : scale.times(pop));
      final screenLayer = Layer.screen(
        rs.widget,
        device: deviceOf(looks.at(n(sc['s']))),
        // Drawn once over every screen (below), so it holds still.
        statusBar: null,
        motion: path == null
            ? phone.motion(opacity: gated(opacity), scale: popped)
            : flown(path, opacity: gated(opacity), scale: popped),
        slide: slide,
        taps: taps,
        typing: typing,
        hearing: hearing,
        lifts: lifts,
        spotlights: spots,
        boxes: boxes,
        moves: moves,
        clips: clips,
        pointer: pointerAt(n(sc['s'])),
        scrolls: [
          ...rs.scrolls,
          if (scrolled) Scroll(offset: scroll),
        ],
      );
      screenLayers.add(screenLayer);
      layers.add(screenLayer);
    }

    // The status bar, once over all the screens: it stays put as they push.
    final bar = kit.statusBar;
    if (bar != null) {
      final at = Offset(0, (device.padding.top - device.size.height) / 2);
      final barSize = Size(device.size.width, device.padding.top);
      if (journey == null) {
        layers.add(
          Layer(
            bar,
            size: barSize,
            position: at,
            motion: phone.motion(at: at, opacity: gated(shown), scale: pop),
          ),
        );
      } else {
        // One for each spot on the path, going with its screens.
        for (var spot = 0; spot < journey.spots.length; spot++) {
          layers.add(
            Layer(
              bar,
              size: barSize,
              position: at,
              motion: flown(pathOf(spot), opacity: gated(shown), scale: pop),
            ),
          );
        }
      }
    }
    layers.addAll(orbits);
    // The shape the phone morphs through, over it.
    if (morphs.isNotEmpty) {
      layers.add(
        Layer.timed(
          (t) => MorphShape(
            morphs: morphs,
            t: t,
            color: endLook.tokens.accent,
            radius: device.bodyRadius,
          ),
          size: bodySize,
          motion: phone.motion(),
          // Folding into the end card, it stays whole through the fade
          // (the phone itself is hidden under it by then).
          carry: endMorph,
        ),
      );
    }

    // ── The spoken line and the step label ───────────────────────────────
    // (A poster image's frame has no spoken line caught mid-sentence.)
    final lines = poster == null
        ? list('lines')
        : const <Map<String, Object?>>[];
    final words = <Words>[];
    // A line's own look, as the mix gives it: the band it starts may begin
    // a moment after its words come on (a look change snapped to a later
    // beat), and the line must not wear the look before it.
    Look lineLook(int l) =>
        l < mix.lines.length ? lookOf(mix.lines[l]) : looks.at(endAt);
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
      // Folding into the end card, the last line (and its plate) clears
      // the way as the fold begins.
      final until = turn >= endAt - 1e-3
          ? (endMorph ? endAt - 0.2 : null)
          : turn - 0.15;
      final spoken = [
        for (final w in _spoken(
          lineLook(l),
          layout,
          _marked(script.lines[l], [for (final w in ws) '${w['w']}']),
          [for (final w in ws) local(n(w['s']))],
          at: local(at),
          until: until == null ? null : local(until),
          // The plan's: the line's own, the spec's, else the look's.
          reveal: SpokenReveal.of(line['reveal'] as String?),
        ))
          _ownWords(w),
      ];
      words.addAll(spoken);
      lineBoxes.add(_boxOf(spoken.first));
    }
    // (A poster image with a title has no step label either.)
    final chapters = poster?.titled == true
        ? const <Map<String, Object?>>[]
        : list('chapters');
    // The line each chapter starts on, for its look.
    final chapterLines = [
      for (final (l, line) in script.lines.indexed)
        if (line.chapter != null) l,
    ];
    for (var c = 0; c < chapters.length; c++) {
      final at = n(chapters[c]['t']);
      if (at >= endAt) continue;
      final look = c < chapterLines.length
          ? lineLook(chapterLines[c])
          : looks.at(math.max(intro, at + 0.3));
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
          until: next == null || next >= endAt
              ? (endMorph ? local(endAt) : null)
              : local(next - 0.5),
          reveal: Reveal.fade,
          rise: 300.ms,
          style: look.type.small(brand, layout.labelSize, ink),
          // The step number in the accent on its box, where that reads;
          // else in the ground's colour, cut out of the box.
          accent: _contrast(tk.accent, ink) >= 3 ? tk.accent : tk.ground.top,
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

    // ── What the script says, for the looks' props ───────────────────────
    // Each line's window, its chapter and the controls it names (anchors
    // that make something happen on the screen).
    final lookLines = <ScriptLine>[];
    var step = 0;
    String? chapterName;
    for (var l = 0; l < lines.length; l++) {
      final line = lines[l];
      final opens = line['chapter'] != null;
      if (opens) {
        step++;
        chapterName = '${line['chapter']}';
      }
      final ws = (line['words']! as List).cast<Map<String, Object?>>();
      if (ws.isEmpty) continue;
      final show = (line['show']! as Map).cast<String, Object?>();
      final mine = [
        for (final a in actions)
          if (a['line'] == l) a,
      ];
      double? tap;
      for (final a in mine) {
        if (a['kind'] != 'tap' && a['kind'] != 'type') continue;
        tap = tap == null ? n(a['t']) : math.min(tap, n(a['t']));
      }
      lookLines.add(
        ScriptLine(
          i: l,
          s: n(show['s']),
          e: n(show['e']),
          said: n(ws.first['s']),
          text: '${line['text']}',
          step: step,
          chapter: chapterName,
          opens: opens,
          controls: [
            for (final a
                in (line['anchors']! as List).cast<Map<String, Object?>>())
              if (mine.any(
                (x) => x['anchor'] == a['label'] && x['kind'] != 'go',
              ))
                ScriptControl('${a['label']}', n(a['s']), n(a['e'])),
          ],
          tap: tap,
        ),
      );
    }

    // ── What is being said, for props that echo it ───────────────────────
    final saying = [
      for (final (l, line) in list('lines').indexed)
        if (line['show'] case final Map<String, Object?> show)
          (
            s: n(show['s']),
            e: n(show['e']),
            text: script.lines[l].text,
            anchors: [for (final a in script.lines[l].anchors) a.label],
          ),
    ];
    ({double s, double e, String text, List<String> anchors})? sayingAt(
      double t,
    ) {
      for (final x in saying) {
        if (t >= x.s && t < x.e) return x;
      }
      return null;
    }

    // ── The camera: each look's drift, pose and depth, blended ───────────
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
    // Folding into the end card, the phone turns to face the camera, so
    // the shape lands flat on the logo's place.
    final fold = endMorph
        ? Track.from(
            0,
          ).hold(local(endAt)).to(local(endAt) + endMorphLength.s * 0.8, 1)
        : null;
    // A look with a grid of phones: the camera pulls back on it as the look
    // comes in and as each chapter starts in it (starting pulled back when
    // that is the reel's first moment), then closes in on the phone.
    final gridOut = <(Duration, LookGrid, bool)>[];
    for (final b in bands) {
      final g = b.look!.grid;
      if (g == null || b.part == 'Intro' || b.part == 'End card') continue;
      final starts = {
        b.s,
        for (final c in list('chapters'))
          if (n(c['t']) > b.s + 1 && n(c['t']) < b.e - 2) n(c['t']),
      };
      for (final s in starts) {
        gridOut.add((local(math.max(intro, s)), g, s <= intro + 0.05));
      }
    }
    var pull = Track.from(1);
    for (final (at, g, first) in gridOut) {
      final travel = g.travel.s, hold = g.hold.s;
      pull = first
          ? Track.from(g.zoom).hold(hold).to(hold + travel, 1, Ease.inOut)
          : pull
                .hold(at)
                .to(at + travel, g.zoom, Ease.inOut)
                .hold(at + travel + hold)
                .to(at + travel * 2 + hold, 1, Ease.inOut);
    }
    // The grid's other phones: in while the camera is pulled back, each
    // showing one of the reel's screens, a little darker than the phone.
    if (gridOut.isNotEmpty) {
      // (At the reel's first moment they fade in quickly rather than being
      // there at once: the first frame is laid out before the app's fonts
      // have loaded.)
      var seen = Track.from(0);
      for (final (at, g, first) in gridOut) {
        final travel = g.travel.s, hold = g.hold.s;
        seen = first
            ? seen
                  .to(200.ms, 1, Ease.out)
                  .hold(hold + travel * 0.4)
                  .to(hold + travel, 0, Ease.inOut)
            : seen
                  .hold(at)
                  .to(at + travel * 0.5, 1, Ease.inOut)
                  .hold(at + travel * 1.4 + hold)
                  .to(at + travel * 2 + hold, 0, Ease.inOut);
      }
      final g = gridOut.first.$2;
      final look = bands.firstWhere((b) => identical(b.look!.grid, g)).look!;
      final shots = [
        for (final s in usedScreens)
          if (!s.isComponent) s,
      ];
      final step = Offset(
        bodySize.width * (1 + g.gap),
        bodySize.height + bodySize.width * g.gap,
      );
      final copies = <Layer>[];
      var k = 1;
      for (var r = 0; r < g.rows; r++) {
        for (var c = 0; c < g.columns; c++) {
          final dx = c - (g.columns - 1) / 2, dy = r - (g.rows - 1) / 2;
          if ((dx == 0 && dy == 0) || shots.isEmpty) continue;
          final rs = shots[k++ % shots.length];
          final at = Offset(dx * step.dx, dy * step.dy);
          final motion = Motion(opacity: seen);
          copies.addAll([
            Layer(
              _PhoneBody(
                color: look.device.body ?? look.tokens.ink,
                radius: device.bodyRadius,
                shadow: look.device.shadow * 0.6,
              ),
              size: bodySize,
              position: at,
              motion: motion,
            ),
            Layer.screen(
              rs.widget,
              device: device,
              statusBar: kit.statusBar,
              position: at,
              motion: motion,
            ),
            Layer(
              _PhoneBody(
                color: const Color(0xFF000000).withValues(alpha: g.dim),
                radius: device.radius,
                shadow: 0,
              ),
              size: device.size,
              position: at,
              motion: motion,
            ),
          ]);
        }
      }
      layers.insertAll(0, copies);
    }

    // Room the phone makes for product diagrams, filled in below.
    final rooms = <(double, double, DiagramRoom)>[];
    final short = math.min(stageSize.width, stageSize.height);
    // The spec's own camera and lens moves, on top of each look's.
    List<MotionMove> movesOf(String kind) => [
      for (final a in actions)
        if (a['kind'] == kind) MotionMove.of(a, kind: kind, local: local),
    ];
    final cameraMoves = motionTracks(
      movesOf('camera'),
      rest: motionProperties['camera']!,
    );
    final lensMoves = motionTracks(
      movesOf('lens'),
      rest: motionProperties['lens']!,
    );
    CameraPose moved(CameraPose p, Duration t) {
      if (cameraMoves.isEmpty && lensMoves.isEmpty) return p;
      double cam(String k, double rest) => cameraMoves[k]?.at(t) ?? rest;
      double lens(String k) => lensMoves[k]?.at(t) ?? 0;
      return CameraPose(
        tilt: p.tilt + cam('tilt', 0),
        turn: p.turn + cam('turn', 0),
        roll: p.roll + cam('roll', 0),
        zoom: p.zoom * cam('zoom', 1),
        // The camera travels right, so the picture slides left.
        pan: p.pan - Offset(cam('x', 0), cam('y', 0)) * short / 100,
        focus: p.focus + lens('focus'),
        aperture: math.max(0, p.aperture + lens('aperture')),
        depth: p.depth,
        blur: math.max(0, p.blur + lens('blur')),
        lens: p.lens,
        distance: p.distance,
      );
    }

    CameraPose lookPose(Look l, Duration t) {
      final d = l.device, c = l.camera;
      final w = d.period <= 0
          ? 0.0
          : 2 * math.pi * (t.inMicroseconds / 1e6) / d.period;
      final f = liftedAny ? focus.at(t) : 0.0;
      final flat = 1 - (fold?.at(t) ?? 0);
      // A look that punches in as the screen changes: out over a third of a
      // second after each cut.
      final punch = c.kick == 0
          ? 0.0
          : c.kick *
                (1 -
                    Ease.out.transform(
                      (beats.sinceCut(reelTime(t)) / 0.34).clamp(0.0, 1.0),
                    ));
      // A close camera never rests: it glides across the phone over the
      // reel, and on a flight it banks and surges.
      final glide =
          Offset.lerp(
            c.skimFrom,
            c.skimTo,
            (t.inMicroseconds / math.max(1, bodyLength.inMicroseconds)).clamp(
              0.0,
              1.0,
            ),
          )! *
          short;
      // Room for a diagram: the phone shrinks and moves aside.
      final (made, room) = roomAt(reelTime(t), rooms);
      return CameraPose(
        tilt: (d.tilt + d.sway * 0.5 * math.sin(w * 0.7)) * flat,
        turn: (d.turn + d.sway * math.sin(w)) * flat,
        roll: d.roll * flat + (journey?.bank(t) ?? 0),
        zoom:
            (drift[l] ?? drift.values.first).at(t) *
            pull.at(t) *
            (1 + punch) *
            (journey?.surge(t) ?? 1) *
            (room == null ? 1 : 1 + (room.scale - 1) * made),
        pan:
            panOf(l) + glide + (room == null ? Offset.zero : room.shift * made),
        focus: c.liftHeight * f,
        aperture: c.aperture * flat,
        depth: c.depth,
        distance: c.distance,
        // The lens stays where the camera is, not where the phone is: what
        // glides past it comes into focus and goes out again.
        lens: c.lens?.moved(-glide / short),
      );
    }

    CameraPose poseOf(Look l, Duration t) => moved(lookPose(l, t), t);

    // ── Product diagrams, beside the phone ───────────────────────────────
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
      if (best >= 0) return layers.indexOf(screenLayers[best]);
      return unseen[id] ??= () {
        final rs =
            kit.screens[id] ??
            (throw FormatException('No screen "$id" in the kit'));
        layers.add(
          Layer.screen(
            rs.widget,
            device: deviceOf(looks.at(t)),
            statusBar: null,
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
      final phoneAt = Rect.fromCenter(
        center: stageSize.center(Offset.zero) + panOf(look),
        width: device.size.width * zoom,
        height: device.size.height * zoom,
      );
      final room = LiveRoom(
        () => diagramRoom(
          stage: stageSize,
          safe: format.safe,
          phone: phoneAt,
          avoid: [
            for (final w in words)
              if (w.at <= to && (w.until == null || w.until! >= from))
                _boxOf(w),
            // And where the look's props set words of their own.
            ...?look.props.keep?.call(stageSize, phoneAt),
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

    // Hero clips on their words: once, from the anchor for their length,
    // full frame or in a box, in front of the reel or behind it. One that
    // starts within the voice's stretch is that scene's own, so the spoken
    // line stays over it, and it ends where the voice does; one that opens
    // before the voice lies over the whole reel.
    Media heroOf(Map<String, Object?> a, {required bool inVoice}) => Media(
      frames: a['frames']! as String,
      fps: n(a['fps'] ?? 30),
      box: a['box'] is List
          ? rectOf(a['box'])
          : const Rect.fromLTWH(0, 0, 1, 1),
      at: inVoice ? local(n(a['t'])) : n(a['t']).s,
      until: inVoice ? local(math.min(n(a['e']), endAt)) : n(a['e']).s,
      behind: a['behind'] == true,
      fit: a['box'] is List ? BoxFit.contain : BoxFit.cover,
      loop: false,
    );
    bool heroInVoice(Map<String, Object?> a) =>
        n(a['t']) >= intro && n(a['t']) < endAt;
    final heroActions = [
      for (final a in actions)
        if (a['kind'] == 'hero' && a['frames'] is String) a,
    ];

    final body = Scene(
      name: 'voice',
      length: bodyLength,
      media: [
        for (final a in heroActions)
          if (heroInVoice(a)) heroOf(a, inVoice: true),
      ],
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
          blur: _lerp(pa.blur, pb.blur, f),
          distance: pa.distance == null && pb.distance == null
              ? null
              : _lerp(pa.distance ?? 1100, pb.distance ?? 1100, f),
          lens: Lens.lerp(pa.lens, pb.lens, f),
        );
      }, lensed: bands.any((b) => b.look!.camera.lens != null)),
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
                final said = sayingAt(rt);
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
                    pose: pose,
                    travel: journey?.travel(t) ?? 0,
                    speed: journey == null
                        ? 0
                        : (journey.travel(t + 25.ms) -
                                  journey.travel(t - 25.ms)) /
                              0.05,
                    chapters: [for (final c in chapters) n(c['t'])],
                    lensAt: l.camera.lens == null
                        ? null
                        : stageSize.center(Offset.zero) +
                              panOf(l) +
                              l.camera.lens!.focus * short,
                    lines: lookLines,
                    line: said?.text ?? '',
                    anchors: said?.anchors ?? const [],
                    lineStart: said?.s ?? 0,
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
      Scene endScene;
      if (plainCard != null && card != null) {
        var drawn = plainCard;
        if (endMorph) {
          drawn = foldedCard(
            drawn,
            settle: _endFade,
            color: looks.at(endAt - 1e-3).tokens.accent,
          );
        }
        if (cta != null) {
          final accent = endLook.tokens.accent;
          drawn = withCta(
            drawn,
            format: format,
            text: '${cta['text']}',
            style: TextStyle(
              fontFamily: endLook.type.text ?? brand.text,
              fontSize: 0.046 * format.logical.shortestSide,
              fontWeight: FontWeight.w700,
              fontVariations: const [FontVariation('wght', 700)],
              letterSpacing: 0.1,
            ),
            color: accent,
            ink: ctaInk(accent, endLook.tokens.onAccent ?? brand.ink),
            rise: ctaRise.s,
            press: ctaPress.s,
            line: card.line,
            url: cardUrl,
          );
        }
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
      transitions.add(
        endFlies
            ? Transition.zoomThrough(length: endOverlap, sound: null)
            : const Transition.fade(length: _endFade),
      );
    }
    final heroes = [
      for (final a in heroActions)
        if (!heroInVoice(a)) heroOf(a, inVoice: false),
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
    // The wipe leaves from the phone, where the first look in the body puts
    // it.
    final wipePan = layout.panFor(
      bands.firstWhere((b) => b.part != 'Intro' && b.part != 'End card').look!,
      format,
    );
    return Reel(
      name: name,
      format: format,
      fps: fps,
      // A light ground and a dark one hand over by a wipe from the phone.
      backdrop: looks.ground(
        wipeFrom: Offset(
          0.5 + wipePan.dx / format.logical.width,
          0.5 + wipePan.dy / format.logical.height,
        ),
      ),
      scenes: scenes,
      transitions: transitions,
      motionBlur: motionBlur,
      media: [...media, ...heroes],
      hand: hand,
      captions: captionCues(script, used.timing, offset: intro),
      narration: p,
      soundtrack: Soundtrack(
        music: sound == 'all' ? placed : null,
        voice: [
          if (voiced)
            VoiceLine(
              intro.s,
              take,
              script.lines.map((l) => l.text).join(' '),
              // The spec's `voice.gain`, in dB, over the take as voiced.
              gain: (script.voice['gain'] as num?)?.toDouble() ?? 0,
            ),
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
  /// time in [times], drawn as [look]'s captions put it, its words arriving
  /// by [reveal] (cards bring theirs in a few at a time).
  List<Words> _spoken(
    Look look,
    _Layout layout,
    String text,
    List<Duration> times, {
    required Duration at,
    required Duration? until,
    SpokenReveal reveal = SpokenReveal.light,
  }) {
    final tk = look.tokens;
    // An accent drawn as text (a swap) must read on what it sits on.
    Color swapped(Color? plate) => readableOn(
      tk.accent,
      plate == null ? tk.ground.top : Color.alphaBlend(plate, tk.ground.top),
    );
    final size = layout.lineSize * look.type.size.of(format);
    final cased = look.type.cased(text);
    switch (look.moves.captions) {
      case CaptionMove.beside:
      case CaptionMove.plate:
        final place = look.type.place;
        final plate =
            place?.plate ??
            (layout.plate || look.moves.captions == CaptionMove.plate);
        final where = _placed(place, layout.lineAlign, layout.lineOffset);
        return [
          Words(
            cased,
            at: at,
            until: until,
            reveal: Reveal.spoken,
            times: times,
            spokenReveal: reveal,
            style: look.type.line(brand, size, tk.ink),
            accent: reveal == SpokenReveal.swap
                ? swapped(plate ? tk.plate : null)
                : tk.ink,
            marker: true,
            markerColor: tk.marker ?? tk.accent,
            align: where.$1,
            textAlign: place?.textAlign ?? TextAlign.left,
            maxWidth: place?.width ?? layout.lineWidth,
            offset: where.$2,
            plate: plate ? tk.plate : null,
            plateBlur: plate ? tk.plateBlur : 0,
            plateRadius: plate ? tk.plateRadius : 0,
            floor: plate ? 0 : look.type.floor,
          ),
        ];
      case CaptionMove.pill:
        final bg = tk.accent;
        final ink = tk.onAccent ?? _readableOn(bg);
        // Under the phone, centred on it, unless the look puts it elsewhere.
        final place = look.type.place;
        final stage = format.logical, safe = format.safe;
        final under =
            layout.panFor(look, format).dx / stage.width -
            (safe.left - safe.right) / 2;
        final where = _placed(place, Alignment.bottomCenter, Offset(under, 0));
        return [
          Words(
            cased,
            at: at,
            until: until,
            reveal: Reveal.spoken,
            times: times,
            spokenReveal: reveal,
            unspoken: 0.35,
            style: look.type.line(brand, size * 0.8, ink),
            accent: ink,
            align: where.$1,
            textAlign: place?.textAlign ?? TextAlign.center,
            maxWidth: place?.width ?? (layout.plate ? layout.lineWidth : 0.5),
            offset: where.$2,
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
            spokenReveal: reveal,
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

  /// The spoken line with the reel's own say over it (`"words"`): its type
  /// at `scale` of the look's size, its `weight` and `color`, the colour of
  /// its highlighted words (`accent`, else `color`), the band under them
  /// (`marker`, or `false`), the box behind it (`plate`, or `false`), and per
  /// format (`places`) moved by `dx`/`dy` (percent of the frame) from where
  /// the look puts it and `width` percent of the safe area wide. Marked
  /// `words`, so the studio can find it in a frame.
  Words _ownWords(Words w) {
    final own = spec['words'] is Map
        ? spec['words']! as Map
        : const <String, Object?>{};
    final colors = ReelColors.of(spec['colors']);
    final reelGround = colors?.backdrop();
    double? n(Object? v) => v is num ? v.toDouble() : null;
    final place = (own['places'] as Map?)?[format.name];
    final p = place is Map ? place : const <String, Object?>{};
    final scale = n(own['scale']), weight = n(own['weight']);
    final hex = own['color'];
    final color = hex is String && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)
        ? Color(0xFF000000 | int.parse(hex.substring(1), radix: 16))
        : null;
    final fw = weight == null
        ? null
        : FontWeight.values[((weight / 100).round() - 1).clamp(0, 8)];
    var style = w.style;
    if (scale != null && scale > 0) {
      final size = (style.fontSize ?? 14) * scale.clamp(0.3, 4);
      style = style.copyWith(
        fontSize: size,
        letterSpacing: style.letterSpacing == null
            ? null
            : style.letterSpacing! * size / (style.fontSize ?? 14),
      );
    }
    if (fw != null) {
      style = style.copyWith(
        fontWeight: fw,
        fontVariations: [FontVariation('wght', fw.value.toDouble())],
      );
    }
    final dx = n(p['dx']) ?? 0, dy = n(p['dy']) ?? 0, width = n(p['width']);
    // The box behind it: a colour, or none (`false`); the highlighted words
    // in their own colour, else the text's; the band under them.
    final plate = own['plate'];
    final marker = own['marker'];
    // A box given its colour (here or in the reel's colors) with no colour
    // for the type: the type turned to read on it.
    final boxColor = ReelColors.color(plate) ?? colors?.plate;
    final readable =
        color == null &&
            colors?.ink == null &&
            boxColor != null &&
            w.plate != null &&
            plate != false &&
            plate != 'none'
        ? _readableOn(boxColor, over: reelGround)
        : null;
    final ink = color ?? readable;
    if (ink != null) style = style.copyWith(color: ink);
    return w.copyWith(
      style: style,
      offset: w.offset + Offset(dx / 100, dy / 100),
      maxWidth: width == null ? null : (width / 100).clamp(0.1, 1),
      mark: 'words',
      accent: ReelColors.color(own['accent']) ?? ink,
      plate: ReelColors.color(plate),
      noPlate: plate == false || plate == 'none',
      marker: marker == false || marker == 'none' ? false : null,
      markerColor: ReelColors.color(marker),
    );
  }

  /// Where [place] puts the line: its own alignment with its offset from it,
  /// else the caption move's [align] moved by its offset from [offset].
  static (Alignment, Offset) _placed(
    LookPlace? place,
    Alignment align,
    Offset offset,
  ) {
    if (place == null) return (align, offset);
    final own = place.align;
    return own == null ? (align, offset + place.offset) : (own, place.offset);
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
  ///
  /// A push is a phone's own: the next screen slides in whole from the
  /// right edge, never faded, while this one moves a third of the way left
  /// (and dims, see the caller) and is gone once covered. A morph shows
  /// and hides it under the accent ([into] and [away]); a zoom through
  /// fades it as it grows past the camera; a cut swaps it outright.
  static (Track, Track, Track?) _turns({
    required Duration s,
    required Duration e,
    required bool first,
    required bool last,
    required TransitionMove inMove,
    required TransitionMove outMove,
    required Duration push,
    PhoneMorph? into,
    PhoneMorph? away,
  }) {
    // A phone's navigation push: under way at once, a long settle.
    const pushEase = Cubic(0.32, 0.72, 0, 1);
    final pushIn = !first && inMove == TransitionMove.push;
    final pushOut = !last && outMove == TransitionMove.push;
    final opacity = Track([
      Keyframe(Duration.zero, first ? 1 : 0, ease: Ease.linear),
      if (!first)
        if (inMove == TransitionMove.zoomThrough) ...[
          Keyframe(s, 0, ease: Ease.linear),
          Keyframe(s + push, 1),
        ] else ...[
          Keyframe((into?.opened ?? s) - 1.ms, 0, ease: Ease.linear),
          Keyframe(into?.opened ?? s, 1, ease: Ease.linear),
        ],
      if (away != null) ...[
        Keyframe(away.covered - 1.ms, 1, ease: Ease.linear),
        Keyframe(away.covered, 0, ease: Ease.linear),
      ] else if (!last)
        if (pushOut) ...[
          // Out once the next has pushed in over it.
          Keyframe(e + push - 1.ms, 1, ease: Ease.linear),
          Keyframe(e + push, 0, ease: Ease.linear),
        ] else if (outMove == TransitionMove.zoomThrough) ...[
          Keyframe(e, 1, ease: Ease.linear),
          Keyframe(e + push, 0),
        ] else ...[
          Keyframe(e, 1, ease: Ease.linear),
          Keyframe(e + 1.ms, 0, ease: Ease.linear),
        ],
    ]);
    final slide = Track([
      Keyframe(Duration.zero, pushIn ? 1 : 0, ease: Ease.linear),
      if (pushIn) ...[
        Keyframe(s, 1, ease: Ease.linear),
        Keyframe(s + push, 0, ease: pushEase),
      ],
      if (pushOut && away == null) ...[
        Keyframe(e, 0, ease: Ease.linear),
        Keyframe(e + push, -0.3, ease: pushEase),
      ],
    ]);
    final zoomIn = !first && inMove == TransitionMove.zoomThrough;
    final zoomOut =
        !last && away == null && outMove == TransitionMove.zoomThrough;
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

/// How far apart [a] and [b] stand in lightness, 1 to 21.
double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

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

  /// How present [look] is at [t], 0 to 1. Between a light ground and a
  /// dark one, which wipe rather than fade, the one look's props are gone
  /// before the other's come, so neither shows as a ghost on the wrong
  /// ground.
  double presence(Look look, double t) {
    final (a, b, p) = blend(t);
    if (Backdrop.unlike(a.tokens.ground, b.tokens.ground)) {
      return (identical(a, look) ? 1 - (p * 2).clamp(0.0, 1.0) : 0) +
          (identical(b, look) ? (p * 2 - 1).clamp(0.0, 1.0) : 0);
    }
    return (identical(a, look) ? 1 - p : 0) + (identical(b, look) ? p : 0);
  }

  /// The reel's ground: the first band's, handing over to each later one
  /// that differs, by a wipe from [wipeFrom] where one is light and the
  /// other dark (see [Backdrop.sequence]).
  Backdrop ground({Offset? wipeFrom}) {
    final first = bands.first.look!.tokens.ground;
    final then = <(Duration, Backdrop)>[];
    var last = first;
    for (final b in bands.skip(1)) {
      final g = b.look!.tokens.ground;
      if (identical(g, last)) continue;
      then.add((b.s.s, g));
      last = g;
    }
    return Backdrop.sequence(
      first,
      then,
      fade: (fade * 1000).round().ms,
      wipeFrom: wipeFrom,
    );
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
