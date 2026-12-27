import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data_sources/region_code.dart';
import '../../../domain/packs/gallery.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../gallery/gallery_format.dart';
import '../../gallery/gallery_providers.dart';
import '../../gallery/gallery_tool.dart';
import '../../shared/app_prefs.dart';
import '../../tools/nexus_tool.dart';
import '../../tools/tool_registry.dart';
import '../search_match.dart';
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
      [galleryDataOfProvider(region)];

  @override
  Future<SearchHit?> find(Ref ref, String hitId) async =>
      (await ref.watch(gallerySearchIndexProvider.future))[hitId]?.value;

  @override
  String locationOf(String hitId) => galleryGroupPath(hitId);
}

final gallerySearchIndexProvider =
    FutureProvider<SearchIndex<SearchHit>>((ref) async {
  final i18n = ref.watch(i18nProvider);
  return gallerySearchIndex(
    await ref.watch(galleryDataOfProvider(ref.watch(regionProvider)).future),
    i18n,
  );
});

/// The stories in the gallery's order.
SearchIndex<SearchHit> gallerySearchIndex(GalleryData data, NexusI18n i18n) {
  final groups = [
    for (final line in data.lines)
      for (final group in line.groups) (line, group),
  ];
  final hits = withTwinIds([
    for (final (line, group) in groups)
      SearchHit(
        sourceId: 'gallery',
        id: group.id,
        title: group.name,
        subtitle: searchSubtitle([
          galleryChapterLabel(i18n, group),
          line.name,
          i18n.t('gallery.count', {'count': group.illustrations.length}),
        ]),
        unreleasedSource: group.unreleasedSource,
      ),
  ]);
  return SearchIndex([
    for (final (index, (line, group)) in groups.indexed)
      SearchEntry(
        hits[index],
        id: group.id,
        names: [group.name],
        details: [...galleryChapterNames(i18n, group), line.name],
      ),
  ]);
}
