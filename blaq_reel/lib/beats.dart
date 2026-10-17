/// Beat sync without Flutter: finding the beats in a track, keeping what was
/// heard, reading what a spec asks of them, and the rules that move a narrated
/// reel's screen changes onto them.
///
/// The command line imports this library (it must not import Flutter); the
/// engine and the studio read the same grid, so a scene change means the same
/// beat everywhere.
library;

export 'src/beats/analysis.dart'
    show analyzeBeats, beatSampleRate, fastestTempo, slowestTempo;
export 'src/beats/cache.dart';
export 'src/beats/grid.dart';
export 'src/beats/plan_beats.dart';
export 'src/beats/setup.dart';
