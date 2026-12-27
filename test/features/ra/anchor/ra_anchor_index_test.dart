import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/ra_anchor.dart';
import 'package:arknight_nexus/features/ra/anchor/ra_anchor_index.dart';
import 'package:arknight_nexus/features/ra/anchor/ra_anchor_paths.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/ra_anchor/ra_anchor_fixture.dart';

void main() {
  final index = RaAnchorIndex(raAnchorFixtureGuide(RegionCode.kr));
  final guide = index.guide;

  test('names are the region\'s, an unknown id stays an id', () {
    expect(index.nameOf('sandbox_2_wood'), '목재');
    expect(index.nameOf('nothing'), 'nothing');
    expect(index.item('nothing'), isNull);
    expect(index.stage('nothing'), isNull);
    expect(index.stageByCode('RA-5')?.id, 'sandbox_2_05');
  });

  test('a chain is the same from each of its levels', () {
    const ids = [
      'sandbox_2_building_base_pdline_1',
      'sandbox_2_building_base_pdline_2',
      'sandbox_2_building_base_pdline_3',
    ];
    for (final id in ids) {
      expect(index.chainOf(id).map((level) => level.itemId), ids, reason: id);
    }
    expect(index.chainOf('sandbox_2_wood'), isEmpty);
    expect(
      index.chains.map((chain) => chain.first.itemId),
      [
        'sandbox_2_building_base_pdline_1',
        'sandbox_2_building_base_pdline_9',
        'sandbox_2_building_base_pdline_6',
        'sandbox_2_building_base_pdline_8',
        'sandbox_2_building_base_pdline_39',
        'sandbox_2_building_base_path_1',
        'sandbox_2_building_base_decoration_7',
        'sandbox_2_animal_base_1',
        'sandbox_2_animal_base_11',
        'sandbox_2_animal_base_s_1',
      ],
    );
  });

  test('what an item is made from and good for', () {
    expect(
      index.processesMaking('sandbox_2_plank').single.id,
      'sandbox_2_p_plank_wood',
    );
    expect(
      index.processesTaking('sandbox_2_wood').single.outputId,
      'sandbox_2_plank',
    );
    expect(
      index.blueprintMaking('sandbox_2_building_infrastructure_1')?.itemId,
      'sandbox_2_recipe_infrastructure_1',
    );
    expect(
      index.blueprintsTaking('sandbox_2_wood').map((e) => e.outputId),
      contains('sandbox_2_building_process_1'),
    );
    expect(
      index.dishesTaking('sandbox_2_venison').single.itemId,
      'sandbox_2_food_1',
    );
    expect(
      index.upgradesTaking('sandbox_2_basegoldEx').single.itemId,
      'sandbox_2_building_base_pdline_3',
    );
    expect(
      index.tasksTaking('sandbox_2_wood').map((task) => task.id),
      contains('quest_stage01_1'),
    );
  });

  group('the rewards of a task', () {
    List<(String, int)> certain(String id) => [
          for (final amount in index.rewardsOf(index.task(id)!).certain)
            (amount.itemId.replaceFirst('sandbox_2_', ''), amount.count),
        ];
    List<RaAnchorDraw> draws(String id) =>
        index.rewardsOf(index.task(id)!).draws;

    test('of three pools with one row each are all certain', () {
      expect(
        certain('quest_campaign_15_1a'),
        [('wood', 40), ('stone', 30), ('iron', 20)],
      );
      expect(draws('quest_campaign_15_1a'), isEmpty);
    });

    test('of a pool named three times are three draws', () {
      expect(index.task('quest_stage12_1')!.rewards, hasLength(3));
      expect(certain('quest_stage12_1'), isEmpty);
      final draw = draws('quest_stage12_1').single;
      expect(draw.times, 3);
      expect(draw.options.map((option) => option.itemId), [
        'sandbox_2_wood',
        'sandbox_2_stone',
        'sandbox_2_iron',
      ]);
    });

    test('of different pools are kept apart', () {
      expect(certain('quest_stage01_3'), [('gold', 10)]);
      expect(draws('quest_stage01_3').single.options, hasLength(2));
      final two = draws('quest_stage13_4');
      expect(two.map((draw) => draw.times), [1, 1]);
      expect(two.first.options.first.itemId, 'sandbox_2_wood');
      expect(two.last.options.first.itemId, 'sandbox_2_plank');
    });

    test('name an item once with all its numbers', () {
      final options = draws('quest_resource_1').single.options;
      expect(options.map((option) => option.itemId), [
        'sandbox_2_wood',
        'sandbox_2_stone',
      ]);
      expect(options.first.counts, [19, 27]);
    });

    test('that are certain twice are added up, equal rows are one', () {
      const row =
          RaAnchorDropRow(itemId: 'sandbox_2_gold', count: 5, chance: 0.5);
      const task = RaAnchorTask(
        id: 'task',
        text: '',
        kind: 'build',
        rewards: ['one', 'one', 'other'],
      );
      final rewards = RaAnchorIndex(
        const RaAnchorGuide(
          textRegion: 'cn',
          tasks: [task],
          rewardPools: {
            'one': [row, row],
            'other': [row],
          },
        ),
      ).rewardsOf(task);
      expect(rewards.certain.single.count, 15);
      expect(rewards.draws, isEmpty);
    });

    test('lead back from the item, in the search too', () {
      final ids = index.tasksGiving('sandbox_2_relic_7').map((task) => task.id);
      expect(ids, ['quest_resource_3']);
      expect(index.tasksGiving('sandbox_2_salt'), isEmpty);
      expect(
        index
            .search(guide.tasks, index.nameOf('sandbox_2_relic_7'))
            .map((task) => task.id),
        ids,
      );
    });
  });

  test('a blueprint only a refresh offers is kept apart', () {
    final pools = guide.blueprintPools;
    final stage = index.stage('sandbox_2_20')!;
    final offered = {
      for (final milestone in stage.milestones) ...pools[milestone.poolId]!,
    };
    final later =
        pools['recipe_pool_all_20']!.firstWhere((id) => !offered.contains(id));
    expect(index.stagesOffering(later), isNot(contains(stage)));
    expect(index.stagesOfferingAfterRefresh(later), contains(stage));
    expect(index.stagesOffering(offered.first), contains(stage));
    expect(
      index.stagesOfferingAfterRefresh(offered.first),
      isNot(contains(stage)),
    );
  });

  test('drops leave out rows that give none', () {
    final gold = index.dropsOf('sandbox_2_gold');
    expect(gold, isNotEmpty);
    for (final (_, row) in gold) {
      expect(row.count, greaterThan(0));
    }
    expect(
      index.dropsOf('sandbox_2_venison').single.$1.sourceId,
      'enemy_7004_xbdeer',
    );
  });

  test('the maps of a stage, and those that are a guess', () {
    final scenario = index.stage('sandbox_2_05')!;
    expect(index.mapsOf(scenario), hasLength(6));
    expect(index.hasInferredMaps(scenario), isFalse);

    final frontier = index.stage('sandbox_2_20')!;
    expect(index.mapsOf(frontier), guide.pools[frontier.poolId]);
    expect(index.hasInferredMaps(frontier), isFalse);

    // The table names no pool for it: every pool's maps, each once.
    final last = index.stage('sandbox_2_23')!;
    expect(index.hasInferredMaps(last), isTrue);
    expect(
      index.mapsOf(last).toSet(),
      {for (final pool in guide.pools.values) ...pool},
    );
    expect(index.mapsOf(last).toSet(), hasLength(index.mapsOf(last).length));

    expect(index.stageOfMap('s2_0501')?.code, 'RA-5');
  });

  test('scenes that read the same are one', () {
    // The fixture has the first one twice under two ids.
    expect(guide.scenes, hasLength(3));
    expect(
      index.scenesByTitle.map((title, all) => MapEntry(title, all.length)),
      {'战后的欢庆': 1, '树？虫！': 1},
    );
  });

  group('shops', () {
    test('of a stage come with what it shows of them', () {
      final shops = index.shopsOf('sandbox_2_05');
      expect(
        [for (final (shop, stage) in shops) (shop.id, stage.shown)],
        [('shop_rest_01_1', 9), ('shop_battle_05_1', 6)],
      );
      expect(index.shopsOf('sandbox_2_01'), isEmpty);
    });

    test('put slots together that offer the same', () {
      final groups = index.slotsOf(index.shop('shop_battle_05_1')!);
      expect(
        [for (final group in groups) (group.poolId, group.count)],
        [('campaign_tactical', 6), ('gold_basic_building_material', 2)],
      );
      // Four at the front of the shop, though their ids are not in a row.
      expect(index.slotsOf(index.shop('shop_rest_01_1')!).first.count, 4);
    });

    test('keep slots of one pool apart that differ in price', () {
      const shop = RaAnchorShop(
        id: 'shop',
        kind: 'REST',
        slots: [RaAnchorShopSlot('a'), RaAnchorShopSlot('a', 0.5)],
      );
      final index = RaAnchorIndex(
        const RaAnchorGuide(
          textRegion: 'cn',
          shops: [shop],
          shopPools: {
            'a': RaAnchorShopPool(weights: {'good': 1}),
          },
          shopGoods: [
            RaAnchorGood(id: 'good', itemId: 'item', price: 20, coinId: 'gold'),
          ],
        ),
      );
      expect(
        index.slotsOf(shop).map((group) => group.priceFactor),
        [1, 0.5],
      );
      expect(
        index.offersOf('item').map((offer) => offer.priceFactor),
        [1, 0.5],
      );
      expect(index.itemCountOf(shop), 1);
    });

    test('are found from an item, price by price', () {
      final offers = index.offersOf('sandbox_2_wheat');
      expect(
        {
          for (final offer in offers)
            (offer.good.price, offer.priceFactor): [
              for (final shop in offer.shops) shop.id,
            ],
        },
        {
          (5, 1): ['shop_rest_01_1'],
          (100, 0.5): ['shop_battle_03_1'],
        },
      );
      // Only as the guaranteed good.
      expect(
        index.offersOf('sandbox_2_tactical_4').single.shops.single.id,
        'shop_battle_05_1',
      );
      expect(index.offersOf('sandbox_2_salt'), isEmpty);
      expect(index.baseGoodOf('sandbox_2_animal_base_1')?.price, 200);
      expect(index.sellPriceOf('sandbox_2_wood')?.price, 3);
      expect(index.baseSellPriceOf('sandbox_2_wood'), isNull);
    });
  });

  test('an animal is found from either form', () {
    for (final id in ['sandbox_2_animal_1', 'sandbox_2_animal_s_1']) {
      expect(index.animalOf(id)?.enemyId, 'enemy_7004_xbdeer', reason: id);
    }
    expect(index.animalOf('sandbox_2_animal_base_1'), isNull);
  });

  test('the production line has its buildings once, with their levels', () {
    expect(
      {
        for (final chain in index.energyChains)
          chain.first.itemId.split('_').last: chain.length,
      },
      {'1': 3, '6': 1, '8': 1, '9': 1, '39': 1},
    );
    expect(
      index.suppliersOf('IRON'),
      ['sandbox_2_building_base_pdline_8'],
    );
  });

  test('a search looks into the shops, the animals and the energy', () {
    expect(index.countsOf('섬광')[RaAnchorTab.animals], 4);
    expect(index.countsOf('RA-5')[RaAnchorTab.shops], greaterThan(0));
    expect(
      index
          .search(guide.shops, index.nameOf('sandbox_2_venison'))
          .map((shop) => shop.id),
      ['shop_rest_01_1'],
    );
    expect(index.search(index.energyChains, '증폭'), hasLength(1));
  });

  test('a search finds by every word, in names of either language', () {
    expect(
      index.search(guide.items, '목재').map((item) => item.id),
      contains('sandbox_2_wood'),
    );
    expect(
      index.search(guide.items, '에너지 목재').map((item) => item.name).toSet(),
      {'목재 에너지 전환 장치', '목재 처리 센터'},
    );
    // By what goes in.
    expect(index.search(guide.processes, '목재').single.outputId, isNotNull);
    expect(index.search(guide.stages, 'ra-5').single.id, 'sandbox_2_05');
    expect(index.search(guide.stages, '守护').single.id, 'sandbox_2_05');
    expect(index.search(guide.items, '  '), hasLength(guide.items.length));
    expect(index.search(guide.items, 'zzz'), isEmpty);
  });

  test('a search says how much each tab has', () {
    final counts = index.countsOf('RA-5');
    expect(counts.keys, RaAnchorTab.values);
    expect(counts[RaAnchorTab.items], 0);
    expect(counts[RaAnchorTab.stages], 1);
    expect(index.countsOf('zzz').values, everyElement(0));
  });

  test('the address of a tab reads back', () {
    for (final tab in RaAnchorTab.values) {
      final uri = Uri.parse(raAnchorTabPath(tab));
      expect(uri.path, raAnchorPath);
      expect(RaAnchorTab.parse(uri.queryParameters['tab']), tab);
    }
    expect(RaAnchorTab.parse('nothing'), RaAnchorTab.items);
    expect(RaAnchorTab.parse(null), RaAnchorTab.items);
  });
}
