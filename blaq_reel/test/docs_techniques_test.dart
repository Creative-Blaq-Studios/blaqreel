import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/src/script/parser.dart';
import 'package:flutter_test/flutter_test.dart';

/// The docs site's technique gallery (`docs-site/src/data/techniques.json`)
/// shows the `.reel` lines that make each technique. Every one must parse,
/// or the site teaches lines that do not work.
void main() {
  final file = File('../docs-site/src/data/techniques.json');

  test('given the docs site\'s techniques, then every line parses in a '
      'film', () {
    if (!file.existsSync()) {
      markTestSkipped('no docs-site beside the package');
      return;
    }
    final data = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    final failed = <String>[];
    for (final t
        in (data['techniques']! as List).cast<Map<String, Object?>>()) {
      // A line in brackets is a note to the reader, between pieces that
      // each stand on their own (a cut between two scenes).
      final pieces = <List<String>>[[]];
      for (final line in (t['line']! as String).split('\n')) {
        if (line.trim().startsWith('(')) {
          pieces.add([]);
        } else {
          pieces.last.add(line);
        }
      }
      for (final piece in pieces.where((p) => p.isNotEmpty)) {
        if (!_parsesSomewhere(piece.join('\n'))) {
          failed.add('${t['id']}: ${piece.join(' / ')}');
        }
      }
    }
    expect(failed, isEmpty);
  });
}

/// Whether [lines] read cleanly in one of the places a film can hold them:
/// under a scene, a phone or a part, at the film's level, or between two
/// scenes as a join.
bool _parsesSomewhere(String lines) {
  String at(int n) => lines.split('\n').map((l) => '${' ' * n}$l').join('\n');
  const head = 'film "t"\n  size 1080×1920\n  fps 30\n';
  const parts =
      '    phone home\n'
      '      part AppCard\n'
      '      part B\n'
      '      part C\n'
      '      part D\n';
  final hasPhone = RegExp(r'^phone ', multiLine: true).hasMatch(lines);
  final places = [
    '$head  scene "a" 3s\n${hasPhone ? '' : parts}${at(4)}\n',
    '$head  scene "a" 3s\n    phone home\n${at(6)}\n',
    '$head  scene "a" 3s\n    phone home\n      part AppCard\n${at(8)}\n',
    '$head${at(2)}\n  scene "a" 3s\n    phone home\n',
    '$head  scene "a" 3s\n$parts\n${at(2)}\n\n  scene "b" 3s\n    phone home\n',
  ];
  return places.any((source) => parseScript(source).ok);
}
