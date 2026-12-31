import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data_sources/region_code.dart';
import '../../../domain/packs/rogue.dart';
import '../../../domain/packs/rogue_guide.dart';
import '../../../domain/packs/search_data.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../rogue/rogue_providers.dart';
import '../../rogue/rogue_tool.dart';
import '../../shared/app_prefs.dart';
import '../../tools/tool_registry.dart';
import '../search_match.dart';
import 'packed_search_data.dart';
import 'search_source.dart';

/// The themes of Integrated Strategies, their operations and collectibles,
/// by name.
class RogueSearchSource extends SearchSource {
  const RogueSearchSource();

  /// Without the pack of the search the guides of all themes are loaded for
  /// the first search that is this long: a single letter says nothing about
  /// whether they are needed.
  static const minNeedle = 2;

  @override
  String get id => 'rogue';

  @override
  String get titleKey => 'rogue.tool.title';

  @override
  IconData get icon => rogueTool.icon;

  /// Its pages belong to a tool.
  @override
  bool available(Ref ref) => ref
      .watch(nexusToolsProvider)
      .any((tool) => tool.id == rogueTool.id && tool.available);

  @override
  Future<List<SearchHit>> search(Ref ref, String needle) async {
    if (needle.length < minNeedle) {
      return const [];
    }
    final includeUnreleased = ref.watch(includeUnreleasedProvider);
    return searchHitsOf(
      await ref.watch(rogueSearchIndexProvider.future),
      needle,
      include: (hit) => includeUnreleased || hit.unreleasedSource == null,
    );
  }

  @override
  Iterable<FutureProvider<Object?>> loads(WidgetRef ref, RegionCode region) =>
      packedSearchLoads(ref, region, _part, () {
        final index = rogueIndexOfProvider(region);
        final topics =
            ref.exists(index) ? ref.watch(index).valueOrNull?.topics : null;
        return [
          index,
          for (final topic in topics ?? const <RogueTopic>[])
            rogueGuideOfProvider((region, topic.id)),
        ];
      });

  static List<SearchTheme>? _part(SearchData data) => data.rogue;

  @override
  Future<SearchHit?> find(Ref ref, String hitId) async {
    final hit = (await ref.watch(rogueSearchIndexProvider.future))[hitId];
    if (hit != null) {
      return hit.value;
    }
    final region = ref.watch(regionProvider);
    if (await packedSearchPart(ref, region, _part) != null) {
      return null;
    }
    // Missing because its theme could not be loaded is not missing.
    final index = await ref.watch(rogueIndexOfProvider(region).future);
    final topicId = hitId.split('/').first;
    if (index.topics.any((topic) => topic.id == topicId)) {
      await ref.watch(rogueGuideOfProvider((region, topicId)).future);
    }
    return null;
  }

  /// [hitId] is `<theme>`, `<theme>/op/<stage>` or `<theme>/relic/<relic>`.
  @override
  String locationOf(String hitId) => switch (hitId.split('/')) {
        [final topicId, 'op', final stageId] =>
          rogueOperationPath(topicId, stageId),
        [final topicId, 'relic', final relicId] =>
          rogueRelicPath(topicId, relicId),
        [final topicId, ...] => roguePath(topicId),
        [] => rogueTool.path,
      };
}

/// A theme whose guide cannot be loaded is found by its name alone; the
/// others do not wait for it to come back.
final rogueSearchIndexOfProvider =
    FutureProvider.family<SearchIndex<SearchHit>, RegionCode>(
        (ref, region) async {
  final i18n = ref.watch(i18nProvider);
  final packed = await packedSearchPart(ref, region, RogueSearchSource._part);
  if (packed != null) {
    return rogueSearchIndex(packed, i18n);
  }
  final index = await ref.watch(rogueIndexOfProvider(region).future);
  final guides = await Future.wait<RogueGuide?>([
    for (final topic in index.topics)
      ref
          .watch(rogueGuideOfProvider((region, topic.id)).future)
          .then<RogueGuide?>((guide) => guide, onError: (Object _) => null),
  ]);
  return rogueSearchIndex(
    [
      for (final (index, topic) in index.topics.indexed)
        SearchTheme.of(topic, guides[index]),
    ],
    i18n,
  );
});

final rogueSearchIndexProvider = FutureProvider<SearchIndex<SearchHit>>(
  (ref) =>
      ref.watch(rogueSearchIndexOfProvider(ref.watch(regionProvider)).future),
);

/// The themes, then the operations and collectibles of each, the newest
/// theme first.
SearchIndex<SearchHit> rogueSearchIndex(
  List<SearchTheme> themes,
  NexusI18n i18n,
) {
  final hits = withTwinIds([
    for (final theme in themes)
      SearchHit(
        sourceId: 'rogue',
        id: theme.id,
        title: theme.name,
        subtitle: i18n.t('rogue.tool.title'),
      ),
    for (final theme in themes) ...[
      for (final operation in theme.operations)
        SearchHit(
          sourceId: 'rogue',
          id: '${theme.id}/op/${operation.id}',
          title: operation.name,
          subtitle: searchSubtitle([
            i18n.t('rogue.tab.operations'),
            theme.name,
          ]),
          icon: Icons.map_outlined,
          unreleasedSource: operation.unreleasedSource,
        ),
      for (final relic in theme.relics)
        SearchHit(
          sourceId: 'rogue',
          id: '${theme.id}/relic/${relic.id}',
          title: relic.name,
          subtitle: searchSubtitle([i18n.t('rogue.tab.relics'), theme.name]),
          icon: Icons.diamond_outlined,
          unreleasedSource: relic.unreleasedSource,
        ),
    ],
  ]);
  return SearchIndex([
    for (final hit in hits) SearchEntry(hit, id: hit.id, names: [hit.title]),
  ]);
}
