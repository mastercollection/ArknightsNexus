import 'package:arknight_nexus/services/sim/sim_board.dart';
import 'package:arknight_nexus/services/sim/sim_layout.dart';
import 'package:arknight_nexus/services/sim/sim_loadout.dart';
import 'package:arknight_nexus/services/sim/sim_squad.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../services/sim/sim_test_support.dart';
import 'sim_screen_support.dart';

const _path = '/tools/sim/main_01-07';
const _drone1 = 'token_10005_mgllan_drone1';
const _drone3 = 'token_10005_mgllan_drone3';
const _cannon = 'token_10009_weedy_cannon';

GridPosition _at(int row, int col) => GridPosition(row: row, col: col);

Finder _place(String token) => find.byKey(ValueKey('sim-summon-$token'));

void main() {
  for (final MapEntry(key: label, value: size) in simSizes.entries) {
    final phone = size == simPhone;

    Future<void> openDetails(WidgetTester tester) async {
      if (phone) {
        await tapSim(tester, find.byKey(const ValueKey('sim-details')));
      }
    }

    group(label, () {
      testWidgets('places a summon from its operator', (tester) async {
        final harness = await pumpSim(
          tester,
          location: _path,
          size: size,
          state: simState([magallan, weedy]),
        );
        // In hand the operator is not on the map yet.
        await tapSim(tester, simMember(magallan));
        await openDetails(tester);
        expect(find.text(simI18n.t('sim.summon.wait')), findsOneWidget);
        expect(tester.widget<RdButton>(_place(_drone3)).onPressed, isNull);
        if (phone) {
          await tester.tap(find.byTooltip(simI18n.t('sim.close')).last);
          await tester.pumpAndSettle();
        }
        await tapSimTile(tester, 4, 5);
        await tapSimTile(tester, 4, 6);

        await openDetails(tester);
        expect(find.text(simI18n.t('sim.summon.wait')), findsNothing);
        await tapSim(tester, _place(_drone3));
        // The drone of the third skill stands on ranged tiles only.
        expect(simStatus(tester), simI18n.t('sim.hint.place'));
        expect(simOverlay(tester).open, contains(_at(4, 6)));
        expect(simOverlay(tester).open, isNot(contains(_at(3, 5))));
        await tapSimTile(tester, 3, 5);
        expect(simStatus(tester), simI18n.t('sim.refused.tile.summon'));
        await tapSimTile(tester, 4, 6);
        await tapSimTile(tester, 4, 7);
        expect(simUnitsOnMap(tester), [
          (magallan, 4, 5, 'right'),
          ('$magallan/$_drone3', 4, 6, 'right'),
        ]);
        expect(simOverlay(tester).units.last.tokenId, _drone3);
        // Three rows of three, as far as the map goes.
        expect(simOverlay(tester).range, contains(_at(5, 8)));
        expect(simOverlay(tester).range, contains(_at(3, 6)));
        // It takes no slot.
        expect(
          tester.widget<Text>(find.byKey(const Key('sim-limit'))).data,
          simI18n.t('sim.limit', {'count': 1, 'limit': 8}),
        );

        // Its card says whose it is.
        await openDetails(tester);
        expect(
          find.text(simI18n.t('sim.summon.of', {'name': '마젤란'})),
          findsOneWidget,
        );
        expect(find.text(simI18n.t('sim.summon.note')), findsOneWidget);
        if (phone) {
          await tester.tap(find.byTooltip(simI18n.t('sim.close')).last);
          await tester.pumpAndSettle();
        }

        await tester.pump(const Duration(seconds: 1));
        expect(((await harness.stored)!['board']! as Map)['units'], [
          [magallan, 4, 5, 0],
          [magallan, 4, 6, 0, _drone3],
        ]);
      });

      testWidgets('a summon goes with its operator', (tester) async {
        await pumpSim(
          tester,
          location: _path,
          size: size,
          state: {
            ...simState([magallan, weedy]),
            'stage': 'main_01-07',
            'board': {
              'key': 'kr|main_01-07',
              'units': [
                [weedy, 3, 5, 0],
                [weedy, 4, 5, 1, _cannon],
                [magallan, 4, 6, 0],
                [magallan, 4, 7, 0, _drone3],
              ],
            },
          },
        );
        expect(simUnitsOnMap(tester), hasLength(4));

        // Moving the operator keeps it.
        await tapSimTile(tester, 3, 5);
        await tapSim(tester, find.byKey(const ValueKey('sim-move')));
        await tapSimTile(tester, 3, 6);
        await tapSimTile(tester, 3, 6);
        expect(simUnitsOnMap(tester), hasLength(4));

        // The cannon goes alone, then again with her.
        await tapSimTile(tester, 4, 5);
        expect(find.byKey(const ValueKey('sim-dismiss')), findsNothing);
        await tapSim(tester, find.byKey(const ValueKey('sim-remove')));
        expect(simUnitsOnMap(tester), hasLength(3));
        await tapSimTile(tester, 3, 6);
        await openDetails(tester);
        await tapSim(tester, _place(_cannon));
        await tapSimTile(tester, 4, 5);
        await tapSimTile(tester, 4, 5);
        expect(simUnitsOnMap(tester), hasLength(4));
        await tapSimTile(tester, 3, 6);
        await tapSim(tester, find.byKey(const ValueKey('sim-remove')));
        expect(
          simOverlay(tester).units.map((unit) => unit.operatorId).toSet(),
          {magallan},
        );
        expect(simUnitsOnMap(tester), hasLength(2));
      });

      testWidgets('another skill brings another summon and says so',
          (tester) async {
        await pumpSim(
          tester,
          location: _path,
          size: size,
          state: {
            ...simState([magallan]),
            'stage': 'main_01-07',
            'board': {
              'key': 'kr|main_01-07',
              'units': [
                [magallan, 4, 6, 0],
                [magallan, 4, 7, 0, _drone3],
              ],
            },
          },
        );
        await tapSim(tester, simMember(magallan));
        await openDetails(tester);
        // Elite 0 opens the first skill only.
        await tapSim(tester, find.byKey(const ValueKey('sim-elite-0')));
        expect(simUnitsOnMap(tester), [(magallan, 4, 6, 'right')]);
        final text = simI18n.t('sim.lost.summon', {'names': '드래곤플라이.A'});
        expect(simStatus(tester), text);
        expect(
          find.descendant(
            of: find.byKey(const Key('sim-training-notice')),
            matching: find.text(text),
          ),
          phone ? findsOneWidget : findsNothing,
        );
        expect(_place(_drone1), findsOneWidget);
        expect(_place(_drone3), findsNothing);
      });

      testWidgets('a shared layout shows and counts its summons',
          (tester) async {
        final operators = simOperators();
        final code = SimLayout(
          stageId: 'main_01-07',
          squad: SimSquad(
            members: [
              SimMember(
                magallan,
                loadout: SimLoadout.max(operators[magallan]!),
              ),
            ],
          ),
          placements: [
            SimPlacement(operatorId: magallan, tile: _at(4, 5)),
            SimPlacement(
              operatorId: magallan,
              tokenId: _drone3,
              tile: _at(4, 6),
            ),
          ],
        ).encode();
        await pumpSim(
          tester,
          location: '/tools/sim?layout=$code',
          size: size,
        );
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('sim-shared-left-out')), findsNothing);
        expect(
          find.bySemanticsLabel(
            RegExp(simI18n.t('sim.layouts.summons', {'count': 1})),
          ),
          findsOneWidget,
        );
        await tapSim(tester, find.byKey(const Key('sim-shared-open')));
        expect(simUnitsOnMap(tester), [
          (magallan, 4, 5, 'right'),
          ('$magallan/$_drone3', 4, 6, 'right'),
        ]);
      });
    });
  }
}
