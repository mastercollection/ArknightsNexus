import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/services/sim/sim_range.dart';
import 'package:flutter_test/flutter_test.dart';

/// A reach drawn like the game draws it: `O` the unit, looking right.
SimReach _reach(List<String> rows) {
  final up = rows.indexWhere((row) => row.contains('O'));
  final origin = rows[up].indexOf('O');
  return SimReach({
    for (final (index, row) in rows.indexed)
      for (var col = 0; col < row.length; col++)
        if (row[col] != '.') (row: up - index, col: col - origin),
  });
}

GridPosition _at(int row, int col) => GridPosition(row: row, col: col);

void main() {
  const map = StageMap(width: 9, height: 7);

  test('turns with the facing', () {
    // Lopsided on purpose: one tile to the left of the unit, two ahead.
    final reach = _reach(['#..', 'O##']);
    final unit = _at(3, 4);
    expect(reach.tilesOn(map, unit, SimFacing.right), {
      _at(3, 4),
      _at(3, 5),
      _at(3, 6),
      _at(4, 4),
    });
    expect(reach.tilesOn(map, unit, SimFacing.up), {
      _at(3, 4),
      _at(4, 4),
      _at(5, 4),
      _at(3, 3),
    });
    expect(reach.tilesOn(map, unit, SimFacing.left), {
      _at(3, 4),
      _at(3, 3),
      _at(3, 2),
      _at(2, 4),
    });
    expect(reach.tilesOn(map, unit, SimFacing.down), {
      _at(3, 4),
      _at(2, 4),
      _at(1, 4),
      _at(3, 5),
    });
  });

  test('leaves out what lies outside the map', () {
    final reach = _reach(['###', 'O##', '###']);
    expect(reach.tilesOn(map, _at(0, 7), SimFacing.right), {
      _at(0, 7),
      _at(0, 8),
      _at(1, 7),
      _at(1, 8),
    });
  });

  test('a skill can reach the whole map', () {
    expect(
      SimReach.everywhere.tilesOn(map, _at(0, 0), SimFacing.up),
      hasLength(9 * 7),
    );
  });

  test('a line runs to the edge of the map', () {
    const line = SimReach.straightAhead;
    final unit = _at(3, 4);
    expect(line.tilesOn(map, unit, SimFacing.right), {
      for (var col = 4; col < 9; col++) _at(3, col),
    });
    expect(line.tilesOn(map, unit, SimFacing.down), {
      for (var row = 0; row <= 3; row++) _at(row, 4),
    });
    expect(identical(line.extended(1), line), isTrue);
    expect(line.sameAs(_reach(['O'])), isFalse);
  });

  test('a range along the ground goes round high ground', () {
    StageTile tile(String height) => StageTile(
          tileKey: '',
          heightType: height,
          buildableType: 'ALL',
          passableMask: '',
        );
    // From the bottom row up; `^` is high ground.
    const rows = ['.....', '.O^..', '.^...'];
    final walls = StageMap(
      width: 5,
      height: 3,
      tiles: [
        for (final row in rows)
          for (final cell in row.split(''))
            tile(cell == '^' ? 'HIGHLAND' : 'LOWLAND'),
      ],
    );
    // The normal range keeps its tile on the wall.
    const reach =
        SimReach({(row: 0, col: 0), (row: 0, col: 1)}, groundSteps: 3);
    for (final (facing, wall) in [
      (SimFacing.right, _at(1, 2)),
      (SimFacing.up, _at(2, 1)),
    ]) {
      expect(reach.tilesOn(walls, _at(1, 1), facing), {
        wall,
        _at(1, 1),
        _at(1, 0),
        _at(0, 1),
        _at(0, 0),
        _at(2, 0),
        _at(0, 2),
        _at(0, 3),
      });
    }
  });

  test('gets longer and shorter ahead, row by row', () {
    final reach = _reach(['##.', 'O##', '##.']);
    expect(
      reach.extended(1).sameAs(_reach(['###.', 'O###', '###.'])),
      isTrue,
    );
    expect(reach.extended(-1).sameAs(_reach(['#.', 'O#', '#.'])), isTrue);
    // No row disappears, however short it gets.
    expect(reach.extended(-9).sameAs(_reach(['#', 'O', '#'])), isTrue);
    expect(identical(reach.extended(0), reach), isTrue);
  });

  test('reads a range of the table', () {
    const range = OperatorRange(
      id: '2-2',
      grids: [
        OperatorRangeGrid(row: 0, col: 0),
        OperatorRangeGrid(row: 0, col: 1),
        OperatorRangeGrid(row: 0, col: 2),
      ],
    );
    expect(SimReach.of(range).sameAs(_reach(['O##'])), isTrue);
  });

  test('a tap says where to look', () {
    final unit = _at(3, 4);
    expect(SimFacing.towards(unit, _at(3, 8)), SimFacing.right);
    expect(SimFacing.towards(unit, _at(4, 0)), SimFacing.left);
    expect(SimFacing.towards(unit, _at(6, 5)), SimFacing.up);
    expect(SimFacing.towards(unit, _at(1, 5)), SimFacing.down);
    expect(SimFacing.towards(unit, _at(4, 5)), SimFacing.right);
    expect(SimFacing.towards(unit, unit), isNull);
  });
}
