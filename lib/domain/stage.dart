/// A stage as the stage list shows it, from `stage_table` and `zone_table`.
class StageSummary {
  const StageSummary({
    required this.stageId,
    required this.code,
    required this.name,
    required this.zoneId,
    this.zoneName,
    this.zoneType,
    required this.stageType,
    required this.difficulty,
    required this.diffGroup,
    this.levelId,
    required this.apCost,
    this.dangerLevel,
    this.bossMark = false,
    this.description,
    this.rewards = const [],
    this.expGain = 0,
    this.goldGain = 0,
    this.hardStageId,
    this.sixStarStageId,
    this.sixStarRules = const [],
  });

  final String stageId;
  final String code;
  final String name;
  final String zoneId;

  /// Such as `Episode 1 Evil Time Part 2`; null when the zone is unknown.
  final String? zoneName;

  /// `MAINLINE`, `ACTIVITY`, `SIDESTORY`, `WEEKLY`, `CAMPAIGN`, ...; null
  /// when the zone is unknown.
  final String? zoneType;
  final String stageType;
  final String difficulty;
  final String diffGroup;

  /// Null for stages without a battle (story-only stages); they have no
  /// [StageDetail].
  final String? levelId;
  final int apCost;
  final String? dangerLevel;
  final bool bossMark;

  /// The briefing, with the game's `<@...>` markup.
  final String? description;
  final List<StageReward> rewards;

  /// EXP and LMD a clear gives.
  final int expGain;
  final int goldGain;

  /// The Challenge Mode stage of this stage, when it has one.
  final String? hardStageId;

  /// Its six-star variant (the later mainline episodes), when it has one.
  final String? sixStarStageId;

  /// For a six-star stage: the texts of the extra conditions the player
  /// picks from, first group first.
  final List<String> sixStarRules;

  /// Whether this is a Challenge Mode stage, which shares the level of its
  /// normal stage.
  bool get isChallengeMode => difficulty == 'FOUR_STAR';

  factory StageSummary.fromJson(Map<String, Object?> json) {
    return StageSummary(
      stageId: json['stageId'] as String,
      code: json['code'] as String,
      name: json['name'] as String,
      zoneId: json['zoneId'] as String,
      zoneName: json['zoneName'] as String?,
      zoneType: json['zoneType'] as String?,
      stageType: json['stageType'] as String,
      difficulty: json['difficulty'] as String,
      diffGroup: json['diffGroup'] as String,
      levelId: json['levelId'] as String?,
      apCost: (json['apCost'] as num).toInt(),
      dangerLevel: json['dangerLevel'] as String?,
      bossMark: json['bossMark'] as bool? ?? false,
      description: json['description'] as String?,
      rewards: _list(
        json['rewards'],
        (value) => StageReward.fromJson(_map(value)),
      ),
      expGain: _tolerantInt(json['expGain']),
      goldGain: _tolerantInt(json['goldGain']),
      hardStageId: _tolerantOptString(json['hardStageId']),
      sixStarStageId: _tolerantOptString(json['sixStarStageId']),
      sixStarRules: _tolerantStrings(json['sixStarRules']),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'stageId': stageId,
      'code': code,
      'name': name,
      'zoneId': zoneId,
      if (zoneName != null) 'zoneName': zoneName,
      if (zoneType != null) 'zoneType': zoneType,
      'stageType': stageType,
      'difficulty': difficulty,
      'diffGroup': diffGroup,
      if (levelId != null) 'levelId': levelId,
      'apCost': apCost,
      if (dangerLevel != null) 'dangerLevel': dangerLevel,
      if (bossMark) 'bossMark': bossMark,
      if (description != null) 'description': description,
      if (rewards.isNotEmpty)
        'rewards': rewards.map((entry) => entry.toJson()).toList(),
      if (expGain != 0) 'expGain': expGain,
      if (goldGain != 0) 'goldGain': goldGain,
      if (hardStageId != null) 'hardStageId': hardStageId,
      if (sixStarStageId != null) 'sixStarStageId': sixStarStageId,
      if (sixStarRules.isNotEmpty) 'sixStarRules': sixStarRules,
    };
  }
}

/// A reward the stage screen of the game lists.
class StageReward {
  const StageReward({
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

  /// `ALWAYS`, `ALMOST`, `USUAL`, `OFTEN` or `SOMETIMES`.
  final String occPercent;

  factory StageReward.fromJson(Map<String, Object?> json) {
    return StageReward(
      type: json['type'] as String,
      id: json['id'] as String,
      dropType: json['dropType'] as String,
      occPercent: json['occPercent'] as String,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'type': type,
      'id': id,
      'dropType': dropType,
      'occPercent': occPercent,
    };
  }
}

/// A stage's battle: its map, the enemies' paths and spawn schedule, from
/// its level file and the enemy tables.
class StageDetail {
  const StageDetail({
    required this.stageId,
    required this.options,
    required this.map,
    this.lanes = const [],
    this.paths = const [],
    this.spawns = const [],
    this.enemies = const [],
    this.devices = const [],
    this.hasVariableSpawns = false,
    this.difficulty = 'NORMAL',
    this.baseOptions,
    this.rules = const [],
    this.initialDangerLevel,
    this.squad = const [],
  });

  final String stageId;

  /// The numbers of the battle with the rules of [difficulty] applied.
  final StageOptions options;
  final StageMap map;

  /// Where enemies come from and go to, one per start, end and motion.
  final List<StageLane> lanes;

  /// Every distinct path the spawns take ([StageSpawn.pathIndex]).
  final List<StagePath> paths;

  /// Enemy spawns in time order.
  final List<StageSpawn> spawns;

  /// In the order the level lists them.
  final List<StageEnemy> enemies;

  /// Devices placed on the map before the battle.
  final List<StageDevice> devices;

  /// Whether some spawns are random or only happen in some variant of the
  /// level, so [StageEnemy.count] and the schedule are not exact.
  final bool hasVariableSpawns;

  /// The difficulty whose rules of the level file apply: `NORMAL`,
  /// `FOUR_STAR` (Challenge Mode, Adverse Environment), `SIX_STAR` or
  /// `EASY`.
  final String difficulty;

  /// The level's own numbers when a rule changed one of [options]; null
  /// when none did.
  final StageOptions? baseOptions;

  /// What the level's rules do at [difficulty], in the level's order.
  final List<StageRule> rules;

  /// The danger level a Stationary Security Service floor starts at; null
  /// for every other level.
  final int? initialDangerLevel;

  /// The operators the level itself brings, those already on the map last.
  /// Every Paradox Simulation has them; of other levels only some.
  final List<StageSquadMember> squad;

  /// Seconds until the last spawn.
  double get lastSpawnTime => spawns.isEmpty
      ? 0
      : spawns
          .map((spawn) => spawn.time + spawn.interval * (spawn.count - 1))
          .reduce((a, b) => a > b ? a : b);

  factory StageDetail.fromJson(Map<String, Object?> json) {
    return StageDetail(
      stageId: json['stageId'] as String,
      options: StageOptions.fromJson(_map(json['options'])),
      map: StageMap.fromJson(_map(json['map'])),
      lanes: _list(json['lanes'], (value) => StageLane.fromJson(_map(value))),
      paths: _list(json['paths'], (value) => StagePath.fromJson(_map(value))),
      spawns:
          _list(json['spawns'], (value) => StageSpawn.fromJson(_map(value))),
      enemies:
          _list(json['enemies'], (value) => StageEnemy.fromJson(_map(value))),
      devices:
          _list(json['devices'], (value) => StageDevice.fromJson(_map(value))),
      hasVariableSpawns: json['hasVariableSpawns'] as bool? ?? false,
      difficulty: json['difficulty'] is String
          ? json['difficulty']! as String
          : 'NORMAL',
      baseOptions: json['baseOptions'] is Map
          ? StageOptions.fromJson(_map(json['baseOptions']))
          : null,
      rules: _tolerantList(json['rules'], StageRule.fromJson),
      initialDangerLevel: json['initialDangerLevel'] is num
          ? (json['initialDangerLevel']! as num).toInt()
          : null,
      squad: _tolerantList(json['squad'], StageSquadMember.fromJson),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'stageId': stageId,
      'options': options.toJson(),
      'map': map.toJson(),
      'lanes': lanes.map((entry) => entry.toJson()).toList(),
      'paths': paths.map((entry) => entry.toJson()).toList(),
      'spawns': spawns.map((entry) => entry.toJson()).toList(),
      'enemies': enemies.map((entry) => entry.toJson()).toList(),
      'devices': devices.map((entry) => entry.toJson()).toList(),
      if (hasVariableSpawns) 'hasVariableSpawns': hasVariableSpawns,
      if (difficulty != 'NORMAL') 'difficulty': difficulty,
      if (baseOptions != null) 'baseOptions': baseOptions!.toJson(),
      if (rules.isNotEmpty)
        'rules': rules.map((entry) => entry.toJson()).toList(),
      if (initialDangerLevel != null) 'initialDangerLevel': initialDangerLevel,
      if (squad.isNotEmpty)
        'squad': squad.map((entry) => entry.toJson()).toList(),
    };
  }
}

/// What a [StageRule] does, as far as the page reads it.
enum StageRuleKind {
  /// Sets the life points (`value`).
  lifePoint,

  /// Multiplies enemy stats, of every enemy or of those `enemy` lists
  /// (without those of `enemy_exclude`).
  enemyAttributes,

  /// Adds to enemy stats, for the same enemies.
  enemyAttributeAdds,

  /// Multiplies the seconds per DP (`scale`).
  costRecovery,

  /// Adds to the initial DP (`value`).
  initialCost,

  /// Adds to the deployment limit (`value`).
  deployLimit,

  /// Sets the most DP the player can hold when the battle starts
  /// (`max_cost`).
  maxCost,

  /// Multiplies attributes of the player's units, of every one or of those
  /// `char` lists (devices and operators by id).
  allyAttributes,

  /// Spawns the enemy `value` wherever the level names `key`.
  enemyReplace,

  /// Everything the page does not read: shown as the level writes it.
  other,
}

/// A rule of a level that holds at the difficulty of its [StageDetail]: a
/// rune of the level file, or one of its battle-wide effects.
class StageRule {
  const StageRule({
    required this.key,
    this.kind = StageRuleKind.other,
    this.values = const [],
  });

  /// The rule's name in the level file (`enemy_attribute_mul`,
  /// `char_respawntime_mul`, ...).
  final String key;
  final StageRuleKind kind;

  /// The rule's values as the level writes them. A rule of a kind other
  /// than [StageRuleKind.other] carries only the values that kind reads;
  /// what is left of it comes as a second rule of the other kind.
  final List<EnemyValue> values;

  /// The number [name] gives; null without one.
  double? number(String name) {
    for (final entry in values) {
      if (entry.key == name && entry.text == null) {
        return entry.value;
      }
    }
    return null;
  }

  /// The `|`-separated ids [name] gives; empty without it.
  List<String> ids(String name) {
    for (final entry in values) {
      if (entry.key == name && entry.text != null) {
        return [
          for (final id in entry.text!.split('|'))
            if (id.trim().isNotEmpty) id.trim(),
        ];
      }
    }
    return const [];
  }

  factory StageRule.fromJson(Object? json) {
    final map = json is Map ? json : const <Object?, Object?>{};
    final kind = map['kind'];
    return StageRule(
      key: _tolerantString(map['key']),
      kind: StageRuleKind.values.firstWhere(
        (value) => value.name == kind,
        orElse: () => StageRuleKind.other,
      ),
      values: _tolerantList(
        map['values'],
        (entry) => EnemyValue.fromJson(_map(entry)),
      ),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'key': key,
      if (kind != StageRuleKind.other) 'kind': kind.name,
      if (values.isNotEmpty)
        'values': values.map((entry) => entry.toJson()).toList(),
    };
  }
}

class StageOptions {
  const StageOptions({
    required this.characterLimit,
    required this.maxLifePoint,
    required this.initialCost,
    required this.maxCost,
    required this.costIncreaseTime,
    this.moveMultiplier = 1,
  });

  final int characterLimit;
  final int maxLifePoint;
  final int initialCost;
  final int maxCost;

  /// Seconds per DP.
  final double costIncreaseTime;

  /// The level's move speed multiplier (0.5 in every level). Playback
  /// takes an enemy to walk `moveSpeed × moveMultiplier` tiles a second,
  /// an estimate: the game's own rule is not in the data.
  final double moveMultiplier;

  factory StageOptions.fromJson(Map<String, Object?> json) {
    return StageOptions(
      characterLimit: (json['characterLimit'] as num).toInt(),
      maxLifePoint: (json['maxLifePoint'] as num).toInt(),
      initialCost: (json['initialCost'] as num).toInt(),
      maxCost: (json['maxCost'] as num).toInt(),
      costIncreaseTime: (json['costIncreaseTime'] as num).toDouble(),
      moveMultiplier: (json['moveMultiplier'] as num?)?.toDouble() ?? 1,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'characterLimit': characterLimit,
      'maxLifePoint': maxLifePoint,
      'initialCost': initialCost,
      'maxCost': maxCost,
      'costIncreaseTime': costIncreaseTime,
      'moveMultiplier': moveMultiplier,
    };
  }
}

class StageMap {
  const StageMap({
    required this.width,
    required this.height,
    this.tiles = const [],
  });

  final int width;
  final int height;

  /// [width] × [height] tiles, bottom row first, each row left to right:
  /// the game's own row order, so a [GridPosition] indexes it directly.
  final List<StageTile> tiles;

  StageTile tileAt(GridPosition position) =>
      tiles[position.row * width + position.col];

  factory StageMap.fromJson(Map<String, Object?> json) {
    return StageMap(
      width: (json['width'] as num).toInt(),
      height: (json['height'] as num).toInt(),
      tiles: _list(json['tiles'], (value) => StageTile.fromJson(_map(value))),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'width': width,
      'height': height,
      'tiles': tiles.map((entry) => entry.toJson()).toList(),
    };
  }
}

class StageTile {
  const StageTile({
    required this.tileKey,
    required this.heightType,
    required this.buildableType,
    required this.passableMask,
  });

  final String tileKey;
  final String heightType;
  final String buildableType;
  final String passableMask;

  bool get isHighland => heightType == 'HIGHLAND';

  factory StageTile.fromJson(Map<String, Object?> json) {
    return StageTile(
      tileKey: json['tileKey'] as String,
      heightType: json['heightType'] as String,
      buildableType: json['buildableType'] as String,
      passableMask: json['passableMask'] as String,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'tileKey': tileKey,
      'heightType': heightType,
      'buildableType': buildableType,
      'passableMask': passableMask,
    };
  }
}

class GridPosition {
  const GridPosition({required this.row, required this.col});

  /// Counted from the bottom row.
  final int row;
  final int col;

  @override
  bool operator ==(Object other) =>
      other is GridPosition && other.row == row && other.col == col;

  @override
  int get hashCode => Object.hash(row, col);

  factory GridPosition.fromJson(Map<String, Object?> json) {
    return GridPosition(
      row: (json['row'] as num).toInt(),
      col: (json['col'] as num).toInt(),
    );
  }

  Map<String, Object?> toJson() => {'row': row, 'col': col};
}

/// Enemies going from one start to one end the same way of moving: the
/// unit the route filter offers.
class StageLane {
  const StageLane({
    required this.motionMode,
    required this.start,
    required this.end,
    required this.fromGate,
    this.pathIndexes = const [],
    this.enemyCount = 0,
  });

  /// `WALK` or `FLY`.
  final String motionMode;
  final GridPosition start;
  final GridPosition end;

  /// Whether [start] is a spawn gate tile; false for enemies that appear in
  /// the middle of the map.
  final bool fromGate;

  /// The [StageDetail.paths] of this lane: its variants.
  final List<int> pathIndexes;

  /// Enemies that spawn on this lane.
  final int enemyCount;

  factory StageLane.fromJson(Map<String, Object?> json) {
    return StageLane(
      motionMode: json['motionMode'] as String,
      start: GridPosition.fromJson(_map(json['start'])),
      end: GridPosition.fromJson(_map(json['end'])),
      fromGate: json['fromGate'] as bool? ?? true,
      pathIndexes:
          _list(json['pathIndexes'], (value) => (value! as num).toInt()),
      enemyCount: (json['enemyCount'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'motionMode': motionMode,
      'start': start.toJson(),
      'end': end.toJson(),
      'fromGate': fromGate,
      'pathIndexes': pathIndexes,
      'enemyCount': enemyCount,
    };
  }
}

/// The way one or more spawns move: tile by tile for walking enemies (the
/// shortest way between the level's checkpoints, as PRTS.Map draws it),
/// checkpoint to checkpoint for flying ones.
class StagePath {
  const StagePath({
    required this.laneIndex,
    required this.motionMode,
    this.steps = const [],
    this.previewed = false,
  });

  final int laneIndex;
  final String motionMode;

  /// Where the enemy passes, in order; the first is where it spawns.
  final List<PathStep> steps;

  /// Whether the game previews this path before some spawn on it.
  final bool previewed;

  factory StagePath.fromJson(Map<String, Object?> json) {
    return StagePath(
      laneIndex: (json['laneIndex'] as num).toInt(),
      motionMode: json['motionMode'] as String,
      steps: _list(json['steps'], (value) => PathStep.fromJson(_map(value))),
      previewed: json['previewed'] as bool? ?? false,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'laneIndex': laneIndex,
      'motionMode': motionMode,
      'steps': steps.map((entry) => entry.toJson()).toList(),
      if (previewed) 'previewed': previewed,
    };
  }
}

class PathStep {
  const PathStep({
    required this.position,
    this.wait = 0,
    this.jump = false,
    this.waitsForSchedule = false,
  });

  final GridPosition position;

  /// Seconds the enemy stays here.
  final double wait;

  /// Whether the enemy reaches this step without passing between: it
  /// disappears at the step before and appears here (tunnels, teleports).
  final bool jump;

  /// Whether it also waits here until a point of the wave's schedule, which
  /// [wait] does not count.
  final bool waitsForSchedule;

  factory PathStep.fromJson(Map<String, Object?> json) {
    return PathStep(
      position: GridPosition.fromJson(_map(json['position'])),
      wait: (json['wait'] as num?)?.toDouble() ?? 0,
      jump: json['jump'] as bool? ?? false,
      waitsForSchedule: json['waitsForSchedule'] as bool? ?? false,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'position': position.toJson(),
      if (wait != 0) 'wait': wait,
      if (jump) 'jump': jump,
      if (waitsForSchedule) 'waitsForSchedule': waitsForSchedule,
    };
  }
}

/// One spawn action: [count] of [enemyId], [interval] seconds apart.
class StageSpawn {
  const StageSpawn({
    required this.time,
    required this.enemyId,
    required this.count,
    required this.interval,
    required this.pathIndex,
    this.variable = false,
  });

  /// Seconds from the battle's start to the first enemy.
  final double time;
  final String enemyId;
  final int count;
  final double interval;
  final int pathIndex;

  /// Whether it is random or only happens in some variant of the level.
  final bool variable;

  factory StageSpawn.fromJson(Map<String, Object?> json) {
    return StageSpawn(
      time: (json['time'] as num).toDouble(),
      enemyId: json['enemyId'] as String,
      count: (json['count'] as num).toInt(),
      interval: (json['interval'] as num).toDouble(),
      pathIndex: (json['pathIndex'] as num).toInt(),
      variable: json['variable'] as bool? ?? false,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'time': time,
      'enemyId': enemyId,
      'count': count,
      'interval': interval,
      'pathIndex': pathIndex,
      if (variable) 'variable': variable,
    };
  }
}

class StageDevice {
  const StageDevice({
    required this.characterKey,
    required this.position,
    this.hidden = false,
  });

  final String characterKey;
  final GridPosition position;

  /// Not on the map when the battle starts: the level places it later.
  final bool hidden;

  factory StageDevice.fromJson(Map<String, Object?> json) {
    return StageDevice(
      characterKey: json['characterKey'] as String,
      position: GridPosition.fromJson(_map(json['position'])),
      hidden: json['hidden'] == true,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'characterKey': characterKey,
      'position': position.toJson(),
      if (hidden) 'hidden': hidden,
    };
  }
}

/// An operator a level gives the player, as it is there.
class StageSquadMember {
  const StageSquadMember({
    required this.operatorId,
    this.elite = 0,
    this.level = 1,
    this.skillIndex,
    this.skillLevel = 1,
    this.modules = const {},
    this.placedAt,
    this.hidden = false,
  });

  final String operatorId;

  /// 0 to 2.
  final int elite;
  final int level;

  /// Which skill it uses, counted from 0; null for an operator without one.
  final int? skillIndex;

  /// 1 to 7, then 8 to 10 for the masteries; 1 without a skill.
  final int skillLevel;

  /// The modules it wears: module id to its stage. Empty for most.
  final Map<String, int> modules;

  /// Where it already stands on the map; null for one the player places.
  final GridPosition? placedAt;

  /// Not there when the battle starts: the level brings it later.
  final bool hidden;

  factory StageSquadMember.fromJson(Object? json) {
    final map = json is Map ? json : const <Object?, Object?>{};
    final modules = map['modules'];
    return StageSquadMember(
      operatorId: map['operatorId'] is String ? '${map['operatorId']}' : '',
      elite: _tolerantInt(map['elite']),
      level: _tolerantInt(map['level']),
      skillIndex: switch (map['skillIndex']) {
        final num index => index.toInt(),
        _ => null,
      },
      skillLevel: _tolerantInt(map['skillLevel']),
      modules: {
        if (modules is Map)
          for (final MapEntry(:key, :value) in modules.entries)
            if (key is String) key: _tolerantInt(value),
      },
      placedAt: map['placedAt'] is Map
          ? GridPosition.fromJson(_map(map['placedAt']))
          : null,
      hidden: map['hidden'] == true,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'operatorId': operatorId,
      'elite': elite,
      'level': level,
      if (skillIndex != null) 'skillIndex': skillIndex,
      'skillLevel': skillLevel,
      if (modules.isNotEmpty) 'modules': modules,
      if (placedAt != null) 'placedAt': placedAt!.toJson(),
      if (hidden) 'hidden': hidden,
    };
  }
}

/// A line of an enemy's ability list as the archive styles it.
class EnemyAbilityLine {
  const EnemyAbilityLine({required this.text, this.format = 'NORMAL'});

  final String text;

  /// `NORMAL`, `SILENCE` (an ability Silence turns off) or `TITLE` (a
  /// heading for the lines below).
  final String format;

  factory EnemyAbilityLine.fromJson(Object? json) {
    final map = json is Map ? json : const <Object?, Object?>{};
    final format = map['format'];
    return EnemyAbilityLine(
      text: _tolerantString(map['text']),
      format: format is String ? format : 'NORMAL',
    );
  }

  Map<String, Object?> toJson() {
    return {'text': text, if (format != 'NORMAL') 'format': format};
  }
}

/// How an enemy charges its skills.
class EnemySp {
  const EnemySp({this.type = '', this.max = 0, this.initial = 0});

  /// `INCREASE_WITH_TIME`, `INCREASE_WHEN_ATTACK`, ...
  final String type;
  final int max;
  final int initial;

  factory EnemySp.fromJson(Object? json) {
    final map = json is Map ? json : const <Object?, Object?>{};
    return EnemySp(
      type: _tolerantString(map['type']),
      max: _tolerantInt(map['max']),
      initial: _tolerantInt(map['initial']),
    );
  }

  Map<String, Object?> toJson() {
    return {
      if (type.isNotEmpty) 'type': type,
      if (max != 0) 'max': max,
      if (initial != 0) 'initial': initial,
    };
  }
}

/// An enemy of the region's enemy list, with its stats at each level a
/// stage can use.
class EnemyEntry {
  const EnemyEntry({
    required this.enemyId,
    required this.name,
    this.enemyIndex,
    required this.levelType,
    this.description,
    this.damageType = const [],
    this.abilities = const [],
    this.levels = const {},
    this.sortId = 0,
    this.hideInHandbook = false,
    this.invisibleDetail = false,
    this.abilityLines = const [],
    this.linkEnemies = const [],
    this.notCounted = false,
  });

  final String enemyId;
  final String name;

  /// The archive index such as `B2`; null for enemies the archive does not
  /// list.
  final String? enemyIndex;

  /// `NORMAL`, `ELITE` or `BOSS`.
  final String levelType;
  final String? description;
  final List<String> damageType;
  final List<String> abilities;

  /// Stats per enemy level (0 is the base enemy).
  final Map<int, EnemyStats> levels;

  /// The archive's order; 0 for enemies it does not list.
  final int sortId;

  /// Whether the archive leaves this enemy out of its list.
  final bool hideInHandbook;

  /// Whether the archive hides this enemy's numbers.
  final bool invisibleDetail;

  /// [abilities] with the style of each line.
  final List<EnemyAbilityLine> abilityLines;

  /// Ids of the enemies the archive shows together with this one.
  final List<String> linkEnemies;

  /// Whether the game leaves this enemy out of the number of enemies of a
  /// stage. A level can say otherwise; see [StageEnemy.notCounted].
  final bool notCounted;

  factory EnemyEntry.fromJson(Map<String, Object?> json) {
    return EnemyEntry(
      enemyId: json['enemyId'] as String,
      name: json['name'] as String,
      enemyIndex: json['enemyIndex'] as String?,
      levelType: json['levelType'] as String,
      description: json['description'] as String?,
      damageType: _list(json['damageType'], (value) => value! as String),
      abilities: _list(json['abilities'], (value) => value! as String),
      levels: _map(json['levels']).map(
        (level, stats) =>
            MapEntry(int.parse(level), EnemyStats.fromJson(_map(stats))),
      ),
      sortId: _tolerantInt(json['sortId']),
      hideInHandbook: json['hideInHandbook'] == true,
      invisibleDetail: json['invisibleDetail'] == true,
      abilityLines:
          _tolerantList(json['abilityLines'], EnemyAbilityLine.fromJson),
      linkEnemies: _tolerantStrings(json['linkEnemies']),
      notCounted: json['notCounted'] == true,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'enemyId': enemyId,
      'name': name,
      if (enemyIndex != null) 'enemyIndex': enemyIndex,
      'levelType': levelType,
      if (description != null) 'description': description,
      'damageType': damageType,
      'abilities': abilities,
      'levels': {
        for (final entry in levels.entries)
          '${entry.key}': entry.value.toJson(),
      },
      if (sortId != 0) 'sortId': sortId,
      if (hideInHandbook) 'hideInHandbook': hideInHandbook,
      if (invisibleDetail) 'invisibleDetail': invisibleDetail,
      if (abilityLines.isNotEmpty)
        'abilityLines': abilityLines.map((entry) => entry.toJson()).toList(),
      if (linkEnemies.isNotEmpty) 'linkEnemies': linkEnemies,
      if (notCounted) 'notCounted': notCounted,
    };
  }
}

/// An enemy of a stage, with the stats it has there.
class StageEnemy {
  const StageEnemy({
    required this.enemyId,
    required this.name,
    this.enemyIndex,
    required this.levelType,
    required this.count,
    required this.stats,
    this.damageType = const [],
    this.abilities = const [],
    this.description,
    this.level = 0,
    this.overridden = const [],
    this.ruleBase = const {},
    this.assumedStats = const [],
    this.inRegionData = true,
    this.notCounted = false,
  });

  final String enemyId;
  final String name;

  /// The archive index such as `B2`; null for enemies the archive does not
  /// list.
  final String? enemyIndex;

  /// `NORMAL`, `ELITE` or `BOSS`.
  final String levelType;

  /// How many spawn over the stage.
  final int count;

  /// With the stage's own changes and the rules of the difficulty applied.
  final EnemyStats stats;
  final List<String> damageType;
  final List<String> abilities;

  /// The archive's description, with the game's `<@...>` markup.
  final String? description;

  /// Which of the enemy's levels the stage uses; 0 is the base enemy, a
  /// higher one its reinforced form.
  final int level;

  /// What the stage itself changes against the enemy's own [level], by
  /// the [EnemyStats] field (`maxHp`, `moveSpeed`, `immunities`,
  /// `skills`, ...).
  final List<String> overridden;

  /// The value a stat had before the difficulty's rules, by the
  /// [EnemyStats] field; a stat they leave as it was is left out.
  final Map<String, double> ruleBase;

  /// The fields of [ruleBase] that one rule adds to and another multiplies.
  /// In which order the game does that is assumed, so the value is too.
  final List<String> assumedStats;

  /// Whether the region's enemy list has this enemy; false for one only
  /// the level defines.
  final bool inRegionData;

  /// Whether the game leaves this enemy out of the number of enemies of the
  /// stage: what the level says, else what holds for the enemy everywhere
  /// ([EnemyEntry.notCounted]). [count] is how many spawn all the same.
  final bool notCounted;

  factory StageEnemy.fromJson(Map<String, Object?> json) {
    return StageEnemy(
      enemyId: json['enemyId'] as String,
      name: json['name'] as String,
      enemyIndex: json['enemyIndex'] as String?,
      levelType: json['levelType'] as String,
      count: (json['count'] as num).toInt(),
      stats: EnemyStats.fromJson(_map(json['stats'])),
      damageType: _list(json['damageType'], (value) => value! as String),
      abilities: _list(json['abilities'], (value) => value! as String),
      description: json['description'] as String?,
      level: _tolerantInt(json['level']),
      overridden: _tolerantStrings(json['overridden']),
      ruleBase: {
        if (json['ruleBase'] case final Map base)
          for (final MapEntry(:key, :value) in base.entries)
            if (key is String && value is num) key: value.toDouble(),
      },
      assumedStats: _tolerantStrings(json['assumedStats']),
      inRegionData: json['inRegionData'] != false,
      notCounted: json['notCounted'] == true,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'enemyId': enemyId,
      'name': name,
      if (enemyIndex != null) 'enemyIndex': enemyIndex,
      'levelType': levelType,
      'count': count,
      'stats': stats.toJson(),
      'damageType': damageType,
      'abilities': abilities,
      if (description != null) 'description': description,
      if (level != 0) 'level': level,
      if (overridden.isNotEmpty) 'overridden': overridden,
      if (ruleBase.isNotEmpty) 'ruleBase': ruleBase,
      if (assumedStats.isNotEmpty) 'assumedStats': assumedStats,
      if (!inRegionData) 'inRegionData': inRegionData,
      if (notCounted) 'notCounted': notCounted,
    };
  }
}

class EnemyStats {
  const EnemyStats({
    required this.maxHp,
    required this.atk,
    required this.def,
    required this.magicResistance,
    required this.moveSpeed,
    required this.attackSpeed,
    required this.baseAttackTime,
    required this.blockCnt,
    required this.massLevel,
    required this.rangeRadius,
    required this.lifePointReduce,
    required this.hpRecoveryPerSec,
    required this.applyWay,
    required this.motion,
    this.immunities = const [],
    this.skills = const [],
    this.talents = const [],
    this.enemyTags = const [],
    this.sp,
    this.definedAttributes = const [],
  });

  final int maxHp;
  final int atk;
  final int def;
  final double magicResistance;
  final double moveSpeed;
  final double attackSpeed;

  /// Seconds between attacks at 100 attack speed.
  final double baseAttackTime;

  /// How many blockers it takes to block.
  final int blockCnt;

  /// Weight.
  final int massLevel;

  /// Attack range in tiles; 0 or -1 for melee enemies.
  final double rangeRadius;

  /// Life points lost when it reaches a protection point.
  final int lifePointReduce;
  final double hpRecoveryPerSec;

  /// `MELEE`, `RANGED`, `ALL` or `NONE`.
  final String applyWay;

  /// `WALK` or `FLY`.
  final String motion;

  /// The effects it is immune to: `stun`, `silence`, `sleep`, `frozen`,
  /// `levitate`, ...
  final List<String> immunities;

  /// In the order the game tries them (by priority).
  final List<EnemySkill> skills;

  /// The talent values; the data has no talent names.
  final List<EnemyValue> talents;

  /// Race ids (`sarkaz`, `drone`, ...); their names are in
  /// `RegionReference.races`.
  final List<String> enemyTags;

  /// Null for an enemy without skill points.
  final EnemySp? sp;

  /// The attributes this level's own row sets, by the table's names
  /// (`maxHp`, `atk`, `stunImmune`, `rangeRadius`, ...): for a level above 0
  /// what it changes against level 0, for level 0 what is not a default.
  final List<String> definedAttributes;

  factory EnemyStats.fromJson(Map<String, Object?> json) {
    return EnemyStats(
      maxHp: (json['maxHp'] as num).toInt(),
      atk: (json['atk'] as num).toInt(),
      def: (json['def'] as num).toInt(),
      magicResistance: (json['magicResistance'] as num).toDouble(),
      moveSpeed: (json['moveSpeed'] as num).toDouble(),
      attackSpeed: (json['attackSpeed'] as num).toDouble(),
      baseAttackTime: (json['baseAttackTime'] as num).toDouble(),
      blockCnt: (json['blockCnt'] as num).toInt(),
      massLevel: (json['massLevel'] as num).toInt(),
      rangeRadius: (json['rangeRadius'] as num).toDouble(),
      lifePointReduce: (json['lifePointReduce'] as num).toInt(),
      hpRecoveryPerSec: (json['hpRecoveryPerSec'] as num).toDouble(),
      applyWay: json['applyWay'] as String,
      motion: json['motion'] as String,
      immunities: _list(json['immunities'], (value) => value! as String),
      skills:
          _list(json['skills'], (value) => EnemySkill.fromJson(_map(value))),
      talents:
          _list(json['talents'], (value) => EnemyValue.fromJson(_map(value))),
      enemyTags: _tolerantStrings(json['enemyTags']),
      sp: json['sp'] is Map ? EnemySp.fromJson(json['sp']) : null,
      definedAttributes: _tolerantStrings(json['definedAttributes']),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'maxHp': maxHp,
      'atk': atk,
      'def': def,
      'magicResistance': magicResistance,
      'moveSpeed': moveSpeed,
      'attackSpeed': attackSpeed,
      'baseAttackTime': baseAttackTime,
      'blockCnt': blockCnt,
      'massLevel': massLevel,
      'rangeRadius': rangeRadius,
      'lifePointReduce': lifePointReduce,
      'hpRecoveryPerSec': hpRecoveryPerSec,
      'applyWay': applyWay,
      'motion': motion,
      'immunities': immunities,
      if (skills.isNotEmpty)
        'skills': skills.map((entry) => entry.toJson()).toList(),
      if (talents.isNotEmpty)
        'talents': talents.map((entry) => entry.toJson()).toList(),
      if (enemyTags.isNotEmpty) 'enemyTags': enemyTags,
      if (sp != null) 'sp': sp!.toJson(),
      if (definedAttributes.isNotEmpty) 'definedAttributes': definedAttributes,
    };
  }
}

/// An enemy skill, known only by its internal name ([key], such as
/// `ArcticBlast`) and its values; the archive's ability text says what it
/// does.
class EnemySkill {
  const EnemySkill({
    required this.key,
    required this.cooldown,
    required this.initCooldown,
    this.spCost = 0,
    this.values = const [],
  });

  final String key;

  /// Seconds between uses.
  final double cooldown;

  /// Seconds before the first use.
  final double initCooldown;
  final int spCost;
  final List<EnemyValue> values;

  factory EnemySkill.fromJson(Map<String, Object?> json) {
    return EnemySkill(
      key: json['key'] as String,
      cooldown: (json['cooldown'] as num).toDouble(),
      initCooldown: (json['initCooldown'] as num).toDouble(),
      spCost: (json['spCost'] as num?)?.toInt() ?? 0,
      values:
          _list(json['values'], (value) => EnemyValue.fromJson(_map(value))),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'key': key,
      'cooldown': cooldown,
      'initCooldown': initCooldown,
      if (spCost != 0) 'spCost': spCost,
      if (values.isNotEmpty)
        'values': values.map((entry) => entry.toJson()).toList(),
    };
  }
}

/// One `blackboard` entry: a number or, for a few, a text.
class EnemyValue {
  const EnemyValue({required this.key, this.value, this.text});

  final String key;
  final double? value;
  final String? text;

  factory EnemyValue.fromJson(Map<String, Object?> json) {
    return EnemyValue(
      key: json['key'] as String,
      value: (json['value'] as num?)?.toDouble(),
      text: json['text'] as String?,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'key': key,
      if (value != null) 'value': value,
      if (text != null) 'text': text,
    };
  }
}

Map<String, Object?> _map(Object? value) {
  return Map<String, Object?>.from(value! as Map);
}

List<T> _list<T>(Object? value, T Function(Object?) convert) {
  return (value as List? ?? const []).map(convert).toList();
}

// The fields added in schema 10 read a missing or mistyped value as their
// default instead of throwing.

String _tolerantString(Object? value) => value is String ? value : '';

String? _tolerantOptString(Object? value) => value is String ? value : null;

int _tolerantInt(Object? value) => value is num ? value.toInt() : 0;

List<String> _tolerantStrings(Object? value) =>
    value is List ? value.whereType<String>().toList() : const [];

List<T> _tolerantList<T>(Object? value, T Function(Object? json) convert) {
  return value is List
      ? [
          for (final entry in value)
            if (entry is Map) convert(entry),
        ]
      : const [];
}
