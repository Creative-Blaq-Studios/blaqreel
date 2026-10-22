/// A film's export: the files its `export` block makes ([planExport]),
/// each as a job one launch renders ([ExportJob], its frame a [FrameFit]),
/// and the queue that runs them one at a time and checks each with
/// ffprobe ([ExportQueue], [ClipProbe]).
library;

export 'src/doc/export.dart';
export 'src/export/job.dart';
export 'src/export/launch.dart';
export 'src/export/plan.dart';
export 'src/export/queue.dart';
export 'src/export/stills.dart';
