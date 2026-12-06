// The browser's own video encoder (WebCodecs), fed the page's canvas.
//
// Why: a frame read back as a picture is copied off the GPU into memory
// (`toImage`, then `toByteData`), about 18 ms of a 1080 x 1920 frame's 50,
// and then sent to the command as 8 MB of pixels. The frame is already on
// the GPU as the page's canvas, and the browser's encoder takes a canvas as
// it is: half a millisecond. What comes back is H.264, which the command
// puts in the MP4 as it is.
//
// Only for a browser: this file imports dart:js_interop.
import 'dart:js_interop';
import 'dart:typed_data';

@JS('eval')
external JSAny? _eval(JSString code);

@JS('blaqPageEncoder')
external _Js? get _js;

extension type _Js._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> nextPresent();
  external JSPromise<JSString> start(int w, int h, int fps, int bitrate);
  external void fromCanvas(int n);
  external void fromPixels(int n, JSUint8Array rgba);
  external JSUint8Array take();
  external JSPromise<JSAny?> flush();
  external void stop();
  external JSPromise<JSUint8Array> read();
  external int get queue;
  external int get presents;
  external int get canvases;
  external int get canvasWidth;
  external int get canvasHeight;
  external JSString? get err;
}

// Kept as JavaScript: it replaces a method of a browser type, and makes
// objects (a VideoEncoder, a VideoFrame) whose every call would otherwise
// need a binding written here.
const _source = r'''
(function () {
  if (window.blaqPageEncoder) return;
  const cap = {chunks: [], bytes: 0, err: null, presents: 0, canvas: null,
    seen: new Set(), waiters: [], enc: null, w: 0, h: 0, fps: 30};
  // Every frame Flutter shows goes to its canvas through this call.
  const proto = ImageBitmapRenderingContext.prototype;
  const present = proto.transferFromImageBitmap;
  proto.transferFromImageBitmap = function (bitmap) {
    present.call(this, bitmap);
    cap.canvas = this.canvas;
    cap.seen.add(this.canvas);
    cap.presents++;
    const waiters = cap.waiters;
    cap.waiters = [];
    for (const done of waiters) done();
  };
  cap.nextPresent = () => new Promise((done) => cap.waiters.push(done));
  Object.defineProperty(cap, 'canvases', {get: () => cap.seen.size});
  Object.defineProperty(cap, 'canvasWidth',
    {get: () => cap.canvas ? cap.canvas.width : 0});
  Object.defineProperty(cap, 'canvasHeight',
    {get: () => cap.canvas ? cap.canvas.height : 0});
  Object.defineProperty(cap, 'queue',
    {get: () => cap.enc ? cap.enc.encodeQueueSize : 0});
  // '' when the encoder is started, else why it cannot be.
  cap.start = async function (w, h, fps, bitrate) {
    if (typeof VideoEncoder === 'undefined' || typeof VideoFrame === 'undefined') {
      return 'this browser has no video encoder (WebCodecs)';
    }
    const config = {codec: 'avc1.640033', width: w, height: h, framerate: fps,
      bitrate: bitrate, avc: {format: 'annexb'},
      hardwareAcceleration: 'prefer-hardware'};
    try {
      const answer = await VideoEncoder.isConfigSupported(config);
      if (!answer.supported) {
        return 'this browser has no hardware H.264 encoder for ' + w + 'x' + h;
      }
    } catch (e) {
      return String(e);
    }
    cap.chunks = []; cap.bytes = 0; cap.err = null;
    cap.enc = new VideoEncoder({
      output: (chunk) => {
        const bytes = new Uint8Array(chunk.byteLength);
        chunk.copyTo(bytes);
        cap.chunks.push(bytes);
        cap.bytes += bytes.length;
      },
      error: (e) => { cap.err = String(e); }});
    cap.enc.configure(config);
    cap.w = w; cap.h = h; cap.fps = fps;
    return '';
  };
  const encode = function (frame, n) {
    cap.enc.encode(frame, {keyFrame: n % (cap.fps * 2) === 0});
    frame.close();
  };
  const times = (n) => ({timestamp: Math.round(n * 1e6 / cap.fps),
    duration: Math.round(1e6 / cap.fps)});
  const rect = () => ({x: 0, y: 0, width: cap.w, height: cap.h});
  cap.fromCanvas = function (n) {
    encode(new VideoFrame(cap.canvas, {...times(n), visibleRect: rect()}), n);
  };
  cap.fromPixels = function (n, rgba) {
    encode(new VideoFrame(rgba, {...times(n), format: 'RGBA',
      codedWidth: cap.w, codedHeight: cap.h}), n);
  };
  // Each chunk (a frame) as its length, four bytes big-endian, and its
  // bytes: the command stamps each frame with its time.
  cap.take = function () {
    const out = new Uint8Array(cap.bytes + 4 * cap.chunks.length);
    const view = new DataView(out.buffer);
    let at = 0;
    for (const bytes of cap.chunks) {
      view.setUint32(at, bytes.length);
      out.set(bytes, at + 4);
      at += 4 + bytes.length;
    }
    cap.chunks = []; cap.bytes = 0;
    return out;
  };
  cap.flush = async function () { await cap.enc.flush(); cap.enc.close(); cap.enc = null; };
  cap.stop = function () {
    if (cap.enc) { try { cap.enc.close(); } catch (e) {} }
    cap.enc = null; cap.chunks = []; cap.bytes = 0;
  };
  cap.read = async function () {
    const frame = new VideoFrame(cap.canvas, {timestamp: 0, visibleRect: rect()});
    const out = new Uint8Array(cap.w * cap.h * 4);
    await frame.copyTo(out, {format: 'RGBA'});
    frame.close();
    return out;
  };
  window.blaqPageEncoder = cap;
})()
''';

/// Why the page cannot encode its own canvas: the film is drawn the other
/// way, each frame read back and sent to the command.
class PageEncoderUnavailable implements Exception {
  /// With [why], in words for the render's log.
  PageEncoderUnavailable(this.why);

  /// Why.
  final String why;

  @override
  String toString() => why;
}

/// The page's canvas, watched: every frame Flutter shows is counted, so a
/// frame can be waited for, and the canvas it lands on is known without
/// looking for it in the page.
abstract final class PageCanvas {
  static _Js get _it {
    if (_js == null) _eval(_source.toJS);
    return _js!;
  }

  /// Starts watching. Before the first frame that is to be waited for.
  static void watch() => _it;

  /// Completes when the next frame is on the canvas.
  static Future<void> nextShown() => _it.nextPresent().toDart;

  /// How many frames have been shown since [watch].
  static int get shown => _it.presents;

  /// How many canvases Flutter has drawn on: more than one where the app
  /// shows a platform view, which splits the picture over several.
  static int get count => _it.canvases;

  /// The canvas's size in pixels; zero by zero before a frame is shown.
  static (int, int) get size => (_it.canvasWidth, _it.canvasHeight);
}

/// The browser's H.264 encoder, taking frames from the page's canvas (or,
/// for a frame the canvas may not show whole, from pixels read back).
class PageEncoder {
  PageEncoder._(this.width, this.height, this.fps, this.bitrate);

  /// The frame's size, in pixels: the canvas's top left corner.
  final int width, height;

  /// Frames a second.
  final int fps;

  /// Bits a second asked of the encoder.
  final int bitrate;

  /// Bits for each pixel of each frame: 20 megabits a second for 1080 x
  /// 1920 at 30 frames a second. Measured on a 30-second film against a
  /// near-lossless encode of the same frames, this kept as it is scores
  /// 52.5 dB (worst frame 48.5), above FFmpeg's x264 at CRF 18 from the
  /// pixels (49.6, worst 45.5) at four times the size; 6 Mbps falls below
  /// it (48.4, worst 43.9) and 40 Mbps adds 2 dB for twice the size.
  static const bitsPerPixel = 0.32;

  /// The bitrate asked for a film of [width] by [height] at [fps].
  static int bitrateFor(int width, int height, int fps) {
    final bits = (bitsPerPixel * width * height * fps).round();
    return bits < 2000000 ? 2000000 : bits;
  }

  /// Starts the encoder for frames of [width] by [height] at [fps]. Throws
  /// [PageEncoderUnavailable] where the browser has none: no WebCodecs, or
  /// no hardware H.264 encoder at this size (a software one is slower than
  /// reading frames back).
  static Future<PageEncoder> start({
    required int width,
    required int height,
    required int fps,
  }) async {
    final bitrate = bitrateFor(width, height, fps);
    final String why;
    try {
      why = (await PageCanvas._it.start(width, height, fps, bitrate).toDart)
          .toDart;
    } on Object catch (e) {
      throw PageEncoderUnavailable('$e');
    }
    if (why.isNotEmpty) throw PageEncoderUnavailable(why);
    return PageEncoder._(width, height, fps, bitrate);
  }

  _Js get _it => PageCanvas._it;

  void _check() {
    if (_it.err case final e?) throw StateError('the encoder: ${e.toDart}');
  }

  /// Encodes frame [n] from what the canvas shows now.
  void addCanvas(int n) {
    _check();
    _it.fromCanvas(n);
  }

  /// Encodes frame [n] from [rgba], `width x height x 4` bytes.
  void addPixels(int n, Uint8List rgba) {
    _check();
    _it.fromPixels(n, rgba.toJS);
  }

  /// How many frames the encoder has still to encode.
  int get waiting => _it.queue;

  /// The H.264 encoded since the last call, in order: each frame as a
  /// 4-byte big-endian length and its Annex B bytes.
  Uint8List take() => _it.take().toDart;

  /// What the canvas shows now, as `width x height x 4` bytes of RGBA: for
  /// a check against the frame read back.
  Future<Uint8List> readCanvas() async => (await _it.read().toDart).toDart;

  /// Encodes what is left; [take] then has the end of the stream.
  Future<void> finish() async {
    await _it.flush().toDart;
    _check();
  }

  /// Stops the encoder and drops what it has.
  void stop() => _it.stop();
}
