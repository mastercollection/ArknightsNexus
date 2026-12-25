import 'raw_helpers.dart';

/// What the level index reads of a level file under `gamedata/levels`: the
/// enemies it names, every spawn of its waves and branches, and the rules
/// that turn hidden groups of spawns on or off.
///
/// Its own model: `level_data.dart` is the stage page's and parses the whole
/// battle, which costs too much over the thousands of files of a region.
class RawIndexLevel {
  const RawIndexLevel({
    this.enemyRefs = const [],
    this.spawns = const [],
    this.groupRules = const [],
  });

  /// `enemyDbRefs`.
  final List<RawIndexEnemyRef> enemyRefs;

  /// The `SPAWN` actions of `waves[].fragments[].actions[]`, then those of
  /// `branches.*.phases[].actions[]`.
  final List<RawIndexSpawn> spawns;

  /// The `level_hidden_group_enable` and `level_hidden_group_disable` runes.
  final List<RawIndexGroupRule> groupRules;

  /// Null when [json] is not a level: the levels folder also holds
  /// `enemydata/enemy_database.json` and `levels_meta.json`.
  static RawIndexLevel? tryParse(Map<String, Object?> json) {
    if (!json.containsKey('waves') || !json.containsKey('enemyDbRefs')) {
      return null;
    }
    final spawns = <RawIndexSpawn>[];
    void addSpawns(Object? actions, {required bool inBranch}) {
      for (final action in _maps(actions)) {
        if (action['actionType'] == _spawn) {
          spawns.add(RawIndexSpawn.fromJson(action, inBranch: inBranch));
        }
      }
    }

    for (final wave in _maps(json['waves'])) {
      for (final fragment in _maps(wave['fragments'])) {
        addSpawns(fragment['actions'], inBranch: false);
      }
    }
    // A map of branch name to its phases; null or `{}` in most levels.
    for (final branch in rawMap(json['branches']).values) {
      for (final phase in _maps(rawMap(branch)['phases'])) {
        addSpawns(phase['actions'], inBranch: true);
      }
    }

    final rules = <RawIndexGroupRule>[];
    for (final rune in _maps(json['runes'])) {
      final enable = switch (rune['key']) {
        'level_hidden_group_enable' => true,
        'level_hidden_group_disable' => false,
        _ => null,
      };
      if (enable == null) {
        continue;
      }
      for (final entry in _maps(rune['blackboard'])) {
        // The group's name is the string of the entry `key`; an entry
        // `rune_alias` beside it names the rule for the stage table.
        final group = entry['valueStr'];
        if (entry['key'] == 'key' && group is String && group.isNotEmpty) {
          rules.add(
            RawIndexGroupRule(
              enable: enable,
              group: group,
              difficultyMask: '${rune['difficultyMask'] ?? ''}',
            ),
          );
        }
      }
    }

    return RawIndexLevel(
      enemyRefs: [
        for (final ref in _maps(json['enemyDbRefs']))
          RawIndexEnemyRef.fromJson(ref),
      ],
      spawns: spawns,
      groupRules: rules,
    );
  }

  static const _spawn = 'SPAWN';
}

/// The maps of a JSON array, each as it was decoded (no copy: a level has
/// hundreds of actions). Anything else, upstream's `{}` for an empty array
/// included, is no entry.
Iterable<Map<String, Object?>> _maps(Object? value) =>
    value is List ? value.whereType<Map<String, Object?>>() : const [];

/// An entry of a level's `enemyDbRefs`.
class RawIndexEnemyRef {
  const RawIndexEnemyRef({
    required this.id,
    this.level = 0,
    this.useDb = true,
    this.overridden = false,
  });

  final String id;

  /// Which `enemy_database` level entry of [id] the level uses.
  final int level;

  /// False when the level's `overwrittenData` is the whole enemy rather
  /// than a patch of its `enemy_database` entry.
  final bool useDb;

  /// Whether `overwrittenData` sets anything: a field it marks `m_defined`,
  /// or skills, talent values or skill point data, which replace the
  /// enemy's whole.
  final bool overridden;

  factory RawIndexEnemyRef.fromJson(Map<String, Object?> json) {
    return RawIndexEnemyRef(
      id: rawString(json, 'id'),
      level: rawInt(json, 'level'),
      useDb: rawBool(json, 'useDb', defaultValue: true),
      overridden: _definesSomething(json['overwrittenData']),
    );
  }

  /// Upstream writes every field of an enemy as `{m_defined, m_value}` and
  /// leaves `m_defined` false where the entry keeps the table's value, so an
  /// `overwrittenData` may be present and change nothing.
  static bool _definesSomething(Object? value) {
    if (value is List) {
      return value.isNotEmpty;
    }
    if (value is! Map) {
      return false;
    }
    if (value.containsKey('m_defined')) {
      return value['m_defined'] == true;
    }
    // Plain fields: null where the entry keeps the table's.
    if (value['spData'] is Map) {
      return true;
    }
    return value.values.any(_definesSomething);
  }
}

/// A `SPAWN` action of a level.
class RawIndexSpawn {
  const RawIndexSpawn({
    required this.key,
    required this.count,
    this.hiddenGroup,
    this.randomGroup,
    this.inBranch = false,
  });

  /// The enemy id. Empty in a few actions that spawn nothing.
  final String key;
  final int count;

  /// Set on spawns that only run while something turns the group on.
  final String? hiddenGroup;

  /// `randomSpawnGroupKey`: set on spawns of which only some of the group
  /// run, drawn per battle.
  final String? randomGroup;

  /// Whether the action is in a branch (run by an event of the battle)
  /// rather than in a wave.
  final bool inBranch;

  factory RawIndexSpawn.fromJson(
    Map<String, Object?> json, {
    required bool inBranch,
  }) {
    return RawIndexSpawn(
      key: rawString(json, 'key'),
      count: rawInt(json, 'count'),
      hiddenGroup: _group(json['hiddenGroup']),
      randomGroup: _group(json['randomSpawnGroupKey']),
      inBranch: inBranch,
    );
  }

  static String? _group(Object? value) =>
      value is String && value.isNotEmpty ? value : null;
}

/// A rune of a level that turns a hidden group on or off.
class RawIndexGroupRule {
  const RawIndexGroupRule({
    required this.enable,
    required this.group,
    required this.difficultyMask,
  });

  final bool enable;
  final String group;

  /// `ALL`, `NORMAL`, `FOUR_STAR`, `SIX_STAR`, `EASY`: the stage difficulty
  /// the rule holds on. One upstream level has a number instead.
  final String difficultyMask;
}
