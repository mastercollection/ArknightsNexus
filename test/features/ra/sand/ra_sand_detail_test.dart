import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/level_ref.dart';
import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/ra/sand/ra_sand_providers.dart';
import 'package:arknight_nexus/features/ra/sand/ra_sand_routes.dart';
import 'package:arknight_nexus/features/stages/stage_detail_body.dart';
import 'package:arknight_nexus/services/stage_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/ra_sand/ra_sand_fixture.dart';
import '../../../support/tool_test_support.dart';
import 'ra_sand_test_support.dart';

/// Has no level file; the stage view itself is tested with the stages.
class _NoLevels implements StageService {
  @override
  Future<StageDetail> levelDetail(RegionCode region, LevelRef ref) async =>
      throw MissingLevelFailure(ref.levelId);

  @override
  Future<List<StageSummary>> listStages(RegionCode region) async => const [];

  @override
  Future<StageDetail> stageDetail(RegionCode region, String stageId) =>
      throw UnimplementedError();

  @override
  Future<Map<String, String>> termNames(RegionCode region) async => const {};
}

void main() {
  for (final (label, size) in raSandSizes) {
    for (final item in raSandFixtureCatalogue.items) {
      // One of each kind and all with a page of their own shape.
      if (!const {
        'sandbox_1_wood',
        'sandbox_1_gold',
        'sandbox_1_stamina',
        'sandbox_1_crab',
        'sandbox_1_condiment',
        'sandbox_1_building_3',
        'sandbox_1_building_28',
        'sandbox_1_tactical_1',
        'sandbox_1_food_0',
        'sandbox_1_food_2',
        'sandbox_1_animal_11',
        'sandbox_1_insect_1',
        'sandbox_1_tactical_35',
      }.contains(item.id)) {
        continue;
      }
      testWidgets('$label shows the page of ${item.id}', (tester) async {
        await pumpRaSand(tester, raSandItemPath(item.id), size: size);
        expect(find.text(item.name), findsWidgets);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('$label goes from an item to what is made of it',
        (tester) async {
      await pumpRaSand(
        tester,
        raSandItemPath('sandbox_1_iron'),
        size: size,
      );
      final chip = raSandKey('ra-sand-chip-sandbox_1_tactical_2');
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(
        toolTopLocation(tester),
        raSandItemPath('sandbox_1_tactical_2'),
      );
      expect(find.text('상자: 코일'), findsWidgets);
    });

    testWidgets('$label goes from a slug to the wild one and back',
        (tester) async {
      await pumpRaSand(
        tester,
        raSandItemPath('sandbox_1_insect_1'),
        size: size,
      );
      expect(find.text('60'), findsOneWidget);
      final wild = raSandKey('ra-sand-from-enemy_1305_mhslim');
      await tester.ensureVisible(wild.last);
      await tester.pumpAndSettle();
      await tester.tap(wild.last);
      await tester.pumpAndSettle();
      expect(toolTopLocation(tester), raSandEnemyPath('enemy_1305_mhslim'));
      expect(find.text(raSandT('ra_sand.tab.races')), findsOneWidget);
      expect(raSandKey('ra-sand-chip-sandbox_1_insect_1'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$label goes from a slug to the one in the race and back',
        (tester) async {
      await pumpRaSand(
        tester,
        raSandItemPath('sandbox_1_insect_1'),
        size: size,
      );
      final runner = find.text('작열 원석충 (경주용)');
      await tester.ensureVisible(runner);
      await tester.pumpAndSettle();
      await tester.tap(runner);
      await tester.pumpAndSettle();
      expect(toolTopLocation(tester), raSandEnemyPath('enemy_7501_rmhslm'));
      expect(find.text(raSandT('ra_sand.tab.races')), findsOneWidget);
      expect(find.text(raSandT('ra_sand.race.wild')), findsOneWidget);
      final item = raSandKey('ra-sand-chip-sandbox_1_insect_1');
      await tester.ensureVisible(item.last);
      await tester.pumpAndSettle();
      await tester.tap(item.last);
      await tester.pumpAndSettle();
      expect(toolTopLocation(tester), raSandItemPath('sandbox_1_insect_1'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('$label shows the numbers only the battle knows',
        (tester) async {
      await pumpRaSand(
        tester,
        raSandItemPath('sandbox_1_tactical_35'),
        size: size,
      );
      expect(find.text(raSandT('ra_sand.inBattle')), findsOneWidget);
      expect(find.textContaining('15초마다'), findsOneWidget);
    });

    testWidgets('$label shows the rewards of a site over its map',
        (tester) async {
      await pumpRaSand(
        tester,
        raSandSitePath('sandbox_1_02'),
        size: size,
        stages: _NoLevels(),
      );
      final source = tester
          .widget<StageDetailBody>(find.byType(StageDetailBody))
          .source as LevelSource;
      expect(source.ref.title, '기구한 돌무지');
      expect(source.ref.levelId, endsWith('level_sandbox1_02'));
      // The code of every site is RA-NO, which says nothing.
      expect(source.ref.code, isNull);

      await tester.tap(raSandKey('ra-sand-site-info'));
      await tester.pumpAndSettle();
      expect(find.text(raSandT('ra_sand.site.chances')), findsOneWidget);
      await tester.tap(raSandKey('ra-sand-chip-sandbox_1_stone').last);
      await tester.pumpAndSettle();
      expect(toolTopLocation(tester), raSandItemPath('sandbox_1_stone'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('$label reads an encounter scene by scene', (tester) async {
      await pumpRaSand(
        tester,
        raSandEncounterPath('event_forest_2'),
        size: size,
      );
      expect(
        find.text(raSandT('ra_sand.encounter.scene', {'number': 7})),
        findsOneWidget,
      );
      final next = raSandKey('ra-sand-next-scene_forest_2_1');
      expect(next, findsOneWidget);
      await tester.tap(next);
      await tester.pumpAndSettle();
      // One scene no choice leads to.
      expect(
        find.text(raSandT('ra_sand.encounter.unlinked')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('$label shows what a dispatch asks for', (tester) async {
      await pumpRaSand(
        tester,
        raSandEncounterPath('mission_wood_m1'),
        size: size,
      );
      expect(
        find.textContaining(
          raSandT('ra_sand.dispatch.operators'),
          findRichText: true,
        ),
        findsNWidgets(2),
      );
      // The table says PIONEER.
      expect(
        find.textContaining(raSandT('profession.vanguard'), findRichText: true),
        findsWidgets,
      );
      expect(find.textContaining('PIONEER', findRichText: true), findsNothing);
      // The choice is free; both dispatches cost one.
      expect(
        find.text(raSandT('ra_sand.encounter.cost', {'count': 1})),
        findsNWidgets(2),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('$label shows an enemy with its drops, sites and raids',
        (tester) async {
      final site = raSandFixtureRegions.site('sandbox_1_11')!;
      await pumpRaSand(
        tester,
        raSandEnemyPath('enemy_7006_xbcrab'),
        size: size,
        overrides: [
          raSandLevelsOfProvider.overrideWith(
            (ref, region) => {
              levelIndexKey(site.levelId): const LevelIndexEntry(
                levelId: 'level_sandbox1_11',
                enemies: [
                  LevelIndexEnemy(enemyId: 'enemy_7006_xbcrab', fixedCount: 4),
                ],
              ),
            },
          ),
        ],
      );
      expect(find.text('크랙핀서'), findsWidgets);
      expect(raSandKey('ra-sand-chip-sandbox_1_crab'), findsOneWidget);
      expect(raSandKey('ra-sand-to-sandbox_1_11'), findsOneWidget);
      expect(find.text('×4'), findsOneWidget);
      expect(raSandKey('ra-sand-to-archive'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a caught animal leads to where it is caught', (tester) async {
    final site = raSandFixtureRegions.site('sandbox_1_11')!;
    await pumpRaSand(
      tester,
      raSandItemPath('sandbox_1_animal_11'),
      overrides: [
        raSandLevelsOfProvider.overrideWith(
          (ref, region) => {
            levelIndexKey(site.levelId): LevelIndexEntry(
              levelId: levelIndexKey(site.levelId),
              enemies: const [
                LevelIndexEnemy(enemyId: 'enemy_7004_xbdeer', randomCount: 3),
              ],
            ),
          },
        ),
      ],
    );
    await tester.tap(find.text('레포리비스트 숏혼'));
    await tester.pumpAndSettle();
    expect(toolTopLocation(tester), raSandEnemyPath('enemy_7004_xbdeer'));
    expect(find.text(raSandT('ra_sand.foe.prey')), findsOneWidget);
    expect(raSandKey('ra-sand-chip-sandbox_1_animal_1'), findsOneWidget);
    expect(find.text(raSandT('ra_sand.foe.noSites')), findsNothing);
    await tester.tap(raSandKey('ra-sand-to-${site.id}'));
    await tester.pump();
    expect(toolTopLocation(tester), raSandSitePath(site.id));
  });

  testWidgets('without the level index the enemy keeps the rest',
      (tester) async {
    await pumpRaSand(
      tester,
      raSandEnemyPath('enemy_1270_nhstlk_2'),
      settle: false,
    );
    await pumpToolFrames(tester);
    expect(find.text('아미르군 1'), findsOneWidget);
    await tester.tap(find.text('아미르군 1'));
    await pumpToolFrames(tester);
    expect(
      find.text(raSandT('ra_sand.raid.total', {'count': 162})),
      findsOneWidget,
    );
  });

  for (final path in [
    raSandItemPath('nothing'),
    raSandEnemyPath('nothing'),
    raSandSitePath('nothing'),
    raSandEncounterPath('nothing'),
  ]) {
    testWidgets('$path says there is no such entry', (tester) async {
      await pumpRaSand(tester, path);
      expect(find.text(raSandT('ra_sand.missing')), findsOneWidget);
      final list =
          tester.widget<ToolMissingView>(find.byType(ToolMissingView)).path;
      await tester.tap(find.text(raSandT('kit.toList')));
      await tester.pumpAndSettle();
      expect(toolLocation(tester), list);
      expect(list, startsWith(raSandPath()));
    });
  }

  testWidgets('back from an address leads to the tab of the entry',
      (tester) async {
    await pumpRaSand(tester, raSandEncounterPath('event_forest_2'));
    await tester.tap(find.byTooltip(raSandT('kit.back')));
    await tester.pumpAndSettle();
    expect(toolLocation(tester), raSandPath(RaSandTab.encounters));
  });
}
