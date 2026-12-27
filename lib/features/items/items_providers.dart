import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/concurrency/background.dart';
import '../../data_sources/region_code.dart';
import '../../domain/item.dart';
import '../../domain/operator.dart';
import '../../domain/packs/item_extras.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/item_service.dart';
import '../../services/normalizers/packs/item_extras_pack.dart';
import '../events/events_providers.dart';
import '../shared/app_prefs.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';
import 'item_codex.dart';
import 'item_usage.dart';

/// Every item of the selected region; null while the region has no data.
/// Built once per snapshot.
final itemCodexOfProvider =
    FutureProvider.family<ItemCodex?, RegionCode>((ref, region) async {
  final snapshot = await ref.watch(regionSnapshotOfProvider(region).future);
  return snapshot == null ? null : ItemCodex.ofSnapshot(snapshot);
});

/// [itemCodexOfProvider] of the selected region.
final itemCodexProvider = ofSelectedRegion(itemCodexOfProvider);

/// Shops, vouchers, pack contents and furniture sets of the selected region.
/// Fails with a `PackUnavailableFailure`; reloads after a sync, which may
/// have seen a newer pack.
final itemExtrasOfProvider =
    FutureProvider.family<ItemExtras, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  final service = ref.watch(packServiceProvider);
  return retriedOnReturn(
      ref, region, () => service.load(region, itemExtrasPack));
});

/// [itemExtrasOfProvider] of the selected region.
final itemExtrasProvider = ofSelectedRegion(itemExtrasOfProvider);

/// The events of each event currency; empty while the events pack loads or
/// when it is unavailable.
final itemEventIndexOfProvider =
    Provider.family<ItemEventIndex, RegionCode>((ref, region) {
  final events = ref.watch(eventsDataOfProvider(region)).valueOrNull;
  return events == null ? ItemEventIndex.empty : ItemEventIndex.of(events);
});

/// [itemEventIndexOfProvider] of the selected region.
final itemEventIndexProvider = Provider<ItemEventIndex>(
  (ref) => ref.watch(itemEventIndexOfProvider(ref.watch(regionProvider))),
);

/// The recipes of the region's base; null until its data is there.
final itemRecipesProvider = Provider<ItemRecipes?>((ref) {
  final codex = ref.watch(itemCodexProvider).valueOrNull;
  return codex == null ? null : ItemRecipes(codex.formulas);
});

/// What the operators of the region need of every item. Counted once per
/// snapshot, off the UI thread, when the first item page asks.
final itemUsesOfProvider =
    FutureProvider.family<ItemUses, RegionCode>((ref, region) async {
  final snapshot = await ref.watch(regionSnapshotOfProvider(region).future);
  final operators = snapshot?.operators ?? const <OperatorDetail>[];
  return operators.isEmpty ? ItemUses.empty : _countUses(operators);
});

/// [itemUsesOfProvider] of the selected region.
final itemUsesProvider = ofSelectedRegion(itemUsesOfProvider);

// A function of its own: the closure sent to the other isolate may hold
// nothing but the operators.
Future<ItemUses> _countUses(List<OperatorDetail> operators) =>
    runInBackground(() => ItemUses.of(operators));

/// The filters of the item list, kept for the session.
final itemFiltersProvider =
    StateProvider<ItemFilters>((ref) => const ItemFilters());

/// The items of the depot with their owned counts: what the item list has
/// always shown, and the only items whose count is edited there. Read again
/// whenever the list opens or asks; the item pages save counts without a
/// revision bump.
final itemDepotOfProvider = FutureProvider.autoDispose
    .family<List<ItemEntry>, RegionCode>((ref, region) async {
  ref.watch(dataRevisionProvider);
  final logger = ref.watch(appLoggerProvider);
  try {
    return await ref
        .watch(itemServiceProvider)
        .listItems(ItemQuery(region: region, classifyType: 'MATERIAL'));
  } catch (error, stackTrace) {
    logger.warning('items list load failed', error, stackTrace);
    rethrow;
  }
});

/// [itemDepotOfProvider] of the selected region.
final itemDepotProvider = ofSelectedRegionAutoDispose(itemDepotOfProvider);

/// The items that pass the filters; see [filterItemGroups].
///
/// The packs only add to it (shops, event names): while they load, or
/// without them, the list stands on the region's own data.
final itemListOfProvider = FutureProvider.autoDispose
    .family<ItemListResult, RegionCode>((ref, region) async {
  final filters = ref.watch(itemFiltersProvider);
  final events = ref.watch(itemEventIndexOfProvider(region));
  final extras = ref.watch(itemExtrasOfProvider(region)).valueOrNull;
  final includeUnreleased = ref.watch(includeUnreleasedProvider);
  final codex = ref.watch(itemCodexOfProvider(region));
  final List<ItemGroup> groups;
  if (filters.scope == ItemScope.depot) {
    // Each on its own: every one has its own count.
    groups = [
      for (final item in await ref.watch(itemDepotOfProvider(region).future))
        ItemGroup([item]),
    ];
  } else {
    groups = (await ref.watch(itemCodexOfProvider(region).future))?.groups ??
        const [];
  }
  return filterItemGroups(
    includeUnreleased
        ? groups
        : [
            for (final group in groups)
              if (group.unreleasedSource == null) group,
          ],
    // A shop filter chosen in another region, or before the pack was lost,
    // would hide everything without a chip to clear.
    extras == null
        ? filters.copyWith(
            sources: filters.sources.difference(const {ItemSource.shop}),
          )
        : filters,
    sourcesOf: (group) => itemSourcesOf(
      group,
      codex: codex.valueOrNull,
      events: events,
      extras: extras,
    ),
    events: events,
  );
});

/// [itemListOfProvider] of the selected region.
final itemListProvider = ofSelectedRegionAutoDispose(itemListOfProvider);
