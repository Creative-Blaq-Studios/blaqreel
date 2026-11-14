// `review <film>.reel --serve`: the review page served to another device
// (an iPad or a phone, on the same Wi-Fi or a Tailscale network), so the
// person watches the draft where they like. Only the app's `app_reels/`
// folder is served, read-only, with byte ranges: Safari on an iPhone or
// iPad plays a video only from a server that answers them.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'project.dart' show CliError;

/// The port `review --serve` tries first; the next 20 are tried after it.
const reviewPort = 4457;

const _types = {
  'html': 'text/html; charset=utf-8',
  'js': 'text/javascript',
  'css': 'text/css',
  'json': 'application/json',
  'txt': 'text/plain; charset=utf-8',
  'md': 'text/plain; charset=utf-8',
  'svg': 'image/svg+xml',
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'webp': 'image/webp',
  'gif': 'image/gif',
  'mp4': 'video/mp4',
  'mov': 'video/quicktime',
  'webm': 'video/webm',
  'wav': 'audio/wav',
  'mp3': 'audio/mpeg',
  'm4a': 'audio/mp4',
};

/// Serves the `app_reels/` folder of the app at [root] on [address] (every
/// network by default) and [port] (the next free one up to 20 above it when
/// it is taken; 0 picks any), read-only, answering byte ranges, until the
/// returned server is closed. Nothing outside `app_reels/` is served.
Future<HttpServer> serveReviewFolder(
  String root, {
  int port = reviewPort,
  InternetAddress? address,
}) async {
  final folder = Directory('$root/app_reels').absolute;
  if (!folder.existsSync()) {
    throw FileSystemException('No app_reels folder to serve', folder.path);
  }
  final real = folder.resolveSymbolicLinksSync();
  final at = address ?? InternetAddress.anyIPv4;
  HttpServer? server;
  for (var p = port; server == null; p++) {
    try {
      server = await HttpServer.bind(at, p);
    } on SocketException {
      if (port == 0 || p >= port + 20) rethrow;
    }
  }
  server.listen((req) => _answer(req, real));
  return server;
}

Future<void> _answer(HttpRequest req, String folder) async {
  final res = req.response;
  try {
    if (req.method != 'GET' && req.method != 'HEAD') {
      res.statusCode = HttpStatus.methodNotAllowed;
      return;
    }
    final file = _fileFor(req.uri, folder);
    if (file == null) {
      res.statusCode = HttpStatus.notFound;
      return;
    }
    final length = file.lengthSync();
    final ext = file.path.split('.').last.toLowerCase();
    res.headers
      ..set(
        HttpHeaders.contentTypeHeader,
        _types[ext] ?? 'application/octet-stream',
      )
      ..set(HttpHeaders.acceptRangesHeader, 'bytes')
      // A new draft replaces the old one under the same name: always fresh.
      ..set(HttpHeaders.cacheControlHeader, 'no-store');
    final range = byteRange(req.headers.value(HttpHeaders.rangeHeader), length);
    if (range == (start: -1, end: -1)) {
      res
        ..statusCode = HttpStatus.requestedRangeNotSatisfiable
        ..headers.set(HttpHeaders.contentRangeHeader, 'bytes */$length');
      return;
    }
    final (:start, :end) = range ?? (start: 0, end: length - 1);
    if (range != null) {
      res
        ..statusCode = HttpStatus.partialContent
        ..headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-$end/$length',
        );
    }
    res.contentLength = length == 0 ? 0 : end - start + 1;
    if (req.method == 'GET' && length > 0) {
      await res.addStream(file.openRead(start, end + 1));
    }
  } on Object {
    // A viewer that goes away mid-stream: nothing to tell anyone.
  } finally {
    unawaited(res.close().catchError((_) => null));
  }
}

/// The file under [folder] (the real path of `app_reels/`) that [uri] names
/// (`/app_reels/out/review/film.html`), or null for anything else: another
/// folder, `..`, a hidden file, a folder, or a link leading out.
File? _fileFor(Uri uri, String folder) {
  final parts = uri.pathSegments;
  if (parts.length < 2 || parts.first != 'app_reels') return null;
  for (final s in parts.skip(1)) {
    if (s.isEmpty || s.startsWith('.') || s.contains('/') || s.contains(r'\')) {
      return null;
    }
  }
  final file = File([folder, ...parts.skip(1)].join('/'));
  if (!file.existsSync()) return null;
  final real = file.resolveSymbolicLinksSync();
  return real.startsWith('$folder/') ? File(real) : null;
}

/// The first and last byte a `Range` header [header] asks of a file
/// [length] bytes long: null for no range (or one this server does not
/// read, such as several ranges: the whole file is sent), and
/// `(start: -1, end: -1)` for one past the end. Reads `bytes=a-b`,
/// `bytes=a-` and `bytes=-n` (the last n bytes).
({int start, int end})? byteRange(String? header, int length) {
  if (header == null) return null;
  final m = RegExp(r'^\s*bytes=(\d*)-(\d*)\s*$').firstMatch(header);
  if (m == null) return null;
  final a = m.group(1)!, b = m.group(2)!;
  if (a.isEmpty && b.isEmpty) return null;
  if (a.isEmpty) {
    final n = int.parse(b);
    if (n == 0 || length == 0) return (start: -1, end: -1);
    return (start: n >= length ? 0 : length - n, end: length - 1);
  }
  final start = int.parse(a);
  if (start >= length) return (start: -1, end: -1);
  final end = b.isEmpty ? length - 1 : int.parse(b);
  if (end < start) return null;
  return (start: start, end: end >= length ? length - 1 : end);
}

/// The lines `review --serve` prints, one link to the page at [path] (from
/// the app's folder, `app_reels/out/review/film.html`) per way in: this
/// Mac's Tailscale name first when it has one ([tailnetName]), then each
/// of [addresses] (Tailscale's own, 100.64.0.0/10, marked), then this Mac.
List<String> reviewLinkLines({
  required int port,
  required String path,
  String? tailnetName,
  required List<String> addresses,
}) {
  bool tailnet(String a) {
    final p = a.split('.').map(int.tryParse).toList();
    return p.length == 4 && p[0] == 100 && (p[1] ?? 0) >= 64 && p[1]! < 128;
  }

  String link(String host) => 'http://$host:$port/$path';
  final sorted = [
    ...addresses.where(tailnet),
    ...addresses.where((a) => !tailnet(a)),
  ];
  return [
    if (tailnetName != null) '${link(tailnetName)}  (Tailscale)',
    for (final a in sorted)
      '${link(a)}  (${tailnet(a) ? 'Tailscale' : 'this network'})',
    '${link('localhost')}  (this Mac)',
  ];
}

/// This Mac's IPv4 addresses another device can reach: not its own
/// loopback, nor the bridges virtual machines and containers make.
Future<List<String>> localAddresses() async {
  final found = <String>[];
  for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
    if (RegExp(r'^(bridge|vmnet|vmenet|docker|veth)').hasMatch(i.name)) {
      continue;
    }
    for (final a in i.addresses) {
      if (!a.isLoopback && !a.isLinkLocal) found.add(a.address);
    }
  }
  return found;
}

/// This Mac's name on its Tailscale network (`mac.tail1234.ts.net`), read
/// from the Tailscale command when it is installed and connected; null
/// otherwise.
Future<String?> tailnetName() async {
  for (final cli in [
    'tailscale',
    '/Applications/Tailscale.app/Contents/MacOS/Tailscale',
  ]) {
    try {
      final r = await Process.run(cli, [
        'status',
        '--json',
      ]).timeout(const Duration(seconds: 3));
      if (r.exitCode != 0) continue;
      final self = (jsonDecode(r.stdout as String) as Map)['Self'];
      final name = self is Map ? self['DNSName'] : null;
      if (name is String && name.isNotEmpty) {
        return name.endsWith('.') ? name.substring(0, name.length - 1) : name;
      }
    } on Object {
      continue;
    }
  }
  return null;
}

/// Serves the review page at [page] (inside the app at [root]) until the
/// command is stopped, after printing a link for each way in.
Future<void> serveReview(String root, File page, {required int port}) async {
  final base = Directory(root).absolute.path;
  if (!page.absolute.path.startsWith('$base/app_reels/')) {
    throw CliError(
      '--serve serves the app\'s app_reels/ folder only; write the page '
      'there (leave --out out).',
    );
  }
  final path = page.absolute.path.substring(base.length + 1);
  final server = await serveReviewFolder(root, port: port);
  stdout
    ..writeln(
      'Serving app_reels/ (read-only) to every network this Mac is on; '
      'open the page on the other device:',
    )
    ..writeAll(
      reviewLinkLines(
        port: server.port,
        path: path,
        tailnetName: await tailnetName(),
        addresses: await localAddresses(),
      ).map((l) => '  $l\n'),
    )
    ..writeln(
      'Keep it running: when render writes the page again, reload it there. '
      'Ctrl-C stops it.',
    );
  final stop = Completer<void>();
  final subs = [
    for (final s in [ProcessSignal.sigint, ProcessSignal.sigterm])
      s.watch().listen((_) {
        if (!stop.isCompleted) stop.complete();
      }),
  ];
  await stop.future;
  for (final s in subs) {
    await s.cancel();
  }
  await server.close(force: true);
}
