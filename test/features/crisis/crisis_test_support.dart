import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/level_ref.dart';
import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/crisis/crisis_providers.dart';
import 'package:arknight_nexus/features/crisis/crisis_tool.dart';
import 'package:arknight_nexus/features/enemies/enemies_tool.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/repositories/blob_store.dart';
import 'package:arknight_nexus/services/normalizers/packs/crisis_history_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/crisis_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/level_index_pack.dart';
import 'package:arknight_nexus/services/stage_service.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/crisis/crisis_fixture.dart';
import '../../support/fixtures/packs/crisis_history/crisis_history_fixture.dart';
import '../../support/tool_test_support.dart';
import '../home/home_test_support.dart';

const crisisSizes = [
  ('phone', Size(390, 844)),
  ('desktop', Size(1440, 900)),
];

const crisisFirstStage = 'level_recalrune_01-01';

Finder crisisKey(String key) => find.byKey(ValueKey(key));

/// Serves the levels of the fixture; any other has no file.
class FakeCrisisStageService implements StageService {
  final refs = <LevelRef>[];

  @override
  Future<StageDetail> levelDetail(RegionCode region, LevelRef ref) async {
    refs.add(ref);
    final stageId = ref.key.split('/').last;
    if (!hasFixtureLevel(stageId)) {
      throw MissingLevelFailure(ref.levelId);
    }
    return crisisFixtureDetail(stageId);
  }

  @override
  Future<List<StageSummary>> listStages(RegionCode region) async => const [];

  @override
  Future<StageDetail> stageDetail(RegionCode region, String stageId) =>
      throw UnimplementedError();

  @override
  Future<Map<String, String>> termNames(RegionCode region) async => const {};
}

/// The pack of [region]; the index only [withIndex].
FakePackService crisisPacks(RegionCode region, {bool withIndex = true}) {
  final packs = FakePackService()
    ..put(region, crisisPack, crisisFixtureData(region));
  if (withIndex) {
    packs.put(
      region,
      levelIndexPack,
      LevelIndexShard(
        levels: {
          for (final id in const ['01-01', '01-02', '02-02'])
            'obt/recalrune/level_recalrune_$id':
                crisisFixtureIndex('level_recalrune_$id'),
        },
      ),
      shard: 'obt_recalrune',
    );
  }
  return packs;
}

/// The packs of the contract seasons of [region] next to [crisisPacks]: the
/// seasons only [withHistory], the index of their maps only with [levels].
FakePackService contractPacks(
  RegionCode region, {
  Iterable<String>? levels = contractLevels,
  bool withHistory = true,
}) {
  final packs = crisisPacks(region);
  if (withHistory) {
    packs.put(region, crisisHistoryPack, crisisHistoryFixtureData(region));
  }
  if (levels != null) {
    for (final MapEntry(key: shard, value: index)
        in crisisHistoryFixtureLevels(levels).entries) {
      packs.put(region, levelIndexPack, index, shard: shard);
    }
  }
  return packs;
}

/// Two maps the fixture's seasons name, two they do not.
const contractLevels = [
  'level_rune_01-01',
  'level_rune_03-01',
  'level_crisis_v2_01-01',
  'level_crisis_v2_01-06',
];

/// Serves the same battle for every level and keeps what was asked for.
class FakeContractStageService extends FakeCrisisStageService {
  @override
  Future<StageDetail> levelDetail(RegionCode region, LevelRef ref) async {
    refs.add(ref);
    return crisisFixtureDetail(crisisFirstStage);
  }
}

const _original = StageSummary(
  stageId: 'main_07-16',
  code: '7-18',
  name: '애국자의 죽음',
  zoneId: 'main_7',
  stageType: 'MAIN',
  difficulty: 'NORMAL',
  diffGroup: 'NONE',
  apCost: 21,
);

/// Opens [location] with the fixture's pack; returns the user data.
Future<UserDataService> pumpCrisis(
  WidgetTester tester, {
  required Size size,
  String? location,
  RegionCode region = RegionCode.kr,
  FakePackService? packs,
  FakeCrisisStageService? stages,
  UserDataService? userData,
  bool includeUnreleased = true,
  List<NexusTool> otherTools = const [],
  List<Override> overrides = const [],
}) async {
  final user = userData ?? UserDataService(HomeMemoryUserDataRepository());
  await pumpTool(
    tester,
    tool: crisisTool,
    otherTools: [enemiesTool, ...otherTools],
    location: location,
    size: size,
    overrides: [
      // Where the level index keeps the names of its shards.
      blobStoreProvider.overrideWithValue(MemoryBlobStore()),
      regionProvider.overrideWith((ref) => region),
      packServiceProvider.overrideWithValue(packs ?? crisisPacks(region)),
      stageServiceProvider
          .overrideWithValue(stages ?? FakeCrisisStageService()),
      userDataServiceProvider.overrideWithValue(user),
      includeUnreleasedProvider.overrideWithValue(includeUnreleased),
      crisisLookupOfProvider.overrideWith(
        (ref, region) async => const CrisisLookup(
          stages: {'7-18': _original},
          enemyIds: {'enemy_1506_patrt'},
        ),
      ),
      ...overrides,
    ],
  );
  return user;
}
