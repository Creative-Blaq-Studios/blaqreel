// The VS Code grammar is written from the script's one list of words; this
// fails when the file in editors/vscode/ is behind the schema.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/vscode_grammar.dart';

void main() {
  test('given the schema, when the grammar is written from it, then the '
      'file in editors/vscode is the same (run tool/vscode_grammar.dart)', () {
    expect(File(grammarPath).readAsStringSync(), reelGrammar());
  });
}
