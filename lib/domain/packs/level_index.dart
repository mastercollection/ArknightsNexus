/// The data of the `level_index` pack: which enemies every level file of a
/// region names and how many of each its waves spawn.
///
/// A level file is shared by every stage that plays it (a challenge mode
/// stage reads its normal stage's file), so the index is keyed by level, not
/// by stage: join it with `StageSummary.levelId` through [levelIndexKey].
library;

/// The key of a level in the index: the level id as a table gives it
/// (`Obt/Main/level_main_01-07`) in lower case, which is also its file path
/// under `gamedata/levels` without `.json`.
String levelIndexKey(String levelId) => levelId.toLowerCase();

/// The shard that holds the level [levelId]: one per folder under `obt`
/// (`obt_main`, `obt_roguelike`, ...) and one per other top folder
/// (`activities`), so that a reader of everything asks for some fifteen
/// files and a reader of one mode for one.
///
/// An event's own folder (`activities/act12side`) is not a shard: there
/// are over eighty of them, a few kilobytes each, and a reader of everything
/// would ask for a hundred files. The price is that `activities` is the
/// largest shard, some 0.5 MB of the 1.3 MB of a region (a tenth of that
/// compressed), and a reader of one event gets every event.
String levelIndexShardOf(String levelId) {
  final parts = levelIndexKey(levelId).split('/');
  final folders = parts.sublist(0, parts.length - 1);
  if (folders.isEmpty) {
    return levelIndexRootShard;
  }
  final depth = folders.first == 'obt' ? 2 : 1;
  return folders.take(depth).join('_').replaceAll(_notShardCharacter, '_');
}

/// The shard of a level file that lies in no folder. Upstream has none.
const levelIndexRootShard = 'root';

final _notShardCharacter = RegExp('[^a-z0-9_]');

/// The difficulties a stage plays its level on, as the level files name
/// them. Which one a stage is: see [LevelIndexEntry.spawnsOn].
const levelIndexDifficulties = ['NORMAL', 'FOUR_STAR', 'EASY', 'SIX_STAR'];

/// What [LevelIndexEntry.hiddenGroups] lists, alone, for a group that is on
/// in every difficulty.
const levelIndexAllDifficulties = 'ALL';

/// One shard of the index: the levels of one folder group.
final class LevelIndexShard {
  const LevelIndexShard({this.levels = const {}});

  /// By [levelIndexKey], in the order of the keys.
  final Map<String, LevelIndexEntry> levels;

  factory LevelIndexShard.fromJson(Map<String, Object?> json) {
    final levels = json['levels'];
    return LevelIndexShard(
      levels: {
        if (levels is Map)
          for (final MapEntry(:key, :value) in levels.entries)
            if (key is String && value is Map)
              key: LevelIndexEntry.fromJson(
                key,
                Map<String, Object?>.from(value),
              ),
      },
    );
  }

  Map<String, Object?> toJson() => {
        'levels': {
          for (final MapEntry(:key, :value) in levels.entries)
            key: value.toJson(),
        },
      };
}

/// One level file: the enemies it names and what its waves spawn.
final class LevelIndexEntry {
  const LevelIndexEntry({
    required this.levelId,
    this.enemies = const [],
    this.hiddenGroups = const {},
    this.unnamedSpawns = const {},
    this.replacements = const {},
  });

  /// See [levelIndexKey].
  final String levelId;

  /// Every enemy the level names (its `enemyDbRefs`), in the level's order,
  /// each once.
  final List<LevelIndexEnemy> enemies;

  /// The hidden groups the level's own rules turn on, each with the
  /// difficulties ([levelIndexDifficulties]) it is on in, sorted, or with
  /// [levelIndexAllDifficulties] alone. Only groups some spawn of [enemies]
  /// belongs to are listed.
  ///
  /// A group missing here is turned on by something outside the level file,
  /// if at all: a rule of the stage table, an Integrated Strategies
  /// collectible, a script.
  final Map<String, List<String>> hiddenGroups;

  /// The spawns of enemies the level does not name, which [enemies] and
  /// every count of the entry leave out: how many per enemy id, in the
  /// order of the ids.
  ///
  /// In the real files they are all in branches (see
  /// [LevelIndexEnemy.branchCount]): most in Reclamation Algorithm nodes,
  /// the rest in Stronghold Protocol, co-op events and a few single stages.
  /// The level file does not say where the game takes such an enemy from,
  /// nor at which reinforcement level, and a branch may be left over from
  /// another level: an enemy listed here may appear in the level, no more.
  final Map<String, int> unnamedSpawns;

  /// The enemies the level's own rules put in the place of others, per
  /// difficulty ([levelIndexDifficulties]), or under
  /// [levelIndexAllDifficulties] alone where it is the same in every one:
  /// the enemy the level spawns to the one that comes instead. Read it
  /// through [replacementsOn].
  ///
  /// The counts of [enemies] are those of the file, before any replacement:
  /// where one holds, the enemy that is replaced does not come, and its
  /// counts belong to the other. A key with an alias (`enemy_1056_ganwar#1`)
  /// stands for some of the enemy's spawns only, unknown here which; a
  /// single level, of Integrated Strategies, has one.
  final Map<String, Map<String, String>> replacements;

  /// The spawns that happen in every run of the level, on any difficulty.
  int get fixedSpawns =>
      enemies.fold(0, (sum, enemy) => sum + enemy.fixedCount);

  /// Whether the level has spawns beyond the fixed ones: in a hidden group,
  /// in a random draw, or in a branch.
  bool get hasOptionalSpawns => enemies.any((enemy) => enemy.hasOptional);

  /// The hidden groups that are on for a stage that plays the level on
  /// [difficulty] (see [spawnsOn]), going by the level's own rules alone.
  Set<String> hiddenGroupsOn(String difficulty) => {
        for (final MapEntry(key: group, value: masks) in hiddenGroups.entries)
          if (masks.contains(levelIndexAllDifficulties) ||
              masks.contains(difficulty))
            group,
      };

  /// What replaces what for a stage that plays the level on [difficulty]
  /// (see [spawnsOn]): the enemy the level spawns to the one that comes
  /// instead. Not a chain: an enemy that comes in is not replaced again.
  Map<String, String> replacementsOn(String difficulty) =>
      replacements[levelIndexAllDifficulties] ??
      replacements[difficulty] ??
      const {};

  /// The spawns a stage always has that plays the level on [difficulty]:
  /// the fixed ones and those of the hidden groups the difficulty turns on
  /// ([hiddenGroupsOn]).
  ///
  /// A lower bound, not always the stage's total: a group that something
  /// outside the level file turns on (see [hiddenGroups]) is not counted.
  /// In the main story from chapter 10 on, some two dozen level files spawn
  /// such a group. Say so where the number is shown as a total.
  ///
  /// [difficulty] is one of [levelIndexDifficulties], and not always the
  /// stage table's `difficulty` (`StageSummary.difficulty`):
  /// - `FOUR_STAR` for a Challenge Mode stage, which shares the file of its
  ///   normal stage, and for an Adverse Environment stage (`diffGroup`
  ///   `TOUGH`), which has a file of its own that turns its groups on under
  ///   that name while the table calls the stage `NORMAL`;
  /// - `SIX_STAR` for a stage of that difficulty;
  /// - `EASY` for a story environment stage (`diffGroup` `EASY`), which
  ///   plays the file of its standard stage (see [LevelIndex.level]);
  /// - `NORMAL` for every other stage.
  int spawnsOn(String difficulty) {
    final groups = hiddenGroupsOn(difficulty);
    return enemies.fold(0, (sum, enemy) => sum + enemy.countWith(groups));
  }

  /// The entry of [enemyId], null when the level does not name it.
  LevelIndexEnemy? enemy(String enemyId) {
    for (final enemy in enemies) {
      if (enemy.enemyId == enemyId) {
        return enemy;
      }
    }
    return null;
  }

  factory LevelIndexEntry.fromJson(String levelId, Map<String, Object?> json) {
    final enemies = json['enemies'];
    final groups = json['groups'];
    final unnamed = json['unnamed'];
    final replace = json['replace'];
    return LevelIndexEntry(
      levelId: levelId,
      enemies: [
        if (enemies is List)
          for (final enemy in enemies)
            if (enemy is Map)
              LevelIndexEnemy.fromJson(Map<String, Object?>.from(enemy)),
      ],
      hiddenGroups: {
        if (groups is Map)
          for (final MapEntry(:key, :value) in groups.entries)
            if (key is String && value is List)
              key: [for (final mask in value) '$mask'],
      },
      unnamedSpawns: {
        if (unnamed is Map)
          for (final MapEntry(:key, :value) in unnamed.entries)
            if (key is String) key: _int(value),
      },
      replacements: {
        if (replace is Map)
          for (final MapEntry(:key, :value) in replace.entries)
            if (key is String && value is Map)
              key: {
                for (final MapEntry(key: from, value: to) in value.entries)
                  if (from is String && to is String) from: to,
              },
      },
    );
  }

  /// Without [levelId]: it is the entry's key in its shard.
  Map<String, Object?> toJson() => {
        if (enemies.isNotEmpty)
          'enemies': [for (final enemy in enemies) enemy.toJson()],
        if (hiddenGroups.isNotEmpty) 'groups': hiddenGroups,
        if (unnamedSpawns.isNotEmpty) 'unnamed': unnamedSpawns,
        if (replacements.isNotEmpty) 'replace': replacements,
      };
}

/// One enemy of one level.
final class LevelIndexEnemy {
  const LevelIndexEnemy({
    required this.enemyId,
    this.level = 0,
    this.overridden = false,
    this.changesStats = false,
    this.ownData = false,
    this.fixedCount = 0,
    this.hiddenCounts = const {},
    this.randomCount = 0,
    this.branchCount = 0,
    this.notCounted = false,
    this.stats,
    this.changedByRules = false,
  });

  final String enemyId;

  /// Which reinforcement level of the enemy the level uses (the `level` of
  /// its `enemy_database` entries); 0 is the plain enemy.
  ///
  /// A level may name an enemy a second time under an alias
  /// (`enemy_1056_ganwar#1`), with other changes. The two are one enemy
  /// here; this is the level of the first.
  final int level;

  /// Whether the level changes the enemy itself (stats, name, skills, ...),
  /// under any of the names it gives it.
  final bool overridden;

  /// Whether the HP, ATK, DEF or RES of the enemy are the level's own under
  /// any of the names it gives it, so that those of the enemy table do not
  /// hold there: [overridden] in one of the four, or not read from the table
  /// at all.
  final bool changesStats;

  /// Whether the level defines the enemy whole instead of reading the
  /// enemy table, under every name it gives it; its id may then be missing
  /// there.
  final bool ownData;

  /// How many the waves spawn in every run, on any difficulty.
  final int fixedCount;

  /// How many the waves spawn per hidden group, which only spawns while
  /// something turns the group on (see [LevelIndexEntry.hiddenGroups]).
  final Map<String, int> hiddenCounts;

  /// How many the waves list in random draws (a random group, or a pack
  /// that the draw of one brings along), of which each run spawns only
  /// some: an upper bound, not an expectation.
  final int randomCount;

  /// How many the level's branches list: spawns an event of the battle
  /// starts (a summon, a boss phase), each branch counted once however often
  /// it runs.
  final int branchCount;

  /// Whether the game leaves the enemy out of the number of enemies of the
  /// level: what the level says, else the enemy table.
  final bool notCounted;

  /// The level's own numbers where [changesStats]. Null where the pack does
  /// not have them: outside Integrated Strategies (`obt/roguelike`), where the
  /// level names the enemy twice with different numbers, and in an index
  /// built before the field.
  final LevelEnemyStats? stats;

  /// Whether the level's own rules change the HP, ATK, DEF or RES of the
  /// enemy on the plain difficulty, so that neither [stats] nor the numbers of
  /// the enemy table are those of the battle. Those of an emergency operation
  /// have such a rule nearly always, which this does not say. Only for
  /// Integrated Strategies, as [stats].
  final bool changedByRules;

  bool get hasOptional =>
      hiddenCounts.isNotEmpty || randomCount > 0 || branchCount > 0;

  /// Whether the level only names the enemy: no wave and no branch spawns
  /// it (another enemy summons it, or a rule outside the level file does).
  bool get isOnlyNamed => fixedCount == 0 && !hasOptional;

  /// [fixedCount] plus the spawns of the hidden [groups] that are on.
  int countWith(Set<String> groups) {
    var count = fixedCount;
    for (final MapEntry(key: group, value: spawns) in hiddenCounts.entries) {
      if (groups.contains(group)) {
        count += spawns;
      }
    }
    return count;
  }

  factory LevelIndexEnemy.fromJson(Map<String, Object?> json) {
    final hidden = json['hidden'];
    return LevelIndexEnemy(
      enemyId: json['id'] as String,
      level: _int(json['level']),
      overridden: json['overridden'] == true,
      changesStats: json['stats'] == true,
      ownData: json['ownData'] == true,
      fixedCount: _int(json['count']),
      hiddenCounts: {
        if (hidden is Map)
          for (final MapEntry(:key, :value) in hidden.entries)
            if (key is String) key: _int(value),
      },
      randomCount: _int(json['random']),
      branchCount: _int(json['branch']),
      notCounted: json['uncounted'] == true,
      stats: LevelEnemyStats.fromJson(json['values']),
      changedByRules: json['ruled'] == true,
    );
  }

  /// Only what differs from the defaults: most enemies of most levels are
  /// an id and a count.
  Map<String, Object?> toJson() => {
        'id': enemyId,
        if (level != 0) 'level': level,
        if (overridden) 'overridden': true,
        if (changesStats) 'stats': true,
        if (ownData) 'ownData': true,
        if (fixedCount != 0) 'count': fixedCount,
        if (hiddenCounts.isNotEmpty) 'hidden': hiddenCounts,
        if (randomCount != 0) 'random': randomCount,
        if (branchCount != 0) 'branch': branchCount,
        if (notCounted) 'uncounted': true,
        // Not `stats`: that is the flag [changesStats].
        if (stats != null) 'values': stats!.toJson(),
        if (changedByRules) 'ruled': true,
      };
}

/// The HP, ATK, DEF and RES a level gives an enemy, before any rule of the
/// level or its mode; null for one it leaves as the enemy table has it.
final class LevelEnemyStats {
  const LevelEnemyStats({this.hp, this.atk, this.def, this.res});

  final num? hp;
  final num? atk;
  final num? def;
  final num? res;

  /// Null when [json] is no object.
  static LevelEnemyStats? fromJson(Object? json) {
    if (json is! Map) {
      return null;
    }
    num? at(String key) => switch (json[key]) {
          final num value => value,
          _ => null,
        };
    return LevelEnemyStats(
      hp: at('hp'),
      atk: at('atk'),
      def: at('def'),
      res: at('res'),
    );
  }

  Map<String, Object?> toJson() => {
        if (hp != null) 'hp': hp,
        if (atk != null) 'atk': atk,
        if (def != null) 'def': def,
        if (res != null) 'res': res,
      };
}

int _int(Object? value) => value is num ? value.toInt() : 0;

/// One level an enemy appears in: a row of [LevelIndex.appearancesOf].
final class LevelIndexAppearance {
  const LevelIndexAppearance({required this.level, required this.enemy});

  final LevelIndexEntry level;
  final LevelIndexEnemy enemy;
}

/// The shards of a region put together, with the lookup by enemy.
final class LevelIndex {
  LevelIndex(Iterable<LevelIndexShard> shards) : levels = _merge(shards);

  /// By [levelIndexKey], in the order of the keys.
  final Map<String, LevelIndexEntry> levels;

  static Map<String, LevelIndexEntry> _merge(
    Iterable<LevelIndexShard> shards,
  ) {
    final all = {for (final shard in shards) ...shard.levels};
    return {for (final key in all.keys.toList()..sort()) key: all[key]!};
  }

  late final Map<String, List<LevelIndexAppearance>> _byEnemy = () {
    final byEnemy = <String, List<LevelIndexAppearance>>{};
    for (final level in levels.values) {
      for (final enemy in level.enemies) {
        (byEnemy[enemy.enemyId] ??= []).add(
          LevelIndexAppearance(level: level, enemy: enemy),
        );
      }
    }
    return byEnemy;
  }();

  late final Map<String, List<LevelIndexEntry>> _byUnnamed = () {
    final byEnemy = <String, List<LevelIndexEntry>>{};
    for (final level in levels.values) {
      for (final enemyId in level.unnamedSpawns.keys) {
        (byEnemy[enemyId] ??= []).add(level);
      }
    }
    return byEnemy;
  }();

  /// The entry of the level [levelId] (any casing), null when the index
  /// lacks it. Upstream has no file for the levels of some old events, nor
  /// for the story environment stages of the main story: their level ids
  /// (`Obt/Main/level_easy_10-08`) name no file, the game plays the file of
  /// the standard stage (`level_main_10-08`) under its `EASY` rules.
  LevelIndexEntry? level(String levelId) => levels[levelIndexKey(levelId)];

  /// Every level that names [enemyId], in the order of the level ids.
  List<LevelIndexAppearance> appearancesOf(String enemyId) =>
      _byEnemy[enemyId] ?? const [];

  /// Every level that spawns [enemyId] without naming it
  /// ([LevelIndexEntry.unnamedSpawns]), in the order of the level ids: where
  /// the enemy may appear besides [appearancesOf].
  List<LevelIndexEntry> unnamedSpawnsOf(String enemyId) =>
      _byUnnamed[enemyId] ?? const [];

  /// Every enemy id some level names.
  Iterable<String> get enemyIds => _byEnemy.keys;
}
