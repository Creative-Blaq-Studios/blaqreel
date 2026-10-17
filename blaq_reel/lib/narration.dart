/// Narration without Flutter: a script whose bracketed words carry actions,
/// the times each word is spoken, and the rules between them.
///
/// The command line imports this library (it must not import Flutter); the
/// engine and the studio read the same model, so a tap lands on its word
/// everywhere.
library;

export 'src/looks/catalogue.dart';
export 'src/looks/mix.dart';
export 'src/moves/diagram_spec.dart';
export 'src/narration/deliver.dart';
export 'src/narration/deliver_ffmpeg.dart';
export 'src/narration/languages.dart';
export 'src/narration/model.dart';

export 'src/narration/outputs.dart';
export 'src/narration/plan.dart';
export 'src/narration/variant_files.dart';
export 'src/narration/variants.dart';
