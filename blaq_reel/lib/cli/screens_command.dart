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

  /// The command and its options.
  ScreensCommand() {
    argParser.addFlag(
      'kit',
      negatable: false,
      help:
          'Each word names one screen (the kit id: its best match), and a '
          'kit to start from follows: imports and the screens: map, with '
          'only what the app\'s shared override lists leave to fake.',
    );
  }

  @override
  String get name => 'screens';

  @override
  String get description =>
      'The app\'s screens, read from its code: with no words, each on a '
      'line; with words (a screen\'s name or folder), what each reads, '
      'where the app\'s tests override it, its words, and the types.';

  @override
  String get invocation => 'blaq_reel screens [--kit] [<word> ...]';

  @override
  Future<int> run() async {
    final here = Directory.current.path;
    if (!File('$here/pubspec.yaml').existsSync()) {
      throw UsageException(
        'No pubspec.yaml here: run it from the app\'s folder.',
        usage,
      );
    }
    final r = argResults!;
    stdout.write(describeScreens(here, r.rest, kit: r['kit'] as bool));
    return 0;
  }
}
