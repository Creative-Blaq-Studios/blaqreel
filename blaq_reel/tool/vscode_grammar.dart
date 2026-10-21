// Writes the VS Code highlighting grammar for scene scripts
// (editors/vscode/syntaxes/reel.tmLanguage.json) from the script's one
// list of words, so the colours can never name a word the script lacks:
//
//   dart run tool/vscode_grammar.dart            # from blaq_reel/
//
// test/vscode_grammar_test.dart fails when the file is out of date.
import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/reel_script.dart';

/// The grammar, as JSON text.
String reelGrammar() {
  final keywords = <String>{};
  final values = <String>{};
  for (final b in ReelSchema.blocks.values) {
    for (final f in b.forms) {
      keywords.addAll(f.head);
      for (final s in f.args) {
        values.addAll(s.choices.map((c) => c.word));
      }
      for (final c in f.clauses) {
        keywords.addAll(c.words.take(1));
        // `turn x`, `aim y`: the axis reads as a value.
        values.addAll(c.words.skip(1));
        values.addAll(c.slot.choices.map((c) => c.word));
      }
    }
  }
  values.add('none');
  String alt(Iterable<String> words) =>
      (words.toList()..sort((a, b) => b.length.compareTo(a.length)))
          .map(RegExp.escape)
          .join('|');
  final grammar = {
    r'$schema':
        'https://raw.githubusercontent.com/martinring/tmlanguage/master/tmlanguage.json',
    'name': 'BlaqReel scene',
    'scopeName': 'source.blaqreel',
    'fileTypes': ['reel'],
    'patterns': [
      {'include': '#comment'},
      {'include': '#string'},
      {'include': '#colour'},
      {'include': '#ordinal'},
      {'include': '#number'},
      {'include': '#keyword'},
      {'include': '#value'},
    ],
    'repository': {
      'comment': {
        'name': 'comment.line.double-slash.blaqreel',
        'match': r'^\s*//.*$',
      },
      'string': {
        'name': 'string.quoted.double.blaqreel',
        'begin': '"',
        'end': '"',
        'patterns': [
          {'name': 'constant.character.escape.blaqreel', 'match': r'\\.'},
        ],
      },
      'colour': {
        'name': 'constant.other.color.blaqreel',
        'match': r'#[0-9A-Fa-f]{6}(?:[0-9A-Fa-f]{2})?\b',
      },
      'ordinal': {'name': 'constant.numeric.blaqreel', 'match': r'#[0-9]+\b'},
      'number': {
        'match':
            r'(?<![\w-])(-?[0-9]+(?:\.[0-9]+)?)(s|°|deg|%|dB|[x×:][0-9]+)?',
        'captures': {
          '1': {'name': 'constant.numeric.blaqreel'},
          '2': {'name': 'keyword.other.unit.blaqreel'},
        },
      },
      'keyword': {
        'name': 'keyword.control.blaqreel',
        'match': '\\b(?:${alt(keywords)})\\b(?![-.])',
      },
      'value': {
        'name': 'support.constant.blaqreel',
        'match': '\\b(?:${alt(values)})\\b(?![-.])',
      },
    },
  };
  return '${const JsonEncoder.withIndent('  ').convert(grammar)}\n';
}

/// Where the grammar goes, from `blaq_reel/`.
const grammarPath = '../editors/vscode/syntaxes/reel.tmLanguage.json';

void main() {
  File(grammarPath).writeAsStringSync(reelGrammar());
  stdout.writeln('Wrote $grammarPath');
}
