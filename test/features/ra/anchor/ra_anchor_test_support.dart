import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/enemies/enemy_providers.dart';
import 'package:arknight_nexus/features/ra/anchor/ra_anchor_season.dart';
import 'package:arknight_nexus/features/ra/ra_season.dart';
import 'package:arknight_nexus/features/ra/ra_tool.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/level_index_service.dart';
import 'package:arknight_nexus/services/stage_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../../support/fixtures/packs/ra_anchor/ra_anchor_fixture.dart';
import '../../../support/tool_test_support.dart';

const raAnchorSizes = [
  ('a phone', Size(390, 844)),
  ('a desktop', Size(1440, 900)),
];

const _kr = NexusI18n(RegionCode.kr);

/// A string of the KR interface.
String t(String key, [Map<String, Object?> params = const {}]) =>
    _kr.t(key, params);

Finder byKey(String key) => find.byKey(ValueKey(key));

/// Opens [location] with the season's fixture published for [region]. Only
/// this season is on, whatever the others are.
Future<void> pumpAnchor(
  WidgetTester tester,
  String location, {
  Size size = const Size(1440, 900),
  RegionCode region = RegionCode.kr,
  FakePackService? packs,
  StageService? stages,
}) async {
  // A test may open one page after another; each is an app of its own.
  await tester.pumpWidget(const SizedBox.shrink());
  const seasons = <RaSeason>[raAnchorSeason];
  final served = packs ?? raAnchorFixturePacks(region: region);
  await pumpTool(
    tester,
    tool: NexusTool(
      id: raTool.id,
      slug: raTool.slug,
      group: raTool.group,
      icon: raTool.icon,
      available: true,
      routes: (page) => raRoutesOf(seasons, page),
    ),
    location: location,
    size: size,
    overrides: [
      raSeasonsProvider.overrideWithValue(seasons),
      regionProvider.overrideWith((ref) => region),
      packServiceProvider.overrideWithValue(served),
      // The app's own one also writes to the device.
      levelIndexServiceProvider.overrideWithValue(LevelIndexService(served)),
      enemyCodexOfProvider.overrideWith((ref, region) async => null),
      if (stages != null) stageServiceProvider.overrideWithValue(stages),
    ],
  );
}

/// Brings [finder] into the page's own list and taps it.
Future<void> scrollAndTap(WidgetTester tester, Finder finder) async {
  await scrollTo(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The innermost page's vertical list, scrolled until [finder] is in it.
Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find
        .byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              axisDirectionToAxis(widget.axisDirection) == Axis.vertical,
        )
        .last,
  );
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}
