import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/gallery/gallery_filter.dart';
import 'package:arknight_nexus/features/gallery/gallery_format.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures/packs/gallery/gallery_fixture.dart';

void main() {
  const i18n = NexusI18n(RegionCode.kr);
  final data = galleryFixtureData();

  GalleryMatches search(String query, {bool captions = true}) => searchGallery(
        data,
        query,
        captions: captions,
        chapterLabel: (group) => galleryChapterLabel(i18n, group),
      );
  List<String> titles(GalleryMatches matches) =>
      [for (final hit in matches.illustrations) hit.illustration.title];

  test('stories are found by name and by chapter', () {
    expect(search('암흑').groups.map((group) => group.name), [
      '암흑 시대·상',
      '암흑 시대·하',
    ]);
    expect(search('에피소드 15').groups.single.setId, 'main_15');
    expect(search('프롤로그').groups.single.setId, 'main_0');
  });

  test('illustrations are found by title and by episode', () {
    expect(titles(search('배회', captions: false)), ['배회']);
    final byCode = search('0-1', captions: false);
    expect(byCode.illustrations, isNotEmpty);
    expect(
      byCode.illustrations.map((hit) => hit.illustration.episode!.code),
      everyElement(contains('0-1')),
    );
    final byName = search(' 붕괴 ', captions: false);
    expect(byName.illustrations.first.group.setId, 'main_0');
  });

  test('a caption is searched only where captions show', () {
    expect(titles(search('그녀에겐 네가')), ['배회']);
    expect(search('그녀에겐 네가', captions: false).isEmpty, isTrue);
  });

  test('every word counts, whatever its case', () {
    expect(titles(search('prts', captions: false)), ['PRTS']);
    expect(search('prts 배회').isEmpty, isTrue);
  });

  test('sizes are round figures of 1.3 MB a picture', () {
    expect(gallerySizeText(1), '1.3');
    expect(gallerySizeText(7), '9.1');
    expect(gallerySizeText(8), '10');
    expect(gallerySizeText(41), '53');
  });

  test('an episode without a code shows its name', () {
    final episode =
        data.group('setId_ssLine_act21mini')!.illustrations.last.episode!;
    expect(galleryEpisodeLabel(episode), '팬데믹 · 브릿지');
    expect(
      galleryEpisodeLabel(
        data.group('setId_mainline_0_1')!.illustrations[4].episode!,
      ),
      '0-1 붕괴 · 작전 전',
    );
  });
}
