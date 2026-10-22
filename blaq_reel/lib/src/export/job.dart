// One file an export writes, as a launch of the render needs it: which
// frames of the film (or of one scene alone), in which frame, with which
// layers drawn, encoded how. Pure Dart (no Flutter), so the command line
// can read a plan and run it: the app plans (lib/src/export/plan.dart),
// the queue (queue.dart) launches one render per job, one at a time.
import 'dart:math' as math;

import '../clock/frame_encoder.dart';
import '../doc/export.dart';

/// Where an export's frame sits against the film's: its pixels, the
/// stage's points it is laid out in, and the pixels to a point.
///
/// The film is laid out at half its pixels (a 1080×1920 film is a
/// 540×960 stage). Another shape keeps that layout and grows the stage
/// around it until the shape is filled, so everything the film's frame
/// holds is still in the new one and nothing is cut: a 16:9 frame of a
/// 9:16 film is the same 960 points tall, 1,707 wide, drawn at 1.125
/// pixels a point. The camera's field of view is vertical, so a stage
/// taller than the film's would draw the 3D larger; [fovScale] widens the
/// field of view to keep it the film's size.
class FrameFit {
  /// A frame of [width]×[height] pixels: a stage of [points] at [ratio].
  const FrameFit({
    required this.width,
    required this.height,
    required this.pointsWidth,
    required this.pointsHeight,
    required this.ratio,
    required this.fovScale,
  });

  /// The film's own frame, as a render has always drawn it.
  factory FrameFit.own(int filmWidth, int filmHeight) => FrameFit(
    width: filmWidth,
    height: filmHeight,
    pointsWidth: filmWidth / 2,
    pointsHeight: filmHeight / 2,
    ratio: 2,
    fovScale: 1,
  );

  /// A [width]×[height] frame of a [filmWidth]×[filmHeight] film: the
  /// film's stage contained in it, at the scale that fills it.
  factory FrameFit.of(int filmWidth, int filmHeight, int width, int height) {
    if (width == filmWidth && height == filmHeight) {
      return FrameFit.own(filmWidth, filmHeight);
    }
    final dw = filmWidth / 2, dh = filmHeight / 2;
    final ratio = math.min(width / dw, height / dh);
    // A hair less than the exact points where needed, so the capture
    // (which rounds its pixels up) is exactly the frame and has no edge
    // of half-covered pixels.
    double fit(int px) {
      var p = px / ratio;
      while ((p * ratio).ceil() > px) {
        p -= p * 1e-12;
      }
      return p;
    }

    final h = fit(height);
    return FrameFit(
      width: width,
      height: height,
      pointsWidth: fit(width),
      pointsHeight: h,
      ratio: ratio,
      fovScale: h / dh,
    );
  }

  /// The frame, in pixels.
  final int width, height;

  /// The stage, in points.
  final double pointsWidth, pointsHeight;

  /// Pixels to a point.
  final double ratio;

  /// How much wider the camera's field of view is drawn (its tangent),
  /// so the 3D keeps the film's size in a stage taller than the film's.
  final double fovScale;

  /// A nudge's distance, given in the frame's points (half its pixels, as
  /// the script writes them), in the stage's points.
  double nudge(double framePoints) => framePoints * 2 / ratio;

  /// The fit as a job file holds it.
  Map<String, Object?> toJson() => {
    'size': [width, height],
    'points': [pointsWidth, pointsHeight],
    'ratio': ratio,
    'fovScale': fovScale,
  };

  /// Reads [toJson]'s form.
  factory FrameFit.fromJson(Map<String, Object?> j) {
    final size = (j['size']! as List).cast<num>();
    final points = (j['points']! as List).cast<num>();
    return FrameFit(
      width: size[0].toInt(),
      height: size[1].toInt(),
      pointsWidth: points[0].toDouble(),
      pointsHeight: points[1].toDouble(),
      ratio: (j['ratio']! as num).toDouble(),
      fovScale: (j['fovScale'] as num? ?? 1).toDouble(),
    );
  }
}

/// How one scene's picture is moved in a frame: [dx] and [dy] stage
/// points, then sized by [scale] about the frame's centre (a format's
/// nudge, in the stage's points).
class SceneFraming {
  /// A scene's framing.
  const SceneFraming({this.dx = 0, this.dy = 0, this.scale = 1});

  /// The nudge [n] in a frame [fit].
  factory SceneFraming.of(FrameNudge n, FrameFit fit) =>
      SceneFraming(dx: fit.nudge(n.x), dy: fit.nudge(n.y), scale: n.scale);

  /// How far, right and down, in stage points.
  final double dx, dy;

  /// How much larger.
  final double scale;

  /// Whether it leaves the picture as it is.
  bool get isNone => dx == 0 && dy == 0 && scale == 1;

  /// The framing as a job file holds it.
  Map<String, Object?> toJson() => {'dx': dx, 'dy': dy, 'scale': scale};

  /// Reads [toJson]'s form.
  factory SceneFraming.fromJson(Map<String, Object?> j) => SceneFraming(
    dx: (j['dx'] as num? ?? 0).toDouble(),
    dy: (j['dy'] as num? ?? 0).toDouble(),
    scale: (j['scale'] as num? ?? 1).toDouble(),
  );
}

/// One file an export writes.
class ExportJob {
  /// A job.
  const ExportJob({
    required this.id,
    required this.kind,
    required this.label,
    required this.file,
    required this.fit,
    required this.fps,
    required this.from,
    required this.to,
    required this.codec,
    this.aspect,
    this.scene,
    this.sceneName,
    this.head = 0,
    this.seeThrough = false,
    this.layers,
    this.framing = const {},
    this.quality = ExportQuality.full,
  });

  /// Its id in the plan: what `--only` and the dialog name it by.
  final String id;

  /// What output it is part of.
  final OutputKind kind;

  /// What it is, in words.
  final String label;

  /// Where it is written (a path from the app's folder, or absolute).
  final String file;

  /// Its frame.
  final FrameFit fit;

  /// Its shape, or null for the film's own frame.
  final ExportAspect? aspect;

  /// Frames per second.
  final int fps;

  /// The scene drawn alone (a clip, or one scene's layers); null draws
  /// the film.
  final int? scene;

  /// That scene's name.
  final String? sceneName;

  /// The film's frames drawn: from [from] up to, not including, [to]. A
  /// scene's clip runs on past the film's end of it by its handle.
  final int from, to;

  /// How many times the first frame is shown before [from] is drawn: a
  /// clip's handle at its head, the scene held on its first frame.
  final int head;

  /// How it is encoded.
  final ClipFormat codec;

  /// Drawn on no ground, read with straight alpha.
  final bool seeThrough;

  /// The layers drawn; null draws them all.
  final Set<ExportLayer>? layers;

  /// Each scene's framing in this frame, by the scene's place in the film.
  final Map<int, SceneFraming> framing;

  /// How good.
  final ExportQuality quality;

  /// The same job, writing [to] instead.
  ExportJob writingTo(String to) =>
      ExportJob.fromJson({...toJson(), 'file': to});

  /// How many frames it writes.
  int get frames => head + to - from;

  /// How long it runs, in seconds.
  double get seconds => frames / fps;

  /// libx264's preset for its quality.
  String get preset => quality == ExportQuality.draft ? 'veryfast' : 'medium';

  /// libx264's quality for its quality (lower is better).
  int get crf => quality == ExportQuality.draft ? 23 : 18;

  /// The job as a file holds it, for the launch that renders it.
  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.word,
    'label': label,
    'file': file,
    'fit': fit.toJson(),
    'aspect': ?aspect?.word,
    'fps': fps,
    'scene': ?scene,
    'sceneName': ?sceneName,
    'from': from,
    'to': to,
    'head': head,
    'codec': codec.name,
    'seeThrough': seeThrough,
    if (layers != null) 'layers': [for (final l in layers!) l.word],
    if (framing.isNotEmpty)
      'framing': {
        for (final e in framing.entries) '${e.key}': e.value.toJson(),
      },
    'quality': quality.word,
  };

  /// Reads [toJson]'s form.
  factory ExportJob.fromJson(Map<String, Object?> j) => ExportJob(
    id: j['id']! as String,
    kind: OutputKind.values.firstWhere((k) => k.word == j['kind']),
    label: j['label']! as String,
    file: j['file']! as String,
    fit: FrameFit.fromJson((j['fit']! as Map).cast<String, Object?>()),
    aspect: ExportAspect.tryParse(j['aspect'] as String?),
    fps: (j['fps']! as num).toInt(),
    scene: (j['scene'] as num?)?.toInt(),
    sceneName: j['sceneName'] as String?,
    from: (j['from']! as num).toInt(),
    to: (j['to']! as num).toInt(),
    head: (j['head'] as num? ?? 0).toInt(),
    codec: ClipFormat.values.byName(j['codec']! as String),
    seeThrough: j['seeThrough'] == true,
    layers: j['layers'] == null
        ? null
        : {
            for (final w in j['layers']! as List)
              ExportLayer.tryParse(w as String?)!,
          },
    framing: {
      for (final e
          in ((j['framing'] as Map?) ?? const {})
              .cast<String, Object?>()
              .entries)
        int.parse(e.key): SceneFraming.fromJson(
          (e.value! as Map).cast<String, Object?>(),
        ),
    },
    quality: ExportQuality.parse(j['quality'] as String?),
  );
}

/// A file name's tag for [aspect] (`9x16`), or the film's own size.
String aspectTag(ExportAspect? aspect, int width, int height) =>
    aspect == null ? '${width}x$height' : aspect.word.replaceAll(':', 'x');

/// A file's extension for [codec].
String extensionOf(ClipFormat codec) => switch (codec) {
  ClipFormat.h264 => 'mp4',
  ClipFormat.proRes4444 => 'mov',
  ClipFormat.vp9Alpha => 'webm',
};

/// The encoder for a see-through [codec].
ClipFormat clipFormatOf(AlphaCodec codec) => switch (codec) {
  AlphaCodec.prores => ClipFormat.proRes4444,
  AlphaCodec.webm => ClipFormat.vp9Alpha,
};
