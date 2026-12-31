import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data_sources/region_code.dart';
import '../../../domain/packs/autochess.dart';
import '../../../domain/packs/search_data.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../autochess/autochess_page.dart';
import '../../autochess/autochess_providers.dart';
import '../../autochess/autochess_tool.dart';
import '../../autochess/guide/guide_widgets.dart';
import '../../shared/app_prefs.dart';
import '../../tools/tool_registry.dart';
import '../search_match.dart';
import 'packed_search_data.dart';
import 'search_source.dart';

/// Bonds, items and strategies of the Stronghold Protocol, by name. Its
/// operators are the operators' own source to find.
class AutochessSearchSource extends SearchSource {
  const AutochessSearchSource();

  @override
  String get id => 'autochess';

  @override
  String get titleKey => 'autochess.tool.title';

  @override
  IconData get icon => autochessTool.icon;

  /// Its pages belong to a tool.
  @override
  bool available(Ref ref) => ref
      .watch(nexusToolsProvider)
      .any((tool) => tool.id == autochessTool.id && tool.available);

  @override
  Future<List<SearchHit>> search(Ref ref, String needle) async {
    if (!_isEnough(needle)) {
      return const [];
    }
    final includeUnreleased = ref.watch(includeUnreleasedProvider);
    return searchHitsOf(
      await ref.watch(autochessSearchIndexProvider.future),
      needle,
      include: (hit) => includeUnreleased || hit.unreleasedSource == null,
    );
  }

  /// Without the pack of the search every season is loaded for the first
  /// search that says something: two letters, or one Chinese character, which
  /// is a whole name (炎).
  static bool _isEnough(String needle) =>
      needle.length > 1 || _han.hasMatch(needle);

  static final _han = RegExp(r'\p{Script=Han}', unicode: true);

  @override
  Iterable<FutureProvider<Object?>> loads(WidgetRef ref, RegionCode region) =>
      packedSearchLoads(ref, region, _part, () {
        final index = autochessIndexOfProvider(region);
        final seasons =
            ref.exists(index) ? ref.watch(index).valueOrNull?.seasons : null;
        return [
          index,
          for (final season in seasons ?? const <AutochessSeasonInfo>[])
            autochessSeasonOfProvider((region, season.id)),
        ];
      });

  static List<SearchAutochessSeason>? _part(SearchData data) => data.autochess;

  @override
  Future<SearchHit?> find(Ref ref, String hitId) async {
    final hit = (await ref.watch(autochessSearchIndexProvider.future))[hitId];
    if (hit != null) {
      return hit.value;
    }
    final region = ref.watch(regionProvider);
    if (await packedSearchPart(ref, region, _part) != null) {
      return null;
    }
    // Missing because its season could not be loaded is not missing.
    final seasonId = hitId.split('/').first;
    final index = await ref.watch(autochessIndexOfProvider(region).future);
    if (index?.seasons.any((season) => season.id == seasonId) ?? false) {
      await ref.watch(autochessSeasonOfProvider((region, seasonId)).future);
    }
    return null;
  }

  /// [hitId] is `<season>/bond/<bond>`, `<season>/item/<item>` or
  /// `<season>/strategy/<strategy>`.
  @override
  String locationOf(String hitId) => switch (hitId.split('/')) {
        [final seasonId, 'bond', final id] => autochessBondPath(seasonId, id),
        [final seasonId, 'item', final id] => autochessItemPath(seasonId, id),
        [final seasonId, 'strategy', final id] =>
          autochessStrategyPath(seasonId, id),
        [final seasonId, ...] => autochessSeasonPath(seasonId),
        [] => autochessTool.path,
      };
}

/// The others do not wait for a season that cannot be loaded.
final autochessSearchIndexOfProvider =
    FutureProvider.family<SearchIndex<SearchHit>, RegionCode>(
        (ref, region) async {
  final i18n = ref.watch(i18nProvider);
  final packed =
      await packedSearchPart(ref, region, AutochessSearchSource._part);
  if (packed != null) {
    return autochessSearchIndex(packed, i18n);
  }
  final index = await ref.watch(autochessIndexOfProvider(region).future);
  final seasons = await Future.wait<AutochessSeason?>([
    for (final season in index?.seasons ?? const <AutochessSeasonInfo>[])
      ref.watch(autochessSeasonOfProvider((region, season.id)).future).then(
            (season) => season,
            onError: (Object _) => null,
          ),
  ]);
  return autochessSearchIndex(
    [for (final season in seasons.nonNulls) SearchAutochessSeason.of(season)],
    i18n,
  );
});

final autochessSearchIndexProvider = FutureProvider<SearchIndex<SearchHit>>(
  (ref) => ref.watch(
    autochessSearchIndexOfProvider(ref.watch(regionProvider)).future,
  ),
);

/// The bonds, strategies and items of [seasons], season by season. Most come
/// back in the next one under the same name, so each hit names its season.
SearchIndex<SearchHit> autochessSearchIndex(
  List<SearchAutochessSeason> seasons,
  NexusI18n i18n,
) {
  SearchHit hit(
    SearchAutochessSeason season, {
    required String path,
    required String title,
    required String pageKey,
    required IconData icon,
  }) =>
      SearchHit(
        sourceId: 'autochess',
        id: '${season.info.id}/$path',
        title: title,
        subtitle: searchSubtitle([
          i18n.t(pageKey),
          autochessSeasonLabel(season.info),
        ]),
        icon: icon,
        unreleasedSource: season.info.unreleasedSource,
      );
  final hits = withTwinIds([
    for (final season in seasons) ...[
      for (final bond in season.bonds)
        hit(
          season,
          path: 'bond/${bond.id}',
          title: bond.name,
          pageKey: 'autochess.page.bonds',
          icon: Icons.hub_outlined,
        ),
      for (final band in season.bands)
        hit(
          season,
          path: 'strategy/${band.id}',
          title: band.name,
          pageKey: 'autochess.page.strategies',
          icon: Icons.flag_outlined,
        ),
      for (final item in season.items)
        hit(
          season,
          path: 'item/${item.id}',
          title: item.name,
          pageKey: 'autochess.page.items',
          icon: Icons.construction_outlined,
        ),
    ],
  ]);
  return SearchIndex([
    for (final hit in hits) SearchEntry(hit, id: hit.id, names: [hit.title]),
  ]);
}
