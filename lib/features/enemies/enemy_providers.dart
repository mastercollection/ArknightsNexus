import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/operator.dart';
import '../../domain/packs/preview.dart';
import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/enemy_service.dart';
import '../../services/operator_service.dart';
import '../shared/app_prefs.dart';
import '../shared/preview_content.dart';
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

/// The enemies only the regions ahead have, next to the archive; empty while
/// unreleased content is off, and then nothing is loaded for it.
///
/// The region's own list and pages never wait for it. It fails when the pack
/// is there and cannot be loaded.
final enemyAheadOfProvider = FutureProvider.autoDispose
    .family<EnemyAhead, RegionCode>((ref, region) async {
  if (!ref.watch(includeUnreleasedProvider)) {
    return EnemyAhead.none;
  }
  final preview = ref.watch(previewEnemiesOfProvider(region).future);
  final codex = await ref.watch(enemyCodexOfProvider(region).future);
  return codex == null
      ? EnemyAhead.none
      : EnemyAhead.build(
          codex,
          previewEntries(await preview, (content) => content.enemies),
        );
});

/// [enemyAheadOfProvider] of the selected region.
final enemyAheadProvider = ofSelectedRegionAutoDispose(enemyAheadOfProvider);

/// Loads the enemies of the regions ahead again after a failure.
void retryEnemiesAhead(WidgetRef ref) => ref.invalidate(previewShardOfProvider);

/// The descriptions of the battle terms an ability text links, by term key.
final enemyTermsOfProvider =
    FutureProvider.family<Map<String, String>, RegionCode>((ref, region) async {
  final snapshot = await ref.watch(regionSnapshotOfProvider(region).future);
  return snapshot?.terms ?? const {};
});

/// [enemyTermsOfProvider] of the selected region.
final enemyTermsProvider = ofSelectedRegion(enemyTermsOfProvider);

/// [enemyTermsProvider] and the terms only the regions ahead describe, for
/// the texts of their enemies. While those load, or without them, the
/// region's own.
final enemyAheadTermsProvider =
    Provider.autoDispose<Map<String, String>>((ref) {
  final own = ref.watch(enemyTermsProvider).valueOrNull ?? const {};
  final ahead = ref.watch(previewShardProvider(PreviewShard.terms)).valueOrNull;
  return {
    for (final content in ahead?.bySource.values ?? const <PreviewContent>[])
      ...content.terms,
    ...own,
  };
});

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

  void setAheadOnly(bool value) {
    if (value == _filters.aheadOnly) {
      return;
    }
    _filters = _filters.withAheadOnly(value);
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

  /// Clears the facets and the switches; the search text stays.
  void resetFilters() {
    if (_filters.activeCount == 0) {
      return;
    }
    _filters = _filters.cleared();
    _changed(true);
  }

  final _own = _LastSearch<EnemyCodex>();
  final _ahead = _LastSearch<EnemyAhead>();

  /// The archive entries of [codex] the list shows now, in its order.
  List<EnemyEntry> results(EnemyCodex codex) => _own.of(
        codex,
        (_filters, _sort, _descending),
        () => codex.search(_filters, sort: _sort, descending: _descending),
      );

  /// The enemies of [ahead] the list shows after them, in the same order.
  List<EnemyEntry> aheadResults(EnemyAhead ahead) => _ahead.of(
        ahead,
        (_filters, _sort, _descending),
        () => ahead.search(_filters, sort: _sort, descending: _descending),
      );

  void _changed(bool notify) {
    scrollOffset = 0;
    if (notify) {
      notifyListeners();
    }
  }
}

/// The last search, kept while nothing it depends on changes: the count line
/// and the grid ask for the same list on every build.
class _LastSearch<T extends Object> {
  T? _source;
  (EnemyFilters, EnemySort, bool)? _query;
  List<EnemyEntry> _found = const [];

  List<EnemyEntry> of(
    T source,
    (EnemyFilters, EnemySort, bool) query,
    List<EnemyEntry> Function() search,
  ) {
    if (!identical(source, _source) || query != _query) {
      _source = source;
      _query = query;
      _found = search();
    }
    return _found;
  }
}

final enemiesListControllerProvider =
    ChangeNotifierProvider<EnemiesListController>((ref) {
  final list = EnemiesListController();
  // Without its enemies the switch has no place in the filters, and would
  // leave an empty list behind.
  ref.listen(includeUnreleasedProvider, (_, on) {
    if (!on) {
      list.setAheadOnly(false);
    }
  });
  ref.listen(regionProvider, (_, __) => list.setAheadOnly(false));
  return list;
});
