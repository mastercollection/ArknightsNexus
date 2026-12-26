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

  /// The `level_hidden_group_enable` and `level_hidden_group_disable` runes,
  /// in the level's order: where two contradict, the later one holds.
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
        final names = entry['valueStr'];
        if (entry['key'] != 'key' || names is! String) {
          continue;
        }
        // One name in every level so far; the game's other lists of ids are
        // `a|b|c`.
        for (final group in names.split('|')) {
          if (group.trim().isNotEmpty) {
            rules.add(
              RawIndexGroupRule.ofMask(
                enable: enable,
                group: group.trim(),
                difficultyMask: rune['difficultyMask'],
              ),
            );
          }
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
    this.randomPack,
    this.inBranch = false,
  });

  /// The enemy id. Empty in a few actions that spawn nothing.
  final String key;
  final int count;

  /// Set on spawns that only run while something turns the group on.
  final String? hiddenGroup;

  /// `randomSpawnGroupKey`: set on actions of which each battle draws one
  /// per group, by weight.
  final String? randomGroup;

  /// `randomSpawnGroupPackKey`: set on actions that run together. A pack
  /// runs when the draw of a random group picks the one action of the pack
  /// that is in the group; the others carry the pack's name alone.
  final String? randomPack;

  /// Whether the action is in a branch (run by an event of the battle)
  /// rather than in a wave.
  final bool inBranch;

  /// Whether a draw decides if the spawn happens: it is in a random group,
  /// or in a pack that one picks.
  bool get isRandom => randomGroup != null || randomPack != null;

  factory RawIndexSpawn.fromJson(
    Map<String, Object?> json, {
    required bool inBranch,
  }) {
    return RawIndexSpawn(
      key: rawString(json, 'key'),
      count: rawInt(json, 'count'),
      hiddenGroup: _group(json['hiddenGroup']),
      randomGroup: _group(json['randomSpawnGroupKey']),
      randomPack: _group(json['randomSpawnGroupPackKey']),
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
    this.everyDifficulty = false,
    this.difficulties = const {},
  });

  /// A rule of the rune whose `difficultyMask` is [difficultyMask]: `ALL`,
  /// one difficulty (`NORMAL`, `FOUR_STAR`, `SIX_STAR`, `EASY`), several
  /// (`NORMAL, FOUR_STAR`), `NONE`, or a number.
  ///
  /// A number is a sum of the game's difficulty flags ([difficultyFlags]),
  /// written where the sum has no name of its own: a single level has one,
  /// 7, every difficulty but `SIX_STAR`. The flag values are in no table.
  /// They are the game's `Difficulty` enum as it is known (`ALL` is 15), an
  /// assumption the files support only so far as 7 is not written `ALL`.
  factory RawIndexGroupRule.ofMask({
    required bool enable,
    required String group,
    required Object? difficultyMask,
  }) {
    final difficulties = <String>{};
    var every = false;
    if (difficultyMask is num) {
      final mask = difficultyMask.toInt();
      for (final MapEntry(key: name, value: flag) in difficultyFlags.entries) {
        if (mask & flag != 0) {
          difficulties.add(name);
        }
      }
      every = difficulties.length == difficultyFlags.length;
    } else if (difficultyMask is String) {
      for (final part in difficultyMask.split(_maskSeparator)) {
        if (part == _all) {
          every = true;
        } else if (part.isNotEmpty && part != _none) {
          difficulties.add(part);
        }
      }
    }
    return RawIndexGroupRule(
      enable: enable,
      group: group,
      everyDifficulty: every,
      difficulties: every ? const {} : difficulties,
    );
  }

  /// The game's difficulty flags, by the names the level files use.
  static const difficultyFlags = {
    'NORMAL': 1,
    'FOUR_STAR': 2,
    'EASY': 4,
    'SIX_STAR': 8,
  };

  static const _all = 'ALL';
  static const _none = 'NONE';
  static final _maskSeparator = RegExp(r'[,|\s]+');

  final bool enable;
  final String group;

  /// Whether the rule holds whatever the stage's difficulty is.
  final bool everyDifficulty;

  /// The difficulties the rule holds on; empty with [everyDifficulty].
  final Set<String> difficulties;
}
