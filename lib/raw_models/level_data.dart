import 'enemy_database.dart';
import 'raw_helpers.dart';

/// A level file under `gamedata/levels`, such as
/// `levels/obt/main/level_main_01-07.json`; see [levelFilePath].
class RawLevelData {
  const RawLevelData({
    required this.options,
    required this.mapData,
    this.routes = const [],
    this.enemyDbRefs = const [],
    this.waves = const [],
    this.tokenInsts = const [],
    this.characterCards = const [],
    this.characterInsts = const [],
    this.runes = const [],
    this.optionalRunes = const {},
    this.globalBuffs = const [],
  });

  final RawLevelOptions options;
  final RawMapData mapData;
  final List<RawLevelRoute> routes;
  final List<RawEnemyDbRef> enemyDbRefs;
  final List<RawLevelWave> waves;

  /// Devices placed on the map before the battle, such as the Stun Generator
  /// of 1-7.
  final List<RawTokenInst> tokenInsts;

  /// The operators the level hands the player to place.
  final List<RawLevelCharacter> characterCards;

  /// The operators already on the map.
  final List<RawLevelCharacter> characterInsts;

  /// Extra rules some modes add (Challenge Mode, Adverse Environment, ...);
  /// [RawLevelRune.difficultyMask] says which.
  final List<RawLevelRune> runes;

  /// The conditions a player may add to a six-star stage, by the key
  /// `sixStarRuneData` of the stage table names them with
  /// (`rune_level1_1`, ...). None of them applies by itself.
  final Map<String, List<RawLevelRune>> optionalRunes;

  /// Effects that hold for the whole battle, such as the danger level of a
  /// Stationary Security Service floor.
  final List<RawLevelGlobalBuff> globalBuffs;

  factory RawLevelData.fromJson(Map<String, Object?> json) {
    return RawLevelData(
      options: RawLevelOptions.fromJson(rawMap(json['options'])),
      mapData: RawMapData.fromJson(rawMap(json['mapData'])),
      routes: rawListOf(json['routes'], RawLevelRoute.fromJson),
      enemyDbRefs: rawListOf(json['enemyDbRefs'], RawEnemyDbRef.fromJson),
      waves: rawListOf(json['waves'], RawLevelWave.fromJson),
      tokenInsts: rawListOf(
        rawMap(json['predefines'])['tokenInsts'],
        RawTokenInst.fromJson,
      ),
      characterCards: rawListOf(
        rawMap(json['predefines'])['characterCards'],
        RawLevelCharacter.fromJson,
      ),
      characterInsts: rawListOf(
        rawMap(json['predefines'])['characterInsts'],
        RawLevelCharacter.fromJson,
      ),
      runes: rawListOf(json['runes'], RawLevelRune.fromJson),
      optionalRunes: {
        for (final MapEntry(:key, :value)
            in rawMap(json['optionalRunes']).entries)
          key: rawListOf(value, RawLevelRune.fromJson),
      },
      globalBuffs: rawListOf(json['globalBuffs'], RawLevelGlobalBuff.fromJson),
    );
  }
}

/// The level file path, relative to `gamedata/levels`, of a stage's
/// `levelId`: the upstream folders are lower case while the ids are not.
String levelFilePath(String levelId) => '${levelId.toLowerCase()}.json';

class RawLevelOptions {
  const RawLevelOptions({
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

  /// 0.5 in every level.
  final double moveMultiplier;

  factory RawLevelOptions.fromJson(Map<String, Object?> json) {
    return RawLevelOptions(
      characterLimit: rawInt(json, 'characterLimit'),
      maxLifePoint: rawInt(json, 'maxLifePoint'),
      initialCost: rawInt(json, 'initialCost'),
      maxCost: rawInt(json, 'maxCost'),
      costIncreaseTime: rawDouble(json, 'costIncreaseTime'),
      moveMultiplier: rawDouble(json, 'moveMultiplier', defaultValue: 1),
    );
  }
}

class RawMapData {
  const RawMapData({this.map = const [], this.tiles = const []});

  /// Indexes into [tiles], top row first. Positions elsewhere in the level
  /// count rows from the bottom, so `row` r is `map[map.length - 1 - r]`.
  final List<List<int>> map;
  final List<RawTile> tiles;

  factory RawMapData.fromJson(Map<String, Object?> json) {
    return RawMapData(
      map: _grid(json['map']),
      tiles: rawListOf(json['tiles'], RawTile.fromJson),
    );
  }

  /// Older levels store the grid as rows of cells; newer ones as
  /// `{row_size, column_size, matrix_data}` with the same cells flattened.
  static List<List<int>> _grid(Object? value) {
    List<int> cells(Object? list) => list is List
        ? list.map((cell) => (cell as num).toInt()).toList()
        : const [];

    if (value is List) {
      return value.map(cells).toList();
    }
    if (value is Map) {
      final json = rawMap(value);
      final rows = rawInt(json, 'row_size');
      final columns = rawInt(json, 'column_size');
      final flat = cells(json['matrix_data']);
      if (columns <= 0 || flat.length != rows * columns) {
        return const [];
      }
      return [
        for (var row = 0; row < rows; row++)
          flat.sublist(row * columns, (row + 1) * columns),
      ];
    }
    return const [];
  }
}

class RawTile {
  const RawTile({
    required this.tileKey,
    required this.heightType,
    required this.buildableType,
    required this.passableMask,
  });

  /// `tile_road`, `tile_wall`, `tile_start`, `tile_end`, `tile_forbidden`,
  /// `tile_floor`, plus event tiles such as `tile_toxic`.
  final String tileKey;

  /// `LOWLAND` or `HIGHLAND`.
  final String heightType;

  /// `MELEE`, `RANGED`, `ALL` or `NONE`.
  final String buildableType;

  /// `ALL`, `WALK_ONLY`, `FLY_ONLY` or `NONE`.
  final String passableMask;

  factory RawTile.fromJson(Map<String, Object?> json) {
    return RawTile(
      tileKey: rawString(json, 'tileKey'),
      heightType: rawString(json, 'heightType'),
      buildableType: rawString(json, 'buildableType'),
      passableMask: rawString(json, 'passableMask'),
    );
  }
}

class RawGridPosition {
  const RawGridPosition({required this.row, required this.col});

  /// Counted from the bottom row.
  final int row;
  final int col;

  factory RawGridPosition.fromJson(Map<String, Object?> json) {
    return RawGridPosition(row: rawInt(json, 'row'), col: rawInt(json, 'col'));
  }
}

class RawLevelRoute {
  const RawLevelRoute({
    required this.motionMode,
    required this.startPosition,
    required this.endPosition,
    this.checkpoints = const [],
    this.allowDiagonalMove = true,
    this.visitEveryCheckPoint = false,
  });

  /// `WALK` or `FLY`; `E_NUM` marks an unused placeholder route (such as
  /// the one story actions point at).
  final String motionMode;
  final RawGridPosition startPosition;
  final RawGridPosition endPosition;
  final List<RawCheckpoint> checkpoints;
  final bool allowDiagonalMove;

  /// Lets a walking enemy pass holes (`tile_hole`) on its way.
  final bool visitEveryCheckPoint;

  factory RawLevelRoute.fromJson(Map<String, Object?> json) {
    return RawLevelRoute(
      motionMode: rawString(json, 'motionMode'),
      startPosition: RawGridPosition.fromJson(rawMap(json['startPosition'])),
      endPosition: RawGridPosition.fromJson(rawMap(json['endPosition'])),
      checkpoints: rawListOf(json['checkpoints'], RawCheckpoint.fromJson),
      allowDiagonalMove: rawBool(json, 'allowDiagonalMove', defaultValue: true),
      visitEveryCheckPoint: rawBool(json, 'visitEveryCheckPoint'),
    );
  }
}

class RawCheckpoint {
  const RawCheckpoint({
    required this.type,
    required this.position,
    required this.time,
  });

  /// `MOVE`, `PATROL_MOVE`, `WAIT_FOR_SECONDS`, `WAIT_CURRENT_FRAGMENT_TIME`,
  /// `WAIT_CURRENT_WAVE_TIME`, `DISAPPEAR`, `APPEAR_AT_POS`, ...
  final String type;
  final RawGridPosition position;

  /// Seconds, for the waits.
  final double time;

  factory RawCheckpoint.fromJson(Map<String, Object?> json) {
    return RawCheckpoint(
      type: rawString(json, 'type'),
      position: RawGridPosition.fromJson(rawMap(json['position'])),
      time: rawDouble(json, 'time'),
    );
  }
}

class RawEnemyDbRef {
  const RawEnemyDbRef({
    required this.useDb,
    required this.id,
    required this.level,
    this.overwrittenData,
  });

  /// False when [overwrittenData] is the whole enemy rather than a patch of
  /// its `enemy_database` entry.
  final bool useDb;
  final String id;

  /// Which `enemy_database` level entry of [id] this stage uses.
  final int level;

  /// This stage's changes to the enemy: only its `m_defined` fields apply.
  final RawEnemyData? overwrittenData;

  factory RawEnemyDbRef.fromJson(Map<String, Object?> json) {
    final overwritten = json['overwrittenData'];
    return RawEnemyDbRef(
      useDb: rawBool(json, 'useDb', defaultValue: true),
      id: rawString(json, 'id'),
      level: rawInt(json, 'level'),
      overwrittenData: overwritten is Map
          ? RawEnemyData.fromJson(rawMap(overwritten))
          : null,
    );
  }
}

class RawLevelWave {
  const RawLevelWave({
    required this.preDelay,
    this.postDelay = 0,
    this.fragments = const [],
  });

  final double preDelay;
  final double postDelay;
  final List<RawWaveFragment> fragments;

  factory RawLevelWave.fromJson(Map<String, Object?> json) {
    return RawLevelWave(
      preDelay: rawDouble(json, 'preDelay'),
      postDelay: rawDouble(json, 'postDelay'),
      fragments: rawListOf(json['fragments'], RawWaveFragment.fromJson),
    );
  }
}

class RawWaveFragment {
  const RawWaveFragment({required this.preDelay, this.actions = const []});

  final double preDelay;
  final List<RawWaveAction> actions;

  factory RawWaveFragment.fromJson(Map<String, Object?> json) {
    return RawWaveFragment(
      preDelay: rawDouble(json, 'preDelay'),
      actions: rawListOf(json['actions'], RawWaveAction.fromJson),
    );
  }
}

class RawWaveAction {
  const RawWaveAction({
    required this.actionType,
    required this.key,
    required this.count,
    required this.preDelay,
    required this.interval,
    required this.routeIndex,
    this.hiddenGroup,
    this.randomSpawnGroupKey,
    this.randomSpawnGroupPackKey,
    this.autoPreviewRoute = false,
  });

  /// `SPAWN` (its [key] is an enemy id), `ACTIVATE_PREDEFINED` (its [key]
  /// is the alias of a hidden device it places), `STORY`, `PREVIEW_CURSOR`,
  /// `DISPLAY_ENEMY_INFO`, ...
  final String actionType;
  final String key;
  final int count;
  final double preDelay;
  final double interval;
  final int routeIndex;

  /// Set on actions that only run in some variant of the level.
  final String? hiddenGroup;

  /// Set on actions of which only one of the group spawns.
  final String? randomSpawnGroupKey;

  /// Set on actions that run together when the draw of a random group picks
  /// the one of them that is in the group. The others carry only this key.
  final String? randomSpawnGroupPackKey;

  /// Whether a draw decides if the action runs.
  bool get isRandom =>
      randomSpawnGroupKey != null || randomSpawnGroupPackKey != null;

  /// Whether the game shows the route before this spawn.
  final bool autoPreviewRoute;

  bool get isSpawn => actionType == 'SPAWN';

  factory RawWaveAction.fromJson(Map<String, Object?> json) {
    return RawWaveAction(
      actionType: rawString(json, 'actionType'),
      key: rawString(json, 'key'),
      count: rawInt(json, 'count'),
      preDelay: rawDouble(json, 'preDelay'),
      interval: rawDouble(json, 'interval'),
      routeIndex: rawInt(json, 'routeIndex'),
      hiddenGroup: rawOptString(json, 'hiddenGroup'),
      randomSpawnGroupKey: rawOptString(json, 'randomSpawnGroupKey'),
      randomSpawnGroupPackKey: rawOptString(json, 'randomSpawnGroupPackKey'),
      autoPreviewRoute: rawBool(json, 'autoPreviewRoute'),
    );
  }
}

class RawTokenInst {
  const RawTokenInst({
    required this.characterKey,
    required this.position,
    this.hidden = false,
    this.alias,
  });

  /// Such as `trap_002_emp`.
  final String characterKey;
  final RawGridPosition position;

  /// Not on the map when the battle starts: a rule
  /// (`level_predefines_enable`, by [alias]) or the level's own script
  /// places it.
  final bool hidden;

  /// Such as `trap_229_mpcata#1`; null for most devices.
  final String? alias;

  factory RawTokenInst.fromJson(Map<String, Object?> json) {
    return RawTokenInst(
      characterKey: rawString(rawMap(json['inst']), 'characterKey'),
      position: RawGridPosition.fromJson(rawMap(json['position'])),
      hidden: json['hidden'] == true,
      alias: rawOptString(json, 'alias'),
    );
  }
}

/// An operator of a level's `predefines`: a card of the squad, or one that
/// stands on the map and so has a [position].
class RawLevelCharacter {
  const RawLevelCharacter({
    required this.characterKey,
    this.phase = 'PHASE_0',
    this.level = 1,
    this.skillIndex = -1,
    this.skillLevel = 1,
    this.modules = const {},
    this.position,
    this.hidden = false,
  });

  /// Such as `char_002_amiya`.
  final String characterKey;

  /// `PHASE_0` to `PHASE_2`.
  final String phase;
  final int level;

  /// -1 for an operator without a skill.
  final int skillIndex;

  /// `mainSkillLvl`: 1 to 10, the masteries included; 0 or -1 in some files
  /// for an operator without a skill.
  final int skillLevel;

  /// Module id to its stage.
  final Map<String, int> modules;
  final RawGridPosition? position;

  /// Not there when the battle starts: a wave (`ACTIVATE_PREDEFINED`) brings
  /// it.
  final bool hidden;

  factory RawLevelCharacter.fromJson(Map<String, Object?> json) {
    final inst = rawMap(json['inst']);
    return RawLevelCharacter(
      characterKey: rawString(inst, 'characterKey'),
      phase: rawString(inst, 'phase'),
      level: rawInt(inst, 'level'),
      skillIndex: rawInt(json, 'skillIndex'),
      skillLevel: rawInt(json, 'mainSkillLvl'),
      modules: {
        for (final module in rawListOf(json['uniEquipIds'], (json) => json))
          rawString(module, 'key'): rawInt(module, 'level'),
      },
      position: json['position'] is Map
          ? RawGridPosition.fromJson(rawMap(json['position']))
          : null,
      hidden: json['hidden'] == true,
    );
  }
}

class RawLevelRune {
  const RawLevelRune({
    required this.difficultyMask,
    required this.key,
    this.blackboard = const [],
    this.professionMask,
    this.buildableMask,
  });

  /// `ALL`, `NORMAL`, `FOUR_STAR`, `SIX_STAR` or `EASY`: the difficulty the
  /// rune applies at. Challenge Mode and Adverse Environment both play at
  /// `FOUR_STAR`. A few levels write a bit set instead, here as its number.
  final String difficultyMask;
  final String key;
  final List<RawBlackboard> blackboard;

  /// The classes of the player's units the rune is for, as the level
  /// writes it: a bit set (`1023` is every class) or one class name
  /// (`TANK`). Null when the file has none.
  final String? professionMask;

  /// `ALL`, `MELEE` or `RANGED`: the positions of the player's units the
  /// rune is for. Null when the file has none.
  final String? buildableMask;

  /// Whether the rune holds for only some of the player's units. The masks
  /// say nothing about enemies.
  bool get isScoped =>
      !_everyUnit.contains(professionMask) ||
      !_everyUnit.contains(buildableMask);

  static const _everyUnit = {null, '', 'ALL', '1023'};

  factory RawLevelRune.fromJson(Map<String, Object?> json) {
    return RawLevelRune(
      difficultyMask: rawString(json, 'difficultyMask'),
      key: rawString(json, 'key'),
      blackboard: _blackboard(json['blackboard']),
      professionMask: _mask(json['professionMask']),
      buildableMask: _mask(json['buildableMask']),
    );
  }
}

/// A mask as text: the level writes a name or a whole number.
String? _mask(Object? value) => switch (value) {
      final String text => text,
      final num number => '${number.toInt()}',
      _ => null,
    };

/// An effect of the level that holds whatever the difficulty.
class RawLevelGlobalBuff {
  const RawLevelGlobalBuff({
    required this.prefabKey,
    this.blackboard = const [],
  });

  /// Such as `legion_mode_enemy_boost`.
  final String prefabKey;
  final List<RawBlackboard> blackboard;

  factory RawLevelGlobalBuff.fromJson(Map<String, Object?> json) {
    return RawLevelGlobalBuff(
      prefabKey: rawString(json, 'prefabKey'),
      blackboard: _blackboard(json['blackboard']),
    );
  }
}

/// Older levels store a blackboard as `[{key, value, valueStr}]`, newer
/// ones as `{key: value}` with a number or a text as the value.
List<RawBlackboard> _blackboard(Object? value) {
  if (value is List) {
    return rawListOf(value, RawBlackboard.fromJson);
  }
  if (value is Map) {
    return [
      for (final MapEntry(:key, value: entry) in value.entries)
        RawBlackboard(
          key: '$key',
          value: entry is num ? entry.toDouble() : null,
          valueStr: entry is String ? entry : null,
        ),
    ];
  }
  return const [];
}
