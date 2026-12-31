import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/enemies/enemies_tool.dart';
import 'package:arknight_nexus/features/ra/ra_tool.dart';
import 'package:arknight_nexus/features/ra/sand/ra_sand_providers.dart';
import 'package:arknight_nexus/features/ra/sand/ra_sand_search.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/stage_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../../support/fixtures/packs/ra_sand/ra_sand_fixture.dart';
import '../../../support/tool_test_support.dart';

String raSandT(String key, [Map<String, Object?> params = const {}]) =>
    const NexusI18n(RegionCode.kr).t(key, params);

Finder raSandKey(String key) => find.byKey(ValueKey(key));

const raSandSizes = [
  ('a phone', Size(390, 844)),
  ('a desktop', Size(1440, 900)),
];

const raSandTestNames = RaSandNames(
  enemies: {
    'enemy_7004_xbdeer': '레포리비스트 숏혼',
    'enemy_7006_xbcrab': '크랙핀서',
    'enemy_7009_mtmoun': "'이모탈'",
    'enemy_1270_nhstlk_2': '광기의 롯체이서',
    'enemy_1305_mhslim': '작열 원석충',
    'enemy_7501_rmhslm': '작열 원석충 (경주용)',
  },
  traps: {'trap_409_xbwood': '잡목림', 'trap_412_redtower': '붉은 탑'},
  items: {'4001': (name: '용문폐', iconId: 'GOLD')},
);

/// Opens [location] of the season with the fixture packs.
Future<void> pumpRaSand(
  WidgetTester tester,
  String location, {
  Size size = const Size(1440, 900),
  FakePackService? packs,
  StageService? stages,
  List<Override> overrides = const [],
  bool settle = true,
}) =>
    pumpTool(
      tester,
      tool: raTool,
      otherTools: [enemiesTool],
      location: location,
      size: size,
      settle: settle,
      overrides: [
        packServiceProvider.overrideWithValue(packs ?? raSandFixturePacks()),
        if (stages != null) stageServiceProvider.overrideWithValue(stages),
        raSandNamesOfProvider.overrideWith((ref, region) => raSandTestNames),
        ...overrides,
      ],
    );
