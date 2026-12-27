import 'dart:convert';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:arknight_nexus/features/events/events_tool.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/normalizers/packs/events_pack.dart';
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

/// Both packs of the fixture for KR.
FakePackService eventsFakePacks({
  EventsData? events,
  EventMissionsData? missions,
}) {
  return FakePackService()
    ..put(RegionCode.kr, eventsPack, events ?? eventsFixtureData())
    ..put(
      RegionCode.kr,
      eventsMissionsPack,
      missions ?? eventMissionsFixtureData(),
    );
}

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
/// fixture packs, the pinned clock and [lookup].
Future<void> pumpEvents(
  WidgetTester tester, {
  String? location,
  Size size = eventsDesktop,
  FakePackService? packs,
  EventsLookup? lookup,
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
    overrides: [
      packServiceProvider.overrideWithValue(packs ?? eventsFakePacks()),
      eventsLookupOfProvider.overrideWith((ref, _) async => shown),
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
