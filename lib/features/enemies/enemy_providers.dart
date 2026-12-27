import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/operator.dart';
import '../../domain/stage.dart';
import '../../services/enemy_service.dart';
import '../../services/operator_service.dart';
import '../shared/app_prefs.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';
import 'enemy_immunity.dart';

/// The selected region's enemy archive; null while the region has no data.
/// Follows [regionSnapshotProvider], so it reloads with the region and the
/// data revision.
final enemyCodexOfProvider =
    FutureProvider.family<EnemyCodex?, RegionCode>((ref, region) async {
  final snapshot = await ref.watch(regionSnapshotOfProvider(region).future);
  return snapshot == null
      ? null
      : EnemyCodex.build(snapshot.enemies, snapshot.reference);
});

/// [enemyCodexOfProvider] of the selected region.
final enemyCodexProvider = ofSelectedRegion(enemyCodexOfProvider);

/// The descriptions of the battle terms an ability text links, by term key.
final enemyTermsOfProvider =
    FutureProvider.family<Map<String, String>, RegionCode>((ref, region) async {
  final snapshot = await ref.watch(regionSnapshotOfProvider(region).future);
  return snapshot?.terms ?? const {};
});

/// [enemyTermsOfProvider] of the selected region.
final enemyTermsProvider = ofSelectedRegion(enemyTermsOfProvider);

/// The game's names of the statuses and the operators that apply each.
/// Without the operator list the names alone. Operators the region has not
/// released are listed only while the "include unreleased" preference is
/// on; the panel marks them with the unreleased badge.
final enemyImmunityInfoOfProvider =
    FutureProvider.family<StageImmunityInfo, RegionCode>((ref, region) async {
  final operatorService = ref.watch(operatorServiceProvider);
  final includeUnreleased = ref.watch(includeUnreleasedProvider);
  final snapshot = await ref.watch(regionSnapshotOfProvider(region).future);
  if (snapshot == null) {
    return const StageImmunityInfo();
  }
  var operators = const <OperatorSummary>[];
  try {
    operators =
        await operatorService.listOperators(OperatorQuery(region: region));
  } catch (error, stackTrace) {
    ref
        .read(appLoggerProvider)
        .warning('enemy codex: operator list failed', error, stackTrace);
  }
  return StageImmunityInfo.build(snapshot.termNames, [
    for (final operator in operators)
      if (includeUnreleased || !operator.isUnreleased) operator,
  ]);
});

/// [enemyImmunityInfoOfProvider] of the selected region.
final enemyImmunityInfoProvider = ofSelectedRegion(enemyImmunityInfoOfProvider);

/// What the enemy list shows: the search text, the facets, the order and
/// where the list was scrolled to. Kept for the session, so the list comes
/// back as it was left; the list and the detail routes of a wide window
/// are two pages that share it.
class EnemiesListController extends ChangeNotifier {
  EnemyFilters _filters = const EnemyFilters();
  EnemySort _sort = EnemySort.archive;
  bool _descending = false;

  /// Where the grid was last scrolled to; it does not notify.
  double scrollOffset = 0;

  /// The search the list page last wrote into its URL. The route hands it
  /// back as a new `?q=`, which is then not a search to apply.
  String? urlQuery;

  EnemyFilters get filters => _filters;
  EnemySort get sort => _sort;
  bool get descending => _descending;

  /// [notify] false for a change made while the tree builds (a route's
  /// `?q=` read in `initState`): the page that makes it builds with it.
  void setQuery(String query, {bool notify = true}) {
    if (query == _filters.query) {
      return;
    }
    _filters = _filters.withQuery(query);
    _changed(notify);
  }

  void setFacet(EnemyFacet facet, Set<String> values) {
    _filters = _filters.withFacet(facet, values);
    _changed(true);
  }

  void setReinforcedOnly(bool value) {
    if (value == _filters.reinforcedOnly) {
      return;
    }
    _filters = _filters.withReinforcedOnly(value);
    _changed(true);
  }

  /// Picks an order, starting in its usual direction.
  void setSort(EnemySort sort) {
    if (sort == _sort) {
      return;
    }
    _sort = sort;
    _descending = sort.startsDescending;
    _changed(true);
  }

  void toggleDirection() {
    _descending = !_descending;
    _changed(true);
  }

  /// Clears the facets and the switch; the search text stays.
  void resetFilters() {
    if (_filters.activeCount == 0) {
      return;
    }
    _filters = _filters.cleared();
    _changed(true);
  }

  // The last search, kept while nothing it depends on changes: the count
  // line and the grid ask for the same list on every build.
  EnemyCodex? _resultsCodex;
  EnemyFilters? _resultsFilters;
  EnemySort? _resultsSort;
  bool? _resultsDescending;
  List<EnemyEntry> _results = const [];

  /// The archive entries of [codex] the list shows now, in its order.
  List<EnemyEntry> results(EnemyCodex codex) {
    if (!identical(codex, _resultsCodex) ||
        _filters != _resultsFilters ||
        _sort != _resultsSort ||
        _descending != _resultsDescending) {
      _resultsCodex = codex;
      _resultsFilters = _filters;
      _resultsSort = _sort;
      _resultsDescending = _descending;
      _results = codex.search(_filters, sort: _sort, descending: _descending);
    }
    return _results;
  }

  void _changed(bool notify) {
    scrollOffset = 0;
    if (notify) {
      notifyListeners();
    }
  }
}

final enemiesListControllerProvider =
    ChangeNotifierProvider<EnemiesListController>(
  (ref) => EnemiesListController(),
);
