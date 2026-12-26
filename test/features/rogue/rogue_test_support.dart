import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/rogue/rogue_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/stage_service.dart';
import 'package:flutter/widgets.dart';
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
  bool settle = true,
}) {
  return pumpTool(
    tester,
    tool: rogueTool,
    location: location,
    size: size,
    settle: settle,
    overrides: [
      packServiceProvider.overrideWithValue(packs ?? rogueFixturePacks()),
      if (stages != null) stageServiceProvider.overrideWithValue(stages),
    ],
  );
}
