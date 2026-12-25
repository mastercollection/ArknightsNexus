import '../../../domain/packs/level_index.dart';
import '../../../domain/packs/pack_spec.dart';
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
    final shards = <String, Map<String, LevelIndexEntry>>{};
    // Sorted ids, so every shard lists its levels in order.
    for (final levelId in directory.levelIds()) {
      final json = directory.read(levelId);
      final level = json == null ? null : RawIndexLevel.tryParse(json);
      if (level == null) {
        continue;
      }
      final key = levelIndexKey(levelId);
      (shards[levelIndexShardOf(key)] ??= {})[key] = indexLevel(key, level);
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

  @override
  Map<String, Object?> encode(LevelIndexShard data) => data.toJson();

  @override
  LevelIndexShard decode(Map<String, Object?> json) =>
      LevelIndexShard.fromJson(json);
}

/// The index entry of the level file [level], stored as [levelId].
///
/// Only the enemies of `enemyDbRefs` are listed: those are the ones the
/// game loads for the level, so a spawn of anything else (branches left over
/// from another level have some) cannot happen. A spawn is fixed unless it
/// is in a branch, in a random draw or in a hidden group, in that order: a
/// random spawn of a hidden group is counted as random.
LevelIndexEntry indexLevel(String levelId, RawIndexLevel level) {
  final tallies = <String, _Tally>{};
  for (final ref in level.enemyRefs) {
    final id = _enemyId(ref.id);
    if (id.isEmpty) {
      continue;
    }
    final tally = tallies[id];
    if (tally == null) {
      tallies[id] = _Tally(ref);
    } else {
      // `enemy_1056_ganwar#1` beside `enemy_1056_ganwar`: the same enemy
      // a second time, with other changes.
      tally
        ..overridden |= ref.overridden
        ..ownData |= !ref.useDb;
    }
  }

  final spawnedGroups = <String>{};
  for (final spawn in level.spawns) {
    final tally = tallies[_enemyId(spawn.key)];
    if (tally == null) {
      continue;
    }
    final group = spawn.hiddenGroup;
    if (spawn.inBranch) {
      tally.branch += spawn.count;
    } else if (spawn.randomGroup != null) {
      tally.random += spawn.count;
    } else if (group != null) {
      tally.hidden[group] = (tally.hidden[group] ?? 0) + spawn.count;
      spawnedGroups.add(group);
    } else {
      tally.fixed += spawn.count;
    }
  }

  // A group is on where a rule enables it and none disables it.
  final enabled = <String, Set<String>>{};
  final disabled = <String, Set<String>>{};
  for (final rule in level.groupRules) {
    if (spawnedGroups.contains(rule.group)) {
      ((rule.enable ? enabled : disabled)[rule.group] ??= {})
          .add(rule.difficultyMask);
    }
  }
  final hiddenGroups = <String, List<String>>{};
  for (final group in enabled.keys.toList()..sort()) {
    final off = disabled[group] ?? const <String>{};
    final masks = off.contains(levelIndexAllDifficulties)
        ? const <String>[]
        : (enabled[group]!.difference(off).toList()..sort());
    if (masks.isNotEmpty) {
      hiddenGroups[group] = masks;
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
          ownData: tally.ownData,
          fixedCount: tally.fixed,
          hiddenCounts: {
            for (final group in tally.hidden.keys.toList()..sort())
              group: tally.hidden[group]!,
          },
          randomCount: tally.random,
          branchCount: tally.branch,
        ),
    ],
    hiddenGroups: hiddenGroups,
  );
}

/// The enemy of a ref or spawn key: a level that uses an enemy twice gives
/// the second one an alias after a `#`.
String _enemyId(String key) {
  final alias = key.indexOf('#');
  return (alias < 0 ? key : key.substring(0, alias)).trim();
}

class _Tally {
  _Tally(RawIndexEnemyRef ref)
      : level = ref.level,
        overridden = ref.overridden,
        ownData = !ref.useDb;

  final int level;
  bool overridden;
  bool ownData;
  int fixed = 0;
  final hidden = <String, int>{};
  int random = 0;
  int branch = 0;
}
