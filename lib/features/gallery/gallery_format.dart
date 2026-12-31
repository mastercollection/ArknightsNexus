import '../../domain/packs/gallery.dart';
import '../../i18n/nexus_i18n.dart';
import '../shared/chapter_label.dart';

/// What a picture weighs, in megabytes: our own round figure for the size
/// hints. The pictures upstream have a mean of 1.23 MB and a median of 1.27,
/// and at most 3.1.
const galleryPictureMegabytes = 1.3;

/// `1.3`, `22`: the approximate weight of [images] in megabytes. A picture of
/// several parts is as many images.
String gallerySizeText(int images) {
  final size = images * galleryPictureMegabytes;
  return size.toStringAsFixed(size < 10 ? 1 : 0);
}

/// The chapter of [group]; null for a story that is no chapter.
String? galleryChapterLabel(NexusI18n i18n, GalleryGroup group) =>
    switch (group.chapter) {
      null => null,
      final chapter => chapterLabel(i18n, chapter),
    };

/// What the text filter finds a chapter by.
List<String> galleryChapterNames(NexusI18n i18n, GalleryGroup group) =>
    switch (group.chapter) {
      null => const [],
      final chapter => chapterNames(i18n, chapter),
    };

/// "0-1 Collapse · Before Operation", with what of it there is.
String galleryEpisodeLabel(GalleryEpisode episode) => [
      [episode.code, episode.name].where((text) => text.isNotEmpty).join(' '),
      episode.tag,
    ].where((text) => text.isNotEmpty).join(' · ');
