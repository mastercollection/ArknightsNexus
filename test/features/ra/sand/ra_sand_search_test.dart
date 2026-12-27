import 'package:arknight_nexus/features/ra/sand/ra_sand_races_tab.dart';
import 'package:arknight_nexus/features/ra/sand/ra_sand_routes.dart';
import 'package:arknight_nexus/features/ra/sand/ra_sand_search.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/ra_sand/ra_sand_fixture.dart';

RaSandSearch _search(String query, [RaSandNames names = const RaSandNames()]) =>
    RaSandSearch(
      query: query,
      catalogue: raSandFixtureCatalogue,
      names: names,
    );

int? _count(RaSandSearch search, RaSandTab tab) => search.count(
      tab,
      regions: raSandFixtureRegions,
      events: raSandFixtureEvents,
      rift: raSandFixtureRift,
    );

void main() {
  test('nothing typed leaves everything, the items by kind', () {
    final search = _search('  ');
    expect(search.isEmpty, isTrue);
    final items = search.items();
    expect(items, hasLength(raSandFixtureCatalogue.items.length));
    expect(items.first.name, '목재');
    // With what stands below them: three effects; three zones, one effect
    // of a zone and two upgrades.
    expect(_count(search, RaSandTab.encounters), 7 + 3);
    expect(_count(search, RaSandTab.sites), 11 + 3 + 1 + 2);
  });

  test('the same name comes first, then those that have the text', () {
    final names = [for (final item in _search('철광석').items()) item.name];
    expect(names.first, '철광석');
    expect(names, contains('제련대 I'));
    expect(
      [for (final item in _search('제련대').items()) item.name].take(3),
      ['제련대 I', '제련대 II', '제련대 III'],
    );
  });

  test('a dish is found by its ingredients and its effect', () {
    expect(
      [
        for (final food in _search('뼈다귀').dishes())
          raSandFixtureCatalogue.nameOf(food.itemId),
      ],
      ['조미 건량'],
    );
    expect(_search('hp').dishes(), isNotEmpty);
  });

  test('a building is one entry for all of its levels', () {
    final found = _search('제련대 III').crafts().single;
    expect(found, hasLength(3));
    expect(found.first.level, 0);
  });

  test('a site is found by what it gives', () {
    expect(
      [
        for (final site in _search('철광석').sites(raSandFixtureRegions)) site.id,
      ],
      ['sandbox_1_03', 'sandbox_1_14'],
    );
  });

  test('enemies are found by the name of the snapshot', () {
    const names = RaSandNames(enemies: {'enemy_7006_xbcrab': '크랙핀서'});
    expect(
      _search('크랙핀서', names).foes(raSandFixtureRegions).single.enemyId,
      'enemy_7006_xbcrab',
    );
    expect(_search('크랙핀서').foes(raSandFixtureRegions), isEmpty);
  });

  test('what stands below the lists is found too', () {
    const names = RaSandNames(traps: {'trap_412_redtower': '붉은 탑'});
    expect(
      _search('아라키슈투').zones(raSandFixtureRegions).single.name,
      '아라키슈투 정글',
    );
    // By its name and by what it takes.
    for (final text in ['초소', '정찰 시설']) {
      expect(
        _search(text).upgrades(raSandFixtureRegions).single.name,
        '초소',
      );
    }
    expect(_search('순금 원석').smelting(), hasLength(3));
    expect(
      _search('셸비스트').effects(raSandFixtureEvents).single.text,
      contains('스파인드 셸비스트'),
    );
    expect(
      _search('붉은 탑', names).devices(raSandFixtureRegions).single.unitId,
      'trap_412_redtower',
    );
    expect(_count(_search('아라키슈투'), RaSandTab.sites), greaterThan(0));
    expect(_count(_search('붉은 탑', names), RaSandTab.enemies), 1);
  });

  test('the races, the logistics and the challenges are found', () {
    // By the name of the wild one, and by its own.
    const wild = RaSandNames(enemies: {'enemy_7045_xbtd': '야생 돌격'});
    expect(_search('야생 돌격', wild).racers().single.name, '돌격 원석충');
    expect(_search('원석충').racers(), hasLength(4));
    expect(_search('기본 특성').raceTraits().single.isBorn, isTrue);
    expect(_search('견인기').raceItems(), hasLength(1));
    expect(_search('두안나').medals(), hasLength(1));
    expect(
      _search('가드').logistics((id) => id == 'WARRIOR' ? '가드' : id),
      hasLength(1),
    );
    const reward = RaSandNames(items: {'4001': (name: '용문폐', iconId: '')});
    expect(_search('용문폐', reward).challenges(raSandFixtureRegions).length, 2);
    // Only the battle's text has the number.
    expect(
      _search('회복 효과 +20%').challenges(raSandFixtureRegions).single.name,
      '폭주',
    );
  });

  test('racers with the same value keep their order', () {
    final racers = raSandFixtureCatalogue.races.racers;
    List<String> names(int? index) => [
          for (final racer in raSandRacersBy(racers, index))
            racer.name.split(' ').first,
        ];
    expect(names(null), ['돌격', '날개', '폭렬', '작열']);
    expect(names(0), ['돌격', '폭렬', '날개', '작열']);
    // Weight 5, 3, 2 and 2.
    expect(names(4), ['돌격', '폭렬', '날개', '작열']);
  });

  test('every tab says how much it has', () {
    final search = _search('철광석');
    expect(
      {
        for (final tab in RaSandTab.values)
          if ((_count(search, tab) ?? 0) > 0) tab,
      },
      {
        RaSandTab.items,
        RaSandTab.crafts,
        RaSandTab.sites,
        RaSandTab.enemies,
        RaSandTab.shop,
      },
    );
    final nothing = _search('zzz');
    for (final tab in RaSandTab.values) {
      expect(_count(nothing, tab), 0, reason: tab.name);
    }
  });

  test('a part that is not there has no count', () {
    final search = _search('철광석');
    expect(search.count(RaSandTab.items), 2);
    expect(search.count(RaSandTab.sites), isNull);
    expect(search.count(RaSandTab.weather), isNull);
    expect(search.count(RaSandTab.rift), isNull);
  });

  test('colours are not searched, names in brackets are', () {
    expect(
      raSandPlain('<@ba.vup>+10%</> <벼> <color=#f00>x</color>'),
      '+10% <벼> x',
    );
  });
}
