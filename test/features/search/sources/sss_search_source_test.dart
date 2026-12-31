import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/search/sources/sss_search_source.dart';
import 'package:arknight_nexus/features/sss/sss_tool.dart';
import 'package:arknight_nexus/services/normalizers/packs/tower_pack.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../../support/fixtures/packs/tower/tower_fixture.dart';
import '../../../support/tool_test_support.dart';
import '../search_test_support.dart';

ProviderContainer _container({
  bool available = true,
  UserData userData = const UserData(),
}) =>
    searchContainer(
      tools: [fakeTool(sssTool.id, available: available)],
      userData: userData,
      overrides: [
        packServiceProvider.overrideWithValue(
          FakePackService()..put(RegionCode.kr, towerPack, towerFixtureData()),
        ),
      ],
    );

void main() {
  test('by name, with the boss on the row', () async {
    final hit = (await searchHits(_container(), 'sss', '건설부지')).single;
    expect(hit.id, 'tower_n_05');
    expect(hit.title, '도솔레스 건설부지');
    expect(hit.subtitle, startsWith("'젊은이' 샌델 · "));
    expect(hit.subtitle, contains('도솔레스 보안부'));
    expect(
      const SssSearchSource().locationOf(hit.id),
      sssTowerPath('tower_n_05'),
    );
  });

  test('by boss and by client; a training ground says so', () async {
    final container = _container();
    expect(
      hitIds(await searchHits(container, 'sss', '무근의')),
      ['tower_n_11'],
    );
    expect(
      hitIds(await searchHits(container, 'sss', '수도원')),
      ['tower_n_09'],
    );
    final training = (await searchHits(container, 'sss', '훈련장')).single;
    expect(training.id, 'tower_tr_01');
    expect(training.subtitle, startsWith('훈련장'));
  });

  test('an unreleased area is marked, and hidden with the setting off',
      () async {
    final hit = (await searchHits(_container(), 'sss', '日达诺夫')).single;
    expect(hit.id, 'tower_n_21');
    expect(hit.unreleasedSource, 'cn');
    final hidden = _container(
      userData: const UserData(prefs: UserPrefs(includeUnreleased: false)),
    );
    expect(await searchHits(hidden, 'sss', '日达诺夫'), isEmpty);
    expect(await searchHits(hidden, 'sss', '도솔레스'), hasLength(1));
  });

  test('only with the tool', () async {
    final without = _container(available: false);
    expect(await searchHits(without, 'sss', '도솔레스'), isEmpty);
  });
}
