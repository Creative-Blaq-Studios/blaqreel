// Reaching Claude: the Claude Code CLI already on this Mac, run headless
// (`claude -p`) once per request, with no tools at all, in an empty
// folder of its own, its customisations (CLAUDE.md, hooks, plugins, MCP
// servers) off, nothing saved as a session, and a JSON shape to answer in.
// The prompt goes in on stdin; the answer comes back as the CLI's JSON
// result, whose `structured_output` is the answer. A request can be
// cancelled (the process is killed) and times out. Pure Dart (dart:io).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'claude_prompt.dart';
import 'script_edits.dart';

/// What Claude answered.
class ClaudeAnswer {
  /// An answer.
  const ClaudeAnswer({
    required this.changed,
    required this.summary,
    required this.edits,
    this.seconds = 0,
    this.cost,
    this.model,
  });

  /// Reads the answer's JSON (the CLI's `structured_output`).
  factory ClaudeAnswer.fromJson(
    Map<String, Object?> j, {
    double seconds = 0,
    double? cost,
    String? model,
  }) => ClaudeAnswer(
    changed: j['changed'] == true,
    summary: (j['summary'] as String? ?? '').trim(),
    edits: [
      for (final e in j['edits'] as List? ?? const [])
        if (e is Map) ScriptEdit.fromJson(e.cast<String, Object?>()),
    ],
    seconds: seconds,
    cost: cost,
    model: model,
  );

  /// Whether it changed the scene.
  final bool changed;

  /// Its one line for the thread.
  final String summary;

  /// Its edits to the script.
  final List<ScriptEdit> edits;

  /// How long it took.
  final double seconds;

  /// What it cost, in US dollars, when the CLI says.
  final double? cost;

  /// The model that answered, when the CLI says.
  final String? model;

  /// The answer as JSON (for a run's log).
  Map<String, Object?> toJson() => {
    'changed': changed,
    'summary': summary,
    'edits': [for (final e in edits) e.toJson()],
    'seconds': seconds,
    'cost': ?cost,
    'model': ?model,
  };
}

/// Why Claude could not be asked, or its answer could not be read.
class ClaudeFailure implements Exception {
  /// A failure, said plainly.
  const ClaudeFailure(this.message, {this.cancelled = false});

  /// What went wrong, for the note's thread.
  final String message;

  /// Whether it was cancelled by hand.
  final bool cancelled;

  @override
  String toString() => message;
}

/// How to run the CLI: where it is, which model, how long to wait.
class ClaudeSetup {
  /// A setup; left out, [ClaudeSetup.fromEnvironment] finds one.
  const ClaudeSetup({
    required this.executable,
    this.model,
    this.timeout = const Duration(minutes: 3),
    this.budgetUsd = 1,
    this.extraArgs = const [],
    this.workDir,
  });

  /// From the environment: `BLAQ_REEL_CLAUDE` (the CLI's path, else it is
  /// looked for on the PATH and in the usual places),
  /// `BLAQ_REEL_CLAUDE_MODEL` (a model alias or name; the CLI's own
  /// default when left out) and `BLAQ_REEL_CLAUDE_TIMEOUT` (seconds).
  /// Null when no CLI is found.
  static ClaudeSetup? fromEnvironment([Map<String, String>? env]) {
    final e = env ?? Platform.environment;
    final exe = findClaude(e);
    if (exe == null) return null;
    final model = e['BLAQ_REEL_CLAUDE_MODEL'];
    final secs = int.tryParse(e['BLAQ_REEL_CLAUDE_TIMEOUT'] ?? '');
    return ClaudeSetup(
      executable: exe,
      model: model == null || model.isEmpty ? null : model,
      timeout: secs == null
          ? const Duration(minutes: 3)
          : Duration(seconds: secs),
    );
  }

  /// The CLI's path: [env]'s `BLAQ_REEL_CLAUDE`, else `claude` on its
  /// PATH, else `~/.local/bin`, `/opt/homebrew/bin` or `/usr/local/bin`
  /// (an app opened from the Finder gets a short PATH).
  static String? findClaude(Map<String, String> env) {
    final given = env['BLAQ_REEL_CLAUDE'];
    if (given != null && given.isNotEmpty) {
      return File(given).existsSync() ? given : null;
    }
    final home = env['HOME'] ?? '';
    final dirs = [
      ...(env['PATH'] ?? '').split(':').where((d) => d.isNotEmpty),
      if (home.isNotEmpty) '$home/.local/bin',
      if (home.isNotEmpty) '$home/.claude/local',
      '/opt/homebrew/bin',
      '/usr/local/bin',
    ];
    for (final d in dirs) {
      final f = File('$d/claude');
      if (f.existsSync()) return f.path;
    }
    return null;
  }

  /// The CLI.
  final String executable;

  /// The model, or null for the CLI's default.
  final String? model;

  /// How long to wait for an answer.
  final Duration timeout;

  /// The most one request may spend, in US dollars.
  final double budgetUsd;

  /// More arguments (for tests).
  final List<String> extraArgs;

  /// The folder Claude runs in: an empty one of its own when null.
  final String? workDir;

  /// The arguments for one request.
  List<String> get args => [
    '-p',
    // Nothing of this machine's own set-up reaches it: no CLAUDE.md, no
    // hooks, plugins, skills or MCP servers.
    '--safe-mode',
    '--strict-mcp-config',
    // No tools at all: it can read and change nothing; the editor applies
    // its answer.
    '--tools',
    '',
    '--no-session-persistence',
    '--output-format',
    'json',
    '--json-schema',
    answerSchemaJson,
    '--system-prompt',
    systemPrompt,
    '--max-budget-usd',
    '$budgetUsd',
    if (model != null) ...['--model', model!],
    ...extraArgs,
  ];
}

/// One request to Claude, under way: [answer] completes with what it said,
/// or fails with a [ClaudeFailure]; [cancel] stops it.
class ClaudeCall {
  ClaudeCall._(this._done, this._kill, this.started);

  /// Sends [prompt] to the CLI [setup] names.
  static ClaudeCall start(ClaudeSetup setup, String prompt) {
    final done = Completer<ClaudeAnswer>();
    Process? process;
    var cancelled = false;
    final watch = Stopwatch()..start();
    Timer? timer;
    Directory? temp;

    void fail(String message, {bool byHand = false}) {
      if (!done.isCompleted) {
        done.completeError(ClaudeFailure(message, cancelled: byHand));
      }
    }

    Future<void> run() async {
      try {
        temp = setup.workDir == null
            ? await Directory.systemTemp.createTemp('blaq_reel_note_')
            : null;
        final dir = setup.workDir ?? temp!.path;
        final env = Map<String, String>.of(Platform.environment)
          // A Claude Code session's own markers, when the editor was started
          // from one, would make the CLI think it is nested.
          ..remove('CLAUDECODE')
          ..remove('CLAUDE_CODE_ENTRYPOINT');
        final p = await Process.start(
          setup.executable,
          setup.args,
          workingDirectory: dir,
          environment: env,
          includeParentEnvironment: false,
        );
        process = p;
        if (cancelled) p.kill(ProcessSignal.sigterm);
        timer = Timer(setup.timeout, () {
          p.kill(ProcessSignal.sigterm);
          fail(
            'Claude did not answer within ${setup.timeout.inSeconds} s, so '
            'nothing changed.',
          );
        });
        final out = p.stdout.transform(utf8.decoder).join();
        final err = p.stderr.transform(utf8.decoder).join();
        p.stdin.write(prompt);
        await p.stdin.close();
        final code = await p.exitCode;
        timer?.cancel();
        final stdout = await out, stderr = await err;
        if (cancelled) {
          fail('Cancelled: nothing changed.', byHand: true);
          return;
        }
        if (done.isCompleted) return;
        final seconds = watch.elapsedMilliseconds / 1000;
        Map<String, Object?>? result;
        try {
          final j = jsonDecode(stdout.trim());
          if (j is Map) result = j.cast<String, Object?>();
        } on FormatException {
          result = null;
        }
        if (result == null) {
          final why = stderr.trim().isNotEmpty ? stderr.trim() : stdout.trim();
          fail(
            'Claude could not be asked (exit $code): '
            '${_firstLine(why, fallback: 'no answer came back')}',
          );
          return;
        }
        if (result['is_error'] == true || result['subtype'] != 'success') {
          fail(
            'Claude could not answer: '
            '${_firstLine('${result['result'] ?? result['subtype'] ?? 'an error'}')}',
          );
          return;
        }
        var answer = result['structured_output'];
        if (answer is! Map) {
          // An older CLI gives the JSON as its text result.
          try {
            answer = jsonDecode('${result['result']}');
          } on FormatException {
            answer = null;
          }
        }
        if (answer is! Map) {
          fail('Claude answered, but not in the shape asked for.');
          return;
        }
        final usage = result['modelUsage'];
        done.complete(
          ClaudeAnswer.fromJson(
            answer.cast<String, Object?>(),
            seconds: seconds,
            cost: (result['total_cost_usd'] as num?)?.toDouble(),
            model: usage is Map && usage.isNotEmpty
                ? '${usage.keys.last}'
                : null,
          ),
        );
      } on ProcessException catch (e) {
        fail('Claude could not be started: ${e.message}');
      } on Object catch (e) {
        fail('Claude could not be asked: $e');
      } finally {
        timer?.cancel();
        try {
          await temp?.delete(recursive: true);
        } on Object {
          // A temp folder left behind is harmless.
        }
      }
    }

    unawaited(run());
    return ClaudeCall._(done.future, () {
      cancelled = true;
      process?.kill(ProcessSignal.sigterm);
      fail('Cancelled: nothing changed.', byHand: true);
    }, watch);
  }

  final Future<ClaudeAnswer> _done;
  final void Function() _kill;

  /// Runs from when it was sent.
  final Stopwatch started;

  /// What Claude said.
  Future<ClaudeAnswer> get answer => _done;

  /// Stops it; [answer] then fails as cancelled.
  void cancel() => _kill();
}

String _firstLine(String s, {String fallback = ''}) {
  final l = s
      .split('\n')
      .map((l) => l.trim())
      .firstWhere((l) => l.isNotEmpty, orElse: () => fallback);
  return l.length > 200 ? '${l.substring(0, 200)}…' : l;
}
