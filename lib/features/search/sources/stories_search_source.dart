import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data_sources/region_code.dart';
import '../../../domain/packs/stories.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../shared/app_prefs.dart';
import '../../shared/chapter_label.dart';
import '../../stories/stories_format.dart';
import '../../stories/stories_providers.dart';
import '../../stories/stories_tool.dart';
import '../../tools/tool_registry.dart';
import '../search_match.dart';
import 'search_source.dart';

/// The sets of the story archive by name, and their episodes by code and
/// name. The first search loads the archive's index.
class StoriesSearchSource extends SearchSource {
  const StoriesSearchSource();

  @override
  String get id => 'stories';

  @override
  String get titleKey => 'search.group.stories';

  @override
  IconData get icon => storiesTool.icon;

  @override
  bool available(Ref ref) => ref
      .watch(nexusToolsProvider)
      .any((tool) => tool.id == storiesTool.id && tool.available);

  @override
  Future<List<SearchHit>> search(Ref ref, String needle) async {
    if (needle.isEmpty) {
      return const [];
    }
    final includeUnreleased = ref.watch(includeUnreleasedProvider);
    return searchHitsOf(
      await ref.watch(storiesSearchIndexProvider.future),
      needle,
      include: (hit) => includeUnreleased || hit.unreleasedSource == null,
    );
  }

  @override
  Iterable<FutureProvider<Object?>> loads(WidgetRef ref, RegionCode region) =>
      [...super.loads(ref, region), storiesDataOfProvider(region)];

  @override
  Future<SearchHit?> find(Ref ref, String hitId) async =>
      (await ref.watch(storiesSearchIndexProvider.future))[hitId]?.value;

  /// The id of a hit is the set's, or the set's and the episode's.
  @override
  String locationOf(String hitId) => switch (hitId.split('/')) {
        [final setId, final episodeId] => storyEpisodePath(setId, episodeId),
        _ => storySetPath(hitId),
      };
}

final storiesSearchIndexProvider =
    FutureProvider<SearchIndex<SearchHit>>((ref) async {
  final i18n = ref.watch(i18nProvider);
  final region = ref.watch(regionProvider);
  final (data, operators) = await (
    ref.watch(storiesDataOfProvider(region).future),
    ref.watch(storyOperatorsOfProvider(region).future),
  ).wait;
  return storiesSearchIndex(data, operators, i18n);
});

/// All sets, then all episodes, both in the archive's order.
SearchIndex<SearchHit> storiesSearchIndex(
  StoriesData data,
  StoryOperators operators,
  NexusI18n i18n,
) {
  String kind(StorySet set) => i18n.t('stories.tab.${set.kind.name}');
  return SearchIndex([
    for (final set in data.sets)
      SearchEntry(
        SearchHit(
          sourceId: 'stories',
          id: set.id,
          title: set.name,
          subtitle: searchSubtitle([
            kind(set),
            storyChapterLabel(i18n, set) ??
                operators.byId[set.operatorId]?.name,
          ]),
          unreleasedSource: set.unreleasedSource,
        ),
        id: set.id,
        names: [set.name],
        details: [
          if (set.chapter case final chapter?) ...[
            ...chapterNames(i18n, chapter),
            // As the game writes it on the chapter's cover.
            'EPISODE ${chapter.toString().padLeft(2, '0')}',
          ],
          if (operators.byId[set.operatorId] case final operator?)
            operator.name,
        ],
      ),
    for (final set in data.sets)
      for (final episode in set.episodes)
        SearchEntry(
          SearchHit(
            sourceId: 'stories',
            id: '${set.id}/${episode.id}',
            code: episode.code,
            title: episode.name.isEmpty
                ? storyEpisodeTitle(set, episode)
                : [
                    episode.name,
                    if (storyEpisodePart(set, episode) case final part?) part,
                  ].join(' '),
            subtitle: searchSubtitle([set.name, episode.tag]),
            unreleasedSource: set.unreleasedSource,
          ),
          id: '${set.id}/${episode.id}',
          names: [episode.name],
          codes: [episode.code],
        ),
  ]);
}
