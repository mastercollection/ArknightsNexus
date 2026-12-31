import 'package:flutter/widgets.dart' show StringCharacters;

import '../../domain/stage.dart';
import 'sim_board.dart';

/// The most arrows and labels on one map. Our own limit: it keeps a link
/// short.
const simMaxDrawings = 40;

/// The longest text of a label, in characters. Our own limit, too.
const simMaxLabelLength = 24;

/// What a player draws on the map: an arrow or a label. There is no
/// free-hand drawing, which would make links long.
sealed class SimDrawing {
  const SimDrawing();

  /// The tiles it is drawn at.
  List<GridPosition> get tiles;

  /// `[row, column, row, column]` of an arrow, `[row, column, text]` of a
  /// label.
  List<Object> toJson();

  /// Null for anything that is no drawing. The tiles may lie outside a map:
  /// only the map knows.
  static SimDrawing? tryParse(Object? json) => switch (json) {
        [
          final int row,
          final int col,
          final int toRow,
          final int toCol,
        ]
            when row != toRow || col != toCol =>
          SimArrow(
            GridPosition(row: row, col: col),
            GridPosition(row: toRow, col: toCol),
          ),
        [final int row, final int col, final String text] =>
          SimLabel.tryCreate(GridPosition(row: row, col: col), text),
        _ => null,
      };
}

/// From the middle of one tile to the middle of another.
class SimArrow extends SimDrawing {
  const SimArrow(this.from, this.to);

  final GridPosition from;
  final GridPosition to;

  @override
  List<GridPosition> get tiles => [from, to];

  @override
  List<Object> toJson() => [from.row, from.col, to.row, to.col];

  @override
  bool operator ==(Object other) =>
      other is SimArrow && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);
}

/// A short text on a tile.
class SimLabel extends SimDrawing {
  const SimLabel._(this.tile, this.text);

  /// Null when nothing is left of [text] once it is one line of at most
  /// [simMaxLabelLength] characters.
  static SimLabel? tryCreate(GridPosition tile, String text) {
    final line = simOneLine(text, simMaxLabelLength);
    return line.isEmpty ? null : SimLabel._(tile, line);
  }

  final GridPosition tile;
  final String text;

  @override
  List<GridPosition> get tiles => [tile];

  @override
  List<Object> toJson() => [tile.row, tile.col, text];

  @override
  bool operator ==(Object other) =>
      other is SimLabel && other.tile == tile && other.text == text;

  @override
  int get hashCode => Object.hash(tile, text);
}

/// Control characters, line breaks and the marks that turn the writing
/// direction around: a link can hold any text.
final _unprintable = RegExp(
  r'[\u0000-\u001F\u007F-\u009F\u2028\u2029\u202A-\u202E\u2066-\u2069]',
);
final _spaces = RegExp(r'\s+');

/// The most code points of one character. Our own limit, above what the
/// longest emoji takes: a link could pile any number of marks on a letter.
const _maxCharacterRunes = 16;

/// [text] on one line, cut to [length] characters as a reader counts them,
/// and as the text fields do: an emoji of several code points is one.
String simOneLine(String text, int length) {
  final line =
      text.replaceAll(_unprintable, ' ').replaceAll(_spaces, ' ').trim();
  return [
    for (final character in line.characters.take(length))
      String.fromCharCodes(character.runes.take(_maxCharacterRunes)),
  ].join().trim();
}

/// [drawings] with [drawing] on top. A label takes the place of the one its
/// tile has. Null when it is there already or the map is full.
List<SimDrawing>? simWithDrawing(
  List<SimDrawing> drawings,
  SimDrawing drawing,
) {
  if (drawings.contains(drawing)) {
    return null;
  }
  final others = [
    for (final other in drawings)
      if (drawing is! SimLabel ||
          other is! SimLabel ||
          other.tile != drawing.tile)
        other,
  ];
  return others.length < simMaxDrawings ? [...others, drawing] : null;
}

SimLabel? simLabelAt(List<SimDrawing> drawings, GridPosition tile) => drawings
    .whereType<SimLabel>()
    .where((label) => label.tile == tile)
    .lastOrNull;

/// The drawing a tap on [tile] means: its label, else the last arrow that
/// runs over it; null when there is none.
SimDrawing? simDrawingAt(List<SimDrawing> drawings, GridPosition tile) =>
    simLabelAt(drawings, tile) ??
    drawings
        .whereType<SimArrow>()
        .where(
          (arrow) =>
              arrow.from == tile ||
              arrow.to == tile ||
              simTilesBetween(arrow.from, arrow.to).contains(tile),
        )
        .lastOrNull;
