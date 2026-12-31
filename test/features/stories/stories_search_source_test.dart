import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/search/sources/search_source.dart';
import 'package:arknight_nexus/features/search/sources/stories_search_source.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/stories/stories_providers.dart';
import 'package:arknight_nexus/features/stories/stories_tool.dart';
import 'package:arknight_nexus/features/tools/tool_registry.dart';
import 'package:arknight_nexus/services/normalizers/packs/stories_pack.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/stories/stories_fixture.dart';
import '../../support/noop_app_logger.dart';
import 'stories_test_support.dart';

const _source = StoriesSearchSource();

void main() {
  T read<T>(
    T Function(Ref ref) body, {
    bool toolAvailable = true,
    bool includeUnreleased = true,
  }) {
    final container = ProviderContainer(
      overrides: [
        appLoggerProvider.overrideWithValue(NoopAppLogger()),
        packServiceProvider.overrideWithValue(
          FakePackService()
            ..put(RegionCode.kr, storiesPack, storiesAheadFixtureData()),
        ),
        includeUnreleasedProvider.overrideWithValue(includeUnreleased),
        storyOperatorsOfProvider
            .overrideWith((ref, region) async => storyTestOperators),
        nexusToolsProvider.overrideWithValue(
          [withAvailability(storiesTool, available: toolAvailable)],
        ),
      ],
    );
    addTearDown(container.dispose);
    return container.read(Provider(body));
  }

  test('is there with the tool only', () {
    expect(storiesTool.available, isTrue);
    expect(read(_source.available), isTrue);
    expect(read(_source.available, toolAvailable: false), isFalse);
  });

  test('finds sets by name and by operator', () async {
    final chapter = (await read((ref) => _source.search(ref, '자비의'))).single;
    expect(chapter.title, '자비의 등대');
    expect(chapter.subtitle, '메인 스토리 · 에피소드 14');
    expect(_source.locationOf(chapter.id), storySetPath('main_14'));

    final record = (await read((ref) => _source.search(ref, '로프'))).single;
    expect(record.title, '꽃 향수');
    expect(record.subtitle, '오퍼레이터 레코드 · 로프');
  });

  test('finds episodes by code and by name', () async {
    final hits = await read((ref) => _source.search(ref, '14-22'));
    expect(
      [
        for (final SearchHit(:code, :title, :subtitle) in hits)
          (code, title, subtitle),
      ],
      [
        ('14-22', '애수가 피어나는 때', '자비의 등대 · 작전 전'),
        ('14-22', '애수가 피어나는 때', '자비의 등대 · 작전 후'),
      ],
    );
    expect(
      _source.locationOf(hits.first.id),
      storyEpisodePath('main_14', 'level_main_14-20_beg'),
    );
    expect(
      (await read((ref) => _source.search(ref, '하이 눈'))).map((hit) => hit.id),
      ['1stact/level_a001_01_beg', '1stact/level_a001_01_end'],
    );
  });

  test('marks what a region ahead has, or leaves it out', () async {
    Future<List<(String, String?)>> hits(
      String needle, {
      bool includeUnreleased = true,
    }) async =>
        [
          for (final hit in await read(
            (ref) => _source.search(ref, needle),
            includeUnreleased: includeUnreleased,
          ))
            (hit.id, hit.unreleasedSource),
        ];
    expect(await hits('昨日海'), [('act52side', 'cn')]);
    expect(await hits('yw-st-1'), [('act52side/level_act52side_st01', 'cn')]);
    expect(await hits('昨日海', includeUnreleased: false), isEmpty);
    expect(await hits('yw-st-1', includeUnreleased: false), isEmpty);
    expect(
      await hits('자비의', includeUnreleased: false),
      [('main_14', null)],
    );
  });

  test('tells episodes of one name apart', () async {
    final hits = await read((ref) => _source.search(ref, '꽃 향수'));
    expect(
      [for (final hit in hits) hit.title],
      ['꽃 향수', '꽃 향수 (1/2)', '꽃 향수 (2/2)'],
    );
  });

  test('offers nothing before something is typed', () async {
    expect(await read((ref) => _source.search(ref, '')), isEmpty);
  });

  test('finds a recent hit again', () async {
    for (final id in ['main_1', 'main_1/level_main_01-01_beg']) {
      expect((await read((ref) => _source.find(ref, id)))?.id, id);
    }
    expect(await read((ref) => _source.find(ref, 'act99side')), isNull);
  });
}
