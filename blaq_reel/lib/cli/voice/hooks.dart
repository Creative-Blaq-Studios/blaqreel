/// Voicing a reel's hooks: only the lines each hook says, with the rest of
/// the reel kept as it was heard and moved after the hook.
library;

import 'dart:io';
import 'dart:typed_data';

import '../../src/narration/model.dart';
import '../../src/narration/variants.dart';
import '../project.dart';
import 'align.dart';
import 'lines.dart';
import 'providers.dart';
import 'take.dart';
import 'voice.dart';
import 'wav.dart';
import 'word_times.dart';

/// What voicing one hook made.
class HookTake {
  /// The hook, counted from 1.
  final int hook;

  /// The variant: `promo.hook2`.
  final String id;

  /// When every word is spoken in its take; also its `timing.json`.
  final Timing timing;

  /// A hook's take.
  const HookTake(this.hook, this.id, this.timing);
}

/// Voices every hook of [reel] (the reel, or one of its languages:
/// `promo.fr`) and times it, as `app_reels/voice/<reel>.hook<N>/take.wav`
/// and `timing.json`.
///
/// Only a hook's own lines are voiced; the rest of the reel comes from the
/// line cache, as the reel was voiced, and keeps the times it was heard at,
/// moved later or earlier by what the hook changes ([hookTiming]). Only the
/// hook's stretch of the take is listened to.
///
/// The reel must have been voiced first: with no take, or a take for other
/// words, there is nothing to put the hooks before, and a hook is then timed
/// from the pace like the reel (nothing is written, and the log says so). A
/// reel voiced from a recording cannot voice its hooks either: record each,
/// and `align` it.
Future<List<HookTake>> voiceHooks(
  Project project,
  String reel, {
  void Function(String message)? log,
}) async {
  void say(String m) => log?.call(m);
  final files = VoiceFiles(project, reel);
  final spec = files.readSpec();
  final hooks = hooksOf(spec);
  if (hooks.isEmpty) {
    throw CliError(
      '${files.relative(files.spec)} has no "hooks": add a list of '
      'alternative openings, or draft some with `draft ${ReelVariant.parse(reel).reel} --hooks 3`.',
    );
  }
  final script = files.readScript();
  final base = files.readTiming();
  if (base == null ||
      !base.fits(script) ||
      base.source == 'estimate' ||
      base.source == 'read') {
    say(
      '$reel has no take for its words yet, so its hooks are timed from the '
      'pace (`dart run blaq_reel voice $reel` voices it).',
    );
    return const [];
  }
  if (base.source.startsWith('file:')) {
    say(
      '$reel is voiced from a recording, so its hooks cannot be voiced: '
      'record each and `align` it.',
    );
    return const [];
  }
  final options = VoiceOptions.fromSpec(script.voice);
  final provider = speechProvider(options, project)..check();
  final whisper = provider.timesWords
      ? null
      : optionalListener(project.ffmpeg, files.language, say);
  final cache = LineCache(files.lines);
  // The reel's own lines (all in the cache), to know where each lay.
  final own = await voiceLines(
    provider: provider,
    texts: [for (final l in script.lines) l.words.join(' ')],
    cache: cache,
    say: (_) {},
  );
  final ownPlan = planTake(
    [for (final p in own) p.pcm.samples.length],
    [for (final l in script.lines) l.hold],
    lineRate,
  );
  final out = <HookTake>[];
  for (var n = 1; n <= hooks.length; n++) {
    final id = ReelVariant.parse(reel).withHook(n).id;
    final hook = hooks[n - 1];
    final hooked = NarrationScript.fromSpec(withHook(spec, n))!;
    final h = hook.lines.length;
    say('Hook $n: "${hook.text}"');
    final parts = await voiceLines(
      provider: provider,
      texts: [for (final l in hooked.lines) l.words.join(' ')],
      cache: cache,
      say: say,
    );
    final holds = [for (final l in hooked.lines) l.hold];
    final plan = planTake(
      [for (final p in parts) p.pcm.samples.length],
      holds,
      lineRate,
    );
    final take = joinTake([for (final p in parts) p.pcm], holds).normalised();
    final hv = VoiceFiles(project, id);
    Directory(hv.dir).createSync(recursive: true);
    File(hv.take).writeAsBytesSync(take.toWav());
    final starts = [for (var i = 0; i < parts.length; i++) plan.startOf(i)];
    final ends = [
      for (var i = 0; i < parts.length; i++) starts[i] + parts[i].pcm.seconds,
    ];
    // The hook's words: as the provider reports them, or heard in its
    // stretch of the take alone.
    final List<HeardWord> heard;
    if (whisper == null) {
      heard = [
        for (var i = 0; i < h; i++)
          ...shiftWords(
            parts[i].words ??
                estimateWordTimes(hooked.lines[i].words, parts[i].pcm),
            starts[i],
          ),
      ];
    } else {
      final head = Directory.systemTemp.createTempSync('blaq_reel_hook');
      try {
        final cut = h < parts.length ? plan.starts[h] : take.samples.length;
        final wav = '${head.path}/hook.wav';
        File(wav).writeAsBytesSync(
          Pcm(take.rate, Int16List.sublistView(take.samples, 0, cut)).toWav(),
        );
        heard = await whisper.listen(wav, names: reelNames(project, hooked));
      } finally {
        head.deleteSync(recursive: true);
      }
    }
    final hookOnly = NarrationScript(hooked.lines.take(h).toList());
    final heardHook = alignByLines(
      hookOnly,
      heard,
      starts: starts.take(h).toList(),
      ends: ends.take(h).toList(),
      source: provider.source,
      length: take.seconds,
    );
    final timing = hookTiming(
      base: base,
      baseStarts: [for (var i = 0; i < own.length; i++) ownPlan.startOf(i)],
      replaced: hook.replaces,
      hook: heardHook,
      starts: starts,
      source: provider.source,
      length: take.seconds,
      audio: hv.relative(hv.take),
    );
    hv.writeTiming(timing);
    final change = take.seconds - base.length;
    say(
      '  ${hv.relative(hv.take)}: ${take.seconds.toStringAsFixed(1)} s '
      '(${change >= 0 ? '+' : ''}${change.toStringAsFixed(1)} s on the reel), '
      '${heardHook.matched} of ${heardHook.words.length} hook words matched',
    );
    out.add(HookTake(n, id, timing));
  }
  return out;
}
