// Voices a reel for real: Kokoro for the sound, whisper.cpp for the times.
// Skipped, with the reason, on a machine where `blaq_reel voice setup` has
// not been run or FFmpeg is missing.
import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/cli/project.dart';
import 'package:blaq_reel/cli/voice/home.dart';
import 'package:blaq_reel/cli/voice/kokoro.dart';
import 'package:blaq_reel/cli/voice/voice.dart';
import 'package:blaq_reel/cli/voice/wav.dart';
import 'package:blaq_reel/cli/voice/whisper.dart';
import 'package:blaq_reel/narration.dart';
import 'package:flutter_test/flutter_test.dart';

String? _whyNot() {
  final home = BlaqHome.of();
  final kokoro = kokoroMissing(home);
  if (kokoro.isNotEmpty) return 'Kokoro is not set up (${kokoro.join(', ')})';
  final listen = Whisper.missing(home);
  if (listen.isNotEmpty) return 'cannot listen: ${listen.join(', ')}';
  try {
    if (Process.runSync('ffmpeg', ['-version']).exitCode != 0) {
      return 'FFmpeg does not run';
    }
  } on ProcessException {
    return 'FFmpeg is not installed';
  }
  return null;
}

void main() {
  final why = _whyNot();
  late Directory tmp;
  late Project project;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('blaq_reel_run');
    File('${tmp.path}/pubspec.yaml').writeAsStringSync('name: khumio\n');
    Directory('${tmp.path}/app_reels/specs').createSync(recursive: true);
    File('${tmp.path}/app_reels/reel.yaml').writeAsStringSync('format: wide\n');
    File('${tmp.path}/app_reels/specs/short.json').writeAsStringSync(
      jsonEncode({
        'voice': {'pace': 150},
        'lines': [
          {
            'screen': 'home',
            'say': 'Paid for the groceries again?',
            'hold': 0.4,
          },
          {
            'screen': 'home',
            'say': 'Tap the [mic], and say it.',
            'do': {
              'mic': {
                'tap': [0.6, 0.9],
              },
            },
          },
        ],
      }),
    );
    project = Project(tmp);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test(
    'Given a short script, when voiced, then the take and its times fit',
    () async {
      final log = <String>[];
      final result = await voiceReel(project, 'short', log: log.add);

      // The take is a mono 16-bit file as long as its timing says.
      final take = File('${tmp.path}/${result.audio}');
      expect(result.audio, 'app_reels/voice/short/take.wav');
      final pcm = Pcm.parse(take.readAsBytesSync());
      expect(pcm.rate, 24000);
      expect(pcm.seconds, closeTo(result.timing.length, 0.01));

      // Every word is timed, in order, and the timing fits the script.
      final script = NarrationScript.fromSpec(
        (jsonDecode(
                  File(
                    '${tmp.path}/app_reels/specs/short.json',
                  ).readAsStringSync(),
                )
                as Map)
            .cast(),
      )!;
      final t = result.timing;
      expect(t.source, 'kokoro:af_heart');
      expect(t.fits(script), isTrue);
      expect(t.matched, greaterThanOrEqualTo(t.words.length - 2));
      for (var i = 1; i < t.words.length; i++) {
        expect(t.words[i].s, greaterThanOrEqualTo(t.words[i - 1].s));
      }
      // The second line begins after the first, its hold and the gap.
      final first = t.lineSpan(0), second = t.lineSpan(1);
      expect(first.s, greaterThanOrEqualTo(takeLead));
      expect(second.s, greaterThanOrEqualTo(first.e + takeGap + 0.4 - 0.05));
      // timing.json was written and reads back.
      final back = VoiceFilesProbe.read(tmp, 'short');
      expect(back.words.length, t.words.length);

      // Voicing again keeps the lines it already has.
      final again = <String>[];
      await voiceReel(project, 'short', log: again.add);
      expect(again.where((l) => l.contains('kept from before')), hasLength(2));
      expect(again.any((l) => l.startsWith('Voicing')), isFalse);

      // One line voiced again leaves the other alone.
      final one = <String>[];
      await voiceReel(project, 'short', line: 1, log: one.add);
      expect(one.where((l) => l.contains('kept from before')), hasLength(1));
      expect(one.any((l) => l.startsWith('Voicing 1 line')), isTrue);

      // The take can be listened to and aligned without being voiced again.
      final aligned = await alignReel(project, 'short');
      expect(aligned.source, 'kokoro:af_heart');
      expect(aligned.matched, greaterThanOrEqualTo(t.words.length - 2));
    },
    skip: why ?? false,
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'Given a recording, when aligned, then it becomes the take',
    () async {
      await voiceReel(project, 'short');
      // Pretend the take is a recording someone brought.
      final rec = File('${tmp.path}/app_reels/media/vo.wav')
        ..createSync(recursive: true);
      rec.writeAsBytesSync(
        File('${tmp.path}/app_reels/voice/short/take.wav').readAsBytesSync(),
      );
      File('${tmp.path}/app_reels/voice/short/take.wav').deleteSync();
      final t = await alignReel(
        project,
        'short',
        audio: 'app_reels/media/vo.wav',
      );
      expect(t.source, 'file:vo.wav');
      expect(t.audio, 'app_reels/voice/short/take.wav');
      expect(
        File('${tmp.path}/app_reels/voice/short/take.wav').existsSync(),
        isTrue,
      );
      expect(rec.existsSync(), isTrue);
      expect(t.matched, greaterThan(0));
    },
    skip: why ?? false,
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'Given no recording and no take, when aligned, then it says what to give',
    () {
      expect(
        () => alignReel(project, 'short'),
        throwsA(
          isA<CliError>().having(
            (e) => e.message,
            'message',
            contains('--audio'),
          ),
        ),
      );
    },
    skip: Whisper.missing(BlaqHome.of()).isEmpty ? false : 'cannot listen',
  );

  test(
    'Given a line number past the end, then the error says how many there are',
    () {
      expect(
        () => voiceReel(project, 'short', line: 5),
        throwsA(
          isA<CliError>().having(
            (e) => e.message,
            'message',
            contains('2 lines'),
          ),
        ),
      );
    },
  );
}

/// Reads `timing.json` the way the engine will.
class VoiceFilesProbe {
  /// The timing of [reel] under [app].
  static Timing read(Directory app, String reel) => Timing.fromJson(
    (jsonDecode(
              File(
                '${app.path}/app_reels/voice/$reel/timing.json',
              ).readAsStringSync(),
            )
            as Map)
        .cast(),
  );
}
