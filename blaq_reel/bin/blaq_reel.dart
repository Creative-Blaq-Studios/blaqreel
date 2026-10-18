import 'dart:io';

import 'package:blaq_reel/cli/cli.dart';

/// `dart run blaq_reel <command>`, from an app that has blaq_reel as a dev
/// dependency.
Future<void> main(List<String> args) async {
  exitCode = await runCli(args);
  // The studio returns only once it is stopped (Ctrl-C or a kill) and has
  // stopped its renderer; its file watchers would keep the process alive.
  exit(exitCode);
}
