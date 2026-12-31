import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/domain/packs/skins.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:arknight_nexus/features/events/events_tool.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/repositories/blob_store.dart';
import 'package:arknight_nexus/services/normalizers/packs/events_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/level_index_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/skins_pack.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/events/events_fixture.dart';
import '../../support/tool_test_support.dart';

const eventsTestI18n = NexusI18n(RegionCode.kr);

const eventsPhone = Size(390, 844);
const eventsDesktop = Size(1440, 900);

/// A day into the newest event of the fixture, the sign-in `act4signvs`:
/// it is the only one running, and every other event is over with its
/// rewards.
const eventsTestNowSeconds = 1795500000;

DateTime eventsTestNow() =>
    DateTime.fromMillisecondsSinceEpoch(eventsTestNowSeconds * 1000);

/// Both packs of the fixture for KR, and an outfit pack with [outfits]. The
/// level index only with [levels].
FakePackService eventsFakePacks({
  EventsData? events,
  EventMissionsData? missions,
  List<Outfit> outfits = const [],
  LevelIndexShard? levels,
}) {
  return FakePackService()
    ..put(RegionCode.kr, eventsPack, events ?? eventsFixtureData())
    ..put(
      RegionCode.kr,
      eventsMissionsPack,
      missions ?? eventMissionsFixtureData(),
    )
    ..put(RegionCode.kr, skinsPack, SkinsData(outfits: outfits))
    ..putLevels(levels);
}

extension EventsFakePacks on FakePackService {
  /// The levels of every event are in one shard.
  void putLevels(LevelIndexShard? levels) {
    if (levels != null) {
      put(RegionCode.kr, levelIndexPack, levels, shard: 'activities');
    }
  }
}

/// The stages of `act46side` that the events fixture has, with their levels
/// in the level index and the enemies those name: cut from the KR data of
/// 2026-12 (`fixtures/roster_kr.json`).
class EventsRosterFixture {
  const EventsRosterFixture({
    required this.stages,
    required this.levels,
    required this.enemies,
  });

  factory EventsRosterFixture.load() {
    final json = jsonDecode(
      File('test/features/events/fixtures/roster_kr.json').readAsStringSync(),
    ) as Map<String, Object?>;
    List<Map<String, Object?>> rows(String key) =>
        (json[key]! as List).cast<Map<String, Object?>>();
    return EventsRosterFixture(
      stages: [for (final row in rows('stages')) StageSummary.fromJson(row)],
      levels: LevelIndexShard.fromJson({'levels': json['levels']}),
      enemies: [
        for (final row in rows('enemies'))
          // Their stats are not read.
          EnemyEntry.fromJson({...row, 'levels': const <String, Object?>{}}),
      ],
    );
  }

  final List<StageSummary> stages;
  final LevelIndexShard levels;
  final List<EnemyEntry> enemies;
}

RegionSnapshot eventsTestSnapshot({
  List<StageSummary> stages = const [],
  List<EnemyEntry> enemies = const [],
  List<OperatorDetail> operators = const [],
}) =>
    RegionSnapshot(
      schemaVersionValue: RegionSnapshot.schemaVersion,
      region: RegionCode.kr,
      sourceRevision: 'test',
      sourceVersion: const DataVersion(versionControl: '1.0.0'),
      fetchedAt: DateTime.utc(2026),
      stages: stages,
      enemies: enemies,
      operators: operators,
    );

/// An operator with nothing but [modules].
OperatorDetail eventsTestOperator(
  String id,
  String name, {
  List<OperatorModule> modules = const [],
  String? unreleasedSource,
}) =>
    OperatorDetail(
      id: id,
      name: name,
      codename: '',
      rarity: 6,
      profession: 'CASTER',
      branch: '',
      thumbnailHue: 0,
      quote: '',
      archetypeDescription: '',
      unreleasedSource: unreleasedSource,
      modules: modules,
    );

OperatorModule eventsTestModule(
  String id,
  String name, {
  required String typeIcon,
  int? releaseTime,
}) =>
    OperatorModule(
      uniEquipId: id,
      uniEquipName: name,
      uniEquipIcon: id,
      typeIcon: typeIcon,
      unlockEvolvePhase: 'PHASE_2',
      charId: '',
      unlockLevel: 60,
      isSpecialEquip: false,
      releaseTime: releaseTime,
    );

Outfit eventsTestOutfit(
  String id,
  String name, {
  required int releasedAt,
  String? unreleasedSource,
}) =>
    Outfit(
      id: id,
      operatorId: id.split('@').first,
      name: name,
      brandId: 'epoque',
      series: '',
      releasedAt: releasedAt,
      unreleasedSource: unreleasedSource,
    );

/// The placeholder the tables give a mode without an end (2099-09).
const eventsNoEnd = 4092580799;

/// The fixture with the entry [id], released or upcoming, changed by [change]
/// in the pack's own JSON.
EventsData eventsFixtureWith(
  String id,
  void Function(Map<String, Object?> entry) change,
) {
  final json = jsonDecode(jsonEncode(eventsPack.encode(eventsFixtureData())))
      as Map<String, Object?>;
  final entries = [
    ...(json['events']! as List).cast<Map<String, Object?>>(),
    ...(json['upcoming']! as List).cast<Map<String, Object?>>(),
  ];
  change(entries.singleWhere((entry) => entry['id'] == id));
  return eventsPack.decode(json);
}

/// The fixture with the sanity costs of permanent records.
EventsData eventsFixtureWithCosts(Map<String, int> recordCosts) =>
    eventsPack.decode({
      ...eventsPack.encode(eventsFixtureData()),
      'recordCosts': recordCosts,
    });

ItemEntry _item(String id, String name) {
  return ItemEntry(
    itemId: id,
    name: name,
    description: '',
    rarity: 'TIER_3',
    iconId: id,
    sortId: 0,
    usage: '',
    obtainApproach: '',
    classifyType: 'MATERIAL',
    itemType: 'MATERIAL',
  );
}

/// What a snapshot knows of the fixture: one material, the currency and
/// the operators of `act46side`, the CN operator of the upcoming event, and
/// the pages of two stages.
EventsLookup eventsTestLookup() {
  return EventsLookup(
    items: {
      '30023': _item('30023', '당 팩'),
      'act46side_token_detector': _item(
        'act46side_token_detector',
        '설원용 다목적 탐지기',
      ),
    },
    operators: const {
      'char_1047_halo2': (name: '아스트젠 더 라이트체이서', unreleasedSource: null),
      'char_4236_tmslot': (name: '时隙', unreleasedSource: 'cn'),
    },
    stageIds: const {'act46side_07', 'act46side_ex01'},
  );
}

/// Opens the events tool at [location] (the list when null) with the
/// fixture packs, the pinned clock and [lookup]. Without a [snapshot] the
/// region has no data but [lookup].
Future<void> pumpEvents(
  WidgetTester tester, {
  String? location,
  Size size = eventsDesktop,
  FakePackService? packs,
  EventsLookup? lookup,
  RegionSnapshot? snapshot,
  List<NexusTool> otherTools = const [],
  RegionCode region = RegionCode.kr,
  int nowSeconds = eventsTestNowSeconds,
  bool includeUnreleased = true,
  bool settle = true,
}) {
  final shown = lookup ?? eventsTestLookup();
  return pumpTool(
    tester,
    tool: eventsTool,
    location: location,
    size: size,
    settle: settle,
    otherTools: otherTools,
    overrides: [
      packServiceProvider.overrideWithValue(packs ?? eventsFakePacks()),
      blobStoreProvider.overrideWithValue(MemoryBlobStore()),
      eventsLookupOfProvider.overrideWith((ref, _) async => shown),
      if (snapshot != null)
        regionSnapshotOfProvider.overrideWith((ref, _) async => snapshot),
      eventsClockProvider.overrideWithValue(
        () => DateTime.fromMillisecondsSinceEpoch(nowSeconds * 1000),
      ),
      if (!includeUnreleased)
        includeUnreleasedProvider.overrideWithValue(false),
      if (region != RegionCode.kr) regionProvider.overrideWith((ref) => region),
    ],
  );
}

/// The page on top: unlike `toolLocation`, this sees a page that was pushed
/// over the one the address names.
String eventsTopLocation(WidgetTester tester) =>
    toolRouter(tester).routerDelegate.currentConfiguration.last.matchedLocation;
