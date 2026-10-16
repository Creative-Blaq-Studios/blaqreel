/// What the hosted voice providers share: one POST with a time limit and a
/// single retry, and care that an API key never reaches a message.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../project.dart';

/// How long one request may take before it is given up on.
const voiceRequestTimeout = Duration(seconds: 60);

/// How long to wait before the one retry, when the service names no time.
const voiceRetryDelay = Duration(seconds: 2);

/// The longest a service's `Retry-After` is waited for.
const _longestWait = Duration(seconds: 10);

/// What a service answered.
class VoiceReply {
  /// The HTTP status.
  final int status;

  /// The body.
  final Uint8List body;

  /// How long the service asked to wait (`Retry-After`, in seconds), or null.
  final Duration? retryAfter;

  /// An answer.
  const VoiceReply(this.status, this.body, [this.retryAfter]);

  /// The body as text.
  String get text => utf8.decode(body, allowMalformed: true);
}

/// Whether a reply is worth asking again: a rate limit or a fault on the
/// service's side.
bool retryableStatus(VoiceReply reply) =>
    reply.status == 429 || reply.status >= 500;

/// An HTTP client for a hosted voice: it names itself `blaq_reel` and gives
/// up connecting after 20 seconds.
HttpClient newVoiceClient() => HttpClient()
  ..connectionTimeout = const Duration(seconds: 20)
  ..userAgent = 'blaq_reel';

/// POSTs [body] to [uri] with [headers] and returns the answer, whatever its
/// status. When [retryable] says the answer is worth another go it waits (as
/// long as the service asked, up to ten seconds, else [retryDelay]) and tries
/// once more; the second answer is the one returned.
///
/// A redirect is not followed, so a key goes only where it was sent. Every
/// way the exchange can fail (no connection, a bad certificate, no answer
/// within [timeout]) becomes a [CliError] naming [service]. None of them
/// repeats a header.
Future<VoiceReply> postVoice(
  HttpClient client,
  Uri uri, {
  required String service,
  required Map<String, String> headers,
  required List<int> body,
  Duration timeout = voiceRequestTimeout,
  Duration retryDelay = voiceRetryDelay,
  bool Function(VoiceReply reply) retryable = retryableStatus,
}) async {
  var reply = await _post(client, uri, service, headers, body, timeout);
  if (retryable(reply)) {
    final asked = reply.retryAfter ?? retryDelay;
    await Future<void>.delayed(asked > _longestWait ? _longestWait : asked);
    reply = await _post(client, uri, service, headers, body, timeout);
  }
  return reply;
}

Future<VoiceReply> _post(
  HttpClient client,
  Uri uri,
  String service,
  Map<String, String> headers,
  List<int> body,
  Duration timeout,
) async {
  try {
    return await () async {
      final req = await client.postUrl(uri);
      req.followRedirects = false;
      for (final h in headers.entries) {
        req.headers.set(h.key, h.value);
      }
      req.contentLength = body.length;
      req.add(body);
      final res = await req.close();
      final bytes = await res.fold<BytesBuilder>(
        BytesBuilder(copy: false),
        (all, chunk) => all..add(chunk),
      );
      final wait = int.tryParse(res.headers.value('retry-after') ?? '');
      return VoiceReply(
        res.statusCode,
        bytes.takeBytes(),
        wait == null || wait < 0 ? null : Duration(seconds: wait),
      );
    }().timeout(timeout);
  } on SocketException catch (e) {
    throw CliError('Could not reach $service: ${e.message}');
  } on TlsException {
    throw CliError('Could not reach $service: TLS handshake failed.');
  } on HttpException catch (e) {
    throw CliError('Could not reach $service: ${e.message}');
  } on TimeoutException {
    throw CliError('$service did not answer within ${_span(timeout)}.');
  } on FormatException {
    // Dart quotes a header value it refuses; say nothing of it.
    throw CliError(
      'Could not send the request to $service: a header was not '
      'valid.',
    );
  }
}

String _span(Duration d) =>
    d.inSeconds >= 1 ? '${d.inSeconds} seconds' : '${d.inMilliseconds} ms';

/// [text] with every copy of [secret] taken out.
String redact(String text, String? secret) =>
    secret == null || secret.isEmpty ? text : text.replaceAll(secret, '…');

/// The first [max] characters of [text] on one line with [secret] taken out,
/// for a reason a service gave; null when there is none.
String? briefReason(String? text, {String? secret, int max = 200}) {
  if (text == null) return null;
  final one = redact(text, secret).replaceAll(RegExp(r'\s+'), ' ').trim();
  if (one.isEmpty) return null;
  return one.length <= max ? one : '${one.substring(0, math.max(0, max))}…';
}

/// Whether [key] can travel in a header: printable ASCII, no spaces.
bool isHeaderSafe(String key) => RegExp(r'^[\x21-\x7E]+$').hasMatch(key);
