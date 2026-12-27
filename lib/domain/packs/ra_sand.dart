/// The data of the `ra_sand` pack: the guide to Reclamation Algorithm, Tales
/// Within the Sand. One shard per [RaSandShard]; ids of items, foods and
/// buildings are the game's item ids (`sandbox_1_wood`) and lead into the
/// [RaSandCatalogue] from every other shard.
library;

/// The files of the pack.
enum RaSandShard { items, regions, events, rift }

/// One shard of the pack.
sealed class RaSandPart {
  const RaSandPart();

  RaSandShard get shard;

  Map<String, Object?> toJson();

  static RaSandPart decode(Map<String, Object?> json) =>
      switch (RaSandShard.values.byName(json['part']! as String)) {
        RaSandShard.items => RaSandCatalogue.fromJson(json),
        RaSandShard.regions => RaSandRegions.fromJson(json),
        RaSandShard.events => RaSandEvents.fromJson(json),
        RaSandShard.rift => RaSandRift.fromJson(json),
      };

  Map<String, Object?> encode() => {'part': shard.name, ...toJson()};
}

/// The enemies with drops, prey and raiders of the mode: those that leave
/// something first, in the table's order, then the raiders, then what is only
/// caught for the races.
Set<String> raSandFoeIds(RaSandCatalogue catalogue, RaSandRegions regions) => {
      for (final drop in catalogue.drops) drop.sourceId,
      for (final boss in regions.bosses)
        if (boss.unitId.startsWith('enemy_')) boss.unitId,
      for (final animal in catalogue.livestock) animal.enemyId,
      for (final type in regions.raids)
        for (final raid in type.groups) ...raid.enemies.keys,
      for (final racer in catalogue.races.racers)
        if (racer.wildId.isNotEmpty) racer.wildId,
    };

/// So many of an item.
final class RaSandCount {
  const RaSandCount(this.itemId, this.count);

  final String itemId;
  final int count;

  factory RaSandCount.fromJson(Object? json) {
    final pair = json! as List;
    return RaSandCount(pair[0] as String, (pair[1] as num).toInt());
  }

  List<Object?> toJson() => [itemId, count];
}

// ---------------------------------------------------------------------------
// items

/// What the table files an item under; the names of the groups are the
/// app's.
enum RaSandItemType {
  buildingMaterial,
  special,
  foodMaterial,
  food,
  drink,
  building,
  tactical,
  animal,
  insect,
  keepsake,
  currency,
  other,
}

/// Items, crafting, dishes, prices, the tech tree, the merits, the races and
/// the logistics.
final class RaSandCatalogue extends RaSandPart {
  RaSandCatalogue({
    required this.items,
    this.crafts = const [],
    this.tags = const {},
    this.foods = const [],
    this.foodMaterials = const [],
    this.drinkPoints = const {},
    this.drinkCost = 0,
    this.drinkItemId = '',
    this.maxFoodDays = 0,
    this.failedFoodId = '',
    this.alchemy = const [],
    this.livestock = const [],
    this.drops = const [],
    this.nodes = const [],
    this.offers = const [],
    this.techs = const [],
    this.techLines = const [],
    this.techPoints = 0,
    this.meritTypes = const [],
    this.merits = const [],
    this.races = const RaSandRaces(),
    this.logistics = const RaSandLogistics(),
  });

  /// In the game's order.
  final List<RaSandItem> items;

  /// How buildings and tactical items are made.
  final List<RaSandCraft> crafts;

  /// The game's names of [RaSandCraft.tag], in its order.
  final Map<String, String> tags;
  final List<RaSandFood> foods;
  final List<RaSandFoodMaterial> foodMaterials;

  /// What an item counts for when drinks are made of it, by item id.
  final Map<String, int> drinkPoints;

  /// The points one drink takes.
  final int drinkCost;
  final String drinkItemId;

  /// A dish never lasts longer than this.
  final int maxFoodDays;

  /// What an unknown combination gives.
  final String failedFoodId;
  final List<RaSandAlchemy> alchemy;
  final List<RaSandLivestock> livestock;

  /// What defeated enemies leave.
  final List<RaSandDrop> drops;

  /// What resource nodes on a map give; [RaSandDrop.sourceId] is a device.
  final List<RaSandDrop> nodes;
  final List<RaSandOffer> offers;
  final List<RaSandTech> techs;
  final List<RaSandTechLine> techLines;

  /// The points the whole tree takes.
  final int techPoints;

  /// The kinds of merits, in the game's order.
  final List<RaSandNamed> meritTypes;
  final List<RaSandMerit> merits;
  final RaSandRaces races;
  final RaSandLogistics logistics;

  late final Map<String, RaSandItem> _items = {
    for (final item in items) item.id: item,
  };
  late final Map<String, RaSandCraft> _crafts = {
    for (final craft in crafts) craft.itemId: craft,
  };
  late final Map<String, RaSandFood> _foods = {
    for (final food in foods) food.itemId: food,
  };
  late final Map<String, RaSandFoodMaterial> _foodMaterials = {
    for (final material in foodMaterials) material.itemId: material,
  };
  late final Map<String, RaSandTech> _techs = {
    for (final tech in techs) tech.id: tech,
  };

  @override
  RaSandShard get shard => RaSandShard.items;

  RaSandItem? item(String id) => _items[id];

  /// The game's name of an item; the id of one the table does not have.
  String nameOf(String id) => _items[id]?.name ?? id;

  RaSandCraft? craft(String itemId) => _crafts[itemId];
  RaSandFood? food(String itemId) => _foods[itemId];
  RaSandFoodMaterial? foodMaterial(String itemId) => _foodMaterials[itemId];
  RaSandTech? tech(String id) => _techs[id];

  /// The levels of the building [itemId], the first one first; one entry for
  /// what has no levels.
  List<RaSandCraft> chainOf(String itemId) {
    final craft = _crafts[itemId];
    if (craft == null) {
      return const [];
    }
    return [
      for (final other in crafts)
        if (other.group == craft.group) other,
    ]..sort((a, b) => a.level.compareTo(b.level));
  }

  factory RaSandCatalogue.fromJson(Map<String, Object?> json) =>
      RaSandCatalogue(
        items: _listOf(json['items'], RaSandItem.fromJson),
        crafts: _listOf(json['crafts'], RaSandCraft.fromJson),
        tags: _names(json['tags']),
        foods: _listOf(json['foods'], RaSandFood.fromJson),
        foodMaterials:
            _listOf(json['foodMaterials'], RaSandFoodMaterial.fromJson),
        drinkPoints: _ints(json['drinkPoints']),
        drinkCost: _int(json['drinkCost']),
        drinkItemId: _text(json['drink']),
        maxFoodDays: _int(json['maxFoodDays']),
        failedFoodId: _text(json['failedFood']),
        alchemy: _listOf(json['alchemy'], RaSandAlchemy.fromJson),
        livestock: _listOf(json['livestock'], RaSandLivestock.fromJson),
        drops: _listOf(json['drops'], RaSandDrop.fromJson),
        nodes: _listOf(json['nodes'], RaSandDrop.fromJson),
        offers: _listOf(json['offers'], RaSandOffer.fromJson),
        techs: _listOf(json['techs'], RaSandTech.fromJson),
        techLines: _listOf(json['techLines'], RaSandTechLine.fromJson),
        techPoints: _int(json['techPoints']),
        meritTypes: _listOf(json['meritTypes'], RaSandNamed.fromJson),
        merits: _listOf(json['merits'], RaSandMerit.fromJson),
        races: RaSandRaces.fromJson(_mapOf(json['races'])),
        logistics: RaSandLogistics.fromJson(_mapOf(json['logistics'])),
      );

  @override
  Map<String, Object?> toJson() => {
        'items': [for (final entry in items) entry.toJson()],
        'crafts': [for (final entry in crafts) entry.toJson()],
        'tags': tags,
        'foods': [for (final entry in foods) entry.toJson()],
        'foodMaterials': [for (final entry in foodMaterials) entry.toJson()],
        'drinkPoints': drinkPoints,
        'drinkCost': drinkCost,
        'drink': drinkItemId,
        'maxFoodDays': maxFoodDays,
        'failedFood': failedFoodId,
        'alchemy': [for (final entry in alchemy) entry.toJson()],
        'livestock': [for (final entry in livestock) entry.toJson()],
        'drops': [for (final entry in drops) entry.toJson()],
        'nodes': [for (final entry in nodes) entry.toJson()],
        'offers': [for (final entry in offers) entry.toJson()],
        'techs': [for (final entry in techs) entry.toJson()],
        'techLines': [for (final entry in techLines) entry.toJson()],
        'techPoints': techPoints,
        'meritTypes': [for (final entry in meritTypes) entry.toJson()],
        'merits': [for (final entry in merits) entry.toJson()],
        'races': races.toJson(),
        'logistics': logistics.toJson(),
      };
}

final class RaSandItem {
  const RaSandItem({
    required this.id,
    required this.type,
    required this.name,
    this.usage = '',
    this.text = '',
    this.obtain = '',
    this.rarity = 0,
    this.inBattle = '',
  });

  final String id;
  final RaSandItemType type;
  final String name;

  /// What it does.
  final String usage;

  /// The story text.
  final String text;

  /// How the game says it is come by; may have several lines.
  final String obtain;

  /// 0 (none) to 5.
  final int rarity;

  /// The effect it has in battle as the game's rules word it, which can have
  /// numbers [usage] leaves out. Only some buildings, tactical items and
  /// keepsakes have one; the dishes have theirs in [RaSandVariant].
  final String inBattle;

  factory RaSandItem.fromJson(Map<String, Object?> json) => RaSandItem(
        id: json['id']! as String,
        type: RaSandItemType.values.byName(json['type']! as String),
        name: json['name']! as String,
        usage: _text(json['usage']),
        text: _text(json['text']),
        obtain: _text(json['obtain']),
        rarity: _int(json['rarity']),
        inBattle: _text(json['inBattle']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'type': type.name,
        'name': name,
        if (usage.isNotEmpty) 'usage': usage,
        if (text.isNotEmpty) 'text': text,
        if (obtain.isNotEmpty) 'obtain': obtain,
        if (rarity != 0) 'rarity': rarity,
        if (inBattle.isNotEmpty) 'inBattle': inBattle,
      };
}

enum RaSandCraftKind { base, combat, tactical }

/// How a building or a tactical item is made.
final class RaSandCraft {
  const RaSandCraft({
    required this.itemId,
    required this.kind,
    required this.group,
    required this.materials,
    this.upgrade = const [],
    this.unlock = '',
    this.output = 1,
    this.refund = 0,
    this.repairCost = 0,
    this.level = 0,
    this.trapId = '',
    this.tag = '',
    this.baseName = '',
    this.isHidden = false,
  });

  final String itemId;
  final RaSandCraftKind kind;

  /// Shared by the levels of one building.
  final String group;
  final List<RaSandCount> materials;

  /// What turning it into the next level takes; empty on the last.
  final List<RaSandCount> upgrade;

  /// The game's text of when it can be made.
  final String unlock;

  /// How many one craft gives.
  final int output;

  /// The percentage of the materials that taking it down returns.
  final int refund;

  /// In the season's gold.
  final int repairCost;

  /// From 0.
  final int level;

  /// The device it is in battle; its portrait is the item's picture.
  final String trapId;

  /// Key of [RaSandCatalogue.tags]; empty without one.
  final String tag;

  /// The name without the level; empty when it is the item's own.
  final String baseName;

  /// The workbench does not list it.
  final bool isHidden;

  factory RaSandCraft.fromJson(Map<String, Object?> json) => RaSandCraft(
        itemId: json['id']! as String,
        kind: RaSandCraftKind.values.byName(json['kind']! as String),
        group: json['group']! as String,
        materials: _counts(json['materials']),
        upgrade: _counts(json['upgrade']),
        unlock: _text(json['unlock']),
        output: _int(json['output'], 1),
        refund: _int(json['refund']),
        repairCost: _int(json['repair']),
        level: _int(json['level']),
        trapId: _text(json['trap']),
        tag: _text(json['tag']),
        baseName: _text(json['baseName']),
        isHidden: json['hidden'] == true,
      );

  Map<String, Object?> toJson() => {
        'id': itemId,
        'kind': kind.name,
        'group': group,
        'materials': [for (final entry in materials) entry.toJson()],
        if (upgrade.isNotEmpty)
          'upgrade': [for (final entry in upgrade) entry.toJson()],
        if (unlock.isNotEmpty) 'unlock': unlock,
        if (output != 1) 'output': output,
        if (refund != 0) 'refund': refund,
        if (repairCost != 0) 'repair': repairCost,
        if (level != 0) 'level': level,
        if (trapId.isNotEmpty) 'trap': trapId,
        if (tag.isNotEmpty) 'tag': tag,
        if (baseName.isNotEmpty) 'baseName': baseName,
        if (isHidden) 'hidden': true,
      };
}

/// What seasoning turns a dish into; [plain] without any.
enum RaSandVariantKind { plain, alpha, beta, gamma }

final class RaSandVariant {
  const RaSandVariant({
    required this.kind,
    required this.name,
    required this.usage,
    this.inBattle = '',
  });

  final RaSandVariantKind kind;
  final String name;
  final String usage;

  /// [RaSandItem.inBattle] of the plain dish and of the one improved with β.
  /// That the latter is `<dish>_x` is read from the ids.
  final String inBattle;

  factory RaSandVariant.fromJson(Map<String, Object?> json) => RaSandVariant(
        kind: RaSandVariantKind.values.byName(json['kind']! as String),
        name: _text(json['name']),
        usage: _text(json['usage']),
        inBattle: _text(json['inBattle']),
      );

  Map<String, Object?> toJson() => {
        'kind': kind.name,
        'name': name,
        'usage': usage,
        if (inBattle.isNotEmpty) 'inBattle': inBattle,
      };
}

/// What a dish is good for, as the table marks it.
enum RaSandFoodTrait { attack, survive, cost, cooldown, skillPoint, special }

final class RaSandFood {
  const RaSandFood({
    required this.itemId,
    required this.traits,
    required this.recipes,
    required this.variants,
    required this.days,
  });

  final String itemId;
  final List<RaSandFoodTrait> traits;

  /// The combinations of three ingredients that give it, each in the
  /// table's order.
  final List<List<String>> recipes;
  final List<RaSandVariant> variants;

  /// How long it lasts; null for one that does not run out.
  final int? days;

  factory RaSandFood.fromJson(Map<String, Object?> json) => RaSandFood(
        itemId: json['id']! as String,
        traits: [
          for (final trait in _strings(json['traits']))
            RaSandFoodTrait.values.byName(trait),
        ],
        recipes: [
          for (final recipe in json['recipes'] as List? ?? const [])
            _strings(recipe),
        ],
        variants: _listOf(json['variants'], RaSandVariant.fromJson),
        days: (json['days'] as num?)?.toInt(),
      );

  Map<String, Object?> toJson() => {
        'id': itemId,
        'traits': [for (final trait in traits) trait.name],
        if (recipes.isNotEmpty) 'recipes': recipes,
        'variants': [for (final variant in variants) variant.toJson()],
        if (days != null) 'days': days,
      };
}

/// What cooking with an item does: a main ingredient decides the dish, any
/// other seasons it.
final class RaSandFoodMaterial {
  const RaSandFoodMaterial({
    required this.itemId,
    required this.isMain,
    this.trait,
    this.variant = RaSandVariantKind.plain,
    this.bonusDays = 0,
    this.effect = '',
  });

  final String itemId;
  final bool isMain;
  final RaSandFoodTrait? trait;

  /// The variant a dish becomes with it.
  final RaSandVariantKind variant;
  final int bonusDays;

  /// What it adds to the dish, in the game's words.
  final String effect;

  factory RaSandFoodMaterial.fromJson(Map<String, Object?> json) =>
      RaSandFoodMaterial(
        itemId: json['id']! as String,
        isMain: json['main'] == true,
        trait: json['trait'] == null
            ? null
            : RaSandFoodTrait.values.byName(json['trait']! as String),
        variant: json['variant'] == null
            ? RaSandVariantKind.plain
            : RaSandVariantKind.values.byName(json['variant']! as String),
        bonusDays: _int(json['bonusDays']),
        effect: _text(json['effect']),
      );

  Map<String, Object?> toJson() => {
        'id': itemId,
        if (isMain) 'main': true,
        if (trait != null) 'trait': trait!.name,
        if (variant != RaSandVariantKind.plain) 'variant': variant.name,
        if (bonusDays != 0) 'bonusDays': bonusDays,
        if (effect.isNotEmpty) 'effect': effect,
      };
}

/// A recipe of the smelter.
final class RaSandAlchemy {
  const RaSandAlchemy({
    required this.itemId,
    required this.materials,
    required this.ratio,
    this.unlock = '',
  });

  /// What it makes.
  final String itemId;
  final List<RaSandCount> materials;

  /// The table's `onceAlchemyRatio`: how many one run makes.
  final int ratio;
  final String unlock;

  factory RaSandAlchemy.fromJson(Map<String, Object?> json) => RaSandAlchemy(
        itemId: json['id']! as String,
        materials: _counts(json['materials']),
        ratio: _int(json['ratio']),
        unlock: _text(json['unlock']),
      );

  Map<String, Object?> toJson() => {
        'id': itemId,
        'materials': [for (final entry in materials) entry.toJson()],
        'ratio': ratio,
        if (unlock.isNotEmpty) 'unlock': unlock,
      };
}

/// A wild animal that can be caught. The table names only the tame form that
/// is kept; which wild one it was is read from the ids.
final class RaSandLivestock {
  const RaSandLivestock({
    required this.enemyId,
    required this.itemId,
    this.rareItemId = '',
    this.fenceId = '',
  });

  /// The wild animal, as it stands on the maps.
  final String enemyId;

  /// The animal it becomes.
  final String itemId;

  /// The rare version of that animal; empty when there is none.
  final String rareItemId;

  /// The device it is kept in.
  final String fenceId;

  factory RaSandLivestock.fromJson(Map<String, Object?> json) =>
      RaSandLivestock(
        enemyId: json['enemy']! as String,
        itemId: json['id']! as String,
        rareItemId: _text(json['rare']),
        fenceId: _text(json['fence']),
      );

  Map<String, Object?> toJson() => {
        'enemy': enemyId,
        'id': itemId,
        if (rareItemId.isNotEmpty) 'rare': rareItemId,
        if (fenceId.isNotEmpty) 'fence': fenceId,
      };
}

/// What an enemy or a resource node gives.
final class RaSandDrop {
  const RaSandDrop({
    required this.sourceId,
    required this.itemId,
    required this.count,
  });

  /// An enemy or a device.
  final String sourceId;
  final String itemId;
  final int count;

  factory RaSandDrop.fromJson(Map<String, Object?> json) => RaSandDrop(
        sourceId: json['from']! as String,
        itemId: json['id']! as String,
        count: _int(json['count'], 1),
      );

  Map<String, Object?> toJson() => {
        'from': sourceId,
        'id': itemId,
        if (count != 1) 'count': count,
      };
}

/// Something the shop may sell. The table lists every stock the shop can
/// come up with; equal ones are one offer here.
final class RaSandOffer {
  const RaSandOffer({
    required this.itemId,
    required this.count,
    required this.coinId,
    required this.price,
  });

  final String itemId;
  final int count;

  /// The item it is paid with.
  final String coinId;
  final int price;

  factory RaSandOffer.fromJson(Map<String, Object?> json) => RaSandOffer(
        itemId: json['id']! as String,
        count: _int(json['count'], 1),
        coinId: json['coin']! as String,
        price: _int(json['price']),
      );

  Map<String, Object?> toJson() => {
        'id': itemId,
        if (count != 1) 'count': count,
        'coin': coinId,
        'price': price,
      };
}

/// The pages of the tech tree; their names are the app's.
enum RaSandTechBranch { survive, collect, shop, battle, dungeon }

final class RaSandTech {
  const RaSandTech({
    required this.id,
    required this.branch,
    required this.x,
    required this.y,
    required this.name,
    required this.effect,
    this.cost = 0,
    this.baseLevel = 0,
    this.previous = '',
  });

  final String id;
  final RaSandTechBranch branch;

  /// The place on the page's grid, both from 1, rows downwards.
  final int x;
  final int y;
  final String name;
  final String effect;
  final int cost;

  /// The level the base must have; 0 when it does not matter.
  final int baseLevel;

  /// The node before it; empty on the first of a line.
  final String previous;

  factory RaSandTech.fromJson(Map<String, Object?> json) => RaSandTech(
        id: json['id']! as String,
        branch: RaSandTechBranch.values.byName(json['branch']! as String),
        x: _int(json['x']),
        y: _int(json['y']),
        name: json['name']! as String,
        effect: _text(json['effect']),
        cost: _int(json['cost']),
        baseLevel: _int(json['baseLevel']),
        previous: _text(json['previous']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'branch': branch.name,
        'x': x,
        'y': y,
        'name': name,
        'effect': effect,
        'cost': cost,
        if (baseLevel != 0) 'baseLevel': baseLevel,
        if (previous.isNotEmpty) 'previous': previous,
      };
}

/// A piece of a line between nodes of one page.
final class RaSandTechLine {
  const RaSandTechLine({
    required this.branch,
    required this.fromX,
    required this.fromY,
    required this.toX,
    required this.toY,
    this.baseLevel = 0,
  });

  final RaSandTechBranch branch;
  final int fromX;
  final int fromY;
  final int toX;
  final int toY;

  /// The base level written on it; 0 for none.
  final int baseLevel;

  factory RaSandTechLine.fromJson(Map<String, Object?> json) {
    final axis = json['axis']! as List;
    return RaSandTechLine(
      branch: RaSandTechBranch.values.byName(json['branch']! as String),
      fromX: _int(axis[0]),
      fromY: _int(axis[1]),
      toX: _int(axis[2]),
      toY: _int(axis[3]),
      baseLevel: _int(json['baseLevel']),
    );
  }

  Map<String, Object?> toJson() => {
        'branch': branch.name,
        'axis': [fromX, fromY, toX, toY],
        if (baseLevel != 0) 'baseLevel': baseLevel,
      };
}

final class RaSandMerit {
  const RaSandMerit({
    required this.id,
    required this.name,
    required this.text,
    required this.rank,
    required this.types,
  });

  final String id;
  final String name;

  /// What has to be done.
  final String text;

  /// 1 to 3, the first the rarest.
  final int rank;

  /// [RaSandCatalogue.meritTypes] it is in.
  final List<String> types;

  factory RaSandMerit.fromJson(Map<String, Object?> json) => RaSandMerit(
        id: json['id']! as String,
        name: json['name']! as String,
        text: _text(json['text']),
        rank: _int(json['rank']),
        types: _strings(json['types']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'text': text,
        'rank': rank,
        'types': types,
      };
}

/// Something the table gives a name and, often, a text.
final class RaSandNamed {
  const RaSandNamed({required this.id, required this.name, this.text = ''});

  final String id;
  final String name;
  final String text;

  factory RaSandNamed.fromJson(Map<String, Object?> json) => RaSandNamed(
        id: json['id']! as String,
        name: _text(json['name']),
        text: _text(json['text']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        if (text.isNotEmpty) 'text': text,
      };
}

// ---------------------------------------------------------------------------
// regions

/// The sites that can be entered and the raids that come from them.
final class RaSandRegions extends RaSandPart {
  RaSandRegions({
    required this.sites,
    this.zones = const [],
    this.upgrades = const [],
    this.raids = const [],
    this.bosses = const [],
    this.zoneEffects = const [],
    this.challenges = const [],
    this.challengeText = '',
    this.challengeCoins,
  });

  final List<RaSandSite> sites;

  /// The named areas of the map. The table does not say which site is where.
  final List<RaSandNamed> zones;

  /// What a cleared site can be turned into.
  final List<RaSandSiteUpgrade> upgrades;
  final List<RaSandRaidType> raids;

  /// What the strongest enemies are shown to leave.
  final List<RaSandBossReward> bosses;

  /// What lies over a whole zone until it is lifted.
  final List<RaSandZoneEffect> zoneEffects;

  /// The monthly challenges, in the game's order.
  final List<RaSandChallenge> challenges;

  /// How the game explains them.
  final String challengeText;

  /// The season's points for a challenge (the table's `monthlyCoin`): an
  /// item of the game.
  final RaSandCount? challengeCoins;

  late final Map<String, RaSandSite> _sites = {
    for (final site in sites) site.id: site,
  };

  @override
  RaSandShard get shard => RaSandShard.regions;

  RaSandSite? site(String id) => _sites[id];

  factory RaSandRegions.fromJson(Map<String, Object?> json) => RaSandRegions(
        sites: _listOf(json['sites'], RaSandSite.fromJson),
        zones: _listOf(json['zones'], RaSandNamed.fromJson),
        upgrades: _listOf(json['upgrades'], RaSandSiteUpgrade.fromJson),
        raids: _listOf(json['raids'], RaSandRaidType.fromJson),
        bosses: _listOf(json['bosses'], RaSandBossReward.fromJson),
        zoneEffects: _listOf(json['zoneEffects'], RaSandZoneEffect.fromJson),
        challenges: _listOf(json['challenges'], RaSandChallenge.fromJson),
        challengeText: _text(json['challengeText']),
        challengeCoins: json['challengeCoins'] == null
            ? null
            : RaSandCount.fromJson(json['challengeCoins']),
      );

  @override
  Map<String, Object?> toJson() => {
        'sites': [for (final entry in sites) entry.toJson()],
        'zones': [for (final entry in zones) entry.toJson()],
        'upgrades': [for (final entry in upgrades) entry.toJson()],
        'raids': [for (final entry in raids) entry.toJson()],
        'bosses': [for (final entry in bosses) entry.toJson()],
        'zoneEffects': [for (final entry in zoneEffects) entry.toJson()],
        'challenges': [for (final entry in challenges) entry.toJson()],
        if (challengeText.isNotEmpty) 'challengeText': challengeText,
        if (challengeCoins != null) 'challengeCoins': challengeCoins!.toJson(),
      };
}

final class RaSandSite {
  const RaSandSite({
    required this.id,
    required this.levelId,
    required this.name,
    this.text = '',
    this.cost = 0,
    this.raidCost = 0,
    this.rewards = const [],
    this.chances = const [],
    this.isTraining = false,
  });

  final String id;

  /// The level file as the table writes it.
  final String levelId;
  final String name;
  final String text;

  /// Decisions one visit takes, and one while a raid is on the site.
  final int cost;
  final int raidCost;

  /// Items the game names on the site.
  final List<String> rewards;

  /// Items that may turn up besides them.
  final List<String> chances;

  /// The version of a site the tutorial plays.
  final bool isTraining;

  factory RaSandSite.fromJson(Map<String, Object?> json) => RaSandSite(
        id: json['id']! as String,
        levelId: json['level']! as String,
        name: json['name']! as String,
        text: _text(json['text']),
        cost: _int(json['cost']),
        raidCost: _int(json['raidCost']),
        rewards: _strings(json['rewards']),
        chances: _strings(json['chances']),
        isTraining: json['training'] == true,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'level': levelId,
        'name': name,
        if (text.isNotEmpty) 'text': text,
        if (cost != 0) 'cost': cost,
        if (raidCost != 0) 'raidCost': raidCost,
        if (rewards.isNotEmpty) 'rewards': rewards,
        if (chances.isNotEmpty) 'chances': chances,
        if (isTraining) 'training': true,
      };
}

final class RaSandSiteUpgrade {
  const RaSandSiteUpgrade({
    required this.name,
    required this.effect,
    required this.condition,
    this.inBattle = '',
  });

  final String name;
  final String effect;
  final String condition;

  /// See [RaSandItem.inBattle].
  final String inBattle;

  factory RaSandSiteUpgrade.fromJson(Map<String, Object?> json) =>
      RaSandSiteUpgrade(
        name: json['name']! as String,
        effect: _text(json['effect']),
        condition: _text(json['condition']),
        inBattle: _text(json['inBattle']),
      );

  Map<String, Object?> toJson() => {
        'name': name,
        'effect': effect,
        'condition': condition,
        if (inBattle.isNotEmpty) 'inBattle': inBattle,
      };
}

/// An effect of a zone; that it is this one's is read from the ids.
final class RaSandZoneEffect {
  const RaSandZoneEffect({
    required this.name,
    required this.effect,
    this.zoneName = '',
    this.text = '',
  });

  final String name;
  final String effect;

  /// Empty when no zone has a fitting id.
  final String zoneName;
  final String text;

  factory RaSandZoneEffect.fromJson(Map<String, Object?> json) =>
      RaSandZoneEffect(
        name: json['name']! as String,
        effect: _text(json['effect']),
        zoneName: _text(json['zone']),
        text: _text(json['text']),
      );

  Map<String, Object?> toJson() => {
        'name': name,
        'effect': effect,
        if (zoneName.isNotEmpty) 'zone': zoneName,
        if (text.isNotEmpty) 'text': text,
      };
}

/// A monthly challenge: one raid in one weather, with rules of its own.
final class RaSandChallenge {
  const RaSandChallenge({
    required this.id,
    required this.name,
    required this.raidId,
    this.text = '',
    this.condition = '',
    this.inBattle = '',
    this.weatherId = '',
    this.placeId = '',
    this.start = 0,
    this.end = 0,
    this.rewards = const [],
  });

  final String id;
  final String name;

  /// The [RaSandRaid] that comes.
  final String raidId;
  final String text;

  /// Its rules, a line each.
  final String condition;

  /// The same rules as the battle has them; see [RaSandItem.inBattle].
  final String inBattle;

  /// A [RaSandWeather].
  final String weatherId;

  /// The point of the map it is fought at, which has no name in the table.
  final String placeId;

  /// In seconds since 1970; [end] is its last second.
  final int start;
  final int end;

  /// Items of the game, not of the season.
  final List<RaSandCount> rewards;

  factory RaSandChallenge.fromJson(Map<String, Object?> json) =>
      RaSandChallenge(
        id: json['id']! as String,
        name: _text(json['name']),
        raidId: _text(json['raid']),
        text: _text(json['text']),
        condition: _text(json['condition']),
        inBattle: _text(json['inBattle']),
        weatherId: _text(json['weather']),
        placeId: _text(json['place']),
        start: _int(json['start']),
        end: _int(json['end']),
        rewards: _counts(json['rewards']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'raid': raidId,
        if (text.isNotEmpty) 'text': text,
        if (condition.isNotEmpty) 'condition': condition,
        if (inBattle.isNotEmpty) 'inBattle': inBattle,
        if (weatherId.isNotEmpty) 'weather': weatherId,
        if (placeId.isNotEmpty) 'place': placeId,
        'start': start,
        'end': end,
        'rewards': [for (final entry in rewards) entry.toJson()],
      };
}

/// The raids of one kind.
final class RaSandRaidType {
  const RaSandRaidType({
    required this.id,
    required this.name,
    required this.groups,
  });

  /// `NORMAL`, `BANDIT`, ...
  final String id;

  /// The game's name; two kinds share the one for special raids.
  final String name;
  final List<RaSandRaid> groups;

  factory RaSandRaidType.fromJson(Map<String, Object?> json) => RaSandRaidType(
        id: json['id']! as String,
        name: _text(json['name']),
        groups: _listOf(json['groups'], RaSandRaid.fromJson),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'groups': [for (final group in groups) group.toJson()],
      };
}

/// One raid the game can send.
final class RaSandRaid {
  const RaSandRaid({
    required this.id,
    required this.enemies,
    this.name = '',
    this.rewards = const [],
  });

  final String id;

  /// The name of a monthly raid; the table names no other.
  final String name;

  /// Enemy id to how many come, in the order they first appear.
  final Map<String, int> enemies;
  final List<String> rewards;

  int get total => enemies.values.fold(0, (sum, count) => sum + count);

  factory RaSandRaid.fromJson(Map<String, Object?> json) => RaSandRaid(
        id: json['id']! as String,
        name: _text(json['name']),
        enemies: _ints(json['enemies']),
        rewards: _strings(json['rewards']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        if (name.isNotEmpty) 'name': name,
        'enemies': enemies,
        if (rewards.isNotEmpty) 'rewards': rewards,
      };
}

final class RaSandBossReward {
  const RaSandBossReward({required this.unitId, required this.rewards});

  /// An enemy, or a device (the enemy tower).
  final String unitId;
  final List<String> rewards;

  factory RaSandBossReward.fromJson(Map<String, Object?> json) =>
      RaSandBossReward(
        unitId: json['id']! as String,
        rewards: _strings(json['rewards']),
      );

  Map<String, Object?> toJson() => {'id': unitId, 'rewards': rewards};
}

// ---------------------------------------------------------------------------
// races and logistics, in the shard of the items

/// The races of the caught originium slugs.
final class RaSandRaces {
  const RaSandRaces({
    this.attributes = const [],
    this.racers = const [],
    this.bornName = '',
    this.learnedName = '',
    this.traits = const [],
    this.items = const [],
    this.medals = const [],
  });

  /// The game's names of the values of a racer with the most any has.
  final List<(String, int)> attributes;

  /// In the game's order.
  final List<RaSandRacer> racers;

  /// The game's names of the two kinds of [traits].
  final String bornName;
  final String learnedName;

  /// The table does not say which racer can have which.
  final List<RaSandRaceTrait> traits;
  final List<RaSandRaceItem> items;
  final List<RaSandMedal> medals;

  RaSandRacer? racerOfItem(String itemId) =>
      racers.where((racer) => racer.itemId == itemId).firstOrNull;

  /// The racer that is the enemy [enemyId] on the track.
  RaSandRacer? racerOfRunner(String enemyId) =>
      racers.where((racer) => racer.id == enemyId).firstOrNull;

  /// The racer the wild enemy [enemyId] becomes.
  RaSandRacer? racerOfWild(String enemyId) =>
      racers.where((racer) => racer.wildId == enemyId).firstOrNull;

  factory RaSandRaces.fromJson(Map<String, Object?> json) => RaSandRaces(
        attributes: [
          for (final pair in json['attributes'] as List? ?? const [])
            ((pair as List)[0] as String, _int(pair[1])),
        ],
        racers: _listOf(json['racers'], RaSandRacer.fromJson),
        bornName: _text(json['born']),
        learnedName: _text(json['learned']),
        traits: _listOf(json['traits'], RaSandRaceTrait.fromJson),
        items: _listOf(json['items'], RaSandRaceItem.fromJson),
        medals: _listOf(json['medals'], RaSandMedal.fromJson),
      );

  Map<String, Object?> toJson() => {
        'attributes': [
          for (final (name, most) in attributes) [name, most],
        ],
        'racers': [for (final entry in racers) entry.toJson()],
        'born': bornName,
        'learned': learnedName,
        'traits': [for (final entry in traits) entry.toJson()],
        'items': [for (final entry in items) entry.toJson()],
        'medals': [for (final entry in medals) entry.toJson()],
      };
}

final class RaSandRacer {
  const RaSandRacer({
    required this.id,
    required this.name,
    required this.itemId,
    required this.values,
    this.wildId = '',
  });

  /// The enemy it is on the track.
  final String id;
  final String name;

  /// What it is in the bag.
  final String itemId;

  /// The enemy it is before it is caught; empty when the table has none.
  final String wildId;

  /// The most it can have of each of [RaSandRaces.attributes].
  final List<int> values;

  factory RaSandRacer.fromJson(Map<String, Object?> json) => RaSandRacer(
        id: json['id']! as String,
        name: _text(json['name']),
        itemId: _text(json['item']),
        wildId: _text(json['wild']),
        values: [
          for (final value in json['values'] as List? ?? const []) _int(value),
        ],
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'item': itemId,
        if (wildId.isNotEmpty) 'wild': wildId,
        'values': values,
      };
}

final class RaSandRaceTrait {
  const RaSandRaceTrait({required this.text, required this.isBorn});

  final String text;

  /// It has it from the start, else it learns it.
  final bool isBorn;

  factory RaSandRaceTrait.fromJson(Map<String, Object?> json) =>
      RaSandRaceTrait(
        text: _text(json['text']),
        isBorn: json['born'] == true,
      );

  Map<String, Object?> toJson() => {'text': text, if (isBorn) 'born': true};
}

/// What a racer picks up on the track.
final class RaSandRaceItem {
  const RaSandRaceItem({required this.name, this.text = '', this.seconds = 0});

  final String name;

  /// What the sites with a race say of it.
  final String text;

  /// How long it works.
  final num seconds;

  factory RaSandRaceItem.fromJson(Map<String, Object?> json) => RaSandRaceItem(
        name: _text(json['name']),
        text: _text(json['text']),
        seconds: json['seconds'] as num? ?? 0,
      );

  Map<String, Object?> toJson() => {
        'name': name,
        if (text.isNotEmpty) 'text': text,
        if (seconds != 0) 'seconds': seconds,
      };
}

/// What winning a race gives.
final class RaSandMedal {
  const RaSandMedal({required this.name, this.text = '', this.siteId = ''});

  final String name;
  final String text;

  /// The site of the race: the one whose name [text] has. Empty when none
  /// is.
  final String siteId;

  factory RaSandMedal.fromJson(Map<String, Object?> json) => RaSandMedal(
        name: _text(json['name']),
        text: _text(json['text']),
        siteId: _text(json['site']),
      );

  Map<String, Object?> toJson() => {
        'name': name,
        if (text.isNotEmpty) 'text': text,
        if (siteId.isNotEmpty) 'site': siteId,
      };
}

/// What operators at the base do for every battle.
final class RaSandLogistics {
  const RaSandLogistics({
    this.baseLevel = 0,
    this.places = 0,
    this.drinks = 0,
    this.effects = const [],
    this.ranks = const [],
  });

  /// The level of the base that opens it.
  final int baseLevel;

  /// The table's `logisticsPosLimit`.
  final int places;

  /// The drinks a supply takes.
  final int drinks;

  /// One per class, in the game's order.
  final List<RaSandLogisticsEffect> effects;
  final List<RaSandLogisticsRank> ranks;

  factory RaSandLogistics.fromJson(Map<String, Object?> json) =>
      RaSandLogistics(
        baseLevel: _int(json['baseLevel']),
        places: _int(json['places']),
        drinks: _int(json['drinks']),
        effects: _listOf(json['effects'], RaSandLogisticsEffect.fromJson),
        ranks: _listOf(json['ranks'], RaSandLogisticsRank.fromJson),
      );

  Map<String, Object?> toJson() => {
        'baseLevel': baseLevel,
        'places': places,
        'drinks': drinks,
        'effects': [for (final entry in effects) entry.toJson()],
        'ranks': [for (final entry in ranks) entry.toJson()],
      };
}

final class RaSandLogisticsEffect {
  const RaSandLogisticsEffect({
    required this.profession,
    required this.text,
    required this.values,
    this.inBattle = const [],
  });

  /// `WARRIOR`, ...
  final String profession;

  /// With `{0}` where a level's value goes.
  final String text;

  /// The value of each level from 1.
  final List<String> values;

  /// [RaSandItem.inBattle] of each level. Which one is a level's is read
  /// from the ids.
  final List<String> inBattle;

  /// [text] at [level], from 1.
  String textAt(int level) => text.replaceAll('{0}', values[level - 1]);

  factory RaSandLogisticsEffect.fromJson(Map<String, Object?> json) =>
      RaSandLogisticsEffect(
        profession: _text(json['profession']),
        text: _text(json['text']),
        values: _strings(json['values']),
        inBattle: _strings(json['inBattle']),
      );

  Map<String, Object?> toJson() => {
        'profession': profession,
        'text': text,
        'values': values,
        if (inBattle.isNotEmpty) 'inBattle': inBattle,
      };
}

/// The number the table gives an operator for the logistics (its
/// `charUpperLimit`); it does not say what it is for.
final class RaSandLogisticsRank {
  const RaSandLogisticsRank({
    required this.stars,
    required this.elite,
    required this.maxLevel,
    required this.value,
  });

  /// 1 to 6.
  final int stars;
  final int elite;

  /// Up to this level, from the one after the rank before it.
  final int maxLevel;
  final int value;

  factory RaSandLogisticsRank.fromJson(Map<String, Object?> json) =>
      RaSandLogisticsRank(
        stars: _int(json['stars']),
        elite: _int(json['elite']),
        maxLevel: _int(json['maxLevel']),
        value: _int(json['value']),
      );

  Map<String, Object?> toJson() => {
        'stars': stars,
        'elite': elite,
        'maxLevel': maxLevel,
        'value': value,
      };
}

// ---------------------------------------------------------------------------
// events

/// Weather, seasons and encounters.
final class RaSandEvents extends RaSandPart {
  RaSandEvents({
    required this.encounters,
    this.weathers = const [],
    this.seasons = const [],
    this.firstSeasonDays = 0,
    this.cycle = const [],
    this.effects = const [],
  });

  final List<RaSandEncounter> encounters;
  final List<RaSandWeather> weathers;
  final List<RaSandSeason> seasons;

  /// How long the season a run starts in lasts.
  final int firstSeasonDays;

  /// What comes after it, over and over.
  final List<RaSandSeasonSpan> cycle;

  /// What an encounter may leave behind for some days.
  final List<RaSandLastingEffect> effects;

  late final Map<String, RaSandEncounter> _encounters = {
    for (final encounter in encounters) encounter.id: encounter,
  };

  @override
  RaSandShard get shard => RaSandShard.events;

  RaSandEncounter? encounter(String id) => _encounters[id];

  factory RaSandEvents.fromJson(Map<String, Object?> json) => RaSandEvents(
        encounters: _listOf(json['encounters'], RaSandEncounter.fromJson),
        weathers: _listOf(json['weathers'], RaSandWeather.fromJson),
        seasons: _listOf(json['seasons'], RaSandSeason.fromJson),
        firstSeasonDays: _int(json['firstSeasonDays']),
        cycle: _listOf(json['cycle'], RaSandSeasonSpan.fromJson),
        effects: _listOf(json['effects'], RaSandLastingEffect.fromJson),
      );

  @override
  Map<String, Object?> toJson() => {
        'encounters': [for (final entry in encounters) entry.toJson()],
        'weathers': [for (final entry in weathers) entry.toJson()],
        'seasons': [for (final entry in seasons) entry.toJson()],
        'firstSeasonDays': firstSeasonDays,
        'cycle': [for (final entry in cycle) entry.toJson()],
        'effects': [for (final entry in effects) entry.toJson()],
      };
}

final class RaSandWeather {
  const RaSandWeather({
    required this.id,
    required this.name,
    required this.typeId,
    required this.typeName,
    required this.level,
    required this.effect,
    this.text = '',
    this.inBattle = '',
  });

  final String id;
  final String name;

  /// `RAINSTORM`, ...; weathers of one type differ in [level].
  final String typeId;
  final String typeName;
  final int level;
  final String effect;
  final String text;

  /// See [RaSandItem.inBattle]; starts with the name.
  final String inBattle;

  factory RaSandWeather.fromJson(Map<String, Object?> json) => RaSandWeather(
        id: json['id']! as String,
        name: json['name']! as String,
        typeId: _text(json['type']),
        typeName: _text(json['typeName']),
        level: _int(json['level']),
        effect: _text(json['effect']),
        text: _text(json['text']),
        inBattle: _text(json['inBattle']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'type': typeId,
        'typeName': typeName,
        'level': level,
        'effect': effect,
        if (text.isNotEmpty) 'text': text,
        if (inBattle.isNotEmpty) 'inBattle': inBattle,
      };
}

final class RaSandSeason {
  const RaSandSeason({
    required this.id,
    required this.name,
    required this.effect,
    this.text = '',
    this.color,
  });

  /// `NONE`, `DRY`, `RAINY`, `CHALLENGE`.
  final String id;
  final String name;
  final String effect;
  final String text;

  /// The game's colour of it, 0xRRGGBB.
  final int? color;

  factory RaSandSeason.fromJson(Map<String, Object?> json) => RaSandSeason(
        id: json['id']! as String,
        name: json['name']! as String,
        effect: _text(json['effect']),
        text: _text(json['text']),
        color: (json['color'] as num?)?.toInt(),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'effect': effect,
        if (text.isNotEmpty) 'text': text,
        if (color != null) 'color': color,
      };
}

final class RaSandSeasonSpan {
  const RaSandSeasonSpan({required this.seasonId, required this.days});

  final String seasonId;
  final int days;

  factory RaSandSeasonSpan.fromJson(Map<String, Object?> json) =>
      RaSandSeasonSpan(
        seasonId: json['id']! as String,
        days: _int(json['days']),
      );

  Map<String, Object?> toJson() => {'id': seasonId, 'days': days};
}

final class RaSandLastingEffect {
  const RaSandLastingEffect({
    required this.text,
    required this.days,
    this.inBattle = '',
  });

  final String text;
  final int days;

  /// See [RaSandItem.inBattle].
  final String inBattle;

  factory RaSandLastingEffect.fromJson(Map<String, Object?> json) =>
      RaSandLastingEffect(
        text: json['text']! as String,
        days: _int(json['days']),
        inBattle: _text(json['inBattle']),
      );

  Map<String, Object?> toJson() => {
        'text': text,
        'days': days,
        if (inBattle.isNotEmpty) 'inBattle': inBattle,
      };
}

/// The table's kinds: encounters and dispatches, each also as a step of a
/// quest.
enum RaSandEncounterKind { event, mission, questEvent, questMission }

/// An encounter with all its scenes.
final class RaSandEncounter {
  const RaSandEncounter({
    required this.id,
    required this.kind,
    required this.scenes,
    this.typeName = '',
  });

  final String id;
  final RaSandEncounterKind kind;

  /// The game's name of the kind.
  final String typeName;

  /// The first is the one it opens with.
  final List<RaSandScene> scenes;

  /// The heading of its first scene.
  String get title => scenes.first.title;

  bool get isQuest =>
      kind == RaSandEncounterKind.questEvent ||
      kind == RaSandEncounterKind.questMission;

  /// Whether operators can be sent out from it.
  bool get hasDispatch => scenes.any(
        (scene) => scene.choices.any((choice) => choice.dispatch != null),
      );

  RaSandScene? scene(String id) {
    for (final scene in scenes) {
      if (scene.id == id) {
        return scene;
      }
    }
    return null;
  }

  factory RaSandEncounter.fromJson(Map<String, Object?> json) =>
      RaSandEncounter(
        id: json['id']! as String,
        kind: RaSandEncounterKind.values.byName(json['kind']! as String),
        typeName: _text(json['typeName']),
        scenes: _listOf(json['scenes'], RaSandScene.fromJson),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'kind': kind.name,
        if (typeName.isNotEmpty) 'typeName': typeName,
        'scenes': [for (final scene in scenes) scene.toJson()],
      };
}

final class RaSandScene {
  const RaSandScene({
    required this.id,
    required this.title,
    required this.text,
    required this.choices,
  });

  final String id;
  final String title;
  final String text;
  final List<RaSandChoice> choices;

  factory RaSandScene.fromJson(Map<String, Object?> json) => RaSandScene(
        id: json['id']! as String,
        title: _text(json['title']),
        text: _text(json['text']),
        choices: _listOf(json['choices'], RaSandChoice.fromJson),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'text': text,
        if (choices.isNotEmpty)
          'choices': [for (final choice in choices) choice.toJson()],
      };
}

final class RaSandChoice {
  const RaSandChoice({
    required this.id,
    required this.title,
    this.text = '',
    this.cost = 0,
    this.leaves = false,
    this.nextScene = '',
    this.dispatch,
  });

  final String id;
  final String title;
  final String text;

  /// Decisions it takes.
  final int cost;

  /// It ends the encounter.
  final bool leaves;

  /// The scene that follows. The table does not link them: this one has the
  /// id that fits the choice's. Empty when none does.
  final String nextScene;

  /// The operators it sends out.
  final RaSandDispatch? dispatch;

  factory RaSandChoice.fromJson(Map<String, Object?> json) => RaSandChoice(
        id: json['id']! as String,
        title: _text(json['title']),
        text: _text(json['text']),
        cost: _int(json['cost']),
        leaves: json['leaves'] == true,
        nextScene: _text(json['next']),
        dispatch: switch (json['dispatch']) {
          final Map<Object?, Object?> value =>
            RaSandDispatch.fromJson(value.cast()),
          _ => null,
        },
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        if (text.isNotEmpty) 'text': text,
        if (cost != 0) 'cost': cost,
        if (leaves) 'leaves': true,
        if (nextScene.isNotEmpty) 'next': nextScene,
        if (dispatch != null) 'dispatch': dispatch!.toJson(),
      };
}

/// What sending operators out takes.
final class RaSandDispatch {
  const RaSandDispatch({
    required this.text,
    required this.effect,
    required this.operators,
    required this.elite,
    required this.days,
    this.drinks = 0,
    this.cost = 0,
    this.professions = const [],
  });

  /// The conditions as one sentence of the game.
  final String text;

  /// What it may bring.
  final String effect;
  final int operators;

  /// The promotion they need.
  final int elite;
  final int days;
  final int drinks;

  /// Decisions it takes.
  final int cost;

  /// The table's profession ids (`WARRIOR`); empty when any will do.
  final List<String> professions;

  factory RaSandDispatch.fromJson(Map<String, Object?> json) => RaSandDispatch(
        text: _text(json['text']),
        effect: _text(json['effect']),
        operators: _int(json['operators']),
        elite: _int(json['elite']),
        days: _int(json['days']),
        drinks: _int(json['drinks']),
        cost: _int(json['cost']),
        professions: _strings(json['professions']),
      );

  Map<String, Object?> toJson() => {
        'text': text,
        'effect': effect,
        'operators': operators,
        'elite': elite,
        'days': days,
        if (drinks != 0) 'drinks': drinks,
        if (cost != 0) 'cost': cost,
        if (professions.isNotEmpty) 'professions': professions,
      };
}

// ---------------------------------------------------------------------------
// rift

/// The rifts ("strange territories").
final class RaSandRift extends RaSandPart {
  RaSandRift({
    required this.goals,
    this.sideGoals = const [],
    this.ladders = const [],
    this.fixed = const [],
    this.fixedName = '',
    this.terrains = const [],
    this.climates = const [],
    this.factions = const [],
    this.effects = const [],
    this.teams = const [],
    this.teamText = '',
  });

  final List<RaSandGoal> goals;
  final List<RaSandNamed> sideGoals;

  /// The kinds of rift that have difficulties.
  final List<RaSandLadder> ladders;

  /// The rifts that are always the same, and what the game calls them.
  final List<RaSandFixedRift> fixed;
  final String fixedName;

  final List<RaSandNamed> terrains;
  final List<RaSandNamed> climates;
  final List<RaSandFaction> factions;
  final List<RaSandNamed> effects;
  final List<RaSandTeam> teams;
  final String teamText;

  @override
  RaSandShard get shard => RaSandShard.rift;

  factory RaSandRift.fromJson(Map<String, Object?> json) => RaSandRift(
        goals: _listOf(json['goals'], RaSandGoal.fromJson),
        sideGoals: _listOf(json['sideGoals'], RaSandNamed.fromJson),
        ladders: _listOf(json['ladders'], RaSandLadder.fromJson),
        fixed: _listOf(json['fixed'], RaSandFixedRift.fromJson),
        fixedName: _text(json['fixedName']),
        terrains: _listOf(json['terrains'], RaSandNamed.fromJson),
        climates: _listOf(json['climates'], RaSandNamed.fromJson),
        factions: _listOf(json['factions'], RaSandFaction.fromJson),
        effects: _listOf(json['effects'], RaSandNamed.fromJson),
        teams: _listOf(json['teams'], RaSandTeam.fromJson),
        teamText: _text(json['teamText']),
      );

  @override
  Map<String, Object?> toJson() => {
        'goals': [for (final entry in goals) entry.toJson()],
        'sideGoals': [for (final entry in sideGoals) entry.toJson()],
        'ladders': [for (final entry in ladders) entry.toJson()],
        'fixed': [for (final entry in fixed) entry.toJson()],
        'fixedName': fixedName,
        'terrains': [for (final entry in terrains) entry.toJson()],
        'climates': [for (final entry in climates) entry.toJson()],
        'factions': [for (final entry in factions) entry.toJson()],
        'effects': [for (final entry in effects) entry.toJson()],
        'teams': [for (final entry in teams) entry.toJson()],
        'teamText': teamText,
      };
}

/// What a rift asks for.
final class RaSandGoal {
  const RaSandGoal({
    required this.id,
    required this.title,
    required this.text,
    required this.days,
    this.story = '',
  });

  final String id;
  final String title;
  final String text;
  final String story;

  /// The days there are for it.
  final int days;

  factory RaSandGoal.fromJson(Map<String, Object?> json) => RaSandGoal(
        id: json['id']! as String,
        title: json['title']! as String,
        text: _text(json['text']),
        story: _text(json['story']),
        days: _int(json['days']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'text': text,
        if (story.isNotEmpty) 'story': story,
        'days': days,
      };
}

/// The difficulties of one kind of rift.
final class RaSandLadder {
  const RaSandLadder({
    required this.id,
    required this.name,
    required this.steps,
  });

  final String id;
  final String name;

  /// By level, each with the text the table gives it.
  final List<RaSandStep> steps;

  factory RaSandLadder.fromJson(Map<String, Object?> json) => RaSandLadder(
        id: json['id']! as String,
        name: _text(json['name']),
        steps: _listOf(json['steps'], RaSandStep.fromJson),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'steps': [for (final step in steps) step.toJson()],
      };
}

final class RaSandStep {
  const RaSandStep({
    required this.level,
    required this.text,
    required this.rewards,
  });

  final int level;
  final String text;
  final List<String> rewards;

  factory RaSandStep.fromJson(Map<String, Object?> json) => RaSandStep(
        level: _int(json['level']),
        text: _text(json['text']),
        rewards: _strings(json['rewards']),
      );

  Map<String, Object?> toJson() => {
        'level': level,
        'text': text,
        if (rewards.isNotEmpty) 'rewards': rewards,
      };
}

final class RaSandFixedRift {
  const RaSandFixedRift({
    required this.id,
    required this.name,
    required this.rewards,
  });

  final String id;
  final String name;
  final List<String> rewards;

  factory RaSandFixedRift.fromJson(Map<String, Object?> json) =>
      RaSandFixedRift(
        id: json['id']! as String,
        name: json['name']! as String,
        rewards: _strings(json['rewards']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        if (rewards.isNotEmpty) 'rewards': rewards,
      };
}

/// Who holds a rift, and which enemies they put in place of the usual ones.
final class RaSandFaction {
  const RaSandFaction({
    required this.id,
    required this.name,
    this.replaces = const {},
  });

  final String id;
  final String name;

  /// Usual enemy to the one that comes instead.
  final Map<String, String> replaces;

  factory RaSandFaction.fromJson(Map<String, Object?> json) => RaSandFaction(
        id: json['id']! as String,
        name: json['name']! as String,
        replaces: _names(json['replaces']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        if (replaces.isNotEmpty) 'replaces': replaces,
      };
}

/// A tactical orientation for rifts.
final class RaSandTeam {
  const RaSandTeam({
    required this.id,
    required this.name,
    required this.text,
    required this.levels,
    this.inBattle = const [],
  });

  final String id;
  final String name;
  final String text;

  /// The effect of each level from 1.
  final List<String> levels;

  /// [RaSandItem.inBattle] of each level, empty where there is none. Which
  /// one is a level's is read from the ids.
  final List<String> inBattle;

  factory RaSandTeam.fromJson(Map<String, Object?> json) => RaSandTeam(
        id: json['id']! as String,
        name: json['name']! as String,
        text: _text(json['text']),
        levels: _strings(json['levels']),
        inBattle: _strings(json['inBattle']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'text': text,
        'levels': levels,
        if (inBattle.isNotEmpty) 'inBattle': inBattle,
      };
}

// ---------------------------------------------------------------------------

String _text(Object? value) => value as String? ?? '';

Map<String, Object?> _mapOf(Object? value) =>
    (value as Map?)?.cast<String, Object?>() ?? const {};

int _int(Object? value, [int fallback = 0]) =>
    (value as num?)?.toInt() ?? fallback;

List<String> _strings(Object? value) => [
      for (final entry in value as List? ?? const []) entry as String,
    ];

List<RaSandCount> _counts(Object? value) => [
      for (final entry in value as List? ?? const [])
        RaSandCount.fromJson(entry),
    ];

Map<String, int> _ints(Object? value) => {
      for (final MapEntry(:key, :value) in (value as Map? ?? const {}).entries)
        key as String: _int(value),
    };

Map<String, String> _names(Object? value) => {
      for (final MapEntry(:key, :value) in (value as Map? ?? const {}).entries)
        key as String: value as String,
    };

List<T> _listOf<T>(
  Object? value,
  T Function(Map<String, Object?> json) convert,
) =>
    [
      for (final entry in value as List? ?? const [])
        convert((entry as Map).cast<String, Object?>()),
    ];
