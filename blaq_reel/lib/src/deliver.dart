import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show debugPrintSynchronously;
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'format.dart';
import 'narration/deliver.dart';
import 'narration/deliver_ffmpeg.dart';
import 'narration/model.dart';
import 'narration/narrated.dart';
import 'narration/plan.dart';
import 'packs/brand.dart';
import 'reel.dart';
import 'render.dart';
import 'scene.dart';
import 'time.dart';

/// The poster image and the loop, drawn by the engine: a still is sharper
/// than a frame taken out of the compressed video, and a loop drawn here has
/// the reel's own frames, not a re-encoded copy.
///
/// Each is drawn on a renderer that has just been mounted. A reel can press
/// real buttons as it plays, so a renderer that has played, or been moved to
/// another time, is not where a fresh one is.
extension ReelDelivery on ReelRenderer {
  /// Moves the reel to [video] on the video's clock the way a render does,
  /// a tenth of a second at a time, so every real press has been made and
  /// the app's own animations have run by the time it is there.
  Future<void> walkTo(Duration video) async {
    const stride = Duration(milliseconds: 100);
    var at = Duration.zero;
    while (video - at > stride) {
      final next = at + stride;
      await seek(
        reel.atVideo(next),
        step: reel.atVideo(next) - reel.atVideo(at),
      );
      at = next;
    }
    await seek(
      reel.atVideo(video),
      step: reel.atVideo(video) - reel.atVideo(at),
    );
  }

  /// Draws the frame at [at] seconds into the video and saves it as a JPEG
  /// at [jpg]: 1280x720 for a wide format, the format's own size for the
  /// others. With [title], it is set large over the frame in the brand's
  /// type, on a soft dark scrim so it reads when the image is small: at the
  /// foot of the frame, or on [side] of it when the reel was drawn to leave
  /// that side free ([PosterStyle]).
  Future<void> thumbnail(
    String jpg, {
    required double at,
    String? title,
    Brand? brand,
    PosterSide? side,
  }) async {
    final pixels = reel.format.pixels;
    final (w, h) = thumbnailSize(pixels.width.round(), pixels.height.round());
    await walkTo(at.s);
    final image = await capture(scale: w / pixels.width);
    final dir = Directory.systemTemp.createTempSync('blaq_reel_poster');
    try {
      await tester.runAsync(() async {
        final shown = title == null
            ? image
            : await _titled(image, title, brand, side: side);
        final png = await shown.toByteData(format: ui.ImageByteFormat.png);
        shown.dispose();
        if (!identical(shown, image)) image.dispose();
        final file = File('${dir.path}/poster.png')
          ..writeAsBytesSync(png!.buffer.asUint8List());
        File(jpg).parent.createSync(recursive: true);
        await pngToJpeg(file.path, jpg, width: w, height: h, ffmpeg: ffmpeg);
      });
    } finally {
      dir.deleteSync(recursive: true);
    }
  }

  /// Draws [span] of the video as a loop of [width] pixels on the long side
  /// at [fps] frames a second, the last 0.3 s blended into the first so it
  /// does not jump, and writes it as an animated WebP, a GIF and a silent
  /// MP4 ([LoopFiles]).
  Future<LoopFiles> loop(
    LoopSpan span, {
    required String webp,
    required String gif,
    required String mp4,
    int width = DeliverOptions.defaultLoopWidth,
    int fps = DeliverOptions.defaultLoopFps,
  }) async {
    final frames = LoopFrames.of(span, fps);
    final pixels = reel.format.pixels;
    final (w, _) = loopSize(pixels.width.round(), pixels.height.round(), width);
    final dir = Directory.systemTemp.createTempSync('blaq_reel_loop');
    final heads = <ui.Image?>[];
    String name(int slot) => '${dir.path}/${'$slot'.padLeft(4, '0')}.png';
    try {
      Duration at(int k) => frames.timeOf(k).s;
      await walkTo(at(0));
      for (var k = 0; k < frames.total; k++) {
        if (k > 0) {
          await seek(
            reel.atVideo(at(k)),
            step: reel.atVideo(at(k)) - reel.atVideo(at(k - 1)),
          );
        }
        final image = await capture(scale: w / pixels.width);
        await tester.runAsync(() async {
          if (k < frames.fade) {
            // Kept for the end of the loop to be blended into.
            heads.add(image);
            return;
          }
          var shown = image;
          if (k >= frames.length) {
            final j = frames.slot(k);
            shown = await _blend(heads[j]!, image, frames.headWeight(j));
            heads[j]!.dispose();
            heads[j] = null;
            image.dispose();
          }
          final png = await shown.toByteData(format: ui.ImageByteFormat.png);
          shown.dispose();
          File(
            name(frames.slot(k)),
          ).writeAsBytesSync(png!.buffer.asUint8List());
        });
        if (k % (fps * 2) == 0) {
          debugPrintSynchronously(
            'blaq_reel: ${reel.name} loop frame ${k + 1} of ${frames.total}',
          );
        }
      }
      File(webp).parent.createSync(recursive: true);
      return (await tester.runAsync(
        () => encodeLoop(
          dir.path,
          fps: fps,
          webp: webp,
          gif: gif,
          mp4: mp4,
          ffmpeg: ffmpeg,
        ),
      ))!;
    } finally {
      for (final h in heads) {
        h?.dispose();
      }
      dir.deleteSync(recursive: true);
    }
  }
}

/// [tail] with [head] over it at [headWeight] (0 to 1).
Future<ui.Image> _blend(ui.Image head, ui.Image tail, double headWeight) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..drawImage(tail, Offset.zero, Paint());
  if (headWeight > 0) {
    canvas.drawImage(
      head,
      Offset.zero,
      Paint()..color = Color.fromRGBO(255, 255, 255, headWeight),
    );
  }
  return recorder.endRecording().toImage(tail.width, tail.height);
}

/// [base] with [title] set large over it, in the brand's display face, with
/// a short accent bar above it. The title shrinks until it fits.
///
/// With a [side], the title takes that side of the frame, which the frame
/// was laid out to leave free ([PosterStyle]). Where the ground there is
/// plain, the title is set straight on it in whichever of the brand's ink
/// and paper holds 4.5:1 against it; where it is busy, or neither holds, a
/// soft ink panel only as large as the title block goes behind paper type,
/// bleeding off the edge the title sits against. With no side, the title is
/// at the foot of the frame, over a scrim that fades up from the bottom
/// edge and is dense enough that whatever the frame says there only ghosts
/// through.
Future<ui.Image> _titled(
  ui.Image base,
  String title,
  Brand? brand, {
  PosterSide? side,
}) async {
  final w = base.width.toDouble(), h = base.height.toDouble();
  final short = math.min(w, h);
  final ink = brand?.ink ?? const Color(0xFF0B0B10);
  final paper = brand?.paper ?? const Color(0xFFFFFFFF);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..drawImage(base, Offset.zero, Paint());

  TextPainter set(double size, double across, int rows, {Color? color}) =>
      TextPainter(
        text: TextSpan(
          text: title,
          style:
              brand?.words(size, color ?? paper) ??
              TextStyle(
                fontSize: size,
                fontWeight: FontWeight.w800,
                letterSpacing: -size * 0.03,
                height: 1.02,
                color: color ?? paper,
              ),
        ),
        textDirection: TextDirection.ltr,
        // As wide as its longest row, so the scrim fits the words.
        textWidthBasis: TextWidthBasis.longestLine,
        maxLines: rows,
        ellipsis: '…',
      )..layout(maxWidth: across);

  // The box the title is set in, how large it starts, and how tall it may be.
  final across = side == PosterSide.left ? w * 0.42 : w * 0.88;
  final rows = side == PosterSide.left ? 4 : 3;
  final room = switch (side) {
    PosterSide.left => h * 0.6,
    PosterSide.top => h * 0.24,
    null => h * 0.4,
  };
  var size = switch (side) {
    PosterSide.left => short * 0.17,
    PosterSide.top => w * 0.15,
    null => short * 0.13,
  };
  var painter = set(size, across, rows);
  while ((painter.didExceedMaxLines || painter.height > room) &&
      size > short * 0.05) {
    size *= 0.92;
    painter = set(size, across, rows);
  }
  final left = w * 0.06;
  final bar = short * 0.04;
  final y = switch (side) {
    PosterSide.left => (h - painter.height) / 2 + bar / 2,
    PosterSide.top => h * 0.05 + bar,
    null => h - h * 0.08 - painter.height,
  };

  // On a plain ground, type straight on it, in a colour that holds.
  Color? straight;
  if (side != null) {
    final under = await _plainUnder(
      base,
      Rect.fromLTWH(left, y - bar, painter.width, painter.height + bar),
    );
    if (under != null) {
      double contrast(Color a, Color b) {
        final la = a.computeLuminance(), lb = b.computeLuminance();
        return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
      }

      straight = contrast(ink, under) >= 4.5
          ? ink
          : contrast(paper, under) >= 4.5
          ? paper
          : null;
    }
    if (straight != null) {
      painter = set(size, across, rows, color: straight);
    }
  }

  if (straight != null) {
    // Nothing behind the type: the ground is the backing.
  } else if (side == null) {
    final top = h * 0.3;
    canvas.drawRect(
      Rect.fromLTWH(0, top, w, h - top),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, top),
          Offset(0, h),
          [
            for (final a in const [0.0, 0.35, 0.8, 0.9, 0.94])
              ink.withValues(alpha: a),
          ],
          const [0, 0.3, 0.55, 0.7, 1],
        ),
    );
  } else {
    // Only where the title sits: a dark panel round the block, blurred at
    // its edges, running off the frame on the side the title leans on.
    final pad = short * 0.08;
    final block = Rect.fromLTWH(
      left,
      y - bar,
      painter.width,
      painter.height + bar,
    );
    final panel = side == PosterSide.left
        ? Rect.fromLTRB(
            -pad * 2,
            block.top - pad,
            block.right + pad * 1.2,
            block.bottom + pad,
          )
        : Rect.fromLTRB(-pad * 2, -pad * 2, w + pad * 2, block.bottom + pad);
    canvas.drawRect(
      panel,
      Paint()
        ..color = ink.withValues(alpha: 0.88)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, pad * 0.6),
    );
  }

  painter.paint(canvas, Offset(left, y));
  if (brand != null) {
    canvas.drawRect(
      Rect.fromLTWH(left, y - bar, short * 0.11, short * 0.014),
      Paint()..color = brand.accent,
    );
  }
  return recorder.endRecording().toImage(base.width, base.height);
}

/// The average colour of [image] inside [area] when the area is plain (its
/// luminance barely varies), or null when it is busy enough that type set
/// straight on it would not read.
Future<Color?> _plainUnder(ui.Image image, Rect area) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  if (data == null) return null;
  final box = area.intersect(
    Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
  );
  if (box.isEmpty) return null;
  var r = 0.0, g = 0.0, b = 0.0, n = 0;
  final lums = <double>[];
  for (var y = box.top.toInt(); y < box.bottom.toInt(); y += 4) {
    for (var x = box.left.toInt(); x < box.right.toInt(); x += 4) {
      final i = (y * image.width + x) * 4;
      final c = Color.fromARGB(
        255,
        data.getUint8(i),
        data.getUint8(i + 1),
        data.getUint8(i + 2),
      );
      r += c.r;
      g += c.g;
      b += c.b;
      lums.add(c.computeLuminance());
      n++;
    }
  }
  if (n == 0) return null;
  final mean = lums.reduce((a, c) => a + c) / n;
  final spread = math.sqrt(
    lums.map((l) => (l - mean) * (l - mean)).reduce((a, c) => a + c) / n,
  );
  if (spread > 0.06) return null;
  return Color.from(alpha: 1, red: r / n, green: g / n, blue: b / n);
}

String _size(int bytes) => bytes < 1024 * 1024
    ? '${(bytes / 1024).toStringAsFixed(0)} KB'
    : '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';

/// Makes beside the final video at [video] what [options] ask for, and says
/// what it made, or why it did not, in lines starting `blaq_reel:`.
///
/// - **Chapters**, for a narrated reel: `<stem>.chapters.txt` in YouTube's
///   format when YouTube would show them, and the same chapters written into
///   the MP4 for players, when there are at least two.
/// - **The poster image**, `<stem>.jpg`, from the spec's `thumbnail`.
/// - **The loop**, `<stem>-loop.webp`, `.gif` and `.mp4`, from the spec's
///   `loop` or the options'.
///
/// [reel] builds the reel afresh: the poster image and the loop each need a
/// renderer of their own that has not played. [spec] is the reel's spec, if
/// it has one. [poster] builds the reel drawn as a poster image's frame
/// ([PosterStyle]), or returns null for a reel that is drawn the same
/// (anything but a narrated one). A failure here is reported, not thrown:
/// the video is made.
Future<void> deliverBeside(
  WidgetTester tester,
  String video, {
  required Reel Function() reel,
  required ReelHost host,
  required ReelConfig config,
  required DeliverOptions options,
  Map<String, Object?>? spec,
  Reel? Function(PosterStyle style)? poster,
}) async {
  final built = reel();
  final name = built.name;
  final length = secondsOf(built.playedLength);
  void say(String line) => debugPrintSynchronously('blaq_reel: $name $line');

  Map<String, Object?>? plan;
  try {
    if (spec != null && NarrationScript.fromSpec(spec) != null) {
      plan = narrationPlan(
        spec,
        loadTiming(name),
        format: built.format.name,
        name: name,
      );
    }
  } on FormatException catch (e) {
    say('chapters and poster image: the script does not read: ${e.message}');
  }
  Brand? brand;
  try {
    brand = Brand.from(config);
  } on ArgumentError {
    // No brand colours or faces in reel.yaml: the title is set plain.
  }
  Future<ReelRenderer> fresh([Reel? drawn]) async {
    final r = ReelRenderer(
      tester,
      drawn ?? reel(),
      host: host,
      ffmpeg: config.ffmpeg,
      sfxDir: config.sound,
    );
    await r.mount();
    return r;
  }

  // ── Chapters ─────────────────────────────────────────────────────────
  if (options.chapters && plan != null) {
    try {
      final chapters = chaptersOf(plan, length: length);
      final problem = youtubeChaptersProblem(chapters, length);
      final txt = File(chaptersPath(video));
      if (problem == null) {
        txt.writeAsStringSync(chaptersText(chapters));
        say('chapters → ${txt.path} (${chapters.length})');
      } else {
        // An older render's list would be wrong for this video.
        if (txt.existsSync()) txt.deleteSync();
        say('no chapters file: $problem');
      }
      if (chapters.length >= 2) {
        await tester.runAsync(
          () => embedChapters(video, chapters, length, ffmpeg: config.ffmpeg),
        );
        say('chapters also in the MP4 (${chapters.length})');
      } else {
        say('chapters not put in the MP4: it needs at least two');
      }
    } on Object catch (e) {
      say('chapters failed: $e');
    }
  }

  // ── The poster image ─────────────────────────────────────────────────
  if (options.thumbnail) {
    try {
      final pick = pickThumbnail(
        spec?['thumbnail'],
        plan: plan,
        length: length,
      );
      if (pick != null) {
        // A narrated reel is drawn again for its poster: no spoken line, and
        // with a title the phone leaves a side free for it.
        final titled = pick.title != null;
        final drawn = poster?.call(PosterStyle(titled: titled));
        final pixels = built.format.pixels;
        final r = await fresh(drawn);
        try {
          await r.thumbnail(
            thumbnailPath(video),
            at: pick.at,
            title: pick.title,
            brand: brand,
            side: drawn != null && titled
                ? posterSide(pixels.width.round(), pixels.height.round())
                : null,
          );
        } finally {
          await r.close();
        }
        say(
          'poster image (${pick.how}) → ${thumbnailPath(video)} '
          '(${_size(File(thumbnailPath(video)).lengthSync())})',
        );
      }
    } on FormatException catch (e) {
      say('no poster image: ${e.message}');
    } on Object catch (e) {
      say('poster image failed: $e');
    }
  }

  // ── The loop ─────────────────────────────────────────────────────────
  try {
    options.validate(length: length);
    final asked = options.loop == 'off' ? null : options.loop ?? spec?['loop'];
    if (asked != null && asked != false) {
      final span = parseLoopSpan(asked, length: length);
      final r = await fresh();
      LoopFiles files;
      try {
        files = await r.loop(
          span,
          webp: loopPath(video, 'webp'),
          gif: loopPath(video, 'gif'),
          mp4: loopPath(video, 'mp4'),
          width: options.loopWidth,
          fps: options.loopFps,
        );
      } finally {
        await r.close();
      }
      for (final f in files.all) {
        say(
          'loop (${span.from}-${span.to} s) → $f (${_size(File(f).lengthSync())})',
        );
      }
      for (final note in files.notes) {
        say('loop: $note');
      }
      final gif = File(files.gif).lengthSync();
      if (gif > loopGifBudget) {
        say(
          'loop: the GIF is ${_size(gif)}, which is heavy for a GIF; the WebP '
          'and the MP4 are far smaller, and a smaller --loop-width or '
          '--loop-fps makes the GIF smaller',
        );
      }
    }
  } on FormatException catch (e) {
    say('no loop: ${e.message}');
  } on Object catch (e) {
    say('loop failed: $e');
  }
}
