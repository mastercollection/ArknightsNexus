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
    expect(_count(search, RaSandTab.encounters), 7);
    expect(_count(search, RaSandTab.sites), 9);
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
