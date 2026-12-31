import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/sim/sim_board.dart';
import '../../services/sim/sim_drawing.dart';
import '../stages/stage_map_geometry.dart';
import 'sim_overlay.dart';

/// Names every tile of the map for screen readers. Laid over the player as
/// a foreground: it draws nothing and takes no pointer.
class SimMapSemantics extends CustomPainter {
  const SimMapSemantics({
    required this.map,
    required this.paintKey,
    required this.mapKey,
    required this.labelOf,
    required this.cursor,
    required this.onTap,
  });

  final StageMap map;

  /// The widget this is painted over.
  final GlobalKey paintKey;

  /// The box that is exactly the map, somewhere inside it.
  final GlobalKey mapKey;
  final String Function(GridPosition tile) labelOf;

  /// The tile the arrow keys are on.
  final GridPosition? cursor;
  final ValueChanged<GridPosition> onTap;

  @override
  void paint(Canvas canvas, Size size) {}

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
        // Asked for after the layout, so the map is where it will be drawn.
        final box = mapKey.currentContext?.findRenderObject();
        final paint = paintKey.currentContext?.findRenderObject();
        if (box is! RenderBox || !box.hasSize || paint == null) {
          return const [];
        }
        final geometry = StageMapGeometry.fit(map, box.size);
        final origin = box.localToGlobal(Offset.zero, ancestor: paint);
        return [
          // Top row first, as it is read.
          for (var row = map.height - 1; row >= 0; row--)
            for (var col = 0; col < map.width; col++)
              if (GridPosition(row: row, col: col) case final tile)
                CustomPainterSemantics(
                  key: ValueKey((row, col)),
                  rect: geometry.tileRect(row, col).shift(origin),
                  properties: SemanticsProperties(
                    label: labelOf(tile),
                    button: true,
                    focused: tile == cursor,
                    textDirection: TextDirection.ltr,
                    onTap: () => onTap(tile),
                  ),
                ),
        ];
      };

  @override
  bool shouldRepaint(SimMapSemantics oldDelegate) => false;

  /// Every rebuild of the map can change what a tile holds.
  @override
  bool shouldRebuildSemantics(SimMapSemantics oldDelegate) => true;
}

/// What a tile of the map holds, in words: `Row 3, column 5, melee tile,
/// Surtr facing right`.
String simTileText(
  NexusI18n i18n,
  SimBoard board,
  SimOverlay overlay,
  GridPosition tile,
) {
  final map = board.map;
  final unit = overlay.units.where((unit) => unit.tile == tile).firstOrNull;
  final label = simLabelAt(overlay.drawings, tile);
  final ground = board.groundRoute.contains(tile);
  final air = board.airRoute.contains(tile);
  return [
    // Counted from the top left corner, as the map is seen.
    i18n.t('sim.tile.at', {
      'row': map.height - tile.row,
      'col': tile.col + 1,
    }),
    i18n.t(
      switch (map.tileAt(tile).buildableType) {
        'ALL' => 'sim.position.both',
        'MELEE' => 'sim.position.melee',
        'RANGED' => 'sim.position.ranged',
        _ => 'sim.tile.closed',
      },
    ),
    if (board.devices.contains(tile)) i18n.t('sim.tile.device'),
    if (ground || air) i18n.t('sim.tile.route'),
    if (unit != null)
      '${unit.name} (${[
        if (unit.tokenId != null) i18n.t('sim.summon'),
        i18n.t('sim.facing.${unit.facing.name}'),
      ].join(', ')})',
    if (overlay.range.contains(tile)) i18n.t('sim.tile.inRange'),
    if (overlay.open.contains(tile)) i18n.t('sim.key.open'),
    if (label != null) i18n.t('sim.tile.label', {'text': label.text}),
    for (final drawing in overlay.drawings)
      if (drawing case SimArrow(:final from, :final to) when from == tile)
        i18n.t('sim.tile.arrow', {
          'row': map.height - to.row,
          'col': to.col + 1,
        }),
  ].join(', ');
}
