import '../../../../domain/packs/ra_sand.dart';
import '../../../../raw_models/ra_sand_table.dart';
import 'ra_sand_races_normalizer.dart';

/// The items of the season with everything that is made of or sold as items,
/// the tech tree, the merits, the races and the logistics.
RaSandCatalogue normalizeRaSandCatalogue(RawSandTable table) {
  final season = table.season!;
  final constants = season.row('basicConst');
  final crafts = _crafts(season);
  final foods = _foods(season);
  final foodMaterials = _foodMaterials(season);
  final traps = season.rowsById('itemTrapData');
  final tags = season.rows('itemTrapTagData')
    ..sort((a, b) => a.number('sortId').compareTo(b.number('sortId')));

  // The kind of an item of a type this build does not know, by what else
  // the table has about it.
  final known = <String, RaSandItemType>{
    for (final craft in crafts)
      craft.itemId: craft.kind == RaSandCraftKind.tactical
          ? RaSandItemType.tactical
          : RaSandItemType.building,
    for (final food in foods) food.itemId: RaSandItemType.food,
    for (final material in foodMaterials)
      material.itemId: RaSandItemType.foodMaterial,
    constants.text('staminaItemId'): RaSandItemType.drink,
    constants.text('goldItemId'): RaSandItemType.currency,
    constants.text('dimensioncoinItemId'): RaSandItemType.currency,
  };
  final rows = [...table.items]
    ..sort((a, b) => a.number('sortId').compareTo(b.number('sortId')));

  return RaSandCatalogue(
    items: [
      for (final row in rows)
        RaSandItem(
          id: row.text('itemId'),
          type: _itemType(row.text('itemType')) ??
              known[row.text('itemId')] ??
              RaSandItemType.other,
          name: row.text('itemName'),
          usage: row.text('itemUsage'),
          text: row.text('itemDesc'),
          obtain: row.text('obtainApproach'),
          rarity: row.number('itemRarity'),
          inBattle: _inBattle(season, row.text('itemId'), traps),
        ),
    ],
    crafts: crafts,
    tags: {for (final tag in tags) tag.text('tag'): tag.text('tagName')},
    foods: foods,
    foodMaterials: foodMaterials,
    drinkPoints: {
      for (final row in season.rows('drinkMatData'))
        row.text('id'): row.number('count'),
    },
    drinkCost: constants.number('drinkCostOnce'),
    drinkItemId: constants.text('staminaItemId'),
    maxFoodDays: constants.number('maxFoodDuration'),
    failedFoodId: constants.text('failedCookFood'),
    alchemy: [
      for (final row in season.rows('alchemyRecipeData'))
        RaSandAlchemy(
          itemId: row.text('itemId'),
          materials: [
            for (final material in row.rows('materials'))
              RaSandCount(material.text('itemId'), material.number('count')),
          ],
          ratio: row.number('onceAlchemyRatio'),
          unlock: row.text('unlockDesc'),
        ),
    ],
    livestock: _livestock(season),
    drops: _drops(season, 'enemyRewardDict'),
    nodes: _drops(season, 'trapRewardDict'),
    offers: _offers(season),
    techs: _techs(season),
    techLines: _techLines(season),
    techPoints: season.row('developmentConst').number('techPointsTotal'),
    meritTypes: _meritTypes(season),
    merits: _merits(season),
    races: normalizeRaSandRaces(season),
    logistics: normalizeRaSandLogistics(season),
  );
}

/// The effect of a building or a tactical item is the one its device names;
/// a keepsake has the one with its own id. The dishes, whose ids are effects
/// too, have theirs with their variants.
String _inBattle(
  RawSandRow season,
  String itemId,
  Map<String, RawSandRow> traps,
) =>
    itemId.contains('_craft_')
        ? season.effectText(itemId)
        : season.effectText(traps[itemId]?.text('buffId') ?? '');

List<RaSandLivestock> _livestock(RawSandRow season) {
  final wild = season
      .row('rewardConfigData')
      .rowsById('enemyRewardDict')
      .keys
      .toList(growable: false);
  return [
    for (final row in season.rows('livestockProduceData'))
      if (_wildFormOf(row.text('livestockEnemyId'), wild) case final enemyId?)
        RaSandLivestock(
          enemyId: enemyId,
          itemId: row.text('livestockItemId'),
          rareItemId: row.text('shinyLivestockItemId'),
          fenceId: row.text('targetFenceId'),
        ),
  ];
}

final _tameId = RegExp(r'^enemy_\d+_(\w+?)b(_\d+)?$');

/// The animal on the maps that [tameId] was before it was caught. The table
/// has only the tame form, which is in no level: `enemy_7036_xbdeerb_2` in
/// the corral is `enemy_7004_xbdeer_2` outside. Null when not exactly one of
/// the [wild] enemies has such an id.
String? _wildFormOf(String tameId, List<String> wild) {
  final match = _tameId.firstMatch(tameId);
  if (match == null) {
    return null;
  }
  final form = RegExp('^enemy_\\d+_${match[1]}${match[2] ?? ''}\$');
  final found = wild.where(form.hasMatch).toList(growable: false);
  return found.length == 1 ? found.single : null;
}

RaSandItemType? _itemType(String type) => switch (type) {
      'BUILDINGMAT' => RaSandItemType.buildingMaterial,
      'SPECIALMAT' => RaSandItemType.special,
      'FOODMAT' => RaSandItemType.foodMaterial,
      'FOOD' => RaSandItemType.food,
      'STAMINAPOT' => RaSandItemType.drink,
      'BUILDING' => RaSandItemType.building,
      'TACTICAL' => RaSandItemType.tactical,
      'ANIMAL' => RaSandItemType.animal,
      'INSECT' => RaSandItemType.insect,
      'CRAFT' => RaSandItemType.keepsake,
      'COIN' => RaSandItemType.currency,
      _ => null,
    };

List<RaSandCraft> _crafts(RawSandRow season) {
  final traps = season.rowsById('itemTrapData');
  return [
    for (final row in season.rows('craftItemData'))
      _craft(row, traps[row.text('itemId')]),
  ];
}

RaSandCraft _craft(RawSandRow row, RawSandRow? trap) {
  final level = trap?.number('buildingLevel') ?? 0;
  final group = row.text('craftGroupId');
  return RaSandCraft(
    itemId: row.text('itemId'),
    kind: switch (row.text('type')) {
      'BASE_BUILDING' => RaSandCraftKind.base,
      'COMBAT_BUILDING' => RaSandCraftKind.combat,
      _ => RaSandCraftKind.tactical,
    },
    group: group.isEmpty ? row.text('itemId') : group,
    materials: _amounts(row, 'materialItems'),
    upgrade: _amounts(row, 'upgradeItems'),
    unlock: row.text('buildingUnlockDesc'),
    output: row.number('outputRatio', orElse: 1),
    refund: row.number('withdrawRatio'),
    repairCost: row.number('repairCost'),
    // -1 for what has no levels.
    level: level < 0 ? 0 : level,
    trapId: trap?.text('trapId') ?? '',
    tag: trap?.text('itemTag') ?? '',
    baseName: trap?.text('baseItemName') ?? '',
    isHidden: row.flag('isHidden'),
  );
}

List<RaSandCount> _amounts(RawSandRow row, String key) => [
      for (final MapEntry(key: id, value: count) in row.amounts(key).entries)
        RaSandCount(id, count),
    ];

List<RaSandFood> _foods(RawSandRow season) {
  final rows = season.rows('foodData')
    ..sort((a, b) => a.number('sortId').compareTo(b.number('sortId')));
  return [
    for (final row in rows)
      RaSandFood(
        itemId: row.text('id'),
        traits: [
          for (final attribute in row.strings('attributes'))
            if (_trait(attribute) case final trait?) trait,
        ],
        recipes: [
          for (final recipe in row.rows('recipes')) recipe.strings('mats'),
        ],
        variants: [
          for (final variant in row.rows('variants'))
            RaSandVariant(
              kind: _variant(variant.text('type')),
              name: variant.text('name'),
              usage: variant.text('usage'),
              inBattle: switch (variant.text('type')) {
                'NONE' => season.effectText(row.text('id')),
                // By the id alone: the table does not say what `_x` is.
                'BETA' => season.effectText('${row.text('id')}_x'),
                _ => '',
              },
            ),
        ],
        days: row.number('duration') < 0 ? null : row.number('duration'),
      ),
  ];
}

RaSandFoodTrait? _trait(String attribute) => switch (attribute) {
      'ATTACK' => RaSandFoodTrait.attack,
      'SURVIVE' => RaSandFoodTrait.survive,
      'COST' => RaSandFoodTrait.cost,
      'COOLDOWN' => RaSandFoodTrait.cooldown,
      'SKILL_POINT' => RaSandFoodTrait.skillPoint,
      'SPECIAL' => RaSandFoodTrait.special,
      _ => null,
    };

RaSandVariantKind _variant(String type) => switch (type) {
      'ALPHA' => RaSandVariantKind.alpha,
      'BETA' => RaSandVariantKind.beta,
      'GAMMA' => RaSandVariantKind.gamma,
      _ => RaSandVariantKind.plain,
    };

List<RaSandFoodMaterial> _foodMaterials(RawSandRow season) {
  final rows = season.rows('foodMatData')
    ..sort((a, b) => a.number('sortId').compareTo(b.number('sortId')));
  return [
    for (final row in rows)
      RaSandFoodMaterial(
        itemId: row.text('id'),
        isMain: row.text('type') == 'MAIN',
        trait: _trait(row.text('attribute')),
        variant: _variant(row.text('variantType')),
        bonusDays: row.number('bonusDuration'),
        effect: row.text('buffDesc'),
      ),
  ];
}

List<RaSandDrop> _drops(RawSandRow season, String key) => [
      for (final MapEntry(key: sourceId, value: row)
          in season.row('rewardConfigData').rowsById(key).entries)
        RaSandDrop(
          sourceId: sourceId,
          itemId: row.text('rewardItemId'),
          count: row.number('count', orElse: 1),
        ),
    ];

/// The table has a good per stock, season and level of the shop's techs;
/// what is the same to a buyer is listed once.
List<RaSandOffer> _offers(RawSandRow season) {
  final constants = season.row('basicConst');
  final seen = <(String, int, String, int)>{};
  return [
    for (final row in season.rows('shopGoodData'))
      if (seen.add(
        (
          row.text('itemId'),
          row.number('count'),
          row.text('coinType'),
          row.number('value'),
        ),
      ))
        RaSandOffer(
          itemId: row.text('itemId'),
          count: row.number('count', orElse: 1),
          coinId: constants.text(
            row.text('coinType') == 'DIMENSION_COIN'
                ? 'dimensioncoinItemId'
                : 'goldItemId',
          ),
          price: row.number('value'),
        ),
  ];
}

RaSandTechBranch? _branch(String type) => switch (type) {
      'SURVIVE' => RaSandTechBranch.survive,
      'COLLECT' => RaSandTechBranch.collect,
      'SHOP' => RaSandTechBranch.shop,
      'BATTLE' => RaSandTechBranch.battle,
      'DUNGEON' => RaSandTechBranch.dungeon,
      _ => null,
    };

List<RaSandTech> _techs(RawSandRow season) => [
      for (final row in season.rows('developmentData'))
        if (_branch(row.text('techType')) case final branch?)
          RaSandTech(
            id: row.text('techId'),
            branch: branch,
            x: row.number('positionX'),
            y: row.number('positionY'),
            name: row.text('techName'),
            effect: row.text('rawDesc'),
            cost: row.number('tokenCost'),
            baseLevel: row.number('limitBaseLevel'),
            previous: row.text('frontNodeId'),
          ),
    ];

/// The lines do not name their page; the nodes they lead to do.
List<RaSandTechLine> _techLines(RawSandRow season) {
  final techs = season.rowsById('developmentData');
  return [
    for (final row in season.rows('developmentLineSegmentDatas'))
      if (row.strings('passingNodeIds').firstOrNull case final id?)
        if (_branch(techs[id]?.text('techType') ?? '') case final branch?)
          RaSandTechLine(
            branch: branch,
            fromX: row.number('fromAxisPosX'),
            fromY: row.number('fromAxisPosY'),
            toX: row.number('toAxisPosX'),
            toY: row.number('toAxisPosY'),
            baseLevel: row.number('unlockBasementLevel'),
          ),
  ];
}

/// Every merit is also in this one.
const _allMerits = 'ALL';

List<RaSandNamed> _meritTypes(RawSandRow season) {
  final rows = season.rows('achievementTypeData')
    ..sort((a, b) => a.number('sortId').compareTo(b.number('sortId')));
  return [
    for (final row in rows)
      if (row.text('achievementType') != _allMerits)
        RaSandNamed(id: row.text('achievementType'), name: row.text('name')),
  ];
}

List<RaSandMerit> _merits(RawSandRow season) {
  final rows = season.rows('achievementData')
    ..sort((a, b) => a.number('sortId').compareTo(b.number('sortId')));
  return [
    for (final row in rows)
      RaSandMerit(
        id: row.text('id'),
        name: row.text('name'),
        text: row.text('desc'),
        rank: row.number('raritySortId'),
        types: [
          for (final type in row.strings('achievementType'))
            if (type != _allMerits) type,
        ],
      ),
  ];
}
