import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/packs/skins.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/skin_service.dart';
import '../shared/app_prefs.dart';
import '../shared/region_snapshot_providers.dart';
import 'skins_filter.dart';

/// What was loaded, and for which region.
typedef _Loaded<T> = (RegionCode region, T value);

final _loadedSkinsProvider = FutureProvider<_Loaded<SkinsData>>((ref) async {
  final region = ref.watch(regionProvider);
  ref.watch(dataRevisionProvider);
  return (region, await ref.watch(skinServiceProvider).load(region));
});

final _loadedTextsProvider =
    FutureProvider<_Loaded<SkinTextsData>>((ref) async {
  final region = ref.watch(regionProvider);
  ref.watch(dataRevisionProvider);
  return (region, await ref.watch(skinServiceProvider).loadTexts(region));
});

final _loadedOperatorsProvider =
    FutureProvider<_Loaded<Map<String, SkinOperator>>>((ref) async {
  final region = ref.watch(regionProvider);
  final snapshot = await ref.watch(regionSnapshotProvider.future);
  return (
    region,
    {
      if (snapshot != null)
        for (final operator in snapshot.operators)
          operator.id: SkinOperator(
            name: operator.name,
            codename: operator.codename,
          ),
    },
  );
});

/// The state of [provider] for the selected region. Riverpod keeps the last
/// value while a provider loads again and when that fails, which is right
/// after a sync but not after a change of region: a value of another region
/// counts as none.
AsyncValue<T> _ofSelectedRegion<T>(
  Ref ref,
  ProviderListenable<AsyncValue<_Loaded<T>>> provider,
) {
  final region = ref.watch(regionProvider);
  final async = ref.watch(provider);
  if (async.valueOrNull case (final loaded, final value)
      when loaded == region) {
    return AsyncData(value);
  }
  return async.hasError && !async.isLoading
      ? AsyncError(async.error!, async.stackTrace!)
      : const AsyncLoading();
}

/// The selected region's outfits. Reloads with the region and after a sync,
/// which may have seen a newer pack; [retrySkinsData] asks again.
final skinsDataProvider = Provider<AsyncValue<SkinsData>>(
  (ref) => _ofSelectedRegion(ref, _loadedSkinsProvider),
);

/// The outfits' texts; watched only where one outfit's details are open.
/// [retrySkinTexts] asks again.
final skinTextsProvider = Provider<AsyncValue<SkinTextsData>>(
  (ref) => _ofSelectedRegion(ref, _loadedTextsProvider),
);

void retrySkinsData(WidgetRef ref) => ref.invalidate(_loadedSkinsProvider);

void retrySkinTexts(WidgetRef ref) => ref.invalidate(_loadedTextsProvider);

/// The time sales are compared with; a test pins it.
final skinsClockProvider = Provider<DateTime Function()>((ref) {
  return DateTime.now;
});

/// The operators the region's snapshot knows, by id: the pack has only
/// their ids. Empty until the region has data, and it may lack an operator
/// of a newer pack, whose id is then shown.
final skinOperatorsProvider = Provider<AsyncValue<Map<String, SkinOperator>>>(
  (ref) => _ofSelectedRegion(ref, _loadedOperatorsProvider),
);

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
