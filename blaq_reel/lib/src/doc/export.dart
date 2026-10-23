// What a film is exported as (step 6's slot): its frames (the four
// shapes, each with a nudge of framing per scene), what comes out (the
// film, a clip per scene with handles, see-through renders, the layers
// apart) and the quality and rate. Read, written, kept in the JSON and
// shown in the editor; a render does not read it yet.
//
//   export
//     quality draft
//     fps 60
//     format 9:16
//     format 16:9
//       scene "say-it" x 0 y -40 scale 90%
//     output film
//     output clips handles 1.5s
//     output alpha prores
//     output layers ground phone app text as webm scene "say-it"
//
// The render reads it (lib/src/export/plan.dart turns it into the files a
// run writes). Pure Dart, so the render's command line and the language
// server can read it.

/// A frame's shape.
enum ExportAspect {
  /// 9:16, 1080×1920: Shorts, Reels, TikTok.
  tall('9:16', 1080, 1920, 'Tall: Shorts, Reels, TikTok'),

  /// 16:9, 1920×1080: YouTube and the website.
  wide('16:9', 1920, 1080, 'Wide: YouTube and the website'),

  /// 1:1, 1080×1080.
  square('1:1', 1080, 1080, 'Square'),

  /// 4:5, 1080×1350: the Instagram and Facebook feed.
  feed('4:5', 1080, 1350, 'Feed: Instagram and Facebook');

  const ExportAspect(this.word, this.width, this.height, this.about);

  /// How the script writes it.
  final String word;

  /// Its frame when the script names no size, in pixels.
  final int width, height;

  /// What it is for.
  final String about;

  /// The shape written [w], or null.
  static ExportAspect? tryParse(String? w) {
    for (final a in values) {
      if (a.word == w) return a;
    }
    return null;
  }
}

/// A nudge of one scene's framing in one shape: moved [x] and [y] points
/// (in that frame's points: half its pixels) and sized by [scale].
class FrameNudge {
  /// A nudge of scene [scene].
  FrameNudge(this.scene, {this.x = 0, this.y = 0, this.scale = 1});

  /// The scene's name.
  String scene;

  /// How far it moves, right and down, in points.
  double x, y;

  /// How much it grows, as a factor.
  double scale;

  /// The nudge as a file holds it.
  Map<String, Object?> toJson() => {
    'scene': scene,
    if (x != 0) 'x': _num(x),
    if (y != 0) 'y': _num(y),
    if (scale != 1) 'scale': _num(scale),
  };

  /// Reads [toJson]'s form.
  factory FrameNudge.fromJson(Map<String, Object?> j) => FrameNudge(
    j['scene']! as String,
    x: _d(j['x']),
    y: _d(j['y']),
    scale: _d(j['scale'], 1),
  );
}

/// One shape the film is exported in: [aspect], at [size] pixels (its own
/// when null), with [nudges] to its scenes' framing.
class ExportFormat {
  /// A shape.
  ExportFormat(this.aspect, {this.size, List<FrameNudge>? nudges})
    : nudges = nudges ?? [];

  /// The shape.
  ExportAspect aspect;

  /// The frame in pixels, when not [aspect]'s own.
  (int, int)? size;

  /// Nudges to scenes' framing in this shape, a scene at most once.
  final List<FrameNudge> nudges;

  /// The frame, in pixels.
  (int, int) get pixels => size ?? (aspect.width, aspect.height);

  /// The format as a file holds it.
  Map<String, Object?> toJson() => {
    'aspect': aspect.word,
    if (size != null) 'size': [size!.$1, size!.$2],
    if (nudges.isNotEmpty) 'nudges': [for (final n in nudges) n.toJson()],
  };

  /// Reads [toJson]'s form.
  factory ExportFormat.fromJson(Map<String, Object?> j) {
    final size = (j['size'] as List?)?.cast<num>();
    return ExportFormat(
      ExportAspect.tryParse(j['aspect'] as String?)!,
      size: size == null ? null : (size[0].toInt(), size[1].toInt()),
      nudges: [
        for (final n in j['nudges'] as List? ?? const [])
          FrameNudge.fromJson((n! as Map).cast<String, Object?>()),
      ],
    );
  }
}

/// How a see-through render is encoded.
enum AlphaCodec {
  /// Apple ProRes 4444, in a `.mov`.
  prores('prores', 'ProRes 4444 in a .mov, for editing software'),

  /// VP9 with alpha, in a `.webm`.
  webm('webm', 'VP9 with alpha in a .webm, for the web');

  const AlphaCodec(this.word, this.about);

  /// How the script writes it.
  final String word;

  /// What it is.
  final String about;

  /// The codec written [w], or null.
  static AlphaCodec? tryParse(String? w) {
    for (final c in values) {
      if (c.word == w) return c;
    }
    return null;
  }
}

/// A layer of the frame rendered on its own.
enum ExportLayer {
  /// The ground (the background).
  ground('ground', 'The ground behind everything: the background'),

  /// The 3D phone, its body and glass.
  phone('phone', 'The 3D phone, its body and its glass'),

  /// The app's screens and the parts lifted off them.
  app('app', 'The app\'s screens and the parts lifted off them'),

  /// Words over the frame: titles and text.
  text('text', 'Words over the frame: titles and text');

  const ExportLayer(this.word, this.about);

  /// How the script writes it.
  final String word;

  /// What it is.
  final String about;

  /// The layer written [w], or null.
  static ExportLayer? tryParse(String? w) {
    for (final l in values) {
      if (l.word == w) return l;
    }
    return null;
  }
}

/// What kind of output.
enum OutputKind {
  /// The whole film, as an MP4.
  film('film', 'The whole film, as an MP4'),

  /// A clip per scene, with handles either side.
  clips('clips', 'A clip per scene, each with handles either side'),

  /// The film see-through, on no ground.
  alpha('alpha', 'The film see-through, on no ground'),

  /// The frame's layers, each rendered on its own, see-through.
  layers('layers', 'The frame\'s layers, each on its own, see-through');

  const OutputKind(this.word, this.about);

  /// How the script writes it, after `output`.
  final String word;

  /// What it is.
  final String about;
}

/// One thing an export makes.
class ExportOutput {
  /// The whole film, as an MP4.
  ExportOutput.film()
    : kind = OutputKind.film,
      handles = defaultHandles,
      codec = AlphaCodec.prores,
      layers = const [],
      scene = null;

  /// A clip per scene, with [handles] seconds either side.
  ExportOutput.clips({this.handles = defaultHandles})
    : kind = OutputKind.clips,
      codec = AlphaCodec.prores,
      layers = const [],
      scene = null;

  /// The film see-through, encoded as [codec].
  ExportOutput.alpha(this.codec)
    : kind = OutputKind.alpha,
      handles = defaultHandles,
      layers = const [],
      scene = null;

  /// [layers], each on its own, see-through, encoded as [codec]: of the
  /// whole film, or of [scene] alone (that scene's clip: its frames and
  /// handles).
  ExportOutput.layers(this.layers, {this.codec = AlphaCodec.prores, this.scene})
    : kind = OutputKind.layers,
      handles = defaultHandles;

  /// A scene clip's handles when the script names none, in seconds.
  static const defaultHandles = 1.0;

  /// What it is.
  final OutputKind kind;

  /// For clips: the seconds of film kept either side of each scene.
  final double handles;

  /// For a see-through render or layers: how it is encoded.
  final AlphaCodec codec;

  /// For layers: which, in the order written.
  final List<ExportLayer> layers;

  /// For layers: the scene they are of, by name; null is the whole film.
  final String? scene;

  /// The output as a file holds it.
  Map<String, Object?> toJson() => {
    'kind': kind.word,
    if (kind == OutputKind.clips && handles != defaultHandles)
      'handles': _num(handles),
    if (kind == OutputKind.alpha ||
        (kind == OutputKind.layers && codec != AlphaCodec.prores))
      'codec': codec.word,
    if (kind == OutputKind.layers) 'layers': [for (final l in layers) l.word],
    if (kind == OutputKind.layers) 'scene': ?scene,
  };

  /// Reads [toJson]'s form.
  factory ExportOutput.fromJson(Map<String, Object?> j) {
    final codec = AlphaCodec.tryParse(j['codec'] as String?);
    return switch (j['kind']) {
      'film' => ExportOutput.film(),
      'clips' => ExportOutput.clips(handles: _d(j['handles'], defaultHandles)),
      'alpha' => ExportOutput.alpha(codec ?? AlphaCodec.prores),
      'layers' => ExportOutput.layers(
        [
          for (final w in j['layers'] as List? ?? const [])
            ExportLayer.tryParse(w as String?)!,
        ],
        codec: codec ?? AlphaCodec.prores,
        scene: j['scene'] as String?,
      ),
      final k => throw FormatException('Unknown export output “$k”'),
    };
  }
}

/// How good an export is.
enum ExportQuality {
  /// Quick to make, for a look.
  draft('draft', 'Quick to make, for a look'),

  /// The finished film.
  full('final', 'The finished film');

  const ExportQuality(this.word, this.about);

  /// How the script writes it.
  final String word;

  /// What it is.
  final String about;

  /// The quality written [w] (final when left out).
  static ExportQuality parse(String? w) =>
      values.firstWhere((q) => q.word == w, orElse: () => full);
}

/// A film's export: [quality], [fps] (the film's when null), the
/// [formats] it is made in (the film's own frame when none) and the
/// [outputs] it makes (the film alone when none).
class ExportDoc {
  /// An export, its defaults when left out.
  ExportDoc({
    this.quality = ExportQuality.full,
    this.fps,
    this.motionBlur,
    List<ExportFormat>? formats,
    List<ExportOutput>? outputs,
  }) : formats = formats ?? [],
       outputs = outputs ?? [];

  /// Real motion blur in the final render, or null for none.
  MotionBlur? motionBlur;

  /// How good.
  ExportQuality quality;

  /// Frames per second, when not the film's.
  int? fps;

  /// The shapes it is made in, each once, in order.
  final List<ExportFormat> formats;

  /// What it makes, in order.
  final List<ExportOutput> outputs;

  /// Whether everything is at its default (no `export` block is written).
  bool get isEmpty =>
      quality == ExportQuality.full &&
      fps == null &&
      motionBlur == null &&
      formats.isEmpty &&
      outputs.isEmpty;

  /// The export as a film file holds it.
  Map<String, Object?> toJson() => {
    if (quality != ExportQuality.full) 'quality': quality.word,
    'fps': ?fps,
    if (motionBlur != null) 'motionBlur': motionBlur!.toJson(),
    if (formats.isNotEmpty) 'formats': [for (final f in formats) f.toJson()],
    if (outputs.isNotEmpty) 'outputs': [for (final o in outputs) o.toJson()],
  };

  /// Reads [toJson]'s form; null reads as the defaults.
  factory ExportDoc.fromJson(Map<String, Object?>? j) => j == null
      ? ExportDoc()
      : ExportDoc(
          quality: ExportQuality.parse(j['quality'] as String?),
          fps: (j['fps'] as num?)?.toInt(),
          motionBlur: MotionBlur.fromJson(j['motionBlur']),
          formats: [
            for (final f in j['formats'] as List? ?? const [])
              ExportFormat.fromJson((f! as Map).cast<String, Object?>()),
          ],
          outputs: [
            for (final o in j['outputs'] as List? ?? const [])
              ExportOutput.fromJson((o! as Map).cast<String, Object?>()),
          ],
        );
}

/// Real motion blur: each frame of a final render is drawn across the
/// moment a camera's shutter is open, [shutter] degrees of the frame (180°,
/// half the frame's time, as film cameras shoot), at least [samples] times
/// and, where things move fast, as often as keeps them within a few pixels
/// of one drawing to the next (64 at most), and the drawings are averaged
/// by the time each stands for. Everything that moves smears by exactly as
/// far as it moved, the 3D phone and the app's own motion too; a fast fall
/// smears and does not step. A draft has none.
class MotionBlur {
  /// Motion blur.
  const MotionBlur({this.shutter = 180, this.samples = 8});

  /// The shutter, in degrees of a frame: 0 to 360.
  final double shutter;

  /// How many drawings a frame is made of: 2 to 32.
  final int samples;

  /// Where each drawing falls, in frames from the frame's own moment:
  /// evenly across the open shutter, centred on it.
  List<double> get offsets => [
    for (var k = 0; k < samples; k++)
      ((k + 0.5) / samples - 0.5) * shutter.clamp(0, 360) / 360,
  ];

  /// As a scene file holds it.
  Map<String, Object?> toJson() => {
    if (shutter != 180) 'shutter': _num(shutter),
    if (samples != 8) 'samples': samples,
  };

  /// Reads [toJson]'s form; null for null.
  static MotionBlur? fromJson(Object? j) => j is! Map
      ? null
      : MotionBlur(
          shutter: (j['shutter'] as num?)?.toDouble() ?? 180,
          samples: (j['samples'] as num?)?.toInt() ?? 8,
        );
}

double _d(Object? v, [double fallback = 0]) =>
    v == null ? fallback : (v as num).toDouble();

num _num(double v) {
  final r = (v * 1e6).round() / 1e6;
  return r == r.roundToDouble() ? r.round() : r;
}
