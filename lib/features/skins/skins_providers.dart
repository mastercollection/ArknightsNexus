import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/packs/skins.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/skin_service.dart';
import '../shared/app_prefs.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';
import 'skins_filter.dart';

/// The outfits of a region. Reloads after a sync, which may have seen a
/// newer pack.
final skinsDataOfProvider =
    FutureProvider.family<SkinsData, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  final service = ref.watch(skinServiceProvider);
  return retriedOnReturn(ref, region, () => service.load(region));
});

/// The outfits' texts; watched only where one outfit's details are open.
final skinTextsOfProvider =
    FutureProvider.family<SkinTextsData, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  final service = ref.watch(skinServiceProvider);
  return retriedOnReturn(ref, region, () => service.loadTexts(region));
});

/// The operators the region's snapshot knows, by id: the pack has only
/// their ids. Empty until the region has data, and it may lack an operator
/// of a newer pack, whose id is then shown.
final skinOperatorsOfProvider =
    FutureProvider.family<Map<String, SkinOperator>, RegionCode>(
        (ref, region) async {
  final snapshot = await ref.watch(regionSnapshotOfProvider(region).future);
  return {
    if (snapshot != null)
      for (final operator in snapshot.operators)
        operator.id: SkinOperator(
          name: operator.name,
          codename: operator.codename,
        ),
  };
});

/// [skinsDataOfProvider] of the selected region.
final skinsDataProvider = ofSelectedRegion(skinsDataOfProvider);

/// [skinTextsOfProvider] of the selected region.
final skinTextsProvider = ofSelectedRegion(skinTextsOfProvider);

/// [skinOperatorsOfProvider] of the selected region.
final skinOperatorsProvider = ofSelectedRegion(skinOperatorsOfProvider);

void retrySkinsData(WidgetRef ref) => ref.invalidate(skinsDataOfProvider);

void retrySkinTexts(WidgetRef ref) => ref.invalidate(skinTextsOfProvider);

/// The time sales are compared with; a test pins it.
final skinsClockProvider = Provider<DateTime Function()>((ref) {
  return DateTime.now;
});

/// How the gallery is ordered.
final skinsGroupingProvider =
    StateProvider<SkinsGrouping>((ref) => SkinsGrouping.series);

/// The gallery's search and filters. They last for the session and start
/// over with another region, whose texts they would not match.
final skinsFilterProvider = StateProvider<SkinsFilter>((ref) {
  ref.watch(regionProvider);
  return const SkinsFilter();
});

/// What the gallery shows, once both the outfits and the names of their
/// operators are there. Without a snapshot the outfits still show, under
/// the operators' ids.
final skinsCatalogProvider = Provider<AsyncValue<SkinsCatalog>>((ref) {
  final operators = ref.watch(skinOperatorsProvider);
  if (operators.isLoading && !operators.hasValue) {
    return const AsyncValue.loading();
  }
  final includeUnreleased = ref.watch(includeUnreleasedProvider);
  final clock = ref.watch(skinsClockProvider);
  return ref.watch(skinsDataProvider).whenData(
        (data) => SkinsCatalog(
          data: data,
          operators: operators.valueOrNull ?? const {},
          includeUnreleased: includeUnreleased,
          now: skinSecondsOf(clock()),
        ),
      );
});
