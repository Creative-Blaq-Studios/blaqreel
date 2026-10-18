import 'files.dart';

/// The formats [spec] names, as `render --format` takes it: a comma list,
/// or `all`. An empty [spec] names none (the app's own format, which the
/// renderer picks). Fails on a name that is not a format.
List<String> splitFormats(String spec) {
  final text = spec.trim();
  if (text.isEmpty) return const [];
  if (text == 'all') return reelFormats;
  final out = <String>[];
  for (final name in text.split(',').map((f) => f.trim())) {
    if (!reelFormats.contains(name)) {
      throw FormatException(
        '"$name" is not a format: ${reelFormats.join(', ')}, a comma '
        'list of them, or all.',
      );
    }
    if (!out.contains(name)) out.add(name);
  }
  return out;
}

/// How many renders to run at once on a machine with [cores] cores. Each is
/// a whole Flutter test drawing frames flat out beside its FFmpeg, so a
/// few cores to each, and never more than three.
int defaultJobs(int cores) => cores < 4
    ? 1
    : cores < 12
    ? 2
    : 3;

/// [formats] shared out between at most [jobs] processes, round the table,
/// so each process compiles the app once and renders its share in turn.
List<List<String>> partitionFormats(List<String> formats, int jobs) {
  final groups = jobs < 1 ? 1 : jobs;
  final out = <List<String>>[
    for (var i = 0; i < groups && i < formats.length; i++) [],
  ];
  for (var i = 0; i < formats.length; i++) {
    out[i % out.length].add(formats[i]);
  }
  return out;
}
