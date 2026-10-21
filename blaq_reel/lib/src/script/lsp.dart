// A small language server for scene scripts (`.reel`), over the Language
// Server Protocol: JSON-RPC messages, each headed by its Content-Length,
// on stdin and stdout. It answers what an editor (VS Code, or any that
// speaks LSP) asks while a script is open: the problems in it, what can be
// typed at a point, what a word means, and quick fixes. Run it with
// `dart run blaq_reel lsp`; it is pure Dart and needs no Flutter.
import 'dart:async';
import 'dart:convert';

import 'assist.dart';
import 'lexer.dart';
import 'parser.dart';
import 'tree.dart';

/// The server, reading [input] and writing [output].
class ReelLanguageServer {
  /// A server between these streams.
  ReelLanguageServer(this.input, this.output);

  /// What the editor sends.
  final Stream<List<int>> input;

  /// Where the answers go.
  final StreamSink<List<int>> output;

  final _docs = <String, String>{};
  final _done = Completer<void>();
  var _shutdown = false;

  /// Serves until the editor says exit (or closes the stream).
  Future<void> serve() async {
    final buffer = <int>[];
    final sub = input.listen(
      (chunk) {
        buffer.addAll(chunk);
        while (true) {
          final msg = _take(buffer);
          if (msg == null) break;
          _handle(msg);
        }
      },
      onDone: () {
        if (!_done.isCompleted) _done.complete();
      },
    );
    await _done.future;
    await sub.cancel();
  }

  /// One message off the front of [buffer], once it is all there.
  static Map<String, Object?>? _take(List<int> buffer) {
    const sep = [13, 10, 13, 10];
    var end = -1;
    for (var i = 0; i + 3 < buffer.length; i++) {
      if (buffer[i] == sep[0] &&
          buffer[i + 1] == sep[1] &&
          buffer[i + 2] == sep[2] &&
          buffer[i + 3] == sep[3]) {
        end = i;
        break;
      }
    }
    if (end < 0) return null;
    final head = ascii.decode(buffer.sublist(0, end));
    final m = RegExp(
      r'Content-Length:\s*(\d+)',
      caseSensitive: false,
    ).firstMatch(head);
    if (m == null) {
      buffer.removeRange(0, end + 4);
      return null;
    }
    final length = int.parse(m.group(1)!);
    if (buffer.length < end + 4 + length) return null;
    final body = utf8.decode(buffer.sublist(end + 4, end + 4 + length));
    buffer.removeRange(0, end + 4 + length);
    return (jsonDecode(body) as Map).cast<String, Object?>();
  }

  void _send(Map<String, Object?> msg) {
    final body = utf8.encode(jsonEncode({'jsonrpc': '2.0', ...msg}));
    output.add(ascii.encode('Content-Length: ${body.length}\r\n\r\n'));
    output.add(body);
  }

  void _handle(Map<String, Object?> msg) {
    final method = msg['method'] as String?;
    final id = msg['id'];
    final params = (msg['params'] as Map?)?.cast<String, Object?>() ?? {};
    Object? result;
    try {
      switch (method) {
        case 'initialize':
          result = {
            'capabilities': {
              'textDocumentSync': 1,
              'completionProvider': {
                'triggerCharacters': [' '],
              },
              'hoverProvider': true,
              'codeActionProvider': true,
            },
            'serverInfo': {'name': 'blaq_reel', 'version': '0.6.0'},
          };
        case 'initialized':
          return;
        case 'shutdown':
          _shutdown = true;
          result = null;
        case 'exit':
          if (!_done.isCompleted) _done.complete();
          return;
        case 'textDocument/didOpen':
          final doc = (params['textDocument']! as Map).cast<String, Object?>();
          _docs[doc['uri']! as String] = doc['text']! as String;
          _publish(doc['uri']! as String);
          return;
        case 'textDocument/didChange':
          final uri = _uri(params);
          final changes = params['contentChanges']! as List;
          if (changes.isNotEmpty) {
            _docs[uri] = (changes.last as Map)['text']! as String;
          }
          _publish(uri);
          return;
        case 'textDocument/didClose':
          final uri = _uri(params);
          _docs.remove(uri);
          _send({
            'method': 'textDocument/publishDiagnostics',
            'params': {'uri': uri, 'diagnostics': <Object?>[]},
          });
          return;
        case 'textDocument/completion':
          result = _completion(params);
        case 'textDocument/hover':
          result = _hover(params);
        case 'textDocument/codeAction':
          result = _codeActions(params);
        default:
          if (id == null) return;
          _send({
            'id': id,
            'error': {'code': -32601, 'message': 'Not handled: $method'},
          });
          return;
      }
    } on Object catch (e) {
      if (id != null) {
        _send({
          'id': id,
          'error': {'code': -32603, 'message': '$e'},
        });
      }
      return;
    }
    if (id != null) _send({'id': id, 'result': result});
    if (_shutdown && method == 'shutdown') return;
  }

  static String _uri(Map<String, Object?> params) =>
      (params['textDocument']! as Map)['uri']! as String;

  void _publish(String uri) {
    final text = _docs[uri] ?? '';
    final doc = parseScript(text);
    final at = _Positions(text);
    _send({
      'method': 'textDocument/publishDiagnostics',
      'params': {
        'uri': uri,
        'diagnostics': [for (final d in doc.diagnostics) _diagnostic(d, at)],
      },
    });
  }

  static Map<String, Object?> _diagnostic(Diagnostic d, _Positions at) => {
    'range': at.range(d.span),
    'severity': d.severity == Severity.error ? 1 : 2,
    'source': 'blaq_reel',
    'message': d.message,
  };

  Object? _completion(Map<String, Object?> params) {
    final uri = _uri(params);
    final text = _docs[uri] ?? '';
    final at = _Positions(text);
    final offset = at.offset(params['position']! as Map);
    final c = complete(text, offset);
    return {
      'isIncomplete': false,
      'items': [
        for (final s in c.items)
          {
            'label': s.label,
            'kind': switch (s.kind) {
              SuggestionKind.line || SuggestionKind.clause => 14,
              SuggestionKind.value => 20,
              SuggestionKind.word => 1,
            },
            'detail': s.about,
            'textEdit': {'range': at.range(c.replace), 'newText': s.label},
          },
      ],
    };
  }

  Object? _hover(Map<String, Object?> params) {
    final text = _docs[_uri(params)] ?? '';
    final at = _Positions(text);
    final h = hover(text, at.offset(params['position']! as Map));
    if (h == null) return null;
    return {
      'contents': {'kind': 'markdown', 'value': '**${h.title}** · ${h.about}'},
      'range': at.range(h.span),
    };
  }

  Object? _codeActions(Map<String, Object?> params) {
    final uri = _uri(params);
    final text = _docs[uri] ?? '';
    final at = _Positions(text);
    final range = (params['range']! as Map).cast<String, Object?>();
    final from = at.offset(range['start']! as Map);
    final to = at.offset(range['end']! as Map);
    final doc = parseScript(text);
    return [
      for (final d in doc.diagnostics)
        if (d.fix != null && d.span.start <= to && d.span.end >= from)
          {
            'title': d.fix!.label,
            'kind': 'quickfix',
            'isPreferred': true,
            'diagnostics': [_diagnostic(d, at)],
            'edit': {
              'changes': {
                uri: [
                  {'range': at.range(d.fix!.span), 'newText': d.fix!.text},
                ],
              },
            },
          },
    ];
  }
}

/// Offsets to line and character (both from 0, characters in UTF-16 code
/// units, as the protocol counts them) and back.
class _Positions {
  _Positions(this.text) {
    for (var i = 0; i < text.length; i++) {
      if (text.codeUnitAt(i) == 10) _starts.add(i + 1);
    }
  }

  final String text;
  final _starts = <int>[0];

  Map<String, int> position(int offset) {
    var line = 0;
    while (line + 1 < _starts.length && _starts[line + 1] <= offset) {
      line++;
    }
    return {'line': line, 'character': offset - _starts[line]};
  }

  Map<String, Object?> range(Span s) => {
    'start': position(s.start),
    'end': position(s.end),
  };

  int offset(Map<Object?, Object?> p) {
    final line = (p['line']! as num).toInt();
    final ch = (p['character']! as num).toInt();
    if (line >= _starts.length) return text.length;
    final end = line + 1 < _starts.length ? _starts[line + 1] - 1 : text.length;
    return (_starts[line] + ch).clamp(_starts[line], end);
  }
}
