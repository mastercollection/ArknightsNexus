import '../../domain/operator_facets.dart';
import 'dps_rules.dart';

/// What the trait of each branch does to damage. The tables have the traits
/// as text (`description`) with few numbers, so this is read off the KR
/// texts; `subProfessions[id].damageKind` gives the damage type.

/// What a branch does between and during its skills.
class DpsBranchRule {
  const DpsBranchRule({
    this.attacks = const [DpsHit()],
    this.reach = DpsReach.one,
    this.skillReach,
    this.burstAttacks,
    this.skillDamage,
    this.normalAttacks = true,
    this.attacksInSkill = true,
    this.traitScale,
    this.traitScaleKey,
    this.traitWeakKey,
    this.traitAtkKey,
    this.droneScaleKey,
    this.pulses = const [],
    this.healShare,
  });

  /// The hits of one normal attack.
  final List<DpsHit> attacks;

  /// Whom a hit without a reach of its own hits.
  final DpsReach reach;

  /// [reach] while a skill runs.
  final DpsReach? skillReach;

  /// The hits a "next attack" skill multiplies, when they are not
  /// [attacks].
  final List<DpsHit>? burstAttacks;

  /// The damage type while a skill runs.
  final DpsDamage? skillDamage;

  /// False for the branches that attack only while a skill runs.
  final bool normalAttacks;

  /// False for the branches whose skills replace the attack by something
  /// else (healing, deployment points).
  final bool attacksInSkill;

  /// The two factors of a trait that depends on the situation: when its
  /// condition holds and when it does not.
  final (double, double)? traitScale;

  /// The key of the trait's blackboard with the first of them.
  final String? traitScaleKey;

  /// The key of the trait's blackboard with the second of them.
  final String? traitWeakKey;

  /// The key of the trait's blackboard with an ATK bonus during skills.
  final String? traitAtkKey;

  /// The key of the trait's blackboard with the share a drone deals at most.
  final String? droneScaleKey;

  /// What the trait does by itself all the time, attacks or not.
  final List<DpsPulse> pulses;

  /// Healing mode: attacks deal damage and heal for this share of it.
  final DpsNum? healShare;
}

const _splash = DpsBranchRule(reach: DpsReach.all);
const _blockers = DpsBranchRule(reach: DpsReach.blocked);
const _chainJumps = DpsBranchRule(
  reach: DpsReach.chain(DpsKey(dpsTraitTargets)),
);

/// Key under which the engine puts the target count of a chain caster's
/// trait (`attack@max_target` or `attack@chain.max_target`: 3, from Elite 2
/// on 4) into the skill's numbers.
const dpsTraitTargets = 'trait:targets';

const dpsBranchRules = <String, DpsBranchRule>{
  // "Attacks all blocked enemies at once."
  'centurion': _blockers,
  'crusher': _blockers,
  'pusher': _blockers,
  // "Attacks all enemies in range", "deals area damage".
  'reaper': _splash,
  'stalker': _splash,
  'splashcaster': _splash,
  'blastcaster': _splash,
  'aoesniper': _splash,
  'fortress': _splash,
  // "Normal attacks deal damage twice."
  'sword': DpsBranchRule(
    attacks: [DpsHit(hits: DpsText(2))],
    burstAttacks: [DpsHit()],
  ),
  // "80% of the ATK when attacking from range."
  'lord': DpsBranchRule(traitScale: (1, 0.8)),
  // "120% against enemies it does not block."
  'instructor': DpsBranchRule(traitScale: (1.2, 1)),
  // "150% against enemies its reinforcements block."
  'tactician': DpsBranchRule(traitScale: (1.5, 1)),
  // "Attacks all enemies in range; 150% against those in the front row."
  'reaperrange': DpsBranchRule(reach: DpsReach.all, traitScale: (1.5, 1)),
  // "Attacks use ammunition and deal up to 120%."
  'hunter': DpsBranchRule(traitScale: (1.2, 1), traitScaleKey: 'atk_scale'),
  // "Other enemies around the target take 50% of the ATK."
  'hammer': DpsBranchRule(
    attacks: [
      DpsHit(),
      DpsHit(scale: DpsText(0.5), reach: DpsReach.others()),
    ],
  ),
  // "Deals damage twice in a small area; the second is an aftershock of
  // half the ATK."
  'bombarder': DpsBranchRule(
    attacks: [DpsHit(), DpsHit(scale: DpsText(0.5))],
    reach: DpsReach.all,
  ),
  'chain': _chainJumps,
  // "Controls a drone; its damage grows while it attacks the same enemy, to
  // 110% of the ATK." The caster attacks too: skills that say "stops
  // attacking and releases the drones" would otherwise mean nothing.
  'funnel': DpsBranchRule(droneScaleKey: 'max_atk_scale'),
  // "Does not attack; while a skill runs, deals area Arts damage to all
  // enemies in range." The branch table says NONE for it.
  'phalanx': DpsBranchRule(
    reach: DpsReach.all,
    normalAttacks: false,
    skillDamage: DpsDamage.arts,
  ),
  // "Does not attack; ATK grows to +200% within 40 seconds and falls back
  // when a skill ends." The full bonus is counted.
  'librator': DpsBranchRule(normalAttacks: false, traitAtkKey: 'atk'),
  // "Normal attacks deal Arts damage while a skill runs."
  'artsprotector': DpsBranchRule(skillDamage: DpsDamage.arts),
  // "Heals instead while a skill runs."
  'blessing': DpsBranchRule(attacksInSkill: false),
  // "Block becomes 0 while a skill runs", and every skill of the branch
  // says that it stops attacking.
  'bearer': DpsBranchRule(attacksInSkill: false),
  // "Lands while a skill runs and deals area damage."
  'skybreaker': DpsBranchRule(skillReach: DpsReach.all),
};

/// Operators whose trait says that they do not attack, in branches that do.
const dpsNonAttackers = {'char_376_therex'};

/// Branches without any damage: `bard` says that it does not attack, and
/// medics heal, which `heal_rules.dart` has.
bool dpsBranchDealsDamage(OperatorFacets facets) => switch (facets) {
      OperatorFacets(subProfessionId: 'phalanx') => true,
      OperatorFacets(damageKind: 'PHYSICAL' || 'MAGICAL') => true,
      _ => false,
    };
