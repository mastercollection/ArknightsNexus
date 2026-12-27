import 'dart:convert';

import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/operator_facets.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/services/share_code.dart';
import 'package:arknight_nexus/services/sim/sim_board.dart';
import 'package:arknight_nexus/services/sim/sim_layout.dart';
import 'package:arknight_nexus/services/sim/sim_loadout.dart';
import 'package:arknight_nexus/services/sim/sim_squad.dart';
import 'package:arknight_nexus/services/sim/sim_summons.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim_test_support.dart';

const _magallan = 'char_248_mgllan';
const _weedy = 'char_400_weedy';
const _surtr = 'char_350_surtr';
const _drone1 = 'token_10005_mgllan_drone1';
const _drone2 = 'token_10005_mgllan_drone2';
const _drone3 = 'token_10005_mgllan_drone3';
const _cannon = 'token_10009_weedy_cannon';

GridPosition _at(int row, int col) => GridPosition(row: row, col: col);

SimPlacement _place(String id, int row, int col) =>
    SimPlacement.of(id, tile: _at(row, col));

void main() {
  final operators = simOperators();
  final board = SimBoard(simStageDetail('level_main_01-07.json'));

  Map<String, SimUnit> unitsOf(String id, {int? skill}) {
    final operator = operators[id]!;
    return simUnitsOf(
      SimUnit(
        operator: operator,
        loadout: SimLoadout.max(operator).copyWith(skill: skill),
      ),
    );
  }

  OperatorDetail token(String id, {String position = ''}) => OperatorDetail(
        id: id,
        name: '',
        codename: '',
        rarity: 1,
        profession: 'TOKEN',
        branch: '',
        thumbnailHue: 0,
        quote: '',
        archetypeDescription: '',
        facets: OperatorFacets(position: position),
      );

  group('unit', () {
    test('an operator brings the summons of the equipped skill', () {
      for (final (skill, drone) in [
        (0, _drone1),
        (1, _drone2),
        (2, _drone3),
      ]) {
        expect(
          unitsOf(_magallan, skill: skill).keys,
          [_magallan, '$_magallan/$drone'],
        );
      }
      // No skill names the cannon: it comes with each.
      for (final skill in [0, 1, 2]) {
        expect(
          unitsOf(_weedy, skill: skill).keys,
          [_weedy, '$_weedy/$_cannon'],
        );
      }
      expect(unitsOf(_surtr).keys, [_surtr]);
    });

    test('a summon stands where its own position says', () {
      ({bool melee, bool ranged}) stands(int skill) =>
          unitsOf(_magallan, skill: skill).values.last.standsOn;
      expect(stands(0), (melee: true, ranged: true));
      expect(stands(1), (melee: true, ranged: false));
      expect(stands(2), (melee: false, ranged: true));
    });

    test('the snapshot goes before the list, and a new summon fits all', () {
      expect(simSummonPosition(token(_drone2, position: 'RANGED')), 'RANGED');
      expect(simSummonPosition(token(_drone2)), 'MELEE');
      expect(simSummonPosition(token('token_99999_new')), isNull);
      expect(
        simSummonStandsOn(token('token_99999_new')),
        (melee: true, ranged: true),
      );
    });

    test('it has its own name, portrait and range and takes no slot', () {
      final drone = unitsOf(_magallan, skill: 2).values.last;
      expect(drone.id, '$_magallan/$_drone3');
      expect(drone.name, '드래곤플라이.A');
      expect(drone.portraitId, _drone3);
      expect(drone.operator.id, _magallan);
      expect(drone.counts, isFalse);
      // Range 3-6: three rows of three.
      expect(drone.ranges.attack.cells, hasLength(9));
      expect(drone.ranges.views, [SimRangeView.attack]);
    });

    test('ids', () {
      expect(simUnitIdParts(_weedy), (operatorId: _weedy, tokenId: null));
      expect(
        simUnitIdParts(simSummonId(_weedy, _cannon)),
        (operatorId: _weedy, tokenId: _cannon),
      );
    });
  });

  group('board', () {
    final units = {
      ...unitsOf(_magallan, skill: 1),
      ...unitsOf(_weedy),
      ...unitsOf(_surtr),
    };
    final drone = units['$_magallan/$_drone2']!;
    final cannon = units['$_weedy/$_cannon']!;

    test('a summon is placed after its operator', () {
      expect(
        board.refusal(drone, _at(3, 5), placed: const [], units: units),
        SimRefusal.summoner,
      );
      final placed = [_place(_magallan, 4, 5)];
      expect(
        board.refusal(drone, _at(3, 5), placed: placed, units: units),
        isNull,
      );
      expect(
        board.refusal(drone, _at(4, 6), placed: placed, units: units),
        SimRefusal.tile,
      );
      // Another operator's summon still waits for its own.
      expect(
        board.refusal(cannon, _at(3, 5), placed: placed, units: units),
        SimRefusal.summoner,
      );
    });

    test('a tile holds one unit, a summon like an operator', () {
      final placed = [
        _place(_magallan, 4, 5),
        _place(drone.id, 3, 5),
        _place(_weedy, 3, 6),
      ];
      expect(
        board.refusal(units[_surtr]!, _at(3, 5), placed: placed, units: units),
        SimRefusal.unit,
      );
      expect(
        board.refusal(cannon, _at(4, 5), placed: placed, units: units),
        SimRefusal.unit,
      );
      // It may stay where it is and move on.
      expect(board.openTiles(drone, placed), contains(_at(3, 5)));
      expect(board.openTiles(drone, placed), isNot(contains(_at(3, 6))));
    });

    test('a summon takes no slot', () {
      final placed = [_place(_magallan, 4, 5), _place(drone.id, 3, 5)];
      expect(board.deployed(placed, units), 1);
    });

    test('a summon goes with its operator and with its skill', () {
      final placed = [
        // A summon that comes before its operator in the list is no error.
        _place(cannon.id, 3, 6),
        _place(_weedy, 3, 5),
        _place(_magallan, 4, 5),
        _place(drone.id, 3, 7),
      ];
      expect(
        board.standing(placed, units).toSet(),
        placed.toSet(),
      );
      expect(
        board.standing(placed, {...units}..remove(_weedy)),
        [_place(_magallan, 4, 5), _place(drone.id, 3, 7)],
      );
      expect(
        board.standing(
          placed,
          {...unitsOf(_magallan, skill: 2), ...unitsOf(_weedy)},
        ).map((p) => p.id),
        [_weedy, _magallan, cannon.id],
      );
    });

    test('a placement is stored with its summon, and an old one opens', () {
      final summon = _place(drone.id, 3, 5);
      expect(summon.toJson(), [_magallan, 3, 5, 0, _drone2]);
      expect(SimPlacement.tryParse(summon.toJson()), summon);
      expect(
        _place(_magallan, 4, 5).toJson(),
        [_magallan, 4, 5, 0],
      );
      expect(
        SimPlacement.tryParse([_magallan, 4, 5, 0]),
        _place(_magallan, 4, 5),
      );
      for (final broken in <Object?>[
        [_magallan, 4, 5, 0, 7],
        [_magallan, 4, 5, 0, _drone2, 1],
        [_magallan, 4, 5, 9, _drone2],
      ]) {
        expect(SimPlacement.tryParse(broken), isNull, reason: '$broken');
      }
    });
  });

  group('layout', () {
    const squad = SimSquad(
      members: [
        SimMember(
          _magallan,
          loadout: SimLoadout(elite: 2, skill: 1, skillLevel: 10),
        ),
        SimMember(_weedy),
      ],
    );
    final layout = SimLayout(
      stageId: 'main_01-07',
      squad: squad,
      placements: [
        _place(_magallan, 4, 5),
        _place(_weedy, 3, 6),
        _place('$_magallan/$_drone2', 3, 5),
        _place('$_weedy/$_cannon', 4, 6),
      ],
    );
    String code(Object? json, {int version = 2}) => encodeShareCode(
          kind: 's',
          version: version,
          payload: utf8.encode(jsonEncode(json)),
        );

    test('with summons it is version 2 and survives a round trip', () {
      final code = layout.encode();
      expect(code, startsWith('s2.'));
      final read = SimLayout.decode(code);
      expect(read.placements, layout.placements);
      expect(read.sameAs(layout), isTrue);
    });

    test('without summons it is written as before', () {
      final plain = SimLayout(
        stageId: layout.stageId,
        squad: squad,
        placements: layout.placements.take(2).toList(),
      );
      expect(plain.encode(), startsWith('s1.'));
      expect(
        utf8.decode(
          decodeShareCode(plain.encode(), kind: 's', maxVersion: 1).payload,
        ),
        '{"s":"main_01-07","m":[["$_magallan",2,1,10],"$_weedy"],'
        '"p":[[0,4,5,0],[1,3,6,0]]}',
      );
    });

    test('fits a map: summons keep their operator and its skill', () {
      final fit = layout.fittedTo(board, operators);
      expect(fit.leftOut, 0);
      expect(fit.layout.placements.toSet(), layout.placements.toSet());
      expect(fit.units.keys, contains('$_magallan/$_drone2'));

      final wrong = SimLayout(
        stageId: 'main_01-07',
        squad: squad,
        placements: [
          _place(_magallan, 4, 5),
          // Not with this skill, and one whose operator is not placed.
          _place('$_magallan/$_drone3', 4, 6),
          _place('$_weedy/$_cannon', 3, 6),
        ],
      ).fittedTo(board, operators);
      expect(wrong.layout.placements, [_place(_magallan, 4, 5)]);
      expect(wrong.leftOut, 2);
    });

    test('refuses what the app never writes', () {
      final m = [_magallan];
      for (final t in <Object?>[
        [0],
        [
          [0, _drone2, 3, 5],
        ],
        [
          [1, _drone2, 3, 5, 0],
        ],
        [
          [0, 7, 3, 5, 0],
        ],
        [
          [0, _drone2, -1, 5, 0],
        ],
        [
          [0, _drone2, 3, 5, 0],
          [0, _drone2, 3, 6, 0],
        ],
      ]) {
        expect(
          () => SimLayout.decode(code({'s': 'a', 'm': m, 't': t})),
          throwsA(isA<ShareCodeException>()),
          reason: '$t',
        );
      }
      expect(
        () => SimLayout.decode(code({'s': 'a', 'm': m}, version: 3)),
        throwsA(
          isA<ShareCodeException>()
              .having((e) => e.error, 'error', ShareCodeError.newerVersion),
        ),
      );
    });
  });
}
