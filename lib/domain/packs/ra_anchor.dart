/// The guide of Reclamation Algorithm's season "Relaunch Anchor" (pack
/// `ra_anchor`).
///
/// The game keeps the season's rules only in the CN and TW tables, also for
/// the regions where it runs. Those regions have the texts of the items and
/// the names of buildings and enemies in their own language; every other
/// text of the guide is in the language of [RaAnchorGuide.textRegion].
library;

final class RaAnchorGuide {
  const RaAnchorGuide({
    required this.textRegion,
    this.items = const [],
    this.processes = const [],
    this.blueprints = const [],
    this.dishes = const [],
    this.spices = const [],
    this.fieldBuildings = const [],
    this.baseBuildings = const [],
    this.baseLevels = const [],
    this.scoreRules = const [],
    this.drops = const [],
    this.zones = const [],
    this.stages = const [],
    this.maps = const {},
    this.pools = const {},
    this.difficulties = const [],
    this.modes = const [],
    this.weathers = const [],
    this.squads = const [],
    this.plans = const [],
    this.planLines = const [],
    this.merits = const [],
    this.scenes = const [],
    this.tasks = const [],
    this.quests = const [],
    this.blueprintPools = const {},
    this.rewardPools = const {},
    this.shops = const [],
    this.shopPools = const {},
    this.shopGoods = const [],
    this.sellPrices = const [],
    this.baseGoods = const [],
    this.baseSellPrices = const [],
    this.animals = const [],
    this.baseAnimals = const [],
    this.energy = const [],
  });

  /// `RegionCode.value` of the table the rules and texts were read from.
  final String textRegion;

  /// In the order of the game's bag.
  final List<RaAnchorItem> items;
  final List<RaAnchorProcess> processes;
  final List<RaAnchorBlueprint> blueprints;
  final List<RaAnchorDish> dishes;
  final List<RaAnchorSpice> spices;

  /// What is built on a stage's maps.
  final List<RaAnchorFieldBuilding> fieldBuildings;

  /// What is built in the base, level by level; see
  /// [RaAnchorBaseBuilding.upgradeTo].
  final List<RaAnchorBaseBuilding> baseBuildings;
  final List<RaAnchorBaseLevel> baseLevels;
  final List<RaAnchorScoreRule> scoreRules;
  final List<RaAnchorDrop> drops;
  final List<RaAnchorZone> zones;
  final List<RaAnchorStage> stages;

  /// The level file of each map, by map id.
  final Map<String, String> maps;

  /// Map ids by the id of the pool a frontier stage draws them from.
  final Map<String, List<String>> pools;
  final List<RaAnchorDifficulty> difficulties;
  final List<RaAnchorMode> modes;
  final List<RaAnchorWeather> weathers;
  final List<RaAnchorSquad> squads;
  final List<RaAnchorPlan> plans;
  final List<RaAnchorPlanLine> planLines;
  final List<RaAnchorMerit> merits;
  final List<RaAnchorScene> scenes;
  final List<RaAnchorTask> tasks;
  final List<RaAnchorQuestLine> quests;

  /// The blueprints a milestone offers from, by [RaAnchorMilestone.poolId]
  /// and [RaAnchorMilestone.refreshPoolId].
  final Map<String, List<String>> blueprintPools;

  /// What a task gives, by the ids in [RaAnchorTask.rewards]. A pool gives
  /// one of its rows each time a task names it.
  final Map<String, List<RaAnchorDropRow>> rewardPools;

  /// The shops of the stages.
  final List<RaAnchorShop> shops;

  /// What a slot draws its good from, by [RaAnchorShopSlot.poolId]; only the
  /// pools a shop uses.
  final Map<String, RaAnchorShopPool> shopPools;

  /// The goods of [shopPools].
  final List<RaAnchorGood> shopGoods;

  /// What the shops of the stages pay for an item.
  final List<RaAnchorSellPrice> sellPrices;

  /// The goods of the base's own shop.
  final List<RaAnchorGood> baseGoods;
  final List<RaAnchorSellPrice> baseSellPrices;

  /// The wild animals that can be caught.
  final List<RaAnchorAnimal> animals;

  /// The animals that live in the base.
  final List<RaAnchorBaseAnimal> baseAnimals;

  /// What each building of the base's production line does with energy.
  final List<RaAnchorEnergy> energy;

  /// The level files of the maps of [stage] that the table names one by one;
  /// a frontier stage draws its map from a pool instead.
  List<String> levelIdsOf(RaAnchorStage stage) => [
        for (final mapId in stage.grid)
          if (maps[mapId] case final levelId? when levelId.isNotEmpty) levelId,
      ];

  /// The scenes of one title. The table repeats most of them word for word
  /// under other ids; only versions that read differently are kept.
  Map<String, List<RaAnchorScene>> scenesByTitle() {
    final groups = <String, List<RaAnchorScene>>{};
    final seen = <String>{};
    for (final scene in scenes) {
      if (seen.add(
        [
          scene.title,
          scene.text,
          for (final choice in scene.choices)
            '${choice.text}|${choice.operators}|${choice.profession}'
                '|${choice.elite}',
        ].join('\n'),
      )) {
        (groups[scene.title] ??= []).add(scene);
      }
    }
    return groups;
  }

  factory RaAnchorGuide.fromJson(Map<String, Object?> json) => RaAnchorGuide(
        textRegion: _s(json['textRegion']),
        items: _list(json['items'], RaAnchorItem.fromJson),
        processes: _list(json['processes'], RaAnchorProcess.fromJson),
        blueprints: _list(json['blueprints'], RaAnchorBlueprint.fromJson),
        dishes: _list(json['dishes'], RaAnchorDish.fromJson),
        spices: _list(json['spices'], RaAnchorSpice.fromJson),
        fieldBuildings:
            _list(json['fieldBuildings'], RaAnchorFieldBuilding.fromJson),
        baseBuildings:
            _list(json['baseBuildings'], RaAnchorBaseBuilding.fromJson),
        baseLevels: _list(json['baseLevels'], RaAnchorBaseLevel.fromJson),
        scoreRules: _list(json['scoreRules'], RaAnchorScoreRule.fromJson),
        drops: _list(json['drops'], RaAnchorDrop.fromJson),
        zones: _list(json['zones'], RaAnchorZone.fromJson),
        stages: _list(json['stages'], RaAnchorStage.fromJson),
        maps: {
          for (final MapEntry(:key, :value) in _map(json['maps']).entries)
            key: _s(value),
        },
        pools: {
          for (final MapEntry(:key, :value) in _map(json['pools']).entries)
            key: _strings(value),
        },
        difficulties: _list(json['difficulties'], RaAnchorDifficulty.fromJson),
        modes: _list(json['modes'], RaAnchorMode.fromJson),
        weathers: _list(json['weathers'], RaAnchorWeather.fromJson),
        squads: _list(json['squads'], RaAnchorSquad.fromJson),
        plans: _list(json['plans'], RaAnchorPlan.fromJson),
        planLines: _list(json['planLines'], RaAnchorPlanLine.fromJson),
        merits: _list(json['merits'], RaAnchorMerit.fromJson),
        scenes: _list(json['scenes'], RaAnchorScene.fromJson),
        tasks: _list(json['tasks'], RaAnchorTask.fromJson),
        quests: _list(json['quests'], RaAnchorQuestLine.fromJson),
        blueprintPools: {
          for (final MapEntry(:key, :value)
              in _map(json['blueprintPools']).entries)
            key: _strings(value),
        },
        rewardPools: {
          for (final MapEntry(:key, :value)
              in _map(json['rewardPools']).entries)
            key: _dropRows(value),
        },
        shops: _list(json['shops'], RaAnchorShop.fromJson),
        shopPools: {
          for (final MapEntry(:key, :value) in _map(json['shopPools']).entries)
            key: RaAnchorShopPool.fromJson(_map(value)),
        },
        shopGoods: _list(json['shopGoods'], RaAnchorGood.fromJson),
        sellPrices: _sellPrices(json['sellPrices']),
        baseGoods: _list(json['baseGoods'], RaAnchorGood.fromJson),
        baseSellPrices: _sellPrices(json['baseSellPrices']),
        animals: _list(json['animals'], RaAnchorAnimal.fromJson),
        baseAnimals: _list(json['baseAnimals'], RaAnchorBaseAnimal.fromJson),
        energy: _list(json['energy'], RaAnchorEnergy.fromJson),
      );

  Map<String, Object?> toJson() => {
        'textRegion': textRegion,
        'items': [for (final e in items) e.toJson()],
        'processes': [for (final e in processes) e.toJson()],
        'blueprints': [for (final e in blueprints) e.toJson()],
        'dishes': [for (final e in dishes) e.toJson()],
        'spices': [for (final e in spices) e.toJson()],
        'fieldBuildings': [for (final e in fieldBuildings) e.toJson()],
        'baseBuildings': [for (final e in baseBuildings) e.toJson()],
        'baseLevels': [for (final e in baseLevels) e.toJson()],
        'scoreRules': [for (final e in scoreRules) e.toJson()],
        'drops': [for (final e in drops) e.toJson()],
        'zones': [for (final e in zones) e.toJson()],
        'stages': [for (final e in stages) e.toJson()],
        'maps': maps,
        'pools': pools,
        'difficulties': [for (final e in difficulties) e.toJson()],
        'modes': [for (final e in modes) e.toJson()],
        'weathers': [for (final e in weathers) e.toJson()],
        'squads': [for (final e in squads) e.toJson()],
        'plans': [for (final e in plans) e.toJson()],
        'planLines': [for (final e in planLines) e.toJson()],
        'merits': [for (final e in merits) e.toJson()],
        'scenes': [for (final e in scenes) e.toJson()],
        'tasks': [for (final e in tasks) e.toJson()],
        'quests': [for (final e in quests) e.toJson()],
        'blueprintPools': blueprintPools,
        'rewardPools': {
          for (final MapEntry(:key, :value) in rewardPools.entries)
            key: _dropRowsJson(value),
        },
        'shops': [for (final e in shops) e.toJson()],
        'shopPools': {
          for (final MapEntry(:key, :value) in shopPools.entries)
            key: value.toJson(),
        },
        'shopGoods': [for (final e in shopGoods) e.toJson()],
        'sellPrices': [for (final e in sellPrices) e.toJson()],
        'baseGoods': [for (final e in baseGoods) e.toJson()],
        'baseSellPrices': [for (final e in baseSellPrices) e.toJson()],
        'animals': [for (final e in animals) e.toJson()],
        'baseAnimals': [for (final e in baseAnimals) e.toJson()],
        'energy': [for (final e in energy) e.toJson()],
      };
}

/// The base buildings by item id and by what they are upgraded from.
final class RaAnchorBuildings {
  RaAnchorBuildings(this._all) {
    for (final building in _all) {
      _byItem[building.itemId] = building;
      if (building.upgradeTo case final next?) {
        _upgradedFrom[next] = building.itemId;
      }
    }
  }

  final List<RaAnchorBaseBuilding> _all;
  final _byItem = <String, RaAnchorBaseBuilding>{};
  final _upgradedFrom = <String, String>{};

  RaAnchorBaseBuilding? operator [](String itemId) => _byItem[itemId];

  /// The levels of the base building [itemId] is one of, the lowest first.
  List<RaAnchorBaseBuilding> chainOf(String itemId) {
    var first = itemId;
    final seen = {itemId};
    for (var id = _upgradedFrom[first]; id != null && seen.add(id);) {
      first = id;
      id = _upgradedFrom[id];
    }
    final chain = <RaAnchorBaseBuilding>[];
    for (String? id = first;
        id != null && !chain.any((e) => e.itemId == id);
        id = chain.last.upgradeTo) {
      final building = _byItem[id];
      if (building == null) {
        break;
      }
      chain.add(building);
    }
    return chain;
  }

  /// Every base building once, with its levels.
  late final List<List<RaAnchorBaseBuilding>> chains = [
    for (final building in _all)
      if (!_upgradedFrom.containsKey(building.itemId)) chainOf(building.itemId),
  ];
}

/// So many of one item.
final class RaAnchorAmount {
  const RaAnchorAmount(this.itemId, this.count);

  final String itemId;
  final int count;

  factory RaAnchorAmount.fromJson(List<Object?> json) =>
      RaAnchorAmount(_s(json[0]), _i(json[1]));

  List<Object?> toJson() => [itemId, count];
}

/// An item of the season. All its texts are in the region's language.
final class RaAnchorItem {
  const RaAnchorItem({
    required this.id,
    required this.name,
    required this.type,
    this.rarity = 0,
    this.usage = '',
    this.description = '',
    this.obtain = '',
    this.trapId,
  });

  final String id;
  final String name;

  /// The game's kind of item (`BUILDINGMAT`, `RELIC`, ...).
  final String type;
  final int rarity;

  /// What it does.
  final String usage;
  final String description;
  final String obtain;

  /// The device whose picture shows the item; only what can be built has one.
  final String? trapId;

  factory RaAnchorItem.fromJson(Map<String, Object?> json) => RaAnchorItem(
        id: _s(json['id']),
        name: _s(json['name']),
        type: _s(json['type']),
        rarity: _i(json['rarity']),
        usage: _s(json['usage']),
        description: _s(json['text']),
        obtain: _s(json['obtain']),
        trapId: json['trap'] as String?,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'type': type,
        if (rarity != 0) 'rarity': rarity,
        if (usage.isNotEmpty) 'usage': usage,
        if (description.isNotEmpty) 'text': description,
        if (obtain.isNotEmpty) 'obtain': obtain,
        if (trapId != null) 'trap': trapId,
      };
}

/// A line of a processing building with its levels.
final class RaAnchorProcess {
  const RaAnchorProcess({
    required this.id,
    required this.levels,
    this.outputId,
  });

  final String id;

  /// Null for a line that turns goods into prosperity.
  final String? outputId;

  /// The lowest level first.
  final List<RaAnchorProcessLevel> levels;

  factory RaAnchorProcess.fromJson(Map<String, Object?> json) =>
      RaAnchorProcess(
        id: _s(json['id']),
        outputId: json['output'] as String?,
        levels: _list(json['levels'], RaAnchorProcessLevel.fromJson),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        if (outputId != null) 'output': outputId,
        'levels': [for (final level in levels) level.toJson()],
      };
}

final class RaAnchorProcessLevel {
  const RaAnchorProcessLevel({
    required this.level,
    required this.materials,
    this.count = 0,
    this.prosperity = 0,
  });

  final int level;
  final List<RaAnchorAmount> materials;

  /// How many of the output one run makes.
  final int count;
  final int prosperity;

  factory RaAnchorProcessLevel.fromJson(Map<String, Object?> json) =>
      RaAnchorProcessLevel(
        level: _i(json['level']),
        materials: _amounts(json['materials']),
        count: _i(json['count']),
        prosperity: _i(json['prosperity']),
      );

  Map<String, Object?> toJson() => {
        'level': level,
        'materials': _amountsJson(materials),
        if (count != 0) 'count': count,
        if (prosperity != 0) 'prosperity': prosperity,
      };
}

/// What a blueprint lets the player build, and from what.
final class RaAnchorBlueprint {
  const RaAnchorBlueprint({
    required this.itemId,
    required this.outputId,
    required this.materials,
    this.count = 1,
    this.refundPercent = 0,
  });

  /// The blueprint itself.
  final String itemId;
  final String outputId;
  final List<RaAnchorAmount> materials;
  final int count;

  /// The share of the materials that comes back when the building is taken
  /// down.
  final int refundPercent;

  factory RaAnchorBlueprint.fromJson(Map<String, Object?> json) =>
      RaAnchorBlueprint(
        itemId: _s(json['id']),
        outputId: _s(json['output']),
        materials: _amounts(json['materials']),
        count: _i(json['count'], 1),
        refundPercent: _i(json['refund']),
      );

  Map<String, Object?> toJson() => {
        'id': itemId,
        'output': outputId,
        'materials': _amountsJson(materials),
        if (count != 1) 'count': count,
        if (refundPercent != 0) 'refund': refundPercent,
      };
}

final class RaAnchorDish {
  const RaAnchorDish({
    required this.itemId,
    required this.ingredients,
    this.attributes = const [],
  });

  final String itemId;

  /// Its main ingredients; one can be there more than once.
  final List<String> ingredients;

  /// What it improves (`ATTACK`, `SURVIVE`, ...).
  final List<String> attributes;

  factory RaAnchorDish.fromJson(Map<String, Object?> json) => RaAnchorDish(
        itemId: _s(json['id']),
        ingredients: _strings(json['ingredients']),
        attributes: _strings(json['attributes']),
      );

  Map<String, Object?> toJson() => {
        'id': itemId,
        'ingredients': ingredients,
        if (attributes.isNotEmpty) 'attributes': attributes,
      };
}

/// An ingredient that adds an effect to any dish.
final class RaAnchorSpice {
  const RaAnchorSpice({
    required this.itemId,
    required this.text,
    required this.attribute,
  });

  final String itemId;
  final String text;
  final String attribute;

  factory RaAnchorSpice.fromJson(Map<String, Object?> json) => RaAnchorSpice(
        itemId: _s(json['id']),
        text: _s(json['text']),
        attribute: _s(json['attribute']),
      );

  Map<String, Object?> toJson() =>
      {'id': itemId, 'text': text, 'attribute': attribute};
}

/// A building of the stages' maps.
final class RaAnchorFieldBuilding {
  const RaAnchorFieldBuilding({
    required this.itemId,
    required this.kind,
    this.prosperity = 0,
    this.appeal = 0,
    this.limit,
  });

  final String itemId;

  /// `INFRASTRUCTURE`, `PRODUCER`, `PROCESSOR`, `SERVICE`, `AESTHETICS` or
  /// `TACTICAL`.
  final String kind;
  final int prosperity;
  final int appeal;

  /// How many can stand at once; null without a limit of its own.
  final int? limit;

  factory RaAnchorFieldBuilding.fromJson(Map<String, Object?> json) =>
      RaAnchorFieldBuilding(
        itemId: _s(json['id']),
        kind: _s(json['kind']),
        prosperity: _i(json['prosperity']),
        appeal: _i(json['appeal']),
        limit: (json['limit'] as num?)?.toInt(),
      );

  Map<String, Object?> toJson() => {
        'id': itemId,
        'kind': kind,
        if (prosperity != 0) 'prosperity': prosperity,
        if (appeal != 0) 'appeal': appeal,
        if (limit != null) 'limit': limit,
      };
}

/// One level of a building of the base.
final class RaAnchorBaseBuilding {
  const RaAnchorBaseBuilding({
    required this.itemId,
    required this.kind,
    this.level = 1,
    this.score = 0,
    this.upgradeTo,
    this.upgradeCost = const [],
    this.upgradeBaseLevel = 0,
    this.limits = const [],
  });

  final String itemId;

  /// `PDLINE`, `PATH`, `AGRICULTURE`, `SETTLEMENT`, `DECORATION` or `OTHER`.
  final String kind;

  /// Its place in the chain of upgrades, from 1.
  final int level;

  /// The construct score it gives.
  final int score;

  /// The item it becomes when it is upgraded; null at the end of its chain.
  final String? upgradeTo;
  final List<RaAnchorAmount> upgradeCost;

  /// The base level the upgrade needs.
  final int upgradeBaseLevel;

  /// How many can stand, by base level.
  final List<RaAnchorLimit> limits;

  factory RaAnchorBaseBuilding.fromJson(Map<String, Object?> json) =>
      RaAnchorBaseBuilding(
        itemId: _s(json['id']),
        kind: _s(json['kind']),
        level: _i(json['level'], 1),
        score: _i(json['score']),
        upgradeTo: json['next'] as String?,
        upgradeCost: _amounts(json['cost']),
        upgradeBaseLevel: _i(json['needs']),
        limits: [
          for (final row in _rows(json['limits']))
            RaAnchorLimit(_i(row[0]), _i(row[1])),
        ],
      );

  Map<String, Object?> toJson() => {
        'id': itemId,
        'kind': kind,
        if (level != 1) 'level': level,
        if (score != 0) 'score': score,
        if (upgradeTo != null) 'next': upgradeTo,
        if (upgradeCost.isNotEmpty) 'cost': _amountsJson(upgradeCost),
        if (upgradeBaseLevel != 0) 'needs': upgradeBaseLevel,
        if (limits.isNotEmpty)
          'limits': [
            for (final limit in limits) [limit.baseLevel, limit.count],
          ],
      };
}

final class RaAnchorLimit {
  const RaAnchorLimit(this.baseLevel, this.count);

  final int baseLevel;
  final int count;
}

final class RaAnchorBaseLevel {
  const RaAnchorBaseLevel({
    required this.level,
    this.text = '',
    this.wonder = '',
    this.wonderScore = 0,
    this.unlocks = const [],
    this.conditions = const [],
    this.cost = const [],
    this.rewards = const [],
  });

  final int level;
  final String text;

  /// The landmark that comes with the level.
  final String wonder;
  final int wonderScore;
  final List<RaAnchorUnlock> unlocks;
  final List<RaAnchorCondition> conditions;
  final List<RaAnchorAmount> cost;

  /// Items of the game's item table, not of the season.
  final List<RaAnchorAmount> rewards;

  factory RaAnchorBaseLevel.fromJson(Map<String, Object?> json) =>
      RaAnchorBaseLevel(
        level: _i(json['level']),
        text: _s(json['text']),
        wonder: _s(json['wonder']),
        wonderScore: _i(json['wonderScore']),
        unlocks: _list(json['unlocks'], RaAnchorUnlock.fromJson),
        conditions: _list(json['conditions'], RaAnchorCondition.fromJson),
        cost: _amounts(json['cost']),
        rewards: _amounts(json['rewards']),
      );

  Map<String, Object?> toJson() => {
        'level': level,
        if (text.isNotEmpty) 'text': text,
        if (wonder.isNotEmpty) 'wonder': wonder,
        if (wonderScore != 0) 'wonderScore': wonderScore,
        if (unlocks.isNotEmpty)
          'unlocks': [for (final e in unlocks) e.toJson()],
        if (conditions.isNotEmpty)
          'conditions': [for (final e in conditions) e.toJson()],
        if (cost.isNotEmpty) 'cost': _amountsJson(cost),
        if (rewards.isNotEmpty) 'rewards': _amountsJson(rewards),
      };
}

/// Something that a base level opens or raises.
final class RaAnchorUnlock {
  const RaAnchorUnlock({required this.text, this.level = 0, this.count = 0});

  final String text;

  /// The level something can now be raised to; 0 when it is not about that.
  final int level;

  /// How many are unlocked; 0 when the game names no number.
  final int count;

  factory RaAnchorUnlock.fromJson(Map<String, Object?> json) => RaAnchorUnlock(
        text: _s(json['text']),
        level: _i(json['level']),
        count: _i(json['count']),
      );

  Map<String, Object?> toJson() => {
        'text': text,
        if (level != 0) 'level': level,
        if (count != 0) 'count': count,
      };
}

/// What a base level asks for. At most one of the three structured forms is
/// set, for a condition the app can say in the region's language; [text] is
/// always the table's own.
final class RaAnchorCondition {
  const RaAnchorCondition({
    required this.text,
    this.building,
    this.stageCode,
    this.score,
  });

  final String text;

  /// So many of a building stand in the base.
  final RaAnchorAmount? building;

  /// A stage is cleared.
  final String? stageCode;

  /// The base has a construct score.
  final int? score;

  factory RaAnchorCondition.fromJson(Map<String, Object?> json) =>
      RaAnchorCondition(
        text: _s(json['text']),
        building: switch (json['building']) {
          final List<Object?> row => RaAnchorAmount.fromJson(row),
          _ => null,
        },
        stageCode: json['stage'] as String?,
        score: (json['score'] as num?)?.toInt(),
      );

  Map<String, Object?> toJson() => {
        'text': text,
        if (building != null) 'building': building!.toJson(),
        if (stageCode != null) 'stage': stageCode,
        if (score != null) 'score': score,
      };
}

/// Extra construct score for buildings side by side.
final class RaAnchorScoreRule {
  const RaAnchorScoreRule({required this.text, required this.score});

  final String text;
  final int score;

  factory RaAnchorScoreRule.fromJson(Map<String, Object?> json) =>
      RaAnchorScoreRule(text: _s(json['text']), score: _i(json['score']));

  Map<String, Object?> toJson() => {'text': text, 'score': score};
}

/// Something that leaves items behind: an enemy, a device of the map, or any
/// enemy of a rank.
final class RaAnchorDrop {
  const RaAnchorDrop({
    required this.sourceId,
    required this.source,
    required this.slots,
  });

  /// An enemy id, a device id, or `ELITE` / `BOSS`.
  final String sourceId;
  final RaAnchorDropSource source;

  /// Each slot gives one of its rows.
  final List<List<RaAnchorDropRow>> slots;

  factory RaAnchorDrop.fromJson(Map<String, Object?> json) => RaAnchorDrop(
        sourceId: _s(json['id']),
        source: RaAnchorDropSource.values.asNameMap()[json['source']] ??
            RaAnchorDropSource.enemy,
        slots: [
          for (final slot in _rows(json['slots'])) _dropRows(slot),
        ],
      );

  Map<String, Object?> toJson() => {
        'id': sourceId,
        'source': source.name,
        'slots': [for (final slot in slots) _dropRowsJson(slot)],
      };
}

enum RaAnchorDropSource { enemy, device, rank }

final class RaAnchorDropRow {
  const RaAnchorDropRow({
    required this.itemId,
    required this.count,
    required this.chance,
  });

  /// Null for a random draw the table does not spell out.
  final String? itemId;

  /// 0 when the row stands for nothing.
  final int count;

  /// The row's share of its slot's weights, 0 to 1.
  final double chance;
}

/// An area of the world map.
final class RaAnchorZone {
  const RaAnchorZone({
    required this.id,
    required this.name,
    this.englishName = '',
  });

  final String id;
  final String name;

  /// The name the game writes in English on every region's map.
  final String englishName;

  factory RaAnchorZone.fromJson(Map<String, Object?> json) => RaAnchorZone(
        id: _s(json['id']),
        name: _s(json['name']),
        englishName: _s(json['english']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        if (englishName.isNotEmpty) 'english': englishName,
      };
}

final class RaAnchorStage {
  const RaAnchorStage({
    required this.id,
    required this.code,
    required this.name,
    required this.zoneId,
    this.text = '',
    this.goal = '',
    this.previousId,
    this.days = 0,
    this.daySeconds = 0,
    this.dayTargets = const [],
    this.target = 0,
    this.squadMax = 0,
    this.firstRecruits = 0,
    this.dailyRecruits = 0,
    this.startItems = const [],
    this.milestones = const [],
    this.firstRewards = const [],
    this.factors = const [],
    this.hardFactors = const [],
    this.grid = const [],
    this.startCells = const [],
    this.poolId,
    this.maxDifficulty = 0,
    this.enemies = const [],
    this.taskSlots = const [],
    this.taskPool = const [],
  });

  final String id;

  /// `RA-5`, `RA-EX-1`; the same in every region.
  final String code;
  final String name;

  /// Empty for a stage that is not on the map.
  final String zoneId;
  final String text;

  /// What the first day asks for.
  final String goal;

  /// The stage that opens it.
  final String? previousId;
  final int days;
  final int daySeconds;

  /// The build score to have by the end of each day.
  final List<int> dayTargets;
  final int target;
  final int squadMax;
  final int firstRecruits;
  final int dailyRecruits;
  final List<RaAnchorAmount> startItems;
  final List<RaAnchorMilestone> milestones;
  final List<RaAnchorAmount> firstRewards;

  /// How a run is paid out: item and factor. The table does not say what
  /// the factor is multiplied with.
  final List<RaAnchorFactor> factors;
  final List<RaAnchorFactor> hardFactors;

  /// The map ids of a scenario, three rows of three from the top left; empty
  /// where there is no map.
  final List<String> grid;

  /// The places in [grid] that are open at the start.
  final List<int> startCells;

  /// A frontier stage draws its maps from this pool ([RaAnchorGuide.pools]).
  final String? poolId;
  final int maxDifficulty;

  /// The enemies the game lists for it; only frontier stages have a list.
  final List<String> enemies;
  final List<RaAnchorTaskSlot> taskSlots;

  /// The tasks the open slots draw from.
  final List<String> taskPool;

  bool get isFrontier => poolId != null;

  factory RaAnchorStage.fromJson(Map<String, Object?> json) => RaAnchorStage(
        id: _s(json['id']),
        code: _s(json['code']),
        name: _s(json['name']),
        zoneId: _s(json['zone']),
        text: _s(json['text']),
        goal: _s(json['goal']),
        previousId: json['previous'] as String?,
        days: _i(json['days']),
        daySeconds: _i(json['seconds']),
        dayTargets: _ints(json['dayTargets']),
        target: _i(json['target']),
        squadMax: _i(json['squad']),
        firstRecruits: _i(json['recruits']),
        dailyRecruits: _i(json['dailyRecruits']),
        startItems: _amounts(json['start']),
        milestones: _list(json['milestones'], RaAnchorMilestone.fromJson),
        firstRewards: _amounts(json['first']),
        factors: _factors(json['factors']),
        hardFactors: _factors(json['hardFactors']),
        grid: _strings(json['grid']),
        startCells: _ints(json['startCells']),
        poolId: json['pool'] as String?,
        maxDifficulty: _i(json['maxDifficulty']),
        enemies: _strings(json['enemies']),
        taskSlots: _list(json['slots'], RaAnchorTaskSlot.fromJson),
        taskPool: _strings(json['tasks']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'code': code,
        'name': name,
        if (zoneId.isNotEmpty) 'zone': zoneId,
        if (text.isNotEmpty) 'text': text,
        if (goal.isNotEmpty) 'goal': goal,
        if (previousId != null) 'previous': previousId,
        if (days != 0) 'days': days,
        if (daySeconds != 0) 'seconds': daySeconds,
        if (dayTargets.isNotEmpty) 'dayTargets': dayTargets,
        if (target != 0) 'target': target,
        if (squadMax != 0) 'squad': squadMax,
        if (firstRecruits != 0) 'recruits': firstRecruits,
        if (dailyRecruits != 0) 'dailyRecruits': dailyRecruits,
        if (startItems.isNotEmpty) 'start': _amountsJson(startItems),
        if (milestones.isNotEmpty)
          'milestones': [for (final e in milestones) e.toJson()],
        if (firstRewards.isNotEmpty) 'first': _amountsJson(firstRewards),
        if (factors.isNotEmpty) 'factors': _factorsJson(factors),
        if (hardFactors.isNotEmpty) 'hardFactors': _factorsJson(hardFactors),
        if (grid.isNotEmpty) 'grid': grid,
        if (startCells.isNotEmpty) 'startCells': startCells,
        if (poolId != null) 'pool': poolId,
        if (maxDifficulty != 0) 'maxDifficulty': maxDifficulty,
        if (enemies.isNotEmpty) 'enemies': enemies,
        if (taskSlots.isNotEmpty)
          'slots': [for (final e in taskSlots) e.toJson()],
        if (taskPool.isNotEmpty) 'tasks': taskPool,
      };
}

final class RaAnchorFactor {
  const RaAnchorFactor(this.itemId, this.factor);

  final String itemId;
  final double factor;
}

/// At a build score of [target] the player picks from blueprints.
final class RaAnchorMilestone {
  const RaAnchorMilestone({
    required this.target,
    required this.choices,
    required this.poolId,
    this.refreshPoolId,
  });

  final int target;

  /// How many are offered.
  final int choices;

  /// What the offers are drawn from; see [RaAnchorGuide.blueprintPools].
  final String poolId;

  /// What the offers are drawn from after the player has them drawn anew,
  /// often a much larger pool; null where that is not possible.
  final String? refreshPoolId;

  factory RaAnchorMilestone.fromJson(Map<String, Object?> json) =>
      RaAnchorMilestone(
        target: _i(json['target']),
        choices: _i(json['choices']),
        poolId: _s(json['pool']),
        refreshPoolId: json['refresh'] as String?,
      );

  Map<String, Object?> toJson() => {
        'target': target,
        'choices': choices,
        'pool': poolId,
        if (refreshPoolId != null) 'refresh': refreshPoolId,
      };
}

/// A place on a stage's task board that opens on a day.
final class RaAnchorTaskSlot {
  const RaAnchorTaskSlot({
    required this.day,
    required this.level,
    this.tasks = const [],
  });

  final int day;
  final int level;

  /// Its fixed tasks; empty when it draws one from [RaAnchorStage.taskPool].
  final List<String> tasks;

  factory RaAnchorTaskSlot.fromJson(Map<String, Object?> json) =>
      RaAnchorTaskSlot(
        day: _i(json['day']),
        level: _i(json['level']),
        tasks: _strings(json['tasks']),
      );

  Map<String, Object?> toJson() => {
        'day': day,
        'level': level,
        if (tasks.isNotEmpty) 'tasks': tasks,
      };
}

/// A difficulty of the frontier stages.
final class RaAnchorDifficulty {
  const RaAnchorDifficulty({
    required this.level,
    required this.text,
    this.factor = 1,
    this.conditions = const [],
  });

  final int level;
  final String text;

  /// What the score of a run is multiplied with.
  final double factor;
  final List<String> conditions;

  factory RaAnchorDifficulty.fromJson(Map<String, Object?> json) =>
      RaAnchorDifficulty(
        level: _i(json['level']),
        text: _s(json['text']),
        factor: _d(json['factor'], 1),
        conditions: _strings(json['conditions']),
      );

  Map<String, Object?> toJson() => {
        'level': level,
        'text': text,
        'factor': factor,
        if (conditions.isNotEmpty) 'conditions': conditions,
      };
}

final class RaAnchorMode {
  const RaAnchorMode({
    required this.name,
    required this.text,
    this.factor = 1,
  });

  final String name;
  final String text;
  final double factor;

  factory RaAnchorMode.fromJson(Map<String, Object?> json) => RaAnchorMode(
        name: _s(json['name']),
        text: _s(json['text']),
        factor: _d(json['factor'], 1),
      );

  Map<String, Object?> toJson() =>
      {'name': name, 'text': text, 'factor': factor};
}

final class RaAnchorWeather {
  const RaAnchorWeather({
    required this.name,
    required this.effect,
    this.text = '',
  });

  final String name;
  final String effect;
  final String text;

  factory RaAnchorWeather.fromJson(Map<String, Object?> json) =>
      RaAnchorWeather(
        name: _s(json['name']),
        effect: _s(json['effect']),
        text: _s(json['text']),
      );

  Map<String, Object?> toJson() => {
        'name': name,
        'effect': effect,
        if (text.isNotEmpty) 'text': text,
      };
}

/// What a run starts with, chosen before it.
final class RaAnchorSquad {
  const RaAnchorSquad({required this.name, required this.levels});

  final String name;
  final List<RaAnchorSquadLevel> levels;

  factory RaAnchorSquad.fromJson(Map<String, Object?> json) => RaAnchorSquad(
        name: _s(json['name']),
        levels: _list(json['levels'], RaAnchorSquadLevel.fromJson),
      );

  Map<String, Object?> toJson() => {
        'name': name,
        'levels': [for (final level in levels) level.toJson()],
      };
}

final class RaAnchorSquadLevel {
  const RaAnchorSquadLevel({required this.effect, this.condition = ''});

  final String effect;
  final String condition;

  factory RaAnchorSquadLevel.fromJson(Map<String, Object?> json) =>
      RaAnchorSquadLevel(
        effect: _s(json['effect']),
        condition: _s(json['condition']),
      );

  Map<String, Object?> toJson() => {
        'effect': effect,
        if (condition.isNotEmpty) 'condition': condition,
      };
}

/// A node of the tech tree.
final class RaAnchorPlan {
  const RaAnchorPlan({
    required this.id,
    required this.branch,
    required this.name,
    required this.text,
    required this.column,
    required this.row,
    this.cost = 0,
    this.baseLevel = 0,
    this.previousId,
  });

  final String id;

  /// `EXPLORE`, `RESOURCE` or `INITIAL`.
  final String branch;
  final String name;
  final String text;

  /// Its place on the game's own grid, from 1.
  final int column;
  final int row;

  /// Plan points.
  final int cost;

  /// The base level it needs; 0 for none.
  final int baseLevel;
  final String? previousId;

  factory RaAnchorPlan.fromJson(Map<String, Object?> json) => RaAnchorPlan(
        id: _s(json['id']),
        branch: _s(json['branch']),
        name: _s(json['name']),
        text: _s(json['text']),
        column: _i(json['column']),
        row: _i(json['row']),
        cost: _i(json['cost']),
        baseLevel: _i(json['baseLevel']),
        previousId: json['previous'] as String?,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'branch': branch,
        'name': name,
        'text': text,
        'column': column,
        'row': row,
        if (cost != 0) 'cost': cost,
        if (baseLevel != 0) 'baseLevel': baseLevel,
        if (previousId != null) 'previous': previousId,
      };
}

/// A piece of the lines between the nodes, on the same grid.
final class RaAnchorPlanLine {
  const RaAnchorPlanLine({
    required this.branch,
    required this.fromColumn,
    required this.fromRow,
    required this.toColumn,
    required this.toRow,
  });

  final String branch;
  final int fromColumn;
  final int fromRow;
  final int toColumn;
  final int toRow;

  factory RaAnchorPlanLine.fromJson(Map<String, Object?> json) {
    final at = _ints(json['at']);
    return RaAnchorPlanLine(
      branch: _s(json['branch']),
      fromColumn: at[0],
      fromRow: at[1],
      toColumn: at[2],
      toRow: at[3],
    );
  }

  Map<String, Object?> toJson() => {
        'branch': branch,
        'at': [fromColumn, fromRow, toColumn, toRow],
      };
}

final class RaAnchorMerit {
  const RaAnchorMerit({
    required this.id,
    required this.kind,
    required this.name,
    required this.text,
    this.grade = 3,
  });

  final String id;

  /// `STORY`, `BUILD` or `EXPLORE`.
  final String kind;
  final String name;
  final String text;

  /// 1 is the highest of three.
  final int grade;

  factory RaAnchorMerit.fromJson(Map<String, Object?> json) => RaAnchorMerit(
        id: _s(json['id']),
        kind: _s(json['kind']),
        name: _s(json['name']),
        text: _s(json['text']),
        grade: _i(json['grade'], 3),
      );

  Map<String, Object?> toJson() =>
      {'id': id, 'kind': kind, 'name': name, 'text': text, 'grade': grade};
}

/// An event that asks for operators.
final class RaAnchorScene {
  const RaAnchorScene({
    required this.id,
    required this.title,
    required this.text,
    this.choices = const [],
  });

  final String id;

  /// The versions of a scene share it.
  final String title;
  final String text;
  final List<RaAnchorChoice> choices;

  factory RaAnchorScene.fromJson(Map<String, Object?> json) => RaAnchorScene(
        id: _s(json['id']),
        title: _s(json['title']),
        text: _s(json['text']),
        choices: _list(json['choices'], RaAnchorChoice.fromJson),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'text': text,
        'choices': [for (final choice in choices) choice.toJson()],
      };
}

final class RaAnchorChoice {
  const RaAnchorChoice({
    required this.text,
    this.operators = 0,
    this.profession = '',
    this.elite = 0,
  });

  final String text;

  /// How many operators it sends out; 0 for walking away.
  final int operators;

  /// The class they have to be of (`PIONEER`).
  final String profession;

  /// The least elite level.
  final int elite;

  factory RaAnchorChoice.fromJson(Map<String, Object?> json) => RaAnchorChoice(
        text: _s(json['text']),
        operators: _i(json['operators']),
        profession: _s(json['profession']),
        elite: _i(json['elite']),
      );

  Map<String, Object?> toJson() => {
        'text': text,
        if (operators != 0) 'operators': operators,
        if (profession.isNotEmpty) 'profession': profession,
        if (elite != 0) 'elite': elite,
      };
}

/// A task of a stage's task board.
final class RaAnchorTask {
  const RaAnchorTask({
    required this.id,
    required this.text,
    required this.kind,
    this.level = 1,
    this.difficulty = '',
    this.score = 0,
    this.deliveries = const [],
    this.rewards = const [],
  });

  final String id;
  final String text;

  /// The game's group of tasks; see `raAnchorTaskKinds`.
  final String kind;
  final int level;

  /// `EASY`, `NORMAL` or `HARD`.
  final String difficulty;

  /// The build score it gives.
  final int score;

  /// The items it takes.
  final List<RaAnchorAmount> deliveries;

  /// The pools it gives a row of, all of them; one that is named twice gives
  /// twice. See [RaAnchorGuide.rewardPools].
  final List<String> rewards;

  factory RaAnchorTask.fromJson(Map<String, Object?> json) => RaAnchorTask(
        id: _s(json['id']),
        text: _s(json['text']),
        kind: _s(json['kind']),
        level: _i(json['level'], 1),
        difficulty: _s(json['difficulty']),
        score: _i(json['score']),
        deliveries: _amounts(json['deliver']),
        rewards: _strings(json['rewards']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'text': text,
        'kind': kind,
        if (level != 1) 'level': level,
        if (difficulty.isNotEmpty) 'difficulty': difficulty,
        if (score != 0) 'score': score,
        if (deliveries.isNotEmpty) 'deliver': _amountsJson(deliveries),
        if (rewards.isNotEmpty) 'rewards': rewards,
      };
}

/// The game's groups of tasks, by the ids this pack gives them: the table has
/// only their names.
const raAnchorTaskKinds = [
  'resource',
  'build',
  'prosperity',
  'explore',
  'trade',
];

/// An act of the main story, or a side story.
final class RaAnchorQuestLine {
  const RaAnchorQuestLine({
    required this.id,
    required this.title,
    required this.text,
    this.isMain = false,
    this.quests = const [],
  });

  final String id;
  final String title;
  final String text;
  final bool isMain;
  final List<RaAnchorQuest> quests;

  factory RaAnchorQuestLine.fromJson(Map<String, Object?> json) =>
      RaAnchorQuestLine(
        id: _s(json['id']),
        title: _s(json['title']),
        text: _s(json['text']),
        isMain: json['main'] == true,
        quests: _list(json['quests'], RaAnchorQuest.fromJson),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'text': text,
        if (isMain) 'main': true,
        'quests': [for (final quest in quests) quest.toJson()],
      };
}

final class RaAnchorQuest {
  const RaAnchorQuest({
    required this.title,
    required this.text,
    required this.goal,
    this.stageId,
  });

  final String title;
  final String text;
  final String goal;

  /// Where it is played; null for the base.
  final String? stageId;

  factory RaAnchorQuest.fromJson(Map<String, Object?> json) => RaAnchorQuest(
        title: _s(json['title']),
        text: _s(json['text']),
        goal: _s(json['goal']),
        stageId: json['stage'] as String?,
      );

  Map<String, Object?> toJson() => {
        'title': title,
        if (text.isNotEmpty) 'text': text,
        if (goal.isNotEmpty) 'goal': goal,
        if (stageId != null) 'stage': stageId,
      };
}

/// A shop of the stages, with the stages that have it.
final class RaAnchorShop {
  const RaAnchorShop({
    required this.id,
    required this.kind,
    this.slots = const [],
    this.stages = const [],
  });

  final String id;

  /// `BATTLE` or `REST`: open during a day, or between two.
  final String kind;

  /// In the shop's order. Not all of them appear at once; see
  /// [RaAnchorShopStage.shown].
  final List<RaAnchorShopSlot> slots;
  final List<RaAnchorShopStage> stages;

  factory RaAnchorShop.fromJson(Map<String, Object?> json) => RaAnchorShop(
        id: _s(json['id']),
        kind: _s(json['kind']),
        slots: [
          for (final row in _rows(json['slots']))
            RaAnchorShopSlot(_s(row[0]), _d(row.elementAtOrNull(1), 1)),
        ],
        stages: _list(json['stages'], RaAnchorShopStage.fromJson),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'kind': kind,
        'slots': [
          for (final slot in slots)
            [slot.poolId, if (slot.priceFactor != 1) slot.priceFactor],
        ],
        'stages': [for (final e in stages) e.toJson()],
      };
}

/// A place of a shop that offers one good of its pool.
final class RaAnchorShopSlot {
  const RaAnchorShopSlot(this.poolId, [this.priceFactor = 1]);

  /// See [RaAnchorGuide.shopPools].
  final String poolId;

  /// What the price of the good is multiplied with in this slot.
  final double priceFactor;
}

final class RaAnchorShopStage {
  const RaAnchorShopStage({
    required this.stageId,
    this.shown = 0,
    this.canRefresh = false,
  });

  final String stageId;

  /// How many of the shop's slots the game shows; the table does not say
  /// which.
  final int shown;
  final bool canRefresh;

  factory RaAnchorShopStage.fromJson(Map<String, Object?> json) =>
      RaAnchorShopStage(
        stageId: _s(json['id']),
        shown: _i(json['shown']),
        canRefresh: json['refresh'] == true,
      );

  Map<String, Object?> toJson() => {
        'id': stageId,
        'shown': shown,
        if (canRefresh) 'refresh': true,
      };
}

/// The goods a slot draws one of.
final class RaAnchorShopPool {
  const RaAnchorShopPool({
    required this.weights,
    this.guaranteed = const [],
  });

  /// The weight of each good, by its id, in the table's order.
  final Map<String, int> weights;

  /// Goods the table names apart as guaranteed. It does not say when that
  /// applies.
  final List<String> guaranteed;

  /// The chance that a slot offers [goodId], 0 to 1: its share of the
  /// weights. Null where the pool has a guaranteed good, whose rule is not
  /// in the table and changes the share.
  double? shareOf(String goodId) {
    final total = weights.values.fold(0, (sum, weight) => sum + weight);
    final weight = weights[goodId];
    return guaranteed.isNotEmpty || weight == null || total <= 0
        ? null
        : weight / total;
  }

  factory RaAnchorShopPool.fromJson(Map<String, Object?> json) =>
      RaAnchorShopPool(
        weights: {
          for (final MapEntry(:key, :value) in _map(json['goods']).entries)
            key: _i(value),
        },
        guaranteed: _strings(json['guaranteed']),
      );

  Map<String, Object?> toJson() => {
        'goods': weights,
        if (guaranteed.isNotEmpty) 'guaranteed': guaranteed,
      };
}

/// Something a shop sells.
final class RaAnchorGood {
  const RaAnchorGood({
    required this.id,
    required this.itemId,
    required this.coinId,
    required this.price,
    this.count = 1,
    this.stock,
    this.unlock,
  });

  final String id;
  final String itemId;

  /// The item it is paid with.
  final String coinId;

  /// Before the slot's [RaAnchorShopSlot.priceFactor].
  final int price;

  /// How many of the item one purchase gives.
  final int count;

  /// How often it can be bought; null without a limit.
  final int? stock;

  /// What opens it in the shop of the base.
  final RaAnchorGoodUnlock? unlock;

  factory RaAnchorGood.fromJson(Map<String, Object?> json) => RaAnchorGood(
        id: _s(json['id']),
        itemId: _s(json['item']),
        coinId: _s(json['coin']),
        price: _i(json['price']),
        count: _i(json['count'], 1),
        stock: (json['stock'] as num?)?.toInt(),
        unlock: switch (json['unlock']) {
          final Map<Object?, Object?> unlock =>
            RaAnchorGoodUnlock.fromJson(_map(unlock)),
          _ => null,
        },
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'item': itemId,
        'coin': coinId,
        'price': price,
        if (count != 1) 'count': count,
        if (stock != null) 'stock': stock,
        if (unlock != null) 'unlock': unlock!.toJson(),
      };
}

/// What opens a good. At most one of the three numbers is set, for a text the
/// app can say in the region's language; [text] is always the table's own.
final class RaAnchorGoodUnlock {
  const RaAnchorGoodUnlock({
    required this.text,
    this.stageCode,
    this.baseLevel,
    this.merits,
  });

  final String text;

  /// A stage is cleared.
  final String? stageCode;

  /// The base has this level.
  final int? baseLevel;

  /// So many achievements are done.
  final int? merits;

  factory RaAnchorGoodUnlock.fromJson(Map<String, Object?> json) =>
      RaAnchorGoodUnlock(
        text: _s(json['text']),
        stageCode: json['stage'] as String?,
        baseLevel: (json['level'] as num?)?.toInt(),
        merits: (json['merits'] as num?)?.toInt(),
      );

  Map<String, Object?> toJson() => {
        'text': text,
        if (stageCode != null) 'stage': stageCode,
        if (baseLevel != null) 'level': baseLevel,
        if (merits != null) 'merits': merits,
      };
}

/// What [count] of an item are bought back for.
final class RaAnchorSellPrice {
  const RaAnchorSellPrice({
    required this.itemId,
    required this.coinId,
    required this.price,
    this.count = 1,
  });

  final String itemId;
  final String coinId;
  final int price;
  final int count;

  List<Object?> toJson() => [itemId, coinId, price, if (count != 1) count];
}

/// A wild animal, and the two forms a caught one can have.
final class RaAnchorAnimal {
  const RaAnchorAnimal({
    required this.enemyId,
    required this.itemId,
    required this.shinyItemId,
    this.shinyChance = 0,
  });

  /// The animal as it is met on a stage.
  final String enemyId;
  final String itemId;
  final String shinyItemId;

  /// The chance of the shiny form, 0 to 1.
  final double shinyChance;

  factory RaAnchorAnimal.fromJson(Map<String, Object?> json) => RaAnchorAnimal(
        enemyId: _s(json['id']),
        itemId: _s(json['item']),
        shinyItemId: _s(json['shiny']),
        shinyChance: _d(json['chance']),
      );

  Map<String, Object?> toJson() => {
        'id': enemyId,
        'item': itemId,
        'shiny': shinyItemId,
        if (shinyChance != 0) 'chance': shinyChance,
      };
}

final class RaAnchorBaseAnimal {
  const RaAnchorBaseAnimal({
    required this.itemId,
    this.isShiny = false,
  });

  final String itemId;
  final bool isShiny;

  factory RaAnchorBaseAnimal.fromJson(Map<String, Object?> json) =>
      RaAnchorBaseAnimal(
        itemId: _s(json['id']),
        isShiny: json['shiny'] == true,
      );

  Map<String, Object?> toJson() => {
        'id': itemId,
        if (isShiny) 'shiny': true,
      };
}

/// The part of a building in the base's production line.
enum RaAnchorEnergyRole {
  /// Turns energy into what [RaAnchorEnergy.outputs] names.
  station,

  /// Gives a raw material to the refiners around it.
  supply,

  /// Makes energy once every material it needs is in its range.
  refiner,

  /// Raises the energy of the refiners in its range.
  amplifier,
}

final class RaAnchorEnergy {
  const RaAnchorEnergy({
    required this.itemId,
    required this.role,
    this.energy = 0,
    this.factor = 0,
    this.materials = const [],
    this.rangeId = '',
    this.range = const [],
    this.outputs = const [],
  });

  /// One level of a base building.
  final String itemId;
  final RaAnchorEnergyRole role;

  /// What an active refiner gives.
  final int energy;

  /// The number the table has for an amplifier; its text says "doubles" at
  /// every level.
  final double factor;

  /// `WOOD`, `STONE`, `IRON`: what a supply gives or a refiner needs.
  final List<String> materials;
  final String rangeId;

  /// The rows and columns of its range, counted from the building.
  final List<(int row, int column)> range;

  /// What a station makes, as a share of the energy.
  final List<RaAnchorFactor> outputs;

  factory RaAnchorEnergy.fromJson(Map<String, Object?> json) => RaAnchorEnergy(
        itemId: _s(json['id']),
        role: RaAnchorEnergyRole.values.asNameMap()[json['role']] ??
            RaAnchorEnergyRole.supply,
        energy: _i(json['energy']),
        factor: _d(json['factor']),
        materials: _strings(json['materials']),
        rangeId: _s(json['rangeId']),
        range: [
          for (final row in _rows(json['range'])) (_i(row[0]), _i(row[1])),
        ],
        outputs: _factors(json['outputs']),
      );

  Map<String, Object?> toJson() => {
        'id': itemId,
        'role': role.name,
        if (energy != 0) 'energy': energy,
        if (factor != 0) 'factor': factor,
        if (materials.isNotEmpty) 'materials': materials,
        if (rangeId.isNotEmpty) 'rangeId': rangeId,
        if (range.isNotEmpty)
          'range': [
            for (final (row, column) in range) [row, column],
          ],
        if (outputs.isNotEmpty) 'outputs': _factorsJson(outputs),
      };
}

List<RaAnchorSellPrice> _sellPrices(Object? value) => [
      for (final row in _rows(value))
        RaAnchorSellPrice(
          itemId: _s(row[0]),
          coinId: _s(row[1]),
          price: _i(row[2]),
          count: _i(row.elementAtOrNull(3), 1),
        ),
    ];

String _s(Object? value) => value is String ? value : '';

int _i(Object? value, [int fallback = 0]) =>
    value is num ? value.toInt() : fallback;

double _d(Object? value, [double fallback = 0]) =>
    value is num ? value.toDouble() : fallback;

Map<String, Object?> _map(Object? value) =>
    value is Map ? Map<String, Object?>.from(value) : const {};

List<T> _list<T>(
  Object? value,
  T Function(Map<String, Object?> json) convert,
) =>
    [
      if (value is List)
        for (final entry in value)
          if (entry is Map) convert(Map<String, Object?>.from(entry)),
    ];

List<List<Object?>> _rows(Object? value) => [
      if (value is List)
        for (final row in value)
          if (row is List) row,
    ];

List<String> _strings(Object? value) => [
      if (value is List)
        for (final entry in value)
          if (entry is String) entry,
    ];

List<int> _ints(Object? value) => [
      if (value is List)
        for (final entry in value)
          if (entry is num) entry.toInt(),
    ];

List<RaAnchorAmount> _amounts(Object? value) =>
    [for (final row in _rows(value)) RaAnchorAmount.fromJson(row)];

List<Object?> _amountsJson(List<RaAnchorAmount> amounts) =>
    [for (final amount in amounts) amount.toJson()];

List<RaAnchorFactor> _factors(Object? value) => [
      for (final row in _rows(value)) RaAnchorFactor(_s(row[0]), _d(row[1])),
    ];

List<Object?> _factorsJson(List<RaAnchorFactor> factors) => [
      for (final factor in factors) [factor.itemId, factor.factor],
    ];

List<RaAnchorDropRow> _dropRows(Object? value) => [
      for (final row in _rows(value))
        RaAnchorDropRow(
          itemId: row[0] as String?,
          count: _i(row[1]),
          chance: _d(row[2]),
        ),
    ];

List<Object?> _dropRowsJson(List<RaAnchorDropRow> rows) => [
      for (final row in rows) [row.itemId, row.count, row.chance],
    ];
