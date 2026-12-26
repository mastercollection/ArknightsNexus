import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/item.dart';
import '../../domain/packs/events.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/event_service.dart';
import '../shared/region_snapshot_providers.dart';

/// The selected region's events. Reloads with the region and after a sync,
/// which may have seen a newer pack.
final eventsDataProvider = FutureProvider<EventsData>((ref) {
  final region = ref.watch(regionProvider);
  ref.watch(dataRevisionProvider);
  return ref.watch(eventServiceProvider).load(region);
});

/// The missions of the selected region's events; only read by an event's
/// page.
final eventMissionsProvider = FutureProvider<EventMissionsData>((ref) {
  final region = ref.watch(regionProvider);
  ref.watch(dataRevisionProvider);
  return ref.watch(eventServiceProvider).loadMissions(region);
});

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
  });

  final Map<String, ItemEntry> items;
  final Map<String, EventOperatorInfo> operators;

  /// The stages that have a page.
  final Set<String> stageIds;

  static const empty = EventsLookup();
}

/// Empty until the region has data.
final eventsLookupProvider = FutureProvider<EventsLookup>((ref) async {
  final snapshot = await ref.watch(regionSnapshotProvider.future);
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
  );
});
