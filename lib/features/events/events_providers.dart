import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/item.dart';
import '../../domain/packs/events.dart';
import '../../services/event_service.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';

/// The selected region's events. Reloads with the region and after a sync,
/// which may have seen a newer pack.
final eventsDataOfProvider =
    FutureProvider.family<EventsData, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  final service = ref.watch(eventServiceProvider);
  return retriedOnReturn(ref, region, () => service.load(region));
});

/// [eventsDataOfProvider] of the selected region.
final eventsDataProvider = ofSelectedRegion(eventsDataOfProvider);

/// The missions of the selected region's events; only read by an event's
/// page.
final eventMissionsOfProvider =
    FutureProvider.family<EventMissionsData, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  final service = ref.watch(eventServiceProvider);
  return retriedOnReturn(ref, region, () => service.loadMissions(region));
});

/// [eventMissionsOfProvider] of the selected region.
final eventMissionsProvider = ofSelectedRegion(eventMissionsOfProvider);

/// The time the pages compare event dates with; a test pins it.
final eventsClockProvider = Provider<DateTime Function()>((ref) {
  return DateTime.now;
});

/// An operator as the event pages show one.
typedef EventOperatorInfo = ({String name, String? unreleasedSource});

/// What the event pages look up in the region's snapshot: the pack names
/// items, operators and stages by id.
///
/// The snapshot may be older than the pack or missing, so every lookup can
/// come back empty: the pages then show the pack's own text and no link.
class EventsLookup {
  const EventsLookup({
    this.items = const {},
    this.operators = const {},
    this.stageIds = const {},
    this.stageCosts = const {},
  });

  final Map<String, ItemEntry> items;
  final Map<String, EventOperatorInfo> operators;

  /// The stages that have a page.
  final Set<String> stageIds;

  /// The sanity cost of every stage in the stage table, by stage id: that of
  /// the event's run. 0 or less for one that is not paid with sanity.
  final Map<String, int> stageCosts;

  static const empty = EventsLookup();
}

/// Empty until the region has data.
final eventsLookupOfProvider =
    FutureProvider.family<EventsLookup, RegionCode>((ref, region) async {
  final snapshot = await ref.watch(regionSnapshotOfProvider(region).future);
  if (snapshot == null) {
    return EventsLookup.empty;
  }
  return EventsLookup(
    items: {for (final item in snapshot.items) item.itemId: item},
    operators: {
      for (final operator in snapshot.operators)
        operator.id: (
          name: operator.name,
          unreleasedSource: operator.unreleasedSource,
        ),
    },
    stageIds: {for (final stage in snapshot.stages) stage.stageId},
    stageCosts: {
      for (final stage in snapshot.stages) stage.stageId: stage.apCost,
    },
  );
});

/// [eventsLookupOfProvider] of the selected region.
final eventsLookupProvider = ofSelectedRegion(eventsLookupOfProvider);
