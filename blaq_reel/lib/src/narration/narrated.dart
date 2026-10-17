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
import 'journey.dart';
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

  /// Pictures in the intro.
  final List<Media> openMedia;

  /// The end card; its length is the plan's.
  final GlassEnd? end;

  /// The intro's logo by colour: given, it is drawn in the type's colour on
  /// the intro's look (ink on light, paper on dark) in place of [open].
  final Widget Function(Duration t, Color color)? openLogo;

  /// The end card's logo by colour, the same way, in place of [end]'s.
  final Widget Function(Duration t, Color color)? endLogo;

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
    this.openMedia = const [],
    this.end,
    this.openLogo,
    this.endLogo,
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
        openMedia: openMedia,
        end: end,
        openLogo: openLogo,
        endLogo: endLogo,
      ).build(name);
    }
    final script = NarrationScript.fromSpec(spec)!;
    final used = usableTiming(script, timing);
    final p = plan(name);
    final layout = _Layout.of(format);
    double n(Object? x) => (x! as num).toDouble();
    List<Map<String, Object?>> list(String key) =>
        (p[key]! as List).cast<Map<String, Object?>>();

    // ── The looks, from the plan's bands ─────────────────────────────────
    final mix = LookMix.of(spec, format: format.name)..check(lookRegistry.keys);
    final ctx = LookContext(format: format, ground: ground, app: app);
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
    // The end card comes by a fade, or, when its look flies, by the camera
    // pushing on through the last screen.
    final endFlies = bands.last.look!.moves.transition == TransitionMove.fly;
    final endOverlap = endFlies ? _introOverlap : _endFade;
    final bodyLength =
        local(endAt) + (endIndex < 0 ? Duration.zero : endOverlap);
    final bodyLooks = {
      for (final b in bands)
        if (b.part != 'Intro' && b.part != 'End card') b.look!,
    };
    final introLook = looks.at(0);
    final endLook = looks.at(length - 1e-3);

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

    // How each screen arrives: the move of the look in force as it does.
    TransitionMove arrival(int k) =>
        looks.at(n(screens[k]['s'])).moves.transition;

    // One take: where a look flies, the screens wait along its path and the
    // camera travels to each, so the body is laid out by a journey.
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
    // The phone's body and shadow, drawn under the screens, in the colours
    // of the look in force. One for all the screens, or, on a journey, one
    // for each spot on the path.
    Layer bodyLayer([Motion? motion]) => Layer.timed(
      (t) {
        final (a, b, f) = looks.blend(reelTime(t));
        LookDevice d(Look l) => l.device;
        Color body(Look l) => d(l).body ?? l.tokens.ink;
        final glowA = d(a).glow, glowB = d(b).glow;
        return _PhoneBody(
          color: f >= 1 ? body(b) : Color.lerp(body(a), body(b), f)!,
          radius: device.radius + 8.6,
          shadow: f >= 1 ? d(b).shadow : _lerp(d(a).shadow, d(b).shadow, f),
          glow: glowB ?? glowA,
          glowStrength: (glowA == null ? 0 : 1 - f) + (glowB == null ? 0 : f),
        );
      },
      size: device.size + const Offset(17.2, 17.2),
      motion: motion,
    );
    final layers = <Layer>[if (journey == null) bodyLayer()];
    final usedScreens = <ReelScreen>[];
    final lifted = <(Duration, Duration)>[];
    var fanned = 0;
    final stage = format.logical;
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
      // A screen the camera flies to or from takes no part in a push.
      final inFly = journey?.arrivesFlying(k) ?? false;
      final outFly = journey?.leavesFlying(k) ?? false;
      final (turned, slide, scale) = _turns(
        s: s,
        e: e,
        first: first || inFly,
        last: last || outFly,
        inMove: inMove,
        outMove: outMove,
        push: push,
      );
      // Its place on the path, and how much of it shows from afar.
      Motion? flown;
      if (journey != null) {
        final path = journey.motion(
          journey.spot[k],
          seen: flyingEverywhere ? null : flyingAt,
          length: bodyLength,
        );
        final plain = turned.keys.every((key) => key.value == 1);
        flown = Motion(
          x: path.x,
          y: path.y,
          z: path.z,
          blur: path.blur,
          opacity: plain
              ? path.opacity
              : product(turned, path.opacity, bodyLength),
          scale: scale,
        );
        if (k == 0 || journey.spot[k] != journey.spot[k - 1]) {
          layers.add(bodyLayer(path));
        }
      }
      final opacity = turned;
      // A lifted part fades with its screen when the camera flies off.
      Track onShow(Track own) =>
          flown == null ? own : product(own, flown.opacity, bodyLength);

      final taps = <Tap>[];
      final typing = <TypeText>[];
      final lifts = <Lift>[];
      final spots = <Spotlight>[];
      final boxes = <TypeBox>[];
      final moves = <ScreenMove>[];
      var scroll = Track.from(0);
      var scrolled = false;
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
              looks.at(n(a['t'])).camera.lift != LiftStyle.rise)
            local(n(a['t'])),
      ];
      for (final a in actions) {
        final kind = a['kind'];
        final t = n(a['t']);
        if (kind == 'go' || sceneAt(t) != k) continue;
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
                zoom: damp(look.camera.focusZoom),
                dim: spot ? math.max(0.55, look.camera.dim) : look.camera.dim,
                ring: spot ? 0 : 4.5,
                color: tk.ink,
                brackets: style == FocusMove.brackets ? tk.accent : null,
              ),
            );
          case 'lift':
            final until = before(local(n(a['e'] ?? t + 1.5)), at, 100.ms);
            final height = look.camera.liftHeight;
            lifted.add((at, until));
            // It rises where it sits; or flies out to the callout spot by the
            // spoken line; or fans out beside the phone, one card of a hand.
            final style = look.camera.lift;
            final fan = style == LiftStyle.fan;
            final spot = switch (style) {
              LiftStyle.rise => null,
              LiftStyle.fly => layout.callout,
              LiftStyle.fan => layout.fan[fanned++ % layout.fan.length],
            };
            final sign = spot != null && spot.dx < 0.5 ? -1.0 : 1.0;
            final over = style == LiftStyle.rise ? 450.ms : 620.ms;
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
              scale: style == LiftStyle.rise
                  ? null
                  : around(fan ? 1.06 : 1.14, 1),
              roll: fan ? around(sign * 9) : null,
              turn: spot == null ? null : around(sign * (fan ? 12 : 8)),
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
              blur: flown?.blur,
            );
            final edge = look.camera.liftEdge;
            final glass = edge == null
                ? null
                : Glass(depth: 7, color: edge, slices: 4);
            final cut = box is List && box.length == 4 ? rectOf(box) : null;
            // Where, in the screen's own units from its centre.
            final to = spot == null
                ? null
                : (Offset(stage.width * spot.dx, stage.height * spot.dy) -
                          stage.center(Offset.zero) -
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
                zoom: damp(look.camera.liftZoom),
                dim: 0.32,
                cut: false,
                color: tk.ink,
                fadeIn: 450.ms,
                fadeOut: 300.ms,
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
      layers.add(
        Layer.screen(
          rs.widget,
          device: device,
          statusBar: kit.statusBar,
          motion:
              flown ??
              (scale == null
                  ? Motion(opacity: opacity)
                  : Motion(opacity: opacity, scale: scale)),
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
    final lines = list('lines');
    final words = <Words>[];
    for (var l = 0; l < lines.length; l++) {
      final line = lines[l];
      final ws = (line['words']! as List).cast<Map<String, Object?>>();
      if (ws.isEmpty) continue;
      // On screen for the plan's window, leaving in the last 0.15 s of it.
      final show = (line['show']! as Map).cast<String, Object?>();
      final at = n(show['s']);
      if (at >= endAt) continue;
      final turn = n(show['e']);
      final until = turn >= endAt - 1e-3 ? null : turn - 0.15;
      words.addAll(
        _spoken(
          looks.at(at),
          layout,
          _marked(script.lines[l], [for (final w in ws) '${w['w']}']),
          [for (final w in ws) local(n(w['s']))],
          at: local(at),
          until: until == null ? null : local(until),
        ),
      );
    }
    final chapters = list('chapters');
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
          '{STEP ${'${chapters[c]['n']}'.padLeft(2, '0')}}   '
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

    // ── The camera: each look's drift, pose and depth, blended ───────────
    final drift = {
      for (final l in bodyLooks)
        l: Track.from(layout.zoom * l.device.scale * l.camera.driftFrom).to(
          bodyLength,
          layout.zoom * l.device.scale * l.camera.driftTo,
          Ease.linear,
        ),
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
    final short = math.min(stage.width, stage.height);
    CameraPose poseOf(Look l, Duration t) {
      final d = l.device, c = l.camera;
      final w = d.period <= 0
          ? 0.0
          : 2 * math.pi * (t.inMicroseconds / 1e6) / d.period;
      final f = liftedAny ? focus.at(t) : 0.0;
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
      return CameraPose(
        tilt: d.tilt + d.sway * 0.5 * math.sin(w * 0.7),
        turn: d.turn + d.sway * math.sin(w),
        roll: d.roll + (journey?.bank(t) ?? 0),
        zoom: (drift[l] ?? drift.values.first).at(t) * (journey?.surge(t) ?? 1),
        pan: layout.pan + glide,
        focus: c.liftHeight * f,
        aperture: c.aperture,
        depth: c.depth,
        // The lens stays where the camera is, not where the phone is: what
        // glides past it comes into focus and goes out again.
        lens: c.lens?.moved(-glide / short),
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
          lens: Lens.lerp(pa.lens, pb.lens, f),
        );
      }, lensed: bands.any((b) => b.look!.camera.lens != null)),
      layers: layers,
      words: words,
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
                        : stage.center(Offset.zero) +
                              layout.pan +
                              l.camera.lens!.focus * short,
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
      transitions.add(
        endFlies
            ? Transition.zoomThrough(length: endOverlap, sound: null)
            : const Transition.fade(length: _endFade),
      );
    }

    final take = used.timing.audio;
    final voiced = take != null && !used.stale && sound != 'silent';
    return Reel(
      name: name,
      format: format,
      fps: fps,
      backdrop: looks.ground(),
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

  const _PhoneBody({
    required this.color,
    required this.radius,
    this.shadow = 1,
    this.glow,
    this.glowStrength = 0,
  });

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _BodyPainter(color, radius, shadow, glow, glowStrength),
  );
}

class _BodyPainter extends CustomPainter {
  final Color color;
  final double radius;
  final double shadow;
  final Color? glow;
  final double glowStrength;

  const _BodyPainter(
    this.color,
    this.radius,
    this.shadow,
    this.glow,
    this.glowStrength,
  );

  @override
  void paint(Canvas canvas, Size size) {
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
      old.glowStrength != glowStrength;
}
