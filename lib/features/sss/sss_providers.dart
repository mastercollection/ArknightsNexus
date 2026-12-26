import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/packs/tower.dart';
import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/sss_service.dart';
import '../shared/app_prefs.dart';
import '../shared/region_snapshot_providers.dart';
import 'sss_view.dart';

/// The selected region's areas, cards and seasons. Reloads with the region
/// and after a sync, which may have seen a newer pack.
final sssDataProvider = FutureProvider<TowerData>((ref) {
  final region = ref.watch(regionProvider);
  ref.watch(dataRevisionProvider);
  return ref.watch(sssServiceProvider).load(region);
});

/// The time the pages compare season dates with; a test pins it.
final sssClockProvider = Provider<DateTime Function()>((ref) {
  return DateTime.now;
});

/// What the pages look up in the region's snapshot, which may be older than
/// the pack or missing: they then show the pack's own text and no link.
/// Items come from `eventsLookupProvider`.
class SssLookup {
  const SssLookup({
    this.stageIds = const {},
    this.zones = const {},
    this.enemyCodes = const {},
  });

  /// The stages that have a page.
  final Set<String> stageIds;

  /// The stages of the areas by zone id, which is the area's id.
  final Map<String, List<StageSummary>> zones;

  /// The enemies that have a page, with their archive code if they have one.
  final Map<String, String?> enemyCodes;

  static const empty = SssLookup();
}

/// Empty until the region has data.
final sssLookupProvider = FutureProvider<SssLookup>((ref) async {
  final snapshot = await ref.watch(regionSnapshotProvider.future);
  if (snapshot == null) {
    return SssLookup.empty;
  }
  final zones = <String, List<StageSummary>>{};
  final stageIds = <String>{};
  for (final stage in snapshot.stages) {
    if (stage.zoneId.startsWith('tower_')) {
      (zones[stage.zoneId] ??= []).add(stage);
      stageIds.add(stage.stageId);
    }
  }
  return SssLookup(
    stageIds: stageIds,
    zones: zones,
    enemyCodes: {
      for (final enemy in snapshot.enemies) enemy.enemyId: enemy.enemyIndex,
    },
  );
});

/// [SssView] at the time it is first read; null until the pack is there.
final sssViewProvider = Provider.autoDispose<SssView?>((ref) {
  final data = ref.watch(sssDataProvider).valueOrNull;
  if (data == null) {
    return null;
  }
  final lookup = ref.watch(sssLookupProvider).valueOrNull ?? SssLookup.empty;
  return SssView.of(
    data,
    now: SssService.epochSecondsOf(ref.watch(sssClockProvider)()),
    includeUnreleased: ref.watch(includeUnreleasedProvider),
    zoneIds: lookup.zones.keys.toSet(),
  );
});
