import '../../../domain/packs/level_index.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../raw_models/enemy_database.dart';
import '../../../raw_models/level_index_level.dart';

/// The level index: for every level file of a region, the enemies it names
/// and how many of each its waves spawn (see `level_index.dart`).
const levelIndexPack = LevelIndexPackSpec();

/// Reads no table, only the region's level files, so it is built where the
/// site generator has them (`--levels-dir`) and nowhere else: a device
/// cannot download a few thousand files of some 90 KB each.
///
/// One shard per folder group ([levelIndexShardOf]); ask `PackService.shards`
/// for the ones a region has.
final class LevelIndexPackSpec extends PackSpec<LevelIndexShard> {
  const LevelIndexPackSpec();

  @override
  String get id => 'level_index';

  @override
  int get formatVersion => 1;

  /// 2: the replacement rules. 3: which enemies have other stats. 4: which
  /// do not count, and the numbers of Integrated Strategies. 5: which of
  /// those the rules of the level change.
  @override
  int get buildRevision => 5;

  @override
  List<String> get tables => const [];

  @override
  bool get needsLevels => true;

  @override
  Map<String, LevelIndexShard> normalize(PackInput input) {
    final directory = input.levels;
    if (directory == null) {
      throw StateError('The level index needs the level files');
    }
    final table = directory.read(_enemyTable);
    if (table == null) {
      // Without it every enemy would count: better no new index than that.
      throw StateError(
        'No $_enemyTable under the levels folder of ${input.region.value}',
      );
    }
    final uncounted = _uncountedIn(RawEnemyDatabase.fromJson(table));
    final shards = <String, Map<String, LevelIndexEntry>>{};
    // Sorted ids, so every shard lists its levels in order.
    for (final levelId in directory.levelIds()) {
      final json = directory.read(levelId);
      final level = json == null ? null : RawIndexLevel.tryParse(json);
      if (level == null) {
        continue;
      }
      final key = levelIndexKey(levelId);
      final shard = levelIndexShardOf(key);
      (shards[shard] ??= {})[key] = indexLevel(
        key,
        level,
        uncounted: uncounted,
        // The stage pages read the level file itself; only the enemy list of
        // Integrated Strategies shows numbers from here.
        withStats: shard == _statsShard,
      );
    }
    if (shards.isEmpty) {
      // An empty result would take the published index off the site. No
      // level at all means the folder is not what it should be.
      throw StateError(
        'No level file under the levels folder of ${input.region.value}',
      );
    }
    return {
      for (final MapEntry(key: shard, value: levels) in shards.entries)
        shard: LevelIndexShard(levels: levels),
    };
  }

  /// The file under the levels folder that is no level.
  static const _enemyTable = 'enemydata/enemy_database';

  static const _statsShard = 'obt_roguelike';

  /// The enemies [table] itself leaves out of the number of enemies: what
  /// the snapshot calls `EnemyEntry.notCounted`.
  static Set<String> _uncountedIn(RawEnemyDatabase table) => {
        for (final id in table.enemies.keys)
          if (table.resolve(id, 0)?.notCountInTotal
              case RawDefined(defined: true, value: true))
            id,
      };

  @override
  Map<String, Object?> encode(LevelIndexShard data) => data.toJson();

  @override
  LevelIndexShard decode(Map<String, Object?> json) =>
      LevelIndexShard.fromJson(json);
}

/// The difficulty of an operation that is not an emergency one.
const _plainDifficulty = 'NORMAL';

/// The index entry of the level file [level], stored as [levelId].
///
/// Only the enemies of `enemyDbRefs` are listed as enemies: those are the
/// ones the game loads for the level, and in the real files every spawn of
/// a wave is of one of them. Branches are not so tidy: about a hundred
/// levels per region have some that spawn an enemy the level does not name
/// (most are Reclamation Algorithm nodes; the rest Stronghold Protocol,
/// co-op events and a few single stages). Those spawns are kept apart, in
/// [LevelIndexEntry.unnamedSpawns].
///
/// A spawn of a listed enemy is fixed unless it is in a branch, decided by
/// a random draw or in a hidden group, in that order: a random spawn of a
/// hidden group is counted as random.
///
/// [uncounted] are the enemies the enemy table leaves out of the number of
/// enemies; a level that says something itself is right. [withStats] keeps
/// the numbers a level gives its enemies, and whether its rules change them.
LevelIndexEntry indexLevel(
  String levelId,
  RawIndexLevel level, {
  Set<String> uncounted = const {},
  bool withStats = false,
}) {
  final tallies = <String, _Tally>{};
  for (final ref in level.enemyRefs) {
    final id = _enemyId(ref.id);
    if (id.isEmpty) {
      continue;
    }
    final notCounted = ref.notCounted ?? uncounted.contains(id);
    final tally = tallies[id];
    if (tally == null) {
      tallies[id] = _Tally(ref, notCounted: notCounted);
    } else {
      // `enemy_1056_ganwar#1` beside `enemy_1056_ganwar`: the same enemy
      // a second time, with other changes. The id is missing from the
      // enemy table only when none of its refs reads the table.
      tally
        ..overridden |= ref.overridden
        ..changesStats |= ref.changesStats
        ..ownData &= !ref.useDb
        ..notCounted &= notCounted
        ..addStats(ref.stats);
    }
  }

  final spawnedGroups = <String>{};
  final spawnKeys = <String>{};
  final unnamed = <String, int>{};
  for (final spawn in level.spawns) {
    spawnKeys.add(spawn.key);
    final id = _enemyId(spawn.key);
    final tally = tallies[id];
    if (tally == null) {
      // A few actions spawn nothing: no key.
      if (id.isNotEmpty) {
        unnamed[id] = (unnamed[id] ?? 0) + spawn.count;
      }
      continue;
    }
    final group = spawn.hiddenGroup;
    if (spawn.inBranch) {
      tally.branch += spawn.count;
    } else if (spawn.isRandom) {
      tally.random += spawn.count;
    } else if (group != null) {
      tally.hidden[group] = (tally.hidden[group] ?? 0) + spawn.count;
      spawnedGroups.add(group);
    } else {
      tally.fixed += spawn.count;
    }
  }

  final states = <String, _GroupState>{};
  for (final rule in level.groupRules) {
    if (spawnedGroups.contains(rule.group)) {
      (states[rule.group] ??= _GroupState()).apply(rule);
    }
  }
  final hiddenGroups = <String, List<String>>{};
  for (final group in states.keys.toList()..sort()) {
    final difficulties = states[group]!.difficulties();
    if (difficulties.isNotEmpty) {
      hiddenGroups[group] = difficulties;
    }
  }

  return LevelIndexEntry(
    levelId: levelId,
    enemies: [
      for (final MapEntry(key: id, value: tally) in tallies.entries)
        LevelIndexEnemy(
          enemyId: id,
          level: tally.level,
          overridden: tally.overridden,
          changesStats: tally.changesStats,
          ownData: tally.ownData,
          fixedCount: tally.fixed,
          hiddenCounts: {
            for (final group in tally.hidden.keys.toList()..sort())
              group: tally.hidden[group]!,
          },
          randomCount: tally.random,
          branchCount: tally.branch,
          notCounted: tally.notCounted,
          stats: withStats ? tally.levelStats : null,
          changedByRules: withStats &&
              level.statRules.any(
                (rule) =>
                    rule.difficulties.contains(_plainDifficulty) &&
                    rule.appliesTo(id),
              ),
        ),
    ],
    hiddenGroups: hiddenGroups,
    unnamedSpawns: {
      for (final id in unnamed.keys.toList()..sort()) id: unnamed[id]!,
    },
    replacements: _replacements([
      for (final rule in level.replaceRules)
        // A level that is put together with others repeats their rules.
        if (spawnKeys.contains(rule.from) || tallies.containsKey(rule.from))
          rule,
    ]),
  );
}

/// What replaces what per difficulty, as [LevelIndexEntry.replacements] has
/// it. Of two rules for one enemy the later one holds.
Map<String, Map<String, String>> _replacements(
  List<RawIndexReplaceRule> rules,
) {
  if (rules.isEmpty) {
    return const {};
  }
  final difficulties = {
    ...levelIndexDifficulties,
    for (final rule in rules) ...rule.difficulties.names,
  }.toList()
    ..sort();
  final byDifficulty = {
    for (final difficulty in difficulties)
      difficulty: {
        for (final rule in rules)
          if (rule.difficulties.contains(difficulty))
            rule.from: _enemyId(rule.to),
      },
  };
  final first = byDifficulty.values.first;
  final everywhere = byDifficulty.values.every(
    (map) =>
        map.length == first.length &&
        map.entries.every((entry) => first[entry.key] == entry.value),
  );
  return everywhere && first.isNotEmpty
      ? {levelIndexAllDifficulties: first}
      : {
          for (final MapEntry(:key, :value) in byDifficulty.entries)
            if (value.isNotEmpty) key: value,
        };
}

/// Where the rules of a level leave one hidden group: on or off per
/// difficulty, each rule replacing what the ones before it said for the
/// difficulties it holds on.
class _GroupState {
  /// The state on the difficulties no rule names.
  bool _elsewhere = false;

  /// The state on the difficulties rules name.
  final _named = <String, bool>{};

  void apply(RawIndexGroupRule rule) {
    if (rule.everyDifficulty) {
      _elsewhere = rule.enable;
      _named.clear();
    } else {
      for (final difficulty in rule.difficulties) {
        _named[difficulty] = rule.enable;
      }
    }
  }

  /// The difficulties the group is on in, sorted;
  /// [levelIndexAllDifficulties] alone when it is on in every one.
  List<String> difficulties() {
    final on = <String>[
      for (final difficulty in {...levelIndexDifficulties, ..._named.keys})
        if (_named[difficulty] ?? _elsewhere) difficulty,
    ]..sort();
    final everywhere = _named.values.every((state) => state) &&
        (_elsewhere || levelIndexDifficulties.every(_named.containsKey));
    return everywhere && on.isNotEmpty ? const [levelIndexAllDifficulties] : on;
  }
}

/// The enemy of a ref or spawn key: a level that uses an enemy twice gives
/// the second one an alias after a `#`.
String _enemyId(String key) {
  final alias = key.indexOf('#');
  return (alias < 0 ? key : key.substring(0, alias)).trim();
}

class _Tally {
  _Tally(RawIndexEnemyRef ref, {required this.notCounted})
      : level = ref.level,
        overridden = ref.overridden,
        changesStats = ref.changesStats,
        ownData = !ref.useDb,
        _stats = ref.stats;

  final int level;
  bool overridden;
  bool changesStats;
  bool ownData;
  bool notCounted;

  /// Null once two names of the enemy have different numbers.
  Map<String, num>? _stats;
  int fixed = 0;
  final hidden = <String, int>{};
  int random = 0;
  int branch = 0;

  /// The numbers of another name the level gives the enemy. The counts are
  /// those of all its names, so no number may hold for some of them only.
  void addStats(Map<String, num> stats) {
    final known = _stats;
    if (known == null ||
        known.length != stats.length ||
        known.entries.any((entry) => stats[entry.key] != entry.value)) {
      _stats = null;
    }
  }

  LevelEnemyStats? get levelStats {
    final stats = _stats;
    return stats == null || stats.isEmpty
        ? null
        : LevelEnemyStats(
            hp: stats['maxHp'],
            atk: stats['atk'],
            def: stats['def'],
            res: stats['magicResistance'],
          );
  }
}
