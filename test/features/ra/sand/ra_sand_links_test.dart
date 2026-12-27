import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/domain/packs/ra_sand.dart';
import 'package:arknight_nexus/features/ra/sand/ra_sand_enemy_screen.dart';
import 'package:arknight_nexus/features/ra/sand/ra_sand_links.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/ra_sand/ra_sand_fixture.dart';

RaSandItemLinks _links(String id) => raSandLinksOf(
      'sandbox_1_$id',
      raSandFixtureCatalogue,
      regions: raSandFixtureRegions,
      rift: raSandFixtureRift,
    );

String _short(String id) => id.replaceFirst('sandbox_1_', '');

void main() {
  group('the links of an item', () {
    test('name what it is used for and where it comes from', () {
      final iron = _links('iron');
      expect(
        [
          for (final (craft, count) in iron.crafts)
            (_short(craft.itemId), count),
        ],
        [('building_3', 5), ('building_4', 50), ('tactical_2', 2)],
      );
      expect(
        [
          for (final (craft, count) in iron.upgrades)
            (_short(craft.itemId), count),
        ],
        [
          ('building_2', 5),
          ('building_3', 45),
          ('building_8', 2),
          ('building_19', 20),
        ],
      );
      expect(iron.smelting, hasLength(1));
      expect(iron.madeBySmelting, isEmpty);
      expect(iron.nodes.single.sourceId, 'trap_411_xbiron');
      expect(iron.bosses.single.unitId, 'enemy_7009_mtmoun');
      expect(
        [for (final offer in iron.offers) (offer.count, offer.price)],
        [(1, 66), (3, 180), (5, 300)],
      );
    });

    test('an ingredient has its dishes and the enemies that drop it', () {
      final crab = _links('crab');
      expect(
        [for (final food in crab.dishes) _short(food.itemId)],
        ['food_1', 'food_2'],
      );
      expect(
        [for (final drop in crab.drops) drop.sourceId],
        ['enemy_7006_xbcrab', 'enemy_7006_xbcrab_2'],
      );
    });

    test('a coin has what it buys and the smelting that makes it', () {
      final gold = _links('gold');
      expect(gold.madeBySmelting, hasLength(3));
      expect(gold.buys, isNotEmpty);
      expect(gold.offers, isEmpty);
    });

    test('a caught animal leads to the wild enemy, also the rare one', () {
      for (final id in ['animal_1', 'animal_11']) {
        expect(_links(id).caught.single.enemyId, 'enemy_7004_xbdeer');
      }
    });

    test('leave the training sites out', () {
      final venison = _links('venison');
      expect(
        raSandFixtureRegions.site('sandbox_1_34')!.rewards,
        contains('sandbox_1_venison'),
      );
      expect(venison.sites, isEmpty);
      expect(
        [for (final site in _links('diamond').sites) site.id],
        ['sandbox_1_06', 'sandbox_1_14'],
      );
    });

    test('do without the shards that did not load', () {
      final wood = raSandLinksOf('sandbox_1_wood', raSandFixtureCatalogue);
      expect(wood.crafts, isNotEmpty);
      expect(wood.sites, isEmpty);
      expect(wood.bosses, isEmpty);
    });
  });

  group('the pot', () {
    final dish = raSandFixtureCatalogue.food('sandbox_1_food_1')!;
    List<List<String>> picked(List<String> ids) =>
        raSandRecipesWith(dish, [for (final id in ids) 'sandbox_1_$id']);

    test('takes the ingredients in any order and counts them', () {
      expect(picked(['wheat', 'crab']), hasLength(1));
      expect(picked(['crab', 'wheat', 'crab']), hasLength(1));
      expect(picked(['wheat', 'wheat']), isEmpty);
      expect(picked(['crab', 'crab', 'crab']), isEmpty);
      expect(picked(const []), dish.recipes);
    });

    test('does not use up the recipe', () {
      picked(['crab', 'crab', 'wheat']);
      expect(dish.recipes.single, hasLength(3));
    });
  });

  test('raids are numbered by the name of their kind', () {
    final raids = raSandRaidsOf(raSandFixtureRegions);
    expect(
      [for (final entry in raids) (entry.type.name, entry.number)],
      [
        ('아미르군', 1),
        ('병졸', 1),
        ('병졸', 2),
        ('병졸', 3),
        ('특수 적습', 1),
        ('특수 적습', 2),
      ],
    );
  });

  test('the ids of raids mark the odd ones out', () {
    RaSandRaidMark? mark(String id) => raSandRaidMark(
          RaSandRaid(id: id, name: '', enemies: const {}),
        );
    expect(mark('normal_tutorial_1'), RaSandRaidMark.tutorial);
    expect(mark('event_1'), RaSandRaidMark.encounter);
    expect(mark('hunt_1_prey'), RaSandRaidMark.prey);
    expect(mark('hunt_1_ally'), RaSandRaidMark.partner);
    expect(mark('normal_group1'), isNull);
  });

  test('an enemy is listed once with all it has', () {
    final foes = raSandFoesOf(raSandFixtureCatalogue, raSandFixtureRegions);
    final ids = [for (final foe in foes) foe.enemyId];
    expect(ids.toSet(), hasLength(ids.length));
    // The tower that also has rewards is a device.
    expect(ids, everyElement(startsWith('enemy_')));
    final both =
        foes.singleWhere((foe) => foe.enemyId == 'enemy_1270_nhstlk_2');
    expect([for (final type in both.raidTypes) type.name], ['아미르군', '병졸']);
  });

  test('what can be caught is the enemy with the drops', () {
    final foes = raSandFoesOf(raSandFixtureCatalogue, raSandFixtureRegions);
    final prey = foes.singleWhere((foe) => foe.livestock != null);
    expect(prey.enemyId, 'enemy_7004_xbdeer');
    expect(prey.drops, isNotEmpty);
    // The tame form is in no level and no raid.
    expect(
      [for (final foe in foes) foe.enemyId],
      isNot(contains('enemy_7036_xbdeerb')),
    );
  });

  test('the count of a site has every spawn its level lists', () {
    // As at the crab nest: two draws, of which one run takes 3 and 30.
    const crab = LevelIndexEnemy(
      enemyId: 'enemy_7006_xbcrab',
      fixedCount: 2,
      hiddenCounts: {'night': 5},
      randomCount: 4 * 3 + 2 * 30,
      branchCount: 1,
    );
    expect(raSandListedOf(crab), 80);
  });

  test('the sites of an enemy come from the level index', () {
    final site = raSandFixtureRegions.site('sandbox_1_11')!;
    const crab = LevelIndexEnemy(enemyId: 'enemy_7006_xbcrab', fixedCount: 4);
    final found = raSandSitesOfEnemy(
      'enemy_7006_xbcrab',
      raSandFixtureRegions,
      {
        levelIndexKey(site.levelId): const LevelIndexEntry(
          levelId: 'level_sandbox1_11',
          enemies: [crab],
        ),
      },
    );
    expect(found, [(site, crab)]);
    expect(
      raSandSitesOfEnemy('enemy_7006_xbcrab', raSandFixtureRegions, const {}),
      isEmpty,
    );
  });

  test('the way to a technology starts at the root', () {
    final catalogue = raSandFixtureCatalogue;
    final path = raSandTechPath(
      catalogue,
      catalogue.tech('sandbox_1_tech_11')!,
    );
    expect(
      [for (final tech in path) _short(tech.id)],
      ['tech_1', 'tech_2', 'tech_3', 'tech_11'],
    );
  });
}
