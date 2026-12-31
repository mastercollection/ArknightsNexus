import 'dart:math' as math;

import '../../domain/operator.dart';
import '../operator_stats.dart';
import 'branch_rules.dart';
import 'dps_loadout.dart';
import 'dps_rules.dart';
import 'heal_rules.dart';
import 'skill_overrides.dart';
import 'summon_rules.dart';
import 'talent_rules.dart';

/// The damage of an operator's attacks and skills against one kind of enemy
/// (or, in the healing mode, what they heal), worked out from the game's
/// tables. Pure functions; an estimate:
///
///  * of the talents and module effects only those without a condition count
///    (`talent_rules.dart`), and no buffs of others;
///  * attacks run without a pause and are not rounded to whole frames;
///  * enemies stand together and in range, and do not heal;
///  * skill points come from time or from the operator's own attacks only.
///
/// The general reading of a skill's blackboard is in [_SkillReader]; what it
/// cannot know is in `skill_overrides.dart` and `branch_rules.dart`.

/// The keys the general reading uses in a skill that changes the attacks.
const _attackKeys = {
  'atk',
  'attack_speed',
  'base_attack_time',
  'attack@atk_scale',
  'attack@times',
  'attack@max_target',
};
const _penetrationKeys = {
  'def_penetrate',
  'def_penetrate_fixed',
  'magic_resist_penetrate_fixed',
};
const _ammoKeys = ['attack@trigger_time', 'trigger_time'];

/// Keys that change no damage: defence, healing, control, range, skill
/// points and deployment points.
const _harmlessKeys = {
  'def',
  'max_hp',
  'magic_resistance',
  'block_cnt',
  'cost',
  'sp_cost',
  'sp_recovery_per_sec',
  'heal_scale',
  'hp_ratio',
  'max_hp_ratio',
  'hp_recovery_per_sec',
  'hp_recovery_per_sec_ratio',
  'hp_recovery_per_sec_by_max_hp_ratio',
  'atk_to_hp_recovery_ratio',
  'shield_max_hp_ratio',
  'damage_resistance',
  'status_resistance',
  'one_minus_status_resistance',
  'taunt_level',
  'respawn_time',
  'duration',
  'stun',
  'sluggish',
  'sleep',
  'fear',
  'cold',
  'silence',
  'levitate',
  'constraint',
  'not_combat',
  'frozen_duration',
  'force',
  'mass_level',
  'move_speed',
  'projectile_range',
  'projectile_delay_time',
  'projectile_life_time',
  'ability_range_forward_extend',
  'ability_range_radius',
  'range_radius',
  'range_id',
  'height_offset',
  'talent_range_flag',
  'token_cost_modify',
  // The chance of a status, not of damage.
  'buff_prob',
  // Which of the operator's states the animation shows.
  'mode',
  // How many charges the skill stores.
  'ct',
  'max_target_heal',
  'heal_max_target',
};

/// Deployment points a skill gives over time, in the branches that do.
const _costBranches = {
  'pioneer',
  'charger',
  'tactician',
  'bearer',
  'agent',
};

/// The damage a list of hits deals.
class DpsFigure {
  const DpsFigure({required this.total, required this.single});

  static const none = DpsFigure(total: 0, single: 0);

  /// To every enemy reached, together.
  final double total;

  /// To the target alone.
  final double single;

  DpsFigure operator +(DpsFigure other) => DpsFigure(
        total: total + other.total,
        single: single + other.single,
      );

  DpsFigure operator *(double factor) =>
      DpsFigure(total: total * factor, single: single * factor);
}

/// One hit, with the operator's numbers worked in.
class _Hit {
  const _Hit({
    required this.attack,
    required this.hits,
    required this.damage,
    required this.reach,
    required this.count,
    required this.starts,
    required this.block,
    required this.penetration,
    this.factor = 1,
    this.keep = 1 - dpsChainLoss,
    this.share,
    this.receivers = 1,
  });

  final double attack;
  final double hits;
  final DpsDamage damage;
  final DpsReachKind reach;
  final int count;
  final int starts;
  final int block;
  final _Penetration penetration;

  /// Multiplies the damage after defence.
  final double factor;

  /// What is left after a jump of a chain.
  final double keep;

  /// Null for a hit that is damage, or healing by itself; else the share of
  /// its damage that heals each of [receivers] allies.
  final double? share;
  final int receivers;

  DpsFigure against(DpsEnemy enemy, [int allies = 1]) {
    final share = this.share;
    final heals =
        share == null ? 1.0 : share * math.min(receivers, allies).toDouble();
    final one = heals *
        hits *
        factor *
        dpsDamageOf(
          attack,
          damage,
          defense: enemy.defense.toDouble(),
          resistance: enemy.resistance.toDouble(),
          ignoredDefenseShare: penetration.share,
          ignoredDefense: penetration.defense,
          ignoredResistance: penetration.resistance,
        );
    // Healing goes to allies, everything else to enemies.
    final targets = damage == DpsDamage.heal ? allies : enemy.count;
    double limit(int most) => math.min(most, targets).toDouble();
    final (total, single) = switch (reach) {
      DpsReachKind.all => (targets.toDouble(), 1.0),
      DpsReachKind.count => (limit(count), 1.0),
      DpsReachKind.blocked => (limit(math.max(1, block)), 1.0),
      DpsReachKind.others => (math.min(count, targets - 1).toDouble(), 0.0),
      DpsReachKind.alone => targets == 1 ? (1.0, 1.0) : (0.0, 0.0),
      DpsReachKind.group => targets > 1 ? (limit(count), 1.0) : (0.0, 0.0),
      DpsReachKind.chain => (_chain(targets), 1.0),
    };
    return DpsFigure(total: one * total, single: one * single);
  }

  double _chain(int targets) {
    var sum = 0.0;
    var left = 1.0;
    for (var jump = 0; jump < math.min(count, targets); jump++) {
      sum += left;
      left *= keep;
    }
    return sum * math.min(starts, targets);
  }
}

class _Penetration {
  const _Penetration({this.share = 0, this.defense = 0, this.resistance = 0});

  final double share;
  final double defense;
  final double resistance;
}

DpsFigure _sum(List<_Hit> hits, DpsEnemy enemy, int allies) => hits.fold(
      DpsFigure.none,
      (total, hit) => total + hit.against(enemy, allies),
    );

/// How a skill's points come back.
enum DpsRecovery { time, attack, hit, none }

/// The numbers one result row shows. A null means that there is no such
/// number, not that it is 0. In the healing mode they are HP healed, for all
/// allies together, and there are no hits to kill.
class DpsNumbers {
  const DpsNumbers({
    this.normalDps,
    this.skillDps,
    this.activation,
    this.average,
    this.normalHitsToKill,
    this.skillHitsToKill,
  });

  /// Damage per second of the attacks while no skill runs.
  final double? normalDps;

  /// Damage per second while the skill runs; null for an instant skill.
  final double? skillDps;

  /// All damage of one use of the skill.
  final double? activation;

  /// Damage per second over charging and using the skill again and again;
  /// null when the points come from being hit, or the skill runs once.
  final double? average;

  /// Attacks until the target's HP is gone.
  final int? normalHitsToKill;

  /// The same with the skill; for an instant skill, uses of it.
  final int? skillHitsToKill;

  /// The same from [count] of the attacker. The attacks to kill stay: they
  /// are those of one.
  DpsNumbers times(int count) => count == 1
      ? this
      : DpsNumbers(
          normalDps: _times(normalDps, count),
          skillDps: _times(skillDps, count),
          activation: _times(activation, count),
          average: _times(average, count),
          normalHitsToKill: normalHitsToKill,
          skillHitsToKill: skillHitsToKill,
        );

  static double? _times(double? value, int count) =>
      value == null ? null : value * count;

  double? of(DpsMetric metric) => switch (metric) {
        DpsMetric.normal => normalDps,
        DpsMetric.skill => skillDps,
        DpsMetric.activation => activation,
        DpsMetric.average => average,
        DpsMetric.normalKill => normalHitsToKill?.toDouble(),
        DpsMetric.skillKill => skillHitsToKill?.toDouble(),
      };
}

/// What a row can be sorted and drawn by.
enum DpsMetric {
  normal,
  skill,
  activation,
  average,
  normalKill(lowerIsBetter: true),
  skillKill(lowerIsBetter: true);

  const DpsMetric({this.lowerIsBetter = false});

  final bool lowerIsBetter;
}

/// An operator's skill with a loadout applied, ready to be set against any
/// enemy: [against] costs a few multiplications, so a curve can call it for
/// every point.
class DpsProfile {
  DpsProfile._({
    required this.attack,
    required this.interval,
    required this.normalDamage,
    required this.skillAttack,
    required this.skillInterval,
    required this.skillDamage,
    required this.form,
    required this.seconds,
    required this.shots,
    required this.spCost,
    required this.recovery,
    required this.gaps,
    required this.unknownKeys,
    required this.bonuses,
    this.heals = false,
    this.isSummon = false,
    this.healShare,
    this.auraShare,
    this.skillAuraShare,
    required List<_Hit> normal,
    List<(_Hit, double)> idle = const [],
    required List<_Hit> attacks,
    required List<_Hit> bursts,
    required List<(_Hit, double)> pulses,
    required double attackSeconds,
    required double rest,
    required bool replacesAttack,
    required bool once,
  })  : _normal = normal,
        _idle = idle,
        _attacks = attacks,
        _bursts = bursts,
        _pulses = pulses,
        _attackSeconds = attackSeconds,
        _rest = rest,
        _replacesAttack = replacesAttack,
        _once = once;

  /// ATK without the skill, with the counted talents.
  final double attack;

  /// Seconds between two attacks without the skill.
  final double interval;
  final DpsDamage normalDamage;

  /// ATK and interval while the skill runs, and its damage type.
  final double skillAttack;
  final double skillInterval;
  final DpsDamage skillDamage;

  /// Null for an operator without a skill.
  final DpsForm? form;

  /// How long the skill runs; null when it has no end or no length.
  final double? seconds;

  /// The attacks its ammunition is good for.
  final double? shots;
  final int spCost;
  final DpsRecovery recovery;

  /// What the numbers leave out of the skill, and of the talents that
  /// change all damage.
  final Set<DpsGap> gaps;

  /// The keys behind [DpsGap.other].
  final Set<String> unknownKeys;

  /// The effects of talents and the module that are in the numbers.
  final List<DpsBonus> bonuses;

  /// Whether the numbers are healing.
  final bool heals;

  /// Whether this is the attack of a summon. It has no skill to charge, so
  /// the attack is also its average.
  final bool isSummon;

  /// The share of its damage an attack heals for (incantation medics); null
  /// when attacks heal by themselves or are damage.
  final double? healShare;

  /// The share of ATK a bard gives everybody each second without a skill.
  final double? auraShare;

  /// The same while the skill runs; 0 when it takes the healing away.
  final double? skillAuraShare;

  /// Whether the healing depends on the enemy: it is a share of damage.
  bool get healsByDamage =>
      heals &&
      [
        ..._normal,
        ..._attacks,
        ..._bursts,
        for (final (hit, _) in _pulses) hit,
      ].any((hit) => hit.share != null);

  /// Whether the whole skill is in the numbers.
  bool get isComplete => gaps.isEmpty;

  final List<_Hit> _normal;

  /// What comes every so many seconds while no skill runs.
  final List<(_Hit, double)> _idle;
  final List<_Hit> _attacks;
  final List<_Hit> _bursts;
  final List<(_Hit, double)> _pulses;
  final double _attackSeconds;
  final double _rest;
  final bool _replacesAttack;
  final bool _once;

  bool get attacksNormally => _normal.isNotEmpty;

  /// Whether the skill deals any damage the numbers have.
  bool get skillDealsDamage =>
      _attacks.isNotEmpty || _bursts.isNotEmpty || _pulses.isNotEmpty;

  /// The numbers against [enemy], with [allies] in range to heal.
  DpsNumbers against(DpsEnemy enemy, {int allies = 1}) {
    int? killed(double damage) => heals ? null : _killed(enemy, damage);
    final swing = _sum(_normal, enemy, allies);
    var idle = swing.total / interval;
    for (final (hit, every) in _idle) {
      idle += hit.against(enemy, allies).total / every;
    }
    final normalDps = _normal.isEmpty && _idle.isEmpty ? null : idle;
    final normalKill = killed(swing.single);
    final form = this.form;
    if (form == null) {
      return DpsNumbers(
        normalDps: normalDps,
        average: isSummon ? normalDps : null,
        normalHitsToKill: normalKill,
      );
    }

    final burst = _sum(_bursts, enemy, allies);
    if (form == DpsForm.instant) {
      final deals = _bursts.isNotEmpty;
      return DpsNumbers(
        normalDps: normalDps,
        activation: deals ? burst.total : null,
        average: _instantAverage(normalDps ?? 0, burst.total),
        normalHitsToKill: normalKill,
        skillHitsToKill: deals ? killed(burst.single) : null,
      );
    }

    final skillSwing = _sum(_attacks, enemy, allies);
    var rate = skillSwing.total / skillInterval;
    var pulse = DpsFigure.none;
    for (final (hit, every) in _pulses) {
      final figure = hit.against(enemy, allies);
      rate += figure.total / every;
      pulse += figure;
    }
    final perHit = _attacks.isNotEmpty ? skillSwing.single : pulse.single;
    final hitsToKill = _attacks.isNotEmpty || _pulses.isNotEmpty
        ? killed(perHit)
        : (_bursts.isEmpty ? null : killed(burst.single));

    if (form == DpsForm.lasting) {
      return DpsNumbers(
        normalDps: normalDps,
        skillDps: skillDealsDamage ? rate : null,
        average: rate > 0 ? rate : null,
        normalHitsToKill: normalKill,
        skillHitsToKill: hitsToKill,
      );
    }

    final seconds = this.seconds;
    if (seconds == null || seconds <= 0) {
      return DpsNumbers(
        normalDps: normalDps,
        skillDps: skillDealsDamage ? rate : null,
        normalHitsToKill: normalKill,
        skillHitsToKill: hitsToKill,
      );
    }
    var activation = burst.total;
    activation += skillSwing.total / skillInterval * _attackSeconds;
    for (final (hit, every) in _pulses) {
      activation += hit.against(enemy, allies).total / every * seconds;
    }
    return DpsNumbers(
      normalDps: normalDps,
      skillDps: skillDealsDamage ? activation / seconds : null,
      activation: skillDealsDamage ? activation : null,
      average: _timedAverage(normalDps ?? 0, activation, seconds),
      normalHitsToKill: normalKill,
      skillHitsToKill: hitsToKill,
    );
  }

  /// Seconds until the skill is ready again; null when nothing tells.
  double? get _chargeSeconds => switch (recovery) {
        DpsRecovery.time => spCost.toDouble(),
        DpsRecovery.attack =>
          _normal.isEmpty ? null : spCost.toDouble() * interval,
        _ => null,
      };

  double? _instantAverage(double normalDps, double burst) {
    final charge = _chargeSeconds;
    if (charge == null || _once) {
      return null;
    }
    final takes = _normal.isNotEmpty && _replacesAttack ? interval : 0.0;
    // Points from attacks: so many attacks, then the skill's own. Points
    // from time also come during the skill's own attack.
    final cycle = recovery == DpsRecovery.attack
        ? charge + takes
        : math.max(charge, takes);
    if (cycle <= 0) {
      return null;
    }
    if (_bursts.isEmpty) {
      return normalDps > 0 ? normalDps : null;
    }
    final value = (normalDps * (cycle - takes) + burst) / cycle;
    return value > 0 ? value : null;
  }

  double? _timedAverage(double normalDps, double activation, double seconds) {
    final charge = _chargeSeconds;
    if (charge == null || _once) {
      return null;
    }
    // Points come back while the operator is stunned after the skill.
    final idle = math.max(charge, _rest);
    final value = (activation + normalDps * (idle - _rest)) / (idle + seconds);
    return value > 0 ? value : null;
  }
}

int? _killed(DpsEnemy enemy, double damage) => damage <= 0 || enemy.hp <= 0
    ? null
    // A hair below the quotient, so that rounding noise adds no hit.
    : math.max(1, (enemy.hp / damage - 1e-9).ceil());

/// Whether the calculator has numbers for the operator at all.
bool dpsSupports(OperatorDetail detail) =>
    dpsBranchDealsDamage(detail.facets) &&
    detail.stats.isNotEmpty &&
    !dpsNonAttackers.contains(detail.id);

/// The skills of [detail] that are open at [loadout]'s promotion, with
/// their place in the operator's list.
List<int> dpsOpenSkills(OperatorDetail detail, DpsLoadout loadout) => [
      for (final (index, skill) in detail.skills.indexed)
        if (skill.levels.isNotEmpty &&
            (skill.unlockElite < loadout.elite ||
                (skill.unlockElite == loadout.elite &&
                    skill.unlockLevel <= loadout.level)))
          index,
    ];

/// [detail] with [loadout] and the skill at [skillIndex] (null for an
/// operator without one). Null when the calculator has no numbers for the
/// operator ([dpsSupports]).
DpsProfile? dpsProfile(
  OperatorDetail detail,
  DpsLoadout loadout, {
  int? skillIndex,
}) {
  if (!dpsSupports(detail)) {
    return null;
  }
  return _reader(detail, loadout, skillIndex, heals: false)?.read();
}

/// Whether the healing mode has numbers for [detail] with the skill at
/// [skillIndex], or without one.
bool dpsHealsWith(OperatorDetail detail, int? skillIndex) =>
    dpsHealBranches.containsKey(detail.facets.subProfessionId) ||
    (skillIndex != null &&
        dpsHealRules.containsKey(detail.skills[skillIndex].id));

/// Whether the healing mode has numbers for the operator at all.
bool dpsHeals(OperatorDetail detail) =>
    detail.stats.isNotEmpty &&
    (dpsHealsWith(detail, null) ||
        detail.skills.indexed.any((entry) => dpsHealsWith(detail, entry.$1)));

/// What [detail] heals with [loadout] and the skill at [skillIndex]; null
/// when that heals nobody ([dpsHealsWith]). The numbers of
/// [DpsProfile.against] are then HP and not damage.
DpsProfile? dpsHealProfile(
  OperatorDetail detail,
  DpsLoadout loadout, {
  int? skillIndex,
}) =>
    dpsHealsWith(detail, skillIndex)
        ? _reader(detail, loadout, skillIndex, heals: true)?.read()
        : null;

_SkillReader? _reader(
  OperatorDetail detail,
  DpsLoadout loadout,
  int? skillIndex, {
  required bool heals,
}) {
  final module = loadout.moduleIn(detail);
  final stats = operatorEffectiveStats(
    detail,
    elite: loadout.elite,
    level: loadout.level,
    trust: loadout.trust,
    potentialRank: loadout.potential,
    moduleId: module?.uniEquipId,
    moduleStage: loadout.moduleStage,
  );
  if (stats == null) {
    return null;
  }
  final skill = skillIndex == null ? null : detail.skills[skillIndex];
  final level = skill == null || skill.levels.isEmpty
      ? null
      : skill.levels[(loadout.skillLevelOf(skillIndex!) - 1)
          .clamp(0, skill.levels.length - 1)];
  return (heals ? _HealReader.new : _SkillReader.new)(
    detail: detail,
    loadout: loadout,
    stats: stats,
    module: module,
    skill: level == null ? null : skill,
    level: level,
  );
}

/// The summons of [detail] that attack on their own, with their place in
/// the operator's list: those every skill has, and those of the skills that
/// are open at [loadout]'s promotion.
List<int> dpsAttackingSummons(OperatorDetail detail, DpsLoadout loadout) {
  final open = {
    for (final index in dpsOpenSkills(detail, loadout)) detail.skills[index].id,
  };
  return [
    for (final (index, token) in detail.tokens.indexed)
      if (dpsSummonAttacks(token) &&
          (token.forAllSkills || token.skillIds.any(open.contains)))
        index,
  ];
}

/// Whether the calculator has numbers for the summon's own attack.
bool dpsSummonAttacks(OperatorToken token) =>
    dpsSummonRules.containsKey(token.id) &&
    token.detail.stats.any((phase) => phase.max.attack > 0);

/// The normal attack of one [token] at [loadout]'s promotion and level,
/// which a summon shares with its operator. Trust, potential, modules,
/// talents and skills add nothing: the page says so. Null when it does not
/// attack.
DpsProfile? dpsSummonProfile(OperatorToken token, DpsLoadout loadout) {
  final rule = dpsSummonRules[token.id];
  final stats = operatorStatsAt(token.detail, loadout.elite, loadout.level);
  if (rule == null || stats == null || stats.attack <= 0) {
    return null;
  }
  final attack = stats.attack.toDouble();
  return DpsProfile._(
    attack: attack,
    interval: stats.attackInterval,
    normalDamage: rule.damage,
    skillAttack: attack,
    skillInterval: stats.attackInterval,
    skillDamage: rule.damage,
    form: null,
    seconds: null,
    shots: null,
    spCost: 0,
    recovery: DpsRecovery.none,
    gaps: rule.gaps,
    unknownKeys: const {},
    isSummon: true,
    bonuses: const [],
    normal: [
      _Hit(
        attack: attack,
        hits: 1,
        damage: rule.damage,
        reach: rule.reach.kind,
        count: 1,
        starts: 1,
        block: stats.block,
        penetration: const _Penetration(),
      ),
    ],
    attacks: const [],
    bursts: const [],
    pulses: const [],
    attackSeconds: 0,
    rest: 0,
    replacesAttack: true,
    once: true,
  );
}

class _SkillReader {
  _SkillReader({
    required this.detail,
    required this.loadout,
    required this.stats,
    required this.module,
    required this.skill,
    required this.level,
    DpsBranchRule? branch,
    DpsSkillRule? rule,
  })  : branch = branch ??
            dpsBranchRules[detail.facets.subProfessionId] ??
            const DpsBranchRule(),
        rule = rule ??
            (skill == null ? null : dpsSkillRules[skill.id]) ??
            const DpsSkillRule();

  final OperatorDetail detail;
  final DpsLoadout loadout;
  final OperatorEffectiveStats stats;
  final OperatorModule? module;
  final OperatorSkill? skill;
  final OperatorSkillLevel? level;
  final DpsBranchRule branch;
  final DpsSkillRule rule;

  /// Whether the numbers are healing.
  bool get heals => false;

  /// The keys of the general reading: what a "next attack" and what every
  /// attack is multiplied by.
  String get _blowKey => 'atk_scale';
  String get _swingKey => 'attack@atk_scale';

  /// The skill's numbers, and those of the trait under the engine's keys.
  late final DpsBlackboard _values = {
    for (final entry in level?.blackboard ?? const <OperatorBlackboardEntry>[])
      // A key with a text value (a range id) has no number to use; it stays
      // in the map so that it is looked at.
      entry.key.toLowerCase(): entry.value ?? 0,
    dpsTraitTargets:
        _trait['attack@max_target'] ?? _trait['attack@chain.max_target'] ?? 1,
    ..._traitNumbers,
  };

  /// More numbers of the trait for the rules.
  DpsBlackboard get _traitNumbers => const {};

  late final DpsBlackboard _trait = _traitValues();

  /// The numbers of the trait at the loadout's promotion and level.
  DpsBlackboard _traitValues() {
    final values = <String, double>{};
    for (final trait in detail.traits) {
      if (trait.elite < loadout.elite ||
          (trait.elite == loadout.elite && trait.level <= loadout.level)) {
        for (final entry in trait.blackboard) {
          values[entry.key.toLowerCase()] = entry.value ?? 0;
        }
      }
    }
    return values;
  }

  late final DpsBonusTotal _bonus =
      DpsBonusTotal(dpsBonuses(detail, loadout, module));

  /// What the operator's talents do to all of the numbers without being in
  /// them.
  Set<DpsGap> get _talentGaps => dpsTalentGaps(detail, loadout);

  DpsDamage get _branchDamage => detail.facets.damageKind == 'MAGICAL' ||
          detail.facets.subProfessionId == 'phalanx'
      ? DpsDamage.arts
      : DpsDamage.physical;

  double _traitScale({required bool best}) {
    final pair = branch.traitScale;
    if (pair == null) {
      return 1;
    }
    return best || loadout.traitBonus
        ? _trait[branch.traitScaleKey] ?? pair.$1
        : _trait[branch.traitWeakKey] ?? pair.$2;
  }

  /// Seconds between two attacks: the interval at attack speed 100, over
  /// the attack speed. The tables have the first, and that 100 is the base;
  /// the limits are ours.
  double _interval(double base, double speed) =>
      base * 100 / speed.clamp(dpsMinimumSpeed, dpsMaximumSpeed);

  DpsProfile read() {
    final attack = stats.attack * (1 + _bonus.atk);
    final speed = stats.attackSpeed + _bonus.speed;
    final interval = _interval(_ownInterval, speed);
    final normal = !branch.normalAttacks || !rule.idleAttacks
        ? const <_Hit>[]
        : [
            for (final hit in _withDrones(branch.attacks, 1))
              _hit(
                hit,
                attack: attack * _traitScale(best: false),
                damage: _branchDamage,
                reach: branch.reach,
                block: stats.block,
                penetration: _Penetration(
                  share: _bonus.ignoredShare,
                  defense: _bonus.ignoredDefense,
                  resistance: _bonus.ignoredResistance,
                ),
                skill: false,
              ),
          ];
    final idle = <(_Hit, double)>[
      for (final pulse in branch.pulses)
        if (pulse.every.of(_values) case final every? when every > 0)
          (
            _hit(
              pulse.hit,
              attack: attack,
              damage: _branchDamage,
              reach: branch.reach,
              block: stats.block,
              penetration: const _Penetration(),
              skill: false,
            ),
            every,
          ),
    ];
    final healShare = branch.healShare?.of(_values);
    final auraShare = branch.pulses.isEmpty ? null : _values[dpsTraitAura];
    final level = this.level;
    if (level == null) {
      return DpsProfile._(
        attack: attack,
        interval: interval,
        normalDamage: _branchDamage,
        skillAttack: attack,
        skillInterval: interval,
        skillDamage: _branchDamage,
        form: null,
        seconds: null,
        shots: null,
        spCost: 0,
        recovery: DpsRecovery.none,
        gaps: _talentGaps,
        unknownKeys: const {},
        bonuses: _bonus.bonuses,
        heals: heals,
        healShare: healShare,
        auraShare: auraShare,
        normal: normal,
        idle: idle,
        attacks: const [],
        bursts: const [],
        pulses: const [],
        attackSeconds: 0,
        rest: 0,
        replacesAttack: true,
        once: true,
      );
    }

    final form = rule.form ?? _form(level);
    final instant = form == DpsForm.instant;

    // ATK bonuses add up: the talents', the skill's and that of a
    // liberator's trait.
    final traitAtk = branch.traitAtkKey == null
        ? 0.0
        : (_trait[branch.traitAtkKey] ?? 0) *
            (rule.traitFactor?.of(_values) ?? 1);
    final atkBonus = _general('atk', rule.atk) + traitAtk;
    final skillAttack = stats.attack * (1 + _bonus.atk + atkBonus);
    final skillSpeed = speed + _general('attack_speed', rule.speed);
    final skillInterval = _interval(_baseInterval(), skillSpeed);
    final damage = rule.damage ?? branch.skillDamage ?? _branchDamage;
    final penetration = _Penetration(
      share: _bonus.ignoredShare + (_left('def_penetrate') ?? 0),
      defense: _bonus.ignoredDefense + (_left('def_penetrate_fixed') ?? 0),
      resistance: _bonus.ignoredResistance +
          (_left('magic_resist_penetrate_fixed') ?? 0),
    );
    final block = stats.block + (_values['block_cnt'] ?? 0).round();
    final attackReach =
        rule.reach ?? _countedReach() ?? branch.skillReach ?? branch.reach;

    _Hit build(DpsHit hit, {double scale = 1, DpsReach? reach}) => _hit(
          hit,
          attack: skillAttack * scale,
          damage: damage,
          reach: reach ?? attackReach,
          block: block,
          penetration: penetration,
        );

    final traitScale = _traitScale(best: rule.bestTrait);
    // The branches that heal or give points with their skills still attack
    // while an instant one of them is charged.
    final attacksGoOn =
        !instant && !rule.stopsAttacking && branch.attacksInSkill;
    final attacks = <_Hit>[
      if (attacksGoOn)
        for (final hit in _skillAttacks()) build(hit, scale: traitScale),
      if (!instant && branch.droneScaleKey != null)
        for (final drone in _drones(_droneCount())) build(drone),
    ];

    final bursts = <_Hit>[
      for (final hit in rule.bursts ?? _generalBursts(instant))
        build(hit, scale: instant ? traitScale : 1),
    ];
    final pulses = <(_Hit, double)>[
      for (final pulse in rule.pulses)
        if (pulse.every.of(_values) case final every? when every > 0)
          (build(pulse.hit), every),
      // What the trait does goes on, at the skill's strength.
      for (final pulse in branch.pulses)
        if ((_aura, pulse.every.of(_values)) case (final aura, final every?)
            when aura > 0 && every > 0)
          (
            build(DpsHit(scale: DpsText(aura), reach: pulse.hit.reach)),
            every,
          ),
    ];

    final passive = skill!.activationType == 'passive';
    final shots = form != DpsForm.ammo
        ? null
        : rule.shots?.of(_values) ?? _ammoKeys.map(_left).nonNulls.firstOrNull;
    final pause = rule.pause?.of(_values) ?? 0;
    final seconds = switch (form) {
      DpsForm.timed => rule.seconds?.of(_values) ?? level.rawDuration,
      DpsForm.ammo => shots == null ? null : shots * skillInterval + pause,
      _ => null,
    };
    final (gaps, unknown) = _gaps(level, instant: instant, form: form);
    return DpsProfile._(
      attack: attack,
      interval: interval,
      normalDamage: _branchDamage,
      skillAttack: skillAttack,
      skillInterval: skillInterval,
      skillDamage: damage,
      form: form,
      seconds: seconds,
      shots: shots,
      spCost: level.spCost,
      recovery: passive
          ? DpsRecovery.none
          : switch (skill!.recoveryType) {
              'auto_recovery' => DpsRecovery.time,
              'attack_recovery' => DpsRecovery.attack,
              'defense_recovery' => DpsRecovery.hit,
              _ => DpsRecovery.none,
            },
      gaps: {
        ...gaps,
        ..._talentGaps,
        if (form == DpsForm.ammo && shots == null) DpsGap.other,
      },
      unknownKeys: unknown,
      bonuses: _bonus.bonuses,
      heals: heals,
      healShare: healShare,
      auraShare: auraShare,
      skillAuraShare: auraShare == null ? null : _aura,
      normal: normal,
      idle: idle,
      attacks: attacks,
      bursts: bursts,
      pulses: pulses,
      attackSeconds: math.max(0, (seconds ?? 0) - pause),
      rest: rule.rest?.of(_values) ?? 0,
      replacesAttack: rule.replacesAttack,
      once: rule.once || passive,
    );
  }

  /// The share of ATK the trait gives every second while the skill runs.
  double get _aura => rule.aura != null
      ? rule.aura!.of(_values) ?? 0
      : dpsAuraKeys.map(_left).nonNulls.firstOrNull ??
          _values[dpsTraitAura] ??
          0;

  /// The value of a general key, unless the rule sets it aside.
  double? _left(String key) =>
      rule.leaves.contains(key) || rule.known.contains(key)
          ? null
          : _values[key];

  double _general(String key, DpsNum? own) =>
      own != null ? own.of(_values) ?? 0 : _left(key) ?? 0;

  /// The attack interval at attack speed 100 without a skill.
  double get _ownInterval => stats.attackInterval + _bonus.interval;

  double _baseInterval() {
    final factor = rule.intervalFactor?.of(_values);
    if (factor != null) {
      return _ownInterval * factor;
    }
    final changed = _ownInterval + (_left('base_attack_time') ?? 0);
    return changed > 0 ? changed : _ownInterval;
  }

  DpsForm _form(OperatorSkillLevel level) {
    if (level.durationType == 'AMMO') {
      return DpsForm.ammo;
    }
    if (level.rawDuration > 0) {
      return DpsForm.timed;
    }
    // A duration of 0 or -1 is one blow as well as a skill without an end.
    // What lasts changes the attacks; a blow has a plain `atk_scale`.
    final changesAttacks =
        _attackKeys.any(_values.containsKey) || _values.containsKey(_swingKey);
    return changesAttacks ? DpsForm.lasting : DpsForm.instant;
  }

  /// The reach a general key gives, for a branch that does not already hit
  /// everything.
  DpsReach? _countedReach() {
    if (branch.reach.kind == DpsReachKind.all ||
        branch.skillReach?.kind == DpsReachKind.all) {
      return null;
    }
    for (final key in const ['attack@max_target', 'max_target']) {
      if (_left(key) case final count? when count >= 1) {
        return branch.reach.kind == DpsReachKind.chain
            ? DpsReach.chain(DpsKey(key), keep: branch.reach.keep)
            : DpsReach.count(DpsKey(key));
      }
    }
    return null;
  }

  DpsNum get _hitsPerAttack {
    if (rule.hits case final hits?) {
      return hits;
    }
    for (final key in const ['attack@times', 'times']) {
      if (_left(key) case final hits? when hits >= 1) {
        return DpsKey(key);
      }
    }
    return const DpsText(1);
  }

  List<DpsHit> _skillAttacks() {
    if (rule.attacks case final attacks?) {
      return attacks;
    }
    final scale = rule.scale?.of(_values) ?? _left(_swingKey) ?? 1;
    final hits = _hitsPerAttack.of(_values) ?? 1;
    return [
      for (final hit in branch.attacks)
        DpsHit(
          scale: DpsScaled(hit.scale, factor: scale),
          hits: DpsScaled(hit.hits, factor: hits),
          reach: hit.reach,
        ),
    ];
  }

  /// The blow of an instant skill: `atk_scale` times the attack.
  List<DpsHit> _generalBursts(bool instant) {
    final scale = rule.scale?.of(_values) ?? _left(_blowKey);
    if (!instant || scale == null || !branch.attacksInSkill) {
      return const [];
    }
    final hits = _hitsPerAttack.of(_values) ?? 1;
    return [
      for (final hit in branch.burstAttacks ?? branch.attacks)
        DpsHit(
          scale: DpsScaled(hit.scale, factor: scale),
          hits: DpsScaled(hit.hits, factor: hits),
          reach: hit.reach,
        ),
    ];
  }

  double _droneCount() =>
      rule.drones?.of(_values) ?? 1 + (_left('attack@cnt') ?? 0);

  List<DpsHit> _drones(double count) {
    final share = _trait[branch.droneScaleKey];
    return share == null
        ? const []
        : [
            DpsHit(
              scale: DpsText(share * (_left('attack@atk_scale') ?? 1)),
              hits: DpsText(count),
              reach: DpsReach.one,
            ),
          ];
  }

  /// [attacks] and the drones of a mech-accord caster, at the most damage
  /// they reach.
  List<DpsHit> _withDrones(List<DpsHit> attacks, double count) {
    final share =
        branch.droneScaleKey == null ? null : _trait[branch.droneScaleKey];
    return [
      ...attacks,
      if (share != null) DpsHit(scale: DpsText(share), hits: DpsText(count)),
    ];
  }

  _Hit _hit(
    DpsHit hit, {
    required double attack,
    required DpsDamage damage,
    required DpsReach reach,
    required int block,
    required _Penetration penetration,
    bool skill = true,
  }) {
    final own = hit.reach ?? reach;
    final type = hit.damage ?? damage;
    final share = type == DpsDamage.heal ? null : hit.share ?? branch.healShare;
    return _Hit(
      attack: attack * (hit.scale.of(_values) ?? 0),
      hits: hit.hits.of(_values) ?? 1,
      damage: type,
      reach: own.kind,
      count: own.count == null
          ? _anyNumber
          : (own.count!.of(_values) ?? 1).round(),
      starts: (own.starts?.of(_values) ?? 1).round(),
      block: block,
      penetration: penetration,
      factor: _bonus.damage(type, skill: skill),
      keep: own.keep?.of(_values) ?? 1 - dpsChainLoss,
      share: share?.of(_values),
      receivers: (hit.allies?.of(_values) ?? 1).round(),
    );
  }

  /// What the numbers leave out, from the keys nothing accounts for.
  (Set<DpsGap>, Set<String>) _gaps(
    OperatorSkillLevel level, {
    required bool instant,
    required DpsForm form,
  }) {
    final accounted = {
      ...rule.keys,
      ..._penetrationKeys,
      if (form == DpsForm.ammo) ..._ammoKeys,
      dpsTraitTargets,
    };
    // The general reading uses these only when the skill has the form.
    final general = instant
        ? {'atk_scale', 'times', 'max_target', 'attack_speed', 'atk'}
        : {..._attackKeys, 'times', 'max_target'};
    if (instant) {
      // An instant skill with one of these is read wrongly or in part.
      general.removeAll({
        if (rule.bursts == null && _left('atk_scale') == null) 'atk_scale',
      });
    }
    if (rule.attacks != null || rule.scale != null) {
      general.removeAll({'attack@atk_scale', 'attack@times', 'times'});
    }
    final gaps = {...rule.gaps};
    final unknown = <String>{};
    for (final MapEntry(:key, :value) in _values.entries) {
      if (accounted.contains(key) || general.contains(key)) {
        continue;
      }
      if (branch.droneScaleKey != null && key == 'attack@cnt') {
        continue;
      }
      final gap = _gapOf(key, value, level);
      if (gap == null) {
        continue;
      }
      // What else a skill without attacks changes is no damage.
      if (!branch.attacksInSkill &&
          gap != DpsGap.weakens &&
          !key.contains('atk_scale')) {
        continue;
      }
      gaps.add(gap);
      if (gap == DpsGap.other) {
        unknown.add(key);
      }
    }
    return (gaps, unknown);
  }

  DpsGap? _gapOf(String key, double value, OperatorSkillLevel level) {
    final plain = key.startsWith('attack@') ? key.substring(7) : key;
    // Defence taken away is the enemy's, a number of points as well as a
    // share. The skills that lower the operator's own have a rule.
    if (value < 0 && (plain == 'def' || plain == 'magic_resistance')) {
      return DpsGap.weakens;
    }
    if (_harmlessKeys.contains(plain) ||
        plain.startsWith('fake') ||
        plain.contains('display')) {
      return null;
    }
    if (plain == 'cnt' && value == level.maxCharges) {
      return null;
    }
    if ((plain == 'value' || plain == 'interval') &&
        _costBranches.contains(detail.facets.subProfessionId)) {
      return null;
    }
    bool has(String part) => key.contains(part);
    if (has('ep_') || has('element')) {
      return DpsGap.elemental;
    }
    if (has('talent')) {
      return DpsGap.talent;
    }
    if (has('.cost') || has('[cost].') || key.startsWith('cost')) {
      return null;
    }
    if (has('stack')) {
      return DpsGap.buildUp;
    }
    if (has('prob')) {
      return DpsGap.chance;
    }
    if (has('weak') || has('damage_scale') || has('steal')) {
      return DpsGap.weakens;
    }
    if (has('atk_scale') || has('damage')) {
      return DpsGap.extraDamage;
    }
    if (plain == 'cnt' || has('token')) {
      return DpsGap.summons;
    }
    return DpsGap.other;
  }
}

/// The same reading for the healing mode: another set of rules, the keys
/// with `heal`, and only healing to report as missing.
class _HealReader extends _SkillReader {
  _HealReader({
    required super.detail,
    required super.loadout,
    required super.stats,
    required super.module,
    required super.skill,
    required super.level,
  }) : super(
          branch:
              dpsHealBranches[detail.facets.subProfessionId] ?? dpsOtherHealers,
          rule: (skill == null ? null : dpsHealRules[skill.id]) ??
              const DpsSkillRule(),
        );

  @override
  bool get heals => true;

  @override
  String get _blowKey => 'heal_scale';

  @override
  String get _swingKey => 'attack@heal_scale';

  @override
  DpsBlackboard get _traitNumbers => {
        for (final (key, value) in [
          (dpsTraitHeal, _trait['heal_scale']),
          (dpsTraitChain, _trait['attack@chain.atk_scale']),
          (dpsTraitShare, _trait['scale']),
          (
            dpsTraitAura,
            dpsAuraKeys.map((key) => _trait[key]).nonNulls.firstOrNull
          ),
        ])
          if (value != null) key: value,
      };

  @override
  DpsDamage get _branchDamage =>
      branch.healShare == null ? DpsDamage.heal : DpsDamage.arts;

  /// Those of the rules are about damage.
  @override
  Set<DpsGap> get _talentGaps => const {};

  @override
  (Set<DpsGap>, Set<String>) _gaps(
    OperatorSkillLevel level, {
    required bool instant,
    required DpsForm form,
  }) {
    final accounted = {
      ...rule.keys,
      if (instant && rule.bursts == null) _blowKey,
      if (!instant) _swingKey,
      ...dpsAuraKeys,
    };
    final gaps = {...rule.gaps};
    final unknown = <String>{};
    for (final key in _values.keys) {
      if (accounted.contains(key) || key.startsWith('trait:')) {
        continue;
      }
      if (key.contains('ep_')) {
        gaps.add(DpsGap.elemental);
      } else if (key.contains('heal')) {
        gaps.add(DpsGap.other);
        unknown.add(key);
      }
    }
    return (gaps, unknown);
  }
}

/// "As many as there are".
const _anyNumber = 1 << 30;
