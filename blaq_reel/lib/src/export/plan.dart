// A film's export as the files it writes: its `export` block (or the
// defaults) turned into one ExportJob per file.
//
// - `output film`: the film as an MP4 in every shape.
// - `output clips`: each scene alone, in the first shape, with its handles
//   either side. The head handle holds the scene's first frame (a scene
//   has nothing before its own 0 s); the tail runs the scene on past its
//   end, its keys held, its app still running. No join moves it and
//   nothing morphs: the clip is the scene, for an editor to join itself.
// - `output alpha prores|webm`: the film on no ground, in the first shape.
// - `output layers …`: each layer alone, see-through, in the first shape:
//   of the whole film, or of one scene over its clip's frames.
//
// With no shape the film keeps its own frame; with no output it is the
// film alone. Files go under `app_reels/out/export/<film>/`.
import 'dart:math' as math;

import '../clock/frame_encoder.dart';
import '../doc/film.dart';
import 'job.dart';

/// The frame [film] is drawn in for [format] (its own when null).
FrameFit fitOf(FilmDoc film, ExportFormat? format) {
  if (format == null) return FrameFit.own(film.width, film.height);
  final (w, h) = format.pixels;
  return FrameFit.of(film.width, film.height, w, h);
}

/// [format]'s nudges to [film]'s scenes in a frame [fit], by each
/// scene's place in the film (a nudge naming no scene is left out).
Map<int, SceneFraming> framingOf(
  FilmDoc film,
  ExportFormat? format,
  FrameFit fit,
) => {
  if (format != null)
    for (final n in format.nudges)
      for (var i = 0; i < film.scenes.length; i++)
        if (film.scenes[i].name == n.scene &&
            !(n.x == 0 && n.y == 0 && n.scale == 1))
          i: SceneFraming.of(n, fit),
};

/// Where [film]'s export goes in the app at [root].
String exportFolder(String root, FilmDoc film) =>
    '$root/app_reels/out/export/${film.name}';

/// The jobs [film]'s export makes, in the order they run, writing under
/// [out] (the folder for this film).
///
/// [export] replaces the film's own block (the export dialog's choices).
List<ExportJob> planExport(
  FilmDoc film, {
  required String out,
  ExportDoc? export,
}) {
  final e = export ?? film.export;
  final f = e.fps == null || e.fps == film.fps
      ? film
      : (film.copy()
          ..fps = e.fps!
          ..tidy());
  final shapes = e.formats.isEmpty ? <ExportFormat?>[null] : e.formats;
  final outputs = e.outputs.isEmpty ? [ExportOutput.film()] : e.outputs;
  final name = f.name;
  final jobs = <ExportJob>[];

  Map<int, SceneFraming> framingFor(ExportFormat? s, FrameFit fit) =>
      framingOf(f, s, fit);

  String tagOf(ExportFormat? s) => s == null
      ? '${f.width}x${f.height}'
      : aspectTag(s.aspect, s.pixels.$1, s.pixels.$2);

  String shapeWords(ExportFormat? s) => s == null
      ? 'its own ${f.width}×${f.height}'
      : '${s.aspect.word}, ${s.pixels.$1}×${s.pixels.$2}';

  final first = shapes.first;
  final firstFit = fitOf(f, first);
  final handles = outputs
      .where((o) => o.kind == OutputKind.clips)
      .map((o) => o.handles)
      .firstOrNull;

  ExportJob job({
    required String id,
    required OutputKind kind,
    required String label,
    required String file,
    required ExportFormat? shape,
    required ClipFormat codec,
    int? scene,
    double? handle,
    bool seeThrough = false,
    Set<ExportLayer>? layers,
  }) {
    final fit = shape == first ? firstFit : fitOf(f, shape);
    var from = 0, to = f.frames, head = 0;
    if (scene != null) {
      final h = ((handle ?? ExportOutput.defaultHandles) * f.fps).round();
      from = f.startFrame(scene);
      to = f.endFrame(scene) + h;
      head = h;
    }
    return ExportJob(
      id: id,
      kind: kind,
      label: label,
      file: '$out/$file',
      fit: fit,
      aspect: shape?.aspect,
      fps: f.fps,
      scene: scene,
      sceneName: scene == null ? null : f.scenes[scene].name,
      from: from,
      to: to,
      head: head,
      codec: codec,
      seeThrough: seeThrough,
      layers: layers,
      framing: framingFor(shape, fit),
      quality: e.quality,
    );
  }

  final digits = math.max(2, '${f.scenes.length}'.length);
  String numbered(int i) => '${i + 1}'.padLeft(digits, '0');

  for (final o in outputs) {
    switch (o.kind) {
      case OutputKind.film:
        for (final s in shapes) {
          final tag = tagOf(s);
          jobs.add(
            job(
              id: 'film-$tag',
              kind: o.kind,
              label: 'The film, ${shapeWords(s)}',
              file: e.formats.isEmpty ? '$name.mp4' : '$name-$tag.mp4',
              shape: s,
              codec: ClipFormat.h264,
            ),
          );
        }
      case OutputKind.clips:
        final tag = tagOf(first);
        for (var i = 0; i < f.scenes.length; i++) {
          final sc = f.scenes[i].name;
          jobs.add(
            job(
              id: 'clip-${numbered(i)}-$tag',
              kind: o.kind,
              label:
                  'Scene ${i + 1} “$sc” alone, ${_secs(o.handles)} handles, '
                  '${shapeWords(first)}',
              file: 'clips/$name-${numbered(i)}-${_safe(sc)}-$tag.mp4',
              shape: first,
              codec: ClipFormat.h264,
              scene: i,
              handle: o.handles,
            ),
          );
        }
      case OutputKind.alpha:
        final tag = tagOf(first);
        final codec = clipFormatOf(o.codec);
        jobs.add(
          job(
            id: 'alpha-${o.codec.word}-$tag',
            kind: o.kind,
            label:
                'The film see-through (${o.codec.word}), ${shapeWords(first)}',
            file: '$name-$tag-alpha.${extensionOf(codec)}',
            shape: first,
            codec: codec,
            seeThrough: true,
          ),
        );
      case OutputKind.layers:
        final tag = tagOf(first);
        final codec = clipFormatOf(o.codec);
        int? scene;
        if (o.scene != null) {
          for (var i = 0; i < f.scenes.length; i++) {
            if (f.scenes[i].name == o.scene) scene = i;
          }
          // A scene the film does not have (the script warns): skipped.
          if (scene == null) continue;
        }
        final of = scene == null ? '' : '-${_safe(o.scene!)}';
        for (final l in o.layers) {
          jobs.add(
            job(
              id: 'layer${scene == null ? '' : '-${numbered(scene)}'}-${l.word}-$tag',
              kind: o.kind,
              label:
                  'Layer “${l.word}” of '
                  '${scene == null ? 'the film' : 'scene ${scene + 1} “${o.scene}”'}'
                  ' (${o.codec.word}), ${shapeWords(first)}',
              file: 'layers/$name$of-$tag-${l.word}.${extensionOf(codec)}',
              shape: first,
              codec: codec,
              scene: scene,
              handle: scene == null ? null : handles,
              seeThrough: true,
              layers: {l},
            ),
          );
        }
    }
  }
  return jobs;
}

String _secs(double s) {
  final r = (s * 1000).round() / 1000;
  return r == r.roundToDouble() ? '${r.round()} s' : '$r s';
}

String _safe(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '-');

/// The quick look at [film], as `render --draft` makes it: the whole film,
/// half its size each way, at 15 frames a second, with no motion blur and
/// the encoder's quick settings, written to `[out]/<film>.mp4`. About an
/// eighth of the pixels a second of the final, for checking how the film
/// moves, never for showing.
ExportJob draftJob(FilmDoc film, {required String out}) {
  const fps = 15;
  final f = film.fps == fps
      ? film
      : (film.copy()
          ..fps = fps
          ..tidy());
  // Even sides, as H.264 at 4:2:0 needs.
  int half(int px) => (px / 2 / 2).round() * 2;
  final w = half(f.width), h = half(f.height);
  return ExportJob(
    id: 'draft',
    kind: OutputKind.film,
    label: 'A draft of the film, ${w}x$h at $fps fps',
    file: '$out/${f.name}.mp4',
    fit: FrameFit.of(f.width, f.height, w, h),
    fps: fps,
    from: 0,
    to: f.frames,
    codec: ClipFormat.h264,
    quality: ExportQuality.draft,
  );
}
