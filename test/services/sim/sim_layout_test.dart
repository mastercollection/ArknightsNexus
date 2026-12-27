import 'dart:convert';
import 'dart:math';

import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/services/share_code.dart';
import 'package:arknight_nexus/services/sim/sim_board.dart';
import 'package:arknight_nexus/services/sim/sim_drawing.dart';
import 'package:arknight_nexus/services/sim/sim_layout.dart';
import 'package:arknight_nexus/services/sim/sim_loadout.dart';
import 'package:arknight_nexus/services/sim/sim_range.dart';
import 'package:arknight_nexus/services/sim/sim_saved_layouts.dart';
import 'package:arknight_nexus/services/sim/sim_squad.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim_test_support.dart';

const _surtr = 'char_350_surtr';
const _goldenglow = 'char_377_gdglow';
const _dobermann = 'char_130_doberm';
const _castle = 'char_286_cast3';

GridPosition _at(int row, int col) => GridPosition(row: row, col: col);

SimPlacement _place(String id, int row, int col, [SimFacing? facing]) =>
    SimPlacement(
      operatorId: id,
      tile: _at(row, col),
      facing: facing ?? SimFacing.right,
    );

String _code(Object? json) => encodeShareCode(
      kind: 's',
      version: 1,
      payload: utf8.encode(jsonEncode(json)),
    );

void main() {
  final operators = simOperators();
  final board = SimBoard(simStageDetail('level_main_01-07.json'));

  final layout = SimLayout(
    stageId: 'main_01-07',
    squad: const SimSquad(
      members: [
        SimMember(
          _surtr,
          loadout: SimLoadout(elite: 2, skill: 2, skillLevel: 10),
        ),
        SimMember(
          _dobermann,
          loadout: SimLoadout(
            elite: 2,
            skill: 0,
            skillLevel: 7,
            moduleId: 'uniequip_002_doberm',
            moduleStage: 3,
          ),
        ),
      ],
      support: SimMember(_goldenglow),
    ),
    placements: [
      _place(_dobermann, 4, 5, SimFacing.down),
      _place(_goldenglow, 4, 6, SimFacing.left),
    ],
    drawings: [
      SimArrow(_at(3, 0), _at(3, 4)),
      SimLabel.tryCreate(_at(3, 5), '여기서 저지')!,
    ],
  );

  /// The code of [layout] as version 1 wrote it first: it is in links people
  /// keep and has to open for ever.
  const golden =
      's1.PY1NCsIwEEavIrMeYZK0BnqVEkK1pQbsj2mLCxG68A5uXLhz48KlZ5IcwgmKz'
      'GbgPb53hAEyaArXWhJL0oDQQJbnsNkW3qqU7DD50QNKPkEGf0QosmW3rnwTEaFGm'
      'FpX7SfXWyL5Z8oYJpz47mlt67LedQfu9LEjMMGULcwlfyuU0S8jUbyqMGGi2IBwe'
      'bxfz3C-LsJtDvcZjDl9AA';

  void expectSame(SimLayout actual, SimLayout expected) {
    expect(actual.stageId, expected.stageId);
    expect(actual.squad.members, expected.squad.members);
    expect(actual.squad.support, expected.squad.support);
    expect(actual.placements, expected.placements);
    expect(actual.drawings, expected.drawings);
    expect(actual.sameAs(expected), isTrue);
  }

  group('code', () {
    test('survives a round trip', () {
      expectSame(SimLayout.decode(layout.encode()), layout);
      const empty = SimLayout(stageId: 'act1_01#f#');
      expectSame(SimLayout.decode(empty.encode()), empty);
    });

    test('opens a code of version 1 for ever', () {
      expectSame(SimLayout.decode(golden), layout);
    });

    test('is found in a link', () {
      final link = '${simLayoutLink(golden)}';
      expect(link, contains('#/tools/sim?layout=s1.'));
      expect(findSimLayoutCode('look: $link'), golden);
      expect(findSimLayoutCode(golden), golden);
      expect(findSimLayoutCode('https://example.org/?p=p1.abc'), isNull);
    });

    test('a changed layout is another one', () {
      SimLayout moved(SimPlacement placement) => SimLayout(
            stageId: layout.stageId,
            squad: layout.squad,
            placements: [placement, layout.placements.last],
            drawings: layout.drawings,
          );
      expect(moved(layout.placements.first).sameAs(layout), isTrue);
      expect(
        moved(_place(_dobermann, 4, 5, SimFacing.up)).sameAs(layout),
        isFalse,
      );
    });

    test('refuses what the app never writes', () {
      const member = [_surtr, 2, 2, 10];
      for (final json in <Object?>[
        null,
        <Object>[],
        {'s': 'a'}..remove('s'),
        {'s': ''},
        {'s': 7},
        {'s': 'a', 'm': 7},
        {'s': 'a', 'm': List.generate(13, (i) => 'op_$i')},
        {
          's': 'a',
          'm': [_surtr, member],
        },
        {
          's': 'a',
          'm': [_surtr],
          'u': _surtr,
        },
        {
          's': 'a',
          'm': [
            [_surtr, 3, 2, 10],
          ],
        },
        {
          's': 'a',
          'm': [
            [_surtr, 2, 2, 11],
          ],
        },
        {
          's': 'a',
          'm': [
            [_surtr, 2, 2, 10, 'module'],
          ],
        },
        {
          's': 'a',
          'm': [
            ['x' * 65, 2, 2, 10],
          ],
        },
        // Nobody of the squad, two places of one, a tile off every map.
        {
          's': 'a',
          'p': [
            [0, 1, 1, 0],
          ],
        },
        {
          's': 'a',
          'm': [member],
          'p': [
            [1, 1, 1, 0],
          ],
        },
        {
          's': 'a',
          'm': [member, _castle],
          'p': [
            [0, 1, 1, 0],
            [0, 1, 2, 0],
          ],
        },
        {
          's': 'a',
          'm': [member],
          'p': [
            [0, -1, 1, 0],
          ],
        },
        {
          's': 'a',
          'm': [member],
          'p': [
            [0, 1, 1, 4],
          ],
        },
        {
          's': 'a',
          'd': [
            [1, 1, 1, 1],
          ],
        },
        {
          's': 'a',
          'd': [
            for (var i = 0; i <= simMaxDrawings; i++) [0, 0, 1, i],
          ],
        },
      ]) {
        expect(
          () => SimLayout.decode(_code(json)),
          throwsA(
            isA<ShareCodeException>()
                .having((e) => e.error, 'error', ShareCodeError.malformed),
          ),
          reason: '$json',
        );
      }
      expect(
        () => SimLayout.decode(golden.replaceFirst('s1', 's2')),
        throwsA(
          isA<ShareCodeException>()
              .having((e) => e.error, 'error', ShareCodeError.newerVersion),
        ),
      );
    });

    test('a damaged code throws nothing else', () {
      final random = Random(7);
      const letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_';
      for (var i = 0; i < 400; i++) {
        final at = 3 + random.nextInt(golden.length - 3);
        final damaged = golden.replaceRange(
          at,
          at + 1,
          letters[random.nextInt(letters.length)],
        );
        try {
          SimLayout.decode(damaged);
        } on ShareCodeException {
          // Expected; any other error fails the test.
        }
      }
    });
  });

  group('of a board', () {
    test('writes down the training every member has now', () {
      final units = {
        for (final id in [_surtr, _castle])
          id: SimUnit(
            operator: operators[id]!,
            loadout: const SimLoadout(elite: 1, skill: 0, skillLevel: 7)
                .fitted(operators[id]!),
          ),
      };
      final made = SimLayout.of(
        stageId: 'main_01-07',
        // The region does not have the last one.
        squad: const SimSquad(
          members: [SimMember(_surtr), SimMember('char_none')],
          support: SimMember(_castle),
        ),
        units: units,
        placements: const [],
        drawings: const [],
      );
      expect(made.squad.members.first.loadout, units[_surtr]!.loadout);
      expect(made.squad.members.last.loadout, isNull);
      expect(made.squad.support!.loadout, units[_castle]!.loadout);
    });
  });

  group('on a map', () {
    test('stays whole where everything is possible', () {
      final fit = layout.fittedTo(board, operators);
      expect((fit.leftOut, fit.retrained), (0, 0));
      expect(fit.units.keys, [_surtr, _dobermann, _goldenglow]);
      expect(fit.layout.placements, layout.placements);
      expect(fit.layout.drawings, layout.drawings);
      // Who came without training is at the maximum.
      expect(
        fit.layout.squad.support!.loadout,
        SimLoadout.max(operators[_goldenglow]!),
      );
    });

    test('leaves out and counts what the region or the map does not have', () {
      final fit = SimLayout(
        stageId: 'main_01-07',
        squad: const SimSquad(
          members: [
            SimMember('char_none'),
            SimMember(_surtr),
            SimMember(_castle),
          ],
        ),
        placements: [
          // An unknown operator counts once, not again for its place.
          _place('char_none', 3, 5),
          // A ranged tile for a melee unit, and a tile off the map.
          _place(_surtr, 4, 5),
          _place(_castle, 30, 30),
        ],
        drawings: [
          SimArrow(_at(3, 1), _at(3, 99)),
          SimLabel.tryCreate(_at(99, 1), 'x')!,
          SimArrow(_at(3, 1), _at(3, 2)),
        ],
      ).fittedTo(board, operators);
      expect(fit.leftOut, 5);
      expect(fit.layout.squad.members.map((m) => m.operatorId), [
        _surtr,
        _castle,
      ]);
      expect(fit.layout.placements, isEmpty);
      expect(fit.layout.drawings, [SimArrow(_at(3, 1), _at(3, 2))]);
    });

    test('a module the region does not have changes the training', () {
      final fit = SimLayout(
        stageId: 'main_01-07',
        squad: const SimSquad(
          members: [
            SimMember(
              _dobermann,
              loadout: SimLoadout(
                elite: 2,
                skill: 0,
                skillLevel: 7,
                moduleId: 'uniequip_009_new',
                moduleStage: 1,
              ),
            ),
          ],
        ),
        placements: [_place(_dobermann, 4, 5)],
      ).fittedTo(board, operators);
      expect(fit.retrained, 1);
      expect(fit.layout.squad.members.single.loadout!.moduleId, isNull);
      // Without it she may not stand on the ranged tile.
      expect(fit.leftOut, 1);
    });

    test('a member over the deployment limit stays in the squad', () {
      final ids = [
        for (final operator in operators.values)
          if (operator.rarity > 1) operator.id,
      ].take(12).toList();
      final units = {
        for (final id in ids)
          id: SimUnit(
            operator: operators[id]!,
            loadout: SimLoadout.max(operators[id]!),
          ),
      };
      final placed = <SimPlacement>[];
      for (final unit in units.values) {
        final tile = board
            .openTiles(unit, placed)
            .where((tile) => placed.every((p) => p.tile != tile))
            .first;
        placed.add(SimPlacement(operatorId: unit.id, tile: tile));
      }
      final uncounted = units.values.where((unit) => !unit.counts).length;
      final fit = SimLayout(
        stageId: 'main_01-07',
        squad: SimSquad(members: [for (final id in ids) SimMember(id)]),
        placements: placed,
      ).fittedTo(board, operators);
      expect(fit.layout.squad.members, hasLength(12));
      expect(fit.leftOut, 12 - uncounted - board.limit!);
    });
  });

  test('twenty full layouts fit into one stored document', () {
    final random = Random(1);
    // Ids as long as the longest of the tables.
    OperatorDetail? last;
    final ids = [for (final id in operators.keys.take(13)) id];
    final layouts = [
      for (var i = 0; i < simMaxLayouts; i++)
        SimSavedLayout(
          name: 'Layout $i',
          savedAt: 1800000000,
          code: SimLayout(
            stageId: 'act42side_${i}_perm',
            squad: SimSquad(
              members: [
                for (final id in ids.take(12))
                  SimMember(
                    id,
                    loadout: SimLoadout.max(last = operators[id]!),
                  ),
              ],
              support: SimMember(
                ids.last,
                loadout: SimLoadout.max(operators[ids.last]!),
              ),
            ),
            placements: [
              for (final id in ids.take(9))
                _place(id, random.nextInt(9), random.nextInt(14)),
            ],
            drawings: [
              for (var d = 0; d < 6; d++)
                SimArrow(
                  _at(random.nextInt(9), d),
                  _at(random.nextInt(9), d + 1),
                ),
              for (var d = 0; d < 4; d++)
                SimLabel.tryCreate(_at(d, d), 'Label number $d of $i')!,
            ],
          ).encode(),
        ),
    ];
    expect(last, isNotNull);
    final bytes = utf8.encode(jsonEncode(simLayoutsToJson(layouts))).length;
    expect(bytes, lessThan(UserDataService.maxToolStateBytes));
    printOnFailure('$bytes');
  });
}
