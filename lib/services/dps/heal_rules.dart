import '../../domain/operator_facets.dart';
import 'branch_rules.dart';
import 'dps_rules.dart';

/// What heals, and how, in the vocabulary of the damage rules. Written like
/// `skill_overrides.dart`: the texts of the skills next to their
/// blackboards, with every number that has a key read from the key.
///
/// The healing mode counts what allies get from the operator's ATK:
/// attacks that heal, skills that heal at once or every second, and healing
/// for a share of the damage dealt. It leaves out
///
///  * healing that is a fixed number of HP or a share of the target's HP;
///  * what the operator heals itself for;
///  * healing talents, and what a talent or the receiver adds to healing;
///  * barriers and elemental injury;
///  * the damage that a healer deals.
///
/// The allies are taken to be wounded, so a skill that heals "a unit with
/// less than half of its HP" counts like any other.
///
/// A skill of another branch that is not in [dpsHealRules] has no row: it
/// does not heal allies, or only in a situation the tool cannot assume
/// (Pedro's at the moment an ally's HP drops, Marcille's without an enemy
/// in range, Makoto's by the state he is in).

/// The numbers of the trait the engine puts next to the skill's.
///
/// A blessing healer heals with this share of ATK in skills (0.75), a chain
/// healer keeps this share with each jump (0.75), an incantation medic heals
/// one ally for this share of the damage (0.5), and a bard heals everybody
/// for this share of ATK every second (0.1).
const dpsTraitHeal = 'trait:heal';
const dpsTraitChain = 'trait:chain';
const dpsTraitShare = 'trait:share';
const dpsTraitAura = 'trait:aura';

/// `skill` for bards: the key of the aura a skill sets instead.
const dpsAuraKeys = [
  'attack@atk_to_hp_recovery_ratio',
  'atk_to_hp_recovery_ratio',
];

const _chain = DpsReach.chain(
  DpsKey(dpsTraitTargets),
  keep: DpsKey(dpsTraitChain),
);

/// The branches that heal with their attacks, or in all of their skills.
const dpsHealBranches = <String, DpsBranchRule>{
  // "Restores the HP of allies."
  'physician': DpsBranchRule(),
  'watchman': DpsBranchRule(),
  // "... and elemental injury": that part is not HP.
  'wandermedic': DpsBranchRule(),
  // "Restores the HP of three allies at once."
  'ringhealer': DpsBranchRule(reach: DpsReach.count(DpsText(3))),
  // "Large healing range; 80% when healing distant targets."
  'healer': DpsBranchRule(
    traitScale: (1, 0.8),
    traitWeakKey: 'heal_scale',
  ),
  // "Healing jumps between three allies, 25% less with each jump."
  'chainhealer': DpsBranchRule(reach: _chain),
  // "Deals Arts damage and heals one ally in range for 50% of it."
  'incantationmedic': DpsBranchRule(healShare: DpsKey(dpsTraitShare)),
  // "Deals Arts damage; heals allies for 75% of the ATK instead while a
  // skill runs."
  'blessing': DpsBranchRule(
    attacks: [DpsHit(scale: DpsKey(dpsTraitHeal))],
    burstAttacks: [DpsHit()],
    normalAttacks: false,
  ),
  // "Does not attack; all allies in range get 10% of the ATK every second."
  'bard': DpsBranchRule(
    normalAttacks: false,
    attacksInSkill: false,
    pulses: [
      DpsPulse(DpsHit(scale: DpsKey(dpsTraitAura), reach: DpsReach.all)),
    ],
  ),
};

/// Every other branch: only the skills of [dpsHealRules] heal, and their
/// text gives the whole amount.
const dpsOtherHealers = DpsBranchRule(normalAttacks: false);

typedef _R = DpsSkillRule;
typedef _K = DpsKey;
typedef _N = DpsText;
typedef _H = DpsHit;
typedef _P = DpsPulse;

const _all = DpsReach.all;
const _two = DpsReach.count(_N(2));
const _heal = _K('heal_scale');
const _attackHeal = _K('attack@heal_scale');

/// Two scales of a hit that lasts: so much a second for so long.
const _healOverTime = _H(
  scale: _heal,
  hits: DpsOver(_K('duration'), _K('interval')),
);

/// The general reading is right; the entry says that the skill heals.
const _general = _R();

/// "Focuses on healing": the attack becomes healing for 100% of the ATK.
const _heals = _R();
const _talent = _R(gaps: {DpsGap.talent});

/// The next heal comes with a barrier.
const _barrier = _R(bursts: [_H()], gaps: {DpsGap.barrier});

/// Bards whose skill gives others a share of their ATK: not a bonus of
/// their own.
const _inspires = _R(leaves: {'atk'});

double _sumOf(List<double> values) => values[0] + values[1];

/// One more jump (`attack@chain.extra_value`) than the trait has.
const _longerChain = DpsReach.chain(
  DpsFormula([dpsTraitTargets, 'attack@chain.extra_value'], _sumOf),
  keep: _K(dpsTraitChain),
);

const dpsHealRules = <String, DpsSkillRule>{
  // ---- Physicians
  'skchr_reckpr_1': _general,
  // Some HP for every hit the target takes, a fixed number.
  'skchr_reckpr_2': _R(
    known: {'attack@fixed_heal_value'},
    gaps: {DpsGap.fixedHealing},
  ),
  'skchr_tuye_1': _barrier,
  // Three more heals when an ally falls below 20% HP.
  'skchr_tuye_2': _R(leaves: {'heal_scale'}, gaps: {DpsGap.condition}),
  // "Heals allies around where the shell hits."
  'skchr_folnic_2': _R(reach: _all),
  'skchr_bldsk_1': _R(bursts: [_H()], gaps: {DpsGap.fixedHealing}),
  'skchr_bldsk_2': _R(form: DpsForm.timed, seconds: _K('duration')),
  // Healing over time on top of the heal; twice as much below 50% HP.
  'skchr_ccheal_1': _R(
    bursts: [_H(), _healOverTime],
    known: {'heal_scale_2'},
    gaps: {DpsGap.condition},
  ),
  'skchr_ccheal_2': _R(
    bursts: [
      _H(
        scale: _heal,
        hits: DpsOver(_K('duration'), _K('interval')),
        reach: _all,
      ),
    ],
    replacesAttack: false,
    known: {'heal_scale_2'},
    gaps: {DpsGap.condition},
  ),
  // "Can heal one more ally."
  'skchr_myrrh_1': _R(reach: _two),
  'skchr_myrrh_2': _R(reach: _two),
  'skchr_shining_2': _barrier,
  // Twice in a battle.
  'skchr_susuro_2': _R(once: true),
  // The drone heals.
  'skchr_silent_2': _R(
    bursts: [],
    replacesAttack: false,
    gaps: {DpsGap.summons},
  ),

  // ---- Multi-target medics
  // "One target fewer."
  'skchr_breeze_1': _R(reach: _two),
  // "One target; half of it for those around it."
  'skchr_breeze_2': _R(
    attacks: [
      _H(reach: DpsReach.one),
      _H(scale: _K('attack@scale'), reach: DpsReach.others()),
    ],
  ),
  'skchr_cgbird_2': _barrier,

  // ---- Therapists
  // "The amount is not reduced by the trait."
  'skchr_ceylon_1': _R(bestTrait: true),
  'skchr_lumen_1': _R(
    bursts: [
      _H(
        scale: _K('aura.heal_scale'),
        hits: DpsOver(_K('aura.projectile_life_time'), _K('aura.interval')),
        reach: _all,
      ),
    ],
  ),
  // The ammunition only goes into allies with a status, and with it the
  // 200%; without one the skill does not end.
  'skchr_lumen_3': _R(
    form: DpsForm.lasting,
    leaves: {'heal_scale'},
    gaps: {DpsGap.condition},
  ),
  'skchr_nowell_2': _R(
    bursts: [
      _H(
        scale: _heal,
        hits: DpsOver(_K('status_resistance[limit]'), _K('interval')),
        reach: DpsReach.count(_K('max_target')),
      ),
    ],
    replacesAttack: false,
    known: {'nowell_s_2[immediately_heal].heal_scale'},
  ),
  'skchr_whispr_1': _R(reach: _two),
  'skchr_whispr_2': _talent,
  'skchr_finlpp_1': _R(reach: _all),
  // "The interval is much shorter" while the value is positive: a factor.
  'skchr_finlpp_2': _R(intervalFactor: _K('base_attack_time')),

  // ---- Wandering medics
  'skchr_agoat2_1': _R(reach: _two),
  'skchr_agoat2_2': _R(bursts: [_H(reach: _all)]),
  // "Each heal becomes five, for different targets first."
  'skchr_agoat2_3': _R(hits: _N(5), gaps: {DpsGap.talent}),
  'skchr_chnut_1': _R(bursts: [_H()], gaps: {DpsGap.elemental}),
  // 150% for the same target again.
  'skchr_chnut_2': _R(
    known: {'attack@heal_continuously_scale'},
    gaps: {DpsGap.condition},
  ),
  'skchr_glider_1': _R(bursts: [_H(reach: _two)]),
  'skchr_mberry_2': _R(intervalFactor: _K('base_attack_time')),

  // ---- Chain healers
  'skchr_turdus_1': _R(reach: _longerChain),
  // One heal, and healing over time for everybody it reached.
  'skchr_turdus_2': _R(
    bursts: [
      _H(),
      _H(
        scale: _K('turdus_s2[continues_heal].heal_scale'),
        hits: _K('bonus_duration'),
        reach: DpsReach.count(_K(dpsTraitTargets)),
      ),
    ],
  ),
  'skchr_papyrs_1': _R(gaps: {DpsGap.barrier}),
  'skchr_papyrs_2': _R(reach: _longerChain),
  'skchr_peper_2': _R(reach: _longerChain, gaps: {DpsGap.talent}),
  'skchr_monstr_1': _R(
    reach: DpsReach.chain(_K('chain.max_target'), keep: _K(dpsTraitChain)),
  ),
  // Healing the reconstruction gives one more.
  'skchr_monstr_2': _R(gaps: {DpsGap.talent, DpsGap.summons}),
  // Fights, and heals only herself.
  'skchr_monstr_3': _R(stopsAttacking: true, known: {'attack@heal_scale'}),

  // ---- Field medics
  // The interval: as for Purestream's.
  'skchr_taraxa_1': _R(intervalFactor: _K('attack@base_attack_time')),
  // Heals one operator that has taken off as well, if there is one.
  'skchr_taraxa_2': _R(
    atk: _K('attack@atk'),
    attacks: [
      _H(scale: _attackHeal),
      _H(
        scale: _K('attack@heal_scale_2'),
        reach: DpsReach.others(_K('attack@splash_num')),
      ),
    ],
    gaps: {DpsGap.condition},
  ),
  'skchr_kalts2_2': _R(reach: _all),
  'skchr_kalts2_3': _R(reach: _two),

  // ---- Incantation medics: Arts damage, half of it heals
  // "The next attack ... and the trait heals one more."
  'skchr_renatu_1': _R(
    bursts: [_H(scale: _K('atk_scale'), allies: _N(2))],
  ),
  'skchr_renatu_2': _R(reach: _two),
  'skchr_titi_2': _R(stopsAttacking: true, gaps: {DpsGap.talent}),
  // Damage that also heals, but only when the ally is attacked.
  'skchr_vendla_2': _R(gaps: {DpsGap.whenHit}),
  // Like the damage, one hit for each of the two allies is counted; it
  // triggers the trait "only on that ally". So the hits heal as many as
  // carry the fireballs, and with one ally in range only one of them does.
  'skchr_reed2_2': _R(
    pulses: [
      _P(
        _H(scale: _K('atk_scale'), allies: _K('max_target')),
        every: _K('cooldown'),
      ),
    ],
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_reed2_3': _R(
    atk: _K('reed2_skil_3[switch_mode].atk'),
    reach: DpsReach.count(_K('max_target')),
  ),
  // Whether damage that is no attack starts the trait is not in the text.
  'skchr_hbisc2_2': _R(stopsAttacking: true, gaps: {DpsGap.unclear}),

  // ---- Blessing healers
  'skchr_flwr2_2': _R(form: DpsForm.lasting),
  'skchr_haruka_2': _R(
    reach: DpsReach.count(
      DpsScaled(_K('attack@max_target_heal_add'), plus: 1),
    ),
    leaves: {'atk'},
    gaps: {DpsGap.laterUses},
  ),
  'skchr_slent2_3': _R(once: true),
  'skchr_tknogi_2': _R(
    stopsAttacking: true,
    pulses: [
      _P(_H(scale: _K('attack@atk_to_hp_recovery_ratio'), reach: _all)),
    ],
  ),
  'skchr_xingzh_1': _R(reach: _all),
  // More for those who have her talent.
  'skchr_xingzh_2': _R(
    known: {
      'attack@xingzh_s_2[heal].interval',
      'attack@xingzh_s_2[heal].atk_to_hp_recovery_ratio',
    },
    gaps: {DpsGap.talent},
  ),

  // ---- Bards
  'skchr_cetsyr_1': _R(form: DpsForm.lasting),
  // 100 HP for every hit an ally takes.
  'skchr_dolris_1': _R(
    known: {'attack@heal_value_s1'},
    gaps: {DpsGap.fixedHealing},
  ),
  // "The trait does not heal; every 0.3 s one ally gets 25% of the ATK."
  'skchr_dolris_2': _R(
    aura: _N(0),
    pulses: [_P(_H(scale: _attackHeal, reach: DpsReach.one), every: _interval)],
  ),
  'skchr_heidi_1': _inspires,
  'skchr_sora_2': _inspires,
  'skchr_skadi2_2': _inspires,
  // "The trait takes 5% HP every second instead."
  'skchr_skadi2_3': _R(aura: _N(0), leaves: {'atk'}),

  // ---- Guardians
  'skchr_shu_1': _general,
  'skchr_shu_2': _heals,
  // "Attacks heal an ally as well."
  'skchr_shu_3': _heals,
  'skchr_baslin_1': _general,
  'skchr_baslin_2': _R(gaps: {DpsGap.barrier}),
  'skchr_nearl_1': _general,
  'skchr_nearl_2': _heals,
  'skchr_sunbr_1': _general,
  // "Cooks for 10 seconds, then heals."
  'skchr_sunbr_2': _R(pause: _K('disarm')),
  'skchr_hmau_1': _general,
  'skchr_hmau_2': _heals,
  'skchr_spot_1': _heals,
  'skchr_demkni_1': _general,
  'skchr_demkni_2': _R(reach: _all),
  'skchr_demkni_3': _R(
    stopsAttacking: true,
    pulses: [_P(_H(scale: _attackHeal, reach: _all))],
  ),
  'skchr_blemsh_1': _general,
  'skchr_blemsh_2': _R(
    stopsAttacking: true,
    pulses: [
      _P(_H(scale: _K('attack@atk_to_hp_recovery_ratio'), reach: _all)),
    ],
  ),
  'skchr_blemsh_3': _R(scale: _heal),
  // The ATK and attack speed are for the one who eats.
  'skchr_sensi_1': _R(
    stopsAttacking: true,
    bursts: [_H(scale: _heal)],
    leaves: {'atk', 'attack_speed'},
  ),
  'skchr_sensi_2': _R(
    stopsAttacking: true,
    bursts: [_H(scale: _heal, reach: _all)],
    pulses: [_P(_H(scale: _K('tick_heal_scale'), reach: _all))],
  ),

  // ---- Others
  'skchr_jcinta_2': _R(
    stopsAttacking: true,
    pulses: [
      _P(
        _H(
          scale: _attackHeal,
          reach: DpsReach.count(_K('attack@heal_max_target')),
        ),
      ),
    ],
  ),
  'skchr_myrtle_2': _R(
    stopsAttacking: true,
    pulses: [_P(_H(scale: _attackHeal, reach: DpsReach.one))],
  ),
  'skchr_wanqin_2': _R(
    stopsAttacking: true,
    pulses: [_P(_H(scale: _attackHeal, reach: _all))],
  ),
  'skchr_sleach_2': _R(
    stopsAttacking: true,
    pulses: [
      _P(_H(scale: _K('atk_to_hp_recovery_ratio'), reach: DpsReach.one)),
    ],
  ),
  'skchr_lisa_3': _R(
    stopsAttacking: true,
    pulses: [
      _P(_H(scale: _K('attack@atk_to_hp_recovery_ratio'), reach: _all)),
    ],
  ),
  'skchr_podego_1': _heals,
  // "Spends a coin; the next attack heals": how fast the coins come is not
  // the skill's, so there is only the amount.
  'skchr_swire2_1': _R(
    form: DpsForm.instant,
    bursts: [_H(scale: _attackHeal)],
  ),
  // Three times in a battle.
  'skchr_rdoc_2': _R(once: true),
  // Alchemical units that heal around them every second.
  'skchr_thorn2_1': _R(
    form: DpsForm.instant,
    bursts: [
      _H(
        scale: _K('hp_recovery_per_sec_ratio'),
        hits: _K('projectile_delay_time'),
        reach: _all,
      ),
    ],
  ),
  'skchr_thorn2_2': _R(
    form: DpsForm.instant,
    bursts: [
      _H(
        scale: _K('hp_recovery_per_sec_ratio_chr'),
        hits: _K('projectile_delay_time'),
        reach: _all,
      ),
    ],
    // How much less the enemies heal.
    known: {'heal_scale'},
  ),
  'skchr_tinman_2': _R(
    form: DpsForm.instant,
    bursts: [
      _H(
        scale: _K('hp_recovery_per_sec_ratio'),
        hits: _K('projectile_delay_time'),
        reach: _all,
      ),
    ],
  ),
  // Heal for a share of the damage dealt.
  'skchr_strong_2': _R(
    attacks: [_H(damage: DpsDamage.physical, share: _K('scale'))],
  ),
  'skchr_nightm_1': _R(
    attacks: [
      _H(
        damage: DpsDamage.arts,
        reach: DpsReach.one,
        share: _attackHeal,
        allies: _K('attack@max_target'),
      ),
    ],
  ),
};

const _interval = _K('interval');

/// `reckpr` of `skchr_reckpr_1`: the last part of the operator's id.
final _healerNames = {
  for (final id in dpsHealRules.keys) id.split('_')[1],
};

/// Whether the healing mode can have numbers for an operator, from what the
/// list of operators has of it.
bool dpsMayHeal(String operatorId, OperatorFacets facets) =>
    dpsHealBranches.containsKey(facets.subProfessionId) ||
    _healerNames.contains(operatorId.split('_').last);
