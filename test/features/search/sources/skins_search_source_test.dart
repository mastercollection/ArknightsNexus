import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/search/sources/search_source.dart';
import 'package:arknight_nexus/features/search/sources/skins_search_source.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/features/skins/skins_filter.dart';
import 'package:arknight_nexus/features/skins/skins_providers.dart';
import 'package:arknight_nexus/features/skins/skins_tool.dart';
import 'package:arknight_nexus/services/normalizers/packs/skins_pack.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../../support/fixtures/packs/skins/skins_fixture.dart';
import '../../../support/tool_test_support.dart';
import '../search_test_support.dart';

const _operators = {
  'char_002_amiya': SkinOperator(name: '아미야', codename: 'Amiya'),
  'char_2015_dusk': SkinOperator(name: '시', codename: 'Dusk'),
};

FakePackService _packs() =>
    FakePackService()..put(RegionCode.kr, skinsPack, skinsFixtureData());

ProviderContainer _container({
  FakePackService? packs,
  UserData userData = const UserData(),
  List<Override> overrides = const [],
}) =>
    searchContainer(
      tools: [fakeTool(skinsTool.id)],
      userData: userData,
      overrides: [
        packServiceProvider.overrideWithValue(packs ?? _packs()),
        skinOperatorsOfProvider.overrideWith((ref, _) async => _operators),
        ...overrides,
      ],
    );

void main() {
  test('by name, with the operator and the series on the row', () async {
    final hit = (await searchHits(_container(), 'skins', '속세의')).single;
    expect(hit.id, 'char_2015_dusk/char_2015_dusk@nian#7');
    expect(hit.title, '속세의 연기');
    expect(hit.subtitle, '시 · 0011 디자인/VI');
    expect(hit.art, SearchArt.operator);
    expect(hit.artId, isNotEmpty);
    expect(
      const SkinsSearchSource().locationOf(hit.id),
      skinsOperatorPath('char_2015_dusk'),
    );
  });

  test('by operator in both scripts, series and illustrator', () async {
    final container = _container();
    for (final text in ['아미야', 'amiya']) {
      expect(await searchHits(container, 'skins', text), hasLength(7));
    }
    expect(
      hitIds(await searchHits(container, 'skins', '에포크')),
      containsAll([
        'char_212_ansel/char_212_ansel@epoque#29',
        'char_113_cqbw/char_113_cqbw@epoque#7',
      ]),
    );
    expect(
      hitIds(await searchHits(container, 'skins', 'NoriZC')),
      ['char_249_mlyss/char_249_mlyss@boc#8'],
    );
  });

  test("the outfits of Amiya's other forms name the class and open her page",
      () async {
    final hit = (await searchHits(_container(), 'skins', '독주')).single;
    expect(hit.id, 'char_002_amiya/char_1037_amiya3@sale#13');
    expect(hit.subtitle, startsWith('아미야 · 메딕 · '));
    expect(
      const SkinsSearchSource().locationOf(hit.id),
      skinsOperatorPath('char_002_amiya'),
    );
  });

  test('unreleased outfits are marked, and hidden with the setting off',
      () async {
    final hit = (await searchHits(_container(), 'skins', '雪覆伦城')).single;
    expect(hit.unreleasedSource, 'cn');
    final hidden = _container(
      userData: const UserData(prefs: UserPrefs(includeUnreleased: false)),
    );
    expect(await searchHits(hidden, 'skins', '雪覆伦城'), isEmpty);
    expect(await searchHits(hidden, 'skins', '신성'), hasLength(1));
  });

  test('an operator without a name is left out of the row, not its outfit',
      () async {
    for (final container in [
      _container(),
      _container(
        overrides: [
          skinOperatorsOfProvider.overrideWith(
            (ref, _) => Future<Map<String, SkinOperator>>.error('no snapshot'),
          ),
        ],
      ),
      _container(
        overrides: [
          regionSnapshotOfProvider.overrideWith((ref, _) async => null),
        ],
      ),
    ]) {
      final hit = (await searchHits(container, 'skins', '고요한')).single;
      expect(hit.subtitle, '코랄코스트/VI');
    }
  });

  test('without the tool there is no source, without the pack an error',
      () async {
    final without = searchContainer(
      tools: const [],
      overrides: [packServiceProvider.overrideWithValue(_packs())],
    );
    expect(await searchHits(without, 'skins', '초신성'), isEmpty);
    await expectLater(
      searchHits(_container(packs: FakePackService()), 'skins', '초신성'),
      throwsA(anything),
    );
  });
}
