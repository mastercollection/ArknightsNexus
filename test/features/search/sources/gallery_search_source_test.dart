import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/gallery/gallery_tool.dart';
import 'package:arknight_nexus/features/search/sources/gallery_search_source.dart';
import 'package:arknight_nexus/services/normalizers/packs/gallery_pack.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../../support/fixtures/packs/gallery/gallery_fixture.dart';
import '../../../support/tool_test_support.dart';
import '../search_test_support.dart';

ProviderContainer _container({bool available = true}) => searchContainer(
      tools: [fakeTool(galleryTool.id, available: available)],
      overrides: [
        packServiceProvider.overrideWithValue(
          FakePackService()
            ..put(RegionCode.kr, galleryPack, galleryFixtureData()),
        ),
      ],
    );

void main() {
  test('by name, with the storyline and the illustrations on the row',
      () async {
    final hit = (await searchHits(_container(), 'gallery', '바벨')).single;
    expect(hit.id, 'setId_ssLine_act33side');
    expect(hit.title, '바벨');
    expect(hit.subtitle, '방주 · 일러스트 3개');
    expect(
      const GallerySearchSource().locationOf(hit.id),
      galleryGroupPath('setId_ssLine_act33side'),
    );
  });

  test('by storyline and by chapter, in the order of the gallery', () async {
    final container = _container();
    expect(hitIds(await searchHits(container, 'gallery', '내일을 위하여')), [
      'setId_mainline_0_1',
      'setId_mainline_0_2',
      'setId_mainline_2_6',
      'setId_mainline_3_1',
    ]);
    final chapter = await searchHits(container, 'gallery', '14');
    expect(hitIds(chapter), ['setId_mainline_2_6']);
    expect(chapter.single.subtitle, contains('14'));
  });

  test('only with the tool', () async {
    final without = _container(available: false);
    expect(await searchHits(without, 'gallery', '바벨'), isEmpty);
  });
}
