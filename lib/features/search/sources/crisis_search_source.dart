import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../data_sources/region_code.dart';
import '../../../domain/packs/search_data.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../crisis/crisis_history_providers.dart';
import '../../crisis/crisis_history_widgets.dart';
import '../../crisis/crisis_providers.dart';
import '../../crisis/crisis_tool.dart';
import '../../crisis/crisis_widgets.dart';
import '../../events/events_format.dart';
import '../../shared/app_prefs.dart';
import '../../tools/nexus_tool.dart';
import '../../tools/tool_registry.dart';
import '../search_match.dart';
import 'packed_search_data.dart';
import 'search_source.dart';

/// The seasons of the Holographic Combat Matrix, also by their stages, and
/// those of the Contingency Contract, by name.
class CrisisSearchSource extends SearchSource {
  const CrisisSearchSource();

  @override
  String get id => 'crisis';

  /// Not the tool's own title, which names one of the two modes only.
  @override
  String get titleKey => 'crisis.search.title';

  @override
  IconData get icon => crisisTool.icon;

  /// Its pages belong to a tool.
  @override
  bool available(Ref ref) => ref.watch(nexusToolsProvider).offers(crisisTool);

  @override
  Future<List<SearchHit>> search(Ref ref, String needle) async {
    if (needle.isEmpty) {
      return const [];
    }
    final includeUnreleased = ref.watch(includeUnreleasedProvider);
    return searchHitsOf(
      await ref.watch(crisisSearchIndexProvider.future),
      needle,
      include: (hit) => includeUnreleased || hit.unreleasedSource == null,
    );
  }

  @override
  Iterable<FutureProvider<Object?>> loads(WidgetRef ref, RegionCode region) =>
      packedSearchLoads(
        ref,
        region,
        (data) => _bothOf(data),
        () => [crisisDataOfProvider(region), crisisHistoryOfProvider(region)],
      );

  /// The seasons of both modes; null unless the pack has both.
  static _Seasons? _bothOf(SearchData data) =>
      switch ((data.matrix, data.contracts)) {
        (final matrix?, final contracts?) => (
            matrix: matrix,
            contracts: contracts,
          ),
        _ => null,
      };

  /// The list leaves out an unreleased season while the user does not want
  /// to see such content, and so does this.
  @override
  Future<SearchHit?> find(Ref ref, String hitId) async {
    final includeUnreleased = ref.watch(includeUnreleasedProvider);
    final hit = (await ref.watch(crisisSearchIndexProvider.future))[hitId];
    if (hit != null) {
      return includeUnreleased || hit.value.unreleasedSource == null
          ? hit.value
          : null;
    }
    final region = ref.watch(regionProvider);
    if (await packedSearchPart(ref, region, _bothOf) != null) {
      return null;
    }
    // Missing because its pack could not be loaded is not missing.
    if (hitId.startsWith(_contractPrefix)) {
      await ref.watch(crisisHistoryOfProvider(region).future);
    } else {
      await ref.watch(crisisDataOfProvider(region).future);
    }
    return null;
  }

  /// [hitId] is `matrix/<season>` or `contract/<season>`.
  @override
  String locationOf(String hitId) => switch (hitId.split('/')) {
        ['contract', final seasonId] => crisisHistorySeasonPath(seasonId),
        ['matrix', final seasonId] => crisisSeasonPath(seasonId),
        _ => crisisTool.path,
      };
}

typedef _Seasons = ({
  List<SearchMatrixSeason> matrix,
  List<SearchContractSeason> contracts,
});

const _matrixPrefix = 'matrix/';
const _contractPrefix = 'contract/';

/// The two packs come from the site one by one: with only one of them its
/// seasons are found, and without both the search fails.
final crisisSearchIndexOfProvider =
    FutureProvider.family<SearchIndex<SearchHit>, RegionCode>(
        (ref, region) async {
  final i18n = ref.watch(i18nProvider);
  final packed = await packedSearchPart(
    ref,
    region,
    CrisisSearchSource._bothOf,
  );
  if (packed != null) {
    return crisisSearchIndex(packed.matrix, packed.contracts, i18n);
  }
  final matrixData = ref.watch(crisisDataOfProvider(region).future);
  final historyData = _orNull(
    ref.watch(crisisHistoryOfProvider(region).future),
  );
  final matrix = await _orNull(matrixData);
  final history = await historyData;
  if (matrix == null && history == null) {
    await matrixData;
  }
  return crisisSearchIndex(
    matrix == null ? const [] : SearchMatrixSeason.listOf(matrix),
    history == null ? const [] : SearchContractSeason.listOf(history),
    i18n,
  );
});

Future<T?> _orNull<T>(Future<T> pack) async {
  try {
    return await pack;
  } on AppFailure {
    return null;
  }
}

final crisisSearchIndexProvider = FutureProvider<SearchIndex<SearchHit>>(
  (ref) =>
      ref.watch(crisisSearchIndexOfProvider(ref.watch(regionProvider)).future),
);

/// The seasons of the matrix, then those of the contract, newest first.
SearchIndex<SearchHit> crisisSearchIndex(
  List<SearchMatrixSeason> matrix,
  List<SearchContractSeason> contracts,
  NexusI18n i18n,
) {
  return SearchIndex([
    for (final season in matrix)
      _entry(
        '$_matrixPrefix${season.id}',
        title: i18n.t('crisis.search.hologram', {'number': season.number}),
        subtitle: season.start > 0
            ? i18n.t('crisis.season.start', {
                'date': crisisSeasonDate(season.start, season.source),
              })
            : '',
        unreleasedSource: season.unreleased ? season.source : null,
        details: season.stageTitles,
      ),
    for (final season in contracts)
      _entry(
        '$_contractPrefix${season.id}',
        title: season.name,
        subtitle: searchSubtitle([
          contractCodeLabel(i18n, season.code),
          if (season.start > 0) formatEventMonth(i18n, season.start),
        ]),
        details: [contractCodeLabel(i18n, season.code)],
      ),
  ]);
}

SearchEntry<SearchHit> _entry(
  String id, {
  required String title,
  required String subtitle,
  required List<String> details,
  String? unreleasedSource,
}) =>
    SearchEntry(
      SearchHit(
        sourceId: 'crisis',
        id: id,
        title: title,
        subtitle: subtitle,
        unreleasedSource: unreleasedSource,
      ),
      id: id,
      names: [title],
      details: details,
    );
