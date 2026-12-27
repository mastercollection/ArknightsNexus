import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data_sources/region_code.dart';
import '../../../domain/packs/search_data.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../gallery/gallery_providers.dart';
import '../../gallery/gallery_tool.dart';
import '../../shared/app_prefs.dart';
import '../../shared/chapter_label.dart';
import '../../tools/nexus_tool.dart';
import '../../tools/tool_registry.dart';
import '../search_match.dart';
import 'packed_search_data.dart';
import 'search_source.dart';

/// The stories of the illustration gallery by name, chapter and storyline.
/// The illustrations themselves are left to the gallery's own search, which
/// knows whether the user hides what their captions tell.
class GallerySearchSource extends SearchSource {
  const GallerySearchSource();

  @override
  String get id => 'gallery';

  @override
  String get titleKey => 'gallery.tool.title';

  @override
  IconData get icon => galleryTool.icon;

  /// Its pages belong to a tool.
  @override
  bool available(Ref ref) => ref.watch(nexusToolsProvider).offers(galleryTool);

  @override
  Future<List<SearchHit>> search(Ref ref, String needle) async {
    if (needle.isEmpty) {
      return const [];
    }
    final includeUnreleased = ref.watch(includeUnreleasedProvider);
    return searchHitsOf(
      await ref.watch(gallerySearchIndexProvider.future),
      needle,
      include: (hit) => includeUnreleased || hit.unreleasedSource == null,
    );
  }

  @override
  Iterable<FutureProvider<Object?>> loads(WidgetRef ref, RegionCode region) =>
      packedSearchLoads(
        ref,
        region,
        _part,
        () => [galleryDataOfProvider(region)],
      );

  static List<SearchGalleryStory>? _part(SearchData data) => data.gallery;

  @override
  Future<SearchHit?> find(Ref ref, String hitId) async =>
      (await ref.watch(gallerySearchIndexProvider.future))[hitId]?.value;

  @override
  String locationOf(String hitId) => galleryGroupPath(hitId);
}

final gallerySearchIndexProvider =
    FutureProvider<SearchIndex<SearchHit>>((ref) async {
  final i18n = ref.watch(i18nProvider);
  final region = ref.watch(regionProvider);
  return gallerySearchIndex(
    await packedSearchPart(ref, region, GallerySearchSource._part) ??
        SearchGalleryStory.listOf(
          await ref.watch(galleryDataOfProvider(region).future),
        ),
    i18n,
  );
});

/// The stories in the gallery's order.
SearchIndex<SearchHit> gallerySearchIndex(
  List<SearchGalleryStory> stories,
  NexusI18n i18n,
) {
  final hits = withTwinIds([
    for (final story in stories)
      SearchHit(
        sourceId: 'gallery',
        id: story.id,
        title: story.name,
        subtitle: searchSubtitle([
          if (story.chapter case final chapter?) chapterLabel(i18n, chapter),
          story.lineName,
          i18n.t('gallery.count', {'count': story.count}),
        ]),
        unreleasedSource: story.unreleasedSource,
      ),
  ]);
  return SearchIndex([
    for (final (index, story) in stories.indexed)
      SearchEntry(
        hits[index],
        id: story.id,
        names: [story.name],
        details: [
          if (story.chapter case final chapter?) ...chapterNames(i18n, chapter),
          story.lineName,
        ],
      ),
  ]);
}
