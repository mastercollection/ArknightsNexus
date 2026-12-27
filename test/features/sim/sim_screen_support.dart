import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/account_profile.dart';
import 'package:arknight_nexus/domain/level_ref.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/sim/sim_layouts.dart';
import 'package:arknight_nexus/features/sim/sim_overlay.dart';
import 'package:arknight_nexus/features/sim/sim_tool.dart';
import 'package:arknight_nexus/features/stages/stage_map_geometry.dart';
import 'package:arknight_nexus/features/stages/stage_player.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/repositories/blob_store.dart';
import 'package:arknight_nexus/repositories/memory_region_cache_repository.dart';
import 'package:arknight_nexus/services/normalizers/packs/level_index_pack.dart';
import 'package:arknight_nexus/services/operator_service.dart';
import 'package:arknight_nexus/services/region_source.dart';
import 'package:arknight_nexus/services/sim/sim_saved_layouts.dart';
import 'package:arknight_nexus/services/stage_service.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../services/sim/sim_test_support.dart';
import '../../support/fake_pack_service.dart';
import '../../support/tool_test_support.dart';
import '../home/home_test_support.dart';

const simI18n = NexusI18n(RegionCode.kr);

const simPhone = Size(390, 844);
const simDesktop = Size(1440, 900);
const simSizes = {'390x844': simPhone, '1440x900': simDesktop};

const surtr = 'char_350_surtr';
const goldenglow = 'char_377_gdglow';
const weedy = 'char_400_weedy';
const castle = 'char_286_cast3';
const jessica = 'char_1034_jesca2';
const nearl = 'char_1014_nearl2';
const dobermann = 'char_130_doberm';
const fartooth = 'char_430_fartth';
const nightingale = 'char_179_cgbird';
const magallan = 'char_248_mgllan';

StageSummary _stage(
  String id,
  String code,
  String name, {
  String? levelId,
  String zone = 'main_1',
  String diffGroup = 'NONE',
}) =>
    StageSummary(
      stageId: id,
      code: code,
      name: name,
      zoneId: zone,
      zoneName: 'Episode 1',
      zoneType: 'MAINLINE',
      stageType: 'MAIN',
      difficulty: 'NORMAL',
      diffGroup: diffGroup,
      levelId: levelId,
      apCost: 6,
    );

/// A stage with a map, a story stage, one without a map upstream, and two
/// whose level cannot be read or has no unit limit.
final simStages = [
  _stage('main_01-07', '1-7', 'The Tyrant', levelId: 'Obt/Main/level_a'),
  _stage('main_01-08', '1-8', 'Story Only'),
  _stage('main_01-09', '1-9', 'Mapless', levelId: 'Obt/Main/level_b'),
  _stage('main_01-10', '1-10', 'Broken', levelId: 'Obt/Main/level_c'),
  _stage('main_01-11', '1-11', 'Boundless', levelId: 'Obt/Main/level_d'),
  _stage('main_01-12', '1-12', 'Tight', levelId: 'Obt/Main/level_e'),
];

/// The levels of [simStages], without a file, an isolate or a network.
class FakeSimStageService implements StageService {
  FakeSimStageService([List<StageSummary>? stages])
      : stages = stages ?? simStages;

  final List<StageSummary> stages;
  final battle = simStageDetail('level_main_01-07.json');
  int brokenLoads = 0;

  StageDetail _withLimit(int limit) => StageDetail(
        stageId: 'limited',
        map: battle.map,
        lanes: battle.lanes,
        paths: battle.paths,
        spawns: battle.spawns,
        enemies: battle.enemies,
        options: StageOptions(
          characterLimit: limit,
          maxLifePoint: 1,
          initialCost: 1,
          maxCost: 1,
          costIncreaseTime: 1,
        ),
      );
  late final _boundless = _withLimit(0);
  late final _tight = _withLimit(1);

  @override
  Future<List<StageSummary>> listStages(RegionCode region) async => stages;

  @override
  Future<StageDetail> stageDetail(RegionCode region, String stageId) async {
    switch (stageId) {
      case 'main_01-07':
        return battle;
      case 'main_01-10':
        brokenLoads++;
        throw const NetworkFailure('level server down');
      case 'main_01-11':
        return _boundless;
      case 'main_01-12':
        return _tight;
      default:
        throw const MissingLevelFailure('no level');
    }
  }

  @override
  Future<Map<String, String>> termNames(RegionCode region) async => const {};

  @override
  Future<StageDetail> levelDetail(RegionCode region, LevelRef ref) =>
      throw UnimplementedError();
}

/// A level index with every level of [simStages] but the mapless one.
FakePackService simPacks() => FakePackService()
  ..put(
    RegionCode.kr,
    levelIndexPack,
    LevelIndexShard.fromJson({
      'levels': {
        for (final id in ['a', 'c', 'd', 'e'])
          'obt/main/level_$id': <String, Object?>{},
      },
    }),
    shard: 'obt_main',
  );

class SimHarness {
  SimHarness({required this.userData, required this.stages});

  final UserDataService userData;
  final FakeSimStageService stages;

  Future<Map<String, Object?>?> get stored => userData.readToolState('sim');

  /// The names of the saved layouts, as stored.
  Future<List<String>> get savedNames async => [
        for (final layout
            in simLayoutsFromJson(await userData.readToolState('sim_layouts')))
          layout.name,
      ];
}

/// Opens the simulator at [location] with the twenty-two operators of
/// `sim_test_support.dart`. [state] is what is stored of the tool, [layouts]
/// are the saved layouts, and [unreleased] says which operators the region
/// lacks, with the region their data is from.
Future<SimHarness> pumpSim(
  WidgetTester tester, {
  String? location,
  Size size = simPhone,
  Map<String, Object?>? state,
  AccountProfile? account,
  FakePackService? packs,
  List<SimSavedLayout> layouts = const [],
  List<StageSummary>? stageList,
  UserDataService? userData,
  List<NexusTool> otherTools = const [],
  Map<String, String> unreleased = const {},
}) async {
  final cache = MemoryRegionCacheRepository();
  final snapshot = RegionSnapshot(
    schemaVersionValue: RegionSnapshot.schemaVersion,
    region: RegionCode.kr,
    sourceRevision: 'etag',
    sourceVersion: const DataVersion(versionControl: '68.2.0'),
    fetchedAt: DateTime.utc(2026, 11, 3),
    operators: [
      for (final operator in simOperators().values)
        if (unreleased[operator.id] case final source?)
          OperatorDetail.fromJson(
            {...operator.toJson(), 'unreleasedSource': source},
          )
        else
          operator,
    ],
    stages: simStages,
  );
  await cache.writeSnapshot(snapshot);
  // What the operator picker lists.
  await cache.writeSummary(NormalizedRegion.fromSnapshot(snapshot).summary);
  final harness = SimHarness(
    userData: userData ?? UserDataService(HomeMemoryUserDataRepository()),
    stages: FakeSimStageService(stageList ?? simStages),
  );
  if (layouts.isNotEmpty) {
    await harness.userData
        .writeToolState('sim_layouts', simLayoutsToJson(layouts));
  }
  if (state != null) {
    await harness.userData.writeToolState('sim', state);
  }
  await pumpTool(
    tester,
    tool: simTool,
    otherTools: otherTools,
    location: location,
    size: size,
    overrides: [
      regionCacheRepositoryProvider.overrideWithValue(cache),
      operatorServiceProvider.overrideWithValue(CachedOperatorService(cache)),
      stageServiceProvider.overrideWithValue(harness.stages),
      userDataServiceProvider.overrideWithValue(harness.userData),
      blobStoreProvider.overrideWithValue(MemoryBlobStore()),
      packServiceProvider.overrideWithValue(packs ?? simPacks()),
      accountProfileProvider.overrideWith((ref) async => account),
      simClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 27)),
    ],
  );
  return harness;
}

/// The stored state of a squad.
Map<String, Object?> simState(List<String> members, {String? support}) => {
      'squad': {
        'members': [
          for (final id in members) {'id': id},
        ],
        if (support != null) 'support': {'id': support},
      },
    };

StagePlayer simPlayer(WidgetTester tester) =>
    tester.widget<StagePlayer>(find.byType(StagePlayer));

/// The simulator's layer of the map as it is drawn now.
SimOverlay simOverlay(WidgetTester tester) =>
    simPlayer(tester).overlays.single as SimOverlay;

/// Who stands on the map, as (id, row, column, facing).
List<(String, int, int, String)> simUnitsOnMap(WidgetTester tester) => [
      for (final unit in simOverlay(tester).units)
        (unit.unitId, unit.tile.row, unit.tile.col, unit.facing.name),
    ];

/// Collects what a page copies; with [fails] the clipboard refuses.
List<String> mockSimClipboard(WidgetTester tester, {bool fails = false}) {
  final copied = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') {
      if (fails) {
        throw PlatformException(code: 'denied');
      }
      copied.add((call.arguments as Map)['text'] as String);
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return copied;
}

Offset simTile(WidgetTester tester, int row, int col) {
  final player = simPlayer(tester);
  final box = tester.renderObject<RenderBox>(find.byKey(player.mapKey!));
  final geometry = StageMapGeometry.fit(player.detail.map, box.size);
  return box.localToGlobal(geometry.centre(row.toDouble(), col.toDouble()));
}

Future<void> tapSimTile(WidgetTester tester, int row, int col) async {
  await tester.tapAt(simTile(tester, row, col));
  await tester.pumpAndSettle();
}

Finder simMember(String id) => find.byKey(ValueKey('sim-member-$id'));

Future<void> tapSim(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

String simStatus(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('sim-status'))).data!;
