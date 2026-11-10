// Encoding a film inside the render app, through macOS's own video encoder
// (AVAssetWriter, on the chip's media engine), in place of piping every
// frame's raw pixels into FFmpeg. A frame is handed over by address, its
// channels swapped into the encoder's buffer with Accelerate, and the
// hardware encodes it while the next frame is drawn. FFmpeg still lays the
// sound under the finished MP4 (a copy of the video, not a new encode).
//
// The Swift below is compiled once into a small library in the user's
// cache folder (`swiftc`, which the Mac path needs anyway, comes with
// Xcode) and opened with dart:ffi: no change to the app's runner, no
// rebuild of the app.
import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

import 'frame_encoder.dart';

/// What a render writes frames into: FFmpeg ([FrameEncoder]) or the
/// Mac's own encoder ([NativeClipEncoder]).
abstract interface class ClipWriter {
  /// Where the clip is written.
  String get path;

  /// What wrote it, in a word (`ffmpeg`, `native`).
  String get kind;

  /// Writes one frame: `width × height × 4` bytes of RGBA.
  Future<void> add(Uint8List rgba);

  /// Finishes the clip; throws if it failed.
  Future<void> close();

  /// What the writer measured, for the report (empty when nothing).
  Map<String, Object?> get stats;
}

/// Waits [d] of wall time, off the frame clock (whose zone holds timers
/// while a render steps it).
Future<void> _realWait(Duration d) {
  final done = Completer<void>();
  Zone.root.createTimer(d, done.complete);
  return done.future;
}

/// Which encoder a render uses for an H.264 film.
enum ClipEncoder {
  /// The Mac's own (VideoToolbox through AVAssetWriter), in the app.
  native,

  /// FFmpeg's libx264, fed raw frames through a pipe.
  ffmpeg;

  /// The encoder `BLAQ_REEL_ENCODER` names; null when unset or unknown.
  static ClipEncoder? parse(String? words) => switch (words?.trim()) {
    'native' => native,
    'ffmpeg' => ffmpeg,
    _ => null,
  };
}

// Found in the process once the library is open (dlopen makes its symbols
// global on macOS); leaf calls, so a frame is passed by its address.
@Native<Pointer<Void> Function(Pointer<Uint8>, Int32, Int32, Int32, Int32)>(
  symbol: 'blaq_reel_clip_open',
  isLeaf: true,
)
external Pointer<Void> _open(
  Pointer<Uint8> path,
  int w,
  int h,
  int fps,
  int bps,
);

@Native<Int32 Function(Pointer<Void>, Pointer<Uint8>, IntPtr)>(
  symbol: 'blaq_reel_clip_add',
  isLeaf: true,
)
external int _add(Pointer<Void> clip, Pointer<Uint8> rgba, int length);

@Native<Void Function(Pointer<Void>)>(
  symbol: 'blaq_reel_clip_finish',
  isLeaf: true,
)
external void _finish(Pointer<Void> clip);

@Native<Int32 Function(Pointer<Void>)>(
  symbol: 'blaq_reel_clip_state',
  isLeaf: true,
)
external int _state(Pointer<Void> clip);

@Native<Void Function(Pointer<Void>, Pointer<Double>)>(
  symbol: 'blaq_reel_clip_stats',
  isLeaf: true,
)
external void _stats(Pointer<Void> clip, Pointer<Double> out);

@Native<Void Function(Pointer<Void>)>(
  symbol: 'blaq_reel_clip_free',
  isLeaf: true,
)
external void _free(Pointer<Void> clip);

@Native<Int32 Function(Pointer<Uint8>, IntPtr)>(
  symbol: 'blaq_reel_clip_error',
  isLeaf: true,
)
external int _error(Pointer<Uint8> out, int size);

class _Lib {
  _Lib(this.library);

  /// Kept open for the process's life.
  final DynamicLibrary library;

  String lastError() {
    final buf = Uint8List(1024);
    final n = _error(buf.address, buf.length);
    return utf8.decode(buf.sublist(0, n.clamp(0, buf.length)));
  }
}

_Lib? _lib;
String? _libProblem;

/// The compiled library's path for this source: in the cache folder, named
/// by the source's hash, so a changed source is compiled afresh.
String nativeClipLibraryPath() {
  final home = Platform.environment['HOME'] ?? Directory.systemTemp.path;
  final hash = crypto.sha256
      .convert(utf8.encode(clipSwift))
      .toString()
      .substring(0, 12);
  return '$home/Library/Caches/blaq_reel/libblaq_reel_clip-$hash.dylib';
}

/// Compiles (once) and opens the encoder library; null with [problem] set
/// when it cannot be (not a Mac, no Swift compiler).
Future<bool> loadNativeClip({void Function(String)? log}) async {
  if (_lib != null) return true;
  if (_libProblem != null) return false;
  if (!Platform.isMacOS) {
    _libProblem = 'the Mac\'s encoder is only on macOS';
    return false;
  }
  final path = nativeClipLibraryPath();
  try {
    if (!File(path).existsSync()) {
      final dir = Directory(File(path).parent.path)
        ..createSync(recursive: true);
      final source = File('${dir.path}/blaq_reel_clip.swift')
        ..writeAsStringSync(clipSwift);
      final watch = Stopwatch()..start();
      final tmp = '$path.$pid.tmp';
      final r = await Process.run('xcrun', [
        'swiftc', '-O', '-emit-library', //
        '-module-name', 'BlaqReelClip',
        '-o', tmp,
        source.path,
      ]);
      if (r.exitCode != 0) {
        _libProblem = 'swiftc could not build the encoder: ${r.stderr}'.trim();
        return false;
      }
      File(tmp).renameSync(path);
      log?.call(
        'built the Mac encoder in ${watch.elapsedMilliseconds} ms: $path',
      );
    }
    _lib = _Lib(DynamicLibrary.open(path));
    return true;
  } on Object catch (e) {
    _libProblem = 'the Mac encoder would not load: $e';
    return false;
  }
}

/// Why [loadNativeClip] said no, or null.
String? get nativeClipProblem => _libProblem;

/// An H.264 MP4 written by the Mac's own encoder, in this process.
class NativeClipEncoder implements ClipWriter {
  NativeClipEncoder._(this._handle, this.path, this.width, this.height);

  final Pointer<Void> _handle;
  bool _closed = false;

  @override
  final String path;

  @override
  String get kind => 'native';

  /// The frame size, in pixels.
  final int width, height;

  /// Frames written so far.
  int get frames => _frames;
  int _frames = 0;

  /// Opens [path] for frames of [width]×[height] at [fps], at [bitrate]
  /// bits a second (null: about 0.12 bits a pixel a frame, 7.5 Mb/s at
  /// 1080×1920 and 30 fps). [loadNativeClip] must have said yes.
  static NativeClipEncoder open(
    String path, {
    required int width,
    required int height,
    required int fps,
    int? bitrate,
  }) {
    final lib = _lib;
    if (lib == null) throw StateError('loadNativeClip first');
    File(path).parent.createSync(recursive: true);
    final f = File(path);
    if (f.existsSync()) f.deleteSync();
    final name = Uint8List.fromList([...utf8.encode(path), 0]);
    final rate = bitrate ?? (width * height * fps * 0.12).round();
    final h = _open(name.address, width, height, fps, rate);
    if (h == nullptr) {
      throw ProcessException('AVAssetWriter', [path], lib.lastError());
    }
    return NativeClipEncoder._(h, path, width, height);
  }

  @override
  Future<void> add(Uint8List rgba) async {
    if (rgba.length != width * height * 4) {
      throw ArgumentError.value(rgba.length, 'rgba', 'not $width×$height×4');
    }
    if (_add(_handle, rgba.address, rgba.length) != 0) {
      throw ProcessException('AVAssetWriter', [path], _lib!.lastError());
    }
    _frames++;
  }

  /// Finishes the clip: the frames still with the encoder are encoded and
  /// the file closed, on the encoder's own queue, while this waits in real
  /// time (this thread is the app's main thread, which the encoder must not
  /// be blocked on).
  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final watch = Stopwatch()..start();
    _finish(_handle);
    var state = _state(_handle);
    while (state == 0) {
      if (watch.elapsed > const Duration(minutes: 5)) {
        throw ProcessException('AVAssetWriter', [
          path,
        ], 'not finished in 5 min');
      }
      await _realWait(const Duration(milliseconds: 10));
      state = _state(_handle);
    }
    _closeMs = watch.elapsedMilliseconds;
    final numbers = Float64List(3);
    _stats(_handle, numbers.address);
    _waited = numbers;
    final error = state < 0 ? _lib!.lastError() : null;
    _free(_handle);
    if (error != null) throw ProcessException('AVAssetWriter', [path], error);
  }

  int? _closeMs;
  Float64List? _waited;

  /// How long the renderer waited for room in the encoder's queue, how long
  /// the queue waited for the encoder, and the close: in milliseconds.
  @override
  Map<String, Object?> get stats => {
    if (_waited != null) ...{
      'waitedForRoomMs': _waited![0],
      'queueWaitedForEncoderMs': _waited![1],
      'framesEncoded': _waited![2],
    },
    'closeMs': ?_closeMs,
  };
}

/// [FrameEncoder] as a [ClipWriter].
class FfmpegClipWriter implements ClipWriter {
  /// FFmpeg's [encoder].
  FfmpegClipWriter(this.encoder);

  /// The encoder.
  final FrameEncoder encoder;

  @override
  String get path => encoder.path;

  @override
  String get kind => 'ffmpeg';

  @override
  Future<void> add(Uint8List rgba) => encoder.add(rgba);

  @override
  Future<void> close() => encoder.close();

  @override
  Map<String, Object?> get stats => const {};
}

/// The encoder library's Swift: four C functions over AVAssetWriter.
const clipSwift = r'''
import Foundation
import AVFoundation
import CoreVideo
import CoreMedia
import Accelerate

// The last error, for blaq_reel_clip_error.
let errorLock = NSLock()
nonisolated(unsafe) var lastError = ""
func fail(_ message: String) {
  errorLock.lock(); lastError = message; errorLock.unlock()
}

// One clip. The caller's thread (the app's main thread) only copies a frame
// into a pixel buffer and queues it; everything AVAssetWriter does happens
// on the clip's own queue, so the encoder never waits on the main thread.
// At most `room` frames wait in the queue: past that, add() waits, so a
// slow encoder slows the render instead of filling memory.
final class Clip: @unchecked Sendable {
  let writer: AVAssetWriter
  let input: AVAssetWriterInput
  let adaptor: AVAssetWriterInputPixelBufferAdaptor
  let width: Int
  let height: Int
  let fps: Int32
  let queue = DispatchQueue(label: "blaq_reel.clip")
  let room = DispatchSemaphore(value: 8)
  // Guards failed, state and the numbers, read from the caller's thread.
  let lock = NSLock()
  func locked<T>(_ body: () -> T) -> T { lock.lock(); defer { lock.unlock() }; return body() }
  var queued: Int64 = 0
  var failed = false
  // 0 writing, 1 finished, -1 failed.
  var state: Int32 = 0
  var waitedForRoom = 0.0
  var waitedForEncoder = 0.0
  var encoded = 0.0

  init(path: String, width: Int, height: Int, fps: Int32, bitrate: Int) throws {
    self.width = width
    self.height = height
    self.fps = fps
    writer = try AVAssetWriter(outputURL: URL(fileURLWithPath: path), fileType: .mp4)
    writer.shouldOptimizeForNetworkUse = true
    // BT.709 at video range, as FFmpeg's path tags it.
    let color: [String: Any] = [
      AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
      AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
      AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
    ]
    let settings: [String: Any] = [
      AVVideoCodecKey: AVVideoCodecType.h264,
      AVVideoWidthKey: width,
      AVVideoHeightKey: height,
      AVVideoColorPropertiesKey: color,
      AVVideoCompressionPropertiesKey: [
        AVVideoAverageBitRateKey: bitrate,
        AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
        AVVideoH264EntropyModeKey: AVVideoH264EntropyModeCABAC,
        AVVideoExpectedSourceFrameRateKey: Int(fps),
        AVVideoMaxKeyFrameIntervalKey: Int(fps) * 2,
        AVVideoAllowFrameReorderingKey: true,
      ] as [String: Any],
    ]
    input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
    input.expectsMediaDataInRealTime = false
    adaptor = AVAssetWriterInputPixelBufferAdaptor(
      assetWriterInput: input,
      sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
        kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
      ])
    guard writer.canAdd(input) else {
      throw NSError(domain: "blaq_reel", code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "the writer takes no H.264 input"])
    }
    writer.add(input)
    guard writer.startWriting() else {
      throw writer.error ?? NSError(domain: "blaq_reel", code: 2,
                                    userInfo: [NSLocalizedDescriptionKey: "could not start writing"])
    }
    writer.startSession(atSourceTime: .zero)
  }

  func add(_ rgba: UnsafePointer<UInt8>, _ length: Int) -> Bool {
    guard length == width * height * 4 else {
      fail("a frame of \(length) bytes, not \(width)x\(height)x4")
      return false
    }
    if locked({ failed }) { return false }
    let t0 = CFAbsoluteTimeGetCurrent()
    if room.wait(timeout: .now() + 120) == .timedOut {
      fail("the encoder took no frame for 120 s")
      return false
    }
    waitedForRoom += CFAbsoluteTimeGetCurrent() - t0
    guard let pool = adaptor.pixelBufferPool else {
      fail("no pixel buffers: \(writer.error?.localizedDescription ?? "the writer did not start")")
      room.signal()
      return false
    }
    var made: CVPixelBuffer?
    guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made) == kCVReturnSuccess,
          let buffer = made else {
      fail("could not make a pixel buffer")
      room.signal()
      return false
    }
    CVPixelBufferLockBaseAddress(buffer, [])
    var src = vImage_Buffer(
      data: UnsafeMutableRawPointer(mutating: rgba),
      height: vImagePixelCount(height), width: vImagePixelCount(width),
      rowBytes: width * 4)
    var dst = vImage_Buffer(
      data: CVPixelBufferGetBaseAddress(buffer),
      height: vImagePixelCount(height), width: vImagePixelCount(width),
      rowBytes: CVPixelBufferGetBytesPerRow(buffer))
    // RGBA to BGRA.
    let order: [UInt8] = [2, 1, 0, 3]
    let swapped = vImagePermuteChannels_ARGB8888(&src, &dst, order, vImage_Flags(kvImageNoFlags))
    CVPixelBufferUnlockBaseAddress(buffer, [])
    guard swapped == kvImageNoError else {
      fail("could not reorder the frame's channels (\(swapped))")
      room.signal()
      return false
    }
    // The frame is already in the video's colours: tagged the same, it is
    // not colour-matched on the way in.
    CVBufferSetAttachment(buffer, kCVImageBufferColorPrimariesKey,
                          kCVImageBufferColorPrimaries_ITU_R_709_2, .shouldPropagate)
    CVBufferSetAttachment(buffer, kCVImageBufferTransferFunctionKey,
                          kCVImageBufferTransferFunction_ITU_R_709_2, .shouldPropagate)
    CVBufferSetAttachment(buffer, kCVImageBufferYCbCrMatrixKey,
                          kCVImageBufferYCbCrMatrix_ITU_R_709_2, .shouldPropagate)
    let at = CMTime(value: queued, timescale: fps)
    queued += 1
    queue.async {
      defer { self.room.signal() }
      if self.locked({ self.failed }) { return }
      let t1 = CFAbsoluteTimeGetCurrent()
      let deadline = Date().addingTimeInterval(120)
      while !self.input.isReadyForMoreMediaData {
        if self.writer.status == .failed || Date() > deadline {
          fail(self.writer.error?.localizedDescription ?? "the encoder took no frame for 120 s")
          self.locked { self.failed = true }
          return
        }
        usleep(500)
      }
      let waited = CFAbsoluteTimeGetCurrent() - t1
      self.locked { self.waitedForEncoder += waited }
      if !self.adaptor.append(buffer, withPresentationTime: at) {
        fail(self.writer.error?.localizedDescription ?? "the frame was not taken")
        self.locked { self.failed = true }
        return
      }
      self.locked { self.encoded += 1 }
    }
    return true
  }

  // Finishes on the clip's queue, after every frame queued; state() says
  // when it is done.
  func finish() {
    queue.async {
      if self.locked({ self.failed }) {
        self.writer.cancelWriting()
        self.locked { self.state = -1 }
        return
      }
      self.input.markAsFinished()
      self.writer.finishWriting {
        if self.writer.status == .completed {
          self.locked { self.state = 1 }
        } else {
          fail(self.writer.error?.localizedDescription ?? "the clip was not finished")
          self.locked { self.state = -1 }
        }
      }
    }
  }
}

@_cdecl("blaq_reel_clip_open")
public func clipOpen(_ path: UnsafePointer<CChar>, _ width: Int32, _ height: Int32,
                     _ fps: Int32, _ bitrate: Int32) -> UnsafeMutableRawPointer? {
  do {
    let clip = try Clip(path: String(cString: path), width: Int(width), height: Int(height),
                        fps: fps, bitrate: Int(bitrate))
    return Unmanaged.passRetained(clip).toOpaque()
  } catch {
    fail(error.localizedDescription)
    return nil
  }
}

func clip(_ handle: UnsafeMutableRawPointer) -> Clip {
  Unmanaged<Clip>.fromOpaque(handle).takeUnretainedValue()
}

@_cdecl("blaq_reel_clip_add")
public func clipAdd(_ handle: UnsafeMutableRawPointer, _ rgba: UnsafePointer<UInt8>,
                    _ length: Int) -> Int32 {
  clip(handle).add(rgba, length) ? 0 : 1
}

@_cdecl("blaq_reel_clip_finish")
public func clipFinish(_ handle: UnsafeMutableRawPointer) {
  clip(handle).finish()
}

@_cdecl("blaq_reel_clip_state")
public func clipState(_ handle: UnsafeMutableRawPointer) -> Int32 {
  let c = clip(handle)
  return c.locked { c.state }
}

@_cdecl("blaq_reel_clip_stats")
public func clipStats(_ handle: UnsafeMutableRawPointer, _ out: UnsafeMutablePointer<Double>) {
  let c = clip(handle)
  c.locked {
    out[0] = c.waitedForRoom * 1000
    out[1] = c.waitedForEncoder * 1000
    out[2] = c.encoded
  }
}

@_cdecl("blaq_reel_clip_free")
public func clipFree(_ handle: UnsafeMutableRawPointer) {
  Unmanaged<Clip>.fromOpaque(handle).release()
}

@_cdecl("blaq_reel_clip_error")
public func clipError(_ out: UnsafeMutablePointer<UInt8>, _ size: Int) -> Int32 {
  errorLock.lock(); defer { errorLock.unlock() }
  let bytes = Array(lastError.utf8.prefix(size))
  if bytes.isEmpty { return 0 }
  bytes.withUnsafeBufferPointer { out.update(from: $0.baseAddress!, count: bytes.count) }
  return Int32(bytes.count)
}
''';
