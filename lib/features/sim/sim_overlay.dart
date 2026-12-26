import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../domain/stage.dart';
import '../../services/sim/sim_range.dart';
import '../../ui/redesign/rd_tokens.dart';
import '../stages/stage_map_geometry.dart';

/// A unit as the map draws it.
@immutable
class SimMapUnit {
  const SimMapUnit({
    required this.operatorId,
    required this.name,
    required this.tile,
    required this.facing,
    this.portrait,
    this.selected = false,
    this.ghost = false,
  });

  final String operatorId;
  final String name;
  final GridPosition tile;
  final SimFacing facing;
  final ui.Image? portrait;
  final bool selected;

  /// Under the pointer, not placed yet.
  final bool ghost;

  @override
  bool operator ==(Object other) =>
      other is SimMapUnit &&
      other.operatorId == operatorId &&
      other.name == name &&
      other.tile == tile &&
      other.facing == facing &&
      identical(other.portrait, portrait) &&
      other.selected == selected &&
      other.ghost == ghost;

  @override
  int get hashCode =>
      Object.hash(operatorId, name, tile, facing, portrait, selected, ghost);
}

/// The simulator's layer of the stage map: ranges, the tiles open to the
/// unit in hand, the units, and the four directions while one is chosen.
class SimOverlay extends StageMapOverlay {
  const SimOverlay({
    this.range = const {},
    this.covered = const {},
    this.open = const {},
    this.taken = const {},
    this.refused,
    this.units = const [],
    this.facingFrom,
  });

  /// Tiles in range, and those of them enemies pass.
  final Set<GridPosition> range;
  final Set<GridPosition> covered;

  /// Tiles that take the unit in hand, and those a device blocks.
  final Set<GridPosition> open;
  final Set<GridPosition> taken;

  /// The tile under the pointer when it takes no unit.
  final GridPosition? refused;
  final List<SimMapUnit> units;

  /// The unit whose direction is being chosen.
  final GridPosition? facingFrom;

  @override
  void paint(Canvas canvas, StageMapGeometry geometry) {
    final cell = geometry.cell;
    if (cell <= 0) {
      return;
    }
    RRect box(GridPosition tile, [double inset = 0]) => RRect.fromRectAndRadius(
          geometry.tileRect(tile.row, tile.col).deflate(inset),
          Radius.circular(math.min(4, cell * 0.12)),
        );

    final openFill = Paint()..color = RdColors.success.withValues(alpha: 0.26);
    final openLine = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = RdColors.success.withValues(alpha: 0.75);
    for (final tile in open) {
      canvas
        ..drawRRect(box(tile), openFill)
        ..drawRRect(box(tile, 0.6), openLine);
    }

    final rangeFill = Paint()..color = RdColors.accent.withValues(alpha: 0.4);
    final coveredFill = Paint()..color = RdColors.accent.withValues(alpha: 0.6);
    final coveredLine = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.4, cell * 0.05)
      ..color = RdColors.accentText;
    for (final tile in range) {
      final passed = covered.contains(tile);
      canvas.drawRRect(box(tile), passed ? coveredFill : rangeFill);
      if (passed) {
        canvas.drawRRect(box(tile, 1), coveredLine);
      }
    }

    for (final tile in taken) {
      _cross(canvas, geometry, tile, RdColors.dangerText);
    }
    if (refused case final tile?) {
      canvas.drawRRect(
        box(tile),
        Paint()..color = RdColors.danger.withValues(alpha: 0.45),
      );
    }
    for (final unit in units) {
      _unit(canvas, geometry, unit);
    }
    if (facingFrom case final from?) {
      _directions(canvas, geometry, from);
    }
  }

  void _cross(
    Canvas canvas,
    StageMapGeometry geometry,
    GridPosition tile,
    Color color,
  ) {
    final centre = geometry.centre(tile.row.toDouble(), tile.col.toDouble());
    final arm = geometry.cell * 0.22;
    final paint = Paint()
      ..color = color
      ..strokeWidth = math.max(1.5, geometry.cell * 0.06)
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(centre + Offset(-arm, -arm), centre + Offset(arm, arm), paint)
      ..drawLine(centre + Offset(arm, -arm), centre + Offset(-arm, arm), paint);
  }

  void _unit(Canvas canvas, StageMapGeometry geometry, SimMapUnit unit) {
    final cell = geometry.cell;
    final centre =
        geometry.centre(unit.tile.row.toDouble(), unit.tile.col.toDouble());
    final radius = cell * 0.36;
    final ring = unit.selected || unit.ghost ? RdColors.accent : RdColors.text;
    if (unit.ghost) {
      canvas.saveLayer(null, Paint()..color = const Color(0xB3FFFFFF));
    }

    // Which way it looks: a wedge between the ring and the tile's edge.
    final ahead = _direction(unit.facing);
    final side = Offset(-ahead.dy, ahead.dx);
    final base = centre + ahead * (radius + cell * 0.02);
    canvas
      ..drawPath(
        Path()
          ..addPolygon(
            [
              base + side * cell * 0.2,
              base + ahead * cell * 0.17,
              base - side * cell * 0.2,
            ],
            true,
          ),
        Paint()..color = ring,
      )
      ..drawCircle(centre, radius, Paint()..color = RdColors.surface3);

    final portrait = unit.portrait;
    if (portrait != null) {
      canvas
        ..save()
        ..clipPath(
          Path()..addOval(Rect.fromCircle(center: centre, radius: radius)),
        );
      final width = portrait.width.toDouble();
      final height = portrait.height.toDouble();
      final edge = math.min(width, height);
      canvas
        ..drawImageRect(
          portrait,
          Rect.fromLTWH((width - edge) / 2, 0, edge, edge),
          Rect.fromCircle(center: centre, radius: radius),
          Paint()..filterQuality = FilterQuality.medium,
        )
        ..restore();
    } else {
      final name = unit.name.trim();
      final text = TextPainter(
        text: TextSpan(
          text: name.isEmpty
              ? ''
              : String.fromCharCode(name.runes.first).toUpperCase(),
          style: TextStyle(
            fontFamily: RdText.fontFamily,
            fontFamilyFallback: RdText.fontFallback,
            fontSize: radius,
            height: 1,
            fontWeight: FontWeight.w700,
            color: RdColors.text,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text
        ..paint(canvas, centre - Offset(text.width / 2, text.height / 2))
        ..dispose();
    }
    canvas.drawCircle(
      centre,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.5, cell * (unit.selected ? 0.08 : 0.05))
        ..color = ring,
    );
    if (unit.ghost) {
      canvas.restore();
    }
  }

  /// An arrow on each of the four sides of the unit's tile.
  void _directions(
    Canvas canvas,
    StageMapGeometry geometry,
    GridPosition from,
  ) {
    final cell = geometry.cell;
    final centre = geometry.centre(from.row.toDouble(), from.col.toDouble());
    final fill = Paint()..color = RdColors.text;
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = math.max(2, cell * 0.08)
      ..color = RdColors.bg;
    for (final facing in SimFacing.values) {
      final ahead = _direction(facing);
      final side = Offset(-ahead.dy, ahead.dx);
      final base = centre + ahead * cell * 0.78;
      final arrow = Path()
        ..addPolygon(
          [
            base + side * cell * 0.24,
            base + ahead * cell * 0.3,
            base - side * cell * 0.24,
          ],
          true,
        );
      canvas
        ..drawPath(arrow, outline)
        ..drawPath(arrow, fill);
    }
  }

  /// On the canvas, where rows run down.
  Offset _direction(SimFacing facing) {
    final step = facing.step;
    return Offset(step.col.toDouble(), -step.row.toDouble());
  }

  @override
  bool shouldRepaint(SimOverlay previous) =>
      !setEquals(previous.range, range) ||
      !setEquals(previous.covered, covered) ||
      !setEquals(previous.open, open) ||
      !setEquals(previous.taken, taken) ||
      previous.refused != refused ||
      previous.facingFrom != facingFrom ||
      !listEquals(previous.units, units);
}
