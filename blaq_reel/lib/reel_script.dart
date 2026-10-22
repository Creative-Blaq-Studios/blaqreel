/// The scene script: BlaqReel's plain-words scene files (`.reel`), read and
/// checked against one list of words, with autocomplete, hover help and a
/// language server. Pure Dart, so it runs outside Flutter (the language
/// server is `dart run blaq_reel lsp`).
///
/// [parseScript] reads a script into lines with every problem placed and,
/// where it can, a quick fix; [writeScript] writes lines back, always the
/// same way; [ReelSchema] is the list of words; [complete] and [hover] help
/// while typing. A scene ([SceneDoc], in `package:blaq_reel/doc.dart`)
/// converts to and from these lines.
library;

export 'src/script/assist.dart';
export 'src/script/lexer.dart';
export 'src/script/lsp.dart';
export 'src/script/merge.dart';
export 'src/script/numbers.dart';
export 'src/script/parser.dart';
export 'src/script/schema.dart';
export 'src/script/starter.dart';
export 'src/script/tree.dart';
export 'src/script/writer.dart';
