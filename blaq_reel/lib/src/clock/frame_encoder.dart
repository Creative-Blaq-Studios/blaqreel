import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

/// What a [FrameEncoder] writes.
enum ClipFormat {
  /// H.264 in an MP4, 4:2:0, BT.709: plays everywhere. No transparency.
  h264,

  /// ProRes 4444 with alpha in a MOV: see-through, for editors (Final Cut,
  /// Premiere, Resolve, After Effects). Large.
  proRes4444,

  /// VP9 with alpha in a WebM: see-through, for the web. Small.
  vp9Alpha,
}

/// Whether [format] keeps transparency: frames for it should be captured
/// with straight (not premultiplied) alpha.
bool keepsAlpha(ClipFormat format) => format != ClipFormat.h264;

/// The filter every clip is encoded through: RGB to BT.709 at video range,
/// tagged as such.
const colorFilter =
    'scale=out_color_matrix=bt709:out_range=tv,'
    'setparams=color_primaries=bt709:color_trc=bt709:colorspace=bt709:'
    'range=tv';

/// FFmpeg's encoder arguments for [format], `-c:v` included. [preset] is
/// libx264's speed/size trade (`slow` for finals, `veryfast` for looks).
List<String> encoderArgs(
  ClipFormat format, {
  int crf = 18,
  String preset = 'medium',
}) => switch (format) {
  ClipFormat.h264 => [
    '-c:v', 'libx264', //
    '-preset', preset,
    '-crf', '$crf',
    '-profile:v', 'high',
    '-pix_fmt', 'yuv420p',
    '-colorspace', 'bt709',
    '-color_primaries', 'bt709',
    '-color_trc', 'bt709',
    '-color_range', 'tv',
    '-movflags', '+faststart',
  ],
  ClipFormat.proRes4444 => [
    '-c:v', 'prores_ks', //
    '-profile:v', '4444',
    '-pix_fmt', 'yuva444p10le',
    '-alpha_bits', '16',
    '-vendor', 'apl0',
  ],
  ClipFormat.vp9Alpha => [
    '-c:v', 'libvpx-vp9', //
    '-pix_fmt', 'yuva420p',
    '-crf', '24',
    '-b:v', '0',
    '-auto-alt-ref', '0',
  ],
};

/// How frames reach FFmpeg.
enum FrameTransport {
  /// Through FFmpeg's stdin, written by this isolate's `IOSink`, the next
  /// frame drawn while the last one is written. The faster of the two in
  /// the spike (docs/step1/clock.md): about 30 ms for a 1280×720 frame.
  stdin,

  /// Through a named pipe that a second isolate writes with blocking
  /// writes. Tried to take the writing off this isolate; measured slower
  /// (the capture's readback went from ~13 ms to ~130 ms a frame, likely
  /// the main isolate waiting at GC safepoints on the blocked writer).
  fifo,
}

/// Pipes frames to FFmpeg as raw RGBA, one after another, and writes a
/// clip: the way `ReelRenderer` encodes, outside a test.
class FrameEncoder {
  final Process _process;
  final StringBuffer _errors;
  final _FifoWriter? _fifo;

  /// Where the clip is written.
  final String path;

  /// The frame size, in pixels.
  final int width, height;

  /// Frames written so far.
  int get frames => _frames;
  int _frames = 0;

  FrameEncoder._(
    this._process,
    this._errors,
    this._fifo,
    this.path,
    this.width,
    this.height,
  );

  /// Starts FFmpeg writing [format] to [path] from frames of [width]×[height]
  /// at [fps].
  static Future<FrameEncoder> start(
    String path, {
    required int width,
    required int height,
    required int fps,
    ClipFormat format = ClipFormat.h264,
    String ffmpeg = 'ffmpeg',
    int crf = 18,
    String preset = 'medium',
    FrameTransport transport = FrameTransport.stdin,
    List<String> extraArgs = const [],
  }) async {
    File(path).parent.createSync(recursive: true);
    String? fifoPath;
    if (transport == FrameTransport.fifo) {
      final dir = Directory.systemTemp.createTempSync('blaq_reel_frames');
      fifoPath = '${dir.path}/frames.rgba';
      final made = await Process.run('mkfifo', [fifoPath]);
      if (made.exitCode != 0) {
        throw ProcessException('mkfifo', [fifoPath], '${made.stderr}');
      }
    }
    final errors = StringBuffer();
    final p = await Process.start(ffmpeg, [
      '-y',
      '-loglevel', 'error', //
      '-f', 'rawvideo',
      '-pix_fmt', 'rgba',
      '-s', '${width}x$height',
      '-framerate', '$fps',
      '-i', fifoPath ?? 'pipe:0',
      // RGB to BT.709 video range, and tagged so: without setparams the
      // primaries and transfer are left unknown even with -color_* set.
      '-vf', colorFilter, //
      ...encoderArgs(format, crf: crf, preset: preset),
      ...extraArgs,
      path,
    ]);
    p.stdout.drain<void>().ignore();
    p.stderr.transform(utf8.decoder).listen(errors.write);
    final fifo = fifoPath == null ? null : await _FifoWriter.open(fifoPath);
    if (fifo != null) unawaited(p.stdin.close());
    return FrameEncoder._(p, errors, fifo, path, width, height);
  }

  Future<void>? _writing;

  /// Writes one frame: `width × height × 4` bytes of RGBA. Returns once
  /// the frame before it has gone to FFmpeg, so the next frame can be drawn
  /// while this one is written: at most one frame waits.
  Future<void> add(Uint8List rgba) async {
    if (rgba.length != width * height * 4) {
      throw ArgumentError.value(
        rgba.length,
        'rgba',
        'not $width×$height×4 bytes',
      );
    }
    await _writing;
    final fifo = _fifo;
    if (fifo != null) {
      _writing = fifo.write(rgba);
    } else {
      _process.stdin.add(rgba);
      _writing = _process.stdin.flush();
    }
    _frames++;
  }

  /// Finishes the clip; throws with FFmpeg's errors if it failed.
  Future<void> close() async {
    await _writing;
    final fifo = _fifo;
    if (fifo != null) {
      await fifo.close();
    } else {
      await _process.stdin.close();
    }
    final code = await _process.exitCode;
    if (code != 0) {
      throw ProcessException('ffmpeg', const [], '$_errors', code);
    }
  }
}

/// A second isolate writing frames into a named pipe with blocking writes.
class _FifoWriter {
  _FifoWriter._(this._isolate, this._to, this._from, this._path);

  final Isolate _isolate;
  final SendPort _to;
  final StreamIterator<Object?> _from;
  final String _path;

  static Future<_FifoWriter> open(String path) async {
    final from = ReceivePort();
    final isolate = await Isolate.spawn(_main, (from.sendPort, path));
    final it = StreamIterator<Object?>(from);
    await it.moveNext();
    final to = it.current! as SendPort;
    // Opening the pipe waits for FFmpeg to open it for reading.
    await it.moveNext();
    return _FifoWriter._(isolate, to, it, path);
  }

  /// Writes [rgba]; completes once it is all in the pipe.
  Future<void> write(Uint8List rgba) async {
    _to.send(TransferableTypedData.fromList([rgba]));
    await _from.moveNext();
    final reply = _from.current;
    if (reply is String) throw StateError('frame writer: $reply');
  }

  Future<void> close() async {
    _to.send(null);
    await _from.moveNext();
    await _from.cancel();
    _isolate.kill();
    try {
      File(_path).parent.deleteSync(recursive: true);
    } on FileSystemException {
      // Left in the temp folder.
    }
  }

  static void _main((SendPort, String) args) {
    final (reply, path) = args;
    final inbox = ReceivePort();
    reply.send(inbox.sendPort);
    final out = File(path).openSync(mode: FileMode.writeOnly);
    reply.send(true);
    inbox.listen((m) {
      if (m is TransferableTypedData) {
        try {
          out.writeFromSync(m.materialize().asUint8List());
          reply.send(true);
        } on FileSystemException catch (e) {
          reply.send('$e');
        }
      } else {
        out.closeSync();
        reply.send(true);
        inbox.close();
      }
    });
  }
}
