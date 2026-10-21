// `blaq_reel lsp`: the scene script's language server on stdin and stdout,
// for VS Code (editors/vscode in the BlaqReel repo) or any editor that
// speaks the Language Server Protocol. `--check` reads script files and
// prints their problems instead.
import 'dart:io';

import 'package:args/command_runner.dart';

import '../reel_script.dart';

/// The `lsp` command.
class LspCommand extends Command<int> {
  /// The command.
  LspCommand() {
    argParser.addFlag(
      'check',
      negatable: false,
      help:
          'Print the problems in the .reel files named after it, and exit '
          'with 1 if any has an error.',
    );
  }

  @override
  String get name => 'lsp';

  @override
  String get description =>
      'The scene script\'s language server (.reel files) on stdin and '
      'stdout: problems, autocomplete, hover help and quick fixes. With '
      '--check, print the problems in the files named instead.';

  @override
  Future<int> run() async {
    if (argResults!['check'] as bool) {
      var failed = false;
      for (final path in argResults!.rest) {
        final doc = parseScript(File(path).readAsStringSync());
        for (final d in doc.diagnostics) {
          stdout.writeln(
            '$path:${doc.where(d.span.start)}: ${d.severity.name}: '
            '${d.message}',
          );
          if (d.severity == Severity.error) failed = true;
        }
        if (doc.diagnostics.isEmpty) stdout.writeln('$path: no problems');
      }
      return failed ? 1 : 0;
    }
    await ReelLanguageServer(stdin, stdout).serve();
    return 0;
  }
}
