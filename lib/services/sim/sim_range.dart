import 'dart:math' as math;

import '../../domain/operator.dart';
import '../../domain/stage.dart';

/// Which way a unit on the map looks. The turns are quarter turns to the
/// left (counter-clockwise on the map) from [right], the way the game's
/// range table is written.
enum SimFacing {
  right(0),
  up(1),
  left(2),
  down(3);

  const SimFacing(this.turns);

  final int turns;

  /// The facing of a tap on [to] for a unit on [from]: along the longer of
  /// the two distances, sideways when they are equal; null on the unit
  /// itself.
  static SimFacing? towards(GridPosition from, GridPosition to) {
    final rows = to.row - from.row;
    final cols = to.col - from.col;
    if (rows == 0 && cols == 0) {
      return null;
    }
    if (cols.abs() >= rows.abs()) {
      return cols > 0 ? right : left;
    }
    return rows > 0 ? up : down;
  }

  /// Map rows and columns ahead of the unit.
  ({int row, int col}) get step => switch (this) {
        right => (row: 0, col: 1),
        up => (row: 1, col: 0),
        left => (row: 0, col: -1),
        down => (row: -1, col: 0),
      };
}

/// The tiles a unit reaches, seen from the unit: columns ahead of it, rows
/// to its left counted up. Some skills reach what depends on the map as well:
/// [wholeMap], [toEdge] and [groundSteps].
class SimReach {
  const SimReach(
    this.cells, {
    this.wholeMap = false,
    this.toEdge = false,
    this.groundSteps = 0,
  });

  factory SimReach.of(OperatorRange range) => SimReach({
        for (final grid in range.grids) (row: grid.row, col: grid.col),
      });

  static const everywhere = SimReach({}, wholeMap: true);
  static const straightAhead = SimReach({(row: 0, col: 0)}, toEdge: true);

  final Set<({int row, int col})> cells;

  /// Every tile of the map.
  final bool wholeMap;

  /// Also the unit's own row ahead of it, to the edge of the map.
  final bool toEdge;

  /// Also the ground tiles so many steps away, 0 for none. The game says
  /// "along ground tiles, up to 3 tiles"; that a step goes to one of the
  /// four tiles beside and that high ground stops it is our reading.
  final int groundSteps;

  /// Whether [cells] alone say what is reached, on every map.
  bool get isGrid => !wholeMap && !toEdge && groundSteps == 0;

  /// This reach with every row [tiles] tiles longer ahead, or shorter when
  /// [tiles] is negative: what the tables call
  /// `ability_range_forward_extend` and the game "attack range +1".
  ///
  /// The tables give the number only. Lengthening each row at its far end is
  /// our reading of it; a row never loses its last tile.
  SimReach extended(int tiles) {
    if (tiles == 0 || !isGrid) {
      return this;
    }
    final rows = <int, ({int first, int last})>{};
    for (final cell in cells) {
      final row = rows[cell.row];
      rows[cell.row] = row == null
          ? (first: cell.col, last: cell.col)
          : (
              first: math.min(row.first, cell.col),
              last: math.max(row.last, cell.col),
            );
    }
    return SimReach({
      for (final cell in cells)
        if (cell.col <=
            math.max(rows[cell.row]!.first, rows[cell.row]!.last + tiles))
          cell,
      for (final MapEntry(key: row, value: ends) in rows.entries)
        for (var col = ends.last + 1; col <= ends.last + tiles; col++)
          (row: row, col: col),
    });
  }

  /// The tiles of [map] a unit on [at] that looks [facing] reaches; what
  /// lies outside the map is left out.
  Set<GridPosition> tilesOn(StageMap map, GridPosition at, SimFacing facing) {
    if (wholeMap) {
      return {
        for (var row = 0; row < map.height; row++)
          for (var col = 0; col < map.width; col++)
            GridPosition(row: row, col: col),
      };
    }
    final tiles = <GridPosition>{};
    for (final cell in cells) {
      final (row, col) = switch (facing) {
        SimFacing.right => (cell.row, cell.col),
        SimFacing.up => (cell.col, -cell.row),
        SimFacing.left => (-cell.row, -cell.col),
        SimFacing.down => (-cell.col, cell.row),
      };
      final tile = GridPosition(row: at.row + row, col: at.col + col);
      if (tile.row >= 0 &&
          tile.row < map.height &&
          tile.col >= 0 &&
          tile.col < map.width) {
        tiles.add(tile);
      }
    }
    if (toEdge) {
      final step = facing.step;
      var row = at.row;
      var col = at.col;
      while (row >= 0 && row < map.height && col >= 0 && col < map.width) {
        tiles.add(GridPosition(row: row, col: col));
        row += step.row;
        col += step.col;
      }
    }
    if (groundSteps > 0) {
      tiles.addAll(_alongGround(map, at));
    }
    return tiles;
  }

  Set<GridPosition> _alongGround(StageMap map, GridPosition at) {
    final reached = {at};
    var edge = {at};
    for (var step = 0; step < groundSteps; step++) {
      edge = {
        for (final from in edge)
          for (final SimFacing(step: (:row, :col)) in SimFacing.values)
            if (from.row + row >= 0 &&
                from.row + row < map.height &&
                from.col + col >= 0 &&
                from.col + col < map.width)
              GridPosition(row: from.row + row, col: from.col + col),
      }..removeWhere(
          (tile) => reached.contains(tile) || map.tileAt(tile).isHighland,
        );
      reached.addAll(edge);
    }
    return reached;
  }

  bool sameAs(SimReach other) =>
      wholeMap == other.wholeMap &&
      toEdge == other.toEdge &&
      groundSteps == other.groundSteps &&
      cells.length == other.cells.length &&
      cells.containsAll(other.cells);
}
