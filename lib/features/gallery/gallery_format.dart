import '../../data_sources/region_code.dart';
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

/// "Episode 8", `第八章`, as the game's zone table writes it; null for a story
/// that is no chapter. The label is ours because that table names chapters
/// only up to the fourteenth this way.
String? galleryChapterLabel(NexusI18n i18n, GalleryGroup group) =>
    switch (group.chapter) {
      null => null,
      0 => i18n.t('gallery.chapter.prologue'),
      final chapter => i18n.t('gallery.chapter', {
          'n': switch (i18n.region) {
            RegionCode.cn ||
            RegionCode.jp ||
            RegionCode.tw =>
              _chineseNumber(chapter),
            RegionCode.kr || RegionCode.en => chapter,
          },
        }),
    };

/// What the text filter finds a chapter by: its label, and the same with the
/// number in digits (`第8章`).
List<String> galleryChapterNames(NexusI18n i18n, GalleryGroup group) => [
      if (galleryChapterLabel(i18n, group) case final label?) label,
      if (group.chapter case final chapter? when chapter > 0)
        i18n.t('gallery.chapter', {'n': chapter}),
    ];

/// `八`, `十`, `十七`, `二十一`: a number from 1 to 99 in Chinese numerals.
String _chineseNumber(int number) {
  assert(number > 0 && number < 100);
  const digits = ['', '一', '二', '三', '四', '五', '六', '七', '八', '九'];
  final tens = number ~/ 10;
  return [
    if (tens > 1) digits[tens],
    if (tens > 0) '十',
    digits[number % 10],
  ].join();
}

/// "0-1 Collapse · Before Operation", with what of it there is.
String galleryEpisodeLabel(GalleryEpisode episode) => [
      [episode.code, episode.name].where((text) => text.isNotEmpty).join(' '),
      episode.tag,
    ].where((text) => text.isNotEmpty).join(' · ');
