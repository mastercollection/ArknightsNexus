import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:arknight_nexus/features/farm/farm_providers.dart';
import 'package:arknight_nexus/features/plan/plan_shortage.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/services/normalizers/packs/events_pack.dart';
import 'package:arknight_nexus/services/plan_cost_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../support/fake_pack_service.dart';
import 'stage_lists_fixture.dart';

/// What the stage pages read besides the stages themselves: the events pack,
/// the farming data and the plan. Nothing of it is there by default, and
/// nothing reaches the disk or the network.
///
/// [shortage] is what the plan itself lacks. The expanded count, which adds
/// the ingredients of what can be crafted, fails: a badge that shows it
/// would count one need more than once.
List<Override> stagePageFakes({
  EventsData? events,
  FakePackService? packs,
  FarmData? farm,
  PlanShortage shortage = const PlanShortage(),
}) {
  final service = packs ?? FakePackService();
  if (events != null) {
    service.put(RegionCode.kr, eventsPack, events);
  }
  return [
    packServiceProvider.overrideWithValue(service),
    eventsClockProvider.overrideWithValue(() => StageListsFixture.now),
    regionSnapshotOfProvider.overrideWith((ref, _) => null),
    farmDataOfProvider.overrideWith((ref, _) => farm),
    planShortageOfProvider.overrideWith(
      (ref, key) => key.$2 == PlanShortageMode.planned
          ? shortage
          : throw StateError('no page of the stages shows this count'),
    ),
  ];
}
