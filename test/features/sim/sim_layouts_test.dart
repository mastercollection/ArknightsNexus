import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import 'package:arknight_nexus/services/share_code.dart';
import 'package:arknight_nexus/services/sim/sim_board.dart';
import 'package:arknight_nexus/services/sim/sim_drawing.dart';
import 'package:arknight_nexus/services/sim/sim_layout.dart';
import 'package:arknight_nexus/services/sim/sim_loadout.dart';
import 'package:arknight_nexus/services/sim/sim_range.dart';
import 'package:arknight_nexus/services/sim/sim_saved_layouts.dart';
import 'package:arknight_nexus/services/sim/sim_squad.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/text_fit.dart';
import '../../support/tool_test_support.dart';
import '../home/home_test_support.dart';
import 'sim_screen_support.dart';

const _path = '/tools/sim/main_01-07';

GridPosition _at(int row, int col) => GridPosition(row: row, col: col);

SimLayout _layout({
  String stageId = 'main_01-07',
  List<SimMember> extra = const [],
  List<SimPlacement> placements = const [],
  List<SimDrawing> drawings = const [],
}) =>
    SimLayout(
      stageId: stageId,
      squad: SimSquad(
        members: [
          const SimMember(
            surtr,
            loadout: SimLoadout(elite: 1, skill: 0, skillLevel: 7),
          ),
          ...extra,
        ],
      ),
      placements: [
        SimPlacement(
          operatorId: surtr,
          tile: _at(3, 5),
          facing: SimFacing.up,
        ),
        ...placements,
      ],
      drawings: [SimArrow(_at(3, 1), _at(3, 4)), ...drawings],
    );

final _code = _layout().encode();

String _preview(String code) => '/tools/sim?layout=$code';

SimSavedLayout _saved(String name, [String? code]) =>
    SimSavedLayout(name: name, savedAt: 1790000000, code: code ?? _code);

Finder _field(String key) => find.descendant(
      of: find.byKey(Key(key)),
      matching: find.byType(TextField),
    );

Future<void> _enter(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(_field(key));
  await tester.enterText(_field(key), text);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) =>
    tapSim(tester, find.byKey(ValueKey(key)));

Future<void> _menu(WidgetTester tester, String layout, String item) async {
  await _tap(tester, 'sim-layout-menu-$layout');
  await tester.tap(find.byKey(ValueKey('sim-menu-$item')));
  await tester.pumpAndSettle();
}

/// Lets a message at the bottom go, whose timer a test may not leave.
Future<void> _settleMessage(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 6));
  await tester.pumpAndSettle();
}

class _FullUserData extends UserDataService {
  _FullUserData(this.error) : super(HomeMemoryUserDataRepository());

  final Object error;

  @override
  Future<void> writeToolState(String toolId, Map<String, Object?>? state) =>
      toolId == 'sim_layouts'
          ? Future.error(error)
          : super.writeToolState(toolId, state);
}

void main() {
  for (final MapEntry(key: label, value: size) in simSizes.entries) {
    group(label, () {
      testWidgets('saves the board, overwrites, renames and deletes',
          (tester) async {
        final harness = await pumpSim(
          tester,
          location: _path,
          size: size,
          state: simState([surtr]),
        );
        await tapSim(tester, simMember(surtr));
        await tapSimTile(tester, 3, 5);
        await tapSimTile(tester, 6, 5);

        await _tap(tester, 'sim-layouts');
        expect(find.text(simI18n.t('sim.layouts.empty')), findsOneWidget);
        // It begins with a name of its own.
        expect(
          tester.widget<TextField>(_field('sim-layout-name')).controller!.text,
          '1-7 The Tyrant',
        );
        await _tap(tester, 'sim-layout-save');
        expect(await harness.savedNames, ['1-7 The Tyrant']);
        expect(
          find.byKey(const ValueKey('sim-layout-1-7 The Tyrant')),
          findsOneWidget,
        );
        expect(
          find.text(simI18n.t('sim.layouts.replace')),
          findsOneWidget,
        );
        await _tap(tester, 'sim-layout-save');
        expect(await harness.savedNames, ['1-7 The Tyrant']);

        await _enter(tester, 'sim-layout-name', 'Second');
        await _tap(tester, 'sim-layout-save');
        expect(await harness.savedNames, ['Second', '1-7 The Tyrant']);

        await _menu(tester, 'Second', 'rename');
        await _enter(tester, 'sim-text', '1-7 The Tyrant');
        await _tap(tester, 'sim-text-confirm');
        expect(find.text(simI18n.t('sim.layouts.nameTaken')), findsOneWidget);
        await _enter(tester, 'sim-text', 'Two');
        await _tap(tester, 'sim-text-confirm');
        expect(await harness.savedNames, ['Two', '1-7 The Tyrant']);

        await _menu(tester, 'Two', 'delete');
        await tester.tap(find.text(simI18n.t('sim.cancel')));
        await tester.pumpAndSettle();
        expect(await harness.savedNames, hasLength(2));
        await _menu(tester, 'Two', 'delete');
        await tester.tap(find.text(simI18n.t('sim.delete')).last);
        await tester.pumpAndSettle();
        expect(await harness.savedNames, ['1-7 The Tyrant']);

        final code = simLayoutsFromJson(
          await harness.userData.readToolState('sim_layouts'),
        ).single.code;
        final layout = SimLayout.decode(code);
        expect(layout.placements, [
          SimPlacement(
            operatorId: surtr,
            tile: _at(3, 5),
            facing: SimFacing.up,
          ),
        ]);
        // The training is written down: the default may differ elsewhere.
        expect(layout.squad.members.single.loadout, isNotNull);
        await _settleMessage(tester);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a link opens as a preview, then becomes the board',
          (tester) async {
        final harness = await pumpSim(
          tester,
          location: _preview(_code),
          size: size,
        );
        expect(find.byKey(const Key('sim-shared-open')), findsOneWidget);
        expect(find.byKey(const Key('sim-shared-left-out')), findsNothing);
        expect(
          find.textContaining('${simI18n.t('sim.elite')} 1'),
          findsOneWidget,
        );
        await tester.pump(const Duration(seconds: 1));
        expect(await harness.stored, isNull);

        await _tap(tester, 'sim-shared-open');
        expect(toolLocation(tester), _path);
        expect(simUnitsOnMap(tester), [(surtr, 3, 5, 'up')]);
        expect(
          simOverlay(tester).drawings,
          [SimArrow(_at(3, 1), _at(3, 4))],
        );
        await tester.pump(const Duration(seconds: 1));
        final stored = await harness.stored;
        expect(stored!['stage'], 'main_01-07');
        expect(
          ((stored['squad']! as Map)['members'] as List).single,
          containsPair('id', surtr),
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('leaves out what does not fit, and counts it',
          (tester) async {
        final code = _layout(
          extra: const [SimMember('char_none'), SimMember(goldenglow)],
          placements: [
            // Ranged, on a melee tile.
            SimPlacement(operatorId: goldenglow, tile: _at(3, 6)),
          ],
        ).encode();
        final harness = await pumpSim(
          tester,
          location: _preview(code),
          size: size,
        );
        expect(
          find.text(simI18n.t('sim.shared.leftOut', {'count': 2})),
          findsOneWidget,
        );
        // Saved as it came, for the region that has everything.
        await _tap(tester, 'sim-shared-save');
        await _tap(tester, 'sim-text-confirm');
        expect(
          simLayoutsFromJson(
            await harness.userData.readToolState('sim_layouts'),
          ).single.code,
          code,
        );
        await _settleMessage(tester);
        await _tap(tester, 'sim-shared-open');
        expect(simUnitsOnMap(tester), [(surtr, 3, 5, 'up')]);
        expect(simMember(goldenglow), findsOneWidget);
        expect(simMember('char_none'), findsNothing);
      });
    });
  }

  testWidgets('asks before it replaces a board', (tester) async {
    await pumpSim(
      tester,
      location: _path,
      state: simState([castle]),
      layouts: [_saved('Mine')],
    );
    Future<void> open() async {
      await _tap(tester, 'sim-layouts');
      await tapSim(tester, find.text('Mine'));
      await _tap(tester, 'sim-shared-open');
    }

    await open();
    expect(find.text(simI18n.t('sim.shared.replace')), findsOneWidget);
    await tester.tap(find.text(simI18n.t('sim.cancel')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(simI18n.t('kit.back')).last);
    await tester.pumpAndSettle();
    expect(simMember(castle), findsOneWidget);

    await open();
    await tester.tap(find.text(simI18n.t('sim.shared.open')).last);
    await tester.pumpAndSettle();
    expect(simMember(castle), findsNothing);
    expect(simUnitsOnMap(tester), [(surtr, 3, 5, 'up')]);

    // The board already is this layout: nothing to lose, nothing to ask.
    await open();
    expect(find.text(simI18n.t('sim.shared.replace')), findsNothing);
    expect(simUnitsOnMap(tester), [(surtr, 3, 5, 'up')]);
  });

  testWidgets('keeps the board on top, not the layout opened over it',
      (tester) async {
    final harness = await pumpSim(
      tester,
      location: _path,
      state: simState([surtr]),
      layouts: [_saved('Other', _layout(stageId: 'main_01-11').encode())],
    );
    Future<Map<Object?, Object?>> stored() async {
      await tester.pump(const Duration(seconds: 1));
      return (await harness.stored)!;
    }

    await tapSim(tester, simMember(surtr));
    await tapSimTile(tester, 3, 6);
    await _tap(tester, 'sim-layouts');
    await tapSim(tester, find.text('Other'));
    await _tap(tester, 'sim-shared-open');
    await tester.tap(find.text(simI18n.t('sim.shared.open')).last);
    await tester.pumpAndSettle();
    expect(toolTopLocation(tester), '/tools/sim/main_01-11');
    expect(await stored(), containsPair('stage', 'main_01-11'));

    await tester.tap(find.byTooltip(simI18n.t('kit.back')).last);
    await tester.pumpAndSettle();
    expect(simUnitsOnMap(tester), [(surtr, 3, 6, 'right')]);
    // It is the last board again, before anything on it changes.
    final back = await stored();
    expect(back, containsPair('stage', 'main_01-07'));
    expect(back['board'], containsPair('key', 'kr|main_01-07'));

    await tapSim(tester, find.byKey(const Key('sim-draw')));
    await tapSimTile(tester, 3, 1);
    await tapSimTile(tester, 3, 4);
    final board = (await stored())['board']! as Map;
    expect(board['key'], 'kr|main_01-07');
    expect(board['units'], hasLength(1));
    expect(board['drawings'], [
      [3, 1, 3, 4],
    ]);
  });

  testWidgets('a name that differs in its spaces only is taken',
      (tester) async {
    final mine = _layout(stageId: 'main_01-11').encode();
    final harness = await pumpSim(
      tester,
      location: _preview(_code),
      layouts: [_saved('My board', mine)],
    );
    await _tap(tester, 'sim-shared-save');
    // Nothing would be left of this one.
    await _enter(tester, 'sim-text', '\u202E');
    expect(
      tester
          .widget<RdButton>(find.byKey(const Key('sim-text-confirm')))
          .onPressed,
      isNull,
    );
    await _enter(tester, 'sim-text', ' My   board ');
    await _tap(tester, 'sim-text-confirm');
    expect(find.text(simI18n.t('sim.layouts.nameTaken')), findsOneWidget);
    expect(
      simLayoutsFromJson(
        await harness.userData.readToolState('sim_layouts'),
      ).single.code,
      mine,
    );
    await _enter(tester, 'sim-text', 'Your   board');
    await _tap(tester, 'sim-text-confirm');
    expect(await harness.savedNames, ['Your board', 'My board']);
    expect(
      find.text(simI18n.t('sim.layouts.saved', {'name': 'Your board'})),
      findsOneWidget,
    );
    await _settleMessage(tester);
  });

  testWidgets('marks an operator the region has not released', (tester) async {
    await pumpSim(
      tester,
      location: _preview(
        _layout(extra: const [SimMember(goldenglow)]).encode(),
      ),
      unreleased: const {goldenglow: 'cn'},
    );
    final badge = find.byType(UnreleasedBadge);
    expect(
      tester.widget<UnreleasedBadge>(badge).label,
      unreleasedLabel(simI18n, 'cn'),
    );
    expectTextsWhole(
      tester,
      find.descendant(of: badge, matching: find.byType(Text)),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens a pasted link from the list of stages', (tester) async {
    await pumpSim(tester);
    await _tap(tester, 'sim-layouts');
    expect(find.byKey(const Key('sim-layout-save')), findsNothing);
    await _enter(tester, 'sim-paste', 'hello');
    await _tap(tester, 'sim-paste-open');
    expect(
      find.text(simI18n.t('sim.share.error.malformed')),
      findsOneWidget,
    );
    await _enter(tester, 'sim-paste', 'Look: ${simLayoutLink(_code)} !');
    expect(find.byKey(const Key('sim-paste-error')), findsNothing);
    await _tap(tester, 'sim-paste-open');
    await _tap(tester, 'sim-shared-open');
    expect(toolTopLocation(tester), _path);
    expect(simUnitsOnMap(tester), [(surtr, 3, 5, 'up')]);
  });

  testWidgets('copies the link and the code', (tester) async {
    final copied = mockSimClipboard(tester);
    await pumpSim(tester, location: _preview(_code));
    await _tap(tester, 'sim-shared-open');
    await _tap(tester, 'sim-layouts');
    await _tap(tester, 'sim-copy-link');
    await _tap(tester, 'sim-copy-code');
    expect(copied, ['${simLayoutLink(copied.last)}', copied.last]);
    expect(findSimLayoutCode(copied.first), copied.last);
    expect(SimLayout.decode(copied.last).sameAs(_layout()), isTrue);
    await _settleMessage(tester);
  });

  testWidgets('shows the link when the clipboard refuses', (tester) async {
    mockSimClipboard(tester, fails: true);
    await pumpSim(tester, layouts: [_saved('Mine')]);
    await _tap(tester, 'sim-layouts');
    await _menu(tester, 'Mine', 'link');
    expect(find.text('${simLayoutLink(_code)}'), findsOneWidget);
  });

  testWidgets('has nothing to save of an empty board', (tester) async {
    await pumpSim(tester, location: _path);
    await _tap(tester, 'sim-layouts');
    expect(find.text(simI18n.t('sim.layouts.nothing')), findsOneWidget);
    expect(find.byKey(const Key('sim-layout-save')), findsNothing);
  });

  testWidgets('keeps twenty layouts and refuses one more', (tester) async {
    final names = [for (var i = 1; i <= simMaxLayouts; i++) 'Layout $i'];
    final harness = await pumpSim(
      tester,
      location: _path,
      state: simState([surtr]),
      layouts: [for (final name in names) _saved(name)],
    );
    await _tap(tester, 'sim-layouts');
    expect(find.text('$simMaxLayouts/$simMaxLayouts'), findsOneWidget);
    await _tap(tester, 'sim-layout-save');
    expect(
      find.text(simI18n.t('sim.layouts.full', {'max': simMaxLayouts})),
      findsOneWidget,
    );
    expect(await harness.savedNames, names);
    // One of them can still be written over.
    await _enter(tester, 'sim-layout-name', 'Layout 7');
    await _tap(tester, 'sim-layout-save');
    expect(await harness.savedNames, hasLength(simMaxLayouts));
    expect((await harness.savedNames).first, 'Layout 7');
    await _settleMessage(tester);
  });

  for (final (error, message) in const <(Object, String)>[
    (InvalidInputFailure('toolState'), 'sim.layouts.tooLarge'),
    (CacheFailure('disk'), 'sim.layouts.failed'),
  ]) {
    testWidgets('says $message and keeps the list as it was', (tester) async {
      await pumpSim(
        tester,
        location: _path,
        state: simState([surtr]),
        userData: _FullUserData(error),
      );
      await _tap(tester, 'sim-layouts');
      await _tap(tester, 'sim-layout-save');
      expect(find.text(simI18n.t(message)), findsOneWidget);
      expect(find.text(simI18n.t('sim.layouts.empty')), findsOneWidget);
    });
  }

  group('a link that cannot be opened', () {
    testWidgets('of a damaged code', (tester) async {
      await pumpSim(tester, location: _preview('zzz'));
      expect(
        find.text(simI18n.t('sim.share.error.malformed')),
        findsOneWidget,
      );
      await tapSim(tester, find.text(simI18n.t('sim.pick')));
      expect(find.byKey(const Key('sim-help')), findsOneWidget);
    });

    testWidgets('of another tool or a newer app', (tester) async {
      String code(String kind, int version) => encodeShareCode(
            kind: kind,
            version: version,
            payload: utf8.encode('{}'),
          );
      await pumpSim(tester, location: _preview(code('p', 1)));
      expect(
        find.text(simI18n.t('sim.share.error.wrongKind')),
        findsOneWidget,
      );
      toolRouter(tester).go(_preview(code('s', 2)));
      await tester.pumpAndSettle();
      expect(
        find.text(simI18n.t('sim.share.error.newerVersion')),
        findsOneWidget,
      );
    });

    testWidgets('of a stage this server lacks', (tester) async {
      await pumpSim(
        tester,
        location: _preview(_layout(stageId: 'act99_01').encode()),
      );
      expect(find.text(simI18n.t('stages.missing')), findsOneWidget);
      expect(find.byKey(const Key('sim-shared-open')), findsNothing);
    });

    testWidgets('that is unreadable has its title once', (tester) async {
      await pumpSim(tester, location: _preview('nonsense'));
      expect(find.text(simI18n.t('sim.shared.title')), findsOneWidget);
    });
  });

  testWidgets('a layout this version cannot read can only be deleted',
      (tester) async {
    final harness = await pumpSim(tester, layouts: [_saved('Odd', 's9.zz')]);
    await _tap(tester, 'sim-layouts');
    await tapSim(tester, find.text('Odd'));
    expect(find.byKey(const Key('sim-paste')), findsOneWidget);
    await _menu(tester, 'Odd', 'delete');
    await tester.tap(find.text(simI18n.t('sim.delete')).last);
    await tester.pumpAndSettle();
    expect(await harness.savedNames, isEmpty);
  });
}
