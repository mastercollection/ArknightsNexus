import 'raw_helpers.dart';

/// The parts of `climb_tower_table.json` (Stationary Security Service) the
/// tower pack reads.
class RawTowerTable {
  const RawTowerTable({
    this.towers = const {},
    this.levels = const {},
    this.tacticalBuffs = const {},
    this.mainCards = const {},
    this.subCards = const {},
    this.curseCards = const {},
    this.seasons = const {},
    this.missions = const {},
    this.missionGroups = const {},
    this.detailConst = const RawTowerConst(),
  });

  final Map<String, RawTower> towers;
  final Map<String, RawTowerLevel> levels;
  final Map<String, RawTowerBuff> tacticalBuffs;
  final Map<String, RawTowerCard> mainCards;
  final Map<String, RawTowerCard> subCards;
  final Map<String, RawTowerCard> curseCards;
  final Map<String, RawTowerSeason> seasons;
  final Map<String, RawTowerMission> missions;

  /// Mission ids in the game's order, by group id, which is a season's id.
  final Map<String, List<String>> missionGroups;
  final RawTowerConst detailConst;

  factory RawTowerTable.fromJson(Map<String, Object?> json) {
    return RawTowerTable(
      towers: rawMapOf(json['towers'], RawTower.fromJson),
      levels: rawMapOf(json['levels'], RawTowerLevel.fromJson),
      tacticalBuffs: rawMapOf(json['tacticalBuffs'], RawTowerBuff.fromJson),
      mainCards: rawMapOf(json['mainCards'], RawTowerCard.fromJson),
      subCards: rawMapOf(json['subCards'], RawTowerCard.fromJson),
      curseCards: rawMapOf(json['curseCards'], RawTowerCard.fromJson),
      seasons: rawMapOf(json['seasonInfos'], RawTowerSeason.fromJson),
      missions: rawMapOf(json['missionData'], RawTowerMission.fromJson),
      missionGroups: rawMapOf(
        json['missionGroup'],
        (group) => rawStringList(group['missionIds']),
      ),
      detailConst: RawTowerConst.fromJson(rawMap(json['detailConst'])),
    );
  }
}

class RawTower {
  const RawTower({
    required this.id,
    this.sortId = 0,
    this.name = '',
    this.subName = '',
    this.desc = '',
    this.towerType = '',
    this.levels = const [],
    this.hardLevels = const [],
    this.taskInfo = const [],
    this.bossId,
    this.cardId,
    this.curseCardIds = const [],
    this.dangerDesc = '',
    this.hardModeDesc = '',
  });

  final String id;
  final int sortId;
  final String name;

  /// Who asked for the service.
  final String subName;
  final String desc;

  /// `TRAINING` or `NORMAL`.
  final String towerType;

  /// Level ids, lowest floor first.
  final List<String> levels;

  /// The same floors under emergency conditions.
  final List<String> hardLevels;
  final List<RawTowerTask> taskInfo;
  final String? bossId;
  final String? cardId;

  /// The table repeats an id once per copy in the deck.
  final List<String> curseCardIds;
  final String dangerDesc;
  final String hardModeDesc;

  factory RawTower.fromJson(Map<String, Object?> json) {
    return RawTower(
      id: rawString(json, 'id'),
      sortId: rawInt(json, 'sortId'),
      name: rawString(json, 'name'),
      subName: rawString(json, 'subName'),
      desc: rawString(json, 'desc'),
      towerType: rawString(json, 'towerType'),
      levels: rawStringList(json['levels']),
      hardLevels: rawStringList(json['hardLevels']),
      taskInfo: rawListOf(json['taskInfo'], RawTowerTask.fromJson),
      bossId: rawOptString(json, 'bossId'),
      cardId: rawOptString(json, 'cardId'),
      curseCardIds: rawStringList(json['curseCardIds']),
      dangerDesc: rawString(json, 'dangerDesc'),
      hardModeDesc: rawString(json, 'hardModeDesc'),
    );
  }
}

/// A one-time reward for reaching a floor.
class RawTowerTask {
  const RawTowerTask({this.levelNum = 0, this.rewards = const []});

  final int levelNum;
  final List<RawTowerItem> rewards;

  factory RawTowerTask.fromJson(Map<String, Object?> json) {
    return RawTowerTask(
      levelNum: rawInt(json, 'levelNum'),
      rewards: rawListOf(json['rewards'], RawTowerItem.fromJson),
    );
  }
}

/// `{id, count, type}`.
class RawTowerItem {
  const RawTowerItem({required this.id, this.count = 0, this.type = ''});

  final String id;
  final int count;
  final String type;

  factory RawTowerItem.fromJson(Map<String, Object?> json) {
    return RawTowerItem(
      id: rawString(json, 'id'),
      count: rawInt(json, 'count'),
      type: rawString(json, 'type'),
    );
  }
}

class RawTowerLevel {
  const RawTowerLevel({
    required this.id,
    this.layerNum = 0,
    this.code = '',
    this.name = '',
    this.desc = '',
    this.levelType = '',
    this.drops = const [],
  });

  /// Also the stage's id in `stage_table`.
  final String id;
  final int layerNum;
  final String code;
  final String name;

  /// Opens with the floor's danger level as a coloured line.
  final String desc;

  /// `NORMAL`, `HIGHLEVEL` or `BOSS`.
  final String levelType;
  final List<RawTowerDrop> drops;

  factory RawTowerLevel.fromJson(Map<String, Object?> json) {
    final drops = rawMapOf(
      rawMap(json['dropInfo'])['displayDropInfo'],
      RawTowerDrop.fromJson,
    );
    return RawTowerLevel(
      id: rawString(json, 'id'),
      layerNum: rawInt(json, 'layerNum'),
      code: rawString(json, 'code'),
      name: rawString(json, 'name'),
      desc: rawString(json, 'desc'),
      levelType: rawString(json, 'levelType'),
      drops: drops.values.toList(),
    );
  }
}

class RawTowerDrop {
  const RawTowerDrop({
    required this.itemId,
    this.minCount = 0,
    this.maxCount = 0,
  });

  final String itemId;
  final int minCount;
  final int maxCount;

  factory RawTowerDrop.fromJson(Map<String, Object?> json) {
    return RawTowerDrop(
      itemId: rawString(json, 'itemId'),
      minCount: rawInt(json, 'minCount'),
      maxCount: rawInt(json, 'maxCount'),
    );
  }
}

/// What one class's tactical equipment does.
class RawTowerBuff {
  const RawTowerBuff({
    this.desc = '',
    this.profession = '',
    this.buffType = '',
    this.isDefaultActive = false,
    this.sortId = 0,
  });

  final String desc;

  /// `PIONEER`, `WARRIOR`, ... as `character_table` writes a class.
  final String profession;

  /// `A` or `B`.
  final String buffType;
  final bool isDefaultActive;
  final int sortId;

  factory RawTowerBuff.fromJson(Map<String, Object?> json) {
    return RawTowerBuff(
      desc: rawString(json, 'desc'),
      profession: rawString(json, 'profession'),
      buffType: rawString(json, 'buffType'),
      isDefaultActive: json['isDefaultActive'] == true,
      sortId: rawInt(json, 'sortId'),
    );
  }
}

/// A main, sub or curse card; the fields a kind lacks stay empty.
class RawTowerCard {
  const RawTowerCard({
    required this.id,
    this.type = '',
    this.linkedTowerId,
    this.sortId = 0,
    this.name = '',
    this.desc = '',
    this.subCardIds = const [],
  });

  final String id;

  /// `SEASON` or `TOWER`; only main cards have it.
  final String type;
  final String? linkedTowerId;
  final int sortId;
  final String name;
  final String desc;
  final List<String> subCardIds;

  factory RawTowerCard.fromJson(Map<String, Object?> json) {
    return RawTowerCard(
      id: rawString(json, 'id'),
      type: rawString(json, 'type'),
      linkedTowerId: rawOptString(json, 'linkedTowerId'),
      sortId: rawInt(json, 'sortId'),
      name: rawString(json, 'name'),
      desc: rawString(json, 'desc'),
      subCardIds: rawStringList(json['subCardIds']),
    );
  }
}

class RawTowerSeason {
  const RawTowerSeason({
    required this.id,
    this.name = '',
    this.seasonNum = 0,
    this.startTs = 0,
    this.endTs = 0,
    this.towers = const [],
    this.seasonCards = const [],
    this.replicatedTowers = const [],
  });

  final String id;
  final String name;
  final int seasonNum;
  final int startTs;
  final int endTs;
  final List<String> towers;
  final List<String> seasonCards;

  /// Those of [towers] an earlier season had already.
  final List<String> replicatedTowers;

  factory RawTowerSeason.fromJson(Map<String, Object?> json) {
    return RawTowerSeason(
      id: rawString(json, 'id'),
      name: rawString(json, 'name'),
      seasonNum: rawInt(json, 'seasonNum'),
      startTs: rawInt(json, 'startTs'),
      endTs: rawInt(json, 'endTs'),
      towers: rawStringList(json['towers']),
      seasonCards: rawStringList(json['seasonCards']),
      replicatedTowers: rawStringList(json['replicatedTowers']),
    );
  }
}

class RawTowerMission {
  const RawTowerMission({
    required this.id,
    this.sortId = 0,
    this.description = '',
    this.missionGroup = '',
    this.rewards = const [],
  });

  final String id;
  final int sortId;
  final String description;

  /// The season's id.
  final String missionGroup;
  final List<RawTowerItem> rewards;

  factory RawTowerMission.fromJson(Map<String, Object?> json) {
    return RawTowerMission(
      id: rawString(json, 'id'),
      sortId: rawInt(json, 'sortId'),
      description: rawString(json, 'description'),
      missionGroup: rawString(json, 'missionGroup'),
      rewards: rawListOf(json['rewards'], RawTowerItem.fromJson),
    );
  }
}

/// `detailConst`: limits of the mode and a few of its texts.
class RawTowerConst {
  const RawTowerConst({
    this.lowerItemId = '',
    this.lowerItemLimit = 0,
    this.higherItemId = '',
    this.higherItemLimit = 0,
    this.firstClearTaskDesc = '',
    this.subCardObtainDesc = '',
  });

  final String lowerItemId;
  final int lowerItemLimit;
  final String higherItemId;
  final int higherItemLimit;

  /// With `{0}` for the floor.
  final String firstClearTaskDesc;
  final String subCardObtainDesc;

  factory RawTowerConst.fromJson(Map<String, Object?> json) {
    return RawTowerConst(
      lowerItemId: rawString(json, 'lowerItemId'),
      lowerItemLimit: rawInt(json, 'lowerItemLimit'),
      higherItemId: rawString(json, 'higherItemId'),
      higherItemLimit: rawInt(json, 'higherItemLimit'),
      firstClearTaskDesc: rawString(json, 'firstClearTaskDesc'),
      subCardObtainDesc: rawString(json, 'subCardObtainDesc'),
    );
  }
}

/// `enemy_handbook_table.json`: enemy id to name, for the bosses.
Map<String, String> rawTowerEnemyNames(Map<String, Object?> handbook) {
  return rawMapOf(
    handbook['enemyData'],
    (enemy) => rawString(enemy, 'name').trim(),
  );
}
