import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/domain/packs/ra_sand.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/crisis/crisis_tool.dart';
import 'package:arknight_nexus/features/enemies/enemies_tool.dart';
import 'package:arknight_nexus/features/ra/anchor/ra_anchor_paths.dart';
import 'package:arknight_nexus/features/ra/ra_tool.dart';
import 'package:arknight_nexus/features/ra/sand/ra_sand_routes.dart';
import 'package:arknight_nexus/features/rogue/rogue_tool.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/repositories/blob_store.dart';
import 'package:arknight_nexus/services/normalizers/packs/crisis_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/level_index_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/ra_anchor_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/ra_sand_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/rogue_pack.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/crisis/crisis_fixture.dart';
import '../../support/fixtures/packs/ra_anchor/ra_anchor_fixture.dart';
import '../../support/fixtures/packs/ra_sand/ra_sand_fixture.dart';
import '../../support/fixtures/packs/rogue/rogue_fixture.dart';
import '../../support/tool_test_support.dart';
import 'enemy_test_support.dart';

const _enemyId = 'enemy_1007_slime';

void main() {
  final enemies = EnemyFixture.load();
  final matrix = crisisFixtureData(RegionCode.kr).seasons.last.stages.first;
  final site =
      raSandFixtureRegions.sites.firstWhere((site) => !site.isTraining);
  final anchor = raAnchorFixtureGuide(RegionCode.kr);
  // A stage whose enemies are those of its maps.
  final stage = anchor.stages.firstWhere(
    (stage) =>
        stage.enemies.isEmpty &&
        stage.grid.any((id) => (anchor.maps[id] ?? '').isNotEmpty),
  );
  final mapLevel = stage.grid
      .map((id) => anchor.maps[id] ?? '')
      .firstWhere((level) => level.isNotEmpty);

  FakePackService packs(List<String> levelIds) {
    final packs = FakePackService()
      ..put(RegionCode.kr, crisisPack, crisisFixtureData(RegionCode.kr))
      ..put(RegionCode.kr, raAnchorPack, anchor)
      ..put(RegionCode.kr, roguePack, rogueFixtureIndex)
      ..put(
        RegionCode.kr,
        levelIndexPack,
        LevelIndexShard(
          levels: {
            for (final id in levelIds)
              levelIndexKey(id): LevelIndexEntry(
                levelId: levelIndexKey(id),
                enemies: const [
                  LevelIndexEnemy(enemyId: _enemyId, fixedCount: 2),
                ],
              ),
          },
        ),
        shard: 'obt_other',
      );
    raSandFixtureParts.forEach(
      (shard, part) => packs.put<RaSandPart>(
        RegionCode.kr,
        raSandPack,
        part,
        shard: shard,
      ),
    );
    return packs;
  }

  Future<void> open(
    WidgetTester tester,
    Size size, {
    required List<String> levels,
    List<NexusTool> tools = const [rogueTool, raTool, crisisTool],
    String enemyId = _enemyId,
  }) async {
    await pumpTool(
      tester,
      tool: enemiesTool,
      otherTools: tools,
      size: size,
      location: enemyPath(enemyId),
      overrides: [
        ...enemyOverrides(enemies),
        regionSnapshotOfProvider.overrideWith(
          (ref, _) async => RegionSnapshot(
            schemaVersionValue: RegionSnapshot.schemaVersion,
            region: RegionCode.kr,
            sourceRevision: 'test',
            sourceVersion: const DataVersion(versionControl: '1.0.0'),
            fetchedAt: DateTime.utc(2026),
            enemies: [
              ...enemies.enemies,
              // The section needs the page of an enemy, not its data.
              if (enemies.enemies.every((enemy) => enemy.enemyId != enemyId))
                EnemyEntry.fromJson({
                  ...enemies.enemy(_enemyId).toJson(),
                  'enemyId': enemyId,
                }),
            ],
            reference: enemies.reference,
          ),
        ),
        packServiceProvider.overrideWithValue(packs(levels)),
        blobStoreProvider.overrideWithValue(MemoryBlobStore()),
      ],
    );
  }

  Finder link(String mode, String label) => find.descendant(
        of: find.byKey(Key('enemy-stages-links-$mode')),
        matching: find.widgetWithText(RdChip, label),
      );

  final everywhere = [
    'Obt/Roguelike/ro1/level_rogue1_1-1',
    'Obt/Roguelike/ro1/level_rogue1_1-2',
    'obt/memory/level_memory_12fce_1',
    site.levelId,
    mapLevel,
    matrix.levelId,
  ];

  for (final (name, size) in enemyTestSizes) {
    testWidgets('on $name leads to the guides of the modes that have it',
        (tester) async {
      await open(tester, size, levels: everywhere);
      expect(find.text('통합 전략 2개'), findsOneWidget);
      expect(find.text('생존 연산 2개'), findsOneWidget);
      expect(find.text('홀로그램 매트릭스 1개'), findsOneWidget);
      // A mode without a guide is only counted.
      expect(
        find.descendant(
          of: find.byKey(const Key('enemy-stages-mode-paradox')),
          matching: find.text('패러독스 시뮬레이션 1개'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      for (final (mode, label, target) in [
        (
          'integratedStrategies',
          rogueFixtureIndex.topic('rogue_1')!.name,
          rogueEnemyPath('rogue_1', _enemyId),
        ),
        ('reclamation', '사막 이야기', raSandEnemyPath(_enemyId)),
        ('reclamation', stage.code, raAnchorStagePath(stage.id)),
        (
          'hologram',
          '${matrix.code} ${matrix.title}',
          crisisStagePath(matrix.id),
        ),
      ]) {
        final chip = link(mode, label);
        await tester.ensureVisible(chip);
        await tester.pumpAndSettle();
        await tester.tap(chip);
        await pumpToolFrames(tester);
        final top = toolRouter(tester).routerDelegate.currentConfiguration.last;
        expect(top.matchedLocation, Uri.parse(target).path);
        toolRouter(tester).pop();
        await pumpToolFrames(tester);
      }
    });
  }

  testWidgets('without the tools the modes are only counted', (tester) async {
    await open(tester, enemyTestSizes.first.$2, levels: everywhere, tools: []);
    for (final mode in ['integratedStrategies', 'reclamation', 'hologram']) {
      expect(find.byKey(Key('enemy-stages-links-$mode')), findsNothing);
      expect(find.byKey(Key('enemy-stages-mode-$mode')), findsOneWidget);
    }
  });

  testWidgets('a level of no known site, stage or theme is only counted',
      (tester) async {
    await open(
      tester,
      enemyTestSizes.first.$2,
      levels: [
        'obt/roguelike/ro99/level_rogue99_1-1',
        'obt/sandbox/sandbox_1/level_none',
        'obt/recalrune/level_none',
      ],
    );
    expect(find.byKey(const Key('enemy-stages-links-hologram')), findsNothing);
    expect(
      find.byKey(const Key('enemy-stages-links-reclamation')),
      findsNothing,
    );
    expect(find.text('통합 전략 1개'), findsOneWidget);
  });

  testWidgets('a raider no level names is found all the same', (tester) async {
    await open(
      tester,
      enemyTestSizes.first.$2,
      levels: const [],
      enemyId: raSandFixtureRegions.raids.first.groups.first.enemies.keys.first,
    );
    expect(find.text('생존 연산'), findsOneWidget);
    expect(link('reclamation', '사막 이야기'), findsOneWidget);
  });
}
