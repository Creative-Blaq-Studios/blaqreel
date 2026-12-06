// H.264 frames wrapped in an MPEG transport stream, each with its time.
//
// Why: the browser lane's frames come from the browser's encoder as bare
// H.264 (Annex B), which carries no times. FFmpeg, given that and the
// mix's WAV, holds the sound back until the frames end (it cannot tell
// how far the frames have got), so the sound lands in late lumps and the
// last ten seconds of frames are written only when the stream closes: a
// second and more on a slow disk, and a file whose sound sits far from
// its frames. In a transport stream every frame has its time, and FFmpeg
// lays the sound beside the frames as they come.
//
// Pure Dart: the command line writes it.
import 'dart:typed_data';

/// Writes H.264 frames, given in order with no reordering, as an MPEG
/// transport stream: one program, one video stream, a frame per PES
/// packet stamped with its time on a 90 kHz clock.
class MpegTsWriter {
  /// For frames at [fps] a second.
  MpegTsWriter(this.fps);

  /// Frames a second.
  final int fps;

  static const _packet = 188;
  static const _pmtPid = 0x1000;
  static const _videoPid = 0x100;

  /// Where the first frame's time falls (1.4 s, as FFmpeg's own muxer
  /// starts): FFmpeg starts each input at its first time, so this is not
  /// seen, but a clock reference before it must stay above zero.
  static const _start = 126000;

  final _counters = <int, int>{};
  var _frames = 0;

  /// How many frames have been written.
  int get frames => _frames;

  /// The time of frame [n] on the 90 kHz clock.
  int ptsOf(int n) => _start + (n * 90000 / fps).round();

  /// Frame [frames] (one access unit, Annex B) as transport stream
  /// packets; the first frame comes after the stream's tables, and every
  /// key frame (with an IDR picture) is marked as a place to start.
  Uint8List frame(Uint8List annexB) {
    final out = BytesBuilder(copy: false);
    final key = isKeyFrame(annexB);
    if (_frames == 0 || key) {
      out
        ..add(_section(0, _pat()))
        ..add(_section(_pmtPid, _pmt()));
    }
    final pts = ptsOf(_frames);
    out.add(_pes(annexB, pts, key));
    _frames++;
    return out.takeBytes();
  }

  /// Whether [annexB] holds an IDR picture (NAL unit type 5).
  static bool isKeyFrame(Uint8List annexB) {
    for (var i = 0; i + 3 < annexB.length; i++) {
      if (annexB[i] == 0 && annexB[i + 1] == 0 && annexB[i + 2] == 1) {
        if (annexB[i + 3] & 0x1f == 5) return true;
        i += 2;
      }
    }
    return false;
  }

  int _next(int pid) {
    final c = _counters[pid] ?? 0;
    _counters[pid] = (c + 1) & 0x0f;
    return c;
  }

  // A table in one packet, with its pointer field.
  Uint8List _section(int pid, List<int> section) {
    final p = Uint8List(_packet)..fillRange(0, _packet, 0xff);
    p[0] = 0x47;
    p[1] = 0x40 | (pid >> 8);
    p[2] = pid & 0xff;
    p[3] = 0x10 | _next(pid);
    p[4] = 0; // pointer field
    p.setRange(5, 5 + section.length, section);
    return p;
  }

  // The table naming the one program and where its map is.
  List<int> _pat() => _withCrc([
    0x00, 0xb0, 13, // table 0, length
    0x00, 0x01, 0xc1, 0x00, 0x00, // stream 1, version 0, section 0 of 0
    0x00, 0x01, 0xe0 | (_pmtPid >> 8), _pmtPid & 0xff,
  ]);

  // The program's map: one H.264 stream, which carries the clock.
  List<int> _pmt() => _withCrc([
    0x02, 0xb0, 18, // table 2, length
    0x00, 0x01, 0xc1, 0x00, 0x00, // program 1, version 0
    0xe0 | (_videoPid >> 8), _videoPid & 0xff, // the clock's stream
    0xf0, 0x00, // no program information
    0x1b, 0xe0 | (_videoPid >> 8), _videoPid & 0xff, 0xf0, 0x00, // H.264
  ]);

  static List<int> _withCrc(List<int> section) {
    final c = crc32Mpeg(section);
    return [...section, c >> 24, (c >> 16) & 0xff, (c >> 8) & 0xff, c & 0xff];
  }

  /// The CRC-32 MPEG-2 tables carry (polynomial 0x04C11DB7, no reflection,
  /// starting at all ones).
  static int crc32Mpeg(List<int> bytes) {
    var crc = 0xffffffff;
    for (final b in bytes) {
      crc ^= b << 24;
      for (var k = 0; k < 8; k++) {
        crc = (crc & 0x80000000) != 0
            ? ((crc << 1) ^ 0x04c11db7) & 0xffffffff
            : (crc << 1) & 0xffffffff;
      }
    }
    return crc;
  }

  // One frame as a PES packet over as many transport packets as it takes.
  Uint8List _pes(Uint8List data, int pts, bool key) {
    final header = <int>[
      0x00, 0x00, 0x01, 0xe0, // a video stream
      0x00, 0x00, // length left open, as video may
      0x80, 0x80, 0x05, // the time alone, in five bytes
      0x21 | ((pts >> 29) & 0x0e),
      (pts >> 22) & 0xff,
      0x01 | ((pts >> 14) & 0xfe),
      (pts >> 7) & 0xff,
      0x01 | ((pts << 1) & 0xfe),
    ];
    final payload = Uint8List(header.length + data.length)
      ..setAll(0, header)
      ..setAll(header.length, data);
    // The clock a little before the frame's time (a 90 kHz base; the
    // 27 MHz extension left at zero).
    final pcr = pts - 9000;
    final out = BytesBuilder(copy: false);
    var at = 0;
    while (at < payload.length) {
      final first = at == 0;
      // The adaptation field's bytes after its length byte: on the first
      // packet the start mark and the clock; null for no field at all.
      List<int>? field = first
          ? [
              (key ? 0x40 : 0) | 0x10, // a place to start; a clock
              (pcr >> 25) & 0xff,
              (pcr >> 17) & 0xff,
              (pcr >> 9) & 0xff,
              (pcr >> 1) & 0xff,
              ((pcr & 1) << 7) | 0x7e,
              0x00,
            ]
          : null;
      final left = payload.length - at;
      final room = 184 - (field == null ? 0 : 1 + field.length);
      if (left < room) {
        // The frame ends in this packet: stuffing fills it.
        final stuff = room - left;
        if (field != null) {
          field = [...field, ...List.filled(stuff, 0xff)];
        } else if (stuff == 1) {
          field = []; // the length byte alone
        } else {
          field = [0x00, ...List.filled(stuff - 2, 0xff)];
        }
      }
      final p = Uint8List(_packet);
      p[0] = 0x47;
      p[1] = (first ? 0x40 : 0) | (_videoPid >> 8);
      p[2] = _videoPid & 0xff;
      p[3] = (field == null ? 0x10 : 0x30) | _next(_videoPid);
      var i = 4;
      if (field != null) {
        p[i++] = field.length;
        p.setRange(i, i + field.length, field);
        i += field.length;
      }
      final take = _packet - i;
      p.setRange(i, _packet, payload, at);
      at += take;
      out.add(p);
    }
    return out.takeBytes();
  }
}

/// [annexB], a stream of H.264 with one slice a frame, cut into its
/// frames (access units): one starts at a parameter set, or at a
/// slice that no parameter set or SEI came just before.
List<Uint8List> annexBFrames(Uint8List annexB) {
  final starts = <int>[];
  var lead = false;
  for (var i = 0; i + 3 < annexB.length; i++) {
    if (annexB[i] == 0 && annexB[i + 1] == 0 && annexB[i + 2] == 1) {
      final at = i > 0 && annexB[i - 1] == 0 ? i - 1 : i;
      final type = annexB[i + 3] & 0x1f;
      if (type == 7 || type == 8 || type == 6) {
        if (!lead) starts.add(at);
        lead = true;
      } else if (type == 1 || type == 5) {
        if (!lead) starts.add(at);
        lead = false;
      }
      i += 2;
    }
  }
  return [
    for (var k = 0; k < starts.length; k++)
      Uint8List.sublistView(
        annexB,
        starts[k],
        k + 1 < starts.length ? starts[k + 1] : annexB.length,
      ),
  ];
}
