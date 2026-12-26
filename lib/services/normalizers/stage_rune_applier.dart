import 'dart:math' as math;

import '../../domain/stage.dart';
import '../../raw_models/level_data.dart';
import '../../raw_models/raw_helpers.dart';

/// The difficulty the level of [stage] is played at: which runes of the
/// level file hold for it.
///
/// Challenge Mode shares the level file of its normal stage and adds the
/// `FOUR_STAR` runes; an Adverse Environment stage has a file of its own
/// whose extra rules are marked `FOUR_STAR` too, though the stage table
/// calls its difficulty `NORMAL`.
String stageRuneDifficulty(StageSummary stage) {
  if (stage.difficulty == 'SIX_STAR') {
    return 'SIX_STAR';
  }
  if (stage.isChallengeMode || stage.diffGroup == 'TOUGH') {
    return 'FOUR_STAR';
  }
  return stage.diffGroup == 'EASY' ? 'EASY' : 'NORMAL';
}

/// Whether a rune marked [mask] holds at [difficulty]. A mask names one
/// difficulty, several (`NORMAL, FOUR_STAR`) or `ALL`.
bool runeAppliesAt(String mask, String difficulty) {
  for (final part in mask.split(RegExp(r'[,|\s]+'))) {
    if (part == 'ALL' || part == difficulty) {
      return true;
    }
  }
  return false;
}

/// The rules of one level at one difficulty, and what they do to the
/// numbers the stage page shows.
///
/// Read: life points, enemy attribute multipliers (for every enemy or the
/// listed ones), DP recovery, initial and maximum DP, the deployment limit,
/// enemies replaced by others, spawn groups and devices switched on or off,
/// and the attribute multipliers of the player's units (listed, not
/// applied: the page shows no number of theirs). Every other rune comes
/// back in [rules] as the level writes it, uninterpreted.
class StageRuneApplier {
  StageRuneApplier._({
    required this.difficulty,
    required this.rules,
    required this.initialDangerLevel,
    required int? lifePoint,
    required int? maxCost,
    required double costRecoveryScale,
    required int initialCostAdd,
    required int deployLimitAdd,
    required List<_EnemyFactors> enemyFactors,
    required Map<String, bool> groupStates,
    required Set<String> knownGroups,
    required Map<String, String> replacements,
    required Set<String> enabledAliases,
  })  : _lifePoint = lifePoint,
        _maxCost = maxCost,
        _costRecoveryScale = costRecoveryScale,
        _initialCostAdd = initialCostAdd,
        _deployLimitAdd = deployLimitAdd,
        _enemyFactors = enemyFactors,
        _groupStates = groupStates,
        _knownGroups = knownGroups,
        _replacements = replacements,
        _enabledAliases = enabledAliases;

  factory StageRuneApplier(RawLevelData level, {String difficulty = 'NORMAL'}) {
    final rules = <StageRule>[];
    int? lifePoint;
    int? maxCost;
    var costRecoveryScale = 1.0;
    var initialCostAdd = 0;
    var deployLimitAdd = 0;
    final enemyFactors = <_EnemyFactors>[];
    final groupStates = <String, bool>{};
    final knownGroups = <String>{};
    final replacements = <String, String>{};
    final enabledAliases = <String>{};

    // A group some rune of the file switches is off wherever that rune
    // does not hold, the conditions a six-star player may add included.
    for (final rune in [
      ...level.runes,
      for (final runes in level.optionalRunes.values) ...runes,
    ]) {
      if (_groupKeys.contains(rune.key)) {
        knownGroups.addAll(_ids(_text(rune.blackboard, 'key')));
      }
    }

    for (final rune in level.runes) {
      if (!runeAppliesAt(rune.difficultyMask, difficulty)) {
        continue;
      }
      // What the kind of the rune reads; the rest is listed as written.
      final read = <RawBlackboard>[];
      var kind = StageRuleKind.other;
      switch (rune.key) {
        case 'global_lifepoint' || 'gbuff_lifepoint':
          final value = _number(rune.blackboard, 'value');
          if (value != null) {
            kind = StageRuleKind.lifePoint;
            lifePoint = value.round();
            read.add(_entry(rune.blackboard, 'value')!);
          }
        case 'enemy_attribute_mul' || 'ebuff_attribute':
          final factors = <String, double>{};
          for (final entry in rune.blackboard) {
            final field = enemyAttributeFields[entry.key];
            if (field != null && entry.valueStr == null) {
              factors[field] = entry.value ?? 1;
              read.add(entry);
            }
          }
          if (factors.isNotEmpty) {
            kind = StageRuleKind.enemyAttributes;
            for (final name in const ['enemy', 'enemy_exclude']) {
              final entry = _entry(rune.blackboard, name);
              if (entry?.valueStr != null) {
                read.add(entry!);
              }
            }
            enemyFactors.add(
              _EnemyFactors(
                factors: factors,
                only: _ids(_text(rune.blackboard, 'enemy')).toSet(),
                except: _ids(_text(rune.blackboard, 'enemy_exclude')).toSet(),
              ),
            );
          }
        case 'global_cost_recovery_mul' || 'cbuff_cost_recovery':
          final scale = _number(rune.blackboard, 'scale');
          if (scale != null && scale > 0) {
            kind = StageRuleKind.costRecovery;
            costRecoveryScale *= scale;
            read.add(_entry(rune.blackboard, 'scale')!);
          }
        case 'global_initial_cost_add':
          final value = _number(rune.blackboard, 'value');
          if (value != null) {
            kind = StageRuleKind.initialCost;
            initialCostAdd += value.round();
            read.add(_entry(rune.blackboard, 'value')!);
          }
        case 'cbuff_max_cost':
          // What is left of it (`max_cost_ceil`, how far the level itself
          // lets the limit grow again) is listed as written.
          final value = _number(rune.blackboard, 'max_cost');
          if (value != null && value >= 0) {
            kind = StageRuleKind.maxCost;
            maxCost = value.round();
            read.add(_entry(rune.blackboard, 'max_cost')!);
          }
        case 'char_attribute_mul' || 'cbuff_attribute':
          // For every unit of the player, or for those `char` lists. One
          // for some classes or positions only is listed as written: the
          // page does not read the masks.
          if (rune.isScoped) {
            break;
          }
          for (final entry in rune.blackboard) {
            if (allyAttributeNames.contains(entry.key) &&
                entry.valueStr == null &&
                entry.value != null) {
              read.add(entry);
            }
          }
          if (read.isNotEmpty) {
            kind = StageRuleKind.allyAttributes;
            final units = _entry(rune.blackboard, 'char');
            if (units?.valueStr != null) {
              read.add(units!);
            }
          }
        case 'global_placable_char_num_add':
          final value = _number(rune.blackboard, 'value');
          if (value != null) {
            kind = StageRuleKind.deployLimit;
            deployLimitAdd += value.round();
            read.add(_entry(rune.blackboard, 'value')!);
          }
        case 'level_enemy_replace':
          final from = _text(rune.blackboard, 'key');
          final to = _text(rune.blackboard, 'value');
          if (from != null && to != null) {
            kind = StageRuleKind.enemyReplace;
            replacements[from] = to;
            read
              ..add(_entry(rune.blackboard, 'key')!)
              ..add(_entry(rune.blackboard, 'value')!);
          }
        case 'level_hidden_group_enable' || 'level_hidden_group_disable':
          // Seen in the spawn schedule, not in the rule list.
          for (final group in _ids(_text(rune.blackboard, 'key'))) {
            groupStates[group] = rune.key == 'level_hidden_group_enable';
          }
          continue;
        case 'level_predefines_enable':
          // Seen among the devices.
          for (final entry in rune.blackboard) {
            if (entry.valueStr == null && (entry.value ?? 0) != 0) {
              enabledAliases.add(entry.key);
            }
          }
          continue;
      }

      if (kind != StageRuleKind.other) {
        rules.add(
          StageRule(key: rune.key, kind: kind, values: _values(read)),
        );
      }
      final rest = [
        for (final entry in rune.blackboard)
          if (!read.contains(entry) &&
              (kind == StageRuleKind.other || !_labels.contains(entry.key)))
            entry,
        // Which of the player's units an uninterpreted rule is for.
        if (kind == StageRuleKind.other && rune.isScoped) ...[
          if (rune.professionMask case final mask?)
            RawBlackboard(key: 'professionMask', valueStr: mask),
          if (rune.buildableMask case final mask?)
            RawBlackboard(key: 'buildableMask', valueStr: mask),
        ],
      ];
      if (kind == StageRuleKind.other || rest.isNotEmpty) {
        rules.add(StageRule(key: rune.key, values: _values(rest)));
      }
    }

    int? dangerLevel;
    for (final buff in level.globalBuffs) {
      if (buff.prefabKey == 'legion_mode_enemy_boost') {
        dangerLevel = _number(buff.blackboard, 'init_stack_cnt')?.round();
      }
      rules.add(
        StageRule(key: buff.prefabKey, values: _values(buff.blackboard)),
      );
    }

    return StageRuneApplier._(
      difficulty: difficulty,
      rules: rules,
      initialDangerLevel: dangerLevel,
      lifePoint: lifePoint,
      maxCost: maxCost,
      costRecoveryScale: costRecoveryScale,
      initialCostAdd: initialCostAdd,
      deployLimitAdd: deployLimitAdd,
      enemyFactors: enemyFactors,
      groupStates: groupStates,
      knownGroups: knownGroups,
      replacements: replacements,
      enabledAliases: enabledAliases,
    );
  }

  /// The [EnemyStats] field an attribute rune multiplies, by the name the
  /// rune gives it. A name missing here (`map_hp`, a typo of some levels)
  /// is listed with the uninterpreted rules.
  static const enemyAttributeFields = {
    'max_hp': 'maxHp',
    'atk': 'atk',
    'def': 'def',
    'magic_resistance': 'magicResistance',
    'move_speed': 'moveSpeed',
    'attack_speed': 'attackSpeed',
    'mass_level': 'massLevel',
  };

  /// The attributes of the player's units a rune multiplies, by the names
  /// the rune gives them.
  static const allyAttributeNames = {
    'max_hp',
    'atk',
    'def',
    'magic_resistance',
    'attack_speed',
  };

  static const _groupKeys = {
    'level_hidden_group_enable',
    'level_hidden_group_disable',
  };

  /// Names a rune carries for other runes to find it by: not a value.
  static const _labels = {'rune_alias', 'six_star_rune_alias'};

  final String difficulty;

  /// What holds at [difficulty], for the page to list: the runes in the
  /// level's order, then its battle-wide effects.
  final List<StageRule> rules;

  /// The danger level a Stationary Security Service floor starts at.
  final int? initialDangerLevel;

  final int? _lifePoint;
  final int? _maxCost;
  final double _costRecoveryScale;
  final int _initialCostAdd;
  final int _deployLimitAdd;
  final List<_EnemyFactors> _enemyFactors;
  final Map<String, bool> _groupStates;
  final Set<String> _knownGroups;
  final Map<String, String> _replacements;
  final Set<String> _enabledAliases;

  /// Whether a rule changes one of the level's own numbers.
  bool get changesOptions =>
      _lifePoint != null ||
      _maxCost != null ||
      _costRecoveryScale != 1 ||
      _initialCostAdd != 0 ||
      _deployLimitAdd != 0;

  /// [base] with the rules applied.
  StageOptions options(StageOptions base) {
    return StageOptions(
      characterLimit: math.max(0, base.characterLimit + _deployLimitAdd),
      maxLifePoint: _lifePoint ?? base.maxLifePoint,
      initialCost: math.max(0, base.initialCost + _initialCostAdd),
      maxCost: _maxCost ?? base.maxCost,
      costIncreaseTime: base.costIncreaseTime * _costRecoveryScale,
      moveMultiplier: base.moveMultiplier,
    );
  }

  /// The multiplier per [EnemyStats] field the rules put on [enemyId];
  /// rules stack by multiplying, and a field left at ×1 is not listed.
  Map<String, double> enemyFactors(String enemyId) {
    final result = <String, double>{};
    for (final rule in _enemyFactors) {
      if (!rule.appliesTo(enemyId)) {
        continue;
      }
      for (final MapEntry(key: field, value: factor) in rule.factors.entries) {
        result[field] = (result[field] ?? 1) * factor;
      }
    }
    return result..removeWhere((field, factor) => factor == 1);
  }

  /// [stats] multiplied by [factors] ([enemyFactors]); whole-number stats
  /// are rounded.
  EnemyStats applyFactors(EnemyStats stats, Map<String, double> factors) {
    if (factors.isEmpty) {
      return stats;
    }
    double of(String field) => factors[field] ?? 1;
    return EnemyStats(
      maxHp: (stats.maxHp * of('maxHp')).round(),
      atk: (stats.atk * of('atk')).round(),
      def: (stats.def * of('def')).round(),
      magicResistance: stats.magicResistance * of('magicResistance'),
      moveSpeed: stats.moveSpeed * of('moveSpeed'),
      attackSpeed: stats.attackSpeed * of('attackSpeed'),
      baseAttackTime: stats.baseAttackTime,
      blockCnt: stats.blockCnt,
      massLevel: (stats.massLevel * of('massLevel')).round(),
      rangeRadius: stats.rangeRadius,
      lifePointReduce: stats.lifePointReduce,
      hpRecoveryPerSec: stats.hpRecoveryPerSec,
      applyWay: stats.applyWay,
      motion: stats.motion,
      immunities: stats.immunities,
      skills: stats.skills,
      talents: stats.talents,
      enemyTags: stats.enemyTags,
      sp: stats.sp,
      definedAttributes: stats.definedAttributes,
    );
  }

  /// Whether the spawns of the hidden [group] happen: true when a rule
  /// that holds switches the group on, false when the level switches it
  /// only at another difficulty (or off here), null when no rune of the
  /// level names it, so something outside the file decides.
  bool? hiddenGroup(String group) =>
      _groupStates[group] ?? (_knownGroups.contains(group) ? false : null);

  /// The enemy that spawns where the level names [enemyId].
  String spawnedEnemy(String enemyId) => _replacements[enemyId] ?? enemyId;

  /// Whether a rule that holds places the hidden device [alias] from the
  /// start.
  bool placesDevice(String? alias) =>
      alias != null && _enabledAliases.contains(alias);
}

class _EnemyFactors {
  const _EnemyFactors({
    required this.factors,
    required this.only,
    required this.except,
  });

  final Map<String, double> factors;

  /// Empty for every enemy.
  final Set<String> only;
  final Set<String> except;

  bool appliesTo(String enemyId) =>
      (only.isEmpty || only.contains(enemyId)) && !except.contains(enemyId);
}

RawBlackboard? _entry(List<RawBlackboard> blackboard, String key) {
  for (final entry in blackboard) {
    if (entry.key == key) {
      return entry;
    }
  }
  return null;
}

/// The number of [key]; null when the entry is missing or a text.
double? _number(List<RawBlackboard> blackboard, String key) {
  final entry = _entry(blackboard, key);
  return entry == null || entry.valueStr != null ? null : entry.value;
}

String? _text(List<RawBlackboard> blackboard, String key) {
  final text = _entry(blackboard, key)?.valueStr?.trim();
  return text == null || text.isEmpty ? null : text;
}

/// The ids of a `a|b|c` list.
List<String> _ids(String? text) => [
      for (final id in (text ?? '').split('|'))
        if (id.trim().isNotEmpty) id.trim(),
    ];

List<EnemyValue> _values(List<RawBlackboard> blackboard) => [
      for (final entry in blackboard)
        EnemyValue(key: entry.key, value: entry.value, text: entry.valueStr),
    ];
