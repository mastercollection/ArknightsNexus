import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/features/medals/medals_settings.dart';
import 'package:arknight_nexus/features/medals/medals_tool.dart';
import 'package:arknight_nexus/features/search/search_match.dart';
import 'package:arknight_nexus/features/search/sources/medals_search_source.dart';
import 'package:arknight_nexus/features/search/sources/search_source.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/tools/tool_registry.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../../support/fixtures/packs/medals/medals_fixture.dart';
import '../../../support/noop_app_logger.dart';
import '../../../support/tool_test_support.dart';
import '../../home/home_test_support.dart';
import '../../medals/medals_test_support.dart';

const _source = MedalsSearchSource();

final _available = Provider((ref) => _source.available(ref));
final _hits = FutureProvider.family<List<SearchHit>, String>(
  (ref, text) => _source.search(ref, searchFold(text)),
);
final _find = FutureProvider.family<SearchHit?, String>(
  (ref, id) => _source.find(ref, id),
);

void main() {
  late FakePackService packs;

  ProviderContainer container({
    bool includeUnreleased = true,
    bool tool = true,
  }) {
    packs = medalsFakePacks();
    final container = ProviderContainer(
      overrides: [
        appLoggerProvider.overrideWithValue(NoopAppLogger()),
        packServiceProvider.overrideWithValue(packs),
        userDataServiceProvider.overrideWithValue(
          UserDataService(HomeMemoryUserDataRepository()),
        ),
        includeUnreleasedProvider.overrideWithValue(includeUnreleased),
        nexusToolsProvider
            .overrideWithValue([fakeTool(medalsTool.id, available: tool)]),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<List<String>> ids(ProviderContainer container, String text) async =>
      [for (final hit in await container.read(_hits(text).future)) hit.id];

  test('is there only while its tool is', () {
    expect(medalsTool.available, isTrue);
    expect(container().read(_available), isTrue);
    expect(container(tool: false).read(_available), isFalse);
  });

  test('loads nothing before something is typed', () async {
    expect(await ids(container(), ''), isEmpty);
    expect(packs.loads, isEmpty);
  });

  test('finds a medal by its name, with its set', () async {
    final hits = await container().read(_hits('미스의 허락').future);
    expect(hits.single.id, 'medal_activity_43side_02');
    expect(hits.single.title, "'미스의 허락'");
    expect(hits.single.subtitle, '붉게 물든 벨벳 훈장 세트');
    expect(hits.single.unreleasedSource, isNull);
    expect(
      _source.locationOf(hits.single.id),
      medalPath('medal_activity_43side_02'),
    );
  });

  test('finds a set by its name, then its medals', () async {
    final hits = await container().read(_hits('붉게 물든').future);
    expect(hits.first.id, 'set/medalGroupActivity43side');
    expect(hits.first.subtitle, '훈장 세트 · 11개');
    expect(
      _source.locationOf(hits.first.id),
      medalGroupPath('medalGroupActivity43side'),
    );
    expect(
      [for (final hit in hits.skip(1)) hit.id],
      medalsFixtureData().set('medalGroupActivity43side')!.medalIds,
    );
  });

  test('tells an advanced medal from the one it is named after', () async {
    final hits = await container().read(_hits("'주연'").future);
    expect(
      {for (final hit in hits) hit.id: hit.label},
      {
        'medal_activity_43side_10': '',
        'medal_activity_43side_105': medalsTestI18n.t('medals.grade.advanced'),
      },
    );
  });

  test('leaves a hidden medal out until the user shows them', () async {
    final all = container();
    // Keeps the settings for the test, as a page would.
    all.listen(medalsSettingsProvider, (_, __) {});
    const id = 'medal_hidden_24side_02';
    expect(await ids(all, '불길의 수렵창'), isEmpty);
    expect(await all.read(_find(id).future), isNull);

    final settings = all.read(medalsSettingsProvider);
    while (!settings.isLoaded) {
      await Future<void>.delayed(Duration.zero);
    }
    settings.showHidden = true;
    expect(await ids(all, '불길의 수렵창'), [id]);
    expect((await all.read(_find(id).future))?.id, id);
  });

  test('leaves what the region lacks out with the other unreleased content',
      () async {
    final all = container();
    final hits = await all.read(_hits('时间啊').future);
    expect(hits.first.id, 'set/medalGroupActivity55side');
    expect({for (final hit in hits) hit.unreleasedSource}, {'cn'});

    final hidden = container(includeUnreleased: false);
    expect(await ids(hidden, '时间啊'), isEmpty);
    expect(
      await hidden.read(_find('set/medalGroupActivity55side').future),
      isNull,
    );
    expect(
      await hidden.read(_find('set/medalGroupActivity43side').future),
      isNotNull,
    );
  });

  test('finds an earlier hit again, or nothing', () async {
    final all = container();
    expect(
      (await all.read(_find('medal_player_lv_01').future))?.subtitle,
      '경력 훈장',
    );
    expect(await all.read(_find('no_such').future), isNull);
  });
}
