// `review --serve`: the review page served to an iPad or a phone. Safari
// there plays a video only from a server that answers byte ranges, and
// nothing outside the app's app_reels/ folder may be reached.
import 'dart:io';
import 'dart:typed_data';

import 'package:blaq_reel/cli/review_serve.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('byte ranges', () {
    test('given a file of 1000 bytes, then each form of range reads', () {
      expect(byteRange(null, 1000), isNull);
      expect(byteRange('bytes=0-1', 1000), (start: 0, end: 1));
      expect(byteRange('bytes=10-19', 1000), (start: 10, end: 19));
      expect(byteRange('bytes=990-', 1000), (start: 990, end: 999));
      expect(byteRange('bytes=-5', 1000), (start: 995, end: 999));
      expect(byteRange('bytes=-5000', 1000), (start: 0, end: 999));
      expect(byteRange('bytes=900-5000', 1000), (start: 900, end: 999));
    });

    test('given a range past the end, then it is unsatisfiable', () {
      expect(byteRange('bytes=1000-', 1000), (start: -1, end: -1));
      expect(byteRange('bytes=-0', 1000), (start: -1, end: -1));
    });

    test('given several ranges or nonsense, then the whole file is sent', () {
      expect(byteRange('bytes=0-1,5-6', 1000), isNull);
      expect(byteRange('pages=1-2', 1000), isNull);
      expect(byteRange('bytes=-', 1000), isNull);
      expect(byteRange('bytes=20-10', 1000), isNull);
    });
  });

  group('the links it prints', () {
    test('given a Tailscale name and addresses, then the name leads, '
        'Tailscale addresses before the rest, and this Mac last', () {
      final lines = reviewLinkLines(
        port: 4457,
        path: 'app_reels/out/review/film.html',
        tailnetName: 'mac.tail1234.ts.net',
        addresses: ['192.168.1.5', '100.72.1.2'],
      );
      expect(lines, [
        'http://mac.tail1234.ts.net:4457/app_reels/out/review/film.html  '
            '(Tailscale)',
        'http://100.72.1.2:4457/app_reels/out/review/film.html  (Tailscale)',
        'http://192.168.1.5:4457/app_reels/out/review/film.html  '
            '(this network)',
        'http://localhost:4457/app_reels/out/review/film.html  (this Mac)',
      ]);
    });

    test('given an address just outside 100.64.0.0/10, then it is not '
        'called Tailscale', () {
      final lines = reviewLinkLines(
        port: 1,
        path: 'p',
        addresses: ['100.128.0.1', '100.63.0.1'],
      );
      expect(lines.where((l) => l.contains('Tailscale')), isEmpty);
    });
  });

  group('serving app_reels/', () {
    late Directory app;
    late HttpServer server;
    late HttpClient client;
    final video = Uint8List.fromList(List.generate(1000, (i) => i % 251));

    setUp(() async {
      app = Directory.systemTemp.createTempSync('serve');
      File('${app.path}/pubspec.yaml').writeAsStringSync('name: secret');
      File('${app.path}/app_reels/out/review/film.html')
        ..createSync(recursive: true)
        ..writeAsStringSync('<video src="../drafts/film.mp4"></video>');
      File('${app.path}/app_reels/out/drafts/film.mp4')
        ..createSync(recursive: true)
        ..writeAsBytesSync(video);
      File('${app.path}/app_reels/.env').writeAsStringSync('KEY=1');
      Link(
        '${app.path}/app_reels/out/leak',
      ).createSync('${app.path}/pubspec.yaml');
      server = await serveReviewFolder(
        app.path,
        port: 0,
        address: InternetAddress.loopbackIPv4,
      );
      client = HttpClient();
    });

    tearDown(() async {
      client.close(force: true);
      await server.close(force: true);
      app.deleteSync(recursive: true);
    });

    Future<(HttpClientResponse, List<int>)> get(
      String path, {
      String? range,
      String method = 'GET',
    }) async {
      final req = await client.openUrl(
        method,
        Uri.parse('http://127.0.0.1:${server.port}$path'),
      );
      if (range != null) req.headers.set(HttpHeaders.rangeHeader, range);
      final res = await req.close();
      final body = <int>[];
      await res.forEach(body.addAll);
      return (res, body);
    }

    test(
      'given the page, then it is sent whole as HTML, never cached',
      () async {
        final (res, body) = await get('/app_reels/out/review/film.html');
        expect(res.statusCode, 200);
        expect(res.headers.contentType?.mimeType, 'text/html');
        expect(res.headers.value('cache-control'), 'no-store');
        expect(String.fromCharCodes(body), contains('<video'));
      },
    );

    test('given a range of the draft, then exactly those bytes come back '
        'with 206 and where they sit', () async {
      final (res, body) = await get(
        '/app_reels/out/drafts/film.mp4',
        range: 'bytes=10-19',
      );
      expect(res.statusCode, 206);
      expect(res.headers.value('content-range'), 'bytes 10-19/1000');
      expect(res.headers.value('accept-ranges'), 'bytes');
      expect(res.headers.contentType?.mimeType, 'video/mp4');
      expect(body, video.sublist(10, 20));
    });

    test('given Safari\'s first probe (bytes=0-1), then two bytes', () async {
      final (res, body) = await get(
        '/app_reels/out/drafts/film.mp4',
        range: 'bytes=0-1',
      );
      expect(res.statusCode, 206);
      expect(body, video.sublist(0, 2));
    });

    test('given a range past the end, then 416 and the length', () async {
      final (res, _) = await get(
        '/app_reels/out/drafts/film.mp4',
        range: 'bytes=5000-',
      );
      expect(res.statusCode, 416);
      expect(res.headers.value('content-range'), 'bytes */1000');
    });

    test('given HEAD, then the length and no body', () async {
      final (res, body) = await get(
        '/app_reels/out/drafts/film.mp4',
        method: 'HEAD',
      );
      expect(res.statusCode, 200);
      expect(res.contentLength, 1000);
      expect(body, isEmpty);
    });

    test('given anything outside app_reels/, a way up, a hidden file, a '
        'folder or a link leading out, then 404', () async {
      for (final path in [
        '/pubspec.yaml',
        '/app_reels/../pubspec.yaml',
        '/app_reels/%2e%2e/pubspec.yaml',
        '/app_reels/out/..%2f..%2fpubspec.yaml',
        '/app_reels/.env',
        '/app_reels/out',
        '/app_reels/out/leak',
        '/app_reels/out/review/missing.html',
        '/',
      ]) {
        final (res, body) = await get(path);
        expect(res.statusCode, 404, reason: path);
        expect(String.fromCharCodes(body), isNot(contains('secret')));
      }
    });

    test('given a write, then it is refused', () async {
      final (res, _) = await get(
        '/app_reels/out/review/film.html',
        method: 'PUT',
      );
      expect(res.statusCode, 405);
    });
  });

  test('given an app with no app_reels/, then serving says so', () async {
    final app = Directory.systemTemp.createTempSync('serve');
    addTearDown(() => app.deleteSync(recursive: true));
    await expectLater(
      serveReviewFolder(app.path, port: 0),
      throwsA(isA<FileSystemException>()),
    );
  });
}
