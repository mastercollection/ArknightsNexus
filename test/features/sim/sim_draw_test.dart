import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/services/sim/sim_drawing.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/tool_test_support.dart';
import 'sim_screen_support.dart';

const _path = '/tools/sim/main_01-07';

GridPosition _at(int row, int col) => GridPosition(row: row, col: col);

Future<void> _tool(WidgetTester tester, String name) =>
    tapSim(tester, find.byKey(ValueKey('sim-draw-$name')));

Future<void> _write(WidgetTester tester, String text) async {
  await tester.enterText(
    find.descendant(
      of: find.byKey(const Key('sim-text')),
      matching: find.byType(TextField),
    ),
    text,
  );
  await tester.pump();
  await tester.tap(find.byKey(const Key('sim-text-confirm')));
  await tester.pumpAndSettle();
}

void main() {
  for (final MapEntry(key: label, value: size) in simSizes.entries) {
    testWidgets('$label: draws, undoes and erases arrows and labels',
        (tester) async {
      final harness = await pumpSim(
        tester,
        location: _path,
        size: size,
        state: simState([surtr]),
      );
      await tapSim(tester, find.byKey(const Key('sim-draw')));
      // The tools stand where the squad was.
      expect(simMember(surtr), findsNothing);
      expect(simStatus(tester), simI18n.t('sim.draw.hint.from'));
      expect(simPlayer(tester).tileTapsOnly, isTrue);

      await tapSimTile(tester, 3, 1);
      expect(simOverlay(tester).arrowFrom, _at(3, 1));
      expect(simStatus(tester), simI18n.t('sim.draw.hint.to'));
      await tapSimTile(tester, 3, 5);
      final arrow = SimArrow(_at(3, 1), _at(3, 5));
      expect(simOverlay(tester).drawings, [arrow]);
      expect(simOverlay(tester).arrowFrom, isNull);

      // The same tile twice gives the arrow up.
      await tapSimTile(tester, 1, 1);
      await tapSimTile(tester, 1, 1);
      expect(simOverlay(tester).drawings, [arrow]);

      await _tool(tester, 'label');
      expect(simStatus(tester), simI18n.t('sim.draw.hint.label'));
      await tapSimTile(tester, 4, 6);
      await _write(tester, '  먼저   배치 ');
      expect(
        simOverlay(tester).drawings,
        [arrow, SimLabel.tryCreate(_at(4, 6), '먼저 배치')],
      );
      // A tap on the tile again changes the text.
      await tapSimTile(tester, 4, 6);
      expect(find.byKey(const Key('sim-text-delete')), findsOneWidget);
      await _write(tester, 'x' * 40);
      expect(
        (simOverlay(tester).drawings.last as SimLabel).text,
        'x' * simMaxLabelLength,
      );
      expect(find.text('2/$simMaxDrawings'), findsOneWidget);

      await _tool(tester, 'undo');
      expect(
        (simOverlay(tester).drawings.last as SimLabel).text,
        '먼저 배치',
      );
      await tapSimTile(tester, 4, 6);
      await tester.tap(find.byKey(const Key('sim-text-delete')));
      await tester.pumpAndSettle();
      expect(simOverlay(tester).drawings, [arrow]);

      // Anywhere on the arrow will do.
      await _tool(tester, 'erase');
      await tapSimTile(tester, 1, 1);
      expect(simOverlay(tester).drawings, [arrow]);
      await tapSimTile(tester, 3, 3);
      expect(simOverlay(tester).drawings, isEmpty);
      await _tool(tester, 'undo');
      expect(simOverlay(tester).drawings, [arrow]);

      await _tool(tester, 'done');
      expect(simMember(surtr), findsOneWidget);
      expect(simOverlay(tester).drawings, [arrow]);
      expect(tester.takeException(), isNull);

      await tester.pump(const Duration(seconds: 1));
      final board = (await harness.stored)!['board']! as Map;
      expect(board['drawings'], [
        [3, 1, 3, 5],
      ]);
    });
  }

  testWidgets('says when the map is full, and clears it', (tester) async {
    await pumpSim(
      tester,
      location: _path,
      state: {
        'board': {
          'key': 'kr|main_01-07',
          'units': <Object>[],
          'drawings': [
            // One more than there may be.
            for (var i = 0; i <= simMaxDrawings; i++) [i % 7, 0, i % 7, 1 + i],
          ],
        },
      },
    );
    await tapSim(tester, find.byKey(const Key('sim-draw')));
    expect(find.text('$simMaxDrawings/$simMaxDrawings'), findsOneWidget);
    await tapSimTile(tester, 3, 1);
    expect(
      simStatus(tester),
      simI18n.t('sim.draw.full', {'max': simMaxDrawings}),
    );
    await _tool(tester, 'label');
    await tapSimTile(tester, 3, 1);
    expect(find.byKey(const Key('sim-text')), findsNothing);

    await _tool(tester, 'clear');
    expect(simOverlay(tester).drawings, isEmpty);
    expect(find.text('0/$simMaxDrawings'), findsOneWidget);
    await _tool(tester, 'undo');
    expect(simOverlay(tester).drawings, hasLength(simMaxDrawings));
  });

  testWidgets('draws with the keyboard, and Escape goes back step by step',
      (tester) async {
    await pumpSim(tester, location: _path, size: simDesktop);
    await tapSim(tester, find.byKey(const Key('sim-draw')));
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    await press(LogicalKeyboardKey.arrowRight);
    final from = simOverlay(tester).cursor!;
    await press(LogicalKeyboardKey.enter);
    expect(simOverlay(tester).arrowFrom, from);
    await press(LogicalKeyboardKey.arrowRight);
    final to = _at(from.row, from.col + 1);
    expect(simOverlay(tester).arrowTo, to);
    await press(LogicalKeyboardKey.enter);
    expect(simOverlay(tester).drawings, [SimArrow(from, to)]);

    await press(LogicalKeyboardKey.enter);
    expect(simOverlay(tester).arrowFrom, to);
    await press(LogicalKeyboardKey.escape);
    expect(simOverlay(tester).arrowFrom, isNull);
    expect(find.byKey(const Key('sim-draw-done')), findsOneWidget);
    await press(LogicalKeyboardKey.escape);
    expect(find.byKey(const Key('sim-draw-done')), findsNothing);
    expect(toolTopLocation(tester), _path);
  });
}
