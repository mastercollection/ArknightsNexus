import 'raw_helpers.dart';

/// `roguelike_topic_table.json`: the Integrated Strategies themes. Only what
/// the guide shows is read. Upstream gives an empty map as `[]`, leaves out
/// what a theme does not use and adds parts with every theme, so a missing
/// or odd field reads as empty.
class RawRogueTable {
  const RawRogueTable({required this.topics, required this.details});

  /// In the table's order.
  final List<RawRogueTopic> topics;

  /// By theme id (`rogue_1`).
  final Map<String, RawRogueDetail> details;

  factory RawRogueTable.fromJson(Map<String, Object?> json) => RawRogueTable(
        topics: rawMapOf(json['topics'], RawRogueTopic.fromJson)
            .values
            .toList(growable: false),
        details: rawMapOf(json['details'], RawRogueDetail.fromJson),
      );
}

class RawRogueTopic {
  const RawRogueTopic({
    required this.id,
    required this.name,
    required this.line,
    required this.startTime,
  });

  final String id;
  final String name;
  final String line;
  final int startTime;

  factory RawRogueTopic.fromJson(Map<String, Object?> json) => RawRogueTopic(
        id: rawString(json, 'id'),
        name: rawString(json, 'name'),
        line: rawString(json, 'lineText'),
        startTime: rawInt(json, 'startTime'),
      );
}

class RawRogueDetail {
  const RawRogueDetail({
    required this.zones,
    required this.nodeTypes,
    required this.floorNodeTypes,
    required this.stages,
    required this.items,
    required this.stageSwaps,
    required this.archiveRelics,
    required this.relicGrades,
    required this.bands,
    required this.difficulties,
    required this.starts,
    required this.endings,
    required this.endbook,
    required this.scenes,
    required this.choices,
    required this.sceneKinds,
  });

  final List<RawRogueZone> zones;

  /// By node type (`BATTLE_NORMAL`).
  final Map<String, RawRogueNodeType> nodeTypes;

  /// The node types a zone's random nodes can become, by zone id.
  final Map<String, List<String>> floorNodeTypes;
  final List<RawRogueStage> stages;

  /// By item id: collectibles, squads, resources and more.
  final Map<String, RawRogueItem> items;
  final List<RawRogueSwap> stageSwaps;

  /// The collectible archive, by relic id.
  final Map<String, RawRogueArchiveRelic> archiveRelics;

  /// The versions of one relic by difficulty, one list per relic.
  final List<List<RawRogueRelicGrade>> relicGrades;

  /// By squad id.
  final Map<String, RawRogueBand> bands;
  final List<RawRogueDifficulty> difficulties;
  final List<RawRogueStart> starts;
  final List<RawRogueEnding> endings;
  final List<RawRogueEndbook> endbook;
  final List<RawRogueScene> scenes;
  final List<RawRogueChoice> choices;

  /// The node type the run summary files an opening scene under, by scene
  /// id; most scenes are not listed.
  final Map<String, String> sceneKinds;

  factory RawRogueDetail.fromJson(Map<String, Object?> json) {
    final archive = rawMap(json['archiveComp']);
    final sceneKinds = <String, String>{};
    for (final entry in rawListOf(json['endingDetailList'], (row) => row)) {
      final scene = rawString(entry, 'choiceSceneId');
      final kind = rawString(entry, 'eventType');
      if (scene.isNotEmpty && kind.isNotEmpty) {
        sceneKinds[scene] = kind;
      }
    }
    return RawRogueDetail(
      zones: _valuesOf(json['zones'], RawRogueZone.fromJson),
      nodeTypes: rawMapOf(json['nodeTypeData'], RawRogueNodeType.fromJson),
      floorNodeTypes: {
        for (final MapEntry(key: zoneId, value: roll)
            in rawMap(json['rollNodeData']).entries)
          zoneId: [
            for (final group in rawMap(rawMap(roll)['groups']).values)
              rawString(rawMap(group), 'nodeType'),
          ],
      },
      stages: _valuesOf(json['stages'], RawRogueStage.fromJson),
      items: rawMapOf(json['items'], RawRogueItem.fromJson),
      stageSwaps: [
        for (final MapEntry(key: itemId, value: relic)
            in rawMap(json['relics']).entries)
          for (final buff in rawListOf(rawMap(relic)['buffs'], (row) => row))
            if (buff['key'] == 'change_stage')
              RawRogueSwap.fromBlackboard(
                itemId,
                rawListOf(buff['blackboard'], RawBlackboard.fromJson),
              ),
      ],
      archiveRelics: rawMapOf(
        rawMap(archive['relic'])['relic'],
        RawRogueArchiveRelic.fromJson,
      ),
      relicGrades: _valuesOf(
        json['difficultyUpgradeRelicGroups'],
        (group) => rawListOf(group['relicData'], RawRogueRelicGrade.fromJson),
      ),
      bands: rawMapOf(json['bandRef'], RawRogueBand.fromJson),
      difficulties:
          rawListOf(json['difficulties'], RawRogueDifficulty.fromJson),
      starts: rawListOf(json['init'], RawRogueStart.fromJson),
      endings: _valuesOf(json['endings'], RawRogueEnding.fromJson),
      endbook: _valuesOf(
        rawMap(archive['endbook'])['endbook'],
        RawRogueEndbook.fromJson,
      ),
      scenes: _valuesOf(json['choiceScenes'], RawRogueScene.fromJson),
      choices: _valuesOf(json['choices'], RawRogueChoice.fromJson),
      sceneKinds: sceneKinds,
    );
  }
}

class RawRogueZone {
  const RawRogueZone({
    required this.id,
    required this.name,
    required this.description,
    required this.isHidden,
  });

  final String id;
  final String name;
  final String description;
  final bool isHidden;

  factory RawRogueZone.fromJson(Map<String, Object?> json) => RawRogueZone(
        id: rawString(json, 'id'),
        name: rawString(json, 'name'),
        description: rawString(json, 'description'),
        isHidden: json['isHiddenZone'] == true,
      );
}

class RawRogueNodeType {
  const RawRogueNodeType({required this.name, required this.description});

  final String name;
  final String description;

  factory RawRogueNodeType.fromJson(Map<String, Object?> json) =>
      RawRogueNodeType(
        name: rawString(json, 'name'),
        description: rawString(json, 'description'),
      );
}

class RawRogueStage {
  const RawRogueStage({
    required this.id,
    required this.normalId,
    required this.levelId,
    required this.levelVariants,
    required this.code,
    required this.name,
    required this.description,
    required this.eliteDescription,
    required this.isEmergency,
    required this.bossId,
  });

  final String id;

  /// The normal operation of an emergency one; empty on any other.
  final String normalId;
  final String levelId;

  /// Level files the game may load instead of [levelId].
  final List<String> levelVariants;
  final String code;
  final String name;
  final String description;

  /// What makes the emergency operation harder.
  final String eliteDescription;
  final bool isEmergency;

  /// The boss an ending names (`boss_skzlwy`); empty on any other operation.
  final String bossId;

  factory RawRogueStage.fromJson(Map<String, Object?> json) => RawRogueStage(
        id: rawString(json, 'id'),
        normalId: rawString(json, 'linkedStageId'),
        levelId: rawString(json, 'levelId'),
        levelVariants: rawStringList(json['levelReplaceIds']),
        code: rawString(json, 'code'),
        name: rawString(json, 'name'),
        description: rawString(json, 'description'),
        eliteDescription: rawString(json, 'eliteDesc'),
        isEmergency: rawString(json, 'difficulty') == 'FOUR_STAR',
        bossId: rawString(json, 'specialNodeId'),
      );
}

class RawRogueItem {
  const RawRogueItem({
    required this.id,
    required this.type,
    required this.name,
    required this.usage,
    required this.description,
    required this.rarity,
    required this.subType,
    required this.unlock,
  });

  final String id;

  /// `RELIC`, `BAND`, `GOLD`, ...
  final String type;
  final String name;

  /// What the item does.
  final String usage;

  /// Its flavour text.
  final String description;

  /// `NORMAL`, `RARE`, `SUPER_RARE` or `NONE`.
  final String rarity;

  /// `CURSE`, `SECRET` or `NONE`.
  final String subType;
  final String unlock;

  factory RawRogueItem.fromJson(Map<String, Object?> json) => RawRogueItem(
        id: rawString(json, 'id'),
        type: rawString(json, 'type'),
        name: rawString(json, 'name'),
        usage: rawString(json, 'usage'),
        description: rawString(json, 'description'),
        rarity: rawString(json, 'rarity'),
        subType: rawString(json, 'subType'),
        unlock: rawString(json, 'unlockCondDesc'),
      );
}

/// An item that replaces one operation of the run by another.
class RawRogueSwap {
  const RawRogueSwap({
    required this.itemId,
    required this.from,
    required this.to,
  });

  final String itemId;
  final String from;
  final String to;

  factory RawRogueSwap.fromBlackboard(
    String itemId,
    List<RawBlackboard> blackboard,
  ) {
    final values = {for (final entry in blackboard) entry.key: entry.valueStr};
    return RawRogueSwap(
      itemId: itemId,
      from: values['from'] ?? '',
      to: values['to'] ?? '',
    );
  }
}

class RawRogueArchiveRelic {
  const RawRogueArchiveRelic({required this.sortId, required this.number});

  final int sortId;

  /// The number the archive prints (`001`).
  final String number;

  factory RawRogueArchiveRelic.fromJson(Map<String, Object?> json) =>
      RawRogueArchiveRelic(
        sortId: rawInt(json, 'relicSortId'),
        number: rawString(json, 'orderId'),
      );
}

class RawRogueRelicGrade {
  const RawRogueRelicGrade({required this.relicId, required this.grade});

  final String relicId;

  /// The difficulty grade this version starts at.
  final int grade;

  factory RawRogueRelicGrade.fromJson(Map<String, Object?> json) =>
      RawRogueRelicGrade(
        relicId: rawString(json, 'relicId'),
        grade: rawInt(json, 'equivalentGrade'),
      );
}

class RawRogueBand {
  const RawRogueBand({required this.level, required this.baseId});

  final int level;

  /// The squad this one is an upgrade of; its own id on a base squad.
  final String baseId;

  factory RawRogueBand.fromJson(Map<String, Object?> json) => RawRogueBand(
        level: rawInt(json, 'bandLevel'),
        baseId: rawString(json, 'normalBandId'),
      );
}

class RawRogueDifficulty {
  const RawRogueDifficulty({
    required this.mode,
    required this.grade,
    required this.name,
    required this.subName,
    required this.rule,
    required this.summary,
    required this.scoreFactor,
    required this.unlock,
  });

  /// `EASY`, `NORMAL`, `MONTH_TEAM` or `CHALLENGE`.
  final String mode;
  final int grade;
  final String name;
  final String subName;

  /// What this grade adds.
  final String rule;

  /// What holds at this grade in total.
  final String summary;
  final double scoreFactor;
  final String unlock;

  factory RawRogueDifficulty.fromJson(Map<String, Object?> json) {
    // An update of the theme may reword a rule; the last wording is the one
    // in effect.
    final rewordings = [
      for (final row in rawListOf(json['ruleDescReplacements'], (row) => row))
        if (rawString(row, 'ruleDesc') case final rule when rule.isNotEmpty)
          rule,
    ];
    return RawRogueDifficulty(
      mode: rawString(json, 'modeDifficulty'),
      grade: rawInt(json, 'grade'),
      name: rawString(json, 'name'),
      subName: rawString(json, 'subName'),
      rule: rewordings.lastOrNull ?? rawString(json, 'ruleDesc'),
      summary: rawString(json, 'addDesc'),
      scoreFactor: rawDouble(json, 'scoreFactor'),
      unlock: rawString(json, 'unlockText'),
    );
  }
}

/// What a run starts with.
class RawRogueStart {
  const RawRogueStart({
    required this.mode,
    required this.grade,
    required this.predefinedId,
    required this.hp,
    required this.maxHp,
    required this.hope,
    required this.gold,
    required this.squadCapacity,
    required this.shield,
    required this.key,
  });

  final String mode;
  final int grade;

  /// The monthly squad or challenge this start belongs to; empty on a
  /// regular run.
  final String predefinedId;
  final int hp;
  final int maxHp;
  final int hope;
  final int gold;
  final int squadCapacity;
  final int shield;
  final int key;

  factory RawRogueStart.fromJson(Map<String, Object?> json) => RawRogueStart(
        mode: rawString(json, 'modeId'),
        grade: rawInt(json, 'modeGrade'),
        predefinedId: rawString(json, 'predefinedId'),
        hp: rawInt(json, 'initialHp'),
        maxHp: rawInt(json, 'initialMaxHp'),
        hope: rawInt(json, 'initialPopulation'),
        gold: rawInt(json, 'initialGold'),
        squadCapacity: rawInt(json, 'initialSquadCapacity'),
        shield: rawInt(json, 'initialShield'),
        key: rawInt(json, 'initialKey'),
      );
}

class RawRogueEnding {
  const RawRogueEnding({
    required this.id,
    required this.name,
    required this.description,
    required this.change,
    required this.bossId,
    required this.priority,
  });

  final String id;
  final String name;
  final String description;

  /// What the game says when a run turns to this ending.
  final String change;

  /// [RawRogueStage.bossId] of its last operation; empty when not given.
  final String bossId;
  final int priority;

  factory RawRogueEnding.fromJson(Map<String, Object?> json) => RawRogueEnding(
        id: rawString(json, 'id'),
        name: rawString(json, 'name'),
        description: rawString(json, 'desc'),
        change: rawString(json, 'changeEndingDesc'),
        bossId: rawString(json, 'bossIconId'),
        priority: rawInt(json, 'priority'),
      );
}

/// The stories an ending unlocks in the archive.
class RawRogueEndbook {
  const RawRogueEndbook({
    required this.endingId,
    required this.sortId,
    required this.entries,
  });

  final String endingId;
  final int sortId;
  final List<RawRogueEndbookEntry> entries;

  factory RawRogueEndbook.fromJson(Map<String, Object?> json) =>
      RawRogueEndbook(
        endingId: rawString(json, 'endingId'),
        sortId: rawInt(json, 'sortId'),
        entries: rawListOf(
          json['clientEndbookItemDatas'],
          RawRogueEndbookEntry.fromJson,
        ),
      );
}

class RawRogueEndbookEntry {
  const RawRogueEndbookEntry({
    required this.name,
    required this.unlock,
    required this.sortId,
  });

  final String name;
  final String unlock;
  final int sortId;

  factory RawRogueEndbookEntry.fromJson(Map<String, Object?> json) =>
      RawRogueEndbookEntry(
        name: rawString(json, 'endbookName'),
        unlock: rawString(json, 'unlockDesc'),
        sortId: rawInt(json, 'sortId'),
      );
}

class RawRogueScene {
  const RawRogueScene({
    required this.id,
    required this.title,
    required this.description,
  });

  final String id;
  final String title;
  final String description;

  factory RawRogueScene.fromJson(Map<String, Object?> json) => RawRogueScene(
        id: rawString(json, 'id'),
        title: rawString(json, 'title'),
        description: rawString(json, 'description'),
      );
}

class RawRogueChoice {
  const RawRogueChoice({
    required this.id,
    required this.title,
    required this.description,
    required this.lock,
    required this.nextSceneId,
    required this.itemId,
  });

  final String id;
  final String title;

  /// What the choice does.
  final String description;

  /// Shown instead while the choice cannot be taken.
  final String lock;
  final String nextSceneId;

  /// The item its badge shows; empty when there is none.
  final String itemId;

  factory RawRogueChoice.fromJson(Map<String, Object?> json) => RawRogueChoice(
        id: rawString(json, 'id'),
        title: rawString(json, 'title'),
        description: rawString(json, 'description'),
        lock: rawString(json, 'lockedCoverDesc'),
        nextSceneId: rawString(json, 'nextSceneId'),
        itemId: rawString(rawMap(json['displayData']), 'itemId'),
      );
}

List<T> _valuesOf<T>(
  Object? value,
  T Function(Map<String, Object?> json) convert,
) =>
    [for (final row in rawMap(value).values) convert(rawMap(row))];
