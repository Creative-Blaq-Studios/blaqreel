import 'dart:convert';
import 'dart:io';

import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show debugPrintSynchronously;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'backdrop.dart';
import 'format.dart';
import 'packs/brand.dart';
import 'reel.dart';
import 'render.dart';
import 'camera.dart';
import 'check_run.dart';
import 'clips/clip.dart' show ClipError;
import 'hero/clip.dart' show HeroClipError;
import 'deliver.dart';
import 'layer.dart';
import 'loudness.dart';
import 'narration/deliver.dart';
import 'narration/model.dart';
import 'narration/variant_files.dart';
import 'narration/variants.dart';
import 'reel_locale.dart';
import 'scene.dart';
import 'spec.dart';
import 'stage.dart';
import 'time.dart';

/// The frame rate of a draft unless a render says otherwise.
const draftFps = 15;

/// Builds a reel for a format: the same scenes laid out for each frame.
typedef ReelBuilder = Reel Function(Format format);

/// The whole of an app's `app_reels/render_test.dart`:
///
/// ```dart
/// void main() => blaqReelMain(
///   config: ReelConfig.load('app_reels/reel.yaml'),
///   host: host,
///   reels: {'promo': (format) => promo(config, format)},
/// );
/// ```
///
/// The `blaq_reel` CLI picks what runs with dart-defines:
/// `BLAQ_REEL_TASK` (`video`, `stills`, `check`, `preview`, `describe`),
/// `BLAQ_REEL_NAME`, `BLAQ_REEL_FORMATS` (comma-separated, or `all`),
/// `BLAQ_REEL_AT` (seconds, comma-separated), `BLAQ_REEL_FPS`,
/// `BLAQ_REEL_AUDIO` (`off` for none), `BLAQ_REEL_4K` (`true` for 2160p
/// finals), `BLAQ_REEL_HALF` (`true` for half-size quick renders),
/// `BLAQ_REEL_DRAFT` (`true` for a draft: half size, 15 fps unless
/// `BLAQ_REEL_FPS` says, the quickest encoder, into `<out>/drafts/`),
/// `BLAQ_REEL_LOUDNESS` (LUFS, or `social`). A video also makes what sits
/// beside it: `BLAQ_REEL_CHAPTERS` and `BLAQ_REEL_THUMBNAIL` (`off` for
/// none), `BLAQ_REEL_LOOP` (`4.5-9.2`, or `off`; the spec's `loop` when
/// empty), `BLAQ_REEL_LOOP_WIDTH` and `BLAQ_REEL_LOOP_FPS`. Run by hand with
/// no task, it registers a video and a stills test per reel, to pick with
/// `--plain-name`.
void blaqReelMain({
  required ReelConfig config,
  required ReelHost host,
  required Map<String, ReelBuilder> reels,
  ReelKit? kit,
  String specs = 'app_reels/specs',
}) {
  final inDart = reels;
  // Reels the studio's builder wrote, as data, beside the ones in Dart.
  if (kit != null) {
    reels = {
      ...reels,
      for (final MapEntry(:key, :value) in ReelSpec.all(specs).entries)
        key: (format) =>
            value.build(name: key, kit: kit, config: config, format: format),
    };
  }
  const task = String.fromEnvironment('BLAQ_REEL_TASK');
  const name = String.fromEnvironment('BLAQ_REEL_NAME');
  // A reel's languages and hooks (`promo.fr`, `promo.hook2`), when named.
  if (kit != null) {
    reels = {
      ...reels,
      for (final n in name.split(','))
        if (!reels.containsKey(n))
          if (ReelSpec.variant(specs, n) case final spec?)
            n: (format) =>
                spec.build(name: n, kit: kit, config: config, format: format),
    };
  }
  // Each reel's screens in its own language (see `localizedHost`).
  ReelHost hostOf(String reel) =>
      localizedHost(host, reelLanguageOf(specs, reel));
  const formats = String.fromEnvironment('BLAQ_REEL_FORMATS');
  const at = String.fromEnvironment('BLAQ_REEL_AT');
  const fps = int.fromEnvironment('BLAQ_REEL_FPS');
  const audio = String.fromEnvironment('BLAQ_REEL_AUDIO');
  // A quick final: preview quality (a fast encode), for a look before the
  // real one.
  const quick = bool.fromEnvironment('BLAQ_REEL_QUICK');
  // Quick renders and previews at half size, for speed. Without it they are
  // full size: half size was fast but soft.
  const half = bool.fromEnvironment('BLAQ_REEL_HALF');
  // Finals at twice the size each way: 3840×2160 for wide.
  const fourK = bool.fromEnvironment('BLAQ_REEL_4K');
  // A draft to look at while the reel is being made: small, slow-moving and
  // quickly encoded. Never a final.
  const draft = bool.fromEnvironment('BLAQ_REEL_DRAFT');
  // The master level of this render, over the reel's and reel.yaml's.
  const loudnessDefine = String.fromEnvironment('BLAQ_REEL_LOUDNESS');
  final loudness = loudnessDefine.isEmpty
      ? null
      : parseLoudness(loudnessDefine);
  // What sits beside a final: chapters, a poster image, a loop.
  final deliver = DeliverOptions.fromDefines(
    chapters: const String.fromEnvironment('BLAQ_REEL_CHAPTERS'),
    thumbnail: const String.fromEnvironment('BLAQ_REEL_THUMBNAIL'),
    loop: const String.fromEnvironment('BLAQ_REEL_LOOP'),
    loopWidth: const int.fromEnvironment('BLAQ_REEL_LOOP_WIDTH'),
    loopFps: const int.fromEnvironment('BLAQ_REEL_LOOP_FPS'),
  );
  // One scene of the reel, by name: the studio's look at the opening or end.
  const scene = String.fromEnvironment('BLAQ_REEL_SCENE');
  // A stretch of the video (seconds), a file to write it to, and a smaller
  // size and folder for stills: the studio's real frames and line previews.
  const from = String.fromEnvironment('BLAQ_REEL_FROM');
  const to = String.fromEnvironment('BLAQ_REEL_TO');
  const outPath = String.fromEnvironment('BLAQ_REEL_PATH');
  const stillScale = String.fromEnvironment('BLAQ_REEL_SCALE');
  const stillDir = String.fromEnvironment('BLAQ_REEL_DIR');
  const stillMarks = bool.fromEnvironment('BLAQ_REEL_MARKS');
  const long = Timeout(Duration(minutes: 60));

  if (task == 'serve') {
    // The studio's renderer: compiled once, rendering job after job.
    testWidgets('serve', (tester) async {
      await _serve(
        tester,
        config: config,
        host: host,
        specs: specs,
        kit: kit,
        reels: () => {
          ...inDart,
          if (kit != null)
            for (final MapEntry(:key, :value) in ReelSpec.all(specs).entries)
              key: (format) => value.build(
                name: key,
                kit: kit,
                config: config,
                format: format,
              ),
        },
      );
    }, timeout: Timeout.none);
    return;
  }

  if (task == 'catalogue') {
    if (kit == null) throw StateError('The catalogue needs a ReelKit.');
    testWidgets('catalogue', (tester) async {
      await _catalogue(tester, host, kit, config);
    }, timeout: long);
    return;
  }

  final chosen = name.isEmpty || name == 'all'
      ? reels.keys.toList()
      : name.split(',');
  for (final n in chosen) {
    if (!reels.containsKey(n)) {
      throw ArgumentError.value(n, 'BLAQ_REEL_NAME', 'no such reel');
    }
  }
  final List<Format> wanted = switch (formats) {
    '' => [config.format],
    'all' => Format.all,
    _ => [for (final f in formats.split(',')) Format.named(f.trim())],
  };
  final times = at.isEmpty
      ? const [0.5]
      : [for (final s in at.split(',')) double.parse(s.trim())];

  // `promo-wide.mp4`; a variant's `promo-wide-hook2.fr.mp4` (ReelVariant).
  String file(String reel, Format f, String ext, {String suffix = ''}) =>
      '${config.out}/${ReelVariant.parse(reel).stem(format: f == config.format ? null : f.name, fourK: suffix == '-4k')}.$ext';

  ReelRenderer renderer(WidgetTester tester, Reel reel) => ReelRenderer(
    tester,
    reel,
    host: hostOf(reel.name),
    fps: fps != 0 ? fps : (draft ? draftFps : null),
    ffmpeg: config.ffmpeg,
    sfxDir: config.sound,
    loudness: loudness,
    defaultLoudness: config.loudness,
  );

  for (final n in chosen) {
    for (final f in wanted) {
      final label = '$n ${f.name}';
      if (task.isEmpty || task == 'video') {
        testWidgets('$label video', (tester) async {
          final r = renderer(tester, reels[n]!(f));
          await r.mount();
          final video = draft
              ? '${config.out}/drafts/${ReelVariant.parse(n).stem(format: f == config.format ? null : f.name)}.mp4'
              : quick || half
              ? file(n, f, 'mp4')
              : file(n, f, 'mp4', suffix: fourK ? '-4k' : '');
          if (draft) {
            await r.draft(video, audio: audio != 'off');
          } else if (quick || half) {
            await r.preview(video, half: half, captions: true);
          } else {
            await r.video(video, audio: audio != 'off', fourK: fourK);
          }
          await r.close();
          // A draft is only to look at: no chapters, poster or loops.
          if (draft) return;
          await deliverBeside(
            tester,
            video,
            reel: () => reels[n]!(f),
            host: hostOf(n),
            config: config,
            options: deliver,
            spec: _specJson(specs, n),
            poster: _poster(kit, config, specs, n, f),
          );
        }, timeout: long);
      }
      if (task.isEmpty || task == 'stills') {
        testWidgets('$label stills', (tester) async {
          final r = renderer(tester, reels[n]!(f));
          await r.mount();
          for (final s in times) {
            final stem = ReelVariant.parse(
              n,
            ).stem(format: f == config.format ? null : f.name);
            await r.still(
              s.s,
              '${stillDir.isEmpty ? '${config.out}/stills' : stillDir}/$stem-${s}s.png',
              scale: double.tryParse(stillScale) ?? 1,
              marks: stillMarks,
            );
          }
          await r.close();
        }, timeout: long);
      }
      if (task == 'check') {
        testWidgets('$label check', (tester) async {
          final r = renderer(tester, reels[n]!(f));
          await r.mount();
          final watch = Stopwatch()..start();
          final stem = ReelVariant.parse(n).stem(format: f.name);
          final dir = '${config.out}/check/$stem';
          final report = await runCheck(tester, r, dir: dir, format: f.name);
          _writeJson('$dir/report.json', report.toJson());
          final problems = report.problems.length;
          debugPrintSynchronously(
            'blaq_reel: check $stem → $dir  ${report.stills.length} stills in '
            '${watch.elapsed.inSeconds} s, '
            '${problems == 0 ? 'no problems' : '$problems problems'}',
          );
          await r.close();
        }, timeout: long);
      }
      if (task == 'preview') {
        testWidgets('$label preview', (tester) async {
          final reel = reels[n]!(f);
          final r = renderer(tester, reel);
          await r.mount();
          final dir = '${config.out}/studio';
          final range = from.isNotEmpty || to.isNotEmpty;
          await r.preview(
            outPath.isNotEmpty ? outPath : '$dir/$n-${f.name}.mp4',
            scene: scene.isEmpty ? null : scene,
            from: from.isEmpty ? null : double.parse(from).s,
            to: to.isEmpty ? null : double.parse(to).s,
            half: half,
          );
          await r.close();
          // A stretch is a look at one line, not the reel's preview.
          if (range || outPath.isNotEmpty) return;
          _writeJson('$dir/$n-${f.name}.json', {
            ...describeReel(reel, fps: r.fps),
            'video': '$n-${f.name}.mp4',
            'rendered': DateTime.now().toIso8601String(),
          });
        }, timeout: long);
      }
      if (task == 'map') {
        testWidgets('$label map', (tester) async {
          await _map(tester, renderer, reels[n]!(f), '${config.out}/map/$n');
        }, timeout: long);
      }
      if (task == 'describe') {
        test('$label describe', () {
          // Apart from the previews' own JSON, which names a video.
          final file = '${config.out}/studio/describe/$n-${f.name}.json';
          try {
            _writeJson(file, describeReel(reels[n]!(f)));
          } on Object catch (e) {
            // Reading every reel must not fail because one needs a clip that
            // is not rendered yet in this format: say so in its entry, and
            // go on. A reel named on its own still fails.
            if (name.isNotEmpty || (e is! HeroClipError && e is! ClipError)) {
              rethrow;
            }
            _writeJson(file, {'name': n, 'format': f.name, 'error': '$e'});
          }
        });
      }
    }
  }
}

/// Renders the jobs the studio leaves in `<out>/studio/jobs/` one after
/// another, in this one compiled test, so only the first pays for building
/// the app: `<id>.job` holds `{"task": "preview" | "video" | "stills",
/// "name", "formats": [...], "quick", "audio", "at": [...], "fps"}` and,
/// optionally, `"half"` (quick renders at half size), `"fourK"` (finals at
/// 2160p), `"loudness"` (LUFS, or `"social"`) and, for a video, what sits
/// beside it (`DeliverOptions.toJob`).
/// Answers each with `<id>.done` (its exit code) and the line
/// `blaq_reel: job <id> done <code>`. Stops when the studio stops touching
/// `alive`, or after a few dozen jobs, for a fresh start.
Future<void> _serve(
  WidgetTester tester, {
  required ReelConfig config,
  required ReelHost host,
  required String specs,
  required ReelKit? kit,
  required Map<String, ReelBuilder> Function() reels,
}) async {
  // The studio's folder for this renderer (renders or frames), and how many
  // jobs it serves before a fresh one takes over.
  const jobs = String.fromEnvironment('BLAQ_REEL_JOBS');
  const serves = int.fromEnvironment('BLAQ_REEL_SERVES', defaultValue: 40);
  final dir = Directory(jobs.isEmpty ? '${config.out}/studio/jobs' : jobs)
    ..createSync(recursive: true);
  // The studio that started this renderer names its own heartbeat file.
  const name = String.fromEnvironment('BLAQ_REEL_ALIVE', defaultValue: 'alive');
  final alive = File('${dir.path}/$name');
  debugPrintSynchronously('blaq_reel: serving');
  for (var served = 0; served < serves;) {
    final next = await tester.runAsync(() async {
      final jobs =
          dir
              .listSync()
              .whereType<File>()
              .where((f) => f.path.endsWith('.job'))
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path));
      if (jobs.isNotEmpty) return jobs.first;
      await Future<void>.delayed(const Duration(milliseconds: 15));
      return null;
    });
    if (next == null) {
      final stale =
          !alive.existsSync() ||
          DateTime.now().difference(alive.lastModifiedSync()) >
              const Duration(seconds: 20);
      if (stale) break;
      continue;
    }
    final id = next.uri.pathSegments.last.replaceAll('.job', '');
    final job = jsonDecode(next.readAsStringSync()) as Map<String, Object?>;
    next.deleteSync();
    var code = 0;
    try {
      await _job(
        tester,
        job,
        config: config,
        host: host,
        specs: specs,
        kit: kit,
        reels: reels(),
      );
    } catch (e, stack) {
      // Synchronously: a throttled print waits on a timer this test's clock
      // never runs, and the lines after it with it.
      debugPrintSynchronously('blaq_reel: job $id failed: $e\n$stack');
      code = 1;
    }
    // A widget that threw while drawing fails this job, not the ones after.
    final thrown = tester.takeException();
    if (thrown != null) {
      debugPrintSynchronously('blaq_reel: job $id: EXCEPTION $thrown');
      code = 1;
    }
    File('${dir.path}/$id.done').writeAsStringSync('$code');
    debugPrintSynchronously('blaq_reel: job $id done $code');
    served++;
  }
}

/// One of the studio's jobs, as `_serve` reads it.
/// The studio's live reel: which reel and format, kept mounted between
/// frames, and the spec it was built from (`_specStamp`).
({String key, ReelRenderer renderer, String stamp})? _live;

/// What a reel is built from, as it stands: its spec's and its voice
/// timing's modification times and sizes. A change swaps the live reel.
String _specStamp(String specs, String name) {
  String of(File f) => f.existsSync()
      ? '${f.lastModifiedSync().microsecondsSinceEpoch}:${f.lengthSync()}'
      : '-';
  final base = name.split('.').first;
  return [
    of(File('$specs/$base.json')),
    of(File('$specs/$name.json')),
    of(File('${Directory(specs).parent.path}/voice/$base/timing.json')),
  ].join('|');
}

Future<void> _job(
  WidgetTester tester,
  Map<String, Object?> job, {
  required ReelConfig config,
  required ReelHost host,
  required String specs,
  required ReelKit? kit,
  required Map<String, ReelBuilder> reels,
}) async {
  final task = '${job['task']}', n = '${job['name']}';
  final variant = kit == null ? null : ReelSpec.variant(specs, n);
  final ReelBuilder? asVariant = variant == null
      ? null
      : (format) =>
            variant.build(name: n, kit: kit!, config: config, format: format);
  final build =
      reels[n] ??
      asVariant ??
      (throw ArgumentError.value(n, 'name', 'no such reel'));
  // The reel's screens in its own language (see `localizedHost`).
  final localized = localizedHost(host, reelLanguageOf(specs, n));
  final formats = [
    for (final f in (job['formats'] as List? ?? const []))
      if ('$f' == 'all') ...Format.all else Format.named('$f'),
  ];
  final fps = (job['fps'] as num?)?.toInt();
  final half = job['half'] == true, fourK = job['fourK'] == true;
  final level = job['loudness'];
  // The studio's live frames: one reel kept mounted, its spec swapped in as
  // it changes, so a frame is a seek and a picture, not a mount.
  if (task == 'stills' && job['live'] == true && formats.length <= 1) {
    final f = formats.isEmpty ? config.format : formats.first;
    final key = '$n|${f.name}', stamp = _specStamp(specs, n);
    var live = _live;
    if (live == null || live.key != key) {
      final r = ReelRenderer(
        tester,
        build(f),
        host: localized,
        fps: fps,
        ffmpeg: config.ffmpeg,
        sfxDir: config.sound,
      );
      await r.mount();
      live = _live = (key: key, renderer: r, stamp: stamp);
    } else if (live.stamp != stamp) {
      await live.renderer.swap(build(f));
      live = _live = (key: key, renderer: live.renderer, stamp: stamp);
    }
    final stem = ReelVariant.parse(
      n,
    ).stem(format: f == config.format ? null : f.name);
    final dir = job['dir'] as String? ?? '${config.out}/stills';
    for (final s in (job['at'] as List? ?? const [0.5])) {
      final at = (s as num).toDouble();
      await live.renderer.still(
        at.s,
        '$dir/$stem-${at}s.png',
        scale: (job['scale'] as num?)?.toDouble() ?? 1,
        marks: job['marks'] == true,
      );
    }
    return;
  }
  // Any other job draws its own reel over the live one.
  _live = null;
  for (final f in formats.isEmpty ? [config.format] : formats) {
    final reel = build(f);
    final r = ReelRenderer(
      tester,
      reel,
      host: localized,
      fps: fps,
      ffmpeg: config.ffmpeg,
      sfxDir: config.sound,
      loudness: level == null ? null : parseLoudness(level),
      defaultLoudness: config.loudness,
    );
    await r.mount();
    final v = ReelVariant.parse(n), own = f == config.format ? null : f.name;
    final stem = v.stem(format: own);
    // A quick or half-size render is a preview of the final, not a 4K one.
    final video =
        '${config.out}/${v.stem(format: own, fourK: fourK && job['quick'] != true && !half)}.mp4';
    switch (task) {
      case 'preview':
        final dir = '${config.out}/studio';
        final from = (job['from'] as num?)?.toDouble();
        final to = (job['to'] as num?)?.toDouble();
        final path = job['path'] as String?;
        await r.preview(
          path ?? '$dir/$n-${f.name}.mp4',
          scene: job['scene'] as String?,
          from: from?.s,
          to: to?.s,
          half: half,
        );
        // A stretch is a look at one line, not the reel's preview.
        if (from == null && to == null && path == null) {
          _writeJson('$dir/$n-${f.name}.json', {
            ...describeReel(reel, fps: r.fps),
            'video': '$n-${f.name}.mp4',
            'rendered': DateTime.now().toIso8601String(),
          });
        }
      case 'video':
        if (job['quick'] == true || half) {
          await r.preview(video, half: half, captions: true);
        } else {
          await r.video(video, audio: job['audio'] != false, fourK: fourK);
        }
      case 'stills':
        final dir = job['dir'] as String? ?? '${config.out}/stills';
        final scale = (job['scale'] as num?)?.toDouble() ?? 1;
        for (final s in (job['at'] as List? ?? const [0.5])) {
          final at = (s as num).toDouble();
          await r.still(
            at.s,
            '$dir/$stem-${at}s.png',
            scale: scale,
            marks: job['marks'] == true,
          );
        }
      default:
        throw ArgumentError.value(task, 'task');
    }
    await r.close();
    if (task == 'video') {
      await deliverBeside(
        tester,
        video,
        reel: () => build(f),
        host: localized,
        config: config,
        options: DeliverOptions.fromJob(job),
        spec: _specJson(specs, n),
        poster: _poster(kit, config, specs, n, f),
      );
    }
  }
}

/// The spec of reel [name] in [dir], as data, or null when it has none (a
/// reel written in Dart) or it does not read.
Map<String, Object?>? _specJson(String dir, String name) {
  // A language or a hook of a reel: its spec as the variant has it.
  if (ReelVariant.parse(name).isVariant) {
    try {
      return readVariantSpec(dir, name);
    } on FormatException {
      return null;
    }
  }
  final file = File('$dir/$name.json');
  if (!file.existsSync()) return null;
  try {
    final json = jsonDecode(file.readAsStringSync());
    return json is Map ? json.cast<String, Object?>() : null;
  } on FormatException {
    return null;
  }
}

/// How reel [name] is drawn as a poster image's frame, for [format]: only a
/// narrated spec is (see [PosterStyle]); anything else returns null from
/// it, and is drawn as it is.
Reel? Function(PosterStyle) _poster(
  ReelKit? kit,
  ReelConfig config,
  String specs,
  String name,
  Format format,
) {
  final json = _specJson(specs, name);
  if (kit == null || json == null || NarrationScript.fromSpec(json) == null) {
    return (_) => null;
  }
  return (style) => ReelSpec(
    json,
  ).build(name: name, kit: kit, config: config, format: format, poster: style);
}

void _writeJson(String path, Object? data) {
  final file = File(path);
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(data));
}

/// How sharp the catalogue's pictures are: pixels per logical pixel. Four
/// keeps a screen crisp when the builder shows it large, or a reel's
/// cut-out of it is blown up. A plain screen is about 100 KB as a PNG at
/// that, and more with photos in it.
const _catalogueScale = 4.0;

/// How sharp a logo's animation frames are. There are 31 of them for each
/// logo in each tone, played small, so they stay at 2 while the logo as it
/// settles (shown still, and large) is at [_catalogueScale].
const _logoFrameScale = 2.0;

/// Draws each distinct screen in [reel] flat, and lists what in it could be
/// featured, into [dir]: a PNG per screen (at [pixelRatio]) and `map.json`.
Future<void> _map(
  WidgetTester tester,
  ReelRenderer Function(WidgetTester, Reel) renderer,
  Reel reel,
  String dir, {
  double pixelRatio = 2,
}) async {
  // Widgets the app's own code made are "local": the app and the packages
  // beside it, not Flutter or pub's cache.
  final here = Directory.current.absolute.path;
  // The inspector's own way to say which code is the app's; it is protected
  // only to keep it out of app code, and this is tooling.
  // ignore: invalid_use_of_protected_member
  WidgetInspectorService.instance.addPubRootDirectories([
    here,
    Directory(here).parent.path,
  ]);
  final r = renderer(tester, reel);
  await r.mount();
  final stage = tester.state<ReelStageState>(find.byType(ReelStage));
  Directory(dir).createSync(recursive: true);
  final seen = <Widget>{};
  final screens = <Map<String, Object?>>[];
  for (final span in reel.timeline) {
    for (final (j, layer) in span.scene.layers.indexed) {
      if (!layer.isScreen || !seen.add(layer.child)) continue;
      // After its transition in: until then the scene may not be painted.
      await r.seek(
        span.start +
            (span.enter?.length ?? Duration.zero) +
            const Duration(milliseconds: 50),
      );
      final boundary = stage.screenBoundary((span.index, j));
      if (boundary == null || boundary.debugNeedsPaint) continue;
      final file = 'screen-${span.index}-$j.png';
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: pixelRatio);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        File('$dir/$file').writeAsBytesSync(png!.buffer.asUint8List());
      });
      final parts = stage.mapScreen((span.index, j));
      screens.add({
        'scene': span.scene.name,
        'start': span.start.inMilliseconds / 1000,
        'image': file,
        'screen': layer.child.runtimeType.toString(),
        'width': layer.size.width,
        'height': layer.size.height,
        'parts': [for (final p in parts) p.toJson()],
      });
    }
  }
  _writeJson('$dir/map.json', {'reel': reel.name, 'screens': screens});
  await r.close();
}

/// Every screen in [kit], drawn flat with its featurable parts listed, for
/// the builder: `<out>/studio/catalogue/`.
Future<void> _catalogue(
  WidgetTester tester,
  ReelHost host,
  ReelKit kit,
  ReelConfig config,
) async {
  final ids = kit.screens.keys.toList();
  final reel = Reel(
    name: 'catalogue',
    backdrop: const Backdrop(top: Color(0xFF000000), bottom: Color(0xFF000000)),
    scenes: [
      for (final id in ids)
        Scene(
          name: id,
          length: const Duration(seconds: 1),
          camera: Camera.still(const CameraPose(zoom: 0.5)),
          layers: [
            if (kit.screens[id]!.size case final size?)
              Layer.component(kit.screens[id]!.widget, size: size)
            else
              Layer.screen(
                kit.screens[id]!.widget,
                device: kit.device,
                statusBar: kit.statusBar,
                scrolls: kit.screens[id]!.scrolls,
              ),
          ],
        ),
    ],
  );
  final dir = '${config.out}/studio/catalogue';
  await _map(
    tester,
    (t, r) => ReelRenderer(t, r, host: host, ffmpeg: config.ffmpeg),
    reel,
    dir,
    pixelRatio: _catalogueScale,
  );
  // Name each screen by its id and label rather than its scene.
  final file = File('$dir/map.json');
  final map = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  // The phone the pictures were drawn for: a 3D phone is built to it, and a
  // picture that does not fit it is caught rather than stretched.
  map['device'] = kit.device.toJson();
  for (final s in (map['screens']! as List).cast<Map<String, Object?>>()) {
    final id = '${s['scene']}';
    s['id'] = id;
    s['label'] = kit.screens[id]?.label ?? id;
    s['kind'] = kit.screens[id]?.isComponent ?? false ? 'component' : 'screen';
  }
  // The logos as they settle, in the brand's ink and paper, so the builder
  // can show an opening or an end as it will look.
  final brand = Brand.from(config, theme: kit.palette);
  // The app's palette, so the studio's ground editor offers the kit's own
  // theme rather than reel.yaml's three colours.
  await tester.runAsync(
    () => File(
      '$dir/palette.json',
    ).writeAsString(jsonEncode(brand.palette.toJson())),
  );
  final logos = <String, Object?>{};
  // Each logo's own animation as frames, two seconds at 15 a second, then
  // as it settles: what the builder plays for an opening or an end.
  const fps = 15, frames = 31;
  Future<void> shoot(
    Widget logo,
    Size size,
    String file, {
    double scale = _catalogueScale,
  }) async {
    final boundary = GlobalKey();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          // Twice its box, the logo in the middle: an animation that
          // reaches past its box (the mark's cards before they join) is
          // drawn whole.
          child: RepaintBoundary(
            key: boundary,
            child: SizedBox.fromSize(
              size: size * 2,
              child: Center(
                child: SizedBox.fromSize(size: size, child: logo),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));
    await tester.runAsync(() async {
      final ro =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await ro.toImage(pixelRatio: scale);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      File('$dir/$file').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  // Room for the largest logo at twice its box.
  tester.view
    ..physicalSize = const Size(2000, 2000)
    ..devicePixelRatio = 1;
  for (final MapEntry(:key, :value) in kit.logos.entries) {
    final size = kit.logoSizes[key] ?? const Size(220, 220);
    for (final (tone, color) in [('ink', brand.ink), ('paper', brand.paper)]) {
      await shoot(
        value(const Duration(seconds: 6), color),
        size,
        'logo-$key-$tone.png',
      );
      for (var i = 0; i < frames; i++) {
        await shoot(
          value(Duration(milliseconds: (i * 1000 / fps).round()), color),
          size,
          'logo-$key-$tone-$i.png',
          scale: _logoFrameScale,
        );
      }
    }
    logos[key] = {
      'width': size.width,
      'height': size.height,
      'frames': frames,
      'fps': fps,
      // Each picture is this many times the logo's box, centred on it.
      'pad': 2,
    };
  }
  tester.view.reset();
  map['logos'] = logos;
  // The address an end card shows unless it gives its own.
  if (kit.url != null) map['url'] = kit.url;
  _writeJson(file.path, map);
}
