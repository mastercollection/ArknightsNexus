import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data_sources/region_code.dart';
import '../../domain/operator.dart';
import '../../domain/packs/events.dart';
import '../../domain/packs/skins.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';
import '../skins/skins_providers.dart';
import 'events_providers.dart';

/// The longest event whose period says something about what came out with it:
/// our own limit. The modes on trial that stay for a season or longer would
/// list a good part of all modules and outfits.
const eventReleaseMaxDays = 120;

const _daySeconds = 24 * 60 * 60;

/// Whether [event]'s page lists what came out in its period: an event with
/// stages that is no rerun and lasts [eventReleaseMaxDays] at most.
bool eventListsReleases(EventEntry event) =>
    event.hasStages &&
    !event.isRerun &&
    event.endTime - event.startTime <= eventReleaseMaxDays * _daySeconds;

/// A module with a release date in the region.
class ReleasedModule {
  const ReleasedModule({
    required this.operatorId,
    required this.module,
    required this.releasedAt,
  });

  final String operatorId;
  final OperatorModule module;

  /// Epoch seconds.
  final int releasedAt;
}

/// The modules of [operators] that came out in their region.
///
/// Without those of an operator the region does not have yet, whose dates
/// are those of the region ahead, and without the badge every operator
/// starts with (`original`), which the table dates as well but which is no
/// module.
List<ReleasedModule> releasedModulesOf(Iterable<OperatorDetail> operators) => [
      for (final operator in operators)
        if (operator.unreleasedSource == null)
          for (final module in operator.modules)
            if (module.releaseTime case final releasedAt?
                when module.typeIcon.trim().toLowerCase() != 'original')
              ReleasedModule(
                operatorId: operator.id,
                module: module,
                releasedAt: releasedAt,
              ),
    ];

/// What came out for one operator in an event's period.
class EventReleaseGroup {
  EventReleaseGroup(this.operatorId);

  final String operatorId;

  /// Oldest first, like [outfits].
  final List<ReleasedModule> modules = [];
  final List<Outfit> outfits = [];

  int get _firstAt => [
        for (final module in modules) module.releasedAt,
        for (final outfit in outfits) outfit.releasedAt,
      ].reduce((a, b) => a < b ? a : b);
}

/// The [modules] and [outfits] that came out from the start to the end of
/// [event], by operator, the earliest first. Empty for an event that
/// [eventListsReleases] leaves out.
///
/// A comparison of dates and nothing more: no table says what belongs to an
/// event. An unreleased outfit is left out, its date is that of the region
/// ahead.
List<EventReleaseGroup> eventReleases(
  EventEntry event, {
  Iterable<ReleasedModule> modules = const [],
  Iterable<Outfit> outfits = const [],
}) {
  if (!eventListsReleases(event)) {
    return const [];
  }
  final groups = <String, EventReleaseGroup>{};
  EventReleaseGroup groupOf(String operatorId) =>
      groups[operatorId] ??= EventReleaseGroup(operatorId);
  for (final module in modules) {
    if (event.isOpenAt(module.releasedAt)) {
      groupOf(module.operatorId).modules.add(module);
    }
  }
  for (final outfit in outfits) {
    if (!outfit.isUnreleased && event.isOpenAt(outfit.releasedAt)) {
      groupOf(outfit.operatorId).outfits.add(outfit);
    }
  }
  for (final group in groups.values) {
    group.modules.sort((a, b) => a.releasedAt.compareTo(b.releasedAt));
    group.outfits.sort((a, b) => a.releasedAt.compareTo(b.releasedAt));
  }
  final sorted = groups.values.indexed.toList()
    ..sort((a, b) {
      final byDate = a.$2._firstAt.compareTo(b.$2._firstAt);
      return byDate != 0 ? byDate : a.$1.compareTo(b.$1);
    });
  return [for (final (_, group) in sorted) group];
}

/// [releasedModulesOf] the region's snapshot; empty while the region has no
/// data or its snapshot carries no release dates.
final releasedModulesOfProvider =
    FutureProvider.family<List<ReleasedModule>, RegionCode>(
        (ref, region) async {
  final snapshot = await ref.watch(regionSnapshotOfProvider(region).future);
  return releasedModulesOf(snapshot?.operators ?? const []);
});

/// [releasedModulesOfProvider] of the selected region.
final releasedModulesProvider = ofSelectedRegion(releasedModulesOfProvider);

/// What an event's page has of the releases in its period. The modules come
/// with the snapshot and the outfits from their own pack, so one can be
/// there without the other.
class EventReleases {
  const EventReleases({
    this.groups = const [],
    this.isLoading = false,
    this.outfitsError,
  });

  final List<EventReleaseGroup> groups;

  /// Whether [groups] is not known yet.
  final bool isLoading;

  /// Why the outfits are missing in [groups].
  final Object? outfitsError;

  static const none = EventReleases();

  /// Whether the page leaves the section out.
  bool get isEmpty => groups.isEmpty && !isLoading && outfitsError == null;
}

/// The releases in the period of one event of the selected region.
final eventReleasesProvider =
    Provider.autoDispose.family<EventReleases, String>((ref, eventId) {
  final event = ref.watch(eventsDataProvider).valueOrNull?.event(eventId);
  // The outfits are not loaded for a page that does not list them.
  if (event == null || !eventListsReleases(event)) {
    return EventReleases.none;
  }
  final modules = ref.watch(releasedModulesProvider).orLoading;
  final skins = ref.watch(skinsDataProvider).orLoading;
  if (modules.isLoading && !modules.hasValue ||
      skins.isLoading && !skins.hasValue) {
    return const EventReleases(isLoading: true);
  }
  return EventReleases(
    groups: eventReleases(
      event,
      modules: modules.valueOrNull ?? const [],
      outfits: skins.valueOrNull?.outfits ?? const [],
    ),
    outfitsError: skins.hasValue ? null : skins.error,
  );
});
