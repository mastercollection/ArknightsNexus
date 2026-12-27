import '../../domain/packs/gallery.dart';
import '../../i18n/nexus_i18n.dart';

/// What a picture weighs, in megabytes: our own round figure for the size
/// hints. The pictures upstream have a mean of 1.23 MB and a median of 1.27,
/// and at most 3.1.
const galleryPictureMegabytes = 1.3;

/// `1.3`, `22`: the approximate weight of [pictures] in megabytes.
String gallerySizeText(int pictures) {
  final size = pictures * galleryPictureMegabytes;
  return size.toStringAsFixed(size < 10 ? 1 : 0);
}

/// "Episode 8"; null for a story that is no chapter.
String? galleryChapterLabel(NexusI18n i18n, GalleryGroup group) =>
    switch (group.chapter) {
      null => null,
      0 => i18n.t('gallery.chapter.prologue'),
      final chapter => i18n.t('gallery.chapter', {'n': chapter}),
    };

/// "0-1 Collapse · Before Operation", with what of it there is.
String galleryEpisodeLabel(GalleryEpisode episode) => [
      [episode.code, episode.name].where((text) => text.isNotEmpty).join(' '),
      episode.tag,
    ].where((text) => text.isNotEmpty).join(' · ');
