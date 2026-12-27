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

  factory RawRogueTable.fromJson(Map<String, Object?> json) {
    final modules = rawMap(json['modules']);
    return RawRogueTable(
      topics: rawMapOf(json['topics'], RawRogueTopic.fromJson)
          .values
          .toList(growable: false),
      details: {
        for (final MapEntry(key: id, :value) in rawMap(json['details']).entries)
          id: RawRogueDetail.fromJson(rawMap(value), rawMap(modules[id])),
      },
    );
  }
}

/// [rawString] with real line breaks and without space around it: the CN table
/// escapes the breaks twice in many of its texts, which leaves a backslash and
/// an `n` after decoding, and texts of all regions end in breaks that a page
/// would draw as empty lines.
String rogueString(Map<String, Object?> json, String key) =>
    rawString(json, key).replaceAll(r'\n', '\n').trim();

String _string(Map<String, Object?> json, String key) => rogueString(json, key);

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
        id: _string(json, 'id'),
        name: _string(json, 'name'),
        line: _string(json, 'lineText'),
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
    this.modules = const {},
    this.lists = const {},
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

  /// `modules.<theme>`: the theme's own mechanics. No two themes have the
  /// same parts, so their normalizers read them.
  final Map<String, Object?> modules;

  /// The parts of the theme only its mechanics and the lists beside them read,
  /// as they are ([_listKeys]).
  final Map<String, Object?> lists;

  static const _listKeys = [
    'archiveComp',
    'capsuleDict',
    'challenges',
    'charBuffData',
    'detailConst',
    'exploreTools',
    'fusionData',
    'legacyItems',
    'monthSquad',
    'recruitTickets',
    'squadBuffData',
    'taskData',
    'traps',
    'upgradeTickets',
    'variationData',
  ];

  factory RawRogueDetail.fromJson(
    Map<String, Object?> json, [
    Map<String, Object?> modules = const {},
  ]) {
    final archive = rawMap(json['archiveComp']);
    final sceneKinds = <String, String>{};
    for (final entry in rawListOf(json['endingDetailList'], (row) => row)) {
      final scene = _string(entry, 'choiceSceneId');
      final kind = _string(entry, 'eventType');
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
              _string(rawMap(group), 'nodeType'),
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
      modules: modules,
      lists: {
        for (final key in _listKeys)
          if (json[key] case final value?) key: value,
      },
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
        id: _string(json, 'id'),
        name: _string(json, 'name'),
        description: _string(json, 'description'),
        isHidden: json['isHiddenZone'] == true,
      );
}

class RawRogueNodeType {
  const RawRogueNodeType({required this.name, required this.description});

  final String name;
  final String description;

  factory RawRogueNodeType.fromJson(Map<String, Object?> json) =>
      RawRogueNodeType(
        name: _string(json, 'name'),
        description: _string(json, 'description'),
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
        id: _string(json, 'id'),
        normalId: _string(json, 'linkedStageId'),
        levelId: _string(json, 'levelId'),
        levelVariants: rawStringList(json['levelReplaceIds']),
        code: _string(json, 'code'),
        name: _string(json, 'name'),
        description: _string(json, 'description'),
        eliteDescription: _string(json, 'eliteDesc'),
        isEmergency: _string(json, 'difficulty') == 'FOUR_STAR',
        bossId: _string(json, 'specialNodeId'),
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
        id: _string(json, 'id'),
        type: _string(json, 'type'),
        name: _string(json, 'name'),
        usage: _string(json, 'usage'),
        description: _string(json, 'description'),
        rarity: _string(json, 'rarity'),
        subType: _string(json, 'subType'),
        unlock: _string(json, 'unlockCondDesc'),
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
  const RawRogueArchiveRelic({required this.number});

  /// The number the archive prints (`001`).
  final String number;

  factory RawRogueArchiveRelic.fromJson(Map<String, Object?> json) =>
      RawRogueArchiveRelic(number: _string(json, 'orderId'));
}

class RawRogueRelicGrade {
  const RawRogueRelicGrade({required this.relicId, required this.grade});

  final String relicId;

  /// The difficulty grade this version starts at.
  final int grade;

  factory RawRogueRelicGrade.fromJson(Map<String, Object?> json) =>
      RawRogueRelicGrade(
        relicId: _string(json, 'relicId'),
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
        baseId: _string(json, 'normalBandId'),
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
    required this.growth,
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

  /// `bossValue`: by how many percent enemies grow per floor, 0 when they do
  /// not. Where the text of [summary] gives two numbers this is neither.
  final int growth;

  factory RawRogueDifficulty.fromJson(Map<String, Object?> json) {
    // An update of the theme may reword a rule; the last wording is the one
    // in effect.
    final rewordings = [
      for (final row in rawListOf(json['ruleDescReplacements'], (row) => row))
        if (_string(row, 'ruleDesc') case final rule when rule.isNotEmpty) rule,
    ];
    return RawRogueDifficulty(
      mode: _string(json, 'modeDifficulty'),
      grade: rawInt(json, 'grade'),
      name: _string(json, 'name'),
      subName: _string(json, 'subName'),
      rule: rewordings.lastOrNull ?? _string(json, 'ruleDesc'),
      summary: _string(json, 'addDesc'),
      scoreFactor: rawDouble(json, 'scoreFactor'),
      unlock: _string(json, 'unlockText'),
      growth: rawInt(json, 'bossValue'),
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
        mode: _string(json, 'modeId'),
        grade: rawInt(json, 'modeGrade'),
        predefinedId: _string(json, 'predefinedId'),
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
        id: _string(json, 'id'),
        name: _string(json, 'name'),
        description: _string(json, 'desc'),
        change: _string(json, 'changeEndingDesc'),
        bossId: _string(json, 'bossIconId'),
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
        endingId: _string(json, 'endingId'),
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
        name: _string(json, 'endbookName'),
        unlock: _string(json, 'unlockDesc'),
        sortId: rawInt(json, 'sortId'),
      );
}

class RawRogueScene {
  const RawRogueScene({
    required this.id,
    required this.title,
    required this.description,
    this.background = '',
  });

  final String id;
  final String title;
  final String description;

  /// The picture behind it, by its name in the story art.
  final String background;

  factory RawRogueScene.fromJson(Map<String, Object?> json) => RawRogueScene(
        id: _string(json, 'id'),
        title: _string(json, 'title'),
        description: _string(json, 'description'),
        background: _string(json, 'background'),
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
        id: _string(json, 'id'),
        title: _string(json, 'title'),
        description: _string(json, 'description'),
        lock: _string(json, 'lockedCoverDesc'),
        nextSceneId: _string(json, 'nextSceneId'),
        itemId: _string(rawMap(json['displayData']), 'itemId'),
      );
}

List<T> _valuesOf<T>(
  Object? value,
  T Function(Map<String, Object?> json) convert,
) =>
    [for (final row in rawMap(value).values) convert(rawMap(row))];
