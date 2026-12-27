import '../domain/operator.dart';

/// The stats of an operator at a level, and what trust, potential and a
/// module add to them. Pure functions over [OperatorDetail]: the operator
/// page and the calculators share them.

/// JS `Math.round` (rounds .5 toward +infinity).
int _jsRound(double value) => (value + 0.5).floorToDouble().toInt();

/// The stats of [detail] at [elite] and [level] without any bonus: each
/// value is interpolated between the phase's first and last level and
/// rounded, as the game shows it. [elite] and [level] are limited to what
/// the operator has. Null when the data has no stats.
OperatorStatPoint? operatorStatsAt(
  OperatorDetail detail,
  int elite,
  int level,
) {
  if (detail.stats.isEmpty) {
    return null;
  }
  final safeElite = elite.clamp(0, detail.stats.length - 1);
  final progression = detail.stats[safeElite];
  final maxLevel = safeElite < detail.eliteCaps.length
      ? detail.eliteCaps[safeElite]
      : (detail.eliteCaps.isNotEmpty ? detail.eliteCaps.first : 1);
  final safeLevel = level.clamp(1, maxLevel < 1 ? 1 : maxLevel);
  final progress = maxLevel == 1 ? 1.0 : (safeLevel - 1) / (maxLevel - 1);

  int lerp(int start, int end) => _jsRound(start + (end - start) * progress);
  // Three decimals and not one: some tables give an attack interval to two
  // (2.85, 0.78), and one decimal showed those as 2.9 and 0.8.
  double lerpDouble(double start, double end) =>
      double.parse((start + (end - start) * progress).toStringAsFixed(3));
  final min = progression.min;
  final max = progression.max;
  return OperatorStatPoint(
    hp: lerp(min.hp, max.hp),
    attack: lerp(min.attack, max.attack),
    defense: lerp(min.defense, max.defense),
    resistance: lerp(min.resistance, max.resistance),
    redeployTime: lerp(min.redeployTime, max.redeployTime),
    dpCost: lerp(min.dpCost, max.dpCost),
    block: lerp(min.block, max.block),
    attackInterval: lerpDouble(min.attackInterval, max.attackInterval),
    hpRecoveryPerSec: lerpDouble(min.hpRecoveryPerSec, max.hpRecoveryPerSec),
  );
}

/// What one source (trust, the potential ranks or a module stage) adds to
/// an operator's stats. Every value is an addition; costs and the redeploy
/// time are usually negative.
class OperatorStatBonus {
  const OperatorStatBonus({
    this.hp = 0,
    this.attack = 0,
    this.defense = 0,
    this.resistance = 0,
    this.dpCost = 0,
    this.block = 0,
    this.redeployTime = 0,
    this.attackSpeed = 0,
  });

  static const none = OperatorStatBonus();

  final int hp;
  final int attack;
  final int defense;
  final int resistance;
  final int dpCost;
  final int block;
  final int redeployTime;

  /// Added to the attack speed, which starts at 100.
  final int attackSpeed;

  bool get isEmpty =>
      hp == 0 &&
      attack == 0 &&
      defense == 0 &&
      resistance == 0 &&
      dpCost == 0 &&
      block == 0 &&
      redeployTime == 0 &&
      attackSpeed == 0;

  OperatorStatBonus operator +(OperatorStatBonus other) {
    return OperatorStatBonus(
      hp: hp + other.hp,
      attack: attack + other.attack,
      defense: defense + other.defense,
      resistance: resistance + other.resistance,
      dpCost: dpCost + other.dpCost,
      block: block + other.block,
      redeployTime: redeployTime + other.redeployTime,
      attackSpeed: attackSpeed + other.attackSpeed,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is OperatorStatBonus &&
        other.hp == hp &&
        other.attack == attack &&
        other.defense == defense &&
        other.resistance == resistance &&
        other.dpCost == dpCost &&
        other.block == block &&
        other.redeployTime == redeployTime &&
        other.attackSpeed == attackSpeed;
  }

  @override
  int get hashCode => Object.hash(
        hp,
        attack,
        defense,
        resistance,
        dpCost,
        block,
        redeployTime,
        attackSpeed,
      );

  @override
  String toString() => 'OperatorStatBonus(hp: $hp, attack: $attack, '
      'defense: $defense, resistance: $resistance, dpCost: $dpCost, '
      'block: $block, redeployTime: $redeployTime, '
      'attackSpeed: $attackSpeed)';
}

/// The trust (in percent) from which its stat bonus no longer grows.
const operatorFullTrust = 100;

/// The highest potential rank.
const operatorMaxPotentialRank = 6;

/// The attack speed of an operator without any bonus.
const operatorBaseAttackSpeed = 100;

/// What [trust] percent of trust adds to [detail]'s stats: the full bonus
/// from 100% on and a rounded share of it below, as the game interpolates
/// between its two trust key frames.
OperatorStatBonus operatorTrustBonus(OperatorDetail detail, int trust) {
  final full = detail.trustBonus;
  if (full == null || trust <= 0) {
    return OperatorStatBonus.none;
  }
  final share = trust >= operatorFullTrust ? 1.0 : trust / operatorFullTrust;
  return OperatorStatBonus(
    hp: _jsRound(full.maxHp * share),
    attack: _jsRound(full.atk * share),
    defense: _jsRound(full.def * share),
  );
}

/// What the potential ranks up to [rank] (1 is no potential, 6 the last) add
/// to [detail]'s stats. Ranks that improve a talent add nothing here.
OperatorStatBonus operatorPotentialBonus(OperatorDetail detail, int rank) {
  var bonus = OperatorStatBonus.none;
  for (final potential in detail.potentials) {
    if (potential.rank > rank) {
      continue;
    }
    for (final modifier in potential.modifiers) {
      bonus += _attributeBonus(modifier.attribute, modifier.value);
    }
  }
  return bonus;
}

/// Whether [module] belongs to the form of the operator [detail] describes.
///
/// The tables file the modules of all of Amiya's forms under the Caster's
/// id; `tmplId` names the form a module is for. A snapshot from before it
/// had that does not say so, but the last part of the ids does:
/// `uniequip_002_amiya2` is the Guard's, not `char_002_amiya`'s.
bool _isOfForm(OperatorDetail detail, OperatorModule module) =>
    module.tmplId.isNotEmpty
        ? module.tmplId == detail.id
        : module.uniEquipId.split('_').last == detail.id.split('_').last;

/// What stage [stage] of the module [moduleId] adds to [detail]'s stats;
/// nothing when the operator has no such module or stage, or when the module
/// is another form's (Amiya).
OperatorStatBonus operatorModuleBonus(
  OperatorDetail detail,
  String? moduleId,
  int stage,
) {
  if (moduleId == null) {
    return OperatorStatBonus.none;
  }
  for (final module in detail.modules) {
    if (module.uniEquipId != moduleId || !_isOfForm(detail, module)) {
      continue;
    }
    for (final phase in module.battlePhases) {
      if (phase.equipLevel != stage) {
        continue;
      }
      var bonus = OperatorStatBonus.none;
      for (final entry in phase.attributeBlackboard) {
        bonus += _attributeBonus(entry.key, entry.value ?? 0);
      }
      return bonus;
    }
  }
  return OperatorStatBonus.none;
}

/// The modules of [detail] that change its stats at some stage, in the
/// game's order. The original module every operator starts with has no
/// stages and is left out, and so are the modules of another form (Amiya).
List<OperatorModule> operatorStatModules(OperatorDetail detail) {
  return [
    for (final module in detail.modules)
      if (_isOfForm(detail, module) &&
          module.battlePhases.any(
            (phase) => phase.attributeBlackboard.isNotEmpty,
          ))
        module,
  ];
}

/// Whether [module] can be equipped at [elite] and [level]: the game opens
/// a module at its promotion and level (`PHASE_2`, 40 to 60).
bool operatorModuleUsableAt(OperatorModule module, int elite, int level) {
  final unlockElite = switch (module.unlockEvolvePhase) {
    'PHASE_0' => 0,
    'PHASE_1' => 1,
    'PHASE_2' => 2,
    _ => 0,
  };
  return elite > unlockElite ||
      (elite == unlockElite && level >= module.unlockLevel);
}

/// One attribute change, by the names the tables use: potentials say
/// `MAX_HP` and `MAGIC_RESISTANCE`, module stages `max_hp` and
/// `magic_resistance`. An attribute this app shows no stat for adds nothing.
OperatorStatBonus _attributeBonus(String attribute, double value) {
  final amount = _jsRound(value);
  return switch (attribute.trim().toUpperCase()) {
    'MAX_HP' => OperatorStatBonus(hp: amount),
    'ATK' => OperatorStatBonus(attack: amount),
    'DEF' => OperatorStatBonus(defense: amount),
    'MAGIC_RESISTANCE' => OperatorStatBonus(resistance: amount),
    'COST' => OperatorStatBonus(dpCost: amount),
    'BLOCK_CNT' => OperatorStatBonus(block: amount),
    'RESPAWN_TIME' => OperatorStatBonus(redeployTime: amount),
    'ATTACK_SPEED' => OperatorStatBonus(attackSpeed: amount),
    _ => OperatorStatBonus.none,
  };
}

/// An operator's stats at a level with the chosen bonuses added.
class OperatorEffectiveStats {
  const OperatorEffectiveStats({
    required this.base,
    this.trust = OperatorStatBonus.none,
    this.potential = OperatorStatBonus.none,
    this.module = OperatorStatBonus.none,
  });

  /// The stats at the level without any bonus ([operatorStatsAt]).
  final OperatorStatPoint base;
  final OperatorStatBonus trust;
  final OperatorStatBonus potential;
  final OperatorStatBonus module;

  /// Everything added to [base].
  OperatorStatBonus get bonus => trust + potential + module;

  int get hp => base.hp + bonus.hp;
  int get attack => base.attack + bonus.attack;
  int get defense => base.defense + bonus.defense;
  int get resistance => base.resistance + bonus.resistance;
  int get dpCost => base.dpCost + bonus.dpCost;
  int get block => base.block + bonus.block;
  int get redeployTime => base.redeployTime + bonus.redeployTime;

  /// 100 without a bonus.
  int get attackSpeed => operatorBaseAttackSpeed + bonus.attackSpeed;

  /// The time between two attacks the tables give; the attack speed does
  /// not change it.
  double get attackInterval => base.attackInterval;

  /// [attackInterval] shortened by [attackSpeed], before the game rounds an
  /// attack to whole frames.
  double get effectiveAttackInterval =>
      attackSpeed <= 0 ? attackInterval : attackInterval * 100 / attackSpeed;
}

/// The stats of [detail] at [elite] and [level] with the bonus of [trust]
/// percent of trust, of the potential ranks up to [potentialRank] and of
/// stage [moduleStage] of the module [moduleId].
///
/// Each bonus is added as asked for: whether the module can be equipped at
/// that level is the caller's question ([operatorModuleUsableAt]). Talents
/// and skills are not applied. Null when the data has no stats.
OperatorEffectiveStats? operatorEffectiveStats(
  OperatorDetail detail, {
  required int elite,
  required int level,
  int trust = 0,
  int potentialRank = 1,
  String? moduleId,
  int moduleStage = 1,
}) {
  final base = operatorStatsAt(detail, elite, level);
  if (base == null) {
    return null;
  }
  return OperatorEffectiveStats(
    base: base,
    trust: operatorTrustBonus(detail, trust),
    potential: operatorPotentialBonus(detail, potentialRank),
    module: operatorModuleBonus(detail, moduleId, moduleStage),
  );
}
