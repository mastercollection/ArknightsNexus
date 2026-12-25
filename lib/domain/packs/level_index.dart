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
/// (`activities`), so that a reader of everything asks for some twenty
/// files and a reader of one mode for one.
///
/// An event's own folder (`activities/act12side`) is not a shard: there
/// are over eighty of them, a few kilobytes each.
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

/// The difficulty mask of a rule that holds on every difficulty.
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
  });

  /// See [levelIndexKey].
  final String levelId;

  /// Every enemy the level names, in the level's order, each once.
  final List<LevelIndexEnemy> enemies;

  /// The hidden groups the level's own rules turn on, each with the
  /// difficulties (`NORMAL`, `FOUR_STAR`, `SIX_STAR`, `EASY`, or
  /// [levelIndexAllDifficulties]) it is on in. Only groups some spawn of
  /// [enemies] belongs to are listed.
  ///
  /// A group missing here is turned on by something outside the level file,
  /// if at all: a rule of the stage table, an Integrated Strategies
  /// collectible, a script.
  final Map<String, List<String>> hiddenGroups;

  /// The spawns that happen in every run of the level, on any difficulty.
  int get fixedSpawns =>
      enemies.fold(0, (sum, enemy) => sum + enemy.fixedCount);

  /// Whether the level has spawns beyond the fixed ones: in a hidden group,
  /// in a random draw, or in a branch.
  bool get hasOptionalSpawns => enemies.any((enemy) => enemy.hasOptional);

  /// The hidden groups that are on for a stage of [difficulty]
  /// (`StageSummary.difficulty`), going by the level's own rules alone.
  Set<String> hiddenGroupsOn(String difficulty) => {
        for (final MapEntry(key: group, value: masks) in hiddenGroups.entries)
          if (masks.contains(levelIndexAllDifficulties) ||
              masks.contains(difficulty))
            group,
      };

  /// The spawns a stage of [difficulty] always has: the fixed ones and those
  /// of the hidden groups its difficulty turns on ([hiddenGroupsOn]).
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
    );
  }

  /// Without [levelId]: it is the entry's key in its shard.
  Map<String, Object?> toJson() => {
        if (enemies.isNotEmpty)
          'enemies': [for (final enemy in enemies) enemy.toJson()],
        if (hiddenGroups.isNotEmpty) 'groups': hiddenGroups,
      };
}

/// One enemy of one level.
final class LevelIndexEnemy {
  const LevelIndexEnemy({
    required this.enemyId,
    this.level = 0,
    this.overridden = false,
    this.ownData = false,
    this.fixedCount = 0,
    this.hiddenCounts = const {},
    this.randomCount = 0,
    this.branchCount = 0,
  });

  final String enemyId;

  /// Which reinforcement level of the enemy the level uses (the `level` of
  /// its `enemy_database` entries); 0 is the plain enemy.
  final int level;

  /// Whether the level changes the enemy itself (stats, name, skills, ...).
  final bool overridden;

  /// Whether the level defines the enemy whole instead of reading the
  /// enemy table; its id may then be missing there.
  final bool ownData;

  /// How many the waves spawn in every run, on any difficulty.
  final int fixedCount;

  /// How many the waves spawn per hidden group, which only spawns while
  /// something turns the group on (see [LevelIndexEntry.hiddenGroups]).
  final Map<String, int> hiddenCounts;

  /// How many the waves list in random draws, of which each run spawns only
  /// some: an upper bound, not an expectation.
  final int randomCount;

  /// How many the level's branches list: spawns an event of the battle
  /// starts (a summon, a boss phase), each branch counted once however often
  /// it runs.
  final int branchCount;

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
      ownData: json['ownData'] == true,
      fixedCount: _int(json['count']),
      hiddenCounts: {
        if (hidden is Map)
          for (final MapEntry(:key, :value) in hidden.entries)
            if (key is String) key: _int(value),
      },
      randomCount: _int(json['random']),
      branchCount: _int(json['branch']),
    );
  }

  /// Only what differs from the defaults: most enemies of most levels are
  /// an id and a count.
  Map<String, Object?> toJson() => {
        'id': enemyId,
        if (level != 0) 'level': level,
        if (overridden) 'overridden': true,
        if (ownData) 'ownData': true,
        if (fixedCount != 0) 'count': fixedCount,
        if (hiddenCounts.isNotEmpty) 'hidden': hiddenCounts,
        if (randomCount != 0) 'random': randomCount,
        if (branchCount != 0) 'branch': branchCount,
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

  /// The entry of the level [levelId] (any casing), null when the index
  /// lacks it: upstream has no file for some old levels.
  LevelIndexEntry? level(String levelId) => levels[levelIndexKey(levelId)];

  /// Every level that names [enemyId], in the order of the level ids.
  List<LevelIndexAppearance> appearancesOf(String enemyId) =>
      _byEnemy[enemyId] ?? const [];

  /// Every enemy id some level names.
  Iterable<String> get enemyIds => _byEnemy.keys;
}
