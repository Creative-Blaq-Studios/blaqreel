/// Apple's voices, through the macOS `say` command: for drafts.
library;

import 'dart:io';

import '../project.dart';
import 'ffmpeg.dart';
import 'providers.dart';

/// The voice used when none is named.
const sayDefaultVoice = 'Tessa';

/// Words a minute that `say` reads at when [SayProvider.speed] is 1: the rate
/// the older placeholder `voice --text` command used.
const sayBaseRate = 172;

/// The rate to hand `say -r` for a [speed]. `say` moves in coarse steps, so
/// small changes in speed may sound the same.
int sayRate(double speed) => (sayBaseRate * speed).round().clamp(80, 400);

/// macOS system voices. Apple's licence limits them to personal,
/// non-commercial use, so a take made with them is a draft: BlaqReel says so
/// when it voices, and the timing's source (`say:Tessa`) keeps saying so.
class SayProvider extends SpeechProvider {
  @override
  final String voice;

  @override
  final double speed;

  /// FFmpeg, to convert `say`'s AIFF to a WAV.
  final String ffmpeg;

  /// The macOS voice [voice], reading at [speed] times the usual pace.
  SayProvider({required this.voice, required this.speed, required this.ffmpeg});

  @override
  String get id => 'say';

  @override
  String? get notice =>
      'Apple voices are for drafts only: macOS limits system voices to '
      'personal, non-commercial use. Voice the final with Kokoro '
      '(`--provider kokoro`) or a licensed voice.';

  @override
  void check() {
    if (!Platform.isMacOS) {
      throw const CliError(
        'The "say" provider needs macOS. Use `--provider kokoro` (free, local; '
        '`blaq_reel voice setup`) instead.',
      );
    }
  }

  @override
  Future<void> synthesize(
    List<SynthJob> jobs,
    Future<void> Function(SynthJob job) onDone,
  ) async {
    for (final job in jobs) {
      final aiff = '${job.wav}.aiff';
      final said = await Process.run('say', [
        '-v',
        voice,
        '-r',
        '${sayRate(speed)}',
        '-o',
        aiff,
        job.text,
      ]);
      if (said.exitCode != 0) {
        throw CliError(
          'say failed for the voice "$voice": ${'${said.stderr}'.trim()}. '
          '`say -v ?` lists the voices installed.',
        );
      }
      await convertToWav(ffmpeg, aiff, job.wav, rate: lineRate);
      File(aiff).deleteSync();
      await onDone(job);
    }
  }
}
