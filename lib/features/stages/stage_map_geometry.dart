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
  factory StageMapGeometry.fit(StageMap map, Size size) =>
      throw UnimplementedError();

  final int rows;
  final int cols;
  final double cell;
  final double inset;

  Size get size => throw UnimplementedError();

  Offset centre(double row, double col) => throw UnimplementedError();

  Rect tileRect(int row, int col) => throw UnimplementedError();

  /// The tile under [local]; null outside the map.
  GridPosition? tileAt(Offset local) => throw UnimplementedError();
}

/// Extra drawing on the map, above the tiles and paths and below the enemies.
abstract class StageMapOverlay {
  const StageMapOverlay();

  void paint(Canvas canvas, StageMapGeometry geometry);

  bool shouldRepaint(covariant StageMapOverlay previous) => true;
}
