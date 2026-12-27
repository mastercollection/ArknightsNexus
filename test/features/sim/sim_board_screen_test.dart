import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/domain/account_profile.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/sim/sim_controller.dart';
import 'package:arknight_nexus/features/sim/sim_overlay.dart';
import 'package:arknight_nexus/features/sim/sim_unit_panel.dart';
import 'package:arknight_nexus/features/stages/stage_player.dart';
import 'package:arknight_nexus/services/sim/sim_range.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../services/sim/sim_test_support.dart';
import '../../support/tool_test_support.dart';
import 'sim_screen_support.dart';

const _path = '/tools/sim/main_01-07';

GridPosition _at(int row, int col) => GridPosition(row: row, col: col);

/// Finds [name] in the open operator picker and taps it.
Future<void> _pick(WidgetTester tester, String id, String name) async {
  await tester.enterText(
    find.byKey(const ValueKey('operator-picker-search')),
    name,
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('operator-picker-$id')));
  await tester.pumpAndSettle();
}

void main() {
  for (final MapEntry(key: label, value: size) in simSizes.entries) {
    final phone = size == simPhone;

    group(label, () {
      testWidgets('places a member with two taps and shows what it reaches',
          (tester) async {
        await pumpSim(
          tester,
          location: _path,
          size: size,
          state: simState([surtr, goldenglow]),
        );
        expect(simStatus(tester), simI18n.t('sim.hint.idle'));
        expect(
          tester.widget<Text>(find.byKey(const Key('sim-limit'))).data,
          simI18n.t('sim.limit', {'count': 0, 'limit': 8}),
        );

        await tapSim(tester, simMember(surtr));
        expect(simStatus(tester), simI18n.t('sim.hint.place'));
        expect(simPlayer(tester).tileTapsOnly, isTrue);
        expect(simOverlay(tester).open, contains(_at(3, 5)));
        // Ranged tiles are closed to her.
        expect(simOverlay(tester).open, isNot(contains(_at(4, 5))));

        await tapSimTile(tester, 3, 5);
        expect(simUnitsOnMap(tester), [(surtr, 3, 5, 'right')]);
        expect(simOverlay(tester).facingFrom, _at(3, 5));
        expect(simOverlay(tester).range, {_at(3, 5), _at(3, 6)});

        // Any tile that way will do.
        await tapSimTile(tester, 6, 5);
        expect(simUnitsOnMap(tester), [(surtr, 3, 5, 'up')]);
        expect(simPlayer(tester).tileTapsOnly, isFalse);
        expect(simOverlay(tester).facingFrom, isNull);
        expect(simOverlay(tester).range, {_at(3, 5), _at(4, 5)});
        expect(simOverlay(tester).covered, {_at(3, 5)});
        expect(
          simStatus(tester),
          '${simI18n.t('sim.cover.ground', {'count': 1})} · '
          '${simI18n.t('sim.cover.lanes', {'count': 1, 'total': 3})}',
        );
        expect(
          tester.widget<Text>(find.byKey(const Key('sim-limit'))).data,
          simI18n.t('sim.limit', {'count': 1, 'limit': 8}),
        );
      });

      testWidgets('drags a member onto the map', (tester) async {
        await pumpSim(
          tester,
          location: _path,
          size: size,
          state: simState([goldenglow]),
        );
        final gesture = await tester.startGesture(
          tester.getCenter(simMember(goldenglow)),
          kind: phone ? PointerDeviceKind.touch : PointerDeviceKind.mouse,
        );
        await gesture
            .moveBy(phone ? const Offset(0, -40) : const Offset(-40, 0));
        await tester.pump();
        await gesture.moveTo(simTile(tester, 4, 5));
        await tester.pump();
        // The unit shows on the tile with its range before it is dropped.
        final unit = simOverlay(tester).units.single;
        expect((unit.ghost, unit.tile), (true, _at(4, 5)));
        expect(simOverlay(tester).range, contains(_at(4, 8)));

        // A tile it cannot take is marked instead.
        await gesture.moveTo(simTile(tester, 3, 5));
        await tester.pump();
        expect(simOverlay(tester).units, isEmpty);
        expect(simOverlay(tester).refused, _at(3, 5));

        await gesture.moveTo(simTile(tester, 4, 5));
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();
        expect(simUnitsOnMap(tester), [(goldenglow, 4, 5, 'right')]);
      });

      testWidgets('turns, moves and removes a unit', (tester) async {
        await pumpSim(
          tester,
          location: _path,
          size: size,
          state: simState([surtr, weedy]),
        );
        await tapSim(tester, simMember(surtr));
        await tapSimTile(tester, 3, 5);
        await tapSim(tester, find.byKey(const ValueKey('sim-face-left')));
        expect(simUnitsOnMap(tester), [(surtr, 3, 5, 'left')]);

        await tapSim(tester, find.byKey(const ValueKey('sim-move')));
        await tapSimTile(tester, 1, 6);
        expect(simUnitsOnMap(tester), [(surtr, 1, 6, 'left')]);
        // Its own tile keeps the direction.
        await tapSimTile(tester, 1, 6);
        expect(simUnitsOnMap(tester), [(surtr, 1, 6, 'left')]);

        // A tap on the map selects it again after another was in hand.
        await tapSim(tester, simMember(weedy));
        await tapSimTile(tester, 1, 6);
        expect(simStatus(tester), simI18n.t('sim.refused.unit'));
        await tapSim(tester, simMember(weedy));
        await tapSimTile(tester, 1, 6);
        await tapSim(tester, find.byKey(const ValueKey('sim-remove')));
        expect(simUnitsOnMap(tester), isEmpty);
      });

      testWidgets('elite phase and skill change the range', (tester) async {
        final harness = await pumpSim(
          tester,
          location: _path,
          size: size,
          state: simState([surtr]),
        );
        await tapSim(tester, simMember(surtr));
        await tapSimTile(tester, 3, 5);
        await tapSimTile(tester, 3, 5);
        // At the maximum her third skill is on: two tiles more.
        await tapSim(tester, find.byKey(const ValueKey('sim-view-skill')));
        expect(
          simOverlay(tester).range,
          {_at(3, 5), _at(3, 6), _at(3, 7), _at(3, 8)},
        );

        if (phone) {
          await tapSim(tester, find.byKey(const ValueKey('sim-details')));
        }
        expect(find.text(simI18n.t('sim.training.max')), findsOneWidget);
        await tapSim(tester, find.byKey(const ValueKey('sim-elite-0')));
        expect(find.text(simI18n.t('sim.training.own')), findsOneWidget);
        expect(simOverlay(tester).range, {_at(3, 5), _at(3, 6)});

        // The change is part of the squad and saved with it.
        await tester.pump(const Duration(seconds: 1));
        expect((await harness.stored)!['squad'], {
          'members': [
            {
              'id': surtr,
              'loadout': {'elite': 0, 'skill': 0, 'skillLevel': 4},
            },
          ],
        });

        await tapSim(tester, find.byKey(const Key('sim-training-reset')));
        expect(find.text(simI18n.t('sim.training.max')), findsOneWidget);
      });

      testWidgets('says which member a changed training takes off the map',
          (tester) async {
        await pumpSim(
          tester,
          location: _path,
          size: size,
          state: simState([dobermann, surtr]),
        );
        await tapSim(tester, simMember(surtr));
        await tapSimTile(tester, 3, 5);
        await tapSimTile(tester, 3, 5);
        // Her module lets her stand on a ranged tile.
        await tapSim(tester, simMember(dobermann));
        await tapSimTile(tester, 4, 5);
        await tapSimTile(tester, 4, 5);
        expect(simUnitsOnMap(tester), hasLength(2));

        if (phone) {
          await tapSim(tester, find.byKey(const ValueKey('sim-details')));
        }
        await tapSim(tester, find.byKey(const ValueKey('sim-elite-1')));
        expect(simUnitsOnMap(tester), [(surtr, 3, 5, 'right')]);
        final name = simOperators()[dobermann]!.name;
        final text = simI18n.t('sim.lost.tile', {'names': name});
        expect(simStatus(tester), text);
        // The sheet of the phone hides the status line.
        expect(
          find.descendant(
            of: find.byKey(const Key('sim-training-notice')),
            matching: find.text(text),
          ),
          phone ? findsOneWidget : findsNothing,
        );

        // The next change that keeps everyone clears it.
        await tapSim(tester, find.byKey(const ValueKey('sim-elite-2')));
        expect(simStatus(tester), isNot(text));
        expect(find.byKey(const Key('sim-training-notice')), findsNothing);
      });

      testWidgets('draws the ranges only a text or a module says',
          (tester) async {
        await pumpSim(
          tester,
          location: _path,
          size: size,
          state: simState([fartooth, nightingale]),
        );
        await tapSim(tester, simMember(fartooth));
        await tapSimTile(tester, 4, 5);
        await tapSimTile(tester, 4, 5);
        await tapSim(tester, find.byKey(const ValueKey('sim-view-skill')));
        final width = simPlayer(tester).detail.map.width;
        expect(
          simOverlay(tester).range,
          {for (var col = 5; col < width; col++) _at(4, col)},
        );
        if (phone) {
          await tapSim(tester, find.byKey(const ValueKey('sim-details')));
        }
        expect(find.text(simI18n.t('sim.range.toEdge')), findsOneWidget);
        if (phone) {
          await tester.tap(find.byTooltip(simI18n.t('sim.close')).last);
          await tester.pumpAndSettle();
        }

        await tapSim(tester, simMember(nightingale));
        await tapSimTile(tester, 4, 6);
        await tapSim(tester, find.byKey(const ValueKey('sim-face-right')));
        await tapSim(tester, find.byKey(const ValueKey('sim-view-attack')));
        // The tile her module adds.
        expect(simOverlay(tester).range, contains(_at(4, 9)));
      });

      testWidgets('the squad is picked in the operator picker', (tester) async {
        final harness = await pumpSim(tester, location: _path, size: size);
        expect(simStatus(tester), simI18n.t('sim.hint.empty'));

        await tapSim(tester, find.byKey(const Key('sim-edit-squad')));
        await _pick(tester, weedy, '위디');
        await _pick(tester, surtr, '수르트');
        await tester.tap(find.byKey(const ValueKey('operator-picker-confirm')));
        await tester.pumpAndSettle();
        expect(simMember(weedy), findsOneWidget);
        expect(simMember(surtr), findsOneWidget);

        await tapSim(tester, find.byKey(const Key('sim-slot-support')));
        await _pick(tester, castle, 'Castle-3');
        expect(simMember(castle), findsOneWidget);

        await tester.pump(const Duration(seconds: 1));
        expect(await harness.stored, {
          ...simState([weedy, surtr], support: castle),
          'stage': 'main_01-07',
        });
      });
    });
  }

  testWidgets('the limit counts without the robots', (tester) async {
    await pumpSim(
      tester,
      location: '/tools/sim/main_01-12',
      state: simState([surtr, weedy, castle]),
    );
    await tapSim(tester, simMember(surtr));
    await tapSimTile(tester, 3, 5);
    await tapSim(tester, simMember(weedy));
    expect(simStatus(tester), simI18n.t('sim.refused.limit'));
    expect(simOverlay(tester).open, isEmpty);
    await tapSimTile(tester, 3, 6);
    expect(simUnitsOnMap(tester), hasLength(1));

    await tapSim(tester, simMember(castle));
    await tapSimTile(tester, 3, 6);
    expect(simUnitsOnMap(tester), hasLength(2));
    expect(
      tester.widget<Text>(find.byKey(const Key('sim-limit'))).data,
      simI18n.t('sim.limit', {'count': 1, 'limit': 1}),
    );

    // Who leaves the squad leaves the map; the others can be cleared.
    await tapSim(tester, find.byKey(const Key('sim-more')));
    await tapSim(tester, find.byKey(const ValueKey('sim-menu-clear')));
    expect(simUnitsOnMap(tester), isEmpty);
  });

  for (final size in simSizes.values) {
    for (final scale in [1.5, 2.0]) {
      testWidgets('names and count have room at text size $scale, $size',
          (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpSim(
          tester,
          location: _path,
          size: size,
          state: simState([surtr, weedy]),
        );
        expect(tester.takeException(), isNull);

        final tray = tester.getRect(find.byKey(const Key('sim-tray')));
        final names = [
          for (final id in [surtr, weedy])
            find.descendant(of: simMember(id), matching: find.byType(Text)),
          find.text(simI18n.t('sim.support')),
        ];
        for (final name in names) {
          final text = tester.getRect(name.last);
          expect(text.height, greaterThanOrEqualTo(11 * scale));
          expect(text.bottom, lessThanOrEqualTo(tray.bottom));
        }
        // The count is never shortened: its number is at the end.
        final count = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: find.byKey(const Key('sim-limit')),
            matching: find.byType(RichText),
          ),
        );
        expect(count.didExceedMaxLines, isFalse);
        expect(count.maxLines, isNull);
        expect(count.overflow, isNot(TextOverflow.ellipsis));
      });
    }
  }

  testWidgets('a skill that begins to need a slot takes its own unit off',
      (tester) async {
    await pumpSim(
      tester,
      location: '/tools/sim/main_01-12',
      size: simDesktop,
      state: {
        'squad': {
          'members': [
            {
              'id': nearl,
              'loadout': {'elite': 2, 'skill': 1, 'skillLevel': 10},
            },
            {'id': surtr},
          ],
        },
      },
    );
    await tapSim(tester, simMember(nearl));
    await tapSimTile(tester, 3, 5);
    await tapSimTile(tester, 3, 5);
    await tapSim(tester, simMember(surtr));
    await tapSimTile(tester, 3, 6);
    await tapSimTile(tester, 3, 6);
    expect(simUnitsOnMap(tester), hasLength(2));

    // Back to the maximum: the third skill.
    await tapSim(tester, simMember(nearl));
    await tapSim(tester, find.byKey(const Key('sim-training-reset')));
    expect(simUnitsOnMap(tester), [(surtr, 3, 6, 'right')]);
    expect(
      simStatus(tester),
      simI18n.t('sim.lost.limit', {'names': simOperators()[nearl]!.name}),
    );
  });

  testWidgets('says on another stage whom a changed training takes off',
      (tester) async {
    await pumpSim(tester, state: simState([dobermann]));
    await tapSim(tester, find.byKey(const ValueKey('sim-stage-main_01-07')));
    await tapSim(tester, simMember(dobermann));
    await tapSimTile(tester, 4, 5);
    await tapSimTile(tester, 4, 5);
    await tester.tap(find.byTooltip(simI18n.t('kit.back')).last);
    await tester.pumpAndSettle();
    await tapSim(tester, find.byKey(const ValueKey('sim-stage-main_01-11')));
    await tapSim(tester, simMember(dobermann));
    await tapSim(tester, find.byKey(const ValueKey('sim-details')));
    await tapSim(tester, find.byKey(const ValueKey('sim-elite-1')));
    await tester.tap(find.byTooltip(simI18n.t('sim.close')).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(simI18n.t('kit.back')).last);
    await tester.pumpAndSettle();
    await tapSim(tester, find.byKey(const ValueKey('sim-stage-main_01-07')));
    expect(simUnitsOnMap(tester), isEmpty);
    expect(
      simStatus(tester),
      simI18n.t('sim.lost.tile', {'names': simOperators()[dobermann]!.name}),
    );
  });

  testWidgets('no counter without a limit in the data', (tester) async {
    await pumpSim(
      tester,
      location: '/tools/sim/main_01-11',
      state: simState([surtr]),
    );
    expect(find.byType(StagePlayer), findsOneWidget);
    expect(find.byKey(const Key('sim-limit')), findsNothing);
  });

  testWidgets('starts from the account, the support unit from the maximum',
      (tester) async {
    await pumpSim(
      tester,
      location: _path,
      size: simDesktop,
      state: simState([surtr], support: jessica),
      account: AccountProfile(
        region: 'kr',
        uid: '1',
        nickName: 'D',
        nickNumber: '1',
        level: 1,
        syncedAt: DateTime.utc(2026),
        operators: const [
          AccountOperator(operatorId: surtr, elite: 1, level: 1),
          AccountOperator(operatorId: jessica, elite: 0, level: 1),
        ],
      ),
    );
    await tapSim(tester, simMember(surtr));
    expect(find.text(simI18n.t('sim.training.account')), findsOneWidget);
    expect(find.byKey(const Key('sim-module')), findsNothing);

    await tapSim(tester, simMember(jessica));
    expect(find.text(simI18n.t('sim.training.support')), findsOneWidget);
    expect(find.byKey(const Key('sim-module')), findsOneWidget);
  });

  for (final size in const [Size(844, 390), Size(800, 1100), Size(390, 480)]) {
    testWidgets('works in a window of ${size.width} x ${size.height}',
        (tester) async {
      await pumpSim(
        tester,
        location: _path,
        size: size,
        state: simState([goldenglow, surtr]),
      );
      await tapSim(tester, simMember(surtr));
      await tester.ensureVisible(find.byKey(simPlayer(tester).mapKey!));
      await tester.pumpAndSettle();
      await tapSimTile(tester, 3, 5);
      await tapSim(tester, find.byKey(const ValueKey('sim-face-up')));
      expect(simUnitsOnMap(tester), [(surtr, 3, 5, 'up')]);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('shows every range at once', (tester) async {
    await pumpSim(
      tester,
      location: _path,
      size: simDesktop,
      state: simState([surtr, castle]),
    );
    await tapSim(tester, simMember(surtr));
    await tapSimTile(tester, 3, 5);
    await tapSimTile(tester, 3, 5);
    await tapSim(tester, simMember(castle));
    await tapSimTile(tester, 5, 6);
    await tapSimTile(tester, 5, 6);
    expect(simOverlay(tester).range, isNot(contains(_at(3, 6))));
    await tapSim(tester, find.byKey(const Key('sim-all-ranges')));
    expect(simOverlay(tester).range, containsAll([_at(3, 6), _at(5, 7)]));
  });

  testWidgets('a unit stays when the stage is left and opened again',
      (tester) async {
    await pumpSim(tester, state: simState([surtr]));
    await tapSim(tester, find.byKey(const ValueKey('sim-stage-main_01-07')));
    await tapSim(tester, simMember(surtr));
    await tapSimTile(tester, 3, 5);
    await tester.tap(find.byTooltip(simI18n.t('kit.back')).last);
    await tester.pumpAndSettle();
    await tapSim(tester, find.byKey(const Key('sim-recent')));
    expect(simUnitsOnMap(tester), [(surtr, 3, 5, 'right')]);
  });

  testWidgets('the last board is there after a restart', (tester) async {
    final first = await pumpSim(
      tester,
      location: _path,
      state: simState([surtr]),
    );
    await tapSim(tester, simMember(surtr));
    await tapSimTile(tester, 3, 5);
    await tapSimTile(tester, 6, 5);
    await tester.pump(const Duration(seconds: 1));
    final stored = await first.stored;
    expect(stored!['board'], {
      'key': 'kr|main_01-07',
      'units': [
        [surtr, 3, 5, 1],
      ],
      'drawings': <Object>[],
    });

    await tester.pumpWidget(const SizedBox());
    await pumpSim(tester, location: _path, state: stored);
    expect(simUnitsOnMap(tester), [(surtr, 3, 5, 'up')]);
  });

  testWidgets('an imported board takes the place of the session\'s', (
    tester,
  ) async {
    final harness = await pumpSim(
      tester,
      location: _path,
      state: simState([surtr]),
    );
    await tapSim(tester, simMember(surtr));
    await tapSimTile(tester, 3, 5);
    await tester.pump(const Duration(seconds: 1));
    final container =
        ProviderScope.containerOf(tester.element(find.byType(StagePlayer)));

    // A sync leaves both the board and a change that waits alone.
    container.read(dataRevisionProvider.notifier).state++;
    await tester.pumpAndSettle();
    expect(container.read(simControllerProvider).boards, hasLength(1));

    const board = {
      'key': 'kr|main_01-11',
      'units': [
        [goldenglow, 3, 5, 1],
      ],
      'drawings': <Object>[],
    };
    await harness.userData.writeToolState('sim', {
      ...simState([goldenglow]),
      'stage': 'main_01-11',
      'board': board,
    });
    container.read(userDataRevisionProvider.notifier).state++;
    await tester.pumpAndSettle();
    final controller = container.read(simControllerProvider.notifier);
    expect(container.read(simControllerProvider).lastBoard, board['key']);
    expect(simUnitsOnMap(tester), isEmpty);
    controller.setSupport(surtr);
    await tester.pump(const Duration(seconds: 1));
    expect((await harness.stored)!['board'], board);

    // What is done on the page from here on is the last board again.
    controller.setBoard('kr|main_01-07', const []);
    expect(
      container.read(simControllerProvider).lastBoard,
      'kr|main_01-07',
    );
    expect(container.read(simControllerProvider).lastStageId, 'main_01-07');
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a broken stored board leaves the squad alone', (tester) async {
    await pumpSim(
      tester,
      location: _path,
      state: {
        ...simState([surtr]),
        'board': {
          'key': 'kr|main_01-07',
          'units': [
            [surtr, 'x'],
            [surtr, 99, 99, 0],
            7,
          ],
          'drawings': 'none',
        },
      },
    );
    expect(simMember(surtr), findsOneWidget);
    expect(simUnitsOnMap(tester), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a member the region does not have cannot be placed',
      (tester) async {
    await pumpSim(tester, location: _path, state: simState(['char_none']));
    await tapSim(tester, simMember('char_none'));
    expect(simStatus(tester), simI18n.t('sim.member.unknown'));
    await tapSim(tester, find.byKey(const ValueKey('sim-dismiss')));
    expect(simMember('char_none'), findsNothing);
  });

  group('without a map', () {
    testWidgets('a stage upstream has no level of', (tester) async {
      await pumpSim(tester, location: '/tools/sim/main_01-09');
      expect(find.text(simI18n.t('stages.noLevel')), findsOneWidget);
      expect(find.byKey(const Key('sim-clear')), findsNothing);
      expect(find.byKey(const Key('sim-open-stage')), findsOneWidget);
    });

    testWidgets('a story stage', (tester) async {
      await pumpSim(tester, location: '/tools/sim/main_01-08');
      expect(find.text(simI18n.t('stages.storyOnly')), findsOneWidget);
    });

    testWidgets('an unknown stage leads to the list', (tester) async {
      await pumpSim(tester, location: '/tools/sim/nowhere');
      await tester.tap(find.text(simI18n.t('sim.pick')));
      await tester.pumpAndSettle();
      expect(toolLocation(tester), '/tools/sim');
    });

    testWidgets('a level that cannot be loaded is tried again', (tester) async {
      final harness = await pumpSim(tester, location: '/tools/sim/main_01-10');
      expect(find.text(simI18n.t('stages.levelFailed')), findsOneWidget);
      expect(harness.stages.brokenLoads, 1);
      await tester.tap(find.text(simI18n.t('stages.retry')));
      await tester.pumpAndSettle();
      expect(harness.stages.brokenLoads, 2);
    });
  });

  testWidgets('the training sheet outlives its page', (tester) async {
    await pumpSim(
      tester,
      location: _path,
      state: simState([surtr, goldenglow]),
    );
    await tapSim(tester, simMember(surtr));
    await tapSim(tester, find.byKey(const Key('sim-details')));
    expect(find.byType(SimUnitDetails), findsOneWidget);

    toolRouter(tester).go('/tools');
    await tester.pumpAndSettle();
    expect(toolLocation(tester), '/tools');
    // Builds the sheet again.
    tester.view.physicalSize = const Size(400, 700);
    await tester.pumpAndSettle();
    expect(find.byType(SimUnitDetails), findsOneWidget);
    expect(tester.takeException(), isNull);

    Navigator.of(tester.element(find.byType(SimUnitDetails))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(SimUnitDetails), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('the overlay repaints when a placement changes', () {
    SimOverlay overlay({
      SimFacing facing = SimFacing.right,
      Set<GridPosition>? range,
    }) =>
        SimOverlay(
          range: range ?? {_at(1, 1)},
          units: [
            SimMapUnit(
              operatorId: surtr,
              name: 'S',
              tile: _at(1, 1),
              facing: facing,
            ),
          ],
        );
    expect(overlay().shouldRepaint(overlay()), isFalse);
    expect(overlay().shouldRepaint(overlay(facing: SimFacing.up)), isTrue);
    expect(overlay().shouldRepaint(overlay(range: {_at(2, 1)})), isTrue);
  });
}
