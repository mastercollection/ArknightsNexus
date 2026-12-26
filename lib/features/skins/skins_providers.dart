import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/packs/skins.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/skin_service.dart';
import '../shared/app_prefs.dart';
import '../shared/region_snapshot_providers.dart';
import 'skins_filter.dart';

/// The selected region's outfits. Reloads with the region and after a sync,
/// which may have seen a newer pack.
final skinsDataProvider = FutureProvider<SkinsData>((ref) {
  final region = ref.watch(regionProvider);
  ref.watch(dataRevisionProvider);
  return ref.watch(skinServiceProvider).load(region);
});

/// The outfits' texts; watched only where one outfit's details are open.
final skinTextsProvider = FutureProvider<SkinTextsData>((ref) {
  final region = ref.watch(regionProvider);
  ref.watch(dataRevisionProvider);
  return ref.watch(skinServiceProvider).loadTexts(region);
});

/// The time sales are compared with; a test pins it.
final skinsClockProvider = Provider<DateTime Function()>((ref) {
  return DateTime.now;
});

/// The operators the region's snapshot knows, by id: the pack has only
/// their ids. Empty until the region has data, and it may lack an operator
/// of a newer pack, whose id is then shown.
final skinOperatorsProvider =
    FutureProvider<Map<String, SkinOperator>>((ref) async {
  final snapshot = await ref.watch(regionSnapshotProvider.future);
  return {
    if (snapshot != null)
      for (final operator in snapshot.operators)
        operator.id: SkinOperator(
          name: operator.name,
          codename: operator.codename,
        ),
  };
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
