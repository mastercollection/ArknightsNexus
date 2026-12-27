import '../../data_sources/region_code.dart';
import '../../i18n/nexus_i18n.dart';

/// "Episode 8", `第八章`, as the game's zone table writes it. The label is ours
/// because that table names chapters only up to the fourteenth this way.
String chapterLabel(NexusI18n i18n, int chapter) => chapter == 0
    ? i18n.t('gallery.chapter.prologue')
    : i18n.t('gallery.chapter', {
        'n': switch (i18n.region) {
          RegionCode.cn ||
          RegionCode.jp ||
          RegionCode.tw =>
            _chineseNumber(chapter),
          RegionCode.kr || RegionCode.en => chapter,
        },
      });

/// What a text filter finds [chapter] by: its label, and the same with the
/// number in digits (`第8章`).
List<String> chapterNames(NexusI18n i18n, int chapter) => [
      chapterLabel(i18n, chapter),
      if (chapter > 0) i18n.t('gallery.chapter', {'n': chapter}),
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
