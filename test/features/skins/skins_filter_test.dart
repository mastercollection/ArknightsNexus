import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/skins.dart';
import 'package:arknight_nexus/features/skins/skins_filter.dart';
import 'package:arknight_nexus/services/normalizers/packs/skins_pack.dart';
import 'package:arknight_nexus/services/skin_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/skins/skins_fixture.dart';

/// 2026-12-26: Amiya's birthday sale runs.
const _now = 1798250000;

const _operators = {
  'char_002_amiya': SkinOperator(name: '아미야', codename: 'Amiya'),
  'char_2015_dusk': SkinOperator(name: '시', codename: 'Dusk'),
};

SkinsCatalog _catalog({bool includeUnreleased = true}) => SkinsCatalog(
      data: skinsFixtureData(),
      operators: _operators,
      includeUnreleased: includeUnreleased,
      now: _now,
    );

List<String> _ids(List<Outfit> outfits) =>
    [for (final outfit in outfits) outfit.id];

void main() {
  test('the search reads names, operators, series and illustrators', () {
    final catalog = _catalog();
    List<String> search(String query) =>
        _ids(catalog.search(SkinsFilter(query: query)));

    expect(search('초신성'), ['char_1035_wisdel@sale#14']);
    expect(search('  DUSK '), hasLength(2));
    expect(search('아미야'), hasLength(7));
    expect(search('coral coast'), [
      'char_1026_gvial2@summer#12',
      'char_311_mudrok@summer#6',
      'char_166_skfire@summer#1',
    ]);
    expect(search('noriZC'), ['char_249_mlyss@boc#8']);
    // Every word has to match, each anywhere.
    expect(search('dusk XII'), ['char_2015_dusk@nian#12']);
    expect(search('dusk toki'), isEmpty);
    expect(search(''), hasLength(catalog.outfits.length));
  });

  test('filters combine: any value of a group, every trait', () {
    final catalog = _catalog();
    expect(
      _ids(
        catalog.search(
          const SkinsFilter(brands: {'nian', 'boc'}, obtain: {'구매센터'}),
        ),
      ),
      [
        'char_2015_dusk@nian#12',
        'char_249_mlyss@boc#8',
        'char_2015_dusk@nian#7',
      ],
    );
    expect(
      _ids(catalog.search(const SkinsFilter(traits: {SkinTrait.onSale}))),
      [
        'char_002_amiya@sale#21',
        'char_1001_amiya2@sale#16',
        'char_1037_amiya3@sale#13',
      ],
    );
    expect(
      _ids(
        catalog.search(
          const SkinsFilter(
            traits: {SkinTrait.onSale, SkinTrait.rerun, SkinTrait.ownVoice},
          ),
        ),
      ),
      ['char_1001_amiya2@sale#16'],
    );
  });

  test('an unreleased outfit is found under the region\'s own words', () {
    final catalog = _catalog();
    expect(
      _ids(catalog.search(const SkinsFilter(obtain: {'구매센터'}))),
      contains('char_1045_svash2@sale#20'),
    );
    expect(
      catalog.counts(const SkinsFilter()).obtain.keys,
      isNot(contains('采购中心')),
    );
    expect(
      _catalog(includeUnreleased: false)
          .outfits
          .any((outfit) => outfit.isUnreleased),
      isFalse,
    );
  });

  test('sections by series follow the game and leave no outfit out', () {
    final catalog = _catalog();
    final sections =
        catalog.sections(const SkinsFilter(), SkinsGrouping.series);
    expect(
      [for (final section in sections) section.brand!.id],
      ['sale', 'epoque', 'nian', 'summer', 'winter', 'boc', 'crossover'],
    );
    expect(
      sections.expand((section) => section.outfits).length,
      catalog.outfits.length,
    );
  });

  test('sections by date start with what is unreleased', () {
    final sections =
        _catalog().sections(const SkinsFilter(), SkinsGrouping.newest);
    expect(sections.first.isUnreleased, isTrue);
    expect(_ids(sections.first.outfits), [
      'char_1045_svash2@sale#20',
      'char_1001_amiya2@casc#1',
    ]);
    final years = [for (final section in sections.skip(1)) section.year!];
    expect(years, [...years]..sort((a, b) => b.compareTo(a)));
    expect(years.first, 2026);
  });

  test('counts say what a value of the group would leave', () {
    final catalog = _catalog();
    final counts = catalog.counts(const SkinsFilter(brands: {'summer'}));
    // The other series keep their numbers: a second one widens the search.
    expect(counts.brands['sale'], 8);
    expect(counts.brands['summer'], 3);
    expect(counts.obtain['구매센터'], 3);
    expect(counts.obtain['이벤트'], 0);
    expect(counts.obtain.keys.first, '구매센터');
    expect(counts.traits[SkinTrait.dynamicArt], 1);
  });

  test('a series the table lacks still has a section', () {
    final catalog = SkinsCatalog(
      data: SkinsData(
        outfits: const [
          Outfit(
            id: 'char_1_a@new#1',
            operatorId: 'char_1_a',
            name: 'A',
            brandId: '',
            series: 'New',
            releasedAt: 1,
          ),
        ],
      ),
      operators: const {},
      includeUnreleased: true,
      now: _now,
    );
    final section =
        catalog.sections(const SkinsFilter(), SkinsGrouping.series).single;
    expect(section.brand!.name, 'New');
    expect(catalog.search(const SkinsFilter(query: 'char_1')), hasLength(1));
  });

  group('SkinService', () {
    test('reads the packs and lists what is on sale', () async {
      final service = SkinService(
        FakePackService()
          ..put(RegionCode.kr, skinsPack, skinsFixtureData())
          ..put(RegionCode.kr, skinsTextPack, skinTextsFixtureData()),
      );
      expect(
        _ids(await service.outfitsOf(RegionCode.kr, 'char_2015_dusk')),
        ['char_2015_dusk@nian#12', 'char_2015_dusk@nian#7'],
      );
      expect(
        (await service.outfit(RegionCode.kr, 'char_2015_dusk@nian#7'))!.name,
        '속세의 연기',
      );
      expect(await service.outfit(RegionCode.kr, 'nothing'), isNull);
      expect(
        (await service.loadTexts(RegionCode.kr)).texts['char_2015_dusk@nian#7'],
        isNotNull,
      );
      expect(
        _ids(await service.onSale(RegionCode.kr, now: skinTimeOf(_now))),
        [
          'char_002_amiya@sale#21',
          'char_1001_amiya2@sale#16',
          'char_1037_amiya3@sale#13',
        ],
      );
      // CN sells Pramanix the Prerita then, and KR does not.
      expect(
        await service.onSale(RegionCode.kr, now: skinTimeOf(1794000000)),
        isEmpty,
      );
    });
  });
}
