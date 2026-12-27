import 'dart:math' as math;

import '../../domain/account_profile.dart';
import '../../domain/operator.dart';
import 'sim_range.dart';
import 'sim_rules.dart';
import 'sim_summons.dart';

/// How a squad member is trained and equipped, as far as it changes where
/// the operator stands and what it reaches.
class SimLoadout {
  const SimLoadout({
    required this.elite,
    this.skill,
    this.skillLevel = 1,
    this.moduleId,
    this.moduleStage = 0,
  });

  /// Everything at its maximum, with the last skill and the first module.
  factory SimLoadout.max(OperatorDetail operator) => SimLoadout(
        elite: 2,
        skill: operator.skills.length - 1,
        skillLevel: 10,
        moduleId: simModules(operator, 2).firstOrNull?.uniEquipId,
        moduleStage: 3,
      ).fitted(operator);

  /// The training of an imported account: its best trained skill and its
  /// furthest module, since the account data the app keeps does not say
  /// which one is equipped.
  factory SimLoadout.owned(OperatorDetail operator, AccountOperator owned) {
    int? skill;
    var skillLevel = 0;
    for (final index in simSkillIndexes(operator, owned.elite)) {
      final level = owned.skillLevels.elementAtOrNull(index) ?? 1;
      if (level >= skillLevel) {
        skill = index;
        skillLevel = level;
      }
    }
    String? moduleId;
    var moduleStage = 0;
    for (final module in simModules(operator, owned.elite)) {
      final stage = owned.modules[module.uniEquipId] ?? 0;
      if (stage > moduleStage) {
        moduleId = module.uniEquipId;
        moduleStage = stage;
      }
    }
    return SimLoadout(
      elite: owned.elite,
      skill: skill,
      skillLevel: skillLevel,
      moduleId: moduleId,
      moduleStage: moduleStage,
    ).fitted(operator);
  }

  /// 0 to 2.
  final int elite;

  /// Index of the equipped skill; null for an operator without one.
  final int? skill;

  /// 1 to 7, then 8 to 10 for masteries 1 to 3.
  final int skillLevel;

  /// Null without a module.
  final String? moduleId;

  /// 1 to 3 with a module, 0 without.
  final int moduleStage;

  /// This loadout as [operator] can have it: a skill or module its elite
  /// phase does not open is replaced, levels stay within their limits.
  SimLoadout fitted(OperatorDetail operator) {
    final elite = this.elite.clamp(0, simMaxElite(operator)).toInt();
    final skills = simSkillIndexes(operator, elite);
    final skill = skills.contains(this.skill) ? this.skill : skills.lastOrNull;
    final module = simModules(operator, elite)
        .where((module) => module.uniEquipId == moduleId)
        .firstOrNull;
    return SimLoadout(
      elite: elite,
      skill: skill,
      skillLevel:
          skillLevel.clamp(1, simMaxSkillLevel(operator, elite, skill)).toInt(),
      moduleId: module?.uniEquipId,
      moduleStage: module == null
          ? 0
          : moduleStage.clamp(1, math.max(1, module.maxStage)).toInt(),
    );
  }

  /// Changed parts; [fitted] then makes them fit an operator.
  SimLoadout copyWith({int? elite, int? skill, int? skillLevel}) => SimLoadout(
        elite: elite ?? this.elite,
        skill: skill ?? this.skill,
        skillLevel: skillLevel ?? this.skillLevel,
        moduleId: moduleId,
        moduleStage: moduleStage,
      );

  /// Null [moduleId] takes the module off.
  SimLoadout withModule(String? moduleId, int stage) => SimLoadout(
        elite: elite,
        skill: skill,
        skillLevel: skillLevel,
        moduleId: moduleId,
        moduleStage: moduleId == null ? 0 : stage,
      );

  /// Null for anything that is no loadout.
  static SimLoadout? tryParse(Object? json) {
    if (json is! Map) {
      return null;
    }
    int number(String key, int fallback) => switch (json[key]) {
          final num value when value.isFinite => value.toInt(),
          _ => fallback,
        };
    final moduleId = json['module'];
    return SimLoadout(
      elite: number('elite', 0),
      skill: json['skill'] is num ? number('skill', 0) : null,
      skillLevel: number('skillLevel', 1),
      moduleId: moduleId is String && moduleId.isNotEmpty ? moduleId : null,
      moduleStage: number('moduleStage', 0),
    );
  }

  Map<String, Object?> toJson() => {
        'elite': elite,
        if (skill != null) 'skill': skill,
        'skillLevel': skillLevel,
        if (moduleId != null) 'module': moduleId,
        if (moduleId != null) 'moduleStage': moduleStage,
      };

  @override
  bool operator ==(Object other) =>
      other is SimLoadout &&
      other.elite == elite &&
      other.skill == skill &&
      other.skillLevel == skillLevel &&
      other.moduleId == moduleId &&
      other.moduleStage == moduleStage;

  @override
  int get hashCode =>
      Object.hash(elite, skill, skillLevel, moduleId, moduleStage);
}

int simMaxElite(OperatorDetail operator) =>
    (operator.stats.length - 1).clamp(0, 2).toInt();

/// The skills [operator] can equip at [elite], by index.
List<int> simSkillIndexes(OperatorDetail operator, int elite) => [
      for (final (index, skill) in operator.skills.indexed)
        if (skill.unlockElite <= elite && skill.levels.isNotEmpty) index,
    ];

/// The highest level the skill of index [skill] has at [elite]; 1 without a
/// skill.
int simMaxSkillLevel(OperatorDetail operator, int elite, int? skill) {
  final levels = skill == null ? 0 : operator.skills[skill].levels.length;
  return math.max(1, math.min(levels, simSkillLevelCaps[elite.clamp(0, 2)]));
}

/// The modules [operator] can equip at [elite]: without the original one,
/// which changes nothing, the ones that work in Integrated Strategies only,
/// and those of its other forms (Amiya).
List<OperatorModule> simModules(OperatorDetail operator, int elite) => [
      for (final module in operator.modules)
        if ((module.tmplId.isEmpty || module.tmplId == operator.id) &&
            !module.isSpecialEquip &&
            module.battlePhases.isNotEmpty &&
            elite >= _phase(module.unlockEvolvePhase))
          module,
    ];

int _phase(String phase) => switch (phase) {
      'PHASE_0' => 0,
      'PHASE_1' => 1,
      _ => 2,
    };

/// Whether [operator] may stand on melee tiles, ranged tiles, or both.
({bool melee, bool ranged}) simStandsOn(
  OperatorDetail operator,
  SimLoadout loadout,
) {
  final position = operator.facets.position;
  final either = position == 'ALL' ||
      simEitherTileBranches.contains(operator.facets.subProfessionId) ||
      simEitherTileModules.contains(loadout.moduleId);
  return (
    melee: either || position == 'MELEE',
    ranged: either || position == 'RANGED',
  );
}

/// Whether a summon may stand on melee tiles, ranged tiles, or both. One the
/// app does not know may stand on either: better a tile too many than a
/// summon that cannot be placed.
({bool melee, bool ranged}) simSummonStandsOn(OperatorDetail token) =>
    switch (simSummonPosition(token)) {
      'MELEE' => (melee: true, ranged: false),
      'RANGED' => (melee: false, ranged: true),
      _ => (melee: true, ranged: true),
    };

/// Whether [operator] takes one of the stage's deployment slots.
bool simCountsTowardsLimit(OperatorDetail operator, SimLoadout loadout) {
  final skill = loadout.skill;
  return operator.rarity != simUncountedRarity &&
      (skill == null ||
          !simUncountedSkills.contains(operator.skills[skill].id));
}

/// What an operator reaches with a loadout.
class SimRanges {
  const SimRanges({required this.attack, this.skill, this.talent});

  /// The normal attack range.
  final SimReach attack;

  /// The range the equipped skill gives; null when it changes nothing.
  final SimReach? skill;

  /// Where a talent the module improves works, when the module's data has
  /// an area for it that is not [attack].
  final SimReach? talent;

  SimReach of(SimRangeView view) => switch (view) {
        SimRangeView.attack => attack,
        SimRangeView.skill => skill ?? attack,
        SimRangeView.talent => talent ?? attack,
      };

  List<SimRangeView> get views => [
        SimRangeView.attack,
        if (skill != null) SimRangeView.skill,
        if (talent != null) SimRangeView.talent,
      ];
}

enum SimRangeView { attack, skill, talent }

const _extendKey = 'ability_range_forward_extend';

/// The ranges of [operator] with [loadout], which must be fitted to it.
SimRanges simRanges(OperatorDetail operator, SimLoadout loadout) {
  final phase = operator.stats.elementAtOrNull(loadout.elite);
  final base = phase?.range;
  final module = operator.modules
      .where((module) => module.uniEquipId == loadout.moduleId)
      .firstOrNull;

  // The furthest unlocked stage of the module that says something of a
  // talent; a stage repeats what it keeps.
  final phases = [
    for (final phase
        in module?.battlePhases ?? const <OperatorModuleBattlePhase>[])
      if (phase.equipLevel <= loadout.moduleStage) phase,
  ];
  final parts = phases.isEmpty
      ? const <OperatorModuleBattlePart>[]
      : phases.reduce((a, b) => b.equipLevel > a.equipLevel ? b : a).parts;
  final moduleTraits = [for (final part in parts) ...part.traitCandidates];
  final moduleTalents = [
    for (final part in parts)
      for (final candidate in part.talentCandidates)
        if (candidate.elite <= loadout.elite) candidate,
  ];

  // Permanent changes: they hold during a skill too.
  final always = _extension(moduleTraits) +
      (_hasExtension(moduleTalents)
          ? _extension(moduleTalents)
          : _extension(_talentsAt(operator, loadout.elite)));
  final rule = switch (simTalentRanges[operator.id]) {
    final rule? when loadout.elite >= rule.elite => rule,
    _ => null,
  };
  final ruleReach = rule == null
      ? null
      : rule.module != null &&
              rule.module == loadout.moduleId &&
              loadout.moduleStage >= 2
          ? rule.moduleReach
          : rule.reach;

  // A module's own range goes before that of the phase.
  final range = module?.attackRange ?? base;
  final own = range == null ? const SimReach({}) : SimReach.of(range);
  final normal = rule != null && !rule.duringSkill ? ruleReach! : own;
  final attack = normal.extended(always);

  SimReach? skillReach;
  final index = loadout.skill;
  if (index != null) {
    final skill = operator.skills[index];
    final levels = skill.levels;
    final level = levels[(loadout.skillLevel - 1).clamp(0, levels.length - 1)];
    if (simSkillReaches[skill.id] case final reach?) {
      skillReach = reach;
    } else {
      final range = level.range;
      var reach = rule != null && rule.duringSkill
          ? ruleReach!
          : range == null
              ? normal
              : SimReach.of(range);
      // A skill with a range of its own already shows its full length.
      if (range == null) {
        reach = reach.extended(_value(level.blackboard).round());
      }
      skillReach = reach.extended(always);
    }
    if (skillReach.sameAs(attack)) {
      skillReach = null;
    }
  }

  final area = moduleTalents
      .map((candidate) => candidate.range)
      .whereType<OperatorRange>()
      .map(SimReach.of)
      .where(
        (reach) =>
            !reach.sameAs(attack) &&
            !reach.sameAs(own) &&
            (ruleReach == null || !reach.sameAs(ruleReach)),
      )
      .firstOrNull;
  return SimRanges(attack: attack, skill: skillReach, talent: area);
}

/// The range of a summon at its operator's [elite] phase. What its own skills
/// reach is not told apart: a summon uses them by itself.
SimRanges simSummonRanges(OperatorDetail token, int elite) {
  final phases = token.stats;
  final range =
      phases.isEmpty ? null : phases[elite.clamp(0, phases.length - 1)].range;
  return SimRanges(
    attack: range == null ? const SimReach({}) : SimReach.of(range),
  );
}

/// Per talent the version [elite] unlocks. The versions a potential
/// improves change no range.
Iterable<OperatorTalent> _talentsAt(OperatorDetail operator, int elite) {
  final byGroup = <String, OperatorTalent>{};
  for (final talent in operator.talents) {
    if (talent.elite <= elite &&
        talent.elite >= (byGroup[talent.groupKey]?.elite ?? 0)) {
      byGroup[talent.groupKey] = talent;
    }
  }
  return byGroup.values;
}

bool _hasExtension(Iterable<OperatorTrait> entries) =>
    entries.any((entry) => entry.blackboard.any((e) => e.key == _extendKey));

/// The candidates of one part differ by potential, not in this number.
int _extension(Iterable<OperatorTrait> entries) => entries
    .map((entry) => _value(entry.blackboard).round())
    .fold(0, (best, value) => value.abs() > best.abs() ? value : best);

double _value(List<OperatorBlackboardEntry> blackboard) =>
    blackboard.where((entry) => entry.key == _extendKey).firstOrNull?.value ??
    0;
