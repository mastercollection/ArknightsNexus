import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../data_sources/region_code.dart';
import '../../../domain/level_ref.dart';
import '../../../domain/packs/level_index.dart';
import '../../../domain/packs/ra_sand.dart';
import '../../../services/level_index_service.dart';
import '../../../services/ra_sand_service.dart';
import '../../shared/region_async.dart';
import '../../shared/region_snapshot_providers.dart';
import 'ra_sand_search.dart';

/// The items of the selected region's guide, which every page of the season
/// needs for the names. Like the other three parts, reloads with the region
/// and after a sync, which may have seen a newer pack.
final raSandCatalogueOfProvider =
    FutureProvider.family<RaSandCatalogue, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  final service = ref.watch(raSandServiceProvider);
  return retriedOnReturn(ref, region, () => service.catalogue(region));
});

/// [raSandCatalogueOfProvider] of the selected region.
final raSandCatalogueProvider = ofSelectedRegion(raSandCatalogueOfProvider);

final raSandRegionsOfProvider =
    FutureProvider.family<RaSandRegions, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  final service = ref.watch(raSandServiceProvider);
  return retriedOnReturn(ref, region, () => service.regions(region));
});

/// [raSandRegionsOfProvider] of the selected region.
final raSandRegionsProvider = ofSelectedRegion(raSandRegionsOfProvider);

final raSandEventsOfProvider =
    FutureProvider.family<RaSandEvents, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  final service = ref.watch(raSandServiceProvider);
  return retriedOnReturn(ref, region, () => service.events(region));
});

/// [raSandEventsOfProvider] of the selected region.
final raSandEventsProvider = ofSelectedRegion(raSandEventsOfProvider);

final raSandRiftOfProvider =
    FutureProvider.family<RaSandRift, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  final service = ref.watch(raSandServiceProvider);
  return retriedOnReturn(ref, region, () => service.rift(region));
});

/// [raSandRiftOfProvider] of the selected region.
final raSandRiftProvider = ofSelectedRegion(raSandRiftOfProvider);

/// The names of enemies and devices; empty until the region has data.
final raSandNamesOfProvider =
    FutureProvider.family<RaSandNames, RegionCode>((ref, region) async {
  final snapshot = await ref.watch(regionSnapshotOfProvider(region).future);
  if (snapshot == null) {
    return const RaSandNames();
  }
  return RaSandNames(
    enemies: {
      for (final enemy in snapshot.enemies) enemy.enemyId: enemy.name,
    },
    traps: snapshot.reference.traps,
    items: {
      for (final item in snapshot.items)
        item.itemId: (name: item.name, iconId: item.iconId),
    },
  );
});

final _raSandNamesProvider = ofSelectedRegion(raSandNamesOfProvider);

/// [raSandNamesOfProvider] of the selected region; empty while it loads.
final raSandNamesProvider = Provider<RaSandNames>(
  (ref) => ref.watch(_raSandNamesProvider).valueOrNull ?? const RaSandNames(),
);

/// The enemies of every site by `levelIndexKey`, from the level index.
final raSandLevelsOfProvider =
    FutureProvider.family<Map<String, LevelIndexEntry>, RegionCode>(
        (ref, region) async {
  final regions = await ref.watch(raSandRegionsOfProvider(region).future);
  final service = ref.watch(levelIndexServiceProvider);
  return retriedOnReturn(
    ref,
    region,
    () => service.levels(region, [
      for (final site in regions.sites) site.levelId,
    ]),
  );
});

/// [raSandLevelsOfProvider] of the selected region.
final raSandLevelsProvider = ofSelectedRegion(raSandLevelsOfProvider);

/// How many places of a site's map can hold each resource node, by device
/// id; from the level file, which the map of the site reads anyway.
final raSandNodesOfProvider =
    FutureProvider.family<Map<String, int>, (RegionCode, String)>(
        (ref, key) async {
  final (region, levelId) = key;
  final catalogue = await ref.watch(raSandCatalogueOfProvider(region).future);
  final service = ref.watch(stageServiceProvider);
  final detail = await retriedOnReturn(
    ref,
    region,
    () => service.levelDetail(region, LevelRef(levelId: levelId)),
  );
  final nodes = {for (final node in catalogue.nodes) node.sourceId};
  final counts = <String, int>{};
  for (final device in detail.devices) {
    if (nodes.contains(device.characterKey)) {
      counts.update(device.characterKey, (n) => n + 1, ifAbsent: () => 1);
    }
  }
  return counts;
});

/// [raSandNodesOfProvider] of the selected region, by level id.
final raSandNodesProvider = ofSelectedRegionFamily(raSandNodesOfProvider);

// What the page is narrowed to. The page watches all of it, so it lasts
// across the tabs and goes with the page.

/// The one search text.
final raSandQueryProvider = StateProvider.autoDispose<String>((ref) => '');

final raSandItemTypesProvider =
    StateProvider.autoDispose<Set<RaSandItemType>>((ref) => const {});

final raSandFoodTraitsProvider =
    StateProvider.autoDispose<Set<RaSandFoodTrait>>((ref) => const {});

/// The ingredients in the pot: at most three, the same one more than once.
final raSandPotProvider =
    StateProvider.autoDispose<List<String>>((ref) => const []);

final raSandCraftKindsProvider =
    StateProvider.autoDispose<Set<RaSandCraftKind>>((ref) => const {});

final raSandCraftTagsProvider =
    StateProvider.autoDispose<Set<String>>((ref) => const {});

/// The items a site has to have.
final raSandSiteItemsProvider =
    StateProvider.autoDispose<Set<String>>((ref) => const {});

enum RaSandFoeKind { drops, prey, racers, bosses, raids }

final raSandFoeKindsProvider =
    StateProvider.autoDispose<Set<RaSandFoeKind>>((ref) => const {});

/// Names, since two kinds of raids share one.
final raSandRaidTypesProvider =
    StateProvider.autoDispose<Set<String>>((ref) => const {});

enum RaSandEncounterGroup { event, dispatch, quest }

final raSandEncounterGroupsProvider =
    StateProvider.autoDispose<Set<RaSandEncounterGroup>>((ref) => const {});

final raSandTechBranchProvider = StateProvider.autoDispose<RaSandTechBranch>(
  (ref) => RaSandTechBranch.survive,
);

final raSandMeritTypesProvider =
    StateProvider.autoDispose<Set<String>>((ref) => const {});

/// The value of the racers that comes first, by its place; null for the
/// game's order.
final raSandRaceOrderProvider = StateProvider.autoDispose<int?>((ref) => null);

/// The level of the logistics, from 1.
final raSandLogisticsLevelProvider = StateProvider.autoDispose<int>((ref) => 1);

/// Every filter above, for the page that keeps them.
final List<AutoDisposeStateProvider<Object?>> raSandFilterProviders = [
  raSandItemTypesProvider,
  raSandFoodTraitsProvider,
  raSandPotProvider,
  raSandCraftKindsProvider,
  raSandCraftTagsProvider,
  raSandSiteItemsProvider,
  raSandFoeKindsProvider,
  raSandRaidTypesProvider,
  raSandEncounterGroupsProvider,
  raSandTechBranchProvider,
  raSandMeritTypesProvider,
  raSandRaceOrderProvider,
  raSandLogisticsLevelProvider,
];

/// The search over the loaded guide; null until its items are there.
final raSandSearchProvider = Provider.autoDispose<RaSandSearch?>((ref) {
  final catalogue = ref.watch(raSandCatalogueProvider).valueOrNull;
  if (catalogue == null) {
    return null;
  }
  return RaSandSearch(
    query: ref.watch(raSandQueryProvider),
    catalogue: catalogue,
    names: ref.watch(raSandNamesProvider),
  );
});
