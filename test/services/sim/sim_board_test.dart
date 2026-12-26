import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/services/sim/sim_board.dart';
import 'package:arknight_nexus/services/sim/sim_loadout.dart';
import 'package:arknight_nexus/services/sim/sim_range.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim_test_support.dart';

GridPosition _at(int row, int col) => GridPosition(row: row, col: col);

void main() {
  final operators = simOperators();
  final units = {
    for (final operator in operators.values)
      operator.id:
          SimUnit(operator: operator, loadout: SimLoadout.max(operator)),
  };
  SimUnit unit(String id) => units[id]!;
  final melee = unit('char_350_surtr');
  final ranged = unit('char_377_gdglow');
  final pusher = unit('char_400_weedy');
  final robot = unit('char_286_cast3');

  // Stage 1-7: a device on row 3, column 3.
  final board = SimBoard(simStageDetail('level_main_01-07.json'));

  SimRefusal? refusal(
    SimUnit unit,
    GridPosition tile, [
    List<SimPlacement> placed = const [],
  ]) =>
      board.refusal(unit, tile, placed: placed, units: units);

  group('stage 1-7', () {
    test('melee and ranged tiles', () {
      expect(refusal(melee, _at(3, 2)), isNull);
      expect(refusal(melee, _at(4, 1)), SimRefusal.tile);
      expect(refusal(ranged, _at(4, 1)), isNull);
      expect(refusal(ranged, _at(3, 2)), SimRefusal.tile);
      expect(refusal(pusher, _at(3, 2)), isNull);
      expect(refusal(pusher, _at(4, 1)), isNull);
      // The gate, the goal and the edge take nobody.
      for (final tile in [_at(3, 0), _at(5, 10), _at(6, 6)]) {
        expect(refusal(pusher, tile), SimRefusal.tile);
      }
    });

    test('the open tiles are the ones it accepts', () {
      const placed = [
        SimPlacement(
          operatorId: 'char_188_helage',
          tile: GridPosition(row: 3, col: 2),
        ),
      ];
      final open = board.openTiles(melee, placed);
      for (var row = 0; row < board.map.height; row++) {
        for (var col = 0; col < board.map.width; col++) {
          final tile = _at(row, col);
          expect(
            open.contains(tile),
            refusal(melee, tile, placed) == null,
            reason: '$row,$col',
          );
        }
      }
      expect(open, isNot(contains(_at(3, 2))));
    });

    test('one unit per tile, and a unit may move onto itself', () {
      const placed = [
        SimPlacement(
          operatorId: 'char_350_surtr',
          tile: GridPosition(row: 3, col: 2),
        ),
      ];
      expect(refusal(pusher, _at(3, 2), placed), SimRefusal.unit);
      expect(refusal(melee, _at(3, 2), placed), isNull);
    });

    test('the deployment limit, without the robots', () {
      final others = units.values
          .where((unit) => unit.counts && unit.standsOn.melee)
          .where((unit) => unit.id != melee.id)
          .take(8)
          .toList();
      expect(others, hasLength(8));
      final tiles = board.openTiles(melee, const []).toList();
      final placed = [
        for (final (index, unit) in others.indexed)
          SimPlacement(operatorId: unit.id, tile: tiles[index]),
      ];
      expect(board.limit, 8);
      expect(board.deployed(placed, units), 8);
      expect(refusal(melee, tiles[8], placed), SimRefusal.limit);
      expect(refusal(robot, tiles[8], placed), isNull);
      // Moving one that is there already stays possible.
      expect(refusal(others.first, tiles[8], placed), isNull);
      // One over the limit is not on the map.
      final over = [
        ...placed,
        SimPlacement(operatorId: melee.id, tile: tiles[8]),
      ];
      expect(board.standing(over, units), placed);
    });

    test('a changed member goes before the others', () {
      final tight = SimBoard(
        StageDetail(
          stageId: 'x',
          map: board.map,
          options: const StageOptions(
            characterLimit: 1,
            maxLifePoint: 1,
            initialCost: 1,
            maxCost: 1,
            costIncreaseTime: 1,
          ),
        ),
      );
      const nearl = SimPlacement(
        operatorId: 'char_1014_nearl2',
        tile: GridPosition(row: 3, col: 2),
      );
      const surtr = SimPlacement(
        operatorId: 'char_350_surtr',
        tile: GridPosition(row: 3, col: 4),
      );
      // Her third skill, unlike the second, takes a slot.
      expect(tight.standing(const [nearl, surtr], units), [nearl]);
      expect(
        tight.standing(const [nearl, surtr], units, changed: nearl.operatorId),
        [surtr],
      );
    });

    test('who left the squad is off the map', () {
      const placed = [
        SimPlacement(
          operatorId: 'char_350_surtr',
          tile: GridPosition(row: 3, col: 2),
        ),
        SimPlacement(
          operatorId: 'gone',
          tile: GridPosition(row: 3, col: 1),
        ),
        // Off the map of this stage, and on a tile it cannot take.
        SimPlacement(
          operatorId: 'char_377_gdglow',
          tile: GridPosition(row: 30, col: 1),
        ),
        SimPlacement(
          operatorId: 'char_213_mostma',
          tile: GridPosition(row: 3, col: 4),
        ),
      ];
      expect(board.standing(placed, units), [placed.first]);
    });

    test('route tiles and lanes under a range', () {
      // Surtr on the middle lane, looking at the goal: her tile and the
      // one before it.
      final tiles =
          melee.ranges.attack.tilesOn(board.map, _at(3, 2), SimFacing.left);
      expect(tiles, {_at(3, 2), _at(3, 1)});
      final covered = board.coverage(tiles);
      expect(covered.ground, tiles);
      expect(covered.air, isEmpty);
      expect(board.lanesThrough(tiles), {0, 1, 2});
      // The upper right corner sees the first lane only.
      expect(board.lanesThrough({_at(5, 9)}), hasLength(1));
      expect(board.lanesThrough({_at(6, 0)}), isEmpty);
    });
  });

  test('a device takes its tile, one that comes later does not', () {
    final detail = simStageDetail('level_main_01-07.json');
    StageDetail withDevice({required bool hidden}) => StageDetail(
          stageId: detail.stageId,
          options: detail.options,
          map: detail.map,
          devices: [
            StageDevice(
              characterKey: 'trap_020_roadblock',
              position: _at(3, 2),
              hidden: hidden,
            ),
          ],
        );
    final now = SimBoard(withDevice(hidden: false));
    expect(
      now.refusal(melee, _at(3, 2), placed: const [], units: units),
      SimRefusal.device,
    );
    expect(now.openTiles(melee, const []), isNot(contains(_at(3, 2))));
    expect(now.blockedTiles(melee), {_at(3, 2)});
    expect(now.blockedTiles(ranged), isEmpty);
    final later = SimBoard(withDevice(hidden: true));
    expect(
      later.refusal(melee, _at(3, 2), placed: const [], units: units),
      isNull,
    );
  });

  test('a limit of 0 is no limit known', () {
    final detail = simStageDetail('level_main_01-07.json');
    final open = SimBoard(
      StageDetail(
        stageId: 'x',
        map: detail.map,
        options: const StageOptions(
          characterLimit: 0,
          maxLifePoint: 1,
          initialCost: 1,
          maxCost: 1,
          costIncreaseTime: 1,
        ),
      ),
    );
    expect(open.limit, isNull);
    expect(open.hasRoom(melee, placed: const [], units: units), isTrue);
  });

  test('a flying route is the tiles its straight line crosses', () {
    // Lane 1 of this level flies from row 6, column 6 to row 3, column 12.
    final air = SimBoard(simStageDetail('level_act38side_sub-1-5.json'));
    expect(air.airRoute, {
      _at(6, 6),
      _at(6, 7),
      _at(5, 7),
      _at(5, 8),
      _at(4, 8),
      _at(4, 9),
      _at(3, 9),
      _at(3, 10),
      _at(3, 11),
      _at(3, 12),
    });
    expect(air.groundRoute, contains(_at(6, 0)));
  });
}
