import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/crisis/crisis_providers.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

StageSummary _stage(
  String stageId,
  String code, {
  String difficulty = 'NORMAL',
  String diffGroup = 'NONE',
}) =>
    StageSummary(
      stageId: stageId,
      code: code,
      name: stageId,
      zoneId: 'main',
      stageType: 'MAIN',
      difficulty: difficulty,
      diffGroup: diffGroup,
      apCost: 21,
    );

Future<CrisisLookup> _lookup(RegionSnapshot? snapshot) {
  final container = ProviderContainer(
    overrides: [
      regionSnapshotOfProvider.overrideWith((ref, region) async => snapshot),
    ],
  );
  addTearDown(container.dispose);
  return container.read(crisisLookupOfProvider(RegionCode.kr).future);
}

RegionSnapshot _snapshot({
  required List<StageSummary> stages,
  List<EnemyEntry> enemies = const [],
}) =>
    RegionSnapshot(
      schemaVersionValue: RegionSnapshot.schemaVersion,
      region: RegionCode.kr,
      sourceRevision: 'r',
      sourceVersion: DataVersion.parse('VersionControl:53.2.0\n'),
      fetchedAt: DateTime.utc(2026, 12),
      stages: stages,
      enemies: enemies,
    );

void main() {
  test('a code leads to the hardest environment, never to a copy', () async {
    // 11-6 as the tables have it, in every order: the table's own is not
    // promised.
    final variants = [
      _stage('easy_11-05', '11-6', diffGroup: 'EASY'),
      _stage('main_11-05', '11-6', diffGroup: 'NORMAL'),
      _stage('tough_11-05', '11-6', diffGroup: 'TOUGH'),
    ];
    for (final environments in [variants, variants.reversed]) {
      final lookup = await _lookup(
        _snapshot(
          stages: [
            // Before its stage, which must take the place.
            _stage('main_07-16#f#', '7-18', difficulty: 'FOUR_STAR'),
            _stage('main_07-16', '7-18'),
            ...environments,
          ],
        ),
      );
      expect(
        {
          for (final MapEntry(key: code, value: stage) in lookup.stages.entries)
            code: stage.stageId,
        },
        {'7-18': 'main_07-16', '11-6': 'tough_11-05'},
      );
    }
  });

  test('a code with a story and a standard stage leads to the standard one',
      () async {
    final lookup = await _lookup(
      _snapshot(
        stages: [
          _stage('main_10-02', '10-3', diffGroup: 'NORMAL'),
          _stage('easy_10-02', '10-3', diffGroup: 'EASY'),
        ],
      ),
    );
    expect(lookup.stages['10-3']!.stageId, 'main_10-02');
  });

  test('the enemies with a page are those of the region', () async {
    final lookup = await _lookup(
      _snapshot(
        stages: const [],
        enemies: const [
          EnemyEntry(
            enemyId: 'enemy_1506_patrt',
            name: 'x',
            levelType: 'BOSS',
          ),
          EnemyEntry(
            enemyId: 'enemy_1077_sotihd',
            name: 'y',
            levelType: 'NORMAL',
          ),
        ],
      ),
    );
    expect(lookup.enemyIds, {'enemy_1506_patrt', 'enemy_1077_sotihd'});
    expect(lookup.stages, isEmpty);
  });

  test('a region without data has nothing to look up', () async {
    final lookup = await _lookup(null);
    expect(lookup.stages, isEmpty);
    expect(lookup.enemyIds, isEmpty);
  });
}
