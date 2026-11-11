// `blaq_reel screens [words]`: what writing the host and the kit needs to
// know about the app's screens, in one read (see app_screens.dart).
import 'dart:io';

import 'package:args/command_runner.dart';

import 'app_screens.dart';
import 'categories.dart';

/// `blaq_reel screens`.
class ScreensCommand extends Command<int> {
  @override
  String get category => filmCategory;

  @override
  String get name => 'screens';

  @override
  String get description =>
      'The app\'s screens, read from its code: with no words, each on a '
      'line; with words (a screen\'s name or folder), what each reads, '
      'where the app\'s tests override it, its words, and the types.';

  @override
  String get invocation => 'blaq_reel screens [<word> ...]';

  @override
  Future<int> run() async {
    final here = Directory.current.path;
    if (!File('$here/pubspec.yaml').existsSync()) {
      throw UsageException(
        'No pubspec.yaml here: run it from the app\'s folder.',
        usage,
      );
    }
    stdout.write(describeScreens(here, argResults!.rest));
    return 0;
  }
}
