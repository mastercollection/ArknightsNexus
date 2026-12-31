import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/packs/preview.dart';
import '../../domain/penguin_matrix.dart';
import '../../services/farming_service.dart';
import '../../services/item_service.dart';
import '../../services/plan_cost_service.dart';
import '../events/events_providers.dart';
import '../shared/app_prefs.dart';
import '../shared/preview_content.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';
import 'farm_event_plan.dart';

/// The clock behind "open today" and which drop periods run now. Read when
/// [farmDataProvider] is built, which happens again whenever what it shows
/// runs out ([FarmData.validUntil]).
final farmClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// How long after a failed download, or after the service handed out a copy
/// past its age because the download failed, the matrix is asked for again
/// while a farming page is open.
const farmMatrixRetry = Duration(minutes: 15);

/// What the farming pages show: the region's materials with their sources.
class FarmData {
  const FarmData({
    required this.table,
    required this.validUntil,
    this.matrixError,
  });

  final FarmingTable table;

  /// From when on this is out of date: the table reads differently
  /// ([FarmingTable.nextChange]: a new game day, a drop period that starts
  /// or ends), or the matrix is due for its next download.
  final DateTime validUntil;

  /// Why [FarmingTable.matrix] is missing; null when it is there.
  final Object? matrixError;
}

/// When a matrix read at [now] is asked for again: at the end of its
/// [farmMatrixMaxAge], or after [farmMatrixRetry] when there is none or it
/// already is past that age (the service then tried to download and failed).
DateTime _matrixDue(PenguinMatrix? matrix, DateTime now) {
  final retry = now.add(farmMatrixRetry);
  if (matrix == null) {
    return retry;
  }
  final expiry = matrix.fetchedAt.add(farmMatrixMaxAge);
  if (!expiry.isAfter(now)) {
    return retry;
  }
  // A copy dated in the future (the clock was set back) is not kept longer
  // than one age.
  final latest = now.add(farmMatrixMaxAge);
  return expiry.isAfter(latest) ? latest : expiry;
}

/// The selected region's [FarmingTable]; null when the region has no data.
///
/// The drop matrix is the one of the server the user chose (else the
/// region's). A matrix that cannot be loaded does not fail the provider:
/// supply stages and recipes come from the region's own data, and
/// [FarmData.matrixError] says why the stage ranks are missing.
///
/// Which events run in the region, and what the permanent copies of their
/// stages cost, comes from the `events` pack. The table does not wait for
/// it: it is built again when the pack arrives, and does without it when it
/// cannot be loaded.
///
/// Lives while a page watches it and builds itself again at
/// [FarmData.validUntil], so "open today" follows the server's game day and
/// the matrix is renewed while the page stays open. Every build asks the
/// service, which answers with its session copy until that is too old; a
/// page that opens later starts from the clock's new time.
final farmDataOfProvider = FutureProvider.autoDispose
    .family<FarmData?, RegionCode>((ref, region) async {
  // Everything is watched before the first gap: what a new build has not
  // watched again by then, Riverpod lets go of.
  final snapshotFuture = ref.watch(regionSnapshotOfProvider(region).future);
  // Unreadable preferences fall back to the region's server.
  final prefsRead = ref
      .watch(userPrefsProvider.future)
      .then<void>((_) {}, onError: (Object _) {});
  ref.watch(penguinServerProvider);
  final service = ref.watch(farmingServiceProvider);
  final clock = ref.watch(farmClockProvider);
  final events = ref.watch(
    eventsDataOfProvider(region).select((events) => events.valueOrNull),
  );

  // A page can close, or a watched value change, during a wait below: this
  // build then is over, and must neither ask for a matrix nor set a timer.
  var over = false;
  Timer? timer;
  ref.onDispose(() {
    over = true;
    timer?.cancel();
  });

  final snapshot = await snapshotFuture;
  if (snapshot == null) {
    return null;
  }
  // The stored preference first: asking before it is read would download
  // the region's matrix and then the chosen server's.
  await prefsRead;
  if (over) {
    return null;
  }
  PenguinMatrix? matrix;
  Object? matrixError;
  StackTrace? matrixTrace;
  try {
    matrix = await service.matrix(ref.read(penguinServerProvider));
  } catch (error, stackTrace) {
    matrixError = error;
    matrixTrace = stackTrace;
  }
  if (over) {
    return null;
  }
  if (matrixError != null) {
    // The page says it in the user's words only.
    ref
        .read(appLoggerProvider)
        .warning('farm: no drop matrix', matrixError, matrixTrace);
  }
  final now = clock();
  final table = FarmingTable(
    region: snapshot.region,
    items: snapshot.items,
    stages: snapshot.stages,
    formulas: snapshot.buildingFormulas,
    operators: snapshot.operators,
    reference: snapshot.reference,
    events: events,
    matrix: matrix,
    now: now,
  );
  final matrixDue = _matrixDue(matrix, now);
  final validUntil =
      matrixDue.isBefore(table.nextChange) ? matrixDue : table.nextChange;
  // A second on top: the service must see the matrix as too old by then.
  timer = Timer(
    validUntil.difference(now) + const Duration(seconds: 1),
    ref.invalidateSelf,
  );
  return FarmData(
    table: table,
    validUntil: validUntil,
    matrixError: matrixError,
  );
});

/// [farmDataOfProvider] of the selected region.
final farmDataProvider = ofSelectedRegionAutoDispose(farmDataOfProvider);

/// Builds [farmDataProvider] again when the clock has passed what it holds.
///
/// Its own timer does this while the app runs. A device that slept does not
/// count the time it slept, so a page also asks when the app comes back to
/// the foreground.
void refreshFarmDataIfStale(WidgetRef ref) {
  final data = ref.read(farmDataProvider).valueOrNull;
  if (data == null) {
    return;
  }
  if (!ref.read(farmClockProvider)().isBefore(data.validUntil)) {
    ref.invalidate(farmDataOfProvider);
  }
}

/// What players measured in the events the CN server had, the ones that are
/// over included: the only numbers there are for an event that has not
/// started here. Downloaded (1.6 MB, kept for [farmClosedMatrixMaxAge]) only
/// while the event view is open.
final farmAheadMatrixProvider =
    FutureProvider.autoDispose<PenguinMatrix>((ref) {
  return ref
      .watch(farmingServiceProvider)
      .matrix(PenguinServer.cn, closedZones: true);
});

/// The events of a region worth farming; null when it has no data. Fails
/// when the `events` pack cannot be loaded.
///
/// Follows [farmDataOfProvider], so which events run is looked at again at
/// least at every game day. The CN rates join when they are there: until
/// then, and without them, an event shows the game's own words. So do the
/// pages of the stages a region ahead has, while they are to be shown.
final farmEventPlanOfProvider = FutureProvider.autoDispose
    .family<FarmEventPlan?, RegionCode>((ref, region) async {
  final ahead = ref.watch(
    farmAheadMatrixProvider.select((matrix) => matrix.valueOrNull),
  );
  final stagesAhead = ref.watch(includeUnreleasedProvider)
      ? ref.watch(
          previewShardOfProvider((region, PreviewShard.stages))
              .select((stages) => stages.valueOrNull),
        )
      : null;
  final eventsFuture = ref.watch(eventsDataOfProvider(region).future);
  final farmFuture = ref.watch(farmDataOfProvider(region).future);
  // Together: a failure of one while the other is awaited would go
  // unhandled.
  await Future.wait<void>([eventsFuture, farmFuture]);
  final events = await eventsFuture;
  final farm = await farmFuture;
  if (farm == null) {
    return null;
  }
  return FarmEventPlan(
    events: events,
    table: farm.table,
    ahead: ahead,
    stagesAhead: {
      for (final content
          in stagesAhead?.bySource.values ?? const <PreviewContent>[])
        for (final stage in content.stages)
          if (stage.levelId != null) stage.stageId,
    },
    now: farm.table.now,
  );
});

/// [farmEventPlanOfProvider] of the selected region.
final farmEventPlanProvider =
    ofSelectedRegionAutoDispose(farmEventPlanOfProvider);

/// How much of a material the plan lacks, 0 when it is not short of it. Of a
/// battle record nothing can be said by the piece ([farmShortExp]).
int farmShortOf(PlanShortage? shortage, String itemId) =>
    shortage?.shortOf(itemId).ceil() ?? 0;

/// The EXP the plan lacks when [material] is a battle record, else 0.
int farmShortExp(PlanShortage? shortage, FarmMaterial material) =>
    material.item.expValue > 0 ? (shortage?.exp.shortage ?? 0).ceil() : 0;

/// Whether the plan lacks [material]: that very item, or for a battle
/// record any EXP.
bool farmIsNeeded(PlanShortage? shortage, FarmMaterial material) =>
    farmShortOf(shortage, material.item.itemId) > 0 ||
    farmShortExp(shortage, material) > 0;

/// Whether the switch for needed materials has anything to say: the plan is
/// short of something, or the switch is on and has to be turned off.
bool farmNeededSwitchShown(PlanShortage? shortage, FarmFilters filters) =>
    filters.neededOnly ||
    (shortage != null &&
        (shortage.exp.shortage > 0 ||
            shortage.entries.values.any((entry) => entry.toObtain > 0)));

/// Owned counts by item id (only items the user has), read again whenever a
/// page starts watching: the item pages change them without a revision bump.
final farmOwnedCountsOfProvider = FutureProvider.autoDispose
    .family<Map<String, int>, RegionCode>((ref, region) async {
  ref.watch(dataRevisionProvider);
  final items =
      await ref.watch(itemServiceProvider).listItems(ItemQuery(region: region));
  return {
    for (final item in items)
      if (item.ownedCount > 0) item.itemId: item.ownedCount,
  };
});

/// [farmOwnedCountsOfProvider] of the selected region.
final farmOwnedCountsProvider =
    ofSelectedRegionAutoDispose(farmOwnedCountsOfProvider);

/// How the farming pages narrow and order what they show. Kept for the
/// session, so the page and the sources sheet agree.
class FarmFilters {
  const FarmFilters({
    this.query = '',
    this.kinds = const {},
    this.tiers = const {},
    this.permanentOnly = false,
    this.minSamples = defaultMinSamples,
    this.sort = FarmSort.sanity,
    this.neededOnly = false,
  });

  /// Fewer reported clears than this say little about a drop rate.
  static const defaultMinSamples = 100;

  /// The choices of the minimum sample filter; 0 shows every stage.
  static const sampleSteps = [0, 50, 100, 500, 1000];

  final String query;
  final Set<FarmMaterialKind> kinds;
  final Set<int> tiers;

  /// Hides the stages of running events.
  final bool permanentOnly;
  final int minSamples;
  final FarmSort sort;

  /// Hides the materials the plan has enough of. A switch of the lists
  /// themselves, not of the filter panel.
  final bool neededOnly;

  /// Filters of the panel away from their defaults; the search and the
  /// order are not filters.
  int get activeCount =>
      (kinds.isEmpty ? 0 : 1) +
      (tiers.isEmpty ? 0 : 1) +
      (permanentOnly ? 1 : 0) +
      (minSamples == defaultMinSamples ? 0 : 1);

  /// Whether [material] is listed: its kind, tier and name pass, and with
  /// [neededOnly] the plan's [shortage] has it.
  bool matches(FarmMaterial material, {PlanShortage? shortage}) {
    if (!passesNeeded(material, shortage)) {
      return false;
    }
    if (kinds.isNotEmpty && !kinds.contains(material.kind)) {
      return false;
    }
    if (tiers.isNotEmpty && !tiers.contains(material.tier)) {
      return false;
    }
    return matchesName(material);
  }

  /// Whether [neededOnly] lets [material] through; any passes until the
  /// [shortage] is known.
  bool passesNeeded(FarmMaterial material, PlanShortage? shortage) =>
      !neededOnly || shortage == null || farmIsNeeded(shortage, material);

  /// Whether [query] names [material]; any does while it is empty.
  bool matchesName(FarmMaterial material) {
    final needle = query.trim().toLowerCase();
    return needle.isEmpty ||
        material.item.name.toLowerCase().contains(needle) ||
        material.item.itemId.toLowerCase() == needle;
  }

  /// The stages of [material] that pass, in the chosen order.
  List<FarmStageRow> stagesOf(FarmMaterial material) => material.ranked(
        sort: sort,
        minSamples: minSamples,
        permanentOnly: permanentOnly,
      );

  FarmFilters copyWith({
    String? query,
    Set<FarmMaterialKind>? kinds,
    Set<int>? tiers,
    bool? permanentOnly,
    int? minSamples,
    FarmSort? sort,
    bool? neededOnly,
  }) {
    return FarmFilters(
      query: query ?? this.query,
      kinds: kinds ?? this.kinds,
      tiers: tiers ?? this.tiers,
      permanentOnly: permanentOnly ?? this.permanentOnly,
      minSamples: minSamples ?? this.minSamples,
      sort: sort ?? this.sort,
      neededOnly: neededOnly ?? this.neededOnly,
    );
  }
}

final farmFiltersProvider =
    StateProvider<FarmFilters>((ref) => const FarmFilters());
