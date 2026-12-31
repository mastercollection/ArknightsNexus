import 'dart:math' as math;

/// The vocabulary the damage rules are written in: what a skill or a branch
/// does, as data. `dps_engine.dart` reads it.

enum DpsDamage {
  physical,
  arts,
  trueDamage,

  /// Healing: DEF and RES do not count, and it goes to allies.
  heal,
}

/// The effects of a skill the numbers leave out. A row with any of them is
/// marked as partly modelled and names them.
enum DpsGap {
  /// The skill makes a talent stronger or more frequent.
  talent,

  /// Something happens with a chance.
  chance,

  /// Elemental damage or injury.
  elemental,

  /// A bonus that builds up; the note says how the number treats it.
  buildUp,

  /// Damage or a bonus that needs a condition (low HP, a status, a charge).
  condition,

  /// More damage than the attacks counted (a trail, a field, a splash).
  extraDamage,

  /// Lower DEF or RES of the enemy, or more damage taken by it, also when
  /// only others gain from it.
  weakens,

  /// Damage dealt only when the operator is attacked.
  whenHit,

  /// Summons, traps and devices.
  summons,

  /// Stronger from a later use on; the first use is counted.
  laterUses,

  /// A second mode the skill switches to.
  modes,

  /// Effects on other operators.
  allies,

  /// Healing mode: a barrier.
  barrier,

  /// Healing mode: a fixed number of HP, or a share of the target's.
  fixedHealing,

  /// The text does not say whether something of it counts.
  unclear,

  /// "Weakness damage": the type of the damage goes by the enemy's DEF and
  /// RES. The tables do not say how, so the branch's or skill's own type is
  /// counted.
  damageType,

  /// A key of the skill no rule knows.
  other,
}

/// A number of a skill level, by the keys of its blackboard.
typedef DpsBlackboard = Map<String, double>;

/// A number in a rule: a key of the skill's blackboard, or a value only the
/// skill's text gives.
sealed class DpsNum {
  const DpsNum();

  double? of(DpsBlackboard values);

  /// The keys the number reads.
  Iterable<String> get keys => const [];
}

/// The value of a blackboard key.
class DpsKey extends DpsNum {
  const DpsKey(this.key);

  final String key;

  @override
  double? of(DpsBlackboard values) => values[key];

  @override
  Iterable<String> get keys => [key];
}

/// A number the skill's or the trait's text says in words ("attacks twice").
class DpsText extends DpsNum {
  const DpsText(this.value);

  final double value;

  @override
  double? of(DpsBlackboard values) => value;
}

/// How often something that comes every [every] seconds comes in [seconds].
class DpsOver extends DpsNum {
  const DpsOver(this.seconds, this.every);

  final DpsNum seconds;
  final DpsNum every;

  @override
  double? of(DpsBlackboard values) {
    final total = seconds.of(values);
    final step = every.of(values);
    return total == null || step == null || step <= 0 ? null : total / step;
  }

  @override
  Iterable<String> get keys => [...seconds.keys, ...every.keys];
}

/// [value] times [factor], plus [plus].
class DpsScaled extends DpsNum {
  const DpsScaled(this.value, {this.factor = 1, this.plus = 0});

  final DpsNum value;
  final double factor;
  final double plus;

  @override
  double? of(DpsBlackboard values) {
    final number = value.of(values);
    return number == null ? null : number * factor + plus;
  }

  @override
  Iterable<String> get keys => value.keys;
}

/// A formula over [reads]; null when one of them is missing.
class DpsFormula extends DpsNum {
  const DpsFormula(this.reads, this.formula);

  final List<String> reads;
  final double Function(List<double> values) formula;

  @override
  double? of(DpsBlackboard values) {
    final numbers = [
      for (final key in reads)
        if (values[key] case final value?) value,
    ];
    return numbers.length == reads.length ? formula(numbers) : null;
  }

  @override
  Iterable<String> get keys => reads;
}

/// Which enemies a hit reaches. The enemies are taken to stand together and
/// in range.
enum DpsReachKind {
  /// [DpsReach.count] enemies at most.
  count,

  /// Every enemy.
  all,

  /// As many as the operator blocks.
  blocked,

  /// The enemies next to the target, without it; [DpsReach.count] at most.
  others,

  /// Jumps from enemy to enemy, [DpsReach.count] in all, and loses
  /// [dpsChainLoss] of the damage with each jump, unless [DpsReach.keep]
  /// says otherwise.
  chain,

  /// The target, and only when it is the only enemy.
  alone,

  /// [DpsReach.count] enemies at most, when there is more than one.
  group,
}

/// "Reduced by 15% with each jump": the trait text of the chain casters. No
/// key of the tables has it.
const dpsChainLoss = 0.15;

class DpsReach {
  const DpsReach._(this.kind, [this.count, this.starts, this.keep]);

  const DpsReach.count(DpsNum count) : this._(DpsReachKind.count, count);
  const DpsReach.others([DpsNum? count]) : this._(DpsReachKind.others, count);
  const DpsReach.group(DpsNum count) : this._(DpsReachKind.group, count);

  /// [starts] is how many enemies the attack hits before it jumps.
  /// [keep] is the share that is left after a jump.
  const DpsReach.chain(DpsNum count, {DpsNum? starts, DpsNum? keep})
      : this._(DpsReachKind.chain, count, starts, keep);

  static const one = DpsReach._(DpsReachKind.count, DpsText(1));
  static const all = DpsReach._(DpsReachKind.all);
  static const blocked = DpsReach._(DpsReachKind.blocked);
  static const alone = DpsReach._(DpsReachKind.alone);

  final DpsReachKind kind;
  final DpsNum? count;
  final DpsNum? starts;
  final DpsNum? keep;

  Iterable<String> get keys =>
      [...?count?.keys, ...?starts?.keys, ...?keep?.keys];
}

/// One hit of an attack or a skill.
class DpsHit {
  const DpsHit({
    this.scale = const DpsText(1),
    this.hits = const DpsText(1),
    this.reach,
    this.damage,
    this.share,
    this.allies,
  });

  /// Share of the operator's ATK.
  final DpsNum scale;
  final DpsNum hits;

  /// Null keeps the branch's reach.
  final DpsReach? reach;

  /// Null keeps the skill's damage type.
  final DpsDamage? damage;

  /// Healing mode: the share of the damage dealt that heals, and how many
  /// allies get it (1 when it is null).
  final DpsNum? share;
  final DpsNum? allies;

  Iterable<String> get keys => [
        ...scale.keys,
        ...hits.keys,
        ...?reach?.keys,
        ...?share?.keys,
        ...?allies?.keys,
      ];
}

/// A hit that comes every [every] seconds while the skill runs.
class DpsPulse {
  const DpsPulse(this.hit, {this.every = const DpsText(1)});

  final DpsHit hit;
  final DpsNum every;

  Iterable<String> get keys => [...hit.keys, ...every.keys];
}

/// How long a skill lasts.
enum DpsForm {
  /// One blow; the skill takes the place of one attack.
  instant,

  /// Some seconds.
  timed,

  /// Until its ammunition is spent.
  ammo,

  /// Until the operator leaves (or all the time, for a passive skill).
  lasting,
}

/// What the general reading of a skill's blackboard gets wrong or cannot
/// know. Every field left out keeps the general reading.
class DpsSkillRule {
  const DpsSkillRule({
    this.form,
    this.seconds,
    this.shots,
    this.pause,
    this.rest,
    this.damage,
    this.scale,
    this.hits,
    this.reach,
    this.attacks,
    this.stopsAttacking = false,
    this.bursts,
    this.pulses = const [],
    this.atk,
    this.speed,
    this.intervalFactor,
    this.traitFactor,
    this.bestTrait = false,
    this.drones,
    this.aura,
    this.idleAttacks = true,
    this.replacesAttack = true,
    this.once = false,
    this.known = const {},
    this.leaves = const {},
    this.gaps = const {},
  });

  final DpsForm? form;

  /// The duration, when the table does not have it.
  final DpsNum? seconds;

  /// How many attacks the ammunition is good for.
  final DpsNum? shots;

  /// Seconds of the skill without an attack. They come on top of the time
  /// that ammunition lasts.
  final DpsNum? pause;

  /// Seconds without an attack after the skill (the operator is stunned).
  final DpsNum? rest;

  /// The type of all damage of the skill.
  final DpsDamage? damage;

  /// Multiplies each attack during the skill.
  final DpsNum? scale;

  /// How often each attack hits during the skill, or the one blow of an
  /// instant skill.
  final DpsNum? hits;
  final DpsReach? reach;

  /// Replaces the attack of the branch while the skill runs.
  final List<DpsHit>? attacks;
  final bool stopsAttacking;

  /// The blows of one activation; for an instant skill its whole damage.
  final List<DpsHit>? bursts;
  final List<DpsPulse> pulses;

  /// ATK bonus (a share) and attack speed instead of the general keys.
  final DpsNum? atk;
  final DpsNum? speed;

  /// Multiplies the attack interval. The tables have two meanings for
  /// `base_attack_time`: seconds to add (the general reading), and, for a
  /// few skills, a factor. Only the text tells them apart: those say that
  /// the interval gets shorter while the value is positive.
  final DpsNum? intervalFactor;

  /// Multiplies the ATK bonus of the branch's trait (liberators).
  final DpsNum? traitFactor;

  /// The trait's better case holds whatever the user chose ("ranged attacks
  /// no longer deal reduced damage").
  final bool bestTrait;

  /// Drones of a mech-accord caster while the skill runs.
  final DpsNum? drones;

  /// Healing mode: the share of ATK a bard's trait gives every second while
  /// the skill runs, when it is not under the trait's own key.
  final DpsNum? aura;

  /// False for the skills that forbid normal attacks while they are off.
  final bool idleAttacks;

  /// False for an instant skill that costs no attack.
  final bool replacesAttack;

  /// The skill can run once per deployment.
  final bool once;

  /// Keys that change no damage of this skill.
  final Set<String> known;

  /// Keys with a general meaning that does not hold here: neither used nor
  /// reported. [gaps] says what is missing, if anything is.
  final Set<String> leaves;

  /// What the numbers leave out although no unknown key tells.
  final Set<DpsGap> gaps;

  Iterable<String> get keys => [
        for (final number in [
          seconds,
          shots,
          pause,
          rest,
          scale,
          hits,
          atk,
          speed,
          intervalFactor,
          traitFactor,
          drones,
          aura,
        ])
          ...?number?.keys,
        ...?reach?.keys,
        for (final hit in [...?attacks, ...?bursts]) ...hit.keys,
        for (final pulse in pulses) ...pulse.keys,
        ...known,
        ...leaves,
      ];
}

/// Damage after defence is at least this share of the attack. Our constant:
/// the tables do not have it.
const dpsMinimumDamage = 0.05;

/// The attack speed counts between these. Our constants, as above.
const dpsMinimumSpeed = 20.0;
const dpsMaximumSpeed = 600.0;

/// [attack] of type [damage] against an enemy with [defense] and
/// [resistance], of which [ignoredDefenseShare], [ignoredDefense] and
/// [ignoredResistance] do not count.
double dpsDamageOf(
  double attack,
  DpsDamage damage, {
  required double defense,
  required double resistance,
  double ignoredDefenseShare = 0,
  double ignoredDefense = 0,
  double ignoredResistance = 0,
}) {
  final through = switch (damage) {
    DpsDamage.physical => attack -
        math.max(0, defense * (1 - ignoredDefenseShare) - ignoredDefense),
    DpsDamage.arts =>
      attack * (1 - (resistance - ignoredResistance).clamp(0, 100) / 100),
    DpsDamage.trueDamage || DpsDamage.heal => attack,
  };
  return math.max(through, attack * dpsMinimumDamage);
}
