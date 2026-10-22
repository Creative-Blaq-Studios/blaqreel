/// Voicing a reel's lines one at a time, with a cache so that only the lines
/// that changed are voiced again.
library;

import 'dart:io';

import 'providers.dart';
import 'take.dart';
import 'wav.dart';

/// The sound of every line of a script, in order, trimmed.
///
/// [texts] is each line as said (no brackets). A line whose [lineKey] is in
/// [cache] is taken from it; the rest are voiced by [provider], trimmed of the
/// silence the engine leaves at either end, and cached. The line at index
/// [redo], if given, is voiced again even when cached. A line with no text is
/// silence. [say] hears a line of progress per line.
///
/// For a provider that reports word times ([SpeechProvider.timesWords]) each
/// [CachedLine.words] holds them, in seconds from the start of the trimmed
/// line; for the others it is null. A line whose provider could not time it
/// carries estimated words ([SynthJob.estimated]), which are not cached.
Future<List<CachedLine>> voiceLines({
  required SpeechProvider provider,
  required List<String> texts,
  required LineCache cache,
  int? redo,
  required void Function(String message) say,
}) async {
  final count = texts.length;
  final keys = [
    for (final t in texts)
      lineKey(
        text: t,
        provider: provider.id,
        voice: provider.cacheVoice,
        speed: provider.speed,
      ),
  ];
  if (redo != null && texts[redo].isNotEmpty) cache.evict(keys[redo]);

  final resolved = <String, CachedLine>{};
  final jobs = <SynthJob>[];
  final keyOf = <SynthJob, String>{};
  for (var i = 0; i < count; i++) {
    final key = keys[i];
    if (texts[i].isEmpty ||
        resolved.containsKey(key) ||
        keyOf.containsValue(key)) {
      continue;
    }
    var hit = cache.read(key);
    // A line voiced by a provider that times its words is no use without
    // them (they are lost when the notes are): voice it again.
    if (hit != null && provider.timesWords && hit.words == null) {
      cache.evict(key);
      hit = null;
    }
    if (hit != null) {
      resolved[key] = hit;
      say(
        '  line ${i + 1}/$count  ${hit.pcm.seconds.toStringAsFixed(1)} s  '
        '(kept from before)',
      );
    } else {
      final job = SynthJob(texts[i], key);
      jobs.add(job);
      keyOf[job] = key;
    }
  }

  if (jobs.isNotEmpty) {
    say(
      'Voicing ${jobs.length} line${jobs.length == 1 ? '' : 's'} with '
      '${provider.source}…',
    );
    final work = Directory.systemTemp.createTempSync('blaq_reel_voice');
    try {
      final todo = [
        for (final j in jobs) SynthJob(j.text, '${work.path}/${keyOf[j]}.wav'),
      ];
      final originals = {
        for (var i = 0; i < jobs.length; i++) todo[i]: jobs[i],
      };
      await provider.synthesize(todo, (job) async {
        final key = keyOf[originals[job]!]!;
        final raw = Pcm.parse(File(job.wav).readAsBytesSync());
        final t = raw.trimmed();
        final words = job.words == null
            ? null
            : shiftWords(job.words!, -t.removed / raw.rate);
        // Estimated times are not kept, so the next voicing tries again.
        cache.write(
          key,
          t.pcm,
          words: job.estimated == null ? words : null,
          note: {
            'text': job.text,
            'provider': provider.id,
            'voice': provider.cacheVoice,
            'speed': provider.speed,
          },
        );
        resolved[key] = CachedLine(t.pcm, words, estimated: job.estimated);
        say(
          '  line ${keys.indexOf(key) + 1}/$count  '
          '${t.pcm.seconds.toStringAsFixed(1)} s  "${job.text}"',
        );
        if (job.estimated != null) {
          say(
            '  ! ${job.estimated}: its word times are estimated from the '
            'sound, so its captions may be a little off.',
          );
        }
      });
    } finally {
      work.deleteSync(recursive: true);
    }
  }
  return [
    for (var i = 0; i < count; i++)
      texts[i].isEmpty
          ? CachedLine(Pcm.silence(lineRate, 0), const [])
          : resolved[keys[i]]!,
  ];
}
