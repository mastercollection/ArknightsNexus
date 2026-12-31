import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/services/sim/sim_drawing.dart';
import 'package:flutter_test/flutter_test.dart';

GridPosition _at(int row, int col) => GridPosition(row: row, col: col);

/// One character of seven code points.
const _family = '👨\u200D👩\u200D👧\u200D👦';

void main() {
  test('a label is one short line', () {
    expect(
      SimLabel.tryCreate(_at(1, 2), '  hold\nhere \t now ')!.text,
      'hold here now',
    );
    expect(SimLabel.tryCreate(_at(1, 2), ' \n '), isNull);
    expect(
      SimLabel.tryCreate(_at(1, 2), '가' * 30)!.text,
      '가' * simMaxLabelLength,
    );
    // A mark that would turn the text around it.
    expect(SimLabel.tryCreate(_at(1, 2), 'a\u202Eb')!.text, 'a b');
    // Characters are counted as the text field does, not their parts.
    const characters = ['😀', _family, '🇰🇷', 'e\u0301'];
    for (final character in characters) {
      expect(
        SimLabel.tryCreate(_at(1, 2), character * 30)!.text,
        character * simMaxLabelLength,
      );
    }
    // A letter under a pile of marks stays, most of the pile does not.
    expect(simOneLine('a${'\u0301' * 500}b', 5).runes, hasLength(17));
  });

  test('a label of long characters survives its JSON', () {
    final label = SimLabel.tryCreate(_at(1, 2), _family * 24)!;
    expect(SimDrawing.tryParse(label.toJson()), label);
  });

  test('survives its JSON, and nothing else is a drawing', () {
    for (final drawing in [
      SimArrow(_at(1, 2), _at(3, 0)),
      SimLabel.tryCreate(_at(4, 5), 'here')!,
    ]) {
      expect(SimDrawing.tryParse(drawing.toJson()), drawing);
    }
    for (final json in [
      null,
      7,
      <Object>[],
      [1, 2, 3],
      [1, 2, ''],
      [1, 2, 3, 'x'],
      // An arrow to where it begins.
      [1, 2, 1, 2],
    ]) {
      expect(SimDrawing.tryParse(json), isNull, reason: '$json');
    }
  });

  test('a new label replaces the one of its tile', () {
    final arrow = SimArrow(_at(0, 0), _at(0, 1));
    final first = SimLabel.tryCreate(_at(0, 0), 'one')!;
    final other = SimLabel.tryCreate(_at(0, 1), 'other')!;
    final second = SimLabel.tryCreate(_at(0, 0), 'two')!;
    expect(
      simWithDrawing([first, arrow, other], second),
      [arrow, other, second],
    );
    // What is there already changes nothing.
    expect(simWithDrawing([arrow], arrow), isNull);
    // The way back is another arrow.
    expect(
      simWithDrawing([arrow], SimArrow(_at(0, 1), _at(0, 0))),
      hasLength(2),
    );
  });

  test('a map takes so many drawings', () {
    final full = [
      for (var i = 1; i <= simMaxDrawings; i++) SimArrow(_at(0, 0), _at(0, i)),
    ];
    expect(simWithDrawing(full.sublist(1), full.first), hasLength(40));
    expect(simWithDrawing(full, SimArrow(_at(1, 0), _at(0, 0))), isNull);
    // A label may still be rewritten.
    final label = SimLabel.tryCreate(_at(0, 0), 'a')!;
    expect(
      simWithDrawing(
        [...full.sublist(1), label],
        SimLabel.tryCreate(_at(0, 0), 'b')!,
      ),
      hasLength(simMaxDrawings),
    );
  });

  test('a tile finds its label, else the last arrow over it', () {
    final across = SimArrow(_at(1, 0), _at(1, 4));
    final up = SimArrow(_at(0, 2), _at(3, 2));
    final label = SimLabel.tryCreate(_at(1, 1), 'x')!;
    final drawings = [across, label, up];
    expect(simDrawingAt(drawings, _at(1, 1)), label);
    expect(simDrawingAt(drawings, _at(1, 2)), up);
    expect(simDrawingAt(drawings, _at(1, 3)), across);
    expect(simDrawingAt(drawings, _at(1, 4)), across);
    expect(simDrawingAt(drawings, _at(4, 4)), isNull);
  });
}
