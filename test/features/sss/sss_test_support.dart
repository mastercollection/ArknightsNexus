import 'dart:async';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/tower.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/enemies/enemies_tool.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/sss/sss_providers.dart';
import 'package:arknight_nexus/features/sss/sss_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/normalizers/packs/tower_pack.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/tower/tower_fixture.dart';
import '../../support/tool_test_support.dart';

const sssTestI18n = NexusI18n(RegionCode.kr);

const sssPhone = Size(390, 844);
const sssDesktop = Size(1440, 900);

/// Ten days and an hour before season 11 of the fixture ends.
const sssTestNow = 1802718000 - 10 * 86400 - 3600;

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

/// A stage of the retired area `tower_n_01`.
StageSummary _stage(int number) {
  return StageSummary(
    stageId: 'lt_01_0$number',
    code: 'LT-$number',
    name: number == 1 ? '5호 갱도' : '오로지 이익',
    zoneId: 'tower_n_01',
    stageType: 'CLIMB_TOWER',
    difficulty: 'NORMAL',
    diffGroup: 'NONE',
    apCost: 0,
  );
}

/// What a snapshot knows of the fixture: three items, the stages of
/// `tower_n_09` and of the retired `tower_n_01`, and the boss of the first.
SssLookup sssTestLookup() {
  return SssLookup(
    items: {
      '30054': _item('30054', '아케톤 팩'),
      '4001': _item('4001', '용문폐'),
      'mod_update_token_1': _item('mod_update_token_1', '데이터 메모리'),
    },
    stageIds: const {'lt_01_01', 'lt_01_02', 'lt_09_01', 'lt_09_01_ex'},
    zones: {
      'tower_n_01': [_stage(1), _stage(2)],
      'tower_n_09': const [],
    },
    enemyCodes: const {'enemy_6015_ictruck': 'DL15'},
  );
}

/// A [FakePackService] whose loads of [region] wait for [gate].
class GatedPackService extends FakePackService {
  GatedPackService(this.region);

  final RegionCode region;
  final gate = Completer<void>();

  @override
  Future<T> load<T>(
    RegionCode region,
    PackSpec<T> spec, {
    String shard = '',
  }) async {
    if (region == this.region) {
      await gate.future;
    }
    return super.load(region, spec, shard: shard);
  }
}

/// The container of the pumped app.
ProviderContainer sssContainer(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(RdToolPage)));

/// Opens the tool at [location] (the season when null) with the fixture
/// pack, the pinned clock and [lookup].
Future<void> pumpSss(
  WidgetTester tester, {
  String? location,
  Size size = sssDesktop,
  FakePackService? packs,
  TowerData? data,
  SssLookup? lookup,
  int nowSeconds = sssTestNow,
  bool includeUnreleased = true,
  bool withEnemies = true,
  bool settle = true,
}) {
  return pumpTool(
    tester,
    tool: sssTool,
    location: location,
    size: size,
    settle: settle,
    otherTools: [if (withEnemies) enemiesTool],
    overrides: [
      packServiceProvider.overrideWithValue(
        packs ??
            (FakePackService()
              ..put(RegionCode.kr, towerPack, data ?? towerFixtureData())),
      ),
      sssLookupProvider.overrideWithValue(lookup ?? sssTestLookup()),
      sssClockProvider.overrideWithValue(
        () => DateTime.fromMillisecondsSinceEpoch(nowSeconds * 1000),
      ),
      if (!includeUnreleased)
        includeUnreleasedProvider.overrideWithValue(false),
    ],
  );
}

/// Brings [finder] on screen and taps it.
Future<void> tapSss(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> openSssTab(WidgetTester tester, String tab) =>
    tapSss(tester, find.byKey(ValueKey('sss-segment-$tab')));
