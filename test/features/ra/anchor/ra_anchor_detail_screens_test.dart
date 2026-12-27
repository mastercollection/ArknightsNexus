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
