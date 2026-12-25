import 'raw_helpers.dart';

class RawStageTable {
  const RawStageTable({
    this.stages = const {},
    this.sixStarRuneDescs = const {},
    this.tileInfo = const {},
    this.forceOpenTable = const {},
  });

  final Map<String, RawStageEntry> stages;

  /// `sixStarRuneData`: the text of each extra condition of the six-star
  /// stages, by rune id.
  final Map<String, String> sixStarRuneDescs;

  /// What the map tiles are, by tile key.
  final Map<String, RawTileInfo> tileInfo;

  /// The periods in which the listed zones are open every day.
  final Map<String, RawForceOpen> forceOpenTable;

  factory RawStageTable.fromJson(Map<String, Object?> json) {
    return RawStageTable(
      stages: rawMapOf(json['stages'], RawStageEntry.fromJson),
      sixStarRuneDescs: {
        for (final entry in rawMap(json['sixStarRuneData']).entries)
          entry.key: rawString(rawMap(entry.value), 'runeDesc'),
      },
      tileInfo: rawMapOf(json['tileInfo'], RawTileInfo.fromJson),
      forceOpenTable: rawMapOf(json['forceOpenTable'], RawForceOpen.fromJson),
    );
  }
}

class RawTileInfo {
  const RawTileInfo({
    required this.name,
    this.description = '',
    this.isFunctional = false,
  });

  final String name;
  final String description;

  /// Whether the tile does something.
  final bool isFunctional;

  factory RawTileInfo.fromJson(Map<String, Object?> json) {
    return RawTileInfo(
      name: rawString(json, 'name'),
      description: rawString(json, 'description'),
      isFunctional: json['isFunctional'] == true,
    );
  }
}

class RawForceOpen {
  const RawForceOpen({
    required this.id,
    required this.startTime,
    required this.endTime,
    this.forceOpenList = const [],
  });

  final String id;

  /// Epoch seconds.
  final int startTime;
  final int endTime;

  /// Zone ids.
  final List<String> forceOpenList;

  factory RawForceOpen.fromJson(Map<String, Object?> json) {
    return RawForceOpen(
      id: rawString(json, 'id'),
      startTime: rawInt(json, 'startTime'),
      endTime: rawInt(json, 'endTime'),
      forceOpenList: rawStringList(json['forceOpenList']),
    );
  }
}

class RawStageEntry {
  const RawStageEntry({
    required this.stageId,
    this.code,
    this.stageType = '',
    this.difficulty = '',
    this.diffGroup = '',
    this.levelId,
    this.zoneId = '',
    this.name,
    this.description,
    this.dangerLevel,
    this.apCost = 0,
    this.bossMark = false,
    this.displayDetailRewards = const [],
    this.expGain = 0,
    this.goldGain = 0,
    this.hardStagedId,
    this.sixStarStageId,
    this.advancedRuneIds = const [],
  });

  final String stageId;
  final String? code;

  /// `MAIN`, `ACTIVITY`, `CLIMB_TOWER`, `SUB`, `DAILY`, `CAMPAIGN`, ...
  final String stageType;

  /// `NORMAL`, `FOUR_STAR` (Challenge Mode, ids ending in `#f#`) or
  /// `SIX_STAR`.
  final String difficulty;

  /// `NONE`, `NORMAL`, `TOUGH`, `EASY` or `ALL` (the Adverse/Standard split of
  /// later mainline episodes).
  final String diffGroup;

  /// Path of the stage's level file under `gamedata/levels`, such as
  /// `Obt/Main/level_main_01-07`; null for story-only stages. Challenge Mode
  /// stages share the level of their normal stage.
  final String? levelId;
  final String zoneId;
  final String? name;
  final String? description;
  final String? dangerLevel;
  final int apCost;
  final bool bossMark;
  final List<RawStageReward> displayDetailRewards;
  final int expGain;
  final int goldGain;

  /// The stage's Challenge Mode stage (upstream spells it `hardStagedId`).
  final String? hardStagedId;

  /// The stage's six-star variant.
  final String? sixStarStageId;

  /// For a six-star stage: `advancedRuneIdList1` then `advancedRuneIdList2`,
  /// the extra conditions the player picks from.
  final List<String> advancedRuneIds;

  factory RawStageEntry.fromJson(Map<String, Object?> json) {
    final dropInfo = rawMap(json['stageDropInfo']);
    return RawStageEntry(
      stageId: rawString(json, 'stageId'),
      code: json['code'] as String?,
      stageType: rawString(json, 'stageType'),
      difficulty: rawString(json, 'difficulty'),
      diffGroup: rawString(json, 'diffGroup'),
      levelId: rawOptString(json, 'levelId'),
      zoneId: rawString(json, 'zoneId'),
      name: rawOptString(json, 'name'),
      description: rawOptString(json, 'description'),
      dangerLevel: rawOptString(json, 'dangerLevel'),
      apCost: rawInt(json, 'apCost'),
      bossMark: rawBool(json, 'bossMark'),
      displayDetailRewards: rawListOf(
        dropInfo['displayDetailRewards'],
        RawStageReward.fromJson,
      ),
      expGain: rawInt(json, 'expGain'),
      goldGain: rawInt(json, 'goldGain'),
      hardStagedId: rawOptString(json, 'hardStagedId'),
      sixStarStageId: rawOptString(json, 'sixStarStageId'),
      advancedRuneIds: [
        ...rawStringList(json['advancedRuneIdList1']),
        ...rawStringList(json['advancedRuneIdList2']),
      ],
    );
  }
}

class RawStageReward {
  const RawStageReward({
    required this.type,
    required this.id,
    required this.dropType,
    required this.occPercent,
  });

  /// `MATERIAL`, `CHAR`, `CARD_EXP`, `DIAMOND`, `FURN`, ...
  final String type;
  final String id;

  /// `ONCE`, `NORMAL`, `ADDITIONAL`, `COMPLETE`, `SPECIAL`, ...
  final String dropType;

  /// `ALWAYS`, `ALMOST`, `USUAL`, `OFTEN`, `SOMETIMES`: a frequency label,
  /// not a rate.
  final String occPercent;

  factory RawStageReward.fromJson(Map<String, Object?> json) {
    return RawStageReward(
      type: rawString(json, 'type'),
      id: rawString(json, 'id'),
      dropType: rawString(json, 'dropType'),
      occPercent: rawString(json, 'occPercent'),
    );
  }
}
