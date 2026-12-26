import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/item.dart';
import '../../domain/packs/tower.dart';
import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/sss_service.dart';
import '../shared/app_prefs.dart';
import '../shared/region_snapshot_providers.dart';
import 'sss_view.dart';

/// A region's areas, cards and seasons. Reloads after a sync, which may have
/// seen a newer pack. Invalidate the region's entry to try a failed load
/// again.
final sssPackProvider =
    FutureProvider.family<TowerData, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  return ref.watch(sssServiceProvider).load(region);
});

/// [sssPackProvider] of the selected region. A provider that reloaded with
/// the region would keep the region before as its value while the new one
/// loads, and for good when it cannot be loaded.
final sssDataProvider = Provider<AsyncValue<TowerData>>((ref) {
  return ref.watch(sssPackProvider(ref.watch(regionProvider)));
});

/// The time the pages compare season dates with; a test pins it.
final sssClockProvider = Provider<DateTime Function()>((ref) {
  return DateTime.now;
});

/// What the pages look up in the region's snapshot, which may be older than
/// the pack or missing: they then show the pack's own text and no link.
class SssLookup {
  const SssLookup({
    this.items = const {},
    this.stageIds = const {},
    this.zones = const {},
    this.enemyCodes = const {},
  });

  final Map<String, ItemEntry> items;

  /// The stages that have a page.
  final Set<String> stageIds;

  /// The stages of the areas by zone id, which is the area's id.
  final Map<String, List<StageSummary>> zones;

  /// The enemies that have a page, with their archive code if they have one.
  final Map<String, String?> enemyCodes;

  static const empty = SssLookup();
}

/// With the region it was read for: while another one loads, this still has
/// the value of the region before.
final _loadedLookupProvider =
    FutureProvider<(RegionCode, SssLookup)>((ref) async {
  final region = ref.watch(regionProvider);
  final snapshot = await ref.watch(regionSnapshotProvider.future);
  if (snapshot == null) {
    return (region, SssLookup.empty);
  }
  final zones = <String, List<StageSummary>>{};
  final stageIds = <String>{};
  for (final stage in snapshot.stages) {
    if (stage.zoneId.startsWith('tower_')) {
      (zones[stage.zoneId] ??= []).add(stage);
      stageIds.add(stage.stageId);
    }
  }
  return (
    region,
    SssLookup(
      items: {for (final item in snapshot.items) item.itemId: item},
      stageIds: stageIds,
      zones: zones,
      enemyCodes: {
        for (final enemy in snapshot.enemies) enemy.enemyId: enemy.enemyIndex,
      },
    ),
  );
});

/// Empty until the selected region has data.
final sssLookupProvider = Provider<SssLookup>((ref) {
  final loaded = ref.watch(_loadedLookupProvider).valueOrNull;
  return loaded != null && loaded.$1 == ref.watch(regionProvider)
      ? loaded.$2
      : SssLookup.empty;
});

/// [SssView] at the time it is first read; null until the pack is there.
final sssViewProvider = Provider.autoDispose<SssView?>((ref) {
  final data = ref.watch(sssDataProvider).valueOrNull;
  if (data == null) {
    return null;
  }
  final lookup = ref.watch(sssLookupProvider);
  return SssView.of(
    data,
    now: SssService.epochSecondsOf(ref.watch(sssClockProvider)()),
    includeUnreleased: ref.watch(includeUnreleasedProvider),
    zoneIds: lookup.zones.keys.toSet(),
  );
});
