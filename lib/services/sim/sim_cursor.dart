import '../../domain/stage.dart';
import 'sim_range.dart';

/// Moving a cursor over the tiles of a map with the arrow keys.

/// Where the cursor starts among [tiles]: the one closest to the middle of
/// [map], where the enemies pass; null without tiles.
GridPosition? simFirstTile(Set<GridPosition> tiles, StageMap map) {
  final row = (map.height - 1) / 2;
  final col = (map.width - 1) / 2;
  return _least(
    tiles,
    (tile) =>
        (tile.row - row) * (tile.row - row) +
        (tile.col - col) * (tile.col - col),
  );
}

/// The tile of [tiles] an arrow key goes to from [from]: the closest one in
/// that direction, where a step aside counts twice, so that a row is
/// followed over its gaps before another row is entered. Null when nothing
/// lies that way.
GridPosition? simNextTile(
  Set<GridPosition> tiles,
  GridPosition from,
  SimFacing direction,
) {
  final step = direction.step;
  int ahead(GridPosition tile) =>
      (tile.row - from.row) * step.row + (tile.col - from.col) * step.col;
  int aside(GridPosition tile) =>
      ((tile.row - from.row) * step.col).abs() +
      ((tile.col - from.col) * step.row).abs();
  return _least(
    tiles.where((tile) => ahead(tile) > 0),
    // Of two that cost the same, the one less aside.
    (tile) => ahead(tile) + 2.001 * aside(tile),
  );
}

/// The tile of the least [cost]; of equal ones the upper, then the left one.
GridPosition? _least(
  Iterable<GridPosition> tiles,
  num Function(GridPosition tile) cost,
) {
  GridPosition? best;
  num least = 0;
  for (final tile in tiles) {
    final own = cost(tile);
    if (best == null ||
        own < least ||
        own == least &&
            (tile.row > best.row ||
                tile.row == best.row && tile.col < best.col)) {
      best = tile;
      least = own;
    }
  }
  return best;
}
