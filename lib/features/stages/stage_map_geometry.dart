import 'dart:ui';

import '../../domain/stage.dart';

/// Where the tiles of a stage map sit inside the painted box.
final class StageMapGeometry {
  const StageMapGeometry({
    required this.rows,
    required this.cols,
    required this.cell,
    this.inset = 2,
  });

  /// The geometry `StageMapPainter` uses for [size].
  factory StageMapGeometry.fit(StageMap map, Size size) {
    const inset = 2.0;
    return StageMapGeometry(
      rows: map.height,
      cols: map.width,
      cell: map.width == 0 ? 0 : (size.width - inset * 2) / map.width,
    );
  }

  final int rows;
  final int cols;

  /// Side of a tile's square.
  final double cell;

  /// Margin between the box and the tiles, on every side.
  final double inset;

  /// The painted box.
  Size get size => Size(cols * cell + inset * 2, rows * cell + inset * 2);

  /// The middle of a tile, or a point between tiles for an enemy on its
  /// way. Rows count from the bottom, as in the game; the bottom row is
  /// drawn last.
  Offset centre(double row, double col) => Offset(
        inset + (col + 0.5) * cell,
        inset + (rows - 1 - row + 0.5) * cell,
      );

  /// The drawn square of a tile, a pixel inside its cell on every side.
  Rect tileRect(int row, int col) => Rect.fromLTWH(
        inset + col * cell + 1,
        inset + (rows - 1 - row) * cell + 1,
        cell - 2,
        cell - 2,
      );

  /// The tile under [local]; null outside the map.
  GridPosition? tileAt(Offset local) {
    if (cell <= 0) {
      return null;
    }
    final col = ((local.dx - inset) / cell).floor();
    final fromTop = ((local.dy - inset) / cell).floor();
    if (col < 0 || col >= cols || fromTop < 0 || fromTop >= rows) {
      return null;
    }
    return GridPosition(row: rows - 1 - fromTop, col: col);
  }
}

/// Extra drawing on the map, above the tiles and paths and below the enemies.
abstract class StageMapOverlay {
  const StageMapOverlay();

  void paint(Canvas canvas, StageMapGeometry geometry);

  bool shouldRepaint(covariant StageMapOverlay previous) => true;
}
