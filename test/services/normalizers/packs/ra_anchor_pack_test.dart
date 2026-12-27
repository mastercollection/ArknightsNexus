import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/ra_anchor.dart';
import 'package:arknight_nexus/services/normalizers/packs/pack_registry.dart';
import 'package:arknight_nexus/services/normalizers/packs/ra_anchor_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/ra_anchor/ra_anchor_fixture.dart';

RaAnchorGuide get _kr => raAnchorFixtureGuide(RegionCode.kr);

RaAnchorItem _item(RaAnchorGuide guide, String id) =>
    guide.items.singleWhere((item) => item.id == 'sandbox_2_$id');

RaAnchorStage _stage(String code) =>
    _kr.stages.singleWhere((stage) => stage.code == code);

List<(String, int)> _pairs(List<RaAnchorAmount> amounts) => [
      for (final amount in amounts)
        (amount.itemId.replaceFirst('sandbox_2_', ''), amount.count),
    ];

RaAnchorGuide _normalizeCn(void Function(Map<String, Object?> block) change) {
  final table = raAnchorFixtureTable(RegionCode.cn);
  change(raAnchorBlockOf(table));
  return raAnchorPack
      .normalize(raAnchorFixtureInput(RegionCode.cn, table: table))['']!;
}

void main() {
  group('sources', () {
    test('the spec is registered and stands in with CN for three regions', () {
      expect(nexusPackSpecs, contains(raAnchorPack));
      expect(raAnchorPack.enabled, isTrue);
      expect(raAnchorPack.tables, [raAnchorTable]);
      expect(raAnchorPack.sourceRegions(RegionCode.cn), isEmpty);
      expect(raAnchorPack.sourceRegions(RegionCode.tw), isEmpty);
      for (final region in [RegionCode.kr, RegionCode.en, RegionCode.jp]) {
        expect(raAnchorPack.sourceRegions(region), [RegionCode.cn]);
      }
    });

    test('KR gets the rules of CN with its own item texts', () {
      expect(_kr.textRegion, 'cn');
      expect(_item(_kr, 'wood').name, '목재');
      expect(_item(raAnchorFixtureGuide(RegionCode.en), 'wood').name, 'Wood');
      expect(_stage('RA-1').name, '起点');
    });

    test('TW reads its own block', () {
      final guide = raAnchorFixtureGuide(RegionCode.tw);
      expect(guide.textRegion, 'tw');
      expect(guide.zones[1].name, '綠茵山谷');
      expect(guide.tasks.map((task) => task.kind).toSet(), isNot(contains('')));
    });

    test('a region that gets a block of its own stops reading CN', () {
      final table = raAnchorFixtureTable(RegionCode.kr);
      (table['detail']! as Map)['SANDBOX_V3'] = {
        'sandbox_2': raAnchorBlockOf(raAnchorFixtureTable(RegionCode.tw)),
      };
      final guide = raAnchorPack
          .normalize(raAnchorFixtureInput(RegionCode.kr, table: table))['']!;
      expect(guide.textRegion, 'kr');
      expect(guide.stages, hasLength(1));
      expect(_item(guide, 'wood').name, '목재');
    });

    test('an item the region lacks has the texts of the source', () {
      final table = raAnchorFixtureTable(RegionCode.kr);
      (table['itemData']! as Map).remove('sandbox_2_wood');
      final guide = raAnchorPack
          .normalize(raAnchorFixtureInput(RegionCode.kr, table: table))['']!;
      expect(_item(guide, 'wood').name, '木材');
    });

    test('fails without the table or any block', () {
      final kr = raAnchorFixtureTable(RegionCode.kr);
      expect(
        () => raAnchorPack.normalize(
          raAnchorFixtureInput(RegionCode.kr, source: kr),
        ),
        throwsA(isA<ParseFailure>()),
      );
      expect(
        () => raAnchorPack.normalize(
          raAnchorFixtureInput(RegionCode.cn, table: const {}),
        ),
        throwsA(isA<ParseFailure>()),
      );
    });
  });

  test('the encoding keeps everything', () {
    for (final region in [RegionCode.kr, RegionCode.tw]) {
      final guide = raAnchorPack.normalize(raAnchorFixtureInput(region))['']!;
      expect(
        jsonEncode(raAnchorPack.encode(raAnchorThroughJson(guide))),
        jsonEncode(raAnchorPack.encode(guide)),
      );
    }
  });

  test('null texts and lists written as objects read as empty', () {
    final guide = _normalizeCn((block) {
      ((block['stageData']! as Map)['sandbox_2_01'] as Map)
        ..['description'] = null
        ..['milestones'] = <Object?>[]
        ..['dayTargetValues'] = <String, Object?>{};
      block.remove('weatherData');
    });
    final stage = guide.stages.first;
    expect(stage.text, isEmpty);
    expect(stage.milestones, isEmpty);
    expect(stage.dayTargets, isEmpty);
    expect(guide.weathers, isEmpty);
  });

  group('items', () {
    test('come in the order of the bag, with the picture of a device', () {
      expect(_kr.items.first.id, 'sandbox_2_gold');
      expect(_item(_kr, 'wood').trapId, isNull);
      expect(_item(_kr, 'wood').type, 'BUILDINGMAT');
      final station = _item(_kr, 'building_infrastructure_1');
      expect(station.type, 'BUILDING');
      expect(station.trapId, 'trap_514_xb2brh');
    });

    test('a line of processing holds its levels', () {
      final plank = _kr.processes
          .singleWhere((line) => line.outputId == 'sandbox_2_plank');
      expect(plank.levels.map((level) => level.level), [1, 2, 3]);
      expect(
        [for (final level in plank.levels) _pairs(level.materials).single],
        [('wood', 8), ('wood', 6), ('wood', 5)],
      );
      expect(plank.levels.first.count, 2);
    });

    test('a line without an output gives prosperity', () {
      final line = _kr.processes.firstWhere((line) => line.outputId == null);
      expect(line.levels, hasLength(3));
      expect(line.levels.map((level) => level.level), [1, 2, 3]);
      expect(line.levels.every((level) => level.prosperity > 0), isTrue);
      expect(line.levels.every((level) => level.count == 0), isTrue);
    });

    test('a blueprint names what it builds and what comes back', () {
      final blueprint = _kr.blueprints.first;
      expect(blueprint.itemId, 'sandbox_2_recipe_infrastructure_1');
      expect(blueprint.outputId, 'sandbox_2_building_infrastructure_1');
      expect(_pairs(blueprint.materials), [('plank', 2)]);
      expect(blueprint.refundPercent, 90);
      expect(_kr.blueprints.any((entry) => entry.count == 5), isTrue);
    });

    test('a dish keeps repeated ingredients', () {
      expect(_kr.dishes.first.ingredients, [
        for (var i = 0; i < 3; i++) 'sandbox_2_venison',
      ]);
      expect(_kr.spices.first.text, '防御力+10%');
    });

    test('drops carry their share of the slot', () {
      final elite = _kr.drops.singleWhere((drop) => drop.sourceId == 'ELITE');
      expect(elite.source, RaAnchorDropSource.rank);
      expect(elite.slots.first.single.chance, 1);
      // 50 of 910.
      expect(elite.slots[1][1].chance, 0.0549);
      expect(elite.slots[1].last.itemId, isNull);
      final bush =
          _kr.drops.singleWhere((drop) => drop.sourceId.startsWith('trap_'));
      expect(bush.source, RaAnchorDropSource.device);
    });
  });

  group('buildings', () {
    test('of the field have a limit only where the table sets one', () {
      final station = _kr.fieldBuildings.singleWhere(
        (building) => building.itemId == 'sandbox_2_building_infrastructure_1',
      );
      expect(station.limit, 5);
      expect(station.prosperity, 5);
      expect(
        _kr.fieldBuildings
            .singleWhere(
              (building) =>
                  building.itemId == 'sandbox_2_building_infrastructure_2',
            )
            .limit,
        isNull,
      );
      // The gathering base has no item, animals are no buildings, and the
      // second set-up of a building adds nothing.
      final ids = [for (final entry in _kr.fieldBuildings) entry.itemId];
      expect(ids.toSet(), hasLength(ids.length));
      expect(ids.any((id) => id.contains('animal')), isFalse);
    });

    test('of the base know their place in the chain', () {
      final chain = [
        for (final building in _kr.baseBuildings)
          if (building.itemId.contains(RegExp(r'pdline_[123]$'))) building,
      ];
      expect(chain.map((building) => building.level), [1, 2, 3]);
      expect(chain.first.upgradeTo, chain[1].itemId);
      expect(_pairs(chain.first.upgradeCost), [('basegold', 320)]);
      expect(chain.first.upgradeBaseLevel, 4);
      expect(
        [
          for (final limit in chain.first.limits)
            (limit.baseLevel, limit.count),
        ],
        [(2, 1)],
      );
    });

    test('a base level says its conditions by structure', () {
      final levels = {for (final level in _kr.baseLevels) level.level: level};
      expect(levels[1]!.conditions, isEmpty);
      final fourth = levels[4]!;
      expect(fourth.wonder, '天灾预警系统');
      expect(fourth.wonderScore, 200);
      expect(fourth.conditions.first.building?.count, 5);
      expect(fourth.conditions.last.stageCode, 'RA-5');
      expect(fourth.conditions.last.text, '通关RA-5');
      expect(levels[7]!.conditions.last.score, 1500);
      expect(fourth.rewards.first.itemId, '31054');
    });
  });

  test('a base level says what it opens, in the game\'s order', () {
    final levels = {for (final level in _kr.baseLevels) level.level: level};
    expect(levels[1]!.unlocks, isEmpty);
    expect(levels[3]!.unlocks.single.text, '驻扎功能解锁');
    final fourth = levels[4]!.unlocks;
    expect(fourth, hasLength(7));
    expect(fourth[1].text, '基地面积扩大');
    expect(fourth[1].level, 0);
    // The highest level of a building, against a number of nodes.
    expect(fourth[2].text, '核心能源基站等级上限提升');
    expect((fourth[2].level, fourth[2].count), (2, 0));
    final seventh = levels[7]!.unlocks.last;
    expect(seventh.text, '统筹系统解锁新节点');
    expect((seventh.level, seventh.count), (0, 17));
  });

  group('stages', () {
    test('a scenario has targets, milestones, rewards and a grid', () {
      final stage = _stage('RA-5');
      expect(stage.zoneId, 'z_2_1');
      expect(stage.days, 2);
      expect(stage.dayTargets, [10, 30]);
      expect(stage.target, 30);
      expect(stage.grid, hasLength(9));
      expect(stage.grid[2], isEmpty);
      expect(stage.startCells, [6]);
      expect(_kr.maps[stage.grid.first], endsWith('level_sandbox2_05_02'));
      expect(stage.text, contains('\n'));
      expect(stage.text, isNot(contains(r'\n')));
      expect(stage.isFrontier, isFalse);

      final first = _stage('RA-1');
      expect(
        _pairs(first.firstRewards),
        [('currency', 1500), ('basegold', 500)],
      );
      expect(first.factors.first.factor, 0.6);
      expect(first.hardFactors, isEmpty);
      expect(first.milestones.map((entry) => entry.target), [3, 6]);
      expect(
        _kr.blueprintPools[first.milestones.first.poolId],
        isNotEmpty,
      );
      expect(_stage('RA-2').previousId, first.id);
    });

    test('a milestone has a refresh pool only where a refresh is allowed', () {
      final first = _stage('RA-1').milestones;
      // The table names another pool for it, but allows no refresh.
      final row =
          (((raAnchorBlockOf(raAnchorFixtureTable(RegionCode.cn))['stageData']!
                  as Map)['sandbox_2_01']! as Map)['milestones']!
              as Map)['milestone_lvl1_1']! as Map;
      expect(row['refreshPool'], isNot(row['defaultPool']));
      expect(first.first.refreshPoolId, isNull);
      expect(first.last.refreshPoolId, first.last.poolId);

      final wider = _stage('RA-EX-1').milestones.last;
      expect(wider.refreshPoolId, 'recipe_pool_all_20');
      expect(
        _kr.blueprintPools[wider.refreshPoolId],
        containsAll(_kr.blueprintPools[wider.poolId]!),
      );
      expect(
        _kr.blueprintPools[wider.refreshPoolId]!.length,
        greaterThan(_kr.blueprintPools[wider.poolId]!.length),
      );
    });

    test('a frontier stage has a pool, a difficulty and enemies', () {
      final stage = _stage('RA-EX-1');
      expect(stage.isFrontier, isTrue);
      expect(stage.grid, isEmpty);
      expect(stage.maxDifficulty, 2);
      expect(stage.enemies.first, 'enemy_7063_xbchpy');
      expect(_kr.pools[stage.poolId], isNotEmpty);
      expect(stage.hardFactors.single.factor, greaterThan(0));
      // The table lists no maps for this one.
      final last = _stage('RA-SUB-1');
      expect(_kr.pools, isNot(contains(last.poolId)));
    });

    test('the task board separates fixed tasks from drawn ones', () {
      final stage = _stage('RA-1');
      expect(stage.taskSlots.first.tasks, ['quest_stage01_1']);
      expect(stage.taskSlots.last.tasks, isEmpty);
      expect(stage.taskPool, isNotEmpty);
    });
  });

  group('tasks and events', () {
    test('a delivery names its items; its text has no empty tag', () {
      final task =
          _kr.tasks.singleWhere((task) => task.id == 'quest_stage02_2');
      expect(task.text, '拥有至少2个稻谷幼苗或稻谷种植槽，并交付20份稻谷');
      expect(_pairs(task.deliveries), [('wheat', 20)]);
      expect(task.kind, 'build');
      expect(_kr.rewardPools[task.rewards.single], isNotEmpty);
    });

    test('every task is in a known group', () {
      expect(
        _kr.tasks.map((task) => task.kind).toSet(),
        raAnchorTaskKinds.toSet(),
      );
    });

    test('a scene names the class it asks for', () {
      final scene = _kr.scenes.first;
      expect(scene.choices, hasLength(3));
      expect(scene.choices.first.profession, 'PIONEER');
      expect(scene.choices.first.operators, 4);
      expect(scene.choices.last.operators, 0);
    });

    test('hidden quests and their line stay out', () {
      expect(
        _kr.quests.map((line) => line.id),
        ['mainline1', 'sideline_xb2smy'],
      );
      expect(_kr.quests.first.quests.first.stageId, 'sandbox_2_01');
      expect(_kr.quests.first.quests.last.stageId, isNull);
    });
  });

  group('shops', () {
    RaAnchorShop shop(String id) =>
        _kr.shops.singleWhere((shop) => shop.id == id);

    test('are listed once with the stages that have them', () {
      expect(_kr.shops.map((shop) => shop.id), [
        'shop_battle_03_1',
        'shop_rest_01_1',
        'shop_battle_05_1',
      ]);
      final rest = shop('shop_rest_01_1');
      expect(rest.kind, 'REST');
      expect(rest.stages.map((stage) => stage.stageId), [
        'sandbox_2_03',
        'sandbox_2_05',
        'sandbox_2_20',
      ]);
      expect(rest.stages.every((stage) => stage.canRefresh), isTrue);
      expect(shop('shop_battle_03_1').stages.single.canRefresh, isFalse);
    });

    test('always show two slots fewer than they have', () {
      for (final shop in _kr.shops) {
        for (final stage in shop.stages) {
          expect(stage.shown, shop.slots.length - 2, reason: shop.id);
        }
      }
    });

    test('have their slots in the order of the shop, with a factor', () {
      // By sort id: the relics at the end of the row are the third and fourth.
      expect(
        shop('shop_rest_01_1').slots.take(5).map((slot) => slot.poolId),
        [
          for (var i = 0; i < 4; i++) 'dimension_zone_1_relic',
          'gold_wood_building_material',
        ],
      );
      final slots = shop('shop_battle_03_1').slots;
      expect(slots.first.poolId, 'campaign_03_wheat');
      expect(slots.first.priceFactor, 0.5);
      expect(slots[1].priceFactor, 1);
    });

    test('a pool without a guaranteed good gives shares of its weights', () {
      final pool = _kr.shopPools['gold_all_food_material_15']!;
      expect(pool.guaranteed, isEmpty);
      expect(pool.weights, hasLength(5));
      expect(pool.shareOf(pool.weights.keys.first), 0.2);
      expect(pool.shareOf('nothing'), isNull);
    });

    test('a pool with a guaranteed good gives none', () {
      final pool = _kr.shopPools['campaign_tactical']!;
      expect(pool.weights.values, [5, 5, 5, 1]);
      expect(pool.guaranteed, ['sandbox_2_good_tactical_4_10']);
      expect(pool.weights.keys.map(pool.shareOf), everyElement(isNull));
      // Also where the guaranteed good has no weight of its own.
      expect(
        _kr.shopPools['dimension_zone_1_relic']!.guaranteed,
        ['sandbox_2_good_guarantee_1_1'],
      );
    });

    test('leave out a pool no shop uses, and its goods', () {
      final block = raAnchorBlockOf(raAnchorFixtureTable(RegionCode.cn));
      expect(block['shopGoodPoolData'], contains('gold_food_crab'));
      expect(_kr.shopPools, isNot(contains('gold_food_crab')));
      expect(
        _kr.shopGoods.map((good) => good.itemId),
        isNot(contains('sandbox_2_crab')),
      );
    });

    test('name the item a good is paid with, whatever the coin table calls it',
        () {
      // `coinTye`, as the table spells it, is not read: its key is the coin.
      final relic = _kr.shopGoods
          .firstWhere((good) => good.itemId == 'sandbox_2_relic_2');
      expect(relic.coinId, 'sandbox_2_dimensioncoin');
      expect((relic.price, relic.stock), (20, 1));
      final prices = [
        for (final good in _kr.shopGoods)
          if (good.itemId == 'sandbox_2_wheat') (good.price, good.stock),
      ];
      expect(prices, containsAll([(5, 9), (100, 1)]));
    });

    test('buy an item back', () {
      final wood = _kr.sellPrices
          .singleWhere((price) => price.itemId == 'sandbox_2_wood');
      expect((wood.price, wood.count, wood.coinId), (3, 1, 'sandbox_2_gold'));
      final shiny = _kr.baseSellPrices
          .singleWhere((price) => price.itemId == 'sandbox_2_animal_base_s_1');
      expect(shiny.coinId, 'sandbox_2_basegoldEx');
    });
  });

  group('the shop of the base', () {
    RaAnchorGood good(String item, [RaAnchorGuide? guide]) =>
        (guide ?? _kr).baseGoods.singleWhere(
              (good) => good.itemId == 'sandbox_2_$item',
            );

    test('has no limit where the stock is -1', () {
      expect(good('animal_base_1').stock, isNull);
      expect(good('food_20').stock, 1);
      expect(good('animal_base_1').price, 200);
    });

    test('says by structure what opens a good', () {
      final stage = good('animal_base_1').unlock!;
      expect((stage.stageCode, stage.text), ('RA-5', '通关RA-5'));
      expect(good('food_20').unlock!.stageCode, 'RA-EX-3');
      final level = good('building_base_pdline_8').unlock!;
      expect((level.baseLevel, level.stageCode), (5, null));
      final merits = good('building_base_decoration_7').unlock!;
      expect((merits.merits, merits.baseLevel), (10, null));
    });

    test('reads the sentences of TW too', () {
      final tw = raAnchorFixtureGuide(RegionCode.tw);
      expect(good('building_base_path_1', tw).unlock!.stageCode, 'RA-2');
      expect(good('building_base_pdline_7', tw).unlock!.baseLevel, 4);
      expect(good('building_base_decoration_7', tw).unlock!.merits, 10);
    });

    test('keeps a sentence it does not know as text', () {
      final guide = _normalizeCn((block) {
        final extras = block['baseShopGoodExtraData']! as Map;
        (extras['sandbox_2_good_animal_base_1_1'] as Map)['unlockDesc'] =
            '通关RA-5并完成任务';
        extras.remove('sandbox_2_food_20_1');
      });
      final unlock = good('animal_base_1', guide).unlock!;
      expect(unlock.text, '通关RA-5并完成任务');
      expect(
        [unlock.stageCode, unlock.baseLevel, unlock.merits],
        everyElement(isNull),
      );
      expect(good('food_20', guide).unlock, isNull);
    });
  });

  test('a caught animal has a plain and a shiny form', () {
    final animal = _kr.animals.first;
    expect(animal.enemyId, 'enemy_7004_xbdeer');
    expect(animal.itemId, 'sandbox_2_animal_1');
    expect(animal.shinyItemId, 'sandbox_2_animal_s_1');
    expect(animal.shinyChance, 0.1);
    expect(
      {for (final animal in _kr.baseAnimals) animal.itemId: animal.isShiny},
      {
        'sandbox_2_animal_base_1': false,
        'sandbox_2_animal_base_11': false,
        'sandbox_2_animal_base_s_1': true,
      },
    );
  });

  test('the production line has one entry per level of a building', () {
    RaAnchorEnergy energy(int number) => _kr.energy.singleWhere(
          (entry) => entry.itemId == 'sandbox_2_building_base_pdline_$number',
        );
    final station = energy(3);
    expect(station.role, RaAnchorEnergyRole.station);
    expect(
      [for (final output in station.outputs) (output.itemId, output.factor)],
      [('sandbox_2_basegold', 0.14), ('sandbox_2_basegoldEx', 0.01)],
    );
    // The table has 1000 there, and does not say what it is.
    expect(station.energy, 0);
    expect(energy(6).role, RaAnchorEnergyRole.supply);
    expect(energy(6).materials, ['WOOD']);
    final refiner = energy(10);
    expect((refiner.role, refiner.energy), (RaAnchorEnergyRole.refiner, 18));
    expect(refiner.materials, ['WOOD']);
    expect(refiner.range, hasLength(5));
    final amplifier = energy(39);
    expect(amplifier.role, RaAnchorEnergyRole.amplifier);
    expect((amplifier.factor, amplifier.energy), (1.2, 0));
    expect(amplifier.range, hasLength(13));
  });

  test('the tech tree keeps the grid and its lines', () {
    final second = _kr.plans[1];
    expect((second.column, second.row), (2, 3));
    expect(second.previousId, _kr.plans.first.id);
    expect(second.text, startsWith('<采集专员>'));
    expect(_kr.planLines.first.branch, 'EXPLORE');
    expect(_kr.merits.first.kind, 'STORY');
  });
}
