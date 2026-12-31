import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/packs/gallery.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/normalizers/packs/gallery_pack.dart';
import '../shared/app_prefs.dart';
import '../shared/region_async.dart';
import '../stories/stories_tool.dart';
import '../tools/tool_registry.dart';
import 'gallery_filter.dart';
import 'gallery_format.dart';
import 'gallery_pictures.dart';
import 'gallery_settings.dart';

/// The gallery of a region. Reloads after a sync, which may have seen a
/// newer pack.
final galleryDataOfProvider =
    FutureProvider.family<GalleryData, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  final service = ref.watch(packServiceProvider);
  return retriedOnReturn(ref, region, () => service.load(region, galleryPack));
});

/// [galleryDataOfProvider] of the selected region.
///
/// Without the stories only a region ahead has while the "include
/// unreleased" preference is off.
final galleryDataProvider = Provider<AsyncValue<GalleryData>>((ref) {
  final data = ref.watch(galleryDataOfProvider(ref.watch(regionProvider)));
  return ref.watch(includeUnreleasedProvider)
      ? data
      : data.whenData((data) => data.released);
});

/// The text filter of the gallery. It lasts for the session and starts over
/// with another region, whose texts it would not match.
final galleryQueryProvider = StateProvider<String>((ref) {
  ref.watch(regionProvider);
  return '';
});

/// What the text filter finds; null without a filter or without data.
final galleryMatchesProvider = Provider.autoDispose<GalleryMatches?>((ref) {
  final query = ref.watch(galleryQueryProvider);
  final data = ref.watch(galleryDataProvider).valueOrNull;
  if (data == null || galleryNeedle(query).isEmpty) {
    return null;
  }
  final i18n = ref.watch(i18nProvider);
  return searchGallery(
    data,
    query,
    captions: !ref.watch(
      gallerySettingsProvider.select((settings) => settings.hideSpoilers),
    ),
    chapterNames: (group) => galleryChapterNames(i18n, group),
  );
});

/// Shared by the gallery and its stories: what was loaded or uncovered in
/// one of them is so in the other.
final galleryPicturesProvider =
    ChangeNotifierProvider.autoDispose<GalleryPictures>(
  (ref) => GalleryPictures(ref.watch(imageCacheServiceProvider)),
);

/// Whether there is a story reader to link to.
final galleryStoryLinksProvider = Provider<bool>(
  (ref) => ref
      .watch(nexusToolsProvider)
      .any((tool) => tool.id == storiesTool.id && tool.available),
);
