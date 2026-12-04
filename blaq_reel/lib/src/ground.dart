import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

export 'ground_pattern.dart';

import 'ground_pattern.dart';
import 'palette.dart';
import 'palette/derive.dart' show fromOklab, oklabOf;

/// A ground's motion: its [pattern], the three [colours] that move, how
/// fast, and a pulse on the beat.
class GroundMotion {
  /// The pattern.
  final GroundPattern pattern;

  /// What moves: three colours.
  final List<Color> colours;

  /// How fast: 1 is the pattern's own pace.
  final double speed;

  /// Picks the bokeh's discs, the silk's folds and where the mesh's points
  /// start.
  final int seed;

  /// A soft pulse of the first colour on every beat, at this tempo; null
  /// for none.
  final double? bpm;

  /// Whether the ground is light, which some patterns draw differently.
  final bool light;

  /// Film grain over the ground, 0 to 1, drawn in the frame; read from the
  /// reel's own ground only.
  final double grain;

  /// The colour of lines on the ground (the grid's floor): the palette's
  /// ink; null is black on a light ground, white on a dark one.
  final Color? ink;

  /// For a pattern that changes once (a bloom): how far it has, 0 to 1,
  /// eased.
  final double change;

  /// A motion.
  const GroundMotion({
    required this.pattern,
    required this.colours,
    this.speed = 1,
    this.seed = 7,
    this.bpm,
    this.light = true,
    this.grain = 0,
    this.ink,
    this.change = 0,
  });

  /// [pattern] in [palette]'s colours: its glow and two companions (the
  /// glow at a dark ground's strength), its ink for lines.
  factory GroundMotion.of(
    ReelPalette palette, {
    GroundPattern pattern = GroundPattern.drift,
    double speed = 1,
    int seed = 7,
    double? bpm,
    double grain = 0,
  }) => GroundMotion(
    pattern: pattern,
    colours: groundColours(palette),
    speed: speed,
    seed: seed,
    bpm: bpm,
    light: palette.isLight,
    grain: grain,
    ink: palette.ink,
  );
}

/// The three colours a moving ground draws in [palette]: its glow and its
/// two companions, all softer on a dark ground (where a warm hue's dark
/// tones go muddy at full strength).
List<Color> groundColours(ReelPalette palette) => [
  palette.glow.withValues(alpha: palette.isLight ? 1 : 0.6),
  for (final c in palette.companions)
    c.withValues(alpha: palette.isLight ? 1 : 0.55),
];

/// The shaders the moving grounds and the grain use, loaded once by the
/// renderer (`ReelRenderer.mount`). Each is null until loaded, or when it
/// cannot be (an app whose test build has not bundled them): every pattern
/// then falls back to drawing on the CPU, and the video's encoder adds the
/// grain instead.
class GroundShaders {
  GroundShaders._();

  /// Slow silk, a mesh gradient, and grain.
  static ui.FragmentProgram? silk, mesh, grain;

  /// How many pixels each way one shader pixel covers: 1 (every pixel) on
  /// the GPU, 8 under `flutter test`, where shaders run on the CPU. (A
  /// browser has no environment to read, and draws on its GPU.)
  static int downsample =
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST') ? 8 : 1;

  static Future<void>? _loading;

  /// Whether the grain shader is ready, so grain is drawn in the frame.
  static bool get ready => grain != null;

  /// Loads every shader once per process; one that cannot be loaded stays
  /// null. Call inside `tester.runAsync`.
  static Future<void> load() => _loading ??= () async {
    Future<ui.FragmentProgram?> one(String name) async {
      // From an app, the package's assets are under packages/blaq_reel/;
      // in this package's own tests, at their own path.
      for (final key in [
        'packages/blaq_reel/lib/src/shaders/$name.frag',
        'lib/src/shaders/$name.frag',
      ]) {
        try {
          return await ui.FragmentProgram.fromAsset(key);
        } catch (_) {
          // Try the next key; none is a CPU fallback.
        }
      }
      return null;
    }

    silk = await one('silk');
    mesh = await one('mesh');
    grain = await one('grain');
  }();
}

/// The grain shader's noise, worked out once as a tile: a shader runs on the
/// CPU under `flutter test`, so evaluating it over every pixel of every
/// frame cost seconds a frame. The tile is laid over the frame, moved by the
/// moment, at the grain's strength.
ui.Image? _grainTile;
const _grainSide = 512;

ui.Image? _tile() {
  final program = GroundShaders.grain;
  if (program == null) return null;
  return _grainTile ??= () {
    final recorder = ui.PictureRecorder();
    final s = program.fragmentShader()
      ..setFloat(0, _grainSide.toDouble())
      ..setFloat(1, _grainSide.toDouble())
      ..setFloat(2, 0)
      ..setFloat(3, 1);
    Canvas(recorder).drawRect(
      Rect.fromLTWH(0, 0, _grainSide.toDouble(), _grainSide.toDouble()),
      Paint()..shader = s,
    );
    final picture = recorder.endRecording();
    final image = picture.toImageSync(_grainSide, _grainSide);
    picture.dispose();
    return image;
  }();
}

/// Grain over [size] at [seconds], [amount] the strongest a pixel moves
/// (0 to 1): from a hash of each pixel and the moment, so a still has the
/// grain its video frame has. Nothing when the shader is not loaded.
void paintGrain(Canvas canvas, Size size, double seconds, double amount) {
  if (amount <= 0) return;
  final tile = _tile();
  if (tile == null) return;
  double fract(double v) => v - v.floorToDouble();
  final ox = (fract(seconds * 0.61803) * 911).roundToDouble();
  final oy = (fract(seconds * 0.41421) * 577).roundToDouble();
  canvas.drawRect(
    Offset.zero & size,
    Paint()
      ..color = Color.fromRGBO(0, 0, 0, amount.clamp(0.0, 1.0))
      ..shader = ui.ImageShader(
        tile,
        TileMode.repeated,
        TileMode.repeated,
        Matrix4.translationValues(-ox, -oy, 0).storage,
        filterQuality: FilterQuality.none,
      ),
  );
}

/// Draws [program] over [size] with the ground's five colours ([top],
/// [bottom] and [c]) in OKLab: silk and mesh share their uniforms. A colour
/// with alpha is first laid over the gradient's middle.
void _paintShader(
  Canvas canvas,
  Size size,
  ui.FragmentProgram program,
  double t,
  GroundMotion m,
  Color top,
  Color bottom,
  List<Color> c,
) {
  // On the GPU (an app, a render) the field is worked out at every pixel;
  // under `flutter test` a shader runs on the CPU, so there it is worked
  // out at an eighth of the frame each way and drawn up. Drawn up on the
  // GPU too, the folds went soft and the cells showed as a faint grid.
  //
  // In a browser it is drawn straight onto the canvas, worked out at every
  // pixel there: a picture made into an image is drawn offscreen, read
  // back off the GPU and sent up again, a quarter of a frame's time. The
  // shader's coordinates are the canvas's own there, as in the picture.
  final by = GroundShaders.downsample;
  final w = (size.width / by).ceil(), h = (size.height / by).ceil();
  final direct = kIsWeb && by == 1;
  final small = direct ? size : Size(w.toDouble(), h.toDouble());
  final recorder = direct ? null : ui.PictureRecorder();
  final canvasSmall = recorder == null ? canvas : Canvas(recorder);
  final mid = ReelPalette.mix(top, bottom, 0.5);
  final s = program.fragmentShader()
    ..setFloat(0, small.width)
    ..setFloat(1, small.height)
    ..setFloat(2, t)
    ..setFloat(3, m.seed.toDouble())
    ..setFloat(4, m.light ? 1 : 0);
  var i = 5;
  for (final col in [top, bottom, ...c]) {
    final (l, a, b) = oklabOf(Color.alphaBlend(col, mid).toARGB32());
    s
      ..setFloat(i++, l)
      ..setFloat(i++, a)
      ..setFloat(i++, b);
  }
  canvasSmall.drawRect(Offset.zero & small, Paint()..shader = s);
  if (recorder == null) return;
  final picture = recorder.endRecording();
  final image = picture.toImageSync(w, h);
  picture.dispose();
  canvas.drawImageRect(
    image,
    Offset.zero & small,
    Offset.zero & size,
    Paint()..filterQuality = FilterQuality.medium,
  );
  image.dispose();
}

/// The silk field's value at [x], [y] (in the shader's coordinates) at [t]:
/// the CPU fallback's copy of `silk.frag`'s maths, coarser.
(double, double, double) _silkAt(double x, double y, double t) {
  double hash(double px, double py) {
    double fr(double v) => v - v.floorToDouble();
    var a = fr(px * 0.1031), b = fr(py * 0.1031), c = fr(px * 0.1031);
    final d = a * (b + 33.33) + b * (c + 33.33) + c * (a + 33.33);
    a += d;
    b += d;
    c += d;
    return fr((a + b) * c);
  }

  double noise(double px, double py) {
    final ix = px.floorToDouble(), iy = py.floorToDouble();
    final fx = px - ix, fy = py - iy;
    final ux = fx * fx * (3 - 2 * fx), uy = fy * fy * (3 - 2 * fy);
    double lerp(double a, double b, double k) => a + (b - a) * k;
    return lerp(
      lerp(hash(ix, iy), hash(ix + 1, iy), ux),
      lerp(hash(ix, iy + 1), hash(ix + 1, iy + 1), ux),
      uy,
    );
  }

  double fbm(double px, double py) {
    var v = 0.0, a = 0.5;
    for (var i = 0; i < 4; i++) {
      v += a * noise(px, py);
      final nx = 1.6 * px - 1.2 * py, ny = 1.2 * px + 1.6 * py;
      px = nx;
      py = ny;
      a *= 0.5;
    }
    return v;
  }

  final qx = fbm(x, y + t * 0.035), qy = fbm(x + 5.2 - t * 0.03, y + 1.3);
  final rx = fbm(x + 2 * qx + 1.7 + t * 0.02, y + 2 * qy + 9.2 + t * 0.02);
  final ry = fbm(x + 2 * qx + 8.3 - t * 0.025, y + 2 * qy + 2.8 - t * 0.025);
  return (qx, fbm(x + 1.8 * rx, y + 1.8 * ry), ry);
}

double _smoothstep(double a, double b, double x) {
  final k = ((x - a) / (b - a)).clamp(0.0, 1.0);
  return k * k * (3 - 2 * k);
}

/// Draws [m] at [seconds] (already scaled by its speed) over a ground of
/// [size] whose gradient runs [top] to [bottom].
void paintGround(
  Canvas canvas,
  Size size,
  double seconds,
  GroundMotion m,
  Color top,
  Color bottom,
) {
  final w = size.width, h = size.height, big = math.max(w, h);
  final rect = Offset.zero & size;
  final c = [for (var i = 0; i < 3; i++) m.colours[i % m.colours.length]];
  final light = m.light, t = seconds;
  // A colour at [a] of its own strength: a palette's dark glow is softer.
  Color fade(Color col, double a) => col.withValues(alpha: col.a * a);
  final ink =
      m.ink ?? (light ? const Color(0xFF000000) : const Color(0xFFFFFFFF));
  // A blur as the editor's canvas `blur(px)` draws it, on a 360-wide frame.
  double sigma(double px) => px * w / 360;

  void glow(double x, double y, double r, Color col, double a) {
    final o = Offset(x, y);
    canvas.drawCircle(
      o,
      r,
      Paint()
        ..shader = ui.Gradient.radial(o, r, [
          col.withValues(alpha: a),
          col.withValues(alpha: 0),
        ]),
    );
  }

  void blurred(double px, void Function() draw, [BlendMode? mode]) {
    final s = sigma(px);
    canvas.saveLayer(
      rect,
      Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: s,
          sigmaY: s,
          tileMode: TileMode.decal,
        )
        ..blendMode = mode ?? BlendMode.srcOver,
    );
    draw();
    canvas.restore();
  }

  switch (m.pattern) {
    case GroundPattern.drift:
      const spots = [(0.25, 0.25, 0.62), (0.9, 0.5, 0.5), (0.3, 0.92, 0.55)];
      for (var i = 0; i < 3; i++) {
        final (x, y, r) = spots[i];
        glow(
          w * (x + 0.12 * math.sin(t * 0.31 + i * 2)),
          h * (y + 0.08 * math.cos(t * 0.27 + i)),
          r * big,
          c[i],
          light ? 0.75 : 0.42,
        );
      }
    case GroundPattern.aurora:
      blurred(34, () {
        for (var i = 0; i < 3; i++) {
          final y0 = h * (0.25 + 0.22 * i), amp = h * 0.08;
          final path = Path()..moveTo(-w * 0.2, y0);
          for (var x = -0.2; x <= 1.2001; x += 0.05) {
            path.lineTo(
              w * x,
              y0 +
                  amp * math.sin(x * 4 + t * 0.6 + i * 1.7) +
                  amp * 0.5 * math.sin(x * 9 - t * 0.9),
            );
          }
          path
            ..lineTo(w * 1.2, y0 + h * 0.18)
            ..lineTo(-w * 0.2, y0 + h * 0.18)
            ..close();
          canvas.drawPath(
            path,
            Paint()..color = fade(c[i], light ? 0.35 : 0.5),
          );
        }
      }, light ? BlendMode.multiply : BlendMode.screen);
    case GroundPattern.breathe:
      final k = 0.5 + 0.5 * math.sin(t * 1.1);
      glow(
        w * 0.5,
        h * 0.42,
        big * (0.32 + 0.16 * k),
        c[0],
        (light ? 0.55 : 0.35) + 0.3 * k,
      );
      glow(
        w * 0.15,
        h * 0.85,
        big * (0.3 + 0.08 * (1 - k)),
        c[2],
        light ? 0.45 : 0.3,
      );
    case GroundPattern.orbit:
      const rings = [(0.42, 0.5, 0.0), (0.33, -0.7, 1.5), (0.25, 0.9, 3.0)];
      for (var i = 0; i < 3; i++) {
        final (r, sp, ph) = rings[i];
        glow(
          w * 0.55 + math.cos(t * sp + ph) * w * r * 1.1,
          h * 0.45 + math.sin(t * sp + ph) * h * r * 0.7,
          big * 0.32,
          c[i],
          light ? 0.7 : 0.45,
        );
      }
    case GroundPattern.sweep:
      // The light is the palette's glow, never white: on a light ground
      // white would only grey what it crosses.
      glow(w * 0.5, -h * 0.05, big * 0.6, c[0], light ? 0.55 : 0.25);
      final u = ((t * 0.28) % 1.6) - 0.3;
      canvas
        ..save()
        ..translate(w * u, 0)
        ..rotate(-0.35);
      final band = Rect.fromLTWH(-w * 0.18, -h, w * 0.36, h * 3);
      canvas
        ..drawRect(
          band,
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(-w * 0.18, 0),
              Offset(w * 0.18, 0),
              [fade(c[0], 0), fade(c[0], light ? 0.2 : 0.18), fade(c[0], 0)],
              const [0, 0.5, 1],
            ),
        )
        ..restore();
    case GroundPattern.bokeh:
      final r = _Lcg(m.seed);
      for (var i = 0; i < 22; i++) {
        final z = r.next(), x = r.next(), sp = 0.02 + z * 0.06;
        final y = ((r.next() - t * sp) % 1 + 1) % 1;
        final blur = 2 + (1 - (z - 0.5).abs() * 2) * 8;
        canvas.drawCircle(
          Offset(w * (x + 0.02 * math.sin(t + i)), h * (y * 1.2 - 0.1)),
          (6 + z * 30) * w / 360,
          Paint()
            ..color = fade(c[i % 3], light ? 0.35 : 0.3 + z * 0.25)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma(blur)),
        );
      }
    case GroundPattern.grid:
      // A floor of lines in the ink, faint, on the ground as it is: a light
      // ground stays light.
      final hz = h * 0.58, vx = w * 0.5;
      glow(vx, hz, big * 0.45, c[0], light ? 0.45 : 0.35);
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, w / 360);
      for (var i = 0; i < 14; i++) {
        final d = (i + (t * 0.6) % 1) / 14;
        final y = hz + (h - hz) * d * d;
        line.color = ink.withValues(alpha: 0.06 * d);
        canvas.drawLine(Offset(0, y), Offset(w, y), line);
      }
      line.color = ink.withValues(alpha: 0.045);
      for (var i = -10; i <= 10; i++) {
        canvas.drawLine(Offset(vx, hz), Offset(vx + i * w * 0.18, h), line);
      }
    case GroundPattern.mesh:
      final program = GroundShaders.mesh;
      if (program != null) {
        _paintShader(canvas, size, program, t, m, top, bottom, c);
        break;
      }
      // The CPU fallback: a coarse grid of the same blend, blurred.
      const cw = 18, ch = 32;
      final mid = ReelPalette.mix(top, bottom, 0.5);
      final pts =
          [
            (0.2, 0.2, c[0]),
            (0.85, 0.3, c[1]),
            (0.3, 0.85, c[2]),
            (0.8, 0.85, light ? top : bottom),
          ].indexed.map((e) {
            final (i, (x, y, col)) = e;
            return (
              x + 0.18 * math.sin(t * 0.4 + m.seed * 0.37 + i * 1.9),
              y + 0.14 * math.cos(t * 0.33 + i * 1.3 + m.seed * 0.21),
              oklabOf(Color.alphaBlend(col, mid).toARGB32()),
            );
          }).toList();
      blurred(12, () {
        final cell = Size(w * 1.1 / cw, h * 1.1 / ch);
        for (var y = 0; y < ch; y++) {
          for (var x = 0; x < cw; x++) {
            var sw = 0.0, l = 0.0, a = 0.0, b = 0.0;
            for (final (px, py, (cl, ca, cb)) in pts) {
              final d =
                  math.sqrt(
                    math.pow(x / cw - px, 2) + math.pow((y / ch - py) * 1.6, 2),
                  ) +
                  0.02;
              final k = 1 / (d * d * d);
              sw += k;
              l += cl * k;
              a += ca * k;
              b += cb * k;
            }
            canvas.drawRect(
              Rect.fromLTWH(
                -w * 0.05 + x * cell.width,
                -h * 0.05 + y * cell.height,
                cell.width + 1,
                cell.height + 1,
              ),
              Paint()..color = Color(fromOklab(l / sw, a / sw, b / sw)),
            );
          }
        }
      });
    case GroundPattern.silk:
      final program = GroundShaders.silk;
      if (program != null) {
        _paintShader(canvas, size, program, t, m, top, bottom, c);
        break;
      }
      // The CPU fallback: the same field on a coarse grid, blurred.
      const cw = 24, ch = 42;
      final mid = ReelPalette.mix(top, bottom, 0.5);
      final lab = [
        for (final col in [top, bottom, ...c])
          oklabOf(Color.alphaBlend(col, mid).toARGB32()),
      ];
      (double, double, double) mixLab(
        (double, double, double) p,
        (double, double, double) q,
        double k,
      ) => (
        p.$1 + (q.$1 - p.$1) * k,
        p.$2 + (q.$2 - p.$2) * k,
        p.$3 + (q.$3 - p.$3) * k,
      );
      final o = ((m.seed * 0.1173) % 1 * 40, (m.seed * 0.2919) % 1 * 40);
      blurred(10, () {
        final cell = Size(w * 1.1 / cw, h * 1.1 / ch);
        for (var y = 0; y < ch; y++) {
          for (var x = 0; x < cw; x++) {
            final u = x / cw, v = y / ch;
            final (q, f, r) = _silkAt(
              u * 0.85 + o.$1,
              v * (h / w) * 0.85 + o.$2,
              t,
            );
            var col = mixLab(lab[0], lab[1], v);
            col = mixLab(col, lab[3], _smoothstep(0.35, 0.8, q) * 0.55);
            col = mixLab(
              col,
              lab[2],
              _smoothstep(0.35, 0.85, f) * (light ? 0.85 : 0.75),
            );
            col = mixLab(col, lab[4], _smoothstep(0.4, 0.9, r) * 0.4);
            canvas.drawRect(
              Rect.fromLTWH(
                -w * 0.05 + x * cell.width,
                -h * 0.05 + y * cell.height,
                cell.width + 1,
                cell.height + 1,
              ),
              Paint()..color = Color(fromOklab(col.$1, col.$2, col.$3)),
            );
          }
        }
      });
    case GroundPattern.ribbons:
      blurred(6, () {
        for (var i = 0; i < 4; i++) {
          final y0 = h * (0.2 + 0.2 * i), th = h * 0.05;
          final path = Path();
          for (var x = 0.0; x <= 1.0001; x += 0.04) {
            final y = y0 + h * 0.07 * math.sin(x * 5 + t * 0.7 + i);
            x == 0 ? path.moveTo(w * x, y) : path.lineTo(w * x, y);
          }
          for (var x = 1.0; x >= -0.0001; x -= 0.04) {
            path.lineTo(
              w * x,
              y0 + th + h * 0.07 * math.sin(x * 5 + t * 0.7 + i + 0.6),
            );
          }
          path.close();
          canvas.drawPath(
            path,
            Paint()..color = fade(c[i % 3], light ? 0.45 : 0.35),
          );
        }
      });
    case GroundPattern.rays:
      blurred(10, () {
        canvas
          ..save()
          ..translate(w * 0.5, -h * 0.08);
        for (var i = 0; i < 7; i++) {
          final a = -0.9 + i * 0.3 + 0.12 * math.sin(t * 0.5 + i);
          final col = c[i % 3];
          canvas
            ..save()
            ..rotate(a);
          final beam = Path()
            ..moveTo(-w * 0.02, 0)
            ..lineTo(w * 0.02, 0)
            ..lineTo(w * 0.12, h * 1.3)
            ..lineTo(-w * 0.12, h * 1.3)
            ..close();
          canvas
            ..drawPath(
              beam,
              Paint()
                ..shader = ui.Gradient.linear(Offset.zero, Offset(0, h * 1.2), [
                  // The palette's colours, never white (see sweep).
                  fade(col, light ? 0.5 : 0.35),
                  fade(col, 0),
                ]),
            )
            ..restore();
        }
        canvas.restore();
      });
    case GroundPattern.studio:
      // A seamless sweep: the wall (the gradient's top) curves into the
      // floor (its bottom) at the horizon, shaded a little darker as it
      // comes forward; a soft white key light drifts slowly across the
      // wall, a bounce lifts the floor, and the corners fall off as a lens
      // shows them. Its colours are the room's, not the brand's.
      final hz = h * 0.64;
      final floor = Color.lerp(
        bottom,
        const Color(0xFF000000),
        light ? 0.07 : 0.2,
      )!;
      canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, hz - h * 0.14),
            Offset(0, h),
            [fade(bottom, 0), bottom, floor],
            const [0, 0.32, 1],
          ),
      );
      final key = Color.lerp(top, const Color(0xFFFFFFFF), light ? 0.9 : 0.35)!;
      glow(
        w * (0.3 + 0.1 * math.sin(t * 0.11)),
        h * (0.26 + 0.03 * math.cos(t * 0.08)),
        big * 0.7,
        key,
        light ? 0.85 : 0.22,
      );
      glow(w * 0.5, hz + h * 0.08, big * 0.45, key, light ? 0.35 : 0.1);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(w * 0.5, h * 0.45),
            big * 0.85,
            [
              const Color(0x00000000),
              const Color(0x00000000),
              Color.fromRGBO(0, 0, 0, light ? 0.12 : 0.4),
            ],
            const [0, 0.5, 1],
          ),
      );
    case GroundPattern.horizon:
      // A planet far larger than the frame rises a little and settles; its
      // lit edge (the first colour) glows, its body a shade of the ground.
      final rise = 0.015 * math.sin(t * 0.25);
      final r = big * 1.35;
      final centre = Offset(w * 0.5, h * (0.66 - rise) + r);
      glow(centre.dx, centre.dy - r, big * 0.55, c[0], light ? 0.4 : 0.55);
      canvas
        ..drawCircle(
          centre,
          r,
          Paint()
            ..shader =
                ui.Gradient.radial(centre - Offset(0, r * 0.6), r * 1.2, [
                  light
                      ? Color.lerp(top, const Color(0xFF000000), 0.04)!
                      : fade(c[1], 0.35),
                  light
                      ? Color.lerp(bottom, const Color(0xFF000000), 0.06)!
                      : fade(bottom, 1),
                ]),
        )
        ..drawCircle(
          centre,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1.5, w / 260)
            ..color = fade(c[0], light ? 0.7 : 0.9)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma(1.2)),
        )
        ..drawCircle(
          centre,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = w / 40
            ..color = fade(
              c[0],
              (light ? 0.18 : 0.3) + 0.08 * math.sin(t * 0.7),
            )
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma(10)),
        );
    case GroundPattern.edge:
      // A fine grid of dots in the ink, and the frame's bottom edge lit in
      // the first colour, breathing; a fainter second colour at the top.
      final dot = Paint()..color = ink.withValues(alpha: light ? 0.1 : 0.14);
      final step = w / 54, rr = math.max(0.7, w / 900);
      for (var y = step / 2; y < h; y += step) {
        for (var x = step / 2; x < w; x += step) {
          canvas.drawCircle(Offset(x, y), rr, dot);
        }
      }
      final k = 0.75 + 0.25 * math.sin(t * 0.6);
      // The glow over the whole frame, fading out before any edge of it,
      // so nothing cuts it.
      canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(w * 0.5, h * 1.1),
            math.max(w, h * 0.45),
            [fade(c[0], (light ? 0.45 : 0.75) * k), fade(c[0], 0)],
          ),
      );
      glow(w * 0.8, -h * 0.05, big * 0.4, c[1], light ? 0.25 : 0.2);
    case GroundPattern.corners:
      final k = 0.5 + 0.5 * math.sin(t * 0.45);
      glow(
        w * (0.02 + 0.03 * math.sin(t * 0.2)),
        h * 0.02,
        big * (0.62 + 0.06 * k),
        c[0],
        light ? 0.55 + 0.12 * k : 0.4 + 0.1 * k,
      );
      glow(
        w * (0.98 - 0.03 * math.cos(t * 0.17)),
        h * 0.98,
        big * (0.6 + 0.06 * (1 - k)),
        c[1],
        light ? 0.55 + 0.12 * (1 - k) : 0.4 + 0.1 * (1 - k),
      );
    case GroundPattern.tiles:
      // Square glass tiles across the frame; a slow wave runs through them
      // and the tiles it passes fill with the colours.
      final n = 7, side = w / n;
      final edge = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, w / 500)
        ..color = ink.withValues(alpha: light ? 0.07 : 0.1);
      final fill = Paint()..color = ink.withValues(alpha: light ? 0.025 : 0.04);
      final rows = (h / side).ceil();
      final r = _Lcg(m.seed);
      for (var y = 0; y < rows; y++) {
        for (var x = 0; x < n; x++) {
          final cell = RRect.fromRectAndRadius(
            Rect.fromLTWH(x * side, y * side, side, side).deflate(side * 0.06),
            Radius.circular(side * 0.14),
          );
          canvas
            ..drawRRect(cell, fill)
            ..drawRRect(cell, edge);
          final chosen = r.next() < 0.18;
          if (!chosen) continue;
          final wave = math.sin(t * 0.5 - (x + y) * 0.55 + r.next() * 6);
          final a = math.max(0.0, wave);
          if (a <= 0) continue;
          canvas.drawRRect(
            cell,
            Paint()..color = fade(c[(x + y) % 3], (light ? 0.5 : 0.6) * a * a),
          );
        }
      }
    case GroundPattern.bloom:
      // A small orb glowing on the dark gradient, breathing; as it blooms
      // it grows past the frame's corners, its own gradient (the first
      // moving colour at its heart, the others round it) the new ground.
      final k = m.change;
      final diag = math.sqrt(w * w + h * h);
      final centre = Offset(w * 0.5, h * 0.46);
      final small = w * 0.11 * (1 + 0.05 * math.sin(t * 1.3));
      final r = small + (diag * 0.95 - small) * k;
      glow(centre.dx, centre.dy, r * 2.4, c[0], 0.32 * (1 - k));
      canvas.drawCircle(
        centre,
        r,
        Paint()
          ..shader = ui.Gradient.radial(
            centre,
            r,
            [c[0], c[1], c[2], fade(c[2], k)],
            const [0, 0.45, 0.82, 1],
          ),
      );
      if (k > 0) {
        // Once open, the light act's colours wander slowly.
        for (var i = 0; i < 2; i++) {
          glow(
            w * (0.25 + 0.5 * i + 0.1 * math.sin(t * 0.21 + i * 2)),
            h * (0.2 + 0.6 * i + 0.06 * math.cos(t * 0.17 + i)),
            big * 0.5,
            c[1 + i],
            0.45 * k,
          );
        }
      }
    case GroundPattern.sky:
      // Soft clouds of the lighter tones drifting slowly across a
      // saturated sky, each at its own height and pace.
      blurred(26, () {
        final r = _Lcg(m.seed);
        for (var i = 0; i < 6; i++) {
          final pace = 0.018 + r.next() * 0.02;
          final x = ((r.next() + t * pace) % 1.6) - 0.3;
          final y = 0.08 + i * 0.16 + (r.next() - 0.5) * 0.06;
          final cw = w * (0.55 + r.next() * 0.45),
              ch = h * (0.06 + r.next() * 0.06);
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset(w * x, h * y),
              width: cw,
              height: ch,
            ),
            Paint()..color = fade(c[i % 3], light ? 0.55 : 0.45),
          );
        }
      });
    case GroundPattern.frost:
      // Pale colours blurred under frosted glass, barely moving: three
      // wide glows, a white veil, and the glass's fine speckle.
      blurred(40, () {
        for (var i = 0; i < 3; i++) {
          final a = t * 0.05 + i * 2.1;
          canvas.drawCircle(
            Offset(
              w * (0.5 + 0.32 * math.cos(a)),
              h * (0.5 + 0.28 * math.sin(a * 0.8)),
            ),
            big * 0.42,
            Paint()..color = fade(c[i], light ? 0.95 : 0.6),
          );
        }
      });
      canvas.drawRect(
        rect,
        Paint()..color = Color.fromRGBO(255, 255, 255, light ? 0.14 : 0.05),
      );
      final speck = _Lcg(m.seed * 31 + 1);
      final dot = math.max(0.6, w / 600);
      for (var i = 0; i < 900; i++) {
        canvas.drawCircle(
          Offset(w * speck.next(), h * speck.next()),
          dot * (0.6 + speck.next()),
          Paint()
            ..color = Color.fromRGBO(
              255,
              255,
              255,
              (light ? 0.1 : 0.05) + speck.next() * 0.15,
            ),
        );
      }
    case GroundPattern.set:
      // A small built set, lit softly from the upper left: the wall (the
      // gradient's top) meets a floor (its bottom) at the horizon; an arch
      // stands behind the middle, a sphere to the left, and a round plinth
      // under where the phone stands. Each is shaded as a solid from the
      // moving colours (its body, its shade, its light).
      final hz = h * 0.64;
      final body = c[0], shade = c[1], lit = c[2];
      final sway = 0.04 * math.sin(t * 0.12);
      canvas.drawRect(
        Rect.fromLTRB(0, hz, w, h),
        Paint()
          ..shader = ui.Gradient.linear(Offset(0, hz), Offset(0, h), [
            Color.lerp(bottom, lit, 0.25)!,
            Color.lerp(bottom, shade, 0.25)!,
          ]),
      );
      // The arch: a tall rounded doorway, lit on its left.
      final arch = Rect.fromLTWH(w * 0.22, hz - h * 0.5, w * 0.56, h * 0.5);
      final archPath = Path()
        ..addRRect(
          RRect.fromRectAndCorners(
            arch,
            topLeft: Radius.circular(arch.width / 2),
            topRight: Radius.circular(arch.width / 2),
          ),
        );
      canvas
        ..drawOval(
          Rect.fromCenter(
            center: Offset(w * 0.5, hz),
            width: arch.width * 1.15,
            height: h * 0.035,
          ),
          Paint()
            ..color = fade(shade, 0.35)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma(8)),
        )
        ..drawPath(
          archPath,
          Paint()
            ..shader = ui.Gradient.linear(
              arch.centerLeft,
              arch.centerRight,
              [lit, body, Color.lerp(body, shade, 0.6)!],
              [0, 0.45 + sway, 1],
            ),
        );
      // The sphere, to the left on the floor.
      final sc = Offset(w * 0.16, hz + h * 0.02);
      final sr = w * 0.085;
      canvas
        ..drawOval(
          Rect.fromCenter(
            center: sc + Offset(sr * 0.5, sr * 0.95),
            width: sr * 2.4,
            height: sr * 0.5,
          ),
          Paint()
            ..color = fade(shade, 0.45)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma(6)),
        )
        ..drawCircle(
          sc,
          sr,
          Paint()
            ..shader = ui.Gradient.radial(
              sc - Offset(sr * 0.35, sr * 0.4),
              sr * 1.5,
              [lit, body, shade],
              const [0, 0.5, 1],
            ),
        );
      // The plinth: a low round step under the middle of the frame.
      final top = Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.8),
        width: w * 0.66,
        height: h * 0.05,
      );
      final side = h * 0.035;
      canvas
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(
              top.left,
              top.center.dy,
              top.right,
              top.center.dy + side,
            ),
            Radius.circular(top.height / 2),
          ),
          Paint()..color = shade,
        )
        ..drawOval(top.shift(Offset(0, side)), Paint()..color = shade)
        ..drawOval(
          top,
          Paint()
            ..shader = ui.Gradient.linear(top.centerLeft, top.centerRight, [
              lit,
              body,
            ]),
        );
    case GroundPattern.stage:
      // A bright edge of light across the lower frame: a white core on a
      // glow of the first moving colour, its light rising into the
      // gradient above and reflected, fainter, on the dark floor below.
      final y = h * 0.7;
      final k = 0.85 + 0.15 * math.sin(t * 0.5);
      canvas
        ..drawRect(
          Rect.fromLTRB(0, y - h * 0.4, w, y),
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(0, y - h * 0.4),
              Offset(0, y),
              [fade(c[0], 0), fade(c[0], 0.55 * k)],
            ),
        )
        ..drawRect(
          Rect.fromLTRB(0, y, w, h),
          Paint()
            ..shader = ui.Gradient.linear(Offset(0, y), Offset(0, h), [
              fade(c[1], 0.45 * k),
              Color.lerp(bottom, const Color(0xFF000000), 0.5)!,
            ]),
        )
        ..drawRect(
          Rect.fromLTRB(0, y - h * 0.012, w, y + h * 0.012),
          Paint()
            ..color = fade(c[2], 0.9 * k)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma(9)),
        )
        ..drawRect(
          Rect.fromLTRB(
            0,
            y - math.max(1, w / 400),
            w,
            y + math.max(1, w / 400),
          ),
          Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.95),
        );
    case GroundPattern.split:
      // A block of the first colour down the left third; a soft light
      // slides down it, and its edge casts a faint shade on the rest.
      final edgeX = w * 0.34;
      final block = Rect.fromLTRB(0, 0, edgeX, h);
      canvas
        ..drawRect(
          Rect.fromLTRB(edgeX, 0, edgeX + w * 0.05, h),
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(edgeX, 0),
              Offset(edgeX + w * 0.05, 0),
              [
                Color.fromRGBO(0, 0, 0, light ? 0.06 : 0.2),
                const Color(0x00000000),
              ],
            ),
        )
        ..drawRect(block, Paint()..color = fade(c[0], 1))
        ..save()
        ..clipRect(block);
      final y = h * (((t * 0.07) % 1.4) - 0.2);
      canvas
        ..drawRect(
          block,
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(0, y - h * 0.25),
              Offset(0, y + h * 0.25),
              [
                const Color(0x00FFFFFF),
                const Color(0x26FFFFFF),
                const Color(0x00FFFFFF),
              ],
              const [0, 0.5, 1],
            ),
        )
        ..restore();
  }
}

/// The editor's random numbers (`rng` in the page), so a seed picks the same
/// bokeh in both.
class _Lcg {
  int _s;
  _Lcg(int seed) : _s = seed & 0xFFFFFFFF;
  double next() {
    _s = (_s * 1664525 + 1013904223) & 0xFFFFFFFF;
    return _s / 4294967296;
  }
}
