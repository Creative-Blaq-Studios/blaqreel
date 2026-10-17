import 'dart:ui' show ImageByteFormat;

import 'package:blaq_reel/blaq_reel.dart';
import 'package:blaq_reel/packs.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// ── A fake shared-bills app ──────────────────────────────────────────────

const _ink = Color(0xFF17181A);

/// A payment in the month's list.
class PayRow extends StatelessWidget {
  /// What it was for.
  final String what;

  /// What it cost.
  final String amount;

  /// A payment.
  const PayRow(this.what, this.amount, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    height: 56,
    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
    padding: const EdgeInsets.symmetric(horizontal: 12),
    color: const Color(0xFFFFFFFF),
    child: Row(children: [Text(what), const Spacer(), Text(amount)]),
  );
}

/// A transfer that settles the month.
class MoveRow extends StatelessWidget {
  /// Who pays whom.
  final String who;

  /// A transfer.
  const MoveRow(this.who, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    height: 60,
    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    padding: const EdgeInsets.symmetric(horizontal: 12),
    alignment: Alignment.centerLeft,
    color: const Color(0xFFE6F6EE),
    child: Text(who),
  );
}

/// What the flat owes.
class OweCard extends StatelessWidget {
  /// Whether it is all paid.
  final bool paid;

  /// A card.
  const OweCard({super.key, this.paid = false});

  @override
  Widget build(BuildContext context) => Container(
    height: 120,
    margin: const EdgeInsets.all(16),
    color: paid ? const Color(0xFF1FA67A) : _ink,
    alignment: Alignment.center,
    child: Text(
      paid ? 'R0.00' : 'R1,240.00',
      style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 30),
    ),
  );
}

Widget _page(List<Widget> children) => ColoredBox(
  color: const Color(0xFFF6F4EF),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [const SizedBox(height: 70), ...children],
  ),
);

ReelKit _kit() => ReelKit(
  screens: {
    'list': ReelScreen(
      _page([
        const OweCard(),
        for (final (w, a) in const [
          ('Groceries', 'R420.00'),
          ('Power', 'R610.00'),
          ('Internet', 'R299.00'),
          ('Takeaway', 'R185.00'),
          ('Cleaning', 'R150.00'),
          ('Water', 'R240.00'),
        ])
          PayRow(w, a),
      ]),
      label: 'List',
    ),
    'settle': ReelScreen(
      _page(const [MoveRow('Ben pays Ama'), MoveRow('Dev pays Cleo')]),
      label: 'Settle',
    ),
    'paid': ReelScreen(_page(const [OweCard(paid: true)]), label: 'Paid'),
  },
);

const _config = ReelConfig(
  name: 'test',
  colors: {
    'ink': _ink,
    'accent': Color(0xFFFFD97A),
    'paper': Color(0xFFF5ECD9),
  },
  fonts: {'display': 'Roboto', 'text': 'Roboto'},
);

final _host = ReelHost(
  wrap: (screen) => Directionality(
    textDirection: TextDirection.ltr,
    child: DefaultTextStyle(
      style: const TextStyle(fontSize: 15, color: _ink),
      child: screen,
    ),
  ),
);

/// A spec with every form, one to a line, in [look].
Map<String, Object?> _spec({String look = 'clean'}) => {
  'look': look,
  'lines': [
    {
      'screen': 'list',
      'say': 'Six payments [settle up] into just two transfers.',
      'do': {
        'settle up': {
          'diagram': {
            'collapse': {
              'from': 'list/PayRow',
              'to': 'settle/MoveRow',
              'label': '6 payments → 2 transfers',
              'merge': 'two',
            },
          },
        },
      },
      'hold': 1.0,
    },
    {
      'screen': 'list',
      'say': '[Add it], split it, settle it.',
      'do': {
        'Add it': {
          'diagram': {
            'flow': [
              {'part': 'list/PayRow', 'nth': 0, 'label': 'Add it'},
              'Split it',
              {'screen': 'settle', 'label': 'Settle it'},
            ],
          },
        },
      },
    },
    {
      'screen': 'list',
      'say': 'The month [adds up] to one figure.',
      'do': {
        'adds up': {
          'diagram': {
            'total': {
              'rows': [
                {'part': 'list/PayRow', 'nth': 0},
                {'part': 'list/PayRow', 'nth': 1},
                {'text': 'Rent', 'amount': 4200},
              ],
              'label': 'This month',
            },
          },
        },
      },
    },
    {
      'screen': 'list',
      'say': 'Then it is [all paid] after.',
      'do': {
        'all paid': {
          'diagram': {
            'compare': {'before': 'list/OweCard', 'after': 'paid/OweCard'},
          },
        },
      },
    },
    {
      'screen': 'list',
      'say': 'Or watch it [wipe] across.',
      'do': {
        'wipe': {
          'diagram': {
            'compare': {
              'before': 'list/OweCard',
              'after': 'paid/OweCard',
              'style': 'wipe',
              'labels': ['Owed', 'Paid'],
            },
          },
        },
      },
    },
  ],
};

Map<String, Object?> _plan(Map<String, Object?> spec) =>
    narrationPlan(spec, null, format: 'wide');

List<Map<String, Object?>> _diagrams(Map<String, Object?> plan) => [
  for (final a in (plan['actions']! as List).cast<Map<String, Object?>>())
    if (a['kind'] == 'diagram') a,
];

double _n(Object? x) => (x! as num).toDouble();

DiagramSpec _read(Object? v) => DiagramSpec.fromJson(v);

Matcher _fails(String what) => throwsA(
  isA<FormatException>().having((e) => e.message, 'message', contains(what)),
);

double _sec(Duration d) => d.inMicroseconds / 1e6;

void main() {
  group('a diagram in a spec', () {
    test('a collapse reads its pieces, a count of chips and its label', () {
      final d = _read({
        'collapse': {
          'from': 'home/PaymentRow',
          'to': 3,
          'label': '8 → 3',
          'merge': 'three',
        },
      });
      expect(d.form, DiagramForm.collapse);
      expect(d.from.single.kind, 'part');
      expect(d.from.single.screen, 'home');
      expect(d.from.single.part, {'type': 'PaymentRow'});
      expect(d.from.single.every, isTrue);
      expect(d.to, hasLength(3));
      expect(d.to.every((p) => p.kind == 'chip' && p.text == null), isTrue);
      expect(d.labels, ['8 → 3']);
      expect(d.options['merge'], 'three');
    });

    test('a flow reads a list alone as its nodes, parts, screens or chips', () {
      final d = _read({
        'flow': [
          {'part': 'say/MicButton', 'label': 'Say it'},
          {'screen': 'check', 'label': 'Check it'},
          'Save it',
        ],
      });
      expect(d.form, DiagramForm.flow);
      expect([for (final n in d.from) n.kind], ['part', 'screen', 'chip']);
      expect(
        [for (final n in d.from) n.spoken],
        ['Say it', 'Check it', 'Save it'],
      );
      expect(d.options['direction'], 'auto');
    });

    test('a total reads its rows, its label and a count\'s format', () {
      final d = _read({
        'total': {
          'rows': [
            {'text': 'Rent', 'amount': 4200},
            {'part': 'home/PaymentRow', 'nth': 1},
            300,
          ],
          'prefix': r'$',
          'decimals': 2,
        },
      });
      expect(d.form, DiagramForm.total);
      expect(d.from[0].amount, 4200);
      expect(d.from[1].part, {'type': 'PaymentRow', 'nth': 1});
      expect(d.from[1].every, isFalse);
      expect(d.from[2].amount, 300);
      expect(d.labels, ['Total']);
      expect(d.options['prefix'], r'$');
    });

    test('a compare reads its two states, its words and its style', () {
      final d = _read({
        'compare': {
          'before': 'home/HouseCard',
          'after': {'screen': 'paid', 'type': 'HouseCard'},
          'labels': ['Owed', 'Paid'],
          'style': 'wipe',
        },
      });
      expect(d.form, DiagramForm.compare);
      expect(d.from.single.screen, 'home');
      expect(d.to.single.screen, 'paid');
      expect(d.labels, ['Owed', 'Paid']);
      expect(d.options['style'], 'wipe');
      expect(
        _read({
          'compare': {'before': 'a/B', 'after': 'c/B'},
        }).labels,
        ['Before', 'After'],
      );
    });

    test('says what is wrong with a diagram that is not written as one', () {
      expect(() => _read('flow'), _fails('name one form'));
      expect(
        () => _read({'flow': <Object?>[], 'total': <Object?>[]}),
        _fails('name one form'),
      );
      expect(
        () => _read({'pie': <String, Object?>{}}),
        _fails('unknown form "pie"'),
      );
      expect(
        () => _read({
          'collapse': {'to': 3},
        }),
        _fails('needs "from"'),
      );
      expect(
        () => _read({
          'flow': ['One'],
        }),
        _fails('at least 2'),
      );
      expect(
        () => _read({
          'flow': {
            'nodes': ['A', 'B'],
            'direction': 'up',
          },
        }),
        _fails('auto, row or column'),
      );
      expect(
        () => _read({
          'total': {
            'rows': ['A'],
            'to': 'lots',
          },
        }),
        _fails('a number'),
      );
      expect(
        () => _read({
          'compare': {'before': 'a/B', 'after': 'c/B', 'style': 'fade'},
        }),
        _fails('side or wipe'),
      );
      expect(
        () => _read({
          'compare': {
            'before': 'a/B',
            'after': 'c/B',
            'labels': ['One'],
          },
        }),
        _fails('two words'),
      );
      expect(
        () => _read({
          'collapse': {'from': 'a/B', 'to': 2, 'hold': -1},
        }),
        _fails('hold'),
      );
      expect(
        () => _read({
          'collapse': {
            'from': [
              {'type': 'PaymentRow'},
            ],
            'to': 2,
          },
        }),
        _fails('not its screen'),
      );
      expect(
        () => _read({
          'collapse': {
            'from': [
              {'part': 'PaymentRow'},
            ],
            'to': 2,
          },
        }),
        _fails('"screen/Type"'),
      );
      expect(
        () => _read({
          'collapse': {'from': 'a/B', 'to': 13},
        }),
        _fails('at most 8'),
      );
      // And the line that holds it says so too.
      expect(
        () => NarratedLine.fromJson({
          'screen': 'home',
          'say': 'It [splits].',
          'do': {
            'splits': {
              'diagram': {'pie': <String, Object?>{}},
            },
          },
        }),
        throwsFormatException,
      );
    });

    test('a line with diagrams writes back what it read', () {
      for (final line in (_spec()['lines']! as List)) {
        final read = NarratedLine.fromJson((line as Map).cast());
        final again = NarratedLine.fromJson(read.toJson());
        expect(again.toJson(), read.toJson());
        final a = read.anchors.single.actions.single;
        expect(a.kind, ActionKind.diagram);
      }
      // Short forms stay short.
      final short = NarratedLine.fromJson({
        'screen': 'home',
        'say': 'It [splits].',
        'do': {
          'splits': {
            'diagram': {
              'collapse': {'from': 'home/Row', 'to': 3},
            },
          },
        },
      });
      expect((short.toJson()['do']! as Map)['splits'], {
        'diagram': {
          'collapse': {'from': 'home/Row', 'to': 3},
        },
      });
    });
  });

  group('the plan', () {
    test('a collapse carries its pieces, merges on its word, holds after '
        'its line', () {
      final plan = _plan(_spec());
      final d = _diagrams(plan).first;
      expect(d['form'], 'collapse');
      expect(d['from'], [
        {
          'kind': 'part',
          'screen': 'list',
          'part': {'type': 'PayRow'},
          'every': true,
        },
      ]);
      final line = (plan['lines']! as List).first as Map;
      final two = ((line['words']! as List).cast<Map<String, Object?>>())
          .firstWhere((w) => w['w'] == 'two');
      expect(_n(d['merge']), closeTo(_n(two['s']), 1e-6));
      expect(_n(d['e']), greaterThanOrEqualTo(_n(d['merge']) + 1.0));
      // A pop as it comes, a whoosh as it merges.
      final sfx = (plan['sfx']! as List).cast<Map<String, Object?>>();
      expect(sfx.any((c) => c['t'] == d['t'] && c['sound'] == 'pop'), isTrue);
      expect(
        sfx.any((c) => c['t'] == d['merge'] && c['sound'] == 'whoosh'),
        isTrue,
      );
    });

    test('a flow lights each node as it is said, in order', () {
      final plan = _plan(_spec());
      final d = _diagrams(plan)[1];
      final nodes = (d['nodes']! as List).cast<Map<String, Object?>>();
      final words = ((plan['lines']! as List)[1] as Map)['words']! as List;
      double said(String w) => _n(
        words.cast<Map<String, Object?>>().firstWhere(
          (x) => '${x['w']}'.startsWith(w),
        )['s'],
      );
      expect(_n(nodes[0]['t']), _n(d['t']));
      expect(_n(nodes[1]['t']), closeTo(said('split') - 0.08, 1e-6));
      expect(_n(nodes[2]['t']), closeTo(said('settle') - 0.08, 1e-6));
      expect(nodes[2]['kind'], 'screen');
    });

    test('a flow spreads the nodes no word brings', () {
      final spec = {
        'lines': [
          {
            'screen': 'home',
            'say': 'It goes [like this] and so on and on.',
            'do': {
              'like this': {
                'diagram': {
                  'flow': ['One', 'Two', 'Three', 'Four'],
                },
              },
            },
          },
        ],
      };
      final d = _diagrams(_plan(spec)).single;
      final ts = [
        for (final n in (d['nodes']! as List).cast<Map<String, Object?>>())
          _n(n['t']),
      ];
      for (var i = 1; i < ts.length; i++) {
        expect(ts[i] - ts[i - 1], closeTo(0.45, 1e-6));
      }
    });

    test('a total brings its rows, then counts to what its chips add', () {
      final spec = {
        'lines': [
          {
            'screen': 'home',
            'say': 'Rent and power [add up].',
            'do': {
              'add up': {
                'diagram': {
                  'total': {
                    'rows': [
                      {'text': 'Rent', 'amount': 4200},
                      {'text': 'Power', 'amount': 610.5},
                    ],
                    'prefix': 'R',
                  },
                },
              },
            },
          },
        ],
      };
      final d = _diagrams(_plan(spec)).single;
      final rows = (d['rows']! as List).cast<Map<String, Object?>>();
      expect(_n(rows[1]['t']) - _n(rows[0]['t']), closeTo(totalStagger, 1e-6));
      final count = (d['count']! as Map).cast<String, Object?>();
      expect(_n(count['s']), greaterThan(_n(rows.last['t'])));
      expect(_n(count['e']) - _n(count['s']), closeTo(totalCount, 1e-6));
      expect(d['to'], 4810.5);
      expect(d['prefix'], 'R');
      expect(d['labels'], ['Total']);
    });

    test('a compare brings its after on the word, or a second on', () {
      final plan = _plan(_spec());
      final said = _diagrams(plan)[3];
      final words = ((plan['lines']! as List)[3] as Map)['words']! as List;
      final after = words.cast<Map<String, Object?>>().firstWhere(
        (x) => x['w'] == 'after.',
      );
      expect(_n(said['swap']), closeTo(_n(after['s']), 1e-6));
      final wipe = _diagrams(plan)[4];
      expect(_n(wipe['swap']), closeTo(_n(wipe['t']) + compareAfter, 1e-6));
      expect(wipe['style'], 'wipe');
      expect(wipe['labels'], ['Owed', 'Paid']);
    });

    test('a diagram goes before the next comes and before the end card', () {
      final spec = {
        ..._spec(),
        'end': {'logo': 'wordmark'},
      };
      final plan = _plan(spec);
      final ds = _diagrams(plan);
      for (var i = 0; i + 1 < ds.length; i++) {
        expect(
          _n(ds[i]['e']) + diagramLeave,
          lessThanOrEqualTo(_n(ds[i + 1]['t']) + 1e-6),
        );
      }
      final card = (plan['scenes']! as List).cast<Map<String, Object?>>().last;
      expect(card['screen'], 'end');
      expect(
        _n(ds.last['e']) + diagramLeave,
        lessThanOrEqualTo(_n(card['s']) + 1e-6),
      );
    });

    test('a hold keeps it from its start', () {
      final spec = {
        'lines': [
          {
            'screen': 'home',
            'say': 'A [short] line.',
            'hold': 6,
            'do': {
              'short': {
                'diagram': {
                  'flow': {
                    'nodes': ['A', 'B'],
                    'hold': 4,
                  },
                },
              },
            },
          },
        ],
      };
      final d = _diagrams(_plan(spec)).single;
      expect(_n(d['e']) - _n(d['t']), closeTo(4, 1e-3));
      expect(d['hold'], 4);
    });
  });

  group('the room a diagram takes', () {
    // The phone at rest and the spoken line, as a narrated reel lays them.
    Rect phoneIn(Format f) {
      final s = f.logical;
      if (f.isTall) {
        final vertical = s.height / s.width > 1.5;
        final zoom = vertical ? 0.48 * s.width / 393 : 0.6 * s.height / 852;
        return Rect.fromCenter(
          center: Offset(
            s.width / 2,
            s.height / 2 - s.height * (vertical ? 0.128 : 0.13),
          ),
          width: 393 * zoom,
          height: 852 * zoom,
        );
      }
      final zoom = 0.2226 * s.width / 393;
      return Rect.fromCenter(
        center: Offset(s.width / 2 + s.width * 0.1713, s.height / 2),
        width: 393 * zoom,
        height: 852 * zoom,
      );
    }

    test('in wide frames it is the column beside the phone, clear of the '
        'line', () {
      const f = Format.wide;
      final s = f.logical;
      final phone = phoneIn(f);
      final line = Rect.fromLTWH(38, 150, 260, 90);
      final label = Rect.fromLTWH(38, 126, 120, 10);
      final room = diagramRoom(
        stage: s,
        safe: f.safe,
        phone: phone,
        avoid: [line, label],
      );
      final moved = room.phoneIn(phone);
      expect(room.scale, closeTo(0.9, 1e-9));
      expect(room.shift.dx, lessThan(0));
      expect(moved.left, greaterThan(line.right));
      expect(room.area.left, greaterThan(moved.right));
      expect((Offset.zero & s).contains(room.area.topLeft), isTrue);
      expect((Offset.zero & s).contains(room.area.bottomRight), isTrue);
      expect(room.area.overlaps(line), isFalse);
      expect(room.area.overlaps(label), isFalse);
      expect(room.area.width, greaterThan(s.width * 0.18));
      expect(room.area.height, greaterThan(s.height * 0.7));
      expect(room.panel, isFalse);
    });

    test('in tall frames it is under the phone, above the line\'s plate', () {
      for (final f in [Format.vertical, Format.portrait]) {
        final s = f.logical;
        final phone = phoneIn(f);
        final plate = Rect.fromLTWH(
          20,
          s.height * (f == Format.vertical ? 0.68 : 0.79),
          s.width * 0.8,
          60,
        );
        final room = diagramRoom(
          stage: s,
          safe: f.safe,
          phone: phone,
          avoid: [plate],
        );
        final moved = room.phoneIn(phone);
        expect(room.scale, lessThan(0.75), reason: f.name);
        expect(moved.top, closeTo(phone.top, 1e-6), reason: f.name);
        expect(room.area.top, greaterThan(moved.bottom), reason: f.name);
        expect(room.area.bottom, lessThan(plate.top), reason: f.name);
        expect(room.area.overlaps(plate), isFalse, reason: f.name);
        expect(room.area.left, greaterThanOrEqualTo(0), reason: f.name);
        expect(room.area.right, lessThanOrEqualTo(s.width), reason: f.name);
        expect(room.area.width, greaterThan(s.width * 0.7), reason: f.name);
      }
    });

    test('a square frame keeps clear of its words too', () {
      const f = Format.square;
      final s = f.logical;
      final phone = Rect.fromCenter(
        center: Offset(s.width * 0.75, s.height / 2),
        width: 120,
        height: 260,
      );
      final line = Rect.fromLTWH(22, 140, 140, 120);
      final room = diagramRoom(
        stage: s,
        safe: f.safe,
        phone: phone,
        avoid: [line],
      );
      expect(room.area.overlaps(line), isFalse);
      expect(room.area.overlaps(room.phoneIn(phone)), isFalse);
      expect((Offset.zero & s).contains(room.area.center), isTrue);
    });

    test('a phone a look has set on the right still makes room, clear of '
        'the words on the left', () {
      const f = Format.wide;
      final s = f.logical;
      final phone = Rect.fromCenter(
        center: Offset(s.width * 0.78, s.height / 2),
        width: 140,
        height: 304,
      );
      final card = Rect.fromLTRB(38, 61, 400, 209);
      final line = Rect.fromLTRB(38, 250, 400, 310);
      final room = diagramRoom(
        stage: s,
        safe: f.safe,
        phone: phone,
        avoid: [card, line],
      );
      final moved = room.phoneIn(phone);
      expect(moved.right, lessThanOrEqualTo(s.width));
      expect(room.area.overlaps(card), isFalse);
      expect(room.area.overlaps(line), isFalse);
      expect(room.area.overlaps(moved), isFalse);
      expect(room.area.width, greaterThan(60));
    });

    test('a look\'s props say where they set words, and a diagram keeps '
        'clear', () {
      final brand = Brand.from(_config);
      for (final format in [Format.wide, Format.vertical]) {
        final ctx = LookContext(format: format);
        final s = format.logical;
        final phone = Rect.fromCenter(
          center: s.center(Offset.zero),
          width: s.shortestSide * 0.4,
          height: s.shortestSide * 0.87,
        );
        for (final id in ['steps', 'tilt']) {
          final keep = buildLook(id, brand, ctx).props.keep!(s, phone);
          expect(keep, isNotEmpty, reason: '$id ${format.name}');
          final room = diagramRoom(
            stage: s,
            safe: format.safe,
            phone: phone,
            avoid: keep,
          );
          for (final k in keep) {
            expect(room.area.overlaps(k), isFalse, reason: id);
          }
        }
        expect(buildLook('clean', brand, ctx).props.keep, isNull);
      }
    });

    test('a live room is worked out when read, once until fonts change', () {
      TestWidgetsFlutterBinding.ensureInitialized();
      var worked = 0;
      final room = LiveRoom(() {
        worked++;
        return const DiagramRoom(
          scale: 0.9,
          shift: Offset(-10, 0),
          area: Rect.fromLTWH(1, 2, 3, 4),
        );
      });
      expect(worked, 0);
      expect(room.area, const Rect.fromLTWH(1, 2, 3, 4));
      expect(room.scale, 0.9);
      expect(room.phoneIn(const Rect.fromLTWH(0, 0, 100, 200)).width, 90);
      expect(worked, 1);
    });

    test('a screen that fills the frame stays, and the diagram gets a '
        'panel', () {
      const f = Format.wide;
      final s = f.logical;
      final phone = Rect.fromCenter(
        center: s.center(Offset.zero),
        width: s.width,
        height: s.width * 852 / 393,
      );
      final words = Rect.fromLTWH(20, s.height * 0.7, s.width * 0.8, 70);
      final room = diagramRoom(
        stage: s,
        safe: f.safe,
        phone: phone,
        avoid: [words],
      );
      expect(room.scale, 1);
      expect(room.shift, Offset.zero);
      expect(room.panel, isTrue);
      expect(room.area.overlaps(words), isFalse);
      // And a look with props of its own asks for one.
      expect(
        diagramRoom(
          stage: s,
          safe: f.safe,
          phone: phoneIn(f),
          panel: true,
        ).panel,
        isTrue,
      );
    });
  });

  group('drawing', () {
    test('the style follows the look: its ink, cards and accent', () {
      final brand = Brand.from(_config);
      const ctx = LookContext(format: Format.wide);
      final clean = DiagramStyle.of(buildLook('clean', brand, ctx), brand);
      final glow = DiagramStyle.of(buildLook('glow', brand, ctx), brand);
      expect(clean.light, isTrue);
      expect(glow.light, isFalse);
      expect(clean.card.computeLuminance(), greaterThan(0.7));
      expect(glow.card.computeLuminance(), lessThan(0.1));
      expect(clean.ink, brand.ink);
      expect(glow.ink, brand.paper);
      expect(glow.glow, isNotNull);
      // A pale accent is darkened to stand off a light ground.
      double contrast(Color a, Color b) {
        final x = a.computeLuminance(), y = b.computeLuminance();
        return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
      }

      expect(contrast(clean.mark, clean.ground), greaterThanOrEqualTo(3));
      expect(contrast(glow.mark, glow.ground), greaterThanOrEqualTo(3));
    });

    test('reads the figure a row shows', () {
      expect(figureIn(['Groceries', 'Ama paid', 'R420.00']), (
        value: 420.0,
        prefix: 'R',
        decimals: 2,
      ));
      expect(figureIn(['Rent', r'$1,240.5']), (
        value: 1240.5,
        prefix: r'$',
        decimals: 1,
      ));
      expect(figureIn(['Huur', '1 240,50'], point: ','), (
        value: 1240.5,
        prefix: '',
        decimals: 2,
      ));
      expect(figureIn(['No figure here']), isNull);
    });

    testWidgets('every form draws in each format and look, at every kind '
        'of moment', (tester) async {
      for (final look in ['clean', 'glow', 'blocks']) {
        for (final format in [Format.wide, Format.vertical]) {
          final spec = _spec(look: look);
          final plan = narrationPlan(spec, null, format: format.name);
          final times = <double>{
            for (final d in _diagrams(plan)) ...[
              _n(d['t']) - 0.1,
              _n(d['t']) + 0.35,
              _n(d['t']) + 0.9,
              ?(d['merge'] as num?)?.toDouble(),
              if (d['merge'] != null) _n(d['merge']) + 0.5,
              ?(d['swap'] as num?)?.toDouble(),
              if (d['swap'] != null) _n(d['swap']) + 0.5,
              if (d['count'] != null) _n((d['count']! as Map)['e']),
              _n(d['e']) - 0.1,
              _n(d['e']) + 0.2,
            ],
          }.toList()..sort();
          final reel = NarratedReel(
            spec: spec,
            kit: _kit(),
            brand: Brand.from(_config),
            format: format,
          ).build('diagrams');
          expect(reel.scenes.single.diagrams, hasLength(5));
          final r = ReelRenderer(tester, reel, host: _host);
          await r.mount();
          for (final t in times) {
            await r.seek(t.s);
            expect(tester.takeException(), isNull, reason: '$look $t');
          }
          await r.close();
        }
      }
    });

    testWidgets('copies come from the screen: every row, and fewer after', (
      tester,
    ) async {
      final spec = _spec();
      final reel = NarratedReel(
        spec: spec,
        kit: _kit(),
        brand: Brand.from(_config),
        format: Format.wide,
      ).build('diagrams');
      final collapse = reel.scenes.single.diagrams.first as CollapseDiagram;
      expect(collapse.parts, hasLength(2));
      expect(collapse.parts.every((p) => p.every), isTrue);
      final r = ReelRenderer(tester, reel, host: _host);
      await r.mount();
      expect(
        tester.state<ReelStageState>(find.byType(ReelStage)).ready,
        isTrue,
      );
      // Mid-way, six copies of the payments stand beside the phone; once
      // merged, two transfers.
      await r.seek((_sec(collapse.at) + 1).s);
      expect(find.byType(PayRow), findsNWidgets(6 + 6));
      await r.seek((_sec(collapse.merge) + 1.2).s);
      expect(find.byType(MoveRow), findsNWidgets(2 + 2));
      await r.close();
    });

    testWidgets('a part that is not on its screen fails, saying where', (
      tester,
    ) async {
      final spec = {
        'lines': [
          {
            'screen': 'list',
            'say': 'It [splits] here.',
            'do': {
              'splits': {
                'diagram': {
                  'collapse': {'from': 'list/NoSuchRow', 'to': 2},
                },
              },
            },
          },
        ],
      };
      final reel = NarratedReel(
        spec: spec,
        kit: _kit(),
        brand: Brand.from(_config),
        format: Format.wide,
      ).build('missing');
      final r = ReelRenderer(tester, reel, host: _host);
      await expectLater(
        r.mount(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('voice/diagram 0/part 0'),
          ),
        ),
      );
      await r.close();
    });

    testWidgets('its cards take the look\'s colours, light or dark', (
      tester,
    ) async {
      final brand = Brand.from(_config);
      const format = Format('small', Size(480, 270), pixelRatio: 1);
      const area = Rect.fromLTWH(240, 40, 220, 120);
      Future<Color> cardIn(String id) async {
        final look = buildLook(id, brand, const LookContext(format: format));
        final style = DiagramStyle.of(look, brand);
        final reel = Reel(
          name: 'cards',
          format: format,
          backdrop: look.tokens.ground,
          scenes: [
            Scene(
              name: 'one',
              length: 4.s,
              camera: Camera.still(const CameraPose()),
              diagrams: [
                FlowDiagram(
                  parts: const [],
                  nodes: const [
                    DiagramSource(DiagramItem.chip(text: 'One')),
                    DiagramSource(DiagramItem.chip(text: 'Two')),
                  ],
                  lights: [0.1.s, 0.2.s],
                  at: 0.1.s,
                  leave: 3.s,
                  direction: 'row',
                  room: const DiagramRoom(
                    scale: 1,
                    shift: Offset.zero,
                    area: area,
                  ),
                  style: style,
                ),
              ],
            ),
          ],
        );
        final r = ReelRenderer(tester, reel, host: _host);
        await r.mount();
        for (final t in [0.0, 0.5, 1.0, 1.5]) {
          await r.seek(t.s);
        }
        final image = await r.capture();
        final rgba = (await tester.runAsync(
          () => image.toByteData(format: ImageByteFormat.rawRgba),
        ))!;
        await r.close();
        // Below the first chip's words, inside the chip.
        final arrow = area.width * 0.1;
        final each = (area.width - arrow) / 2;
        final h = style.size * 3.4;
        final p = Offset(area.left + each / 2, area.center.dy + h * 0.36);
        final i = (p.dy.round() * image.width + p.dx.round()) * 4;
        return Color.fromARGB(
          255,
          rgba.getUint8(i),
          rgba.getUint8(i + 1),
          rgba.getUint8(i + 2),
        );
      }

      final light = await cardIn('clean');
      final dark = await cardIn('glow');
      expect(light.computeLuminance(), greaterThan(0.7));
      expect(dark.computeLuminance(), lessThan(0.15));
    });
  });
}
