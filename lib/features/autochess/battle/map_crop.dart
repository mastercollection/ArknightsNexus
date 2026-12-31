import 'dart:ui';

import '../../../domain/stage.dart';
import '../../stages/stage_map_geometry.dart';
import '../../../ui/redesign/rd_tokens.dart';

/// The tile between the fields of a map that has several.
const _betweenFields = 'tile_acempty';

const _emptyTiles = {_betweenFields, 'tile_empty', 'tile_forbidden'};

/// The map of [detail] without the empty rows and columns around it, its
/// devices moved along: tiles and devices only. The files of the mode's
/// maps have a placeholder enemy with a path, which nothing here should
/// show. A map with nothing on it stays as it is.
StageDetail autochessMapOf(StageDetail detail) {
  final map = detail.map;
  final placed = {
    for (final device in detail.devices)
      (device.position.row, device.position.col),
  };
  var top = -1, bottom = map.height, left = map.width, right = -1;
  for (var row = 0; row < map.height; row++) {
    for (var col = 0; col < map.width; col++) {
      final tile = map.tileAt(GridPosition(row: row, col: col));
      if (_emptyTiles.contains(tile.tileKey) && !placed.contains((row, col))) {
        continue;
      }
      if (row < bottom) bottom = row;
      if (row > top) top = row;
      if (col < left) left = col;
      if (col > right) right = col;
    }
  }
  if (top < 0) {
    bottom = 0;
    left = 0;
    top = map.height - 1;
    right = map.width - 1;
  }
  return StageDetail(
    stageId: detail.stageId,
    options: detail.options,
    map: StageMap(
      width: right - left + 1,
      height: top - bottom + 1,
      tiles: [
        for (var row = bottom; row <= top; row++)
          for (var col = left; col <= right; col++)
            map.tileAt(GridPosition(row: row, col: col)),
      ],
    ),
    devices: [
      for (final device in detail.devices)
        StageDevice(
          characterKey: device.characterKey,
          position: GridPosition(
            row: device.position.row - bottom,
            col: device.position.col - left,
          ),
          hidden: device.hidden,
        ),
    ],
  );
}

/// The tiles between the fields of [map].
List<GridPosition> autochessGapsOf(StageMap map) => [
      for (var row = 0; row < map.height; row++)
        for (var col = 0; col < map.width; col++)
          if (GridPosition(row: row, col: col) case final position
              when map.tileAt(position).tileKey == _betweenFields)
            position,
    ];

/// Paints over the tiles between the fields: the map's painter gives them
/// the colour of a tile that is closed.
class AutochessGapOverlay extends StageMapOverlay {
  const AutochessGapOverlay(this.gaps);

  final List<GridPosition> gaps;

  @override
  void paint(Canvas canvas, StageMapGeometry geometry) {
    final paint = Paint()..color = RdColors.bg;
    for (final gap in gaps) {
      canvas.drawRect(
        geometry.tileRect(gap.row, gap.col).inflate(1),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(AutochessGapOverlay previous) =>
      !identical(previous.gaps, gaps);
}
