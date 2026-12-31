import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/level_ref.dart';
import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/ra/anchor/ra_anchor_paths.dart';
import 'package:arknight_nexus/features/stages/stage_detail_body.dart';
import 'package:arknight_nexus/services/normalizers/packs/level_index_pack.dart';
import 'package:arknight_nexus/services/stage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/ra_anchor/ra_anchor_fixture.dart';
import '../../../support/tool_test_support.dart';
import 'ra_anchor_test_support.dart';

final _notice = byKey('ra-anchor-source');

/// The shared stage view is tested with the stages; here only which level it
/// is asked for counts.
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
  for (final (label, size) in raAnchorSizes) {
    testWidgets('$label shows every item of the fixture', (tester) async {
      for (final item in raAnchorFixtureGuide(RegionCode.kr).items) {
        await pumpAnchor(tester, raAnchorItemPath(item.id), size: size);
        expect(tester.takeException(), isNull, reason: item.id);
        expect(find.text(item.name), findsWidgets, reason: item.id);
        expect(
          find.textContaining('ra_anchor.'),
          findsNothing,
          reason: item.id,
        );
      }
    });

    testWidgets('$label shows every stage of the fixture', (tester) async {
      for (final stage in raAnchorFixtureGuide(RegionCode.kr).stages) {
        await pumpAnchor(tester, raAnchorStagePath(stage.id), size: size);
        expect(tester.takeException(), isNull, reason: stage.id);
        expect(find.text('${stage.code} ${stage.name}'), findsOneWidget);
        expect(_notice, findsOneWidget);
        expect(
          find.textContaining('ra_anchor.'),
          findsNothing,
          reason: stage.id,
        );
      }
    });

    testWidgets('$label keeps the maps of a stage whole at large text',
        (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final stage = raAnchorFixtureGuide(RegionCode.kr).stages.firstWhere(
            (stage) => stage.startCells.any(
              (cell) => (stage.grid.elementAtOrNull(cell) ?? '').isNotEmpty,
            ),
          );
      await pumpAnchor(tester, raAnchorStagePath(stage.id), size: size);
      expect(find.text(t('ra_anchor.stage.startMap')), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$label shows every shop of the fixture', (tester) async {
      for (final shop in raAnchorFixtureGuide(RegionCode.kr).shops) {
        await pumpAnchor(tester, raAnchorShopPath(shop.id), size: size);
        expect(tester.takeException(), isNull, reason: shop.id);
        expect(_notice, findsNothing);
        expect(
          find.text(
            t('ra_anchor.shops.shown', {
              'shown': shop.slots.length - 2,
              'total': shop.slots.length,
            }),
          ),
          findsOneWidget,
          reason: shop.id,
        );
        expect(
          find.textContaining('ra_anchor.'),
          findsNothing,
          reason: shop.id,
        );
      }
    });

    testWidgets('$label goes from a stage to its shop and to a good', (
      tester,
    ) async {
      await pumpAnchor(
        tester,
        raAnchorStagePath('sandbox_2_05'),
        size: size,
      );
      await scrollAndTap(tester, byKey('ra-anchor-shop-shop_battle_05_1'));
      expect(toolTopLocation(tester), raAnchorShopPath('shop_battle_05_1'));
      await scrollAndTap(
        tester,
        byKey('ra-anchor-good-sandbox_2_good_tactical_4_10'),
      );
      expect(toolTopLocation(tester), raAnchorItemPath('sandbox_2_tactical_4'));
      expect(find.text('${t('ra_anchor.shopKind.BATTLE')} · RA-5'), findsOne);
    });

    testWidgets('$label goes from an item to what it makes', (tester) async {
      await pumpAnchor(tester, raAnchorItemPath('sandbox_2_wood'), size: size);
      expect(_notice, findsNothing);
      await scrollAndTap(tester, find.text('목판').first);
      expect(toolTopLocation(tester), raAnchorItemPath('sandbox_2_plank'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(toolTopLocation(tester), raAnchorItemPath('sandbox_2_wood'));
    });

    testWidgets('$label opens a map of a scenario', (tester) async {
      await pumpAnchor(
        tester,
        raAnchorStagePath('sandbox_2_05'),
        size: size,
        stages: _NoLevels(),
      );
      expect(find.text(t('ra_anchor.stage.gridNote')), findsOneWidget);
      expect(find.text(t('ra_anchor.stage.startMap')), findsOneWidget);
      await scrollAndTap(tester, byKey('ra-anchor-map-s2_0501'));

      final source = tester
          .widget<StageDetailBody>(find.byType(StageDetailBody))
          .source as LevelSource;
      expect(
        source.ref.levelId,
        'Obt/Sandbox/sandbox_2/level_sandbox2_05_01',
      );
      expect(source.ref.code, 'RA-5');
      expect(source.ref.title, t('ra_anchor.stage.map', {'number': 6}));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the levels of a building take each other\'s place', (
    tester,
  ) async {
    await pumpAnchor(
      tester,
      raAnchorItemPath('sandbox_2_building_base_pdline_1'),
    );
    await tester.tap(find.text('Lv.2'));
    await tester.pumpAndSettle();
    expect(
      toolLocation(tester),
      raAnchorItemPath('sandbox_2_building_base_pdline_2'),
    );
  });

  testWidgets('a list with a guaranteed good has no chances', (tester) async {
    await pumpAnchor(tester, raAnchorShopPath('shop_battle_05_1'));
    expect(find.text(t('ra_anchor.shops.guaranteed')), findsOneWidget);
    expect(find.text(t('ra_anchor.shops.guaranteedNote')), findsOneWidget);
    // Three building materials share the other two slots.
    expect(find.text('33.3%'), findsNWidgets(3));
    expect(find.textContaining('%'), findsNWidgets(4));
    expect(find.text(t('ra_anchor.shops.shareNote')), findsOneWidget);
  });

  testWidgets('a slot says its price modifier', (tester) async {
    await pumpAnchor(tester, raAnchorShopPath('shop_battle_03_1'));
    expect(
      find.text(t('ra_anchor.shops.priceFactor', {'factor': '0.5'})),
      findsOneWidget,
    );
    expect(find.text(t('ra_anchor.shops.noRefresh')), findsOneWidget);
    expect(find.text('100 순금 원석 · 재고 1'), findsOneWidget);
  });

  testWidgets('lists of the same kinds of goods are numbered', (tester) async {
    await pumpAnchor(tester, raAnchorShopPath('shop_battle_03_1'));
    final devices = t('ra_anchor.type.BUILDING');
    for (var number = 1; number <= 3; number++) {
      expect(find.text('$devices $number'), findsOneWidget);
    }
    expect(find.text(devices), findsNothing);
    expect(find.text(t('ra_anchor.type.RECIPE')), findsOneWidget);
  });

  testWidgets('an item says where it is sold and what it is sold for', (
    tester,
  ) async {
    await pumpAnchor(tester, raAnchorItemPath('sandbox_2_wheat'));
    expect(find.text('5 순금 원석 · 재고 9'), findsOneWidget);
    // Only the slot of RA-3 changes its price.
    final factor = t('ra_anchor.shops.priceFactor', {'factor': '0.5'});
    expect(
      find.text('×20 · 100 순금 원석 · 재고 1 · $factor'),
      findsOneWidget,
    );
    expect(find.text(t('ra_anchor.shops.priceNote')), findsOneWidget);
    expect(find.text(t('ra_anchor.shops.sellField')), findsOneWidget);
    await pumpAnchor(tester, raAnchorItemPath('sandbox_2_tactical_4'));
    expect(find.text(t('ra_anchor.shops.field')), findsOneWidget);
    expect(find.text(t('ra_anchor.shops.priceNote')), findsNothing);
    await pumpAnchor(tester, raAnchorItemPath('sandbox_2_animal_base_1'));
    expect(
      find.text('200 건설 부품 · 재고 무제한 · RA-5 클리어'),
      findsOneWidget,
    );
  });

  testWidgets('a refiner names what it needs in range', (tester) async {
    await pumpAnchor(
      tester,
      raAnchorItemPath('sandbox_2_building_base_pdline_9'),
    );
    expect(find.text('+15'), findsOneWidget);
    expect(find.text(t('ra_anchor.energy.needs')), findsOneWidget);
    expect(find.text('목재 처리 센터'), findsOneWidget);
  });

  testWidgets('a stage says what a refresh of the blueprints offers', (
    tester,
  ) async {
    await pumpAnchor(tester, raAnchorStagePath('sandbox_2_20'));
    final guide = raAnchorFixtureGuide(RegionCode.kr);
    expect(
      find.text(
        t('ra_anchor.stage.refreshPool', {
          'count': guide.blueprintPools['recipe_pool_all_20']!.length,
        }),
      ),
      findsOneWidget,
    );
    // Its other two milestones draw again from the same pool.
    expect(find.text(t('ra_anchor.stage.refresh')), findsNWidgets(2));

    await pumpAnchor(tester, raAnchorStagePath('sandbox_2_02'));
    expect(find.text(t('ra_anchor.stage.milestones')), findsOneWidget);
    expect(find.text(t('ra_anchor.stage.refresh')), findsNothing);
  });

  testWidgets('an item names the missions that can give it', (tester) async {
    await pumpAnchor(tester, raAnchorItemPath('sandbox_2_relic_7'));
    expect(
      find.text(t('ra_anchor.item.rewardOf', {'count': 1})),
      findsOneWidget,
    );
  });

  testWidgets('a seasoning says its text is Chinese', (tester) async {
    await pumpAnchor(tester, raAnchorItemPath('sandbox_2_salt'));
    expect(_notice, findsOneWidget);
    expect(find.text('防御力+10%'), findsOneWidget);
  });

  testWidgets('a frontier stage lists its pool', (tester) async {
    await pumpAnchor(tester, raAnchorStagePath('sandbox_2_20'));
    expect(
      find.text(t('ra_anchor.stage.pool', {'count': 3})),
      findsOneWidget,
    );
  });

  testWidgets('maps the table does not name are labelled as inferred', (
    tester,
  ) async {
    await pumpAnchor(tester, raAnchorStagePath('sandbox_2_23'));
    expect(
      find.text(t('ra_anchor.stage.poolInferred', {'count': 6})),
      findsOneWidget,
    );
  });

  testWidgets('the enemies of a scenario come from its level files', (
    tester,
  ) async {
    const entry = LevelIndexEntry(
      levelId: 'obt/sandbox/sandbox_2/level_sandbox2_05_01',
      enemies: [LevelIndexEnemy(enemyId: 'enemy_7004_xbdeer')],
    );
    final packs = raAnchorFixturePacks()
      ..put(
        RegionCode.kr,
        levelIndexPack,
        LevelIndexShard(levels: {entry.levelId: entry}),
        shard: 'obt_sandbox',
      );
    await pumpAnchor(
      tester,
      raAnchorStagePath('sandbox_2_05'),
      packs: packs,
    );
    expect(byKey('ra-anchor-enemy-enemy_7004_xbdeer'), findsOneWidget);
  });

  testWidgets('without the level index only the enemies are missing', (
    tester,
  ) async {
    await pumpAnchor(tester, raAnchorStagePath('sandbox_2_05'));
    expect(find.text(t('ra_anchor.stage.targets')), findsOneWidget);
    expect(find.text(t('ra_anchor.stage.enemies')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an address of nothing says so', (tester) async {
    for (final path in [
      raAnchorItemPath('nothing'),
      raAnchorStagePath('nothing'),
      raAnchorShopPath('nothing'),
      raAnchorMapPath('nothing'),
    ]) {
      await pumpAnchor(tester, path);
      expect(find.text(t('ra_anchor.missing')), findsOneWidget, reason: path);
      expect(find.text(t('kit.toList')), findsOneWidget, reason: path);
    }
  });

  testWidgets('back from an address leads to the tab', (tester) async {
    await pumpAnchor(tester, raAnchorStagePath('sandbox_2_05'));
    await tester.tap(find.byTooltip(t('kit.back')));
    await tester.pumpAndSettle();
    expect(toolLocation(tester), raAnchorTabPath(RaAnchorTab.stages));
  });

  for (final (path, below) in [
    (raAnchorStagePath('sandbox_2_05'), raAnchorTabPath(RaAnchorTab.stages)),
    (raAnchorMapPath('nothing'), raAnchorTabPath(RaAnchorTab.stages)),
  ]) {
    testWidgets('the system back from $path leads to $below', (tester) async {
      await pumpAnchor(tester, path);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(toolLocation(tester), below);
    });
  }
}
