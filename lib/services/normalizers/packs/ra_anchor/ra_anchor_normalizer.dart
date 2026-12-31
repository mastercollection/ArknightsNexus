import '../../../../domain/packs/ra_anchor.dart';
import '../../../../raw_models/ra_anchor_table.dart';
import '../../game_text.dart';

/// The guide from the season's [block], whose texts are [textRegion]'s.
///
/// [items] is the item table of the region the guide is for; an item it lacks
/// is taken from [sourceItems], the table the block came with.
RaAnchorGuide normalizeRaAnchor(
  RawRaAnchorBlock block, {
  required String textRegion,
  required Map<String, RawRaAnchorRow> items,
  Map<String, RawRaAnchorRow> sourceItems = const {},
}) {
  final stages = _stages(block);
  final rewardPools = {
    for (final MapEntry(:key, :value)
        in block.table('itemRandomPoolData').entries)
      key: _draw(value.rows('normalItemList')),
  };
  final tasks = _tasks(block, rewardPools);
  final coins = {
    for (final MapEntry(:key, :value)
        in block.table('shopCoinTypeData').entries)
      key: value.string('itemId'),
  };
  final shops = _shops(block);
  final shopPools = _shopPools(block, shops);
  return RaAnchorGuide(
    textRegion: textRegion,
    items: _items(block, items, sourceItems),
    processes: _processes(block),
    blueprints: [
      for (final row in block.table('buildRecipeData').values)
        RaAnchorBlueprint(
          itemId: row.string('recipeItemId'),
          outputId: row.string('outputItemId'),
          materials: _amounts(row, 'materials'),
          count: row.integer('outputCnt'),
          refundPercent: row.integer('withdrawRatio'),
        ),
    ],
    dishes: [
      for (final row in block.table('cookbookData').values)
        RaAnchorDish(
          itemId: row.string('itemId'),
          ingredients: row.strings('mainMatList'),
          attributes: row.strings('attrList'),
        ),
    ],
    spices: [
      for (final row in block.table('cookSpiceData').values)
        RaAnchorSpice(
          itemId: row.string('itemId'),
          text: _text(row, 'buffDesc'),
          attribute: row.string('attrType'),
        ),
    ],
    fieldBuildings: _fieldBuildings(block),
    baseBuildings: _baseBuildings(block, coins),
    baseLevels: _baseLevels(block, {
      for (final stage in stages) stage.id: stage.code,
    }),
    scoreRules: [
      for (final row in block.rows('buildRuleData'))
        RaAnchorScoreRule(
          text: _text(row, 'extraScoreDesc'),
          score: row.integer('extraBuildScore'),
        ),
    ],
    drops: _drops(block),
    zones: [
      for (final row in _sorted(block.row('mainMapData').table('zones')))
        RaAnchorZone(
          id: row.string('zoneId'),
          name: _text(row, 'name'),
          englishName: _text(row, 'appellation').replaceAll('\n', ' '),
        ),
    ],
    stages: stages,
    maps: {
      for (final MapEntry(:key, :value) in block.table('subStageData').entries)
        key: value.string('levelId'),
    },
    pools: {
      for (final MapEntry(:key, :value) in block.table('randomMapPool').entries)
        key: [...value.table('elements').keys],
    },
    difficulties: [
      for (final row in block.table('exploreStageDifficultyData').values)
        RaAnchorDifficulty(
          level: row.integer('difficultyLevel'),
          text: _text(row, 'difficultyDesc'),
          factor: row.decimal('difficultyFactor'),
          conditions: row.strings('unlockCondDescList'),
        ),
    ],
    modes: [
      for (final row in _sorted(block.table('modeDatas')))
        RaAnchorMode(
          name: _text(row, 'modeName'),
          text: _text(row, 'modeDescriptionDetail'),
          factor: row.decimal('difficultyFactor'),
        ),
    ],
    weathers: [
      for (final row in block.table('weatherData').values)
        RaAnchorWeather(
          name: _text(row, 'name'),
          effect: _text(row, 'funcDesc'),
          text: _text(row, 'desc'),
        ),
    ],
    squads: [
      for (final row in _sorted(block.table('bandDataMap')))
        RaAnchorSquad(
          name: _text(row, 'name'),
          levels: [
            for (final level in row.rows('levelList'))
              RaAnchorSquadLevel(
                effect: _text(level, 'effectDesc'),
                condition: _text(level, 'unlockCondDesc'),
              ),
          ],
        ),
    ],
    plans: [
      for (final row in block.table('developmentData').values)
        RaAnchorPlan(
          id: row.string('techId'),
          branch: row.string('techType'),
          name: _text(row, 'techName'),
          text: _text(row, 'rawDesc'),
          column: row.integer('positionX'),
          row: row.integer('positionY'),
          cost: row.integer('tokenCost'),
          baseLevel: row.integer('limitBaseLevel'),
          previousId: row.id('frontNodeId'),
        ),
    ],
    planLines: _planLines(block),
    merits: _merits(block),
    scenes: _scenes(block),
    tasks: tasks,
    quests: _quests(block),
    blueprintPools: {
      for (final MapEntry(:key, :value)
          in block.idsById('milestoneRewardPools').entries)
        if (stages.any(
          (stage) => stage.milestones
              .any((e) => e.poolId == key || e.refreshPoolId == key),
        ))
          key: value,
    },
    rewardPools: {
      for (final MapEntry(:key, :value) in rewardPools.entries)
        if (tasks.any((task) => task.rewards.contains(key))) key: value,
    },
    shops: shops,
    shopPools: shopPools,
    shopGoods: _shopGoods(block, shopPools, coins),
    sellPrices: _sellPrices(block, 'shopSellData', coins),
    baseGoods: _baseGoods(block, coins),
    baseSellPrices: _sellPrices(block, 'baseShopSellData', coins),
    animals: [
      for (final row in block.table('livestockData').values)
        RaAnchorAnimal(
          enemyId: row.string('enemyId'),
          itemId: row.string('livestockItemId'),
          shinyItemId: row.string('shinyLivestockItemId'),
          shinyChance: row.decimal('shinyRate'),
        ),
    ],
    baseAnimals: [
      for (final row in block.table('buildAnimalData').values)
        RaAnchorBaseAnimal(
          itemId: row.string('itemId'),
          isShiny: row.flag('isShiny'),
        ),
    ],
    energy: _energy(block),
  );
}

String _text(RawRaAnchorRow row, String key) =>
    gameText(row.string(key)).trim();

List<RawRaAnchorRow> _sorted(Map<String, RawRaAnchorRow> table) => _sortedBy(
      table.values,
      (row) => row.integer('sortId'),
    );

/// `List.sort` does not keep the order of equal rows.
List<T> _sortedBy<T>(Iterable<T> rows, int Function(T row) keyOf) {
  final indexed = rows.indexed.toList()
    ..sort((a, b) {
      final order = keyOf(a.$2).compareTo(keyOf(b.$2));
      return order != 0 ? order : a.$1.compareTo(b.$1);
    });
  return [for (final (_, row) in indexed) row];
}

List<RaAnchorAmount> _amounts(RawRaAnchorRow row, String key) => [
      for (final MapEntry(key: id, :value) in row.numbers(key).entries)
        RaAnchorAmount(id, value.toInt()),
    ];

List<RaAnchorItem> _items(
  RawRaAnchorBlock block,
  Map<String, RawRaAnchorRow> items,
  Map<String, RawRaAnchorRow> sourceItems,
) {
  // The picture of what can be built, by the id of its set-up.
  final trapIds = {
    for (final table in ['trapData', 'baseTrapData'])
      for (final MapEntry(:key, :value) in block.table(table).entries)
        key: value.string('trapId'),
  };
  // The region's table may write the kind as a number; the block names it.
  final extras = _sortedBy(
    _sortedBy(
      block.table('itemExtraData').values,
      (row) => row.integer('itemSortId2'),
    ),
    (row) => row.integer('itemSortId1'),
  );
  return [
    for (final extra in extras)
      if (extra.string('itemId') case final id)
        if (items[id] ?? sourceItems[id] case final item?)
          RaAnchorItem(
            id: id,
            name: _text(item, 'itemName'),
            type: extra.string('itemType'),
            rarity: extra.integer('itemRarity'),
            usage: _text(item, 'itemUsage'),
            description: _text(item, 'itemDesc'),
            obtain: _text(item, 'obtainApproach'),
            trapId: trapIds[extra.string('trapCfgId')],
          ),
  ];
}

/// The levels of a line are rows of their own whose id ends in the level.
List<RaAnchorProcess> _processes(RawRaAnchorBlock block) {
  final lines = <String, List<RawRaAnchorRow>>{};
  for (final MapEntry(:key, :value)
      in block.table('processRecipeData').entries) {
    final cut = key.lastIndexOf('_');
    (lines[cut < 0 ? key : key.substring(0, cut)] ??= []).add(value);
  }
  return [
    for (final MapEntry(key: id, value: rows) in lines.entries)
      RaAnchorProcess(
        id: id,
        outputId: rows.first.id('outputItemId'),
        levels: [
          for (final row
              in _sortedBy(rows, (row) => row.integer('recipeLevel')))
            RaAnchorProcessLevel(
              level: row.integer('recipeLevel'),
              materials: _amounts(row, 'materials'),
              count:
                  row.id('outputItemId') == null ? 0 : row.integer('outputCnt'),
              prosperity: row.integer('outputProsperity'),
            ),
        ],
      ),
  ];
}

/// How the table writes that a building has no limit of its own.
const _unlimited = 99;

List<RaAnchorFieldBuilding> _fieldBuildings(RawRaAnchorBlock block) {
  final order = [
    for (final row in _sorted(block.table('trapTypeData')))
      row.string('trapType'),
  ];
  // Animals are placed like buildings but are no building, and two buildings
  // have a second set-up that differs in nothing the guide shows.
  final types = {
    for (final MapEntry(:key, :value) in block.table('itemExtraData').entries)
      key: value.string('itemType'),
  };
  final seen = <String>{};
  return _sortedBy(
    [
      for (final row in block.table('trapData').values)
        if (row.id('itemId') case final id?)
          if (const {'BUILDING', 'TACTICAL'}.contains(types[id]) &&
              seen.add(id))
            RaAnchorFieldBuilding(
              itemId: id,
              kind: row.string('trapType'),
              prosperity: row.integer('prosperity'),
              appeal: row.integer('aesthetics'),
              limit: switch (row.integer('overrideMaxDeployCnt')) {
                <= 0 || >= _unlimited => null,
                final limit => limit,
              },
            ),
    ],
    (building) => order.indexOf(building.kind),
  );
}

List<RaAnchorBaseBuilding> _baseBuildings(
  RawRaAnchorBlock block,
  Map<String, String> coins,
) {
  final upgrades = block.table('baseTrapUpgradeData');
  final limits = block.rowsById('baseTrapDeployMap');
  final previous = {
    for (final row in upgrades.values)
      row.string('upgradeItemId'): row.string('itemId'),
  };
  int levelOf(String itemId) {
    final seen = {itemId};
    var level = 1;
    for (var id = previous[itemId]; id != null && seen.add(id);) {
      level++;
      id = previous[id];
    }
    return level;
  }

  final order = [
    for (final row in _sorted(block.table('baseTrapTypeData')))
      row.string('trapType'),
  ];
  return _sortedBy(
    [
      for (final row in block.table('baseTrapData').values)
        if (row.string('itemId') case final id)
          RaAnchorBaseBuilding(
            itemId: id,
            kind: row.string('trapType'),
            level: levelOf(id),
            score: row.integer('buildScore'),
            upgradeTo: upgrades[id]?.id('upgradeItemId'),
            upgradeCost: [
              for (final cost in upgrades[id]?.rows('costCoinList') ?? const [])
                RaAnchorAmount(
                  coins[cost.string('coinType')] ?? cost.string('coinType'),
                  cost.integer('coinCount'),
                ),
            ],
            // Every upgrade has this condition.
            upgradeBaseLevel: upgrades[id]?.string('upgradeCondition') ==
                    'BaseLevel'
                ? int.tryParse(
                      upgrades[id]!.strings('upgradeParamList').firstOrNull ??
                          '',
                    ) ??
                    0
                : 0,
            limits: [
              for (final limit in limits[row.string('trapId')] ?? const [])
                RaAnchorLimit(
                  limit.integer('baseLevel'),
                  limit.integer('maxDeployCnt'),
                ),
            ],
          ),
    ],
    (building) => order.indexOf(building.kind),
  );
}

List<RaAnchorBaseLevel> _baseLevels(
  RawRaAnchorBlock block,
  Map<String, String> stageCodes,
) {
  final wonders = block.table('wonderDatas');
  final scores = block.table('buildScoreData');
  final previews = block.table('basementPreviewDatas');
  final nodes = block.row('mainMapData').table('nodes');
  return [
    for (final row in block.rows('basementUpdateDatas'))
      RaAnchorBaseLevel(
        level: row.integer('baseLevel'),
        text: _text(row, 'baseDesc'),
        wonder: switch (wonders[row.string('wonderId')]) {
          final wonder? => _text(wonder, 'wonderName'),
          null => '',
        },
        wonderScore: scores[row.string('wonderId')]?.integer('buildScore') ?? 0,
        unlocks: _unlocks(row, previews),
        conditions: [
          for (final condition in row.rows('conditions'))
            _condition(condition, nodes, stageCodes),
        ],
        cost: _amounts(row, 'items'),
        rewards: [
          for (final reward in row.rows('rewards'))
            RaAnchorAmount(reward.string('id'), reward.integer('count')),
        ],
      ),
  ];
}

/// What a base level brings, in the game's order.
List<RaAnchorUnlock> _unlocks(
  RawRaAnchorRow level,
  Map<String, RawRaAnchorRow> previews,
) {
  final known = _sortedBy(
    [
      for (final row in level.rows('previewDatas'))
        if (previews[row.string('previewId')] case final preview?)
          (preview, row.integer('previewValue')),
    ],
    (entry) => entry.$1.integer('sortId'),
  );
  return [
    for (final (preview, value) in known)
      // The value of a `NUMBER` is how many (nodes of the tech tree); the
      // only other one with a value is the new highest level of a building.
      if (preview.string('displayType') == 'NUMBER')
        RaAnchorUnlock(text: _text(preview, 'desc'), count: value)
      else
        RaAnchorUnlock(text: _text(preview, 'desc'), level: value),
  ];
}

RaAnchorCondition _condition(
  RawRaAnchorRow row,
  Map<String, RawRaAnchorRow> nodes,
  Map<String, String> stageCodes,
) {
  final param = row.strings('param');
  final kind = row.string('limitCond');
  return RaAnchorCondition(
    // The game puts the progress in the place of the brackets.
    text: _text(row, 'desc').replaceAll('{0}', '').trim(),
    building: kind == 'BaseHasTrap' && param.length > 1
        ? RaAnchorAmount(param[1], int.tryParse(param[0]) ?? 0)
        : null,
    stageCode: kind == 'FinishNode' && param.isNotEmpty
        ? stageCodes[nodes[param.first]?.string('stageId')]
        : null,
    score: kind == 'BaseRating' && param.isNotEmpty
        ? int.tryParse(param.first)
        : null,
  );
}

List<RaAnchorDrop> _drops(RawRaAnchorBlock block) => [
      for (final MapEntry(key: id, value: row)
          in block.table('enemyLevelRewardData').entries)
        RaAnchorDrop(
          sourceId: id,
          source: RaAnchorDropSource.rank,
          slots: [
            for (final slot in row.rowLists('slotDict')) _draw(slot),
          ],
        ),
      for (final MapEntry(key: id, value: row)
          in block.table('enemyRewardData').entries)
        RaAnchorDrop(
          sourceId: id,
          source: id.startsWith('trap_')
              ? RaAnchorDropSource.device
              : RaAnchorDropSource.enemy,
          slots: [
            for (final slot in row.rowLists('slotDict')) _draw(slot),
          ],
        ),
    ];

/// The rows of a weighted draw with their shares of the weights.
List<RaAnchorDropRow> _draw(List<RawRaAnchorRow> rows) {
  final total = rows.fold(0, (sum, row) => sum + row.integer('weight'));
  return [
    for (final row in rows)
      RaAnchorDropRow(
        itemId: row.id('itemId'),
        count: row.integer('count'),
        // Four decimals: a hundredth of a percent.
        chance: total <= 0
            ? 0
            : (row.integer('weight') / total * 10000).round() / 10000,
      ),
  ];
}

List<RaAnchorStage> _stages(RawRaAnchorBlock block) {
  final stories = block.table('storyStageData');
  final frontiers = block.table('exploreStageData');
  final rewards = block.table('stageDropData');
  final slots = block.table('taskSlotData');
  final taskPools = block.table('taskPoolData');
  final nodes = block.row('mainMapData').table('nodes');
  final nodeOf = {
    for (final node in nodes.values) node.string('stageId'): node,
  };
  return [
    for (final MapEntry(key: id, value: row)
        in block.table('stageData').entries)
      RaAnchorStage(
        id: id,
        code: row.string('code'),
        name: _text(row, 'name'),
        zoneId: nodeOf[id]?.string('zoneId') ?? '',
        text: _text(row, 'description'),
        goal: _text(row, 'firstDayDescription'),
        previousId: nodes[nodeOf[id]?.string('frontNodeId')]?.id('stageId'),
        days: row.integer('maxDay'),
        daySeconds: row.integer('maxPlayTime'),
        dayTargets: row.integers('dayTargetValues'),
        target: row.integer('targetPowerValue'),
        squadMax: row.integer('squadMax'),
        firstRecruits: row.integer('initialRecruitNum'),
        dailyRecruits: row.integer('dayPassRecruitNum'),
        startItems: [
          for (final item in row.rows('initialItemData'))
            RaAnchorAmount(item.string('itemId'), item.integer('count')),
        ],
        milestones: [
          for (final milestone in _sortedBy(
            row.table('milestones').values,
            (milestone) => milestone.integer('targetPowerValue'),
          ))
            RaAnchorMilestone(
              target: milestone.integer('targetPowerValue'),
              choices: milestone.integer('choiceSlotCnt'),
              poolId: milestone.string('defaultPool'),
              // The table names a pool also where no refresh is allowed.
              refreshPoolId: milestone.flag('allowRefresh')
                  ? milestone.id('refreshPool')
                  : null,
            ),
        ],
        firstRewards: [
          if (rewards[id] case final reward?)
            ..._amounts(reward, 'rewardFirstItems'),
        ],
        factors: _factors(rewards[id], 'rewardNormalItems'),
        hardFactors: _factors(rewards[id], 'rewardHardItems'),
        grid: stories[id]?.strings('subStageIdList') ?? const [],
        startCells:
            stories[id]?.integers('initialSubStageIndexList') ?? const [],
        poolId: frontiers[id]?.id('subStagePoolId'),
        maxDifficulty: frontiers[id]?.integer('stageDifficultyMax') ?? 0,
        enemies: frontiers[id]?.strings('displayEnemyIdList') ?? const [],
        taskSlots: _sortedBy(
          [
            for (final slotId in row.strings('taskSlots'))
              if (slots[slotId] case final slot?)
                RaAnchorTaskSlot(
                  day: slot.integer('unlockDay'),
                  level: slot.integer('taskLevel'),
                  tasks: slot.flag('isFixed')
                      ? slot.strings('fixedTasks')
                      : const [],
                ),
          ],
          (slot) => slot.day,
        ),
        taskPool: {
          for (final poolId in row.strings('taskPool'))
            for (final task in taskPools[poolId]?.rows('taskWeights') ??
                const <RawRaAnchorRow>[])
              task.string('taskId'),
        }.toList(),
      ),
  ];
}

List<RaAnchorFactor> _factors(RawRaAnchorRow? row, String key) => [
      for (final MapEntry(key: id, :value)
          in row?.numbers(key).entries ?? const <MapEntry<String, num>>[])
        // The scenarios list the device with nothing.
        if (value > 0) RaAnchorFactor(id, value.toDouble()),
    ];

List<RaAnchorPlanLine> _planLines(RawRaAnchorBlock block) {
  final branches = {
    for (final MapEntry(:key, :value) in block.table('developmentData').entries)
      key: value.string('techType'),
  };
  return [
    for (final row in block.rows('developmentLineSegmentDatas'))
      if (branches[row.string('fromNodeId')] case final branch?)
        RaAnchorPlanLine(
          branch: branch,
          fromColumn: row.integer('fromAxisPosX'),
          fromRow: row.integer('fromAxisPosY'),
          toColumn: row.integer('toAxisPosX'),
          toRow: row.integer('toAxisPosY'),
        ),
  ];
}

List<RaAnchorMerit> _merits(RawRaAnchorBlock block) {
  final kinds = [
    for (final row in _sorted(block.table('achievementTypeData')))
      if (row.string('achievementType') case final kind when kind != 'ALL')
        kind,
  ];
  return _sortedBy(
    [
      for (final row in _sorted(block.table('achievementData')))
        RaAnchorMerit(
          id: row.string('id'),
          kind: row
                  .strings('achievementType')
                  .where((kind) => kind != 'ALL')
                  .firstOrNull ??
              '',
          name: _text(row, 'name'),
          text: _text(row, 'desc'),
          grade: row.integer('raritySortId'),
        ),
    ],
    (merit) => kinds.indexOf(merit.kind),
  );
}

List<RaAnchorScene> _scenes(RawRaAnchorBlock block) {
  final choices = block.table('eventChoiceData');
  final expeditions = block.table('eventExpeditionData');
  return [
    for (final row in block.table('eventSceneData').values)
      RaAnchorScene(
        id: row.string('sceneId'),
        title: _text(row, 'title'),
        text: _text(row, 'desc'),
        choices: [
          for (final id in row.strings('choiceIdList'))
            if (choices[id] case final choice?)
              if (expeditions[choice.string('expeditionId')] case final trip)
                RaAnchorChoice(
                  text: _text(choice, 'title'),
                  operators: trip?.integer('charCount') ?? 0,
                  profession: trip?.string('requiredProfession') ?? '',
                  elite: trip?.integer('minEliteRank') ?? 0,
                ),
        ],
      ),
  ];
}

/// The names of the groups of tasks in the tables that have them (CN, TW).
const _taskKinds = {
  '资源收集': 'resource',
  '資源收集': 'resource',
  '建造发展': 'build',
  '建造發展': 'build',
  '繁荣美观': 'prosperity',
  '繁榮美觀': 'prosperity',
  '探索挑战': 'explore',
  '探索挑戰': 'explore',
  '商业贸易': 'trade',
  '商業貿易': 'trade',
};

/// The tag around an item's name in a task, whose colour the game fills in.
final _openColor = RegExp(r'<color=#\{0\}>(.*?)</color>');

List<RaAnchorTask> _tasks(
  RawRaAnchorBlock block,
  Map<String, List<RaAnchorDropRow>> rewardPools,
) {
  final itemIds = block.table('itemExtraData').keys.toSet();
  return [
    for (final row in block.table('taskData').values)
      RaAnchorTask(
        id: row.string('taskId'),
        text: _text(row, 'taskBaseDesc')
            .replaceAllMapped(_openColor, (match) => match[1]!),
        kind: _taskKinds[_text(row, 'taskTypeDesc')] ?? '',
        level: row.integer('taskLevel'),
        difficulty: row.string('difficulty'),
        score: row.integer('powerValue'),
        deliveries: switch (row.string('taskType')) {
          // Items and how many of each, place by place. The second also
          // names a building, which is no item.
          'ITEM_DELIVERY' || 'OWN_TRAP_AND_DELIVER' => [
              for (final (index, count) in row.integers('intParams').indexed)
                if (row.strings('strParams').elementAtOrNull(index)
                    case final id? when itemIds.contains(id))
                  RaAnchorAmount(id, count),
            ],
          _ => const [],
        },
        rewards: [
          for (final id in row.strings('rewards'))
            if (rewardPools[id]?.isNotEmpty ?? false) id,
        ],
      ),
  ];
}

List<RaAnchorQuestLine> _quests(RawRaAnchorBlock block) {
  final nodes = block.row('mainMapData').table('nodes');
  final quests = _sorted(block.table('questData'));
  return [
    for (final line in _sorted(block.table('questLineData')))
      // The third kind moves people into the base and is not shown.
      if (const {'MAIN', 'SIDE'}.contains(line.string('questLineBadgeType')))
        RaAnchorQuestLine(
          id: line.string('questLineId'),
          title: _text(line, 'questLineTitle'),
          text: _text(line, 'questLineDesc'),
          isMain: line.string('questLineBadgeType') == 'MAIN',
          quests: [
            for (final quest in quests)
              if (quest.string('questLine') == line.string('questLineId') &&
                  quest.flag('isDisplay'))
                RaAnchorQuest(
                  title: _text(quest, 'questTitle'),
                  text: _text(quest, 'questDesc'),
                  goal: _text(quest, 'questTargetDesc'),
                  stageId:
                      nodes[quest.string('questRouteParam')]?.id('stageId'),
                ),
          ],
        ),
  ];
}

/// The shops in the order the stages first name them.
List<RaAnchorShop> _shops(RawRaAnchorBlock block) {
  final slots = block.table('shopDetailData');
  final kinds = <String, String>{};
  final stages = <String, List<RaAnchorShopStage>>{};
  for (final MapEntry(key: stageId, value: rows)
      in block.rowsById('stageShopListData').entries) {
    for (final row in rows) {
      final id = row.string('shopId');
      kinds[id] = row.string('shopType');
      (stages[id] ??= []).add(
        RaAnchorShopStage(
          stageId: stageId,
          shown: row.integer('displaySlot'),
          canRefresh: row.flag('canRefresh'),
        ),
      );
    }
  }
  return [
    for (final MapEntry(key: id, value: kind) in kinds.entries)
      if (slots[id] case final shop?)
        RaAnchorShop(
          id: id,
          kind: kind,
          slots: [
            for (final slot in _sortedBy(
              shop.rows('slotDataList'),
              (row) => row.integer('sortId'),
            ))
              RaAnchorShopSlot(
                slot.string('itemPoolId'),
                slot.decimal('priceModifier'),
              ),
          ],
          stages: stages[id]!,
        ),
  ];
}

/// The pools the slots of [shops] draw from. The table has a few more that no
/// shop uses.
Map<String, RaAnchorShopPool> _shopPools(
  RawRaAnchorBlock block,
  List<RaAnchorShop> shops,
) {
  final used = {
    for (final shop in shops)
      for (final slot in shop.slots) slot.poolId,
  };
  return {
    for (final MapEntry(:key, :value)
        in block.table('shopGoodPoolData').entries)
      if (used.contains(key))
        key: RaAnchorShopPool(
          weights: {
            for (final row in value.rows('normalItemList'))
              row.string('goodId'): row.integer('weight'),
          },
          guaranteed: [
            for (final row in value.rows('guaranteeItemList'))
              row.string('goodId'),
          ],
        ),
  };
}

List<RaAnchorGood> _shopGoods(
  RawRaAnchorBlock block,
  Map<String, RaAnchorShopPool> pools,
  Map<String, String> coins,
) {
  final used = {
    for (final pool in pools.values) ...[
      ...pool.weights.keys,
      ...pool.guaranteed,
    ],
  };
  return [
    for (final MapEntry(:key, :value) in block.table('shopGoodData').entries)
      if (used.contains(key)) _good(value, coins),
  ];
}

List<RaAnchorGood> _baseGoods(
  RawRaAnchorBlock block,
  Map<String, String> coins,
) {
  final extras = block.table('baseShopGoodExtraData');
  return [
    for (final MapEntry(:key, :value)
        in block.table('baseShopGoodData').entries)
      _good(
        value,
        coins,
        unlock: switch (extras[key]) {
          final extra? => _unlock(_text(extra, 'unlockDesc')),
          null => null,
        },
      ),
  ];
}

RaAnchorGood _good(
  RawRaAnchorRow row,
  Map<String, String> coins, {
  RaAnchorGoodUnlock? unlock,
}) =>
    RaAnchorGood(
      id: row.string('goodId'),
      itemId: row.string('itemId'),
      coinId: coins[row.string('coinType')] ?? row.string('coinType'),
      price: row.integer('value'),
      count: row.integer('count'),
      // -1 is how the table writes "no limit".
      stock: switch (row.integer('stock')) {
        < 0 => null,
        final stock => stock,
      },
      unlock: unlock,
    );

final _clearedStage = RegExp(r'^通[关關](RA-[A-Z0-9-]+)$');
final _baseLevel = RegExp(r'^基地等[级級](\d+)$');
final _meritCount = RegExp(r'^完成(\d+)[个個]成就$');

/// The table says what opens a good only in words; these are the three
/// sentences it has (CN, TW).
RaAnchorGoodUnlock? _unlock(String text) => text.isEmpty
    ? null
    : RaAnchorGoodUnlock(
        text: text,
        stageCode: _clearedStage.firstMatch(text)?[1],
        baseLevel: int.tryParse(_baseLevel.firstMatch(text)?[1] ?? ''),
        merits: int.tryParse(_meritCount.firstMatch(text)?[1] ?? ''),
      );

List<RaAnchorSellPrice> _sellPrices(
  RawRaAnchorBlock block,
  String table,
  Map<String, String> coins,
) =>
    [
      for (final row in block.table(table).values)
        RaAnchorSellPrice(
          itemId: row.string('itemId'),
          coinId:
              coins[row.string('sellCoinType')] ?? row.string('sellCoinType'),
          price: row.integer('sellVal'),
          count: row.integer('countInUnit'),
        ),
    ];

List<RaAnchorEnergy> _energy(RawRaAnchorBlock block) => [
      for (final row in block.table('electricTransferData').values)
        if (_energyRoles[row.string('calType')] case final role?)
          RaAnchorEnergy(
            itemId: row.string('itemId'),
            role: role,
            energy: role == RaAnchorEnergyRole.refiner
                ? num.tryParse(row.string('skillParam'))?.toInt() ?? 0
                : 0,
            factor: role == RaAnchorEnergyRole.amplifier
                ? double.tryParse(row.string('skillParam')) ?? 0
                : 0,
            materials: row.strings('supplyType'),
            rangeId: row.string('attackRange'),
            range: [
              for (final cell in row.row('attackRangeData').rows('grids'))
                (cell.integer('row'), cell.integer('col')),
            ],
            outputs: [
              for (final MapEntry(:key, :value)
                  in row.numbers('powerOutput').entries)
                RaAnchorFactor(key, value.toDouble()),
            ],
          ),
    ];

const _energyRoles = {
  'FUNCTION': RaAnchorEnergyRole.station,
  'SUPPLY': RaAnchorEnergyRole.supply,
  'ADDITION': RaAnchorEnergyRole.refiner,
  'AMPLIFY': RaAnchorEnergyRole.amplifier,
};
