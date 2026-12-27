import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../domain/stage.dart';
import '../../services/sim/sim_drawing.dart';
import '../../services/sim/sim_range.dart';
import '../../services/sim/sim_summons.dart';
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
    this.tokenId,
  });

  final String operatorId;

  /// The summon of [operatorId] this is; null for the operator. The map
  /// draws a summon as a square, an operator as a circle.
  final String? tokenId;
  final String name;
  final GridPosition tile;
  final SimFacing facing;
  final ui.Image? portrait;
  final bool selected;

  /// Under the pointer, not placed yet.
  final bool ghost;

  /// `SimUnit.id` of what is drawn.
  String get unitId => switch (tokenId) {
        final tokenId? => simSummonId(operatorId, tokenId),
        null => operatorId,
      };

  @override
  bool operator ==(Object other) =>
      other is SimMapUnit &&
      other.operatorId == operatorId &&
      other.tokenId == tokenId &&
      other.name == name &&
      other.tile == tile &&
      other.facing == facing &&
      identical(other.portrait, portrait) &&
      other.selected == selected &&
      other.ghost == ghost;

  @override
  int get hashCode => Object.hash(
        operatorId,
        tokenId,
        name,
        tile,
        facing,
        portrait,
        selected,
        ghost,
      );
}

/// The simulator's layer of the stage map: ranges, the tiles open to the
/// unit in hand, the units, the four directions while one is chosen, and the
/// player's own arrows and labels.
class SimOverlay extends StageMapOverlay {
  const SimOverlay({
    this.range = const {},
    this.covered = const {},
    this.open = const {},
    this.taken = const {},
    this.refused,
    this.units = const [],
    this.facingFrom,
    this.drawings = const [],
    this.arrowFrom,
    this.arrowTo,
    this.cursor,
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
  final List<SimDrawing> drawings;

  /// Where the arrow being drawn begins, and the tile it would end on.
  final GridPosition? arrowFrom;
  final GridPosition? arrowTo;

  /// The tile the arrow keys are on.
  final GridPosition? cursor;

  static const _ink = RdColors.warningText;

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
    for (final drawing in drawings) {
      if (drawing is SimArrow) {
        _arrow(canvas, geometry, drawing);
      }
    }
    if (arrowFrom case final from?) {
      _outline(canvas, box(from, 1), _ink, cell);
      if (arrowTo case final to? when to != from) {
        _arrow(canvas, geometry, SimArrow(from, to), draft: true);
      }
    }
    // The labels last: a text under an arrow cannot be read.
    for (final drawing in drawings) {
      if (drawing is SimLabel) {
        _label(canvas, geometry, drawing);
      }
    }
    if (cursor case final tile?) {
      _outline(canvas, box(tile, -1), RdColors.text, cell);
    }
  }

  /// A line round a tile that shows on every colour of the map.
  void _outline(Canvas canvas, RRect box, Color color, double cell) {
    final paint = Paint()..style = PaintingStyle.stroke;
    canvas
      ..drawRRect(
        box,
        paint
          ..strokeWidth = math.max(4, cell * 0.12)
          ..color = RdColors.bg,
      )
      ..drawRRect(
        box,
        paint
          ..strokeWidth = math.max(2, cell * 0.06)
          ..color = color,
      );
  }

  void _arrow(
    Canvas canvas,
    StageMapGeometry geometry,
    SimArrow arrow, {
    bool draft = false,
  }) {
    final cell = geometry.cell;
    final from =
        geometry.centre(arrow.from.row.toDouble(), arrow.from.col.toDouble());
    final to =
        geometry.centre(arrow.to.row.toDouble(), arrow.to.col.toDouble());
    final ahead = (to - from) / (to - from).distance;
    final side = Offset(-ahead.dy, ahead.dx);
    final tip = to + ahead * cell * 0.18;
    final neck = tip - ahead * cell * 0.36;
    final width = math.max(2.5, cell * 0.09);
    final color = draft ? _ink.withValues(alpha: 0.6) : _ink;
    final head = Path()
      ..addPolygon(
        [tip, neck + side * cell * 0.2, neck - side * cell * 0.2],
        true,
      );
    final edge = Paint()
      ..color = RdColors.bg
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    canvas
      ..drawLine(from, neck, edge..strokeWidth = width + 3)
      ..drawPath(head, edge..strokeWidth = 3)
      ..drawCircle(from, width * 1.1 + 1.5, Paint()..color = RdColors.bg)
      ..drawLine(
        from,
        neck,
        Paint()
          ..color = color
          ..strokeWidth = width,
      )
      ..drawCircle(from, width * 1.1, Paint()..color = color)
      ..drawPath(head, Paint()..color = color);
  }

  /// The text on its tile, or on the tile's lower edge when a unit stands
  /// there; moved inside the map when the tile is at the edge.
  void _label(Canvas canvas, StageMapGeometry geometry, SimLabel label) {
    final cell = geometry.cell;
    final text = TextPainter(
      text: TextSpan(
        text: label.text,
        style: TextStyle(
          fontFamily: RdText.fontFamily,
          fontFamilyFallback: RdText.fontFallback,
          fontSize: (cell * 0.26).clamp(11.0, 14.0),
          height: 1.2,
          fontWeight: FontWeight.w600,
          color: RdColors.text,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 3,
      ellipsis: '…',
    )..layout(maxWidth: math.max(150, cell * 4.5));
    final size = Size(text.width + 12, text.height + 5);
    final tile = geometry.tileRect(label.tile.row, label.tile.col);
    final map = geometry.size;
    double inside(double value, double room) =>
        value.clamp(1.0, math.max(1.0, room - 1)).toDouble();
    final box = Rect.fromLTWH(
      inside(tile.center.dx - size.width / 2, map.width - size.width),
      inside(
        units.any((unit) => unit.tile == label.tile)
            ? tile.bottom - size.height / 2
            : tile.center.dy - size.height / 2,
        map.height - size.height,
      ),
      size.width,
      size.height,
    );
    final shape = RRect.fromRectAndRadius(box, const Radius.circular(5));
    canvas
      ..drawRRect(shape, Paint()..color = RdColors.bg.withValues(alpha: 0.88))
      ..drawRRect(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = _ink,
      );
    text
      ..paint(canvas, box.topLeft + const Offset(6, 2.5))
      ..dispose();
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

    final frame = Rect.fromCircle(center: centre, radius: radius);
    final shape = unit.tokenId == null
        ? (Path()..addOval(frame))
        : (Path()
          ..addRRect(
            RRect.fromRectAndRadius(frame, Radius.circular(cell * 0.1)),
          ));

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
      ..drawPath(shape, Paint()..color = RdColors.surface3);

    final portrait = unit.portrait;
    if (portrait != null) {
      canvas
        ..save()
        ..clipPath(shape);
      final width = portrait.width.toDouble();
      final height = portrait.height.toDouble();
      final edge = math.min(width, height);
      canvas
        ..drawImageRect(
          portrait,
          Rect.fromLTWH((width - edge) / 2, 0, edge, edge),
          frame,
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
    canvas.drawPath(
      shape,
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
      previous.arrowFrom != arrowFrom ||
      previous.arrowTo != arrowTo ||
      previous.cursor != cursor ||
      !listEquals(previous.drawings, drawings) ||
      !listEquals(previous.units, units);
}
