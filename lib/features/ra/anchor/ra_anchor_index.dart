import '../../../domain/packs/ra_anchor.dart';
import 'ra_anchor_paths.dart';

/// What a task gives: [certain] in any case, and from each of [draws] so many
/// of its options.
typedef RaAnchorTaskRewards = ({
  List<RaAnchorAmount> certain,
  List<RaAnchorDraw> draws,
});

/// A draw of one of [options], made [times] times.
typedef RaAnchorDraw = ({int times, List<RaAnchorDrawOption> options});

/// An item of a draw with the numbers it can come in, the smallest first.
typedef RaAnchorDrawOption = ({String itemId, List<int> counts});

/// The slots of a shop that draw from the same pool at the same price
/// factor: [count] of them.
typedef RaAnchorSlotGroup = ({
  String poolId,
  double priceFactor,
  int count,
  RaAnchorShopPool pool,
});

/// A good with the shops of the stages that can have it at the same price
/// factor.
typedef RaAnchorOffer = ({
  RaAnchorGood good,
  double priceFactor,
  List<RaAnchorShop> shops,
});

/// The guide with its cross-references: what an item is made from, used for
/// and dropped by, which tasks take it, and what a search finds.
class RaAnchorIndex {
  RaAnchorIndex(this.guide)
      : _items = {for (final item in guide.items) item.id: item},
        _stages = {for (final stage in guide.stages) stage.id: stage},
        _tasks = {for (final task in guide.tasks) task.id: task} {
    for (final building in guide.baseBuildings) {
      _baseBuildings[building.itemId] = building;
    }
    for (final building in guide.baseBuildings) {
      if (building.upgradeTo case final next?) {
        _upgradedFrom[next] = building.itemId;
      }
    }
  }

  final RaAnchorGuide guide;
  final Map<String, RaAnchorItem> _items;
  final Map<String, RaAnchorStage> _stages;
  final Map<String, RaAnchorTask> _tasks;
  final _baseBuildings = <String, RaAnchorBaseBuilding>{};
  final _upgradedFrom = <String, String>{};

  RaAnchorItem? item(String id) => _items[id];

  /// The id of an item the guide lacks.
  String nameOf(String itemId) => _items[itemId]?.name ?? itemId;

  RaAnchorStage? stage(String id) => _stages[id];

  RaAnchorStage? stageByCode(String code) =>
      guide.stages.where((stage) => stage.code == code).firstOrNull;

  RaAnchorTask? task(String id) => _tasks[id];

  RaAnchorShop? shop(String id) =>
      guide.shops.where((shop) => shop.id == id).firstOrNull;

  late final Map<String, RaAnchorGood> _goods = {
    for (final good in guide.shopGoods) good.id: good,
  };

  RaAnchorGood? good(String id) => _goods[id];

  /// The shops of a stage with what it shows of each.
  List<(RaAnchorShop, RaAnchorShopStage)> shopsOf(String stageId) => [
        for (final shop in guide.shops)
          for (final stage in shop.stages)
            if (stage.stageId == stageId) (shop, stage),
      ];

  /// The slots of [shop], those that offer the same put together where the
  /// first of them stands.
  List<RaAnchorSlotGroup> slotsOf(RaAnchorShop shop) {
    final counts = <(String, double), int>{};
    for (final slot in shop.slots) {
      final key = (slot.poolId, slot.priceFactor);
      counts[key] = (counts[key] ?? 0) + 1;
    }
    return [
      for (final MapEntry(key: (poolId, priceFactor), value: count)
          in counts.entries)
        if (guide.shopPools[poolId] case final pool?)
          (
            poolId: poolId,
            priceFactor: priceFactor,
            count: count,
            pool: pool,
          ),
    ];
  }

  /// The goods of the stages' shops that are the item [itemId], each once
  /// per price factor of the slots that can have it.
  List<RaAnchorOffer> offersOf(String itemId) {
    final offers = <RaAnchorOffer>[];
    for (final good in guide.shopGoods) {
      if (good.itemId != itemId) {
        continue;
      }
      final shops = <double, List<RaAnchorShop>>{};
      for (final shop in guide.shops) {
        for (final factor in _goodsOf(shop)[good.id] ?? const <double>{}) {
          (shops[factor] ??= []).add(shop);
        }
      }
      for (final MapEntry(key: priceFactor, value: shops) in shops.entries) {
        offers.add((good: good, priceFactor: priceFactor, shops: shops));
      }
    }
    return offers;
  }

  /// What [shop] can offer, each good with the price factors of its slots.
  Map<String, Set<double>> _goodsOf(RaAnchorShop shop) {
    final known = _shopGoods[shop.id];
    if (known != null) {
      return known;
    }
    final goods = <String, Set<double>>{};
    for (final slot in shop.slots) {
      if (guide.shopPools[slot.poolId] case final pool?) {
        for (final id in [...pool.weights.keys, ...pool.guaranteed]) {
          (goods[id] ??= {}).add(slot.priceFactor);
        }
      }
    }
    return _shopGoods[shop.id] = goods;
  }

  final _shopGoods = <String, Map<String, Set<double>>>{};

  /// How many different items [shop] can offer.
  int itemCountOf(RaAnchorShop shop) => {
        for (final id in _goodsOf(shop).keys)
          if (good(id) case final good?) good.itemId,
      }.length;

  /// What the shop of the base sells the item [itemId] for.
  RaAnchorGood? baseGoodOf(String itemId) =>
      guide.baseGoods.where((good) => good.itemId == itemId).firstOrNull;

  RaAnchorSellPrice? sellPriceOf(String itemId) =>
      guide.sellPrices.where((e) => e.itemId == itemId).firstOrNull;

  RaAnchorSellPrice? baseSellPriceOf(String itemId) =>
      guide.baseSellPrices.where((e) => e.itemId == itemId).firstOrNull;

  /// The wild animal the item [itemId] is, plain or shiny.
  RaAnchorAnimal? animalOf(String itemId) => guide.animals
      .where((e) => e.itemId == itemId || e.shinyItemId == itemId)
      .firstOrNull;

  late final Map<String, RaAnchorEnergy> _energy = {
    for (final entry in guide.energy) entry.itemId: entry,
  };

  /// What the base building [itemId] does with energy.
  RaAnchorEnergy? energyOf(String itemId) => _energy[itemId];

  /// The buildings that supply the raw material [material].
  List<String> suppliersOf(String material) => [
        for (final entry in guide.energy)
          if (entry.role == RaAnchorEnergyRole.supply &&
              entry.materials.contains(material))
            entry.itemId,
      ];

  /// The buildings of the production line, each with its levels.
  late final List<List<RaAnchorEnergy>> energyChains = [
    for (final chain in chains)
      if (energyOf(chain.first.itemId) != null)
        [
          for (final level in chain)
            if (energyOf(level.itemId) case final entry?) entry,
        ],
  ];

  RaAnchorFieldBuilding? fieldBuilding(String itemId) =>
      guide.fieldBuildings.where((e) => e.itemId == itemId).firstOrNull;

  RaAnchorBaseBuilding? baseBuilding(String itemId) => _baseBuildings[itemId];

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
      final building = _baseBuildings[id];
      if (building == null) {
        break;
      }
      chain.add(building);
    }
    return chain;
  }

  /// Every base building once, with its levels.
  late final List<List<RaAnchorBaseBuilding>> chains = [
    for (final building in guide.baseBuildings)
      if (!_upgradedFrom.containsKey(building.itemId)) chainOf(building.itemId),
  ];

  /// The processing lines that make [itemId].
  List<RaAnchorProcess> processesMaking(String itemId) => [
        for (final line in guide.processes)
          if (line.outputId == itemId) line,
      ];

  /// The processing lines that take [itemId].
  List<RaAnchorProcess> processesTaking(String itemId) => [
        for (final line in guide.processes)
          if (line.levels.any((level) => _has(level.materials, itemId))) line,
      ];

  /// The blueprint that builds [itemId].
  RaAnchorBlueprint? blueprintMaking(String itemId) =>
      guide.blueprints.where((e) => e.outputId == itemId).firstOrNull;

  /// The blueprint that is the item [itemId].
  RaAnchorBlueprint? blueprint(String itemId) =>
      guide.blueprints.where((e) => e.itemId == itemId).firstOrNull;

  List<RaAnchorBlueprint> blueprintsTaking(String itemId) => [
        for (final entry in guide.blueprints)
          if (_has(entry.materials, itemId)) entry,
      ];

  RaAnchorDish? dish(String itemId) =>
      guide.dishes.where((e) => e.itemId == itemId).firstOrNull;

  RaAnchorSpice? spice(String itemId) =>
      guide.spices.where((e) => e.itemId == itemId).firstOrNull;

  List<RaAnchorDish> dishesTaking(String itemId) => [
        for (final dish in guide.dishes)
          if (dish.ingredients.contains(itemId)) dish,
      ];

  /// The base buildings whose upgrade costs [itemId].
  List<RaAnchorBaseBuilding> upgradesTaking(String itemId) => [
        for (final building in guide.baseBuildings)
          if (_has(building.upgradeCost, itemId)) building,
      ];

  /// What drops [itemId], with the row that names it.
  List<(RaAnchorDrop, RaAnchorDropRow)> dropsOf(String itemId) => [
        for (final drop in guide.drops)
          for (final slot in drop.slots)
            for (final row in slot)
              if (row.itemId == itemId && row.count > 0) (drop, row),
      ];

  List<RaAnchorTask> tasksTaking(String itemId) => [
        for (final task in guide.tasks)
          if (_has(task.deliveries, itemId)) task,
      ];

  /// The stages whose task board can have [taskId].
  List<RaAnchorStage> stagesOfTask(String taskId) =>
      _taskStages[taskId] ?? const [];

  late final Map<String, List<RaAnchorStage>> _taskStages = () {
    final stages = <String, List<RaAnchorStage>>{};
    for (final stage in guide.stages) {
      for (final taskId in tasksOf(stage)) {
        (stages[taskId] ??= []).add(stage);
      }
    }
    return stages;
  }();

  /// Every task [stage] can have, the fixed ones first.
  Set<String> tasksOf(RaAnchorStage stage) => {
        for (final slot in stage.taskSlots) ...slot.tasks,
        ...stage.taskPool,
      };

  /// What [task] gives: one row of each pool it names, so a pool with a
  /// single row is certain, and one that is named twice is drawn from twice.
  RaAnchorTaskRewards rewardsOf(RaAnchorTask task) {
    final certain = <String, int>{};
    final draws = <String, RaAnchorDraw>{};
    for (final poolId in task.rewards) {
      // A few pools have a row twice.
      final rows = {
        for (final row
            in guide.rewardPools[poolId] ?? const <RaAnchorDropRow>[])
          (row.itemId, row.count),
      };
      if (rows.length == 1) {
        if (rows.single case (final itemId?, final count)) {
          certain[itemId] = (certain[itemId] ?? 0) + count;
        }
        continue;
      }
      final counts = <String, List<int>>{};
      for (final (itemId, count) in rows) {
        if (itemId != null) {
          (counts[itemId] ??= []).add(count);
        }
      }
      if (counts.isNotEmpty) {
        draws[poolId] = (
          times: (draws[poolId]?.times ?? 0) + 1,
          options: [
            for (final MapEntry(key: itemId, value: counts) in counts.entries)
              (itemId: itemId, counts: counts..sort()),
          ],
        );
      }
    }
    return (
      certain: [
        for (final MapEntry(:key, :value) in certain.entries)
          RaAnchorAmount(key, value),
      ],
      draws: draws.values.toList(),
    );
  }

  /// The tasks that give [itemId], for certain or as one of several.
  List<RaAnchorTask> tasksGiving(String itemId) => [
        for (final task in guide.tasks)
          if (_rewardIds(task).contains(itemId)) task,
      ];

  Set<String> _rewardIds(RaAnchorTask task) => {
        for (final poolId in task.rewards)
          for (final row
              in guide.rewardPools[poolId] ?? const <RaAnchorDropRow>[])
            if (row.itemId case final id?) id,
      };

  /// The stages that have the item from the start.
  List<RaAnchorStage> stagesStartingWith(String itemId) => [
        for (final stage in guide.stages)
          if (_has(stage.startItems, itemId)) stage,
      ];

  /// The stages that can offer the blueprint [itemId] at a milestone.
  List<RaAnchorStage> stagesOffering(String itemId) => [
        for (final stage in guide.stages)
          if (_offers(stage, itemId, (milestone) => milestone.poolId)) stage,
      ];

  /// The stages that can offer the blueprint [itemId] at a milestone, but
  /// only once the player has refreshed the offers.
  List<RaAnchorStage> stagesOfferingAfterRefresh(String itemId) => [
        for (final stage in guide.stages)
          if (!_offers(stage, itemId, (milestone) => milestone.poolId) &&
              _offers(stage, itemId, (milestone) => milestone.refreshPoolId))
            stage,
      ];

  bool _offers(
    RaAnchorStage stage,
    String itemId,
    String? Function(RaAnchorMilestone milestone) poolOf,
  ) =>
      stage.milestones.any(
        (milestone) =>
            guide.blueprintPools[poolOf(milestone)]?.contains(itemId) ?? false,
      );

  /// The maps of a stage, each once.
  List<String> mapsOf(RaAnchorStage stage) => stage.isFrontier
      ? guide.pools[stage.poolId] ??
          {for (final pool in guide.pools.values) ...pool}.toList()
      : [
          for (final mapId in stage.grid)
            if (mapId.isNotEmpty) mapId,
        ];

  /// Whether [mapsOf] is a guess: the table names a pool for the stage and
  /// does not have it, so every pool's maps are taken together.
  bool hasInferredMaps(RaAnchorStage stage) =>
      stage.isFrontier && !guide.pools.containsKey(stage.poolId);

  /// A stage with the map [mapId].
  RaAnchorStage? stageOfMap(String mapId) =>
      guide.stages.where((stage) => mapsOf(stage).contains(mapId)).firstOrNull;

  /// The scenes of one title. The table repeats most of them word for word
  /// under other ids; only versions that read differently are kept.
  late final Map<String, List<RaAnchorScene>> scenesByTitle = () {
    final groups = <String, List<RaAnchorScene>>{};
    final seen = <String>{};
    for (final scene in guide.scenes) {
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
  }();

  /// How many entries of each tab a search for [query] finds.
  Map<RaAnchorTab, int> countsOf(String query) => {
        for (final tab in RaAnchorTab.values)
          tab: [
            for (final Iterable<Object> list in switch (tab) {
              RaAnchorTab.items => [guide.items],
              RaAnchorTab.recipes => [
                  guide.processes,
                  guide.blueprints,
                  guide.dishes,
                  guide.spices,
                ],
              RaAnchorTab.buildings => [
                  chains,
                  guide.fieldBuildings,
                  guide.baseLevels,
                ],
              RaAnchorTab.shops => [
                  guide.shops,
                  guide.baseGoods,
                  guide.sellPrices,
                  guide.baseSellPrices,
                ],
              RaAnchorTab.animals => [guide.animals, guide.baseAnimals],
              RaAnchorTab.energy => [energyChains],
              RaAnchorTab.stages => [
                  guide.stages,
                  guide.difficulties,
                  guide.modes,
                  guide.weathers,
                  guide.squads,
                ],
              RaAnchorTab.plans => [guide.plans, guide.merits],
              RaAnchorTab.events => [
                  guide.tasks,
                  scenesByTitle.values,
                  guide.quests,
                ],
            })
              search(list, query).length,
          ].fold(0, (sum, count) => sum + count),
      };

  /// The entries of [all] a search for [query] finds, in their order: those
  /// that contain every word of it.
  List<T> search<T extends Object>(Iterable<T> all, String query) {
    final words = [
      for (final word in _fold(query).split(' '))
        if (word.isNotEmpty) word,
    ];
    return [
      for (final entry in all)
        if (words.every((_texts[entry] ??= _fold(_textOf(entry))).contains))
          entry,
    ];
  }

  final _texts = Map<Object, String>.identity();

  static final _markup = RegExp('<@[^>]*>|</>');

  static String _fold(String text) =>
      text.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

  String _names(Iterable<RaAnchorAmount> amounts) =>
      amounts.map((amount) => nameOf(amount.itemId)).join(' ');

  String _textOf(Object entry) => switch (entry) {
        RaAnchorItem() => '${entry.name} ${entry.usage} ${entry.obtain}',
        RaAnchorProcess() => [
            if (entry.outputId case final id?) nameOf(id),
            for (final level in entry.levels) _names(level.materials),
          ].join(' '),
        RaAnchorBlueprint() => '${nameOf(entry.outputId)} '
            '${nameOf(entry.itemId)} ${_names(entry.materials)}',
        RaAnchorDish() => '${nameOf(entry.itemId)} '
            '${_items[entry.itemId]?.usage ?? ''} '
            '${entry.ingredients.map(nameOf).join(' ')}',
        RaAnchorSpice() => '${nameOf(entry.itemId)} ${entry.text}',
        RaAnchorFieldBuilding() =>
          '${nameOf(entry.itemId)} ${_items[entry.itemId]?.usage ?? ''}',
        RaAnchorStage() => '${entry.code} ${entry.name} '
            '${entry.text.replaceAll(_markup, '')} ${entry.goal}',
        RaAnchorPlan() => '${entry.name} ${entry.text}',
        RaAnchorMerit() => '${entry.name} ${entry.text}',
        RaAnchorTask() => '${entry.text} ${_names(entry.deliveries)} '
            '${_rewardIds(entry).map(nameOf).join(' ')} '
            '${stagesOfTask(entry.id).map((stage) => stage.code).join(' ')}',
        RaAnchorQuestLine() => [
            entry.title,
            entry.text,
            for (final quest in entry.quests) '${quest.title} ${quest.goal}',
          ].join(' '),
        RaAnchorBaseLevel() => [
            entry.text,
            entry.wonder,
            for (final unlock in entry.unlocks) unlock.text,
            for (final condition in entry.conditions) condition.text,
            _names(entry.cost),
          ].join(' '),
        RaAnchorDifficulty() => entry.text,
        RaAnchorMode() => '${entry.name} ${entry.text}',
        RaAnchorWeather() => '${entry.name} ${entry.effect}',
        RaAnchorSquad() =>
          '${entry.name} ${entry.levels.map((e) => e.effect).join(' ')}',
        RaAnchorShop() => [
            for (final stage in entry.stages)
              if (this.stage(stage.stageId) case final stage?)
                '${stage.code} ${stage.name}',
            for (final id in _goodsOf(entry).keys)
              if (good(id) case final good?) nameOf(good.itemId),
          ].join(' '),
        RaAnchorGood() => '${nameOf(entry.itemId)} '
            '${_items[entry.itemId]?.usage ?? ''} '
            '${entry.unlock?.text ?? ''}',
        RaAnchorSellPrice() => nameOf(entry.itemId),
        RaAnchorAnimal() => '${nameOf(entry.itemId)} '
            '${nameOf(entry.shinyItemId)} '
            '${_items[entry.itemId]?.usage ?? ''}',
        RaAnchorBaseAnimal() => '${nameOf(entry.itemId)} '
            '${_items[entry.itemId]?.usage ?? ''}',
        List<RaAnchorEnergy>() => [
            for (final level in entry)
              '${nameOf(level.itemId)} ${_items[level.itemId]?.usage ?? ''}',
          ].join(' '),
        // A base building with its levels.
        List<RaAnchorBaseBuilding>() => [
            for (final building in entry)
              '${nameOf(building.itemId)} '
                  '${_items[building.itemId]?.usage ?? ''}',
          ].join(' '),
        // The versions of a scene.
        List<RaAnchorScene>() => [
            for (final scene in entry)
              [
                scene.title,
                scene.text,
                for (final choice in scene.choices) choice.text,
              ].join(' '),
          ].join(' '),
        _ => throw ArgumentError.value(entry, 'entry'),
      };

  static bool _has(List<RaAnchorAmount> amounts, String itemId) =>
      amounts.any((amount) => amount.itemId == itemId);
}
