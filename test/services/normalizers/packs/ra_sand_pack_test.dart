import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/ra_sand.dart';
import 'package:arknight_nexus/features/ra/sand/ra_sand_search.dart';
import 'package:arknight_nexus/services/normalizers/packs/ra_sand_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/ra_sand/ra_sand_fixture.dart';
import '../../../support/padded_texts.dart';

Map<String, int> _of(List<RaSandCount> counts) => {
      for (final entry in counts)
        entry.itemId.replaceFirst('sandbox_1_', ''): entry.count,
    };

/// The fixture's shards after [change] to its season.
Map<String, RaSandPart> _changed(
  void Function(Map<String, Object?> season, Map<String, Object?> table) change,
) {
  final table = raSandFixtureTable();
  change(raSandSeasonOf(table), table);
  return raSandParts(raSandFixtureInput(table));
}

void main() {
  final catalogue = raSandFixtureCatalogue;
  final regions = raSandFixtureRegions;
  final events = raSandFixtureEvents;
  final rift = raSandFixtureRift;

  group('the spec', () {
    test('reads the region\'s own table and has one shard per part', () {
      expect(raSandPack.enabled, isTrue);
      expect(raSandPack.tables, [raSandTable]);
      for (final region in RegionCode.values) {
        expect(raSandPack.sourceRegions(region), isEmpty);
      }
      expect(raSandFixtureParts.keys, [
        for (final shard in RaSandShard.values) shard.name,
      ]);
      for (final MapEntry(:key, :value) in raSandFixtureParts.entries) {
        expect(isValidPackShard(key), isTrue);
        expect(value.shard.name, key);
      }
    });

    test('fails without the table or the season', () {
      final input = raSandFixtureInput();
      for (final tables in [
        <String, Map<String, Object?>>{},
        {raSandTable: <String, Object?>{}},
        {
          raSandTable: {
            ...raSandFixtureTable(),
            'detail': {'SANDBOX_V2': <Object?>[]},
          },
        },
      ]) {
        expect(
          () => raSandPack.normalize(
            PackInput(
              region: input.region,
              version: input.version,
              tables: tables,
            ),
          ),
          throwsA(isA<ParseFailure>()),
        );
      }
    });

    test('space around a text does not reach the pages', () {
      final parts = raSandParts(
        raSandFixtureInput(
          withPaddedTexts(
            raSandFixtureTable(),
            const {'name', 'Name', 'desc', 'Desc', 'title', 'usage'},
          ),
        ),
      );
      for (final MapEntry(:key, :value) in raSandFixtureParts.entries) {
        expect(
          jsonEncode(raSandPack.encode(parts[key]!)),
          jsonEncode(raSandPack.encode(value)),
          reason: key,
        );
      }
    });

    test('a season without a section has that part empty', () {
      final parts = _changed((season, _) {
        season
          ..remove('shopGoodData')
          ..['weatherData'] = <Object?>[]
          ..['riftTeamBuffData'] = <Object?>[]
          ..remove('rushEnemyData');
      });
      expect((parts['items']! as RaSandCatalogue).offers, isEmpty);
      expect((parts['events']! as RaSandEvents).weathers, isEmpty);
      expect((parts['regions']! as RaSandRegions).raids, isEmpty);
      expect((parts['rift']! as RaSandRift).teams, isEmpty);
    });
  });

  group('items', () {
    test('are those of the season, in the game\'s order', () {
      expect(
        catalogue.items.map((item) => item.id),
        everyElement(startsWith('sandbox_1_')),
      );
      expect(catalogue.items.first.type, RaSandItemType.building);
      final wood = catalogue.item('sandbox_1_wood')!;
      expect(wood.name, '목재');
      expect(wood.type, RaSandItemType.buildingMaterial);
      expect(wood.rarity, 1);
      expect(wood.obtain.split('\n'), hasLength(2));
      expect(catalogue.nameOf('sandbox_1_nothing'), 'sandbox_1_nothing');
      expect(
        catalogue.item('sandbox_1_sundry')!.type,
        RaSandItemType.other,
      );
      expect(
        catalogue.item('sandbox_1_gold')!.type,
        RaSandItemType.currency,
      );
    });

    test('of a type written as a number are filed by what they are', () {
      final parts = _changed((_, table) {
        for (final item in (table['itemData']! as Map).values) {
          (item as Map)['itemType'] = 3;
        }
      });
      final numbered = parts['items']! as RaSandCatalogue;
      for (final id in [
        'building_2',
        'tactical_1',
        'food_1',
        'egg',
        'stamina',
        'gold',
      ]) {
        expect(
          numbered.item('sandbox_1_$id')!.type,
          catalogue.item('sandbox_1_$id')!.type,
          reason: id,
        );
      }
      expect(numbered.item('sandbox_1_wood')!.type, RaSandItemType.other);
    });

    test('a break written as two characters is a break', () {
      final parts = _changed((_, table) {
        ((table['itemData']! as Map)['sandbox_1_wood']! as Map)['itemDesc'] =
            r'a\nb';
      });
      expect(
        (parts['items']! as RaSandCatalogue).item('sandbox_1_wood')!.text,
        'a\nb',
      );
    });
  });

  group('crafting', () {
    test('has materials, unlock text, device and tag', () {
      final smelter = catalogue.craft('sandbox_1_building_2')!;
      expect(smelter.kind, RaSandCraftKind.base);
      expect(_of(smelter.materials), {'wood': 30, 'water': 20, 'stone': 10});
      expect(_of(smelter.upgrade), {'water': 10, 'stone': 40, 'iron': 5});
      expect(smelter.unlock, contains('Lv.4'));
      expect(smelter.trapId, 'trap_431_xbgldn');
      expect(smelter.baseName, '제련대');
      expect(smelter.refund, 90);
      expect(smelter.repairCost, 350);
      expect(catalogue.tags[smelter.tag], '생산');
      expect(catalogue.tags.keys.first, 'SPECTACLE');
      expect(catalogue.craft('sandbox_1_building_28')!.isHidden, isTrue);
      expect(
        catalogue.craft('sandbox_1_tactical_1')!.kind,
        RaSandCraftKind.tactical,
      );
    });

    test('the levels of a building are in order', () {
      for (final id in [2, 3, 4]) {
        final chain = catalogue.chainOf('sandbox_1_building_$id');
        expect(
          [for (final craft in chain) craft.itemId],
          [
            'sandbox_1_building_2',
            'sandbox_1_building_3',
            'sandbox_1_building_4',
          ],
        );
        expect(chain.last.upgrade, isEmpty);
      }
      // The upgrade of a level is what the next one costs more.
      final chain = catalogue.chainOf('sandbox_1_building_2');
      for (var level = 0; level < chain.length - 1; level++) {
        final sum = _of(chain[level].materials);
        _of(chain[level].upgrade).forEach(
          (id, count) =>
              sum.update(id, (n) => n + count, ifAbsent: () => count),
        );
        expect(sum, _of(chain[level + 1].materials));
      }
      // -1 in the table: no levels.
      final kit = catalogue.chainOf('sandbox_1_building_1').single;
      expect(kit.level, 0);
      expect(catalogue.chainOf('sandbox_1_wood'), isEmpty);
    });

    test('smelting, drinks and livestock', () {
      expect(catalogue.alchemy, hasLength(3));
      expect(_of(catalogue.alchemy.first.materials), {'iron': 3, 'water': 1});
      expect(catalogue.alchemy.first.ratio, 50);
      expect(catalogue.drinkCost, 60);
      expect(catalogue.drinkPoints['sandbox_1_crab'], 15);
      expect(catalogue.drinkItemId, 'sandbox_1_stamina');
      final animal = catalogue.livestock.single;
      // The table has the tame form, enemy_7036_xbdeerb.
      expect(animal.enemyId, 'enemy_7004_xbdeer');
      expect(animal.itemId, 'sandbox_1_animal_1');
      expect(animal.rareItemId, 'sandbox_1_animal_11');
    });

    test('a tame animal is matched to one wild enemy or left out', () {
      List<String> wildOf(String tameId) {
        final table = raSandFixtureTable();
        final rows = raSandSeasonOf(table)['livestockProduceData']! as Map;
        (rows.values.single as Map)['livestockEnemyId'] = tameId;
        final items =
            raSandParts(raSandFixtureInput(table))['items']! as RaSandCatalogue;
        return [for (final animal in items.livestock) animal.enemyId];
      }

      expect(wildOf('enemy_7036_xbdeerb_2'), ['enemy_7004_xbdeer_2']);
      expect(wildOf('enemy_7038_xbcrabb'), ['enemy_7006_xbcrab']);
      expect(wildOf('enemy_7099_xbnoneb'), isEmpty);
      expect(wildOf('enemy_7004_xbdeer'), isEmpty);
    });
  });

  group('dishes', () {
    test('have their combinations and variants', () {
      final dish = catalogue.food('sandbox_1_food_1')!;
      expect(dish.traits, [RaSandFoodTrait.survive]);
      expect(dish.recipes, [
        ['sandbox_1_crab', 'sandbox_1_crab', 'sandbox_1_wheat'],
      ]);
      expect(dish.days, 6);
      expect(
        [for (final variant in dish.variants) variant.kind],
        RaSandVariantKind.values,
      );
      expect(dish.variants.last.name, endsWith('γ'));
      expect(catalogue.food(catalogue.failedFoodId)!.recipes, isEmpty);
      expect(catalogue.maxFoodDays, 30);
    });

    test('one that does not run out has no days', () {
      final parts = _changed((season, _) {
        ((season['foodData']! as Map)['sandbox_1_food_1']! as Map)['duration'] =
            -1;
      });
      expect(
        (parts['items']! as RaSandCatalogue).food('sandbox_1_food_1')!.days,
        isNull,
      );
    });

    test('ingredients say what they do to a dish', () {
      expect(catalogue.foodMaterial('sandbox_1_crab')!.isMain, isTrue);
      final egg = catalogue.foodMaterial('sandbox_1_egg')!;
      expect(egg.isMain, isFalse);
      expect(egg.trait, RaSandFoodTrait.attack);
      expect(egg.variant, RaSandVariantKind.alpha);
      expect(egg.effect, isNotEmpty);
      final seasoning = catalogue.foodMaterial('sandbox_1_condiment')!;
      expect(seasoning.variant, RaSandVariantKind.beta);
      expect(seasoning.bonusDays, 5);
      expect(seasoning.trait, isNull);
    });
  });

  test('drops, nodes and prices', () {
    final deer = catalogue.drops
        .singleWhere((drop) => drop.sourceId == 'enemy_7004_xbdeer');
    expect(deer.itemId, 'sandbox_1_venison');
    final trees = catalogue.nodes
        .singleWhere((node) => node.sourceId == 'trap_409_xbwood');
    expect((trees.itemId, trees.count), ('sandbox_1_wood', 6));
    expect(
      catalogue.offers.map(
        (offer) => (offer.itemId, offer.count, offer.coinId, offer.price),
      ),
      contains(('sandbox_1_wood', 1, 'sandbox_1_gold', 11)),
    );
  });

  test('equal goods are one offer', () {
    final parts = _changed((season, _) {
      final goods = season['shopGoodData']! as Map;
      goods['copy'] = goods.values.first;
    });
    expect(
      (parts['items']! as RaSandCatalogue).offers,
      hasLength(catalogue.offers.length),
    );
  });

  test('techs keep their place, their lines their page', () {
    final second = catalogue.tech('sandbox_1_tech_2')!;
    expect((second.x, second.y), (3, 2));
    expect(second.previous, 'sandbox_1_tech_1');
    expect(catalogue.tech('sandbox_1_tech_1')!.previous, isEmpty);
    expect(catalogue.tech('sandbox_1_tech_11')!.baseLevel, 5);
    expect(
      {for (final line in catalogue.techLines) line.branch},
      {
        RaSandTechBranch.survive,
        RaSandTechBranch.collect,
        RaSandTechBranch.shop,
      },
    );
    expect(catalogue.techPoints, 445);
  });

  test('merits are without the group of all', () {
    expect(
      [for (final type in catalogue.meritTypes) type.id],
      ['STORY', 'BUILD', 'EXPLORE'],
    );
    for (final merit in catalogue.merits) {
      expect(merit.types, isNotEmpty);
      expect(merit.types, isNot(contains('ALL')));
      expect(merit.rank, inInclusiveRange(1, 3));
    }
  });

  group('regions', () {
    test('sites have their rewards, the tutorial\'s versions are marked', () {
      final forest = regions.site('sandbox_1_01')!;
      expect(forest.name, '우거진 숲');
      expect(forest.levelId, 'Obt/Sandbox/sandbox_1/level_sandbox1_01');
      expect(forest.cost, 1);
      expect(forest.rewards, contains('sandbox_1_wood'));
      expect(forest.chances, contains('sandbox_1_egg'));
      expect(forest.isTraining, isFalse);
      expect(regions.site('sandbox_1_34')!.isTraining, isTrue);
      expect(regions.site('sandbox_1_82')!.isTraining, isTrue);
      expect(regions.site('sandbox_1_82')!.name, regions.sites[3].name);
      expect(regions.site('sandbox_1_33')!.rewards, isEmpty);
    });

    test('zones are the ones the game names', () {
      expect(
        [for (final zone in regions.zones) zone.id],
        ['z_1_1', 'z_1_5', 'z_1_3'],
      );
      expect(regions.zones.first.text, isNot(contains('\n')));
      expect(regions.upgrades, hasLength(2));
    });

    test('raids are by kind, those without a name last', () {
      expect(
        [for (final type in regions.raids) type.id],
        ['BOSS', 'NORMAL', 'MESSENGER', 'INSECT'],
      );
      expect(regions.raids[2].name, '특수 적습');
      final normal = regions.raids[1];
      expect(normal.name, '병졸');
      final first = normal.groups.first;
      // 4 + 5 + 5 over three routes.
      expect(first.enemies['enemy_1270_nhstlk'], 14);
      expect(first.total, first.enemies.values.reduce((a, b) => a + b));
      expect(first.name, isEmpty);
      expect(first.rewards, contains('sandbox_1_gold'));
      expect(
        normal.groups.singleWhere((group) => group.id == 'monthly_1').name,
        '안갯속 순찰',
      );
    });

    test('bosses and the tower have what they are shown to leave', () {
      expect(
        [for (final boss in regions.bosses) boss.unitId],
        ['enemy_7009_mtmoun', 'trap_412_redtower'],
      );
      expect(regions.bosses.first.rewards, contains('sandbox_1_iron'));
    });
  });

  group('events', () {
    test('seasons and their cycle', () {
      expect(events.firstSeasonDays, 18);
      expect(
        [for (final span in events.cycle) (span.seasonId, span.days)],
        [('RAINY', 20), ('DRY', 20), ('NONE', 20)],
      );
      expect(
        events.seasons.singleWhere((season) => season.id == 'DRY').color,
        0xf6a924,
      );
      expect(events.weathers.first.level, 0);
      expect(events.effects, hasLength(3));
    });

    test('an encounter has the scenes that share its id', () {
      final gate = events.encounter('questevent_gate1')!;
      expect(gate.kind, RaSandEncounterKind.questEvent);
      expect(gate.isQuest, isTrue);
      expect(gate.title, '노상 강도');
      expect(
        [for (final scene in gate.scenes) scene.id],
        ['scene_gate1_enter', 'scene_gate1_1'],
      );
      final choices = gate.scenes.first.choices;
      expect(choices.first.nextScene, 'scene_gate1_1');
      expect(gate.scene(choices.first.nextScene), isNotNull);
      expect(choices.first.cost, 1);
      expect(choices.last.leaves, isTrue);
      expect(choices.last.nextScene, isEmpty);
    });

    test('a scene no choice leads to is still there', () {
      final forest = events.encounter('event_forest_2')!;
      expect(forest.scenes, hasLength(7));
      expect(
        [
          for (final scene in forest.scenes)
            for (final choice in scene.choices) choice.nextScene,
        ],
        isNot(contains('scene_forest_2_6')),
      );
    });

    test('a dispatch says who can go', () {
      final mission = events.encounter('mission_wood_m2')!;
      expect(mission.kind, RaSandEncounterKind.questMission);
      expect(mission.hasDispatch, isTrue);
      final dispatch = mission.scenes.first.choices
          .firstWhere((choice) => choice.dispatch != null)
          .dispatch!;
      expect(dispatch.operators, 3);
      expect(dispatch.elite, 2);
      expect(dispatch.days, 6);
      expect(dispatch.drinks, 1);
      expect(dispatch.cost, 0);
      // This one costs a decision, though choosing it is free.
      final paid = events
          .encounter('mission_wood_m1')!
          .scenes
          .first
          .choices
          .firstWhere((choice) => choice.dispatch != null);
      expect(paid.cost, 0);
      expect(paid.dispatch!.cost, 1);
      // All eight professions may go.
      expect(dispatch.professions, isEmpty);
    });
  });

  group('races', () {
    final races = catalogue.races;

    test('list the racers in the game\'s order with their values', () {
      expect(
        [for (final racer in races.racers) racer.name],
        ['돌격 원석충', '날개 원석충', '폭렬 원석충', '작열 원석충'],
      );
      expect(races.attributes.map((entry) => entry.$1), [
        '속도',
        '가속도',
        '체력',
        '지구력',
        '무게',
      ]);
      expect(races.attributes.map((entry) => entry.$2), [70, 70, 70, 70, 5]);
      expect(races.racers.first.values, [70, 15, 31, 21, 5]);
    });

    test('know what a racer was and what it is in the bag', () {
      final racer = races.racerOfItem('sandbox_1_insect_1')!;
      expect(racer.id, 'enemy_7501_rmhslm');
      expect(racer.wildId, 'enemy_1305_mhslim');
      expect(races.racerOfWild('enemy_1305_mhslim'), same(racer));
      expect(races.racerOfWild('enemy_7501_rmhslm'), isNull);
      expect(races.racerOfRunner('enemy_7501_rmhslm'), same(racer));
    });

    test('take the space off the names of the values', () {
      // EN has " Acceleration".
      final parts = _changed((season, _) {
        ((season['racingData']! as Map)['constData']
            as Map)['attributeNameList'] = ['Speed', ' Acceleration'];
      });
      expect(
        (parts['items']! as RaSandCatalogue).races.attributes,
        [('Speed', 70), ('Acceleration', 70)],
      );
    });

    test('have traits of two kinds', () {
      expect((races.bornName, races.learnedName), ('기본 특성', '습득 특성'));
      expect(
        [for (final trait in races.traits) trait.isBorn],
        [false, false, true],
      );
    });

    test('take what an item does from the sites with a race', () {
      expect(
        [for (final item in races.items) (item.name, item.seconds)],
        [('부스터', 10), ('견인기', 10), ('흡입기', 10)],
      );
      expect(races.items.first.text, '일정 시간 동안 원석충의 속도 증가!');
      expect(races.items.last.text, startsWith('원석충이 다른 한 목표의 체력을'));
    });

    test('find the race of a medal by its name', () {
      expect(
        [for (final medal in races.medals) medal.siteId],
        // The site of the third is not in the fixture.
        ['sandbox_1_88', 'sandbox_1_91', ''],
      );
    });
  });

  group('the logistics', () {
    final logistics = catalogue.logistics;

    test('have a text and a value per level for a class', () {
      expect(
        [for (final effect in logistics.effects) effect.profession],
        ['PIONEER', 'WARRIOR'],
      );
      final guards = logistics.effects.last;
      expect(guards.values, ['2', '3', '4', '5', '6', '8']);
      expect(
          raSandPlain(guards.textAt(6)), startsWith('모든 오퍼레이터의 공격 대미지 8% 증가'));
      expect(
        (logistics.baseLevel, logistics.places, logistics.drinks),
        (3, 18, 6),
      );
    });

    test('have the effect of the same number for a level', () {
      for (final effect in logistics.effects) {
        for (final (index, value) in effect.values.indexed) {
          expect(effect.inBattle[index], contains(value));
        }
      }
    });

    test('put steps that change nothing together', () {
      expect(
        [
          for (final rank in logistics.ranks)
            (rank.stars, rank.elite, rank.maxLevel, rank.value),
        ],
        [
          (3, 0, 40, 1),
          (3, 1, 55, 1),
          (6, 0, 50, 1),
          (6, 1, 80, 1),
          (6, 2, 59, 2),
          (6, 2, 90, 3),
        ],
      );
    });
  });

  test('a monthly challenge has its raid, weather, dates and rewards', () {
    expect([
      for (final entry in regions.challenges) entry.name
    ], [
      '안갯속 순찰',
      '폭주',
    ]);
    final first = regions.challenges.first;
    expect(first.raidId, 'monthly_1');
    expect(first.weatherId, 'weather_normal');
    expect(first.placeId, 'n12B9');
    expect(first.condition.split('\n'), hasLength(2));
    expect(first.inBattle, contains('저지 가능 수 +1'));
    expect((first.start, first.end), (1725130800, 1727722799));
    expect(
      [for (final reward in first.rewards) (reward.itemId, reward.count)],
      contains(('4001', 30000)),
    );
    expect(regions.challengeText, contains('전진기지'));
    expect(regions.challengeCoins!.itemId, 'sandbox_1_tokencoin');
    expect(regions.challengeCoins!.count, 2500);
  });

  group('the effects in battle', () {
    test('stand at what the table links them to', () {
      final kit = catalogue.item('sandbox_1_tactical_35')!;
      expect(kit.usage, isNot(contains('15초')));
      expect(kit.inBattle, contains('15초마다'));
      expect(
        catalogue.item('sandbox_1_building_19')!.inBattle,
        '작전 시 배치 가능 인원수 +1',
      );
      expect(catalogue.item('sandbox_1_craft_1')!.inBattle, contains('목재'));
      expect(catalogue.item('sandbox_1_wood')!.inBattle, isEmpty);
      // A dish has them with its variants, not twice.
      expect(catalogue.item('sandbox_1_food_1')!.inBattle, isEmpty);
      final storm = events.weathers
          .singleWhere((weather) => weather.id == 'weather_thunder_storm');
      expect(storm.inBattle, startsWith('뇌폭:'));
      expect(events.weathers.first.inBattle, isEmpty);
      expect(
        regions.upgrades.map((upgrade) => upgrade.inBattle),
        everyElement(isNotEmpty),
      );
      expect(
        [for (final effect in events.effects) effect.inBattle],
        ['', '', '파묻힌 금속 상자의 위치 표시 (3일간 지속)'],
      );
    });

    test('of the three families are found by their ids', () {
      final dish = catalogue.food('sandbox_1_food_1')!;
      expect(
        {
          for (final variant in dish.variants)
            if (variant.inBattle.isNotEmpty) variant.kind,
        },
        {RaSandVariantKind.plain, RaSandVariantKind.beta},
      );
      final team = rift.teams.single;
      expect(team.inBattle, hasLength(team.levels.length));
      // Without the operator more that the level also gives.
      expect(team.inBattle[1], '오퍼레이터가 적 저지 시 방어력 +20%');
    });

    test('that nothing names are left out', () {
      final parts = _changed((season, _) {
        (season['runeDatas']! as Map)['sandbox_1_tech_1'] = {
          'id': 'sandbox_1_tech_1',
          'description': 'nobody has this one',
        };
      });
      for (final part in parts.values) {
        expect(
          jsonEncode(raSandPack.encode(part)),
          isNot(contains('nobody has this one')),
        );
      }
    });

    test('are empty in a table without them', () {
      final parts = _changed((season, _) => season.remove('runeDatas'));
      for (final part in parts.values) {
        expect(
          jsonEncode(raSandPack.encode(part)),
          isNot(contains('inBattle')),
        );
      }
    });
  });

  test('an effect over a zone names it', () {
    final effect = regions.zoneEffects.single;
    expect(effect.name, "'통곡'");
    expect(effect.zoneName, '에클루무 오아시스');
    expect(effect.effect, contains('25초간 기절'));
  });

  test('rifts', () {
    expect([for (final goal in rift.goals) goal.days], [5, 4]);
    expect(
      [for (final ladder in rift.ladders) ladder.name],
      ['백변 낯선 지역', '환수 낯선 지역'],
    );
    expect([for (final step in rift.ladders.first.steps) step.level], [0, 1]);
    expect(
      rift.ladders.first.steps.first.rewards,
      contains('sandbox_1_dimensioncoin'),
    );
    expect(rift.fixed.single.rewards, isNotEmpty);
    expect(rift.fixedName, '고유 낯선 지역');
    expect(rift.factions.first.replaces, isEmpty);
    expect(
      rift.factions.last.replaces['enemy_1001_bigbo'],
      'enemy_1439_dslntf',
    );
    expect(rift.teams.single.levels, hasLength(3));
    expect(rift.sideGoals, hasLength(2));
  });
}
