import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';

import 'audio.dart';
import 'backdrop.dart';
import 'beats/reel_beats.dart';
import 'beats/setup.dart';
import 'clips/clip.dart';
import 'format.dart';
import 'ground.dart';
import 'hero/clip.dart';
import 'layer.dart';
import 'media.dart';
import 'narration/deliver.dart';
import 'narration/model.dart';
import 'narration/narrated.dart';
import 'narration/variant_files.dart';
import 'narration/variants.dart';
import 'packs/brand.dart';
import 'palette.dart';
import 'reel_type.dart';
import 'packs/dark_glow.dart';
import 'packs/glass_layers.dart';
import 'packs/kinetic_launch.dart';
import 'packs/story_ad.dart';
import 'scene.dart';
import 'time.dart';
import 'words.dart';

/// One of the app's screens, staged for reels: the widget in its demo
/// state, a name for people, and anything it always needs (a scroll back
/// to the top, say). Or, made with [ReelScreen.component], one piece of the
/// app on its own — a button, a card, a loading placeholder — that a beat
/// shows large on the ground with no phone around it.
class ReelScreen {
  /// The screen, staged.
  final Widget widget;

  /// What people call it.
  final String label;

  /// Scrolls it always needs.
  final List<Scroll> scrolls;

  /// For a component, the box it is laid out in; null for a screen.
  final Size? size;

  /// For a component, what a finger does to it in its beat: a press that
  /// puts a button into its loading state, say. Times are the beat's own.
  final List<Tap> taps;

  /// A screen.
  const ReelScreen(this.widget, {required this.label, this.scrolls = const []})
    : size = null,
      taps = const [];

  /// A piece of the app on its own, laid out at [size]: the widget the way
  /// it appears in the app, on a transparent ground.
  const ReelScreen.component(
    this.widget, {
    required this.label,
    required Size this.size,
    this.taps = const [],
  }) : scrolls = const [];

  /// Whether this is a piece of the app rather than a screen.
  bool get isComponent => size != null;
}

/// What an app offers the studio's builder: its staged screens by id, its
/// logos, and the touches every reel of it shares.
class ReelKit {
  /// The screens a reel can use, by id.
  final Map<String, ReelScreen> screens;

  /// Logos by name, built from a scene's clock in a colour that reads on
  /// its ground: `mark` opens a reel, `wordmark` ends it.
  final Map<String, Widget Function(Duration t, Color color)> logos;

  /// The logos' boxes, by name.
  final Map<String, Size> logoSizes;

  /// The app's own icons by name, each built in a colour to fill a square
  /// box (a `.reel`'s `icon spark`): `'spark': (c) => AppIcon(AppIcons.spark,
  /// color: c)`. Never a stock set: the icons the app itself draws.
  final Map<String, Widget Function(Color color)> icons;

  /// Drawn over the top of each screen, in its top inset. A `.reel` draws
  /// [ReelStatusBar] (the time, the island, signal, Wi-Fi, battery) when
  /// this is null; give `const SizedBox()` for none, or
  /// `const ReelStatusBar(color: Color(0xFFFFFFFF))` over a dark app.
  final Widget? statusBar;

  /// What a lifted widget leaves.
  final Widget Function(double radius)? hole;

  /// The corner radius of the app's cards.
  final double liftRadius;

  /// The app's address, for end cards.
  final String? url;

  /// The app's own theme, which every ground takes its colours from:
  /// `ReelPalette.fromTokens(page: …, card: …, ink: …, accent: …)` from the
  /// app's real tokens, or `ReelPalette.fromTheme(AppTheme.light)`. Null
  /// works one out from reel.yaml's brand colours.
  final ReelPalette? palette;

  /// The phone the app's screens are shown on: the size they are captured
  /// at, their insets, corners and the bezel round them. One device for the
  /// catalogue's pictures, the 2D phone and the 3D phone, so a capture
  /// always fits its frame.
  final Device device;

  /// The app's own type for the words set over a shot's frame (titles and
  /// a scene's text): `ReelType(headline: ReelFace(…), body: ReelFace(…))`
  /// from the app's fonts. Null sets them in BlaqReel's bundled Anton.
  final ReelType? type;

  /// A kit.
  const ReelKit({
    required this.screens,
    this.logos = const {},
    this.logoSizes = const {},
    this.icons = const {},
    this.statusBar,
    this.hole,
    this.liftRadius = 24,
    this.url,
    this.palette,
    this.device = Device.iphone,
    this.type,
  });
}

/// A reel written as data, as the studio's builder writes it:
/// `app_reels/specs/<name>.json`. Parts are found by the names the map
/// gives them, so a spec needs no Dart.
///
/// ```json
/// { "pack": "glass", "look": "mesh", "open": "mark",
///   "beats": [ { "screen": "home", "word": "Share.",
///                "parts": [ { "type": "WalletSummaryCard", "text": "SHARED" } ] } ],
///   "end": { "logo": "wordmark", "line": "Shared money, no awkward chats." } }
/// ```
class ReelSpec {
  /// The spec as read.
  final Map<String, Object?> json;

  /// A spec.
  const ReelSpec(this.json);

  /// Reads [path].
  factory ReelSpec.load(String path) => ReelSpec(
    jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>,
  );

  /// Every spec in [dir], by file name. A reel's language files beside it
  /// (`promo.fr.json`) are not reels of their own: `ReelSpec.variant` reads
  /// them.
  static Map<String, ReelSpec> all(String dir) {
    final d = Directory(dir);
    if (!d.existsSync()) return const {};
    return {
      for (final f in d.listSync().whereType<File>())
        if (f.path.endsWith('.json') &&
            !f.uri.pathSegments.last.replaceAll('.json', '').contains('.'))
          f.uri.pathSegments.last.replaceAll('.json', ''): ReelSpec.load(
            f.path,
          ),
    };
  }

  /// The variant [id] of a reel in [dir] (`promo.fr`, `promo.hook2`,
  /// `promo.fr.hook2`): its spec with the language laid over it and the hook
  /// in place (`readVariantSpec`). Null for a name that is not a variant or
  /// a reel with no spec; a [FormatException] when the language or the hook
  /// is not there.
  static ReelSpec? variant(String dir, String id) {
    if (!ReelVariant.parse(id).isVariant) return null;
    final json = readVariantSpec(dir, id);
    return json == null ? null : ReelSpec(json);
  }

  String get _pack => '${json['pack'] ?? 'glass'}';

  /// An end card's address: its own, none for `""` or `false`, else the
  /// app's.
  static String? _url(Map<String, Object?>? end, ReelKit kit) =>
      switch (end?['url']) {
        false || '' => null,
        final String u => u,
        _ => kit.url,
      };

  /// The opening's logo: `"open": "mark"`, or `{"logo": "mark", "length":
  /// 2.0}`; none for `false` or `"none"`.
  Object? get _openLogo {
    final o = json['open'];
    if (o is Map && o['off'] == true) return null;
    // A map without a logo has the mark; with "logo": null, none.
    final key = o is Map ? (o.containsKey('logo') ? o['logo'] : 'mark') : o;
    return key == null || key == false || key == 'none' ? null : key;
  }

  /// An end card's logo: the wordmark unless it names another, or none
  /// (`"logo": null` or `"none"`).
  static Object? _endLogo(Map<String, Object?> end) {
    final key = end.containsKey('logo') ? end['logo'] : 'wordmark';
    return key == 'none' ? null : key;
  }

  /// Pictures and clips: `"media": [{"image": "app_reels/media/sticker.png"
  /// (or "frames": a folder, "fps"), "box": [left, top, width, height] in
  /// percent of the frame, "at", "until" (seconds), "behind", "fit":
  /// contain|cover|fill, "move": none|float|rise|drift|zoom|spin|pop,
  /// "opacity", "loop"}]`; or `{"hero": "orbit", ...}` for a rendered hero
  /// clip, which plays once (see `resolveHeroes`).
  static List<Media> _media(Object? v) {
    if (v is! List) return const [];
    double? n(Object? x) => x is num ? x.toDouble() : null;
    Duration? secs(Object? x) =>
        x is num ? Duration(milliseconds: (x * 1000).round()) : null;
    return [
      for (final (i, m) in v.indexed)
        if (m is Map && (m['image'] is String || m['frames'] is String))
          () {
            final box = m['box'];
            final b =
                box is List && box.length == 4 && box.every((x) => x is num)
                ? [for (final x in box) (x as num).toDouble() / 100]
                : const [0.0, 0.0, 1.0, 1.0];
            return Media(
              image: m['image'] as String?,
              frames: m['frames'] as String?,
              fps: n(m['fps']) ?? 30,
              box: Rect.fromLTWH(b[0], b[1], b[2], b[3]),
              at: secs(m['at']),
              until: secs(m['until']),
              behind: m['behind'] == true,
              fit: switch (m['fit']) {
                'cover' => BoxFit.cover,
                'fill' => BoxFit.fill,
                _ => BoxFit.contain,
              },
              move: MediaMove.values.firstWhere(
                (x) => x.name == m['move'],
                orElse: () => MediaMove.none,
              ),
              opacity: (n(m['opacity']) ?? 1).clamp(0, 1),
              loop: m['loop'] != false,
              index: i,
            );
          }(),
    ];
  }

  /// A hand for the taps: `"hand": {"image": "app_reels/media/hand.png",
  /// "tip": [x, y] (where the fingertip is, in fractions of the picture),
  /// "width"}`.
  static TapHand? _hand(Object? v) {
    if (v is! Map || v['image'] is! String) return null;
    final tip = v['tip'];
    return TapHand(
      v['image']! as String,
      tip: tip is List && tip.length == 2 && tip.every((x) => x is num)
          ? Offset((tip[0] as num).toDouble(), (tip[1] as num).toDouble())
          : const Offset(0.3, 0.05),
      width: _num(v['width'], 200),
    );
  }

  /// Where a logo is moved to in [format]: `"logoPlaces": {"vertical":
  /// {"dx": 0, "dy": -5}}`, in percent of the frame.
  static Offset _logoAt(Map<String, Object?> j, Format format) {
    final p = (j['logoPlaces'] as Map?)?[format.name];
    if (p is! Map) return Offset.zero;
    double n(Object? x) => x is num ? x.toDouble() : 0;
    return Offset(n(p['dx']) / 100, n(p['dy']) / 100);
  }

  /// What the opening says before its logo: `"open": {"lines": [...]}`.
  List<String> get _openLines {
    final o = json['open'];
    if (o is! Map || o['off'] == true || o['lines'] is! List) return const [];
    return [
      for (final l in o['lines']! as List)
        if ('$l'.trim().isNotEmpty) '$l'.trim(),
    ];
  }

  /// How the opening's lines arrive: `"reveal": "words"` (or "letters",
  /// "typewriter", "fade").
  Reveal get _openReveal {
    final o = json['open'];
    final r = o is Map ? o['reveal'] : null;
    return Reveal.values.firstWhere(
      (v) => v.name == r || (r == 'type' && v == Reveal.typewriter),
      orElse: () => Reveal.words,
    );
  }

  /// How long the opening runs, from `"open": {"length": seconds}`.
  Duration get _openLength {
    final o = json['open'];
    final lines = _openLines.length, logo = _openLogo != null;
    final s = o is Map && o['length'] is num
        ? (o['length']! as num)
        : lines == 0
        ? 2.6
        : lines * 1.4 + (logo ? 2.0 : 0.2);
    return Duration(milliseconds: (s.clamp(1.2, 12) * 1000).round());
  }

  /// The beats that play: a beat marked `"skip": true` stays in the spec,
  /// out of the video.
  List<Map<String, Object?>> get _beats => [
    for (final b in (json['beats'] as List?) ?? const [])
      if ((b as Map<String, Object?>)['skip'] != true) b,
  ];

  /// A part as the map names it: `{type, text?, label?, nth?}`, or by its
  /// accessibility label alone, `{label}`.
  static Pick pick(Map<String, Object?> part) {
    final label = part['label'];
    final type = part['type'];
    var p = type is String
        ? Pick((w) => w.runtimeType.toString() == type)
        : Pick.label('$label');
    if (type is String && label is String && label.isNotEmpty) {
      p = p.containing(Pick.label(label));
    }
    final text = part['text'];
    if (text is String && text.isNotEmpty) {
      p = p.containing(Pick.text(text));
    }
    final nth = part['nth'];
    if (nth is int) p = p.nth(nth);
    return p;
  }

  static Color? _color(Object? v) {
    if (v is! String || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(v)) return null;
    return Color(0xFF000000 | int.parse(v.substring(1), radix: 16));
  }

  /// Words as a spec writes them: a style (`color`, `accent`, `size`,
  /// `weight`, `reveal`, `plate`, `layer`), and on a beat its timing
  /// (`at`, `until`, seconds) and where it sits in each frame (`places`:
  /// `{"vertical": {"pos": "bl", "dx": 0, "dy": 0, "width": 88}}`, `pos`
  /// a row t/m/b and a column l/c/r, `dx`/`dy` percent of the frame,
  /// `width` percent of the safe area).
  static GlassWords? _words(Object? v, Format format) {
    if (v is! Map) return null;
    final j = v.cast<String, Object?>();
    double? n(Object? x) => x is num ? x.toDouble() : null;
    final color = _color(j['color']);
    final place = (j['places'] as Map?)?[format.name];
    final p = place is Map ? place.cast<String, Object?>() : null;
    final pos = p?['pos'];
    final anchor = pos is String && pos.length == 2
        ? Alignment(
            switch (pos[1]) {
              'l' => -1,
              'r' => 1,
              _ => 0,
            },
            switch (pos[0]) {
              't' => -1,
              'b' => 1,
              _ => 0,
            },
          )
        : null;
    // A plate is light behind dark words and dark behind light ones.
    final dark = color == null || color.computeLuminance() < 0.4;
    final plate = switch (j['plate']) {
      'solid' => dark ? const Color(0xFFFFF8EC) : const Color(0xFF141414),
      'soft' => dark ? const Color(0x9EFFF8EC) : const Color(0x8C0E0E0E),
      'none' => const Color(0x00000000),
      _ => null,
    };
    final weight = n(j['weight']);
    return GlassWords(
      color: color,
      accent: _color(j['accent']),
      size: n(j['size']),
      weight: weight == null
          ? null
          : FontWeight.values[((weight / 100).round() - 1).clamp(0, 8)],
      reveal: switch (j['reveal']) {
        'letters' => Reveal.letters,
        'words' => Reveal.words,
        'type' || 'typewriter' => Reveal.typewriter,
        'fade' => Reveal.fade,
        _ => null,
      },
      at: n(j['at']) == null ? null : (n(j['at'])! * 1000).round().ms,
      until: n(j['until']) == null ? null : (n(j['until'])! * 1000).round().ms,
      anchor: anchor,
      offset: p == null
          ? null
          : Offset((n(p['dx']) ?? 0) / 100, (n(p['dy']) ?? 0) / 100),
      width: n(p?['width']) == null ? null : n(p!['width'])! / 100,
      plate: plate,
      plateBlur: j['plate'] == 'soft' ? 8 : (j['plate'] == null ? null : 0),
      behind: switch (j['layer']) {
        'behind' => true,
        'above' => false,
        _ => null,
      },
    );
  }

  /// A ground as a spec writes it. In the app's own colours, from [brand]'s
  /// palette: `{"preset": "silk", "mood": "match", "speed": 1, "seed": 7,
  /// "beat": 120, "grain": true}` (`pattern` is the same as `preset`;
  /// `mood` is `match`, `lifted`, `deep` or `bold`; `light` picks a side).
  /// Or in colours of its own: `"palette": {"top": "#…", "bottom": "#…",
  /// "colours": ["#…", "#…", "#…"], "light": false, "ink": "#…"}` (`ink`
  /// draws the grid's lines).
  static Backdrop? _ground(Object? v, Brand brand) {
    if (v is! Map) return null;
    final j = v.cast<String, Object?>();
    final pal = (j['palette'] as Map?)?.cast<String, Object?>() ?? const {};
    // A picture for a ground: "image", how much it is dimmed, whether it is
    // light; the palette and pattern are optional with one.
    final image = j['image'] is String ? j['image']! as String : null;
    final named = j['preset'] ?? j['pattern'];
    final mood = GroundMood.parse(j['mood']);
    final side = pal['light'] is bool
        ? pal['light']! as bool
        : (j['light'] is bool
              ? j['light']! as bool
              // A picture's ground is dark unless it says.
              : (image != null ? false : null));
    final ownTop = _color(pal['top']);
    // No colours of its own: the app's palette, in the mood asked for.
    final derived =
        ownTop == null && (named != null || mood != null || image != null)
        ? brand.palette.inMood(
            mood ?? GroundMood.match,
            dark: side == null ? null : !side,
          )
        : null;
    final light = derived?.isLight ?? side ?? false;
    final top = ownTop ?? derived?.base;
    final bottom = _color(pal['bottom']) ?? derived?.baseDeep ?? top;
    if (top == null || bottom == null) return null;
    final own = [
      for (final c in (pal['colours'] as List?) ?? const []) ?_color(c),
    ];
    final colours = own.isNotEmpty
        ? own
        : derived != null
        ? groundColours(derived)
        : [top];
    return Backdrop(
      top: top,
      bottom: bottom,
      vignette: light ? 0.12 : 0.45,
      light: light,
      image: image,
      imageDim: _num(j['dim'], 0).clamp(0, 1),
      motion: image != null && named == null
          ? null
          : GroundMotion(
              pattern: GroundPattern.values.firstWhere(
                (p) => p.name == named,
                orElse: () => GroundPattern.drift,
              ),
              colours: colours,
              speed: j['speed'] is num ? (j['speed']! as num).toDouble() : 1,
              seed: j['seed'] is num ? (j['seed']! as num).toInt() : 7,
              bpm: j['beat'] is num ? (j['beat']! as num).toDouble() : null,
              light: light,
              grain: j['grain'] == true
                  ? 0.6
                  : (j['grain'] is num
                        ? (j['grain']! as num).toDouble().clamp(0, 1)
                        : 0),
              ink: _color(pal['ink']) ?? derived?.ink,
            ),
    );
  }

  /// [a] over [b]: what [a] sets, else what [b] does.
  static GlassWords? _over(GlassWords? a, GlassWords? b) {
    if (a == null || b == null) return a ?? b;
    return GlassWords(
      color: a.color ?? b.color,
      accent: a.accent ?? b.accent,
      size: a.size ?? b.size,
      weight: a.weight ?? b.weight,
      reveal: a.reveal ?? b.reveal,
      at: a.at ?? b.at,
      until: a.until ?? b.until,
      anchor: a.anchor ?? b.anchor,
      offset: a.offset ?? b.offset,
      width: a.width ?? b.width,
      plate: a.plate ?? b.plate,
      plateBlur: a.plateBlur ?? b.plateBlur,
      behind: a.behind ?? b.behind,
    );
  }

  static double _num(Object? v, double fallback) =>
      v is num ? v.toDouble() : fallback;

  static GlassLook? _look(Object? v) => v == null
      ? null
      : GlassLook.values.firstWhere(
          (l) => l.name == v,
          orElse: () => throw FormatException('Unknown look "$v"'),
        );

  /// The music a spec asks for: its own (`"music": "path"`, or `{"file":
  /// "path", "offset": seconds}`), none for `"none"`, else the app's bed from
  /// reel.yaml. Its other keys, `offset: "auto"` and `endOnBeat`, are worked
  /// out against the reel's scene changes: see `beats/`.
  Music? _music(ReelConfig config) {
    if (specMusicOff(json)) return null;
    final file = specMusicFile(json) ?? config.music;
    if (file == null) return null;
    final m = json['music'];
    final offset = m is Map && m['offset'] is num ? m['offset']! as num : 0;
    return Music(file, gain: -8, offset: offset.s);
  }

  /// The end card a spec's `end` describes, with [logo] drawn at
  /// [logoSize].
  static GlassEnd _endCard(
    Map<String, Object?> end,
    ReelKit kit,
    Format format,
    Widget Function(Duration)? logo,
    Size logoSize,
  ) => GlassEnd(
    logo: logo ?? (t) => const SizedBox(),
    logoSize: logoSize,
    line: end['line'] as String?,
    // The app's address unless the card says its own, or none ("" or false).
    url: _url(end, kit),
    length: _num(end['length'], 4.7).s,
    fan: end['fan'] != false,
    media: _media(end['media']),
    lineWords: _words(end['lineWords'], format),
    urlWords: _words(end['urlWords'], format),
    logoOffset: _logoAt(end, format),
    logoScale: _num(end['logoScale'], 1),
    blur: _num(end['blur'], 1.6).clamp(0, 4),
    logoZoom: end['entrance'] == 'zoom',
  );

  /// A narrated spec (one with `lines`) as a reel: see [NarratedReel]. Its
  /// times come from `app_reels/voice/<name>/timing.json`, or the estimate.
  Reel _narrated({
    required String name,
    required ReelKit kit,
    required ReelConfig config,
    required Format format,
    PosterStyle? poster,
  }) {
    final brand = Brand.from(config, theme: kit.palette);
    final ground = _ground(json['ground'], brand);
    // Logos in the type's colour: ink on the light ground narrated reels
    // have unless the spec gives a dark one.
    final logoColor = (ground?.light ?? true) ? brand.ink : brand.paper;
    Widget Function(Duration)? logo(Object? key) {
      final b = key == null ? null : kit.logos['$key'];
      return b == null ? null : (t) => b(t, logoColor);
    }

    final endRaw = json['end'];
    final end = endRaw is Map && endRaw['off'] != true
        ? endRaw.cast<String, Object?>()
        : null;
    final open = json['open'] is Map
        ? (json['open']! as Map).cast<String, Object?>()
        : null;
    // The music's beats, if the spec syncs to them: the plan snaps to them.
    final music = _music(config);
    final grid = BeatSetup.fromSpec(json, narrated: true).wantsGrid
        ? beatGridFor(music, config)
        : null;
    return NarratedReel(
      spec: grid == null ? json : withBeatGrid(json, grid),
      kit: kit,
      brand: brand,
      format: format,
      timing: loadTiming(name),
      fps: (json['fps'] as int?) ?? config.fps,
      motionBlur: (json['motionBlur'] as int?) ?? 1,
      ground: ground,
      app: config.name,
      music: music,
      sound: switch (json['sound']) {
        'effects' => 'effects',
        'silent' => 'silent',
        _ => 'all',
      },
      media: _media(json['media']),
      hand: _hand(json['hand']),
      poster: poster,
      open: logo(_openLogo),
      // Drawn in the type's colour on the intro's and end card's looks.
      openLogo: _openLogo == null ? null : kit.logos['$_openLogo'],
      endLogo: end == null ? null : kit.logos['${_endLogo(end)}'],
      openSize: kit.logoSizes['$_openLogo'] ?? const Size(220, 220),
      openLines: _openLines,
      openReveal: _openReveal,
      openWords: open == null ? null : _words(open['words'], format),
      openLogoOffset: open == null ? Offset.zero : _logoAt(open, format),
      openLogoScale: open == null ? 1 : _num(open['logoScale'], 1),
      openLogoZoom: open?['entrance'] == 'zoom',
      openLogoFor: open?['logoFor'] is num
          ? ((open!['logoFor']! as num) * 1000).round().ms
          : null,
      openMedia: open == null ? const [] : _media(open['media']),
      end: end == null
          ? null
          : _endCard(
              end,
              kit,
              format,
              logo(_endLogo(end)),
              kit.logoSizes['${_endLogo(end)}'] ?? const Size(340, 110),
            ),
    ).build(name);
  }

  /// The reel, for [format], drawn with [kit]. A narrated spec (one with
  /// `lines`) is built by [NarratedReel], and with [poster] as the frame of
  /// a poster image (see [PosterStyle]); any other reel is the same. With
  /// `beatSync` or `music.offset: "auto"`, a pack's scene changes are moved
  /// onto the music's beats.
  Reel build({
    required String name,
    required ReelKit kit,
    required ReelConfig config,
    required Format format,
    PosterStyle? poster,
  }) {
    // Hero clips are found (or the command to render them named) first.
    final spec = usesHeroes(json)
        ? ReelSpec(
            resolveHeroes(
              json,
              format: format.name,
              clip: (scene) => findHeroClip(
                root: Directory.current.path,
                out: config.out,
                name: scene,
                format: format.name,
              ),
            ),
          )
        : this;
    // So are device clips (or the command to record them).
    final clipped = usesClips(spec.json)
        ? ReelSpec(
            resolveClips(
              spec.json,
              clip: (settings) => findClip(
                root: Directory.current.path,
                out: config.out,
                settings: settings,
              ),
            ),
          )
        : spec;
    final reel = clipped._build(
      name: name,
      kit: kit,
      config: config,
      format: format,
      poster: poster,
    );
    if (NarrationScript.fromSpec(json) != null) return reel;
    final setup = BeatSetup.fromSpec(json);
    if (setup.snap == null && !setup.autoOffset) return reel;
    final grid = beatGridFor(reel.soundtrack.music, config);
    return grid == null ? reel : beatSynced(reel, setup, grid);
  }

  Reel _build({
    required String name,
    required ReelKit kit,
    required ReelConfig config,
    required Format format,
    PosterStyle? poster,
  }) {
    if (NarrationScript.fromSpec(json) != null) {
      return _narrated(
        name: name,
        kit: kit,
        config: config,
        format: format,
        poster: poster,
      );
    }
    final brand = Brand.from(config, theme: kit.palette);
    final look = _look(json['look']) ?? GlassLook.ink;
    // The reel's own ground, if it has one: it decides light and dark.
    final reelGround = _ground(json['ground'], brand);
    Color logoColor(GlassLook l) =>
        (reelGround?.light ?? l.isLight) ? brand.ink : brand.paper;
    Widget Function(Duration)? logo(Object? key, GlassLook l) {
      final b = key == null ? null : kit.logos['$key'];
      return b == null ? null : (t) => b(t, logoColor(l));
    }

    Size logoSize(Object? key, Size fallback) =>
        kit.logoSizes['$key'] ?? fallback;

    ReelScreen screen(Map<String, Object?> b) {
      final id = '${b['screen']}';
      return kit.screens[id] ??
          (throw FormatException('No screen "$id" in the kit'));
    }

    List<Pick> parts(Map<String, Object?> b) => [
      for (final p in (b['parts'] as List?) ?? const [])
        pick(p as Map<String, Object?>),
    ];

    final music = _music(config);
    // An end card, unless turned off (`"off": true` keeps its settings).
    final endRaw = json['end'];
    final end = endRaw is Map && endRaw['off'] != true
        ? endRaw.cast<String, Object?>()
        : null;
    // The reel's words, which every beat's own sit over.
    final reelWords = _words(json['words'], format);
    final fps = (json['fps'] as int?) ?? config.fps;

    GlassBeat glassBeat(Map<String, Object?> b) {
      final s = screen(b);
      final framing = b['framing'] as List?;
      return GlassBeat(
        '${b['word'] ?? ''}',
        screen: s.widget,
        lift: parts(b),
        liftRadius: kit.liftRadius,
        length: _num(b['length'], 5.6).s,
        look: _look(b['look']),
        // 'sweep' is what the builder first called the scan.
        sweep: b['move'] == 'sweep',
        move: GlassMove.values.firstWhere(
          (m) => m.name == b['move'],
          orElse: () => GlassMove.lift,
        ),
        zoom: _num(b['zoom'], 1),
        framing: framing == null
            ? Offset.zero
            : Offset(_num(framing[0], 0), _num(framing[1], 0)),
        scrolls: s.scrolls,
        piece: s.size,
        taps: s.taps,
        words: _over(_words(b['words'], format), reelWords),
        ground: _ground(b['ground'], brand),
        // Each part's own landing place, height, size, turn, timing, scan.
        media: _media(b['media']),
        partMoves: [
          for (final p in (b['parts'] as List?) ?? const [])
            PartMove.fromJson((p as Map).cast<String, Object?>()),
        ],
        typing: [
          if (b['type'] is String && '${b['type']}'.isNotEmpty)
            TypeText(
              // Into the field the builder chose, or the screen's first.
              where: b['typeInto'] is Map
                  ? pick((b['typeInto']! as Map).cast<String, Object?>())
                  : null,
              text: '${b['type']}',
              at: 700.ms,
              perCharacter: 60.ms,
              sound: 'tick',
            ),
        ],
      );
    }

    GlassEnd? glassEnd() => end == null
        ? null
        : _endCard(
            end,
            kit,
            format,
            logo(_endLogo(end), look),
            logoSize(_endLogo(end), const Size(340, 110)),
          );

    var reel = switch (_pack) {
      'glass' => GlassLayers(
        ground: reelGround,
        brand: brand,
        format: format,
        fps: fps,
        look: look,
        statusBar: kit.statusBar,
        hole: kit.hole,
        music: music,
        motionBlur: (json['motionBlur'] as int?) ?? 1,
        flip: json['flip'] == true,
        open: logo(_openLogo, look),
        openSize: logoSize(_openLogo, const Size(220, 220)),
        openLength: _openLength,
        openLines: _openLines,
        openReveal: _openReveal,
        openWords: json['open'] is Map
            ? _words((json['open']! as Map)['words'], format)
            : null,
        openLogoOffset: json['open'] is Map
            ? _logoAt((json['open']! as Map).cast(), format)
            : Offset.zero,
        openMedia: json['open'] is Map
            ? _media((json['open']! as Map)['media'])
            : const [],
        openLogoScale: json['open'] is Map
            ? _num((json['open']! as Map)['logoScale'], 1)
            : 1,
        openLogoZoom:
            json['open'] is Map && (json['open']! as Map)['entrance'] == 'zoom',
        beats: [for (final b in _beats) glassBeat(b)],
        end: glassEnd(),
      ).build(name),
      'kinetic' => KineticLaunch(
        brand: brand,
        format: format,
        fps: fps,
        statusBar: kit.statusBar,
        hole: kit.hole,
        music: music,
        dark: json['look'] != null && !look.isLight,
        beats: [
          for (final b in _beats)
            KineticBeat(
              '${b['line'] ?? b['word'] ?? ''}',
              // Kinetic Launch's beats are screens; a component's beat
              // keeps its line and leaves the device out.
              screen: b['screen'] == null || screen(b).isComponent
                  ? null
                  : screen(b).widget,
              lift: b['screen'] == null || screen(b).isComponent
                  ? const []
                  : parts(b),
              liftRadius: kit.liftRadius,
              length: _num(b['length'], 4.2).s,
            ),
        ],
        logo: end == null ? null : logo(_endLogo(end), GlassLook.mesh),
        logoSize: logoSize(end?['logo'] ?? 'wordmark', const Size(320, 100)),
        line: end?['line'] as String?,
        url: _url(end, kit),
      ).build(name),
      'glow' => DarkGlow(
        brand: brand,
        format: format,
        fps: fps,
        statusBar: kit.statusBar,
        hole: kit.hole,
        music: music,
        motionBlur: (json['motionBlur'] as int?) ?? 2,
        stops: [
          // Dark Glow's camera travels past screens; components sit out.
          for (final b in _beats)
            if (!screen(b).isComponent)
              GlowStop(
                screen: screen(b).widget,
                title: '${b['word'] ?? ''}',
                line: b['line'] as String?,
                lift: parts(b),
                liftRadius: kit.liftRadius,
                scrolls: screen(b).scrolls,
              ),
        ],
        logo: end == null ? null : logo(_endLogo(end), GlassLook.ink),
        logoSize: logoSize(end?['logo'] ?? 'wordmark', const Size(320, 100)),
        url: _url(end, kit),
      ).build(name),
      'story' => StoryAd(
        brand: brand,
        format: format,
        fps: fps,
        statusBar: kit.statusBar,
        hole: kit.hole,
        music: music,
        hook: [for (final l in (json['hook'] as List?) ?? const []) '$l'],
        problem: [for (final l in (json['problem'] as List?) ?? const []) '$l'],
        meet:
            logo(_openLogo ?? 'mark', GlassLook.ink) ?? (t) => const SizedBox(),
        meetSize: logoSize(_openLogo ?? 'mark', const Size(200, 200)),
        meetLine: json['meetLine'] as String?,
        beats: [for (final b in _beats) glassBeat(b)],
        proof: [for (final l in (json['proof'] as List?) ?? const []) '$l'],
        end:
            glassEnd() ??
            GlassEnd(logo: (t) => const SizedBox(), logoSize: Size.zero),
      ).build(name),
      _ => throw FormatException('Unknown pack "$_pack"'),
    };
    // How long it should run: every beat stays, every timing scales to fit
    // ("length", in seconds). Or a pace of its own ("pace").
    // Pictures over the whole reel, and a hand for its taps.
    final media = _media(json['media']), hand = _hand(json['hand']);
    if (media.isNotEmpty || hand != null) {
      reel = reel.copyWith(media: media, hand: hand);
    }
    // What it sounds like: "sound": "all" (music and effects), "effects"
    // (no music), or "silent" (no audio at all).
    final sound = json['sound'];
    if (sound == 'effects' || sound == 'silent') {
      final t = reel.soundtrack;
      reel = reel.withSoundtrack(
        Soundtrack(
          voice: sound == 'silent' ? const [] : t.voice,
          cues: sound != 'silent' && t.cues,
          cueGain: t.cueGain,
          duck: t.duck,
        ),
      );
    }
    // The intro and the end card keep the seconds they are given; the
    // beats between speed up or slow down to fit.
    final target = json['length'], pace = json['pace'];
    const steady = {'open', 'end'};
    if (target is num && target > 0) {
      final fixed = reel.withPace(1, steady: steady);
      return fixed.withPace(
        fixed.paceFor(Duration(milliseconds: (target * 1000).round())),
      );
    }
    return pace is num && pace > 0 && pace != 1
        ? reel.withPace(pace.toDouble(), steady: steady)
        : reel;
  }
}
