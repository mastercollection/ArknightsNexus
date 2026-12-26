import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/tool_test_support.dart';
import 'sim_screen_support.dart';

void main() {
  Finder tile(String stageId) => find.byKey(ValueKey('sim-stage-$stageId'));

  for (final MapEntry(key: label, value: size) in simSizes.entries) {
    group(label, () {
      testWidgets('lists the battles and opens one', (tester) async {
        await pumpSim(tester, size: size);

        expect(tile('main_01-07'), findsOneWidget);
        // Nothing to place on without a battle.
        expect(tile('main_01-08'), findsNothing);
        expect(find.byKey(const Key('sim-recent')), findsNothing);

        // Upstream has no map of this one: listed, not opened.
        expect(
          find.descendant(
            of: tile('main_01-09'),
            matching: find.text(simI18n.t('sim.noMap')),
          ),
          findsOneWidget,
        );
        expect(find.text(simI18n.t('sim.noMap')), findsOneWidget);
        await tester.tap(tile('main_01-09'));
        await tester.pumpAndSettle();
        expect(toolTopLocation(tester), '/tools/sim');

        await tester.tap(tile('main_01-07'));
        await tester.pumpAndSettle();
        expect(toolTopLocation(tester), '/tools/sim/main_01-07');

        // Back to the list, which now offers the stage again.
        await tester.tap(find.byTooltip(simI18n.t('kit.back')).last);
        await tester.pumpAndSettle();
        expect(toolTopLocation(tester), '/tools/sim');
        expect(find.byKey(const Key('sim-recent')), findsOneWidget);
      });

      testWidgets('finds a stage by code or name', (tester) async {
        await pumpSim(tester, size: size);
        await tester.enterText(find.byType(TextField), 'tyr');
        await tester.pumpAndSettle();
        expect(tile('main_01-07'), findsOneWidget);
        expect(tile('main_01-10'), findsNothing);

        await tester.enterText(find.byType(TextField), 'zzz');
        await tester.pumpAndSettle();
        expect(find.text(simI18n.t('stages.empty')), findsOneWidget);
      });
    });
  }

  testWidgets('without the level index every stage can be tried',
      (tester) async {
    await pumpSim(
      tester,
      packs: FakePackService()
        ..fail(
          RegionCode.kr,
          'level_index',
          PackUnavailableReason.notPublished,
        ),
    );
    expect(find.text(simI18n.t('sim.noMap')), findsNothing);
    await tapSim(tester, tile('main_01-09'));
    expect(toolTopLocation(tester), '/tools/sim/main_01-09');
    expect(find.text(simI18n.t('stages.noLevel')), findsOneWidget);
  });

  testWidgets('offers the stored stage again', (tester) async {
    await pumpSim(tester, state: {'stage': 'main_01-07'});
    await tester.tap(find.byKey(const Key('sim-recent')));
    await tester.pumpAndSettle();
    expect(toolTopLocation(tester), '/tools/sim/main_01-07');
  });

  testWidgets('explains itself', (tester) async {
    await pumpSim(tester);
    await tester.tap(find.byKey(const Key('sim-help')));
    await tester.pumpAndSettle();
    expect(find.byType(RdSheetFrame), findsOneWidget);
    expect(find.text(simI18n.t('sim.help.routes')), findsOneWidget);
  });
}
