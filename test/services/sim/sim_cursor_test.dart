import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/services/sim/sim_board.dart';
import 'package:arknight_nexus/services/sim/sim_cursor.dart';
import 'package:arknight_nexus/services/sim/sim_loadout.dart';
import 'package:arknight_nexus/services/sim/sim_range.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim_test_support.dart';

GridPosition _at(int row, int col) => GridPosition(row: row, col: col);

void main() {
  final operators = simOperators();
  final board = SimBoard(simStageDetail('level_main_01-07.json'));
  Set<GridPosition> open(String id) => board.openTiles(
        SimUnit(
          operator: operators[id]!,
          loadout: SimLoadout.max(operators[id]!),
        ),
        const [],
      );

  test('goes to the next tile of the row, then to other rows', () {
    final tiles = {_at(2, 1), _at(2, 2), _at(2, 5), _at(3, 4), _at(0, 1)};
    GridPosition? next(GridPosition from, SimFacing way) =>
        simNextTile(tiles, from, way);
    expect(next(_at(2, 1), SimFacing.right), _at(2, 2));
    // Over the gap: three ahead cost less than two ahead and one aside.
    expect(next(_at(2, 2), SimFacing.right), _at(2, 5));
    expect(next(_at(2, 5), SimFacing.left), _at(2, 2));
    expect(next(_at(2, 5), SimFacing.up), _at(3, 4));
    expect(next(_at(3, 4), SimFacing.down), _at(2, 5));
    expect(next(_at(2, 1), SimFacing.down), _at(0, 1));
    expect(next(_at(3, 4), SimFacing.up), isNull);
  });

  test('begins near the middle', () {
    expect(simFirstTile({_at(0, 0), _at(3, 5)}, board.map), _at(3, 5));
    expect(simFirstTile(const {}, board.map), isNull);
  });

  test('every open tile of stage 1-7 can be reached', () {
    for (final id in ['char_350_surtr', 'char_377_gdglow', 'char_400_weedy']) {
      final tiles = open(id);
      final reached = {simFirstTile(tiles, board.map)!};
      var edge = {...reached};
      while (edge.isNotEmpty) {
        edge = {
          for (final from in edge)
            for (final way in SimFacing.values)
              if (simNextTile(tiles, from, way) case final to?) to,
        }.difference(reached);
        reached.addAll(edge);
      }
      expect(reached, tiles, reason: id);
    }
  });
}
