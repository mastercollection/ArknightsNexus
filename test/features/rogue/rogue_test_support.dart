import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/level_ref.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/repositories/blob_store.dart';
import 'package:arknight_nexus/features/rogue/rogue_tool.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/stage_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/rogue/rogue_fixture.dart';
import '../../support/tool_test_support.dart';

const rogueTestI18n = NexusI18n(RegionCode.kr);

const rogueSizes = [
  ('a phone', Size(390, 844)),
  ('a desktop', Size(1440, 900)),
];

/// Opens [location] of the tool (the theme list when null) with the fixture
/// packs.
Future<void> pumpRogue(
  WidgetTester tester, {
  String? location,
  Size size = const Size(1440, 900),
  FakePackService? packs,
  StageService? stages,
  bool includeUnreleased = true,
  List<Override> overrides = const [],
  bool settle = true,
}) {
  return pumpTool(
    tester,
    tool: rogueTool,
    location: location,
    size: size,
    settle: settle,
    overrides: [
      packServiceProvider.overrideWithValue(
        packs ?? withRogueLevels(rogueFixturePacks()),
      ),
      blobStoreProvider.overrideWithValue(MemoryBlobStore()),
      regionSnapshotOfProvider
          .overrideWith((ref, region) async => rogueFixtureSnapshot),
      if (stages != null) stageServiceProvider.overrideWithValue(stages),
      includeUnreleasedProvider.overrideWithValue(includeUnreleased),
      ...overrides,
    ],
  );
}

/// Records what the stage view asks for and has no level, like a level file
/// upstream lacks.
class RecordingStageService implements StageService {
  final refs = <LevelRef>[];

  @override
  Future<StageDetail> levelDetail(RegionCode region, LevelRef ref) async {
    refs.add(ref);
    throw MissingLevelFailure(ref.levelId);
  }

  @override
  Future<List<StageSummary>> listStages(RegionCode region) async => const [];

  @override
  Future<StageDetail> stageDetail(RegionCode region, String stageId) =>
      throw UnimplementedError();

  @override
  Future<Map<String, String>> termNames(RegionCode region) async => const {};
}
