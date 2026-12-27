import 'package:arknight_nexus/domain/stage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/tool_test_support.dart';
import 'sim_screen_support.dart';

const _path = '/tools/sim/main_01-07';

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

/// Moves the focus with Tab until [id]'s tile in the squad has it.
Future<void> _tabTo(WidgetTester tester, String id) async {
  for (var i = 0; i < 60; i++) {
    if (_focused(tester, id)) {
      return;
    }
    await _press(tester, LogicalKeyboardKey.tab);
  }
  fail('Tab does not reach $id');
}

bool _focused(WidgetTester tester, String id) {
  final focused = FocusManager.instance.primaryFocus?.context;
  if (focused == null) {
    return false;
  }
  var inside = false;
  focused.visitAncestorElements((element) {
    inside = element.widget.key == ValueKey('sim-member-$id');
    return !inside;
  });
  return inside;
}

void main() {
  for (final MapEntry(key: label, value: size) in simSizes.entries) {
    testWidgets('$label: a unit is placed without a pointer', (tester) async {
      await pumpSim(
        tester,
        location: _path,
        size: size,
        state: simState([surtr, goldenglow]),
      );
      await _tabTo(tester, surtr);
      await _press(tester, LogicalKeyboardKey.enter);
      expect(simStatus(tester), simI18n.t('sim.hint.place.keys'));
      final open = simOverlay(tester).open;
      expect(open, contains(simOverlay(tester).cursor));
      // Where Enter would put it, with its range.
      expect(simOverlay(tester).units.single.ghost, isTrue);

      // The cursor stays on the tiles that take the unit.
      final visited = <GridPosition>{};
      for (final key in [
        LogicalKeyboardKey.arrowLeft,
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.arrowRight,
        LogicalKeyboardKey.arrowRight,
        LogicalKeyboardKey.arrowUp,
      ]) {
        await _press(tester, key);
        visited.add(simOverlay(tester).cursor!);
      }
      expect(open, containsAll(visited));
      expect(visited.length, greaterThan(2));

      final tile = simOverlay(tester).cursor!;
      await _press(tester, LogicalKeyboardKey.enter);
      expect(simStatus(tester), simI18n.t('sim.hint.face.keys'));
      await _press(tester, LogicalKeyboardKey.arrowUp);
      expect(simUnitsOnMap(tester), [(surtr, tile.row, tile.col, 'up')]);
      await _press(tester, LogicalKeyboardKey.arrowLeft);
      await _press(tester, LogicalKeyboardKey.enter);
      expect(simUnitsOnMap(tester), [(surtr, tile.row, tile.col, 'left')]);
      expect(simOverlay(tester).facingFrom, isNull);
      expect(simOverlay(tester).cursor, isNull);
      // Ready for the next member.
      expect(_focused(tester, surtr), isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Escape gives a unit back, also while it is turned',
      (tester) async {
    await pumpSim(
      tester,
      location: _path,
      size: simDesktop,
      state: simState([surtr]),
    );
    await _tabTo(tester, surtr);
    await _press(tester, LogicalKeyboardKey.enter);
    await _press(tester, LogicalKeyboardKey.escape);
    expect(simOverlay(tester).open, isEmpty);
    expect(_focused(tester, surtr), isTrue);

    await _press(tester, LogicalKeyboardKey.enter);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(simUnitsOnMap(tester), hasLength(1));
    await _press(tester, LogicalKeyboardKey.escape);
    expect(simUnitsOnMap(tester), isEmpty);
    expect(toolTopLocation(tester), _path);
  });

  testWidgets('Escape after a move puts the unit where it stood',
      (tester) async {
    await pumpSim(
      tester,
      location: _path,
      size: simDesktop,
      state: simState([surtr]),
    );
    await tapSim(tester, simMember(surtr));
    await tapSimTile(tester, 3, 5);
    await tapSim(tester, find.byKey(const ValueKey('sim-face-left')));
    await tapSim(tester, find.byKey(const ValueKey('sim-move')));
    await tapSimTile(tester, 1, 6);
    expect(simUnitsOnMap(tester), [(surtr, 1, 6, 'left')]);
    await _press(tester, LogicalKeyboardKey.escape);
    expect(simUnitsOnMap(tester), [(surtr, 3, 5, 'left')]);
  });

  testWidgets('every tile says what it holds', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpSim(
      tester,
      location: _path,
      size: simDesktop,
      state: simState([surtr]),
    );
    String at(int row, int col) => simI18n.t('sim.tile.at', {
          'row': simPlayer(tester).detail.map.height - row,
          'col': col + 1,
        });
    final map = simPlayer(tester).detail.map;
    expect(
      find.semantics.byPredicate(
        (node) => RegExp(r'^위에서 \d+행, 왼쪽에서 \d+열,').hasMatch(node.label),
      ),
      findsNWidgets(map.height * map.width),
    );

    await tapSim(tester, simMember(surtr));
    final open = find.semantics.byLabel(
      RegExp('^${at(3, 5)}, .*${simI18n.t('sim.key.open')}'),
    );
    expect(open, findsOne);
    // The box is where the tile is drawn.
    final node = open.evaluate().single;
    final corner = MatrixUtils.transformPoint(
      _toRoot(node),
      node.rect.center,
    );
    expect((corner - simTile(tester, 3, 5)).distance, lessThan(1));

    tester.semantics.tap(open);
    await tester.pumpAndSettle();
    expect(simUnitsOnMap(tester), [(surtr, 3, 5, 'right')]);
    expect(
      find.semantics.byLabel(
        RegExp('^${at(3, 5)}, .*\\(${simI18n.t('sim.facing.right')}\\)'),
      ),
      findsOne,
    );
    semantics.dispose();
  });
}

Matrix4 _toRoot(SemanticsNode node) {
  final result = Matrix4.identity();
  for (SemanticsNode? at = node; at != null; at = at.parent) {
    if (at.transform case final transform?) {
      result.multiply2(transform);
    }
  }
  return result;
}

extension on Matrix4 {
  /// Puts [outer] before what this does already.
  void multiply2(Matrix4 outer) => setFrom(outer.multiplied(this));
}
