// The contact sheet: every still of a `blaq_reel stills` run on one
// picture, in a grid, each labelled with its scene, time and frame, so one
// look (a person's, or an agent reading the PNG) judges the film.
import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../export/stills.dart';

/// Draws [stills] (each a frame's RGBA, [frameWidth] × [frameHeight]) on
/// a sheet laid out by [layout] under [title], and returns its PNG.
Future<Uint8List> drawContactSheet({
  required ContactSheetLayout layout,
  required List<Uint8List> stills,
  required List<String> labels,
  required int frameWidth,
  required int frameHeight,
  String? title,
}) async {
  const ground = ui.Color(0xFF0A0A0A);
  const cellEdge = ui.Color(0xFF222222);
  const ink = ui.Color(0xFFF5F5F5);
  const muted = ui.Color(0xFF888888);
  final head = title == null ? 0 : 40;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    ui.Rect.fromLTWH(
      0,
      0,
      layout.width.toDouble(),
      (layout.height + head).toDouble(),
    ),
    ui.Paint()..color = ground,
  );

  ui.Paragraph text(String s, double size, ui.Color color, double width) {
    final b =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(fontSize: size, maxLines: 1, ellipsis: '…'),
          )
          ..pushStyle(ui.TextStyle(color: color, fontSize: size))
          ..addText(s);
    return b.build()..layout(ui.ParagraphConstraints(width: width));
  }

  if (title != null) {
    canvas.drawParagraph(
      text(title, 18, muted, layout.width - 20.0),
      const ui.Offset(10, 11),
    );
  }
  for (var i = 0; i < stills.length && i < layout.cells.length; i++) {
    final c = layout.cells[i], l = layout.labels[i];
    final image = await _decode(stills[i], frameWidth, frameHeight, c.w, c.h);
    try {
      final dst = ui.Rect.fromLTWH(
        c.x.toDouble(),
        (c.y + head).toDouble(),
        c.w.toDouble(),
        c.h.toDouble(),
      );
      canvas.drawImageRect(
        image,
        ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        dst,
        ui.Paint()..filterQuality = ui.FilterQuality.medium,
      );
      canvas.drawRect(
        dst.inflate(0.5),
        ui.Paint()
          ..color = cellEdge
          ..style = ui.PaintingStyle.stroke,
      );
    } finally {
      image.dispose();
    }
    canvas.drawParagraph(
      text(labels[i], 13, ink, l.w.toDouble()),
      ui.Offset(l.x.toDouble(), (l.y + head + 7).toDouble()),
    );
  }
  final picture = recorder.endRecording();
  final sheet = await picture.toImage(layout.width, layout.height + head);
  picture.dispose();
  try {
    final png = await sheet.toByteData(format: ui.ImageByteFormat.png);
    return Uint8List.sublistView(png!);
  } finally {
    sheet.dispose();
  }
}

/// [rgba] (premultiplied, as captured) as an image, scaled to [w] × [h].
Future<ui.Image> _decode(Uint8List rgba, int width, int height, int w, int h) {
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    rgba,
    width,
    height,
    ui.PixelFormat.rgba8888,
    done.complete,
    targetWidth: w,
    targetHeight: h,
  );
  return done.future;
}
