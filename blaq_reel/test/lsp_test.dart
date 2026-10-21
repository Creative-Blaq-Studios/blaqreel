// The scene script's language server, spoken to as an editor speaks to it:
// JSON-RPC messages with Content-Length headers. It publishes problems as
// a script opens and changes, answers completion, hover and code actions,
// and shuts down. Once in process, and once as `dart run blaq_reel lsp`.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/reel_script.dart';
import 'package:flutter_test/flutter_test.dart';

/// An editor's end of a conversation with the server.
class Client {
  Client(Stream<List<int>> fromServer, this.toServer) {
    fromServer.listen((chunk) {
      _buffer.addAll(chunk);
      _drain();
    });
  }

  final StreamSink<List<int>> toServer;
  final _buffer = <int>[];
  final _waiting = <int, Completer<Object?>>{};
  final notes = StreamController<Map<String, Object?>>.broadcast();
  var _id = 0;

  void _drain() {
    while (true) {
      final head = utf8.decode(_buffer, allowMalformed: true);
      final end = head.indexOf('\r\n\r\n');
      if (end < 0) return;
      final n = int.parse(
        RegExp(r'Content-Length: (\d+)').firstMatch(head)!.group(1)!,
      );
      final start = utf8.encode(head.substring(0, end + 4)).length;
      if (_buffer.length < start + n) return;
      final msg =
          (jsonDecode(utf8.decode(_buffer.sublist(start, start + n))) as Map)
              .cast<String, Object?>();
      _buffer.removeRange(0, start + n);
      final id = msg['id'];
      if (id is int && _waiting.containsKey(id)) {
        _waiting.remove(id)!.complete(msg['result']);
      } else {
        notes.add(msg);
      }
    }
  }

  void _write(Map<String, Object?> msg) {
    final body = utf8.encode(jsonEncode({'jsonrpc': '2.0', ...msg}));
    toServer
      ..add(ascii.encode('Content-Length: ${body.length}\r\n\r\n'))
      ..add(body);
  }

  Future<Object?> request(String method, Map<String, Object?> params) {
    final id = ++_id;
    final c = Completer<Object?>();
    _waiting[id] = c;
    _write({'id': id, 'method': method, 'params': params});
    return c.future.timeout(const Duration(seconds: 30));
  }

  void notify(String method, Map<String, Object?> params) =>
      _write({'method': method, 'params': params});

  Future<List<Map<String, Object?>>> diagnostics() async {
    final m = await notes.stream
        .firstWhere((m) => m['method'] == 'textDocument/publishDiagnostics')
        .timeout(const Duration(seconds: 30));
    return [
      for (final d in ((m['params']! as Map)['diagnostics']! as List))
        (d as Map).cast<String, Object?>(),
    ];
  }
}

const uri = 'file:///say_it.reel';
const script =
    'scene "Say it" 5s\n'
    '  phone say-it-live\n'
    '    part SayItTranscript\n'
    '      at 1s move 0 0 70 ease smoth\n'
    '      leave \n';

/// A whole session: open a script with a mistake, see the problem, ask
/// for completion after "leave ", hover over "move", take the quick fix,
/// change the text and see the problem go, then shut down.
Future<void> session(Client c) async {
  final init =
      (await c.request('initialize', {
            'processId': null,
            'rootUri': null,
            'capabilities': <String, Object?>{},
          }))!
          as Map;
  final caps = (init['capabilities']! as Map).cast<String, Object?>();
  expect(caps['hoverProvider'], true);
  expect(caps['codeActionProvider'], true);
  expect((caps['completionProvider']! as Map)['triggerCharacters'], [' ']);
  c.notify('initialized', {});

  final published = c.diagnostics();
  c.notify('textDocument/didOpen', {
    'textDocument': {
      'uri': uri,
      'languageId': 'blaqreel',
      'version': 1,
      'text': script,
    },
  });
  final problems = await published;
  // The ease, and "leave" with nothing after it.
  expect(problems, hasLength(2));
  final ease = problems.firstWhere((d) => '${d['message']}'.contains('smoth'));
  expect(ease['message'], 'Unknown ease “smoth”. Did you mean smooth?');
  expect(ease['severity'], 1);
  expect(ease['range'], {
    'start': {'line': 3, 'character': 29},
    'end': {'line': 3, 'character': 34},
  });

  // Completion after "leave ": the five looks, each with its help.
  final completion =
      (await c.request('textDocument/completion', {
            'textDocument': {'uri': uri},
            'position': {'line': 4, 'character': 12},
          }))!
          as Map;
  final items = [
    for (final i in completion['items']! as List) (i as Map)['label'],
  ];
  expect(items, ['original', 'ghost', 'gap', 'well', 'skeleton']);
  final ghost = (completion['items']! as List).cast<Map<Object?, Object?>>()[1];
  expect(ghost['detail'], 'a faded trace stays in the spot');

  // Hover over "move".
  final hover =
      (await c.request('textDocument/hover', {
            'textDocument': {'uri': uri},
            'position': {'line': 3, 'character': 13},
          }))!
          as Map;
  final value = (hover['contents']! as Map)['value']! as String;
  expect(value, startsWith('**move** · Where it is'));

  // The quick fix for the ease.
  final actions =
      (await c.request('textDocument/codeAction', {
            'textDocument': {'uri': uri},
            'range': ease['range'],
            'context': {
              'diagnostics': [ease],
            },
          }))!
          as List;
  final fix = (actions.single as Map).cast<String, Object?>();
  expect(fix['title'], 'Change to smooth');
  expect(fix['kind'], 'quickfix');
  final edit =
      (((fix['edit']! as Map)['changes']! as Map)[uri]! as List).single as Map;
  expect(edit['newText'], 'smooth');

  // The text changed with the fix and a look: no problems left.
  final again = c.diagnostics();
  c.notify('textDocument/didChange', {
    'textDocument': {'uri': uri, 'version': 2},
    'contentChanges': [
      {
        'text': script
            .replaceFirst('smoth', 'smooth')
            .replaceFirst('leave \n', 'leave ghost\n'),
      },
    ],
  });
  expect(await again, isEmpty);

  expect(await c.request('shutdown', {}), isNull);
  c.notify('exit', {});
}

void main() {
  test('given the server in process, when an editor opens a script, then '
      'it answers problems, completion, hover and quick fixes', () async {
    final toServer = StreamController<List<int>>();
    final fromServer = StreamController<List<int>>();
    final server = ReelLanguageServer(toServer.stream, fromServer.sink);
    final serving = server.serve();
    await session(Client(fromServer.stream, toServer.sink));
    await serving.timeout(const Duration(seconds: 5));
  });

  test('given `dart run blaq_reel lsp`, when an editor talks to it over '
      'stdio, then the same session works', () async {
    final p = await Process.start('dart', ['run', 'bin/blaq_reel.dart', 'lsp']);
    p.stderr.drain<void>().ignore();
    await session(Client(p.stdout, p.stdin));
    expect(await p.exitCode.timeout(const Duration(seconds: 30)), 0);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
