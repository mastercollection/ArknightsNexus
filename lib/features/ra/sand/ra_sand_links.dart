import '../../../domain/packs/level_index.dart';
import '../../../domain/packs/ra_sand.dart';

/// What else the guide has about one item, gathered from every shard.
final class RaSandItemLinks {
  const RaSandItemLinks({
    this.crafts = const [],
    this.upgrades = const [],
    this.dishes = const [],
    this.smelting = const [],
    this.madeBySmelting = const [],
    this.drops = const [],
    this.nodes = const [],
    this.bosses = const [],
    this.caught = const [],
    this.offers = const [],
    this.buys = const [],
    this.sites = const [],
    this.chanceSites = const [],
    this.riftSteps = const [],
  });

  /// What is made of it, with how many it takes.
  final List<(RaSandCraft, int)> crafts;

  /// What takes it to go to its next level, with how many.
  final List<(RaSandCraft, int)> upgrades;

  /// The dishes with a combination that has it.
  final List<RaSandFood> dishes;

  /// The smelter's recipes that take it, and those that make it.
  final List<RaSandAlchemy> smelting;
  final List<RaSandAlchemy> madeBySmelting;

  /// The enemies and the resource nodes that give it.
  final List<RaSandDrop> drops;
  final List<RaSandDrop> nodes;

  /// The strongest enemies shown to leave it.
  final List<RaSandBossReward> bosses;

  /// The wild animals it is, once caught.
  final List<RaSandLivestock> caught;

  /// What it costs.
  final List<RaSandOffer> offers;

  /// What it buys.
  final List<RaSandOffer> buys;

  /// The sites that name it, and those where it may turn up besides.
  final List<RaSandSite> sites;
  final List<RaSandSite> chanceSites;

  /// The rift difficulties that show it, by ladder.
  final List<(RaSandLadder, List<RaSandStep>)> riftSteps;
}

/// The links of [itemId]. A shard that could not be loaded leaves its own
/// links out.
RaSandItemLinks raSandLinksOf(
  String itemId,
  RaSandCatalogue catalogue, {
  RaSandRegions? regions,
  RaSandRift? rift,
}) {
  List<(RaSandCraft, int)> taking(
    List<RaSandCount> Function(RaSandCraft craft) cost,
  ) =>
      [
        for (final craft in catalogue.crafts)
          for (final entry in cost(craft))
            if (entry.itemId == itemId) (craft, entry.count),
      ];

  return RaSandItemLinks(
    crafts: taking((craft) => craft.materials),
    upgrades: taking((craft) => craft.upgrade),
    dishes: [
      for (final food in catalogue.foods)
        if (food.recipes.any((recipe) => recipe.contains(itemId))) food,
    ],
    smelting: [
      for (final recipe in catalogue.alchemy)
        if (recipe.materials.any((entry) => entry.itemId == itemId)) recipe,
    ],
    madeBySmelting: [
      for (final recipe in catalogue.alchemy)
        if (recipe.itemId == itemId) recipe,
    ],
    drops: [
      for (final drop in catalogue.drops)
        if (drop.itemId == itemId) drop,
    ],
    nodes: [
      for (final node in catalogue.nodes)
        if (node.itemId == itemId) node,
    ],
    bosses: [
      for (final boss in regions?.bosses ?? const <RaSandBossReward>[])
        if (boss.rewards.contains(itemId)) boss,
    ],
    caught: [
      for (final animal in catalogue.livestock)
        if (animal.itemId == itemId || animal.rareItemId == itemId) animal,
    ],
    offers: raSandOffersOf(catalogue, itemId),
    buys: [
      for (final offer in catalogue.offers)
        if (offer.coinId == itemId) offer,
    ],
    sites: [
      for (final site in regions?.sites ?? const <RaSandSite>[])
        if (site.rewards.contains(itemId) && !site.isTraining) site,
    ],
    chanceSites: [
      for (final site in regions?.sites ?? const <RaSandSite>[])
        if (site.chances.contains(itemId) && !site.isTraining) site,
    ],
    riftSteps: [
      for (final ladder in rift?.ladders ?? const <RaSandLadder>[])
        if ([
          for (final step in ladder.steps)
            if (step.rewards.contains(itemId)) step,
        ]
            case final steps when steps.isNotEmpty)
          (ladder, steps),
    ],
  );
}

/// What [itemId] is sold for: by coin, then the smallest pack first.
List<RaSandOffer> raSandOffersOf(RaSandCatalogue catalogue, String itemId) {
  final coins = <String>[];
  for (final offer in catalogue.offers) {
    if (!coins.contains(offer.coinId)) {
      coins.add(offer.coinId);
    }
  }
  return [
    for (final offer in catalogue.offers)
      if (offer.itemId == itemId) offer,
  ]..sort((a, b) {
      final coin = coins.indexOf(a.coinId).compareTo(coins.indexOf(b.coinId));
      if (coin != 0) {
        return coin;
      }
      final count = a.count.compareTo(b.count);
      return count != 0 ? count : a.price.compareTo(b.price);
    });
}

/// How a raid stands out among those of its kind. The table does not say so:
/// this is read from the raid's id.
enum RaSandRaidMark { tutorial, encounter, prey, partner }

RaSandRaidMark? raSandRaidMark(RaSandRaid raid) => switch (raid.id) {
      final id when id.contains('tutorial') || id.contains('_guide') =>
        RaSandRaidMark.tutorial,
      final id when id.startsWith('event_') => RaSandRaidMark.encounter,
      final id when id.endsWith('_prey') => RaSandRaidMark.prey,
      final id when id.endsWith('_ally') => RaSandRaidMark.partner,
      _ => null,
    };

/// One raid with its kind and its number among those of the kind's name,
/// from 1: two kinds are both called special raids.
typedef RaSandNumberedRaid = ({
  RaSandRaidType type,
  RaSandRaid raid,
  int number,
});

/// The raid of a monthly challenge.
RaSandRaid? raSandRaidOf(RaSandRegions regions, RaSandChallenge challenge) {
  for (final type in regions.raids) {
    for (final raid in type.groups) {
      if (raid.id == challenge.raidId) {
        return raid;
      }
    }
  }
  return null;
}

List<RaSandNumberedRaid> raSandRaidsOf(RaSandRegions regions) {
  final numbers = <String, int>{};
  return [
    for (final type in regions.raids)
      for (final raid in type.groups)
        (
          type: type,
          raid: raid,
          number: numbers.update(type.name, (n) => n + 1, ifAbsent: () => 1),
        ),
  ];
}

/// An enemy the mode does something with.
final class RaSandFoe {
  const RaSandFoe({
    required this.enemyId,
    this.drops = const [],
    this.bossRewards = const [],
    this.livestock,
    this.racer,
    this.raidTypes = const [],
  });

  final String enemyId;

  /// What it leaves when defeated.
  final List<RaSandDrop> drops;

  /// What the game shows for it as one of the strongest.
  final List<String> bossRewards;

  /// What it becomes when caught.
  final RaSandLivestock? livestock;

  /// The racer it becomes when caught.
  final RaSandRacer? racer;

  /// The kinds of raids it is in.
  final List<RaSandRaidType> raidTypes;
}

/// The enemies with drops, prey and raiders of the mode: those that leave
/// something first, in the table's order, then the raiders, then what is only
/// caught for the races.
List<RaSandFoe> raSandFoesOf(RaSandCatalogue catalogue, RaSandRegions regions) {
  final bosses = {
    for (final boss in regions.bosses)
      if (boss.unitId.startsWith('enemy_')) boss.unitId: boss.rewards,
  };
  final prey = {
    for (final animal in catalogue.livestock) animal.enemyId: animal,
  };
  final raidTypes = <String, List<RaSandRaidType>>{};
  for (final type in regions.raids) {
    for (final raid in type.groups) {
      for (final enemyId in raid.enemies.keys) {
        final types = raidTypes[enemyId] ??= [];
        // Two kinds of special raids share a name.
        if (!types.any((other) => other.name == type.name)) {
          types.add(type);
        }
      }
    }
  }
  final ids = {
    for (final drop in catalogue.drops) drop.sourceId,
    ...bosses.keys,
    ...prey.keys,
    ...raidTypes.keys,
    for (final racer in catalogue.races.racers)
      if (racer.wildId.isNotEmpty) racer.wildId,
  };
  return [
    for (final id in ids)
      RaSandFoe(
        enemyId: id,
        drops: [
          for (final drop in catalogue.drops)
            if (drop.sourceId == id) drop,
        ],
        bossRewards: bosses[id] ?? const [],
        livestock: prey[id],
        racer: catalogue.races.racerOfWild(id),
        raidTypes: raidTypes[id] ?? const [],
      ),
  ];
}

/// The sites whose level names [enemyId]; [levels] is the level index of
/// the season's sites.
List<(RaSandSite, LevelIndexEnemy)> raSandSitesOfEnemy(
  String enemyId,
  RaSandRegions regions,
  Map<String, LevelIndexEntry> levels,
) =>
    [
      for (final site in regions.sites)
        if (!site.isTraining)
          for (final enemy
              in levels[levelIndexKey(site.levelId)]?.enemies ?? const [])
            if (enemy.enemyId == enemyId) (site, enemy),
    ];

/// The combinations of [food] that have all of [picks], an ingredient picked
/// twice twice; the order does not matter.
List<List<String>> raSandRecipesWith(RaSandFood food, List<String> picks) => [
      for (final recipe in food.recipes)
        if (_covers(recipe, picks)) recipe,
    ];

bool _covers(List<String> recipe, List<String> picks) {
  final left = [...recipe];
  return picks.every(left.remove);
}

/// The nodes that have to be learned for [tech], the first one first, and
/// itself.
List<RaSandTech> raSandTechPath(RaSandCatalogue catalogue, RaSandTech tech) {
  final path = <RaSandTech>[tech];
  while (true) {
    final previous = catalogue.tech(path.first.previous);
    if (previous == null || path.contains(previous)) {
      return path;
    }
    path.insert(0, previous);
  }
}
