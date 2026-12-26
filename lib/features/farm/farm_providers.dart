import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/penguin_matrix.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/farming_service.dart';
import '../../services/item_service.dart';
import '../shared/app_prefs.dart';
import '../shared/region_snapshot_providers.dart';

/// The clock behind "open today" and which drop periods run now. Read when
/// [farmDataProvider] is built: the day shown is the one of the last load
/// or refresh.
final farmClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The drop matrix of the server the user chose (else the region's).
///
/// Waits for the stored preference first: asking before it is read would
/// download the region's matrix and then the chosen server's.
final farmMatrixProvider = FutureProvider<PenguinMatrix>((ref) async {
  try {
    await ref.watch(userPrefsProvider.future);
  } catch (_) {
    // Unreadable preferences fall back to the region's server.
  }
  return ref
      .watch(farmingServiceProvider)
      .matrix(ref.watch(penguinServerProvider));
});

/// What the farming pages show: the region's materials with their sources.
class FarmData {
  const FarmData({required this.table, this.matrixError});

  final FarmingTable table;

  /// Why [FarmingTable.matrix] is missing; null when it is there.
  final Object? matrixError;
}

/// The selected region's [FarmingTable]; null when the region has no data.
///
/// A matrix that cannot be loaded does not fail the provider: supply stages
/// and recipes come from the region's own data, and [FarmData.matrixError]
/// says why the stage ranks are missing.
final farmDataProvider = FutureProvider<FarmData?>((ref) async {
  final snapshot = await ref.watch(regionSnapshotProvider.future);
  if (snapshot == null) {
    return null;
  }
  PenguinMatrix? matrix;
  Object? matrixError;
  try {
    matrix = await ref.watch(farmMatrixProvider.future);
  } catch (error) {
    matrixError = error;
  }
  return FarmData(
    table: FarmingTable(
      region: snapshot.region,
      items: snapshot.items,
      stages: snapshot.stages,
      formulas: snapshot.buildingFormulas,
      operators: snapshot.operators,
      reference: snapshot.reference,
      matrix: matrix,
      now: ref.watch(farmClockProvider)(),
    ),
    matrixError: matrixError,
  );
});

/// Owned counts by item id (only items the user has), read again whenever a
/// page starts watching: the item pages change them without a revision bump.
final farmOwnedCountsProvider =
    FutureProvider.autoDispose<Map<String, int>>((ref) async {
  ref.watch(dataRevisionProvider);
  final items = await ref
      .watch(itemServiceProvider)
      .listItems(ItemQuery(region: ref.watch(regionProvider)));
  return {
    for (final item in items)
      if (item.ownedCount > 0) item.itemId: item.ownedCount,
  };
});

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
  });

  /// Fewer reported clears than this say little about a drop rate.
  static const defaultMinSamples = 100;

  /// The choices of the minimum sample filter; 0 shows every stage.
  static const sampleSteps = [0, 50, 100, 500, 1000];

  final String query;
  final Set<FarmMaterialKind> kinds;
  final Set<int> tiers;

  /// Hides stages whose drop period ends (running events).
  final bool permanentOnly;
  final int minSamples;
  final FarmSort sort;

  /// Filters away from their defaults; the search and the order are not
  /// filters.
  int get activeCount =>
      (kinds.isEmpty ? 0 : 1) +
      (tiers.isEmpty ? 0 : 1) +
      (permanentOnly ? 1 : 0) +
      (minSamples == defaultMinSamples ? 0 : 1);

  /// Whether [material] is listed: its kind, tier and name pass.
  bool matches(FarmMaterial material) {
    if (kinds.isNotEmpty && !kinds.contains(material.kind)) {
      return false;
    }
    if (tiers.isNotEmpty && !tiers.contains(material.tier)) {
      return false;
    }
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
  }) {
    return FarmFilters(
      query: query ?? this.query,
      kinds: kinds ?? this.kinds,
      tiers: tiers ?? this.tiers,
      permanentOnly: permanentOnly ?? this.permanentOnly,
      minSamples: minSamples ?? this.minSamples,
      sort: sort ?? this.sort,
    );
  }
}

final farmFiltersProvider =
    StateProvider<FarmFilters>((ref) => const FarmFilters());
