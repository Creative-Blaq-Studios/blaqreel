import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'mpeg_ts.dart';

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
  /// the clock spike (spikes/clock): about 30 ms for a 1280×720 frame.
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

/// Puts an H.264 stream (Annex B, no B-frames: what a browser's own
/// encoder writes) into an MP4 as it arrives, as it is: no encoding beside
/// the drawing, which would slow it. The stream is encoded at a high
/// bitrate (see `PageEncoder.bitsPerPixel`), so the clip is larger than
/// one FFmpeg encodes from pixels, and closer to the frames drawn.
///
/// The clip is written once: with the film's sound beside the frames when
/// it is mixed in time (the mix is done while the frames are drawn), and
/// with room kept at its head for the index, so nothing is moved or laid
/// in afterwards. A film is large, and each pass over it costs as long as
/// the disk takes to write it.
class StreamEncoder {
  StreamEncoder._(this.path, this._started, this._errors, int fps)
    : _ts = MpegTsWriter(fps);

  /// Where the clip is written.
  final String path;

  final Future<Process> _started;
  final StringBuffer _errors;

  /// Whether the clip carries the sound: known once FFmpeg has started.
  bool get withSound => _withSound;
  var _withSound = false;

  /// The tags a clip made from pixels carries ([colorFilter]: BT.709
  /// primaries, transfer and matrix, video range), set in the stream
  /// itself: a browser encodes a canvas as BT.709 at video range but tags
  /// it with sRGB's transfer.
  static const streamTags =
      'h264_metadata=colour_primaries=1:transfer_characteristics=1:'
      'matrix_coefficients=1:video_full_range_flag=0';

  /// Bytes kept at the clip's head for its index, for [frames] frames
  /// and [seconds] of sound: about five times what it takes (17 KB for
  /// 900 frames and 30 s of sound). Too little, and the clip cannot be
  /// finished.
  static int indexRoom(int frames, double seconds) =>
      65536 + 32 * (frames + (seconds * 48000 / 1024).ceil());

  /// Starts writing an MP4 to [path] from a stream of [frames] frames at
  /// [fps]. FFmpeg starts once [sound] gives the mix to lay beside them (a
  /// WAV), or null for none; what arrives before is kept until then.
  ///
  /// The frames reach FFmpeg as a transport stream, each with its time
  /// (see [MpegTsWriter]): from bare H.264 it could not tell how far the
  /// frames had got, held the sound back and wrote the last ten seconds
  /// of frames only at the end.
  static StreamEncoder start(
    String path, {
    required int fps,
    required int frames,
    String ffmpeg = 'ffmpeg',
    Future<String?>? sound,
  }) {
    File(path).parent.createSync(recursive: true);
    final errors = StringBuffer();
    late final StreamEncoder e;
    Future<Process> begin() async {
      final wav = await (sound ?? Future<String?>.value());
      e._withSound = wav != null;
      final p = await Process.start(ffmpeg, [
        '-y',
        '-loglevel', 'error', //
        '-f', 'mpegts',
        '-i', 'pipe:0',
        if (wav != null) ...['-i', wav, '-map', '0:v', '-map', '1:a'],
        '-c:v', 'copy',
        '-bsf:v', streamTags,
        // And on the clip, which takes its tags from these, not the stream.
        '-color_primaries', 'bt709',
        '-color_trc', 'bt709',
        '-colorspace', 'bt709',
        '-color_range', 'tv',
        // As the sound is laid in every lane (`muxArgs`).
        if (wav != null) ...['-c:a', 'aac', '-b:a', '192k', '-ar', '48000'],
        '-moov_size', '${indexRoom(frames, frames / fps)}',
        '-bitexact',
        path,
      ]);
      p.stdout.drain<void>().ignore();
      p.stderr.transform(utf8.decoder).listen(errors.write);
      return p;
    }

    return e = StreamEncoder._(path, begin(), errors, fps);
  }

  final MpegTsWriter _ts;

  // The start of a frame not yet all here.
  var _part = Uint8List(0);

  // The whole frames in [framed] (after what was left of the last), as
  // transport stream packets.
  Uint8List _wrap(Uint8List framed) {
    final bytes = _part.isEmpty
        ? framed
        : (BytesBuilder(copy: false)
                ..add(_part)
                ..add(framed))
              .takeBytes();
    final d = ByteData.sublistView(bytes);
    final out = BytesBuilder(copy: false);
    var at = 0;
    while (at + 4 <= bytes.length) {
      final n = d.getUint32(at);
      if (at + 4 + n > bytes.length) break;
      out.add(_ts.frame(Uint8List.sublistView(bytes, at + 4, at + 4 + n)));
      at += 4 + n;
    }
    _part = Uint8List.fromList(Uint8List.sublistView(bytes, at));
    return out.takeBytes();
  }

  late Future<void> _writing = _started;

  /// FFmpeg, once it has started: for stopping it when the render fails.
  Future<Process> get started => _started;

  /// Writes the next [bytes] of the stream: frames in order, each a
  /// 4-byte big-endian length and its H.264 (Annex B), as the page sends
  /// them; a frame may be split between calls. Returns once they are with
  /// FFmpeg (or kept, before it starts).
  Future<void> add(Uint8List bytes) {
    final packets = _wrap(bytes);
    final last = _writing;
    return _writing = last.then((_) async {
      final p = await _started;
      p.stdin.add(packets);
      return p.stdin.flush();
    });
  }

  /// How many whole frames have been given.
  int get frames => _ts.frames;

  /// Finishes the clip; throws with FFmpeg's errors if it failed.
  Future<void> close() async {
    await _writing;
    if (_part.isNotEmpty) {
      throw StateError('the stream ended inside a frame');
    }
    final p = await _started;
    await p.stdin.close();
    final code = await p.exitCode;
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
