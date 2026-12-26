import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/packs/item_extras.dart';
import 'package:arknight_nexus/features/items/item_codex.dart';
import 'package:arknight_nexus/features/items/item_format.dart';
import 'package:arknight_nexus/features/items/item_usage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures/packs/item_extras/item_extras_fixture.dart';
import 'items_test_support.dart';

void main() {
  late ItemCodex codex;
  late EventsData events;
  late ItemEventIndex eventIndex;
  late ItemExtras extras;

  setUpAll(() {
    codex = ItemCodex.ofSnapshot(loadItemsSnapshot());
    events = loadItemsEvents();
    eventIndex = ItemEventIndex.of(events);
    extras = itemExtrasFixtureData();
  });

  ItemEntry item(String id) => codex.byId[id]!;
  Set<ItemSource> sourcesOf(ItemGroup group) => itemSourcesOf(
        group,
        codex: codex,
        events: eventIndex,
        extras: extras,
      );
  ItemGroup groupOf(String id) => codex.groups.firstWhere(
        (group) => group.versions.any((item) => item.itemId == id),
      );
  ItemListResult filter(ItemFilters filters) => filterItemGroups(
        codex.groups,
        filters,
        sourcesOf: sourcesOf,
        events: eventIndex,
      );
  List<String> ids(ItemListResult result) =>
      [for (final group in result.groups) group.item.itemId];

  group('item kinds', () {
    test('cover every type of the real tables', () {
      const expected = {
        '4001': ItemKind.currency,
        '4003': ItemKind.currency,
        // Filed as a material, spent in a shop.
        '4006': ItemKind.currency,
        '2004': ItemKind.exp,
        '3303': ItemKind.skill,
        'mod_unlock_token': ItemKind.module,
        '3211': ItemKind.chip,
        '30012': ItemKind.material,
        '3141': ItemKind.material,
        'tier6_pioneer': ItemKind.token,
        'p_char_285_medic2': ItemKind.operatorToken,
        'voucher_full_ceylon': ItemKind.operatorToken,
        'voucher_vigil': ItemKind.operatorToken,
        'favor_add_ulika': ItemKind.operatorToken,
        'voucher_chip': ItemKind.voucher,
        'renamingCard': ItemKind.voucher,
        'LINKAGE_TKT_GACHA_10_3602': ItemKind.voucher,
        'itempack_mod_7': ItemKind.pack,
        'randomMaterialRune_0': ItemKind.pack,
        'ap_supply_lt_100': ItemKind.sanity,
        'act43side_token_phantom_rep_1': ItemKind.event,
        'uni_set_guitar': ItemKind.furniture,
        'emoticon_basic': ItemKind.other,
      };
      expect(
        {for (final id in expected.keys) id: itemKindOf(item(id))},
        expected,
      );
    });

    test('file an unknown type under other', () {
      const unknown = ItemEntry(
        itemId: 'new_thing',
        name: 'New',
        description: '',
        rarity: 'TIER_5',
        iconId: '',
        sortId: 0,
        usage: '',
        obtainApproach: '',
        classifyType: 'NONE',
        itemType: '4711',
      );
      expect(itemKindOf(unknown), ItemKind.other);
      expect(itemShownTierOf(unknown, ItemKind.other), 0);
    });

    test('find the operator of a token in its id', () {
      expect(operatorIdOfToken('p_char_285_medic2'), 'char_285_medic2');
      expect(operatorIdOfToken('class_p_char_123_fang'), 'char_123_fang');
      expect(operatorIdOfToken('voucher_vigil'), isNull);
    });
  });

  test('versions of one item are one group', () {
    expect(codex.groups.length, codex.items.length - 2);
    expect(
      [for (final item in groupOf('renamingCard').versions) item.itemId],
      ['renamingCard', 'renamingCard_0_018'],
    );
    expect(
      [
        for (final item
            in codex.otherVersionsOf('act43side_token_phantom_rep_1'))
          item.itemId,
      ],
      ['act43side_token_phantom'],
    );
    expect(codex.otherVersionsOf('30012'), isEmpty);
  });

  test('knows where an item comes from', () {
    expect(
      sourcesOf(groupOf('30012')),
      {ItemSource.stage, ItemSource.craft, ItemSource.shop},
    );
    expect(sourcesOf(groupOf('31104')), {ItemSource.craft, ItemSource.shop});
    expect(
      sourcesOf(groupOf('act43side_token_phantom')),
      {ItemSource.stage, ItemSource.event},
    );
    expect(sourcesOf(groupOf('emoticon_basic')), isEmpty);
    // Without the packs the shops are unknown, the event items are not.
    expect(
      itemSourcesOf(
        groupOf('act17side_token_compass_rep_1'),
        codex: null,
        events: ItemEventIndex.empty,
      ),
      {ItemSource.event},
    );
    expect(
      itemSourcesOf(
        groupOf('30012'),
        codex: null,
        events: ItemEventIndex.empty,
      ),
      {ItemSource.stage, ItemSource.craft},
    );
  });

  test('takes the stages of the reward lists when the item lists none', () {
    final compass = item('act17side_token_compass_rep_1');
    expect(compass.stageDropList, isEmpty);
    expect(
      [for (final source in codex.stageSourcesOf(compass)) source.stage.code],
      ['SN-1', 'SN-2'],
    );
  });

  group('filters', () {
    test('combine categories, tiers and sources', () {
      expect(
        ids(
          filter(
            const ItemFilters(
              kinds: {ItemKind.material, ItemKind.chip},
              tiers: {3},
            ),
          ),
        ),
        unorderedEquals(['30013', '3211']),
      );
      expect(
        ids(filter(const ItemFilters(sources: {ItemSource.shop}))),
        containsAll(['30012', '31104']),
      );
      expect(
        ids(
          filter(
            const ItemFilters(
              kinds: {ItemKind.event},
              sources: {ItemSource.craft},
            ),
          ),
        ),
        isEmpty,
      );
    });

    test('count each choice as the other filters are', () {
      final all = filter(const ItemFilters());
      expect(all.groups.length, all.total);
      expect(all.kindCounts[ItemKind.chip], 4);
      final result = filter(
        const ItemFilters(kinds: {ItemKind.chip}, tiers: {3}),
      );
      // The categories count within tier 3, the tiers within the chips.
      expect(result.kindCounts[ItemKind.chip], 1);
      expect(result.kindCounts[ItemKind.material], 1);
      expect(result.kindCounts[ItemKind.currency], 0);
      expect(result.tierCounts.keys, [1, 2, 3, 4, 5, 6]);
      expect(result.tierCounts[3], 1);
      expect(const ItemFilters(tiers: {3}, query: 'x').activeCount, 1);
      expect(
        const ItemFilters(tiers: {3}, query: 'x').cleared().query,
        'x',
      );
    });

    test('search names, texts and the names of events', () {
      expect(
        ids(filter(const ItemFilters(query: '스툴티페라'))),
        ['act17side_token_compass_rep_1'],
      );
      expect(
        ids(filter(const ItemFilters(query: '붉게 물든 벨벳'))),
        ['act43side_token_phantom'],
      );
      // The id of a version finds its group.
      expect(
        ids(filter(const ItemFilters(query: 'RENAMINGCARD_0'))),
        ['renamingCard'],
      );
    });
  });

  test('sorts event items by their newest event', () {
    final groups = [
      groupOf('act17side_token_compass_rep_1'),
      groupOf('30012'),
      groupOf('act43side_token_phantom'),
    ];
    expect(
      [
        for (final group in eventGroupsNewestFirst(groups, eventIndex))
          group.item.itemId,
      ],
      ['act43side_token_phantom', 'act17side_token_compass_rep_1', '30012'],
    );
  });

  group('uses', () {
    test('add up what each operator needs by where it goes', () {
      final uses = ItemUses.of(loadItemsSnapshot().operators);
      final aphris = uses
          .of('31104')
          .firstWhere((use) => use.operatorId == 'char_4229_aphris');
      expect(aphris.promotion, greaterThan(0));
      expect(
        aphris.total,
        aphris.promotion + aphris.skill + aphris.mastery + aphris.module,
      );
      for (final uses in [uses.of('30012'), uses.of('4001')]) {
        final totals = [for (final use in uses) use.total];
        expect(totals, isNotEmpty);
        expect(totals, [...totals]..sort((a, b) => b.compareTo(a)));
      }
      expect(uses.of('emoticon_basic'), isEmpty);
    });

    test('list the recipes that make and take an item', () {
      final recipes = ItemRecipes(codex.formulas);
      final making = recipes.making('30013').single;
      expect(making.roomId, 'WORKSHOP');
      expect(making.roomLevel, 2);
      expect(making.count, 1);
      expect(making.lmdCost, 200);
      expect(making.byproductRate, 0.1);
      expect(making.byproducts, hasLength(6));
      expect(making.byproducts.first.itemId, '30012');
      expect(making.byproducts.first.share, closeTo(15 / 57, 1e-9));
      expect(making.usesOf('30012'), 5);

      expect(
        [for (final recipe in recipes.using('30012')) recipe.itemId],
        ['30013', '3141'],
      );
      // Both ways to make a shard, and LMD as an ingredient or a fee.
      expect(recipes.making('3141'), hasLength(2));
      expect(recipes.making('3141').first.roomId, 'MANUFACTURE');
      expect(recipes.making('3141').first.usesOf('4001'), 1600);
      expect(
        recipes.using('4001').map((recipe) => recipe.itemId),
        containsAll(['30013', '3141']),
      );
    });
  });

  group('drop stages', () {
    Map<ItemDropArea, List<ItemDropZone>> drops(
      String id, {
      EventsData? events,
    }) =>
        groupDropStages(
          codex.stageSourcesOf(item(id)),
          events: events,
          now: itemsFixtureNowSeconds,
        );

    test('stand by area and zone, each code once', () {
      final areas = drops('30013', events: events);
      expect(areas.keys, [ItemDropArea.mainStory, ItemDropArea.event]);
      expect(
        [
          for (final zone in areas[ItemDropArea.mainStory]!)
            for (final source in zone.stages)
              (source.stage.code, source.stage.diffGroup == 'TOUGH'),
        ],
        // 16-16 is listed twice, as itself and as its six-star variant.
        [
          ('2-4', false),
          ('4-6', false),
          ('10-6', false),
          ('10-6', true),
          ('16-16', false),
        ],
      );
      final event = areas[ItemDropArea.event]!.single;
      expect(event.event?.id, 'act48side');
      expect(event.title, '아테누스 복수록');
      expect(event.stages.single.frequency, 'ALWAYS');
    });

    test('of a running event come under its name', () {
      final areas = drops('act43side_token_phantom_rep_1', events: events);
      final zone = areas[ItemDropArea.event]!.single;
      expect(zone.event?.id, 'act43sre');
      expect(zone.event!.isOpenAt(itemsFixtureNowSeconds), isTrue);
    });

    test('keep the zone names without the events pack', () {
      final zone = drops('30013')[ItemDropArea.event]!.single;
      expect(zone.event, isNull);
      expect(zone.title, '신전 의식');
    });

    test('name the towers', () {
      final areas = drops('mod_update_token_1', events: events);
      expect(areas.keys, contains(ItemDropArea.sss));
      for (final zone in areas[ItemDropArea.sss]!) {
        expect(zone.title.startsWith('tower_'), zone.closedTower != null);
      }
    });

    test('number a closed tower, which has no name any more', () {
      List<int?> closed(EventsData? events) => [
            for (final zone in drops(
              'mod_update_token_1',
              events: events,
            )[ItemDropArea.sss]!)
              if (zone.title == 'tower_n_01') zone.closedTower,
          ];
      expect(closed(events), [1]);
      // Without the pack every tower is nameless: nothing says it is closed.
      expect(closed(null), [null]);
    });

    test('keep every Annihilation map of a country', () {
      List<(String, String)> maps(EventsData? events) => [
            for (final zone
                in drops('4003', events: events)[ItemDropArea.annihilation]!)
              for (final source in zone.stages)
                (zone.title, source.stage.stageId),
          ];
      const both = [('우르수스', 'camp_01'), ('우르수스', 'camp_r_02')];
      expect(maps(events), both);
      // The code of the maps names the country without the pack.
      expect(maps(null), both);
    });
  });
}
