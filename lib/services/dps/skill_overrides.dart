import 'dps_rules.dart';

/// What the general reading of a skill's blackboard misses, by skill id.
///
/// Written by reading the game's own skill texts next to their blackboards
/// (Korean and English tables, Chinese ones for operators not released
/// there). Three things are only in the texts: the damage type of a skill
/// that changes it, how often an attack hits ("attacks twice"), and whom it
/// hits ("all blocked enemies"). Every number with a key is read from the
/// key, so it is right at every skill level.
///
/// A new operator needs an entry only if the general reading is wrong; an
/// unknown key marks the skill as partly modelled by itself. "Stops
/// attacking" and "is stunned afterwards" have no key: look for them in the
/// text of every new skill.

typedef _R = DpsSkillRule;
typedef _K = DpsKey;
typedef _N = DpsText;
typedef _H = DpsHit;
typedef _P = DpsPulse;

const _arts = DpsDamage.arts;
const _phys = DpsDamage.physical;
const _true = DpsDamage.trueDamage;

const _one = DpsReach.one;
const _all = DpsReach.all;
const _blocked = DpsReach.blocked;

const _scale = _K('atk_scale');
const _attackScale = _K('attack@atk_scale');

// Rules several skills share.
const _twice = _R(hits: _N(2));
const _thrice = _R(hits: _N(3));
const _artsAttacks = _R(damage: _arts);
const _blockedReach = _R(reach: _blocked);
const _burstAll = _R(bursts: [_H(scale: _scale, reach: _all)]);
const _artsBurstAll = _R(
  damage: _arts,
  bursts: [_H(scale: _scale, reach: _all)],
);
const _heals = _R(stopsAttacking: true, bursts: []);
const _dodges = _R(known: {'prob'});
const _bestTrait = _R(bestTrait: true);

/// "Stops attacking" in the text, and no key says so.
const _stops = _R(stopsAttacking: true);
const _talent = _R(gaps: {DpsGap.talent});
const _whenHitOnly = _R(
  stopsAttacking: true,
  leaves: {'atk_scale'},
  gaps: {DpsGap.whenHit},
);

/// One trap (or device) per use; placing it costs no attack.
const _trap = _R(
  form: DpsForm.instant,
  replacesAttack: false,
  bursts: [_H(scale: _scale, reach: _one)],
  known: {'cnt'},
);
const _trapAll = _R(
  form: DpsForm.instant,
  replacesAttack: false,
  bursts: [_H(scale: _scale, reach: _all)],
  known: {'cnt'},
);

double _sum(List<double> values) =>
    values.fold(0, (total, value) => total + value);

/// ATK +100% and five blows, each granting another +30%: on average two
/// more steps than none. The blow's own bonus is part of the ATK.
double _headb2(List<double> v) => v[0] * (1 + v[1] + v[2] * 2);

double _growing(List<double> v) => v[0] + v[1] * v[2];

/// 1 + (share of attacks) x (extra damage).
double _expected(List<double> v) => 1 + v[0] * (v[1] - 1);

/// Charges that each add a share and are spent one per attack: the mean.
double _spentCharges(List<double> v) => v[0] * (v[1] + 1) / 2;

double _vvana2(List<double> v) => v[0] + v[1] * 2 * v[2];

double _peacok1(List<double> v) => (1 - v[1]) * v[0] + v[1] * v[0] * v[2];

double _product(List<double> v) => v.fold(1, (total, value) => total * value);

const dpsSkillRules = <String, DpsSkillRule>{
  // ---- Vanguards
  'skchr_vulpis_1': _R(
    form: DpsForm.instant,
    bursts: [_H(), _H(scale: _K('extra_damage_ratio'), damage: _arts)],
  ),
  'skchr_vulpis_2': _R(
    damage: _arts,
    bursts: [_H(scale: _scale, reach: DpsReach.count(_K('max_target')))],
  ),
  // "ASPD gradually reduces from +180 to +0": half of it on average.
  'skchr_vulpis_3': _R(
    reach: _blocked,
    speed: DpsScaled(_K('attack_speed'), factor: 0.5),
  ),
  'skchr_chiave_2': _artsBurstAll,
  'skchr_texas_2': _R(
    damage: _arts,
    bursts: [_H(scale: _scale, hits: _N(2), reach: _all)],
  ),
  'skchr_flamtl_2': _R(
    bursts: [
      _H(
        scale: _scale,
        hits: _N(2),
        reach: DpsReach.count(_K('max_target')),
      ),
    ],
    known: {'flamtl_s_2.prob', 'flamtl_s_2.duration'},
  ),
  'skchr_flamtl_3': _R(
    intervalFactor: _K('base_attack_time'),
    known: {'prob'},
  ),
  'skchr_saga_2': _R(
    bursts: [_H(scale: _scale, reach: DpsReach.count(_N(6)))],
  ),
  'skchr_saga_3': _R(reach: _blocked, gaps: {DpsGap.condition}),
  'skchr_siege_2': _burstAll,
  'skchr_buildr_2': _R(
    known: {
      'buildr_s_2[b].duration',
      'buildr_s_2[b].atk',
      'buildr_s_2[b].def',
      'buildr_s_2[b].cost',
      'buildr_s_2[b].interval',
    },
  ),
  'skchr_bpipe_2': _twice,
  'skchr_bpipe_3': _thrice,
  'skchr_grani_2': _blockedReach,
  'skchr_fang2_1': _twice,
  'skchr_fang2_2': _blockedReach,
  'skchr_sddrag_2': _R(
    attacks: [_H(), _H(scale: _K('attack@skill.atk_scale'), damage: _arts)],
  ),
  'skchr_vigil_3': _R(hits: _N(3), gaps: {DpsGap.condition}),
  'skchr_mlyss_3': _R(
    known: {'mlyss_s_3[unmoveable].duration'},
    gaps: {DpsGap.summons},
  ),
  'skchr_mlyss_2': _R(gaps: {DpsGap.summons}),
  'skchr_mitm_1': _R(
    bursts: [_H(scale: _K('aoe_damage_scale'), reach: _all)],
  ),
  'skchr_closur_2': _R(
    known: {
      'cost_return',
      'cost_period',
      'closur_s_2[add_cost_period].cost',
      'closur_s_2[add_cost_period].interval',
    },
  ),
  'skchr_closur_3': _R(
    known: {
      'cost_attack_add',
      'attack_trigger_cnt',
      'max_trigger_cnt',
      'attack@slow_down',
      'attack@slow_down_time',
      'attack@slow_down_max',
      'attack@max_stack_cnt',
      'cost_period',
      'closur_s_3[add_cost_period].cost',
      'closur_s_3[add_cost_period].interval',
    },
  ),
  'skchr_ines_1': _R(
    bursts: [
      _H(),
      _H(
        scale: _K('bleed_atk_scale'),
        hits: _K('bleed_duration'),
        damage: _arts,
      ),
    ],
  ),
  'skchr_ines_2': _R(
    known: {'attack@steal_atk_speed', 'attack@steal_atk_speed_max'},
  ),
  'skchr_ines_3': _R(
    bursts: [_H(scale: _scale, reach: DpsReach.count(_K('max_target')))],
  ),
  'skchr_puzzle_2': _R(
    leaves: {'attack@atk_scale_2', 'attack@addtion_cnt', 'attack@max_cnt'},
    known: {'attack@duration_2'},
    gaps: {DpsGap.extraDamage, DpsGap.buildUp},
  ),
  'skchr_chilc_2': _dodges,

  // ---- Guards
  'skchr_alga_1': _twice,
  'skchr_pallas_1': _twice,
  'skchr_pallas_2': _R(known: {'attack@buff_prob'}),
  'skchr_sophia_2': _blockedReach,
  'skchr_varkis_1': _thrice,
  'skchr_varkis_2': _R(
    scale: _K('attack@s2_atk_scale'),
    known: {'dynamic_dec_per_sec'},
  ),
  'skchr_broca_1': _artsAttacks,
  'skchr_broca_2': _R(damage: _arts, rest: _N(5)),
  'skchr_ghost_2': _R(rest: _N(10)),
  'skchr_huang_3': _R(
    reach: _all,
    bursts: [_H(scale: _K('damage_by_atk_scale'), reach: _all)],
    gaps: {DpsGap.buildUp},
  ),
  'skchr_gvial2_3': _R(known: {'final_duration', 'interval', 'priority'}),
  'skchr_fuze_2': _R(
    bursts: [_H(scale: _scale, hits: _N(5), reach: _all)],
    known: {'skill_max_trigger_time'},
  ),
  'skchr_etlchi_1': _twice,
  'skchr_etlchi_2': _R(
    stopsAttacking: true,
    pulses: [_P(_H(scale: _scale, reach: _all), every: _K('interval'))],
  ),
  'skchr_etlchi_3': _R(
    known: {
      'attack@max_hp_scale',
      'attack@def_scale',
      'attack@magic_resistance_scale',
    },
    leaves: {'attack@max_target'},
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_highmo_1': _twice,
  'skchr_highmo_2': _dodges,
  'skchr_crow_1': _twice,
  'skchr_excu2_2': _R(known: {'prob', 'recover_cnt'}),
  'skchr_excu2_3': _R(
    bursts: [_H(scale: _K('attack@final_atk_scale'), reach: _all)],
    leaves: {'attack@atk'},
    known: {'trait_ratio', 'attack@max_stack_cnt'},
    gaps: {DpsGap.buildUp},
  ),
  'skchr_humus_2': _R(
    atk: _K('humus_s_2[peak_2].peak_performance.atk'),
    known: {
      'humus_s_2[peak_1].peak_performance.atk',
      'humus_s_2[peak_1].peak_performance.hp_ratio',
      'humus_s_2[peak_2].peak_performance.hp_ratio',
    },
    gaps: {DpsGap.condition},
  ),
  'skchr_demetr_1': _twice,
  'skchr_demetr_2': _talent,
  'skchr_demetr_3': _R(
    atk: _K('attack@demetr_s3[bonus].atk'),
    speed: _K('attack@demetr_s3[bonus].attack_speed'),
    attacks: [
      _H(
        scale: DpsFormula(
          [
            'attack@demetr_s3[bonus].prob',
            'attack@demetr_s3[bonus].prob_atk_scale',
          ],
          _expected,
        ),
      ),
    ],
    known: {
      'attack@demetr_s3[target_timer].time_stack',
      'attack@demetr_s3[target_timer].interval',
      'attack@finish_listener_duration',
    },
  ),
  'skchr_dagda_1': _R(
    bursts: [_H(scale: _K('attack@defensive_atk_scale'))],
  ),
  'skchr_dagda_2': _twice,
  'skchr_chyue_1': _R(
    bursts: [_H(scale: _scale)],
    known: {'cnt', 'times'},
  ),
  'skchr_chyue_2': _R(
    bursts: [_H(scale: _scale, reach: DpsReach.count(_K('max_target')))],
    known: {'atk_scale_down'},
    gaps: {DpsGap.condition},
  ),
  'skchr_chyue_3': _R(
    bursts: [_H(scale: _scale, reach: _all)],
    known: {'cast_cnt'},
    gaps: {DpsGap.laterUses},
  ),
  // The DEF it lowers is his own.
  'skchr_f12yin_2': _R(reach: _blocked, known: {'def'}),
  'skchr_f12yin_3': _R(
    hits: _N(2),
    leaves: {'attack@max_target'},
  ),
  'skchr_jaksel_2': _R(
    stopsAttacking: true,
    leaves: {'attack@atk_scale', 'base_attack_time'},
    known: {'jaksel_skill_2[evade].prob'},
    gaps: {DpsGap.whenHit},
  ),
  // 0.78 s shortened by 0.6 would be 0.18 s, shorter than any attack: read
  // as 60% less. Our own reading, so the row says that something is open.
  'skchr_brownb_2': _R(
    intervalFactor: DpsScaled(_K('base_attack_time'), plus: 1),
    gaps: {DpsGap.other},
  ),
  // "The next hit +140% ATK and ignores 60% of the DEF."
  'skchr_tiger_1': _R(
    form: DpsForm.instant,
    leaves: {'atk'},
    bursts: [_H(scale: DpsScaled(_K('atk'), plus: 1))],
  ),
  'skchr_tiger_2': _artsAttacks,
  'skchr_chen3_1': _twice,
  'skchr_chen3_2': _R(
    stopsAttacking: true,
    bursts: [_H(scale: _scale, hits: _N(10))],
    leaves: {'chen3_s2[respawn_buff].atk', 'chen3_s2[respawn_buff].prob'},
    gaps: {DpsGap.condition},
  ),
  'skchr_chen3_3': _R(
    hits: _N(3),
    bursts: [_H(scale: _K('projectile_min_atk_scale'), reach: _all)],
  ),
  'skchr_siege2_1': _R(
    damage: _true,
    bursts: [_H(scale: _scale, reach: _all)],
  ),
  'skchr_siege2_2': _R(known: {'buff_stack_cnt'}),
  'skchr_siege2_3': _R(damage: _true),
  'skchr_vvana_1': _twice,
  'skchr_vvana_2': _R(
    attacks: [
      _H(
        scale: DpsFormula(
          [
            'attack@prob_once',
            'attack@prob_twice',
            'attack@atk_scale_twice',
          ],
          _vvana2,
        ),
        reach: _blocked,
      ),
    ],
    known: {'attack@steal_atk_speed', 'attack@steal_atk_speed_max'},
    gaps: {DpsGap.buildUp},
  ),
  'skchr_vvana_3': _R(
    hits: _N(2),
    known: {'enhance_duration', 'duration_plus'},
    gaps: {DpsGap.laterUses},
  ),
  'skchr_astesi_2': _blockedReach,
  // "When attacking only one enemy, deals 160% ATK."
  'skchr_surtr_2': _R(
    attacks: [
      _H(
        scale: _K('attack@surtr_s_2[critical].atk_scale'),
        reach: DpsReach.alone,
      ),
      _H(reach: DpsReach.group(_K('attack@max_target'))),
    ],
  ),
  'skchr_surtr_3': _R(known: {'interval'}),
  'skchr_frncat_1': _R(
    form: DpsForm.instant,
    leaves: {'atk'},
    bursts: [_H(scale: DpsScaled(_K('atk'), plus: 1))],
    known: {'frncat_s_1[debuff].atk', 'frncat_s_1[debuff].duration'},
  ),
  'skchr_spikes_1': _twice,
  'skchr_spikes_2': _R(damage: _arts, bestTrait: true),
  'skchr_leto_2': _bestTrait,
  'skchr_ayer_1': _artsAttacks,
  'skchr_ayer_2': _R(
    damage: _arts,
    leaves: {'atk_scale'},
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_midn_1': _artsAttacks,
  'skchr_whitew_1': _dodges,
  'skchr_whitew_2': _R(
    damage: _arts,
    reach: DpsReach.count(_N(2)),
    bestTrait: true,
  ),
  // The DEF it lowers is his own.
  'skchr_svrash_3': _R(bestTrait: true, known: {'def'}),
  'skchr_thorns_2': _R(
    stopsAttacking: true,
    leaves: {'max_target'},
    known: {'cooldown'},
    gaps: {DpsGap.whenHit},
  ),
  'skchr_thorns_3': _R(
    bestTrait: true,
    known: {
      'thorns_s_3[b].atk',
      'thorns_s_3[b].attack_speed',
      'thorns_s_3[b].duration',
    },
    gaps: {DpsGap.laterUses},
  ),
  'skchr_lolxh_1': _R(reach: _blocked, known: {'prob'}),
  'skchr_lolxh_2': _R(
    reach: DpsReach.count(_N(2)),
    bestTrait: true,
    leaves: {'attack@def_penetrate_fixed'},
    gaps: {DpsGap.condition},
  ),
  'skchr_frostl_2': _R(known: {'prob', 'debuff'}),
  'skchr_qiubai_1': _R(
    bursts: [_H(), _H(scale: _K('aoe_scale'), reach: _all, damage: _arts)],
  ),
  'skchr_qiubai_2': _R(
    bursts: [
      _H(scale: _K('sword_begin_atk_scale'), reach: _all, damage: _arts),
      _H(scale: _K('sword_end_atk_scale'), reach: _all),
    ],
    known: {'sword_end_duration'},
  ),
  // "Each attack grants +13 ASPD, up to 8 times": all of it is counted.
  'skchr_qiubai_3': _R(
    damage: _arts,
    reach: DpsReach.count(_N(3)),
    bestTrait: true,
    speed: DpsFormula(['attack_speed', 'max_stack_cnt'], _product),
    gaps: {DpsGap.buildUp},
  ),
  'skchr_oblvns_1': _R(
    damage: _arts,
    bursts: [
      _H(
        scale: DpsFormula(
          [
            'atk_scale',
            'atk_scale_2',
            'atk_scale_3',
            'atk_scale_4',
            'atk_scale_5',
            'atk_scale_6',
            'atk_scale_7',
            'atk_scale_8',
          ],
          _sum,
        ),
      ),
    ],
    known: {'angle'},
  ),
  'skchr_oblvns_2': _R(
    atk: _K('attack@atk'),
    leaves: {'attack@attack_speed'},
    known: {'attack@passby_delay'},
    gaps: {DpsGap.modes},
  ),
  'skchr_oblvns_3': _R(
    attacks: [
      _H(scale: _attackScale, hits: _N(2)),
      _H(scale: _attackScale, hits: _N(2), damage: _arts),
    ],
    leaves: {'attack@atk_scale'},
    known: {'attack@attack_speed'},
  ),
  'skchr_cutter_1': _R(
    bursts: [_H(scale: _scale, hits: _K('times'))],
  ),
  'skchr_cutter_2': _R(
    bursts: [_H(scale: _scale, reach: DpsReach.count(_K('max_target')))],
    known: {'cutter_s_2[drone].atk_scale'},
    gaps: {DpsGap.condition},
  ),
  'skchr_bibeak_1': _R(
    bursts: [
      _H(scale: _scale),
      _H(
        scale: _K('ranged@atk_scale'),
        reach: DpsReach.others(_N(1)),
        damage: _arts,
      ),
    ],
  ),
  'skchr_bibeak_2': _artsAttacks,
  'skchr_chen_2': _R(
    bursts: [
      _H(scale: _scale, reach: DpsReach.count(_K('max_target'))),
      _H(
        scale: _scale,
        reach: DpsReach.count(_K('max_target')),
        damage: _arts,
      ),
    ],
  ),
  'skchr_irene_1': _twice,
  'skchr_irene_2': _R(known: {'value'}),
  'skchr_irene_3': _R(
    bursts: [
      _H(scale: _scale, reach: _all),
      _H(scale: _K('multi_atk_scale'), hits: _K('multi_times'), reach: _all),
    ],
    known: {'multi_hit_interval'},
  ),
  'skchr_tachak_1': _R(
    leaves: {'def_penetrate_fixed'},
    known: {'interval'},
    bursts: [
      _H(scale: _scale, hits: _N(6), reach: _all, damage: _arts),
    ],
  ),
  // "Every attack has a 15% chance to increase ATK to 200%": the mean.
  'skchr_tachak_2': _R(
    scale: DpsFormula(['prob', 'atk_scale'], _expected),
  ),
  'skchr_blkkgt_1': _R(
    bursts: [
      _H(
        scale: _K('atk_scale_s1'),
        hits: _N(2),
        reach: DpsReach.count(_K('max_target')),
      ),
    ],
  ),
  'skchr_blkkgt_2': _R(
    bursts: [
      _H(
        scale: _K('dot_scale'),
        hits: _K('blkkgt_s_2[not_blocked].trig_cnt'),
        reach: DpsReach.count(_K('max_target')),
      ),
    ],
    known: {'blkkgt_s_2[blocked].trig_cnt', 'prob'},
    gaps: {DpsGap.condition, DpsGap.talent},
  ),
  'skchr_blkkgt_3': _R(
    form: DpsForm.instant,
    bursts: [
      _H(
        scale: _K('d_atk_scale'),
        hits: _N(10),
        reach: DpsReach.count(_K('max_target')),
      ),
      _H(
        scale: _K('e_atk_scale_end'),
        reach: DpsReach.count(_K('max_target')),
      ),
    ],
    known: {
      'prob',
      'd_hit_interval',
      'p_force',
      'p_hit_interval',
      'e_force',
    },
    gaps: {DpsGap.talent},
  ),
  'skchr_helage_1': _twice,
  'skchr_helage_2': _R(hits: _N(2), known: {'prob'}),
  // "After deployment ... for 16 seconds".
  'skchr_utage_1': _stops,
  'skchr_utage_2': _R(damage: _arts, form: DpsForm.timed, seconds: _N(16)),
  'skchr_akafyu_1': _twice,
  'skchr_zuole_1': _R(
    known: {'hp_ratio_double', 'hp_ratio_tripple'},
    gaps: {DpsGap.condition},
  ),
  'skchr_zuole_2': _R(
    reach: _blocked,
    known: {'scale', 'max_scale', 'shield_decrease'},
  ),
  // Seven slashes to three enemies, the last with doubled damage.
  'skchr_zuole_3': _R(
    bursts: [
      _H(
        scale: _scale,
        hits: DpsScaled(_K('times'), plus: 1),
        reach: DpsReach.count(_N(3)),
      ),
    ],
    known: {
      'last_atk_bonus',
      'shield_scale',
      'shield_duration',
      'max_scale',
    },
  ),
  'skchr_noirc2_1': _R(
    stopsAttacking: true,
    bursts: [_H(scale: _K('multi_atk_scale'), hits: _K('multi_times'))],
    known: {
      'multi_hit_interval',
      'nadao_duration',
      'nadaodonghua_duration',
    },
    gaps: {DpsGap.whenHit},
  ),
  'skchr_noirc2_2': _R(
    stopsAttacking: true,
    bursts: [_H(scale: _K('multi_atk_scale'), hits: _K('multi_times'))],
    known: {'cnt'},
  ),
  'skchr_laios_1': _R(
    form: DpsForm.lasting,
    atk: _K('peak_performance.atk'),
    known: {'peak_performance.hp_ratio'},
    gaps: {DpsGap.condition},
  ),
  'skchr_laios_2': _R(
    stopsAttacking: true,
    bursts: [_H(scale: _scale, reach: _blocked)],
  ),
  'skchr_lessng_2': _twice,
  'skchr_lessng_3': _R(
    scale: _K('lessng_s3[atk_scale].atk_scale'),
    known: {'magical_value'},
    gaps: {DpsGap.condition},
  ),
  // "For 30 seconds after deployment."
  'skchr_skadi_2': _R(form: DpsForm.timed, seconds: _N(30)),
  'skchr_morgan_2': _R(known: {'morgan_s_2.hp_ratio', 'shield_duration'}),
  // "Has a 5% chance to instead become 800%": the mean.
  'skchr_peacok_1': _R(
    bursts: [
      _H(
        scale: DpsFormula(
          [
            'atk_scale',
            'peacok_s_1[crit].prob',
            'peacok_s_1[crit].atk_scale',
          ],
          _peacok1,
        ),
      ),
    ],
    known: {'atk_scale_fake'},
  ),
  'skchr_peacok_2': _R(
    damage: _arts,
    form: DpsForm.instant,
    bursts: [_H(scale: _K('success.atk_scale'), reach: _all)],
    known: {'success.silence', 'failure.stun'},
    leaves: {'prob'},
    gaps: {DpsGap.chance},
  ),
  'skchr_nearl2_2': _R(
    known: {
      'times',
      'nearl2_s_2[withdraw][combo].respawn_time',
      'value',
    },
  ),
  // The true damage counts for enemies blocked by her or the Blazing Sun.
  'skchr_nearl2_3': _R(
    damage: _true,
    bursts: [_H(scale: _K('value'), reach: _all)],
    known: {'value2'},
    gaps: {DpsGap.condition},
  ),
  'skchr_hodrer_3': _R(
    leaves: {'attack@damage'},
    known: {'attack@buff_prob', 'attack@value'},
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_ulpia_3': _burstAllWhileRunning,
  'skchr_chimes_2': _R(
    stopsAttacking: true,
    bursts: [_H(scale: _attackScale, reach: _all)],
    known: {'maxcnt'},
  ),
  'skchr_quartz_2': _R(
    scale: _K('attack@s2_atk_scale'),
    known: {
      'damage_scale',
      'attack@s2_buff_prob',
      'attack@s2_stun',
      'fake_damage',
    },
  ),
  'skchr_mlynar_2': _twice,
  // "Trait effect increased by 2x": the ATK bonus of the trait counts
  // twice, before any enemy is defeated.
  'skchr_mlynar_3': _R(
    traitFactor: _K('trait_up'),
    leaves: {'atk_scale'},
    known: {'per_kill_reduce'},
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_leizi2_1': _R(
    form: DpsForm.instant,
    bursts: [_H(scale: _K('attack@atk_scale_s1'), reach: _all)],
  ),
  'skchr_leizi2_2': _R(
    scale: _K('attack@atk_scale_s2'),
    reach: DpsReach.count(_K('attack@max_target_s2')),
    leaves: {'thunder_atk', 'thunder_max_stack_cnt'},
    gaps: {DpsGap.buildUp},
  ),
  'skchr_leizi2_3': _R(
    scale: _K('attack@atk_scale_s3'),
    reach: _all,
    leaves: {'attack@atk_scale_current', 'prob'},
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_takila_2': _R(
    reach: DpsReach.count(_N(2)),
    known: {
      'enhance_duration',
      'attack@plus_max_target',
      'attack@plus_atk_scale',
      'duration_plus',
    },
    gaps: {DpsGap.condition},
  ),
  'skchr_headb2_2': _R(
    known: {
      'headb2_s_2[second].atk',
      'headb2_s_2[second].def',
      'sp_per_highland',
    },
    gaps: {DpsGap.laterUses},
  ),
  'skchr_headb2_3': _R(
    form: DpsForm.instant,
    bursts: [
      _H(
        scale: DpsFormula(['atk_scale', 'atk_base', 'atk_step'], _headb2),
        hits: _N(5),
        reach: _all,
      ),
    ],
    known: {'splash_atk_scale_bonus', 'unmovable'},
    gaps: {DpsGap.talent},
  ),
  'skchr_amoris_1': _R(
    attacks: [
      _H(scale: _K('attack@atk_scale_heavy'), reach: _one),
      _H(
        scale: DpsScaled(_K('attack@atk_scale_heavy'), factor: 0.5),
        reach: DpsReach.others(),
      ),
      _H(scale: _K('attack@atk_scale_light'), hits: _N(2), reach: _one),
      _H(
        scale: DpsScaled(_K('attack@atk_scale_light'), factor: 0.5),
        hits: _N(2),
        reach: DpsReach.others(),
      ),
    ],
  ),
  'skchr_amoris_2': _R(
    attacks: [
      _H(scale: _K('attack@atk_scale_heavy'), hits: _N(2), reach: _one),
      _H(
        scale: DpsScaled(_K('attack@atk_scale_heavy'), factor: 0.5),
        hits: _N(2),
        reach: DpsReach.others(),
      ),
      _H(scale: _K('attack@atk_scale_light'), hits: _N(6), reach: _one),
      _H(
        scale: DpsScaled(_K('attack@atk_scale_light'), factor: 0.5),
        hits: _N(6),
        reach: DpsReach.others(),
      ),
    ],
  ),
  'skchr_pepe_2': _R(
    known: {'attack_speed_extra', 'max_stack_cnt'},
    gaps: {DpsGap.laterUses},
  ),
  // "+25% ATK after every attack, up to 4 times": all of it is counted.
  'skchr_pepe_3': _R(
    atk: DpsFormula(
      ['atk', 'attack@atk', 'attack@max_stack_cnt'],
      _growing,
    ),
    known: {'attack@stun_main'},
    gaps: {DpsGap.buildUp},
  ),
  'skchr_odda_2': _R(known: {'attack@value', 'attack@levitate_duration'}),
  'skchr_clemnt_2': _R(
    scale: _K('attack@aoe_atk_scale'),
    known: {
      'attack@max_passenger_mass',
      'attack@max_passenger_cnt',
      'attack@water_element',
    },
    leaves: {'attack@physical_atk_scale'},
    gaps: {DpsGap.extraDamage, DpsGap.elemental},
  ),
  // Its ammunition is spent by the bursts of an injury, not by attacks.
  'skchr_clemnt_3': _R(
    form: DpsForm.lasting,
    leaves: {
      'trigger_time',
      's3_atk_scale',
      'audio_trigger_cnt',
    },
    known: {'ep_break_duration', 'attack@ep_break_duration'},
    gaps: {DpsGap.extraDamage, DpsGap.elemental},
  ),
  'skchr_graceb_1': _twice,
  'skchr_graceb_2': _R(
    bursts: [
      _H(
        scale: _scale,
        hits: _N(3),
        reach: DpsReach.count(_K('max_target')),
      ),
    ],
    gaps: {DpsGap.elemental},
  ),
  'skchr_oxi_1': _artsBurstAll,
  'skchr_oxi_2': _R(
    form: DpsForm.instant,
    bursts: [],
    leaves: {'atk'},
    known: {
      'skill_duration',
      'damage_remaining_scale',
      'shelter_hold_duration',
      'heal_ratio',
      'max_stack_cnt',
      'stack_duration',
      'retaliate_atk_scale',
      'attack@buffed_attack_atk_scale',
    },
    gaps: {DpsGap.whenHit},
  ),
  'skchr_oxi_3': _R(
    stopsAttacking: true,
    damage: _arts,
    pulses: [
      _P(
        _H(scale: _K('heatwave_atk_scale'), reach: _all),
        every: _K('normal_interval'),
      ),
    ],
    known: {
      'overload_interval',
      'wave_speed',
      'normal_half_width',
      'overload_half_width',
      'random_birth_delay',
      'wave_exit_distance',
      'same_wave_repeat_damage_scale',
    },
    gaps: {DpsGap.elemental, DpsGap.condition},
  ),
  'skchr_catap2_1': _R(
    attacks: [
      _H(hits: _N(7.5), reach: _blocked),
      _H(
        scale: _K('attack@atk_magic'),
        hits: _N(7.5),
        reach: _blocked,
        damage: _arts,
      ),
    ],
    known: {'atk_magic'},
  ),
  'skchr_catap2_2': _R(
    known: {'attack@atk', 'retrigger_cost'},
    leaves: {'attack@extra_physic_atk_scale', 'attack@extra_magic_atk_scale'},
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_hadiya_1': _R(
    known: {'extra.atk', 'retrigger_cost'},
    gaps: {DpsGap.condition},
  ),
  'skchr_hadiya_2': _R(known: {'extra.duration', 'retrigger_cost'}),
  'skchr_bryota_2': _R(rest: _N(5)),
  'skchr_rdoc_1': _R(known: {'skill_max_trigger_time'}),
  'skchr_rdoc_2': _noDamageWithLimit,

  // ---- Snipers
  'skchr_kroos2_1': _twice,
  'skchr_kroos2_2': _R(
    hits: _N(2),
    known: {'attack@max_stack_count'},
    gaps: {DpsGap.buildUp},
  ),
  'skchr_swllow_1': _R(hits: _N(2), known: {'cnt'}),
  'skchr_swllow_2': _thrice,
  'skchr_shotst_2': _R(
    bursts: [_H(scale: _scale, reach: DpsReach.count(_N(5)))],
  ),
  'skchr_bluep_1': _R(
    bursts: [_H(scale: _scale, reach: DpsReach.count(_N(2)))],
  ),
  'skchr_bluep_2': _R(
    attacks: [
      _H(hits: _K('attack@times')),
      _H(reach: DpsReach.others(_N(2))),
    ],
  ),
  'skchr_archet_1': _R(
    bursts: [
      _H(scale: _scale),
      _H(
        scale: _K('atk_scale_2'),
        reach: DpsReach.others(_K('show_max_target')),
      ),
    ],
    known: {'max_target'},
  ),
  // "Can repeatedly ricochet to enemies not targeted yet."
  'skchr_archet_2': _R(
    bursts: [_H(scale: _scale, hits: _K('times'))],
  ),
  // "31 rounds", a number only the text has.
  'skchr_ash_2': _R(
    shots: _N(31),
    known: {'ash_s_2[atk_scale].atk_scale'},
    gaps: {DpsGap.condition},
  ),
  'skchr_ash_3': _R(
    bursts: [
      _H(scale: _scale),
      _H(scale: _K('not_hitwall_scale'), reach: _all),
    ],
    known: {'hitwall_scale'},
    gaps: {DpsGap.condition},
  ),
  'skchr_jesica_2': _dodges,
  'skchr_platnm_2': _R(form: DpsForm.lasting),
  'skchr_acdrop_2': _twice,
  'skchr_bgsnow_1': _R(
    scale: DpsFormula(['prob', 'atk_scale'], _expected),
    form: DpsForm.lasting,
  ),
  'skchr_bgsnow_2': _thrice,
  'skchr_bgsnow_3': _R(
    scale: _scale,
    known: {'bgsnow_s_3[atk_up].atk_scale'},
    gaps: {DpsGap.condition},
  ),
  'skchr_melnte_2': _R(
    bursts: [_H(scale: _scale, reach: _all)],
    known: {'scale'},
    gaps: {DpsGap.condition},
  ),
  'skchr_orchd2_1': _R(
    bursts: [_H(scale: _K('atk_scale_1'), hits: _N(4))],
    known: {'atk_scale_2', 'stun_prob'},
    gaps: {DpsGap.condition},
  ),
  // Three volleys of 3, 4 and 5 arrows, then the landing.
  'skchr_orchd2_2': _R(
    stopsAttacking: true,
    bursts: [
      _H(scale: _K('attack@atk_scale_loop'), hits: _N(12), reach: _all),
      _H(scale: _K('attack@atk_scale_end'), reach: _all),
    ],
    known: {
      'attack@fly_height',
      'attack@fly_duration',
      'attack@fly_end_duration',
    },
  ),
  'skchr_orchd2_3': _R(
    bursts: [
      _H(scale: _scale, reach: _all),
      _H(scale: _K('atk_scale_magic'), reach: _all, damage: _arts),
    ],
    known: {
      'wait_duration',
      'dist_interval',
      'max_dist',
      'knockback_duration',
    },
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_lemuen_1': _R(reach: DpsReach.count(_N(2))),
  'skchr_lemuen_2': _R(
    scale: _K('attack@main_atk_scale'),
    known: {
      'attack@aim_duration',
      'attack@trig_cnt',
      'attack@interval',
      'attack@ex_atk_scale',
      'attack@fin_atk_scale',
    },
    gaps: {DpsGap.condition},
  ),
  // One bullet every 0.5 s, then a bombardment for each.
  'skchr_lemuen_3': _R(
    form: DpsForm.timed,
    seconds: DpsFormula(
      ['attack@trigger_time', 'attack@aim_interval'],
      _product,
    ),
    stopsAttacking: true,
    bursts: [
      _H(
        scale: _K('attack@proj_atk_scale_2'),
        hits: _K('attack@trigger_time'),
        reach: _all,
      ),
    ],
    known: {
      'attack@emit_offset',
      'attack@proj_atk_scale_1',
      'attack@dist_1',
      'attack@dist_2',
      'attack@limited_hit_time',
    },
    gaps: {DpsGap.condition},
  ),
  // The higher damage is for enemies outside the normal range only.
  'skchr_fartth_3': _R(
    leaves: {'damage_scale'},
    gaps: {DpsGap.condition},
  ),
  'skchr_lunacu_2': _R(
    known: {
      'lunacu_s_2[cam].cam_duration',
      'lunacu_s_2[start_cam].start_cam_duration',
    },
  ),
  'skchr_cuttle_2': _R(known: {'attack@duration'}),
  'skchr_milu_2': _R(
    bursts: [_H(scale: _scale, reach: _all)],
    known: {'max_cnt'},
    gaps: {DpsGap.condition},
  ),
  'skchr_cqbw_1': _burstAll,
  'skchr_cqbw_2': _burstAll,
  'skchr_cqbw_3': _R(
    bursts: [_H(scale: _scale, reach: _all)],
    known: {'max_target'},
  ),
  'skchr_meteo_2': _burstAll,
  'skchr_catap_1': _R(known: {'attack@range_scale'}),
  'skchr_yuki_2': _R(
    damage: _arts,
    known: {'attack@duration'},
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_sesa_2': _R(
    known: {'attack@attack_speed', 'attack@duration'},
  ),
  'skchr_bdhkgt_2': _R(
    stopsAttacking: true,
    pulses: [_P(_H(scale: _scale, reach: _all), every: _K('interval'))],
    known: {'slow_down_duration'},
  ),
  'skchr_phenxi_2': _R(
    bursts: [_H(scale: _scale, reach: _all)],
    known: {'atk_scale_2', 'dist'},
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_phenxi_3': _R(
    form: DpsForm.lasting,
    scale: _K('attack@atk_scale_2'),
    leaves: {'attack@atk_scale'},
    known: {'attack@dist'},
    gaps: {DpsGap.condition},
  ),
  // "Attacks apply the trait to all enemies within range."
  'skchr_excu_1': _bestTrait,
  'skchr_excu_2': _twice,
  'skchr_chen2_1': _bestTrait,
  // "Each attack consumes 2 ammo."
  'skchr_chen2_3': _R(
    hits: _N(2),
    bestTrait: true,
    shots: DpsScaled(_K('attack@trigger_time'), factor: 0.5),
    gaps: {DpsGap.weakens},
  ),
  'skchr_chen2_2': _R(
    known: {'attack@another_trigger_time'},
    gaps: {DpsGap.condition, DpsGap.weakens},
  ),
  'skchr_pinecn_2': _R(
    atk: _K('pinecn_s_2[a].atk'),
    known: {'pinecn_s_2[b].atk', 'pinecn_s_2[c].atk', 'pinecn_s_2[d].atk'},
    gaps: {DpsGap.laterUses},
  ),
  // "ATK +25% after every attack, up to 4 times": all of it is counted.
  'skchr_kichi_1': _R(
    atk: DpsFormula(['atk', 'max_stack_cnt'], _product),
    gaps: {DpsGap.buildUp},
  ),
  'skchr_kichi_2': _R(known: {'attack@unmoveable'}),
  'skchr_ju_1': _R(
    form: DpsForm.instant,
    bursts: [_H(scale: _K('atk_scale_s1'))],
    gaps: {DpsGap.condition},
  ),
  'skchr_ju_2': _R(
    reach: DpsReach.count(_K('attack@max_target_s2')),
    leaves: {'atk_scale_s2_extra'},
    gaps: {DpsGap.condition},
  ),
  // "If only one enemy is hit, deals 225% ATK."
  'skchr_totter_2': _R(
    attacks: [
      _H(scale: _K('attack@s2c.atk_scale'), reach: DpsReach.alone),
      _H(reach: DpsReach.group(_K('attack@s2n.max_target'))),
    ],
  ),
  // Two arrows; they go to different targets when there are two.
  'skchr_typhon_2': _R(
    hits: _N(2),
    known: {'attack@prob', 'first_duration'},
    gaps: {DpsGap.laterUses},
  ),
  'skchr_typhon_3': _R(
    scale: _K('attack@s3_atk_scale'),
    hits: _K('attack@s3_max_hit_num'),
    shots: _K('attack@s3_trigger_time'),
    known: {'attack@s3_stun'},
  ),
  'skchr_toddi_1': _R(gaps: {DpsGap.weakens}),
  'skchr_toddi_2': _R(
    attacks: [
      _H(scale: _attackScale),
      _H(scale: _K('attack@splash_atk_scale'), reach: _all),
    ],
    leaves: {'attack@atk_scale'},
    known: {'attack@splash_projectile_delay_time'},
  ),
  'skchr_poca_3': _R(
    stopsAttacking: true,
    pulses: [
      _P(
        _H(reach: DpsReach.count(_K('max_target'))),
        every: _K('hit_interval'),
      ),
    ],
    known: {'hit_duration'},
  ),
  'skchr_wisdel_1': _R(
    form: DpsForm.instant,
    // The trait's aftershock and two more, all at the skill's value.
    bursts: [
      _H(reach: _all),
      _H(scale: _K('append_atk_scale'), hits: _N(3), reach: _all),
    ],
    known: {'stun_duration'},
  ),
  'skchr_wisdel_2': _R(
    leaves: {'attack@atk_scale_ol'},
    gaps: {DpsGap.condition},
  ),
  'skchr_wisdel_3': _R(
    scale: _K('attack@atk_scale_3'),
    known: {'max_cnt', 'attack@prob', 'sp'},
    gaps: {DpsGap.summons, DpsGap.talent},
  ),
  'skchr_rosmon_1': _R(
    form: DpsForm.instant,
    bursts: [
      _H(reach: _all),
      _H(scale: _K('append_atk_scale'), reach: _all),
      _H(scale: _K('extra_atk_scale'), reach: _all, damage: _arts),
    ],
  ),
  // The trait's aftershock (half the ATK) and two more.
  'skchr_rosmon_2': _R(
    attacks: [
      _H(reach: _all),
      _H(
        scale: _N(0.5),
        hits: DpsScaled(_K('add_times'), plus: 1),
        reach: _all,
      ),
    ],
    known: {'attack@prob'},
  ),
  'skchr_rosmon_3': _R(
    known: {'attack@append_atk_scale'},
    // The equipment lowers DEF by 160, which only the text says.
    gaps: {DpsGap.summons, DpsGap.weakens},
  ),
  'skchr_greyy2_2': _R(
    // "A lightning ball that lasts for 12 seconds."
    bursts: [
      _H(
        scale: _scale,
        hits: DpsOver(_N(12), _K('interval')),
        reach: _all,
        damage: _arts,
      ),
    ],
    known: {'prob'},
  ),
  // The boomerang goes on to other enemies.
  'skchr_brigid_1': _R(
    bursts: [_H(scale: _scale, reach: DpsReach.count(_K('times')))],
  ),
  'skchr_brigid_2': _R(
    attacks: [_H(), _H(scale: _K('attack@cut_scale'), hits: _N(4))],
    known: {'attack@interval', 'attack@cut_duration'},
  ),
  'skchr_narant_1': _R(
    hits: _N(1),
    reach: DpsReach.count(_K('attack@times')),
    gaps: {DpsGap.modes},
  ),
  'skchr_narant_2': _R(
    attacks: [
      _H(scale: _attackScale),
      _H(scale: _K('attack@atk_scale_comeback')),
    ],
    leaves: {'attack@atk_scale'},
    known: {'attack@move_ahead_time'},
  ),
  'skchr_narant_3': _R(
    hits: _K('cnt'),
    leaves: {'atk_scale_aoe', 'attack@aoe.max_target'},
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_caper_2': _R(hits: _N(2), known: {'cnt'}),
  'skchr_ray_1': _R(known: {'cnt'}),
  // "Stops attacking until fully loaded": how long that takes depends on
  // the ammunition left.
  'skchr_ray_3': _R(
    known: {'reload_interval', 'attack@unmove_duration', 'sp'},
    gaps: {DpsGap.condition},
  ),
  'skchr_coldst_2': _R(known: {'reload_interval'}),
  'skchr_snhunt_2': _R(
    bursts: [_H(scale: _K('atk_scale_1'), hits: _N(2))],
    known: {'atk_scale_2'},
    gaps: {DpsGap.condition},
  ),
  'skchr_hdbell_1': _burstAll,
  // The damage grows along the way; the highest is counted.
  'skchr_hdbell_2': _R(
    scale: _K('attack@max_atk_scale'),
    reach: _all,
    known: {'attack@delta_atk_scale'},
    gaps: {DpsGap.condition},
  ),
  'skchr_aglna2_2': _R(
    damage: _arts,
    known: {
      'chant_duration',
      'buff_duration_ground_bound',
      'buff_duration_levitate',
    },
  ),
  'skchr_aglna2_3': _R(
    reach: DpsReach.count(_K('attack@max_walk_target')),
    leaves: {'attack@max_target'},
    known: {
      'aglna2_s_3[unblocked].attack_speed',
      'aglna2_s_3[blocked].attack_speed',
      'attack@attack_range_id',
    },
    gaps: {DpsGap.condition},
  ),
  'skchr_ctrail_1': _dodges,
  'skchr_ctrail_2': _R(
    reach: DpsReach.count(_K('attack@max_walk_target')),
    leaves: {'attack@max_target'},
    gaps: {DpsGap.condition},
  ),
  'skchr_tippi_2': _thrice,

  // ---- Casters
  'skchr_amiya_2': _R(rest: _N(10)),
  // "After the skill ends, Amiya will be retreated."
  'skchr_amiya_3': _R(damage: _true, once: true),
  'skchr_absin_1': _R(form: DpsForm.lasting),
  'skchr_absin_2': _R(gaps: {DpsGap.condition}),
  'skchr_cerber_1': _R(known: {'cnt'}),
  'skchr_cerber_2': _R(intervalFactor: _K('base_attack_time')),
  'skchr_cerber_3': _R(damage: _phys),
  // The second attack target is an ally to heal.
  'skchr_nightm_1': _R(leaves: {'attack@max_target'}),
  'skchr_nightm_2': _R(
    form: DpsForm.instant,
    bursts: [],
    known: {'max_target', 'interval', 'value'},
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_tomimi_2': _R(
    leaves: {'attack@tomimi_s_2.atk_scale', 'attack@tomimi_s_2.prob'},
    known: {'attack@tomimi_s_2.stun'},
    gaps: {DpsGap.chance},
  ),
  // "Deals 370%; half damage to enemies around the target": the target
  // takes both halves.
  'skchr_amgoat_2': _R(
    bursts: [
      _H(scale: _scale),
      _H(scale: _K('atk_scale_2'), reach: _all),
    ],
    known: {'fk'},
  ),
  'skchr_amgoat_1': _R(
    speed: _K('amgoat_s_1[a].attack_speed'),
    known: {'amgoat_s_1[b].attack_speed', 'amgoat_s_1[b].atk'},
    gaps: {DpsGap.laterUses},
  ),
  'skchr_heyak_1': _R(
    bursts: [_H(scale: _scale, reach: DpsReach.count(_N(2)))],
    known: {'cnt'},
  ),
  'skchr_heyak_2': _R(hits: _N(9), known: {'attack@prob'}),
  'skchr_heyak_3': _R(
    scale: _K('attack@max_atk_scale'),
    known: {'attack@min_atk_scale'},
    gaps: {DpsGap.condition},
  ),
  'skchr_logos_1': _R(
    form: DpsForm.lasting,
    known: {'attack@kill_atk_scale', 'attack@kill_damage'},
    gaps: {DpsGap.condition},
  ),
  // 75% of the ATK every 0.5 s, three times as much after 5 s on the same
  // target: the full value is counted.
  'skchr_logos_2': _R(
    stopsAttacking: true,
    pulses: [
      _P(
        _H(
          scale: DpsFormula(
            [
              'attack@atk_scale_base',
              'attack@atk_scale_delta',
              'attack@max_stack_cnt',
            ],
            _growing,
          ),
        ),
        every: _K('attack@cooldown'),
      ),
    ],
    gaps: {DpsGap.buildUp},
  ),
  'skchr_logos_3': _R(known: {'projectile_move_scale'}),
  'skchr_qanik_1': _R(known: {'mode'}),
  'skchr_qanik_2': _R(
    stopsAttacking: true,
    pulses: [
      _P(
        _H(
          scale: _K('trigger_atk_scale'),
          reach: DpsReach.count(_K('max_target')),
        ),
        every: _K('interval'),
      ),
    ],
    bursts: [_H(scale: _K('critical_damage_scale'), reach: _all)],
    known: {'levitate_duration'},
  ),
  'skchr_mostma_2': _R(
    stopsAttacking: true,
    pulses: [_P(_H(scale: _scale, reach: _all))],
  ),
  'skchr_dusk_1': _R(known: {'cnt'}),
  // 130% only against enemies below half HP.
  'skchr_dusk_2': _R(
    leaves: {'damage_scale'},
    gaps: {DpsGap.condition},
  ),
  'skchr_dusk_3': _R(gaps: {DpsGap.summons}),
  'skchr_lava2_2': _R(
    stopsAttacking: true,
    pulses: [_P(_H(scale: _scale, reach: _all), every: _K('interval'))],
  ),
  'skchr_lionhd_2': _burstAll,
  'skchr_fmout_2': _R(rest: _N(10), known: {'time'}),
  'skchr_liesel_2': _R(
    bursts: [
      _H(scale: _scale, reach: _all),
      _H(
        scale: _K('liesel_s_2[dot].atk_scale'),
        hits: _K('liesel_s_2[dot].duration'),
        reach: _all,
      ),
    ],
    known: {'max_target_cnt'},
  ),
  'skchr_marcil_1': _R(form: DpsForm.lasting, known: _marcilKeys),
  'skchr_marcil_2': _R(
    form: DpsForm.lasting,
    leaves: {'attack_speed'},
    known: _marcilKeys,
    gaps: {DpsGap.laterUses},
  ),
  'skchr_marcil_3': _R(
    form: DpsForm.instant,
    bursts: [_H(scale: _scale, reach: _all)],
    known: {
      ..._marcilKeys,
      'extra_chant_duration',
      'sp_cost_extra',
      'interval',
      'trig_cnt',
    },
    gaps: {DpsGap.condition},
  ),
  'skchr_serum_1': _R(rest: _N(10)),
  'skchr_aroma_1': _R(
    known: {'atk_scale_to_fly'},
    gaps: {DpsGap.condition},
  ),
  'skchr_aroma_2': _R(
    known: {'attack@atk_scale_when_fly_finish', 'attack@duration'},
    gaps: {DpsGap.condition},
  ),
  'skchr_akkord_2': _R(
    leaves: {'attack@aoe_atk_scale'},
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_aphris_2': _R(
    stopsAttacking: true,
    pulses: [_P(_H(scale: _scale, reach: _all), every: _K('interval'))],
  ),
  // "Stops attacking for 3 seconds", then fires its ammunition.
  'skchr_aphris_3': _R(
    pause: _K('charge_time'),
    leaves: {'attack@extra_atk_scale'},
    known: {
      'attack@max_times',
      'mode_default',
      'token_recharge_cnt',
      'mode_down',
      'attack@origin_sluggish',
      'attack@extra_sluggish',
    },
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_ifrit_2': _R(
    leaves: {'burn.atk_scale'},
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_ifrit_3': _R(
    stopsAttacking: true,
    pulses: [_P(_H(scale: _scale, reach: _all))],
  ),
  'skchr_delphn_1': _R(intervalFactor: _K('base_attack_time')),
  'skchr_delphn_2': _R(
    leaves: {'damage_addition', 'attack@damage_addition'},
    known: {'max_cnt', 'attack@max_cnt'},
    gaps: {DpsGap.extraDamage, DpsGap.condition},
  ),
  'skchr_hamoni_1': _R(intervalFactor: _K('base_attack_time')),
  'skchr_hamoni_2': _R(
    intervalFactor: _K('base_attack_time'),
    leaves: {'damage_value'},
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_iris_1': _R(intervalFactor: _K('base_attack_time')),
  'skchr_iris_2': _R(
    bursts: [_H(scale: _scale, reach: _all)],
    known: {'max_target'},
  ),
  'skchr_ebnhlz_1': _R(
    intervalFactor: _K('base_attack_time'),
    known: {'attack@cnt'},
  ),
  'skchr_ebnhlz_2': _R(
    bursts: [_H(scale: _scale, reach: _all)],
    gaps: {DpsGap.summons},
  ),
  'skchr_ebnhlz_3': _R(
    known: {'talent_scale_multiplier'},
    gaps: {DpsGap.talent},
  ),
  // The same text as the first skills of the other mystic casters, which
  // give the factor itself (0.2): here it is the change, -80%.
  'skchr_indigo_1': _R(
    intervalFactor: DpsScaled(_K('base_attack_time'), plus: 1),
  ),
  'skchr_indigo_2': _R(
    intervalFactor: _K('base_attack_time'),
    leaves: {'indigo_s_2[damage].atk_scale', 'indigo_s_2[damage].interval'},
    gaps: {DpsGap.condition},
  ),
  'skchr_leizi_2': _R(reach: DpsReach.count(_K('trait:targets'))),
  'skchr_halo_1': _R(
    bursts: [
      _H(
        scale: _scale,
        reach: DpsReach.chain(
          _K('chain.max_target'),
          starts: _K('max_target'),
        ),
      ),
    ],
  ),
  'skchr_halo_2': _R(
    reach: DpsReach.chain(
      _K('trait:targets'),
      starts: _K('attack@max_target'),
    ),
  ),
  'skchr_pudd_2': _R(reach: DpsReach.chain(_K('attack@max_target'))),
  'skchr_pasngr_1': _R(
    form: DpsForm.instant,
    bursts: [
      _H(
        scale: _K('pasngr_s_1.atk_scale'),
        reach: DpsReach.chain(_K('pasngr_s_1.max_target')),
      ),
    ],
    known: {'pasngr_s_1.sluggish'},
  ),
  'skchr_pasngr_2': _R(reach: DpsReach.chain(_K('attack@max_target'))),
  // A storm of 4 seconds that hits a random enemy every 0.5 s.
  'skchr_pasngr_3': _R(
    bursts: [
      _H(
        scale: _scale,
        hits: DpsOver(_N(4), _K('interval')),
        reach: _one,
      ),
    ],
    known: {'chain.max_target'},
  ),
  'skchr_gdglow_3': _R(stopsAttacking: true),
  'skchr_malist_2': _twice,
  'skchr_kjera_2': _R(known: {'attack@prob'}),
  'skchr_cammou_2': _R(known: {'attack@prob'}),
  // The overload (its second half) adds ATK and doubles the drones.
  'skchr_rockr_2': _R(
    leaves: {'atk', 'scale'},
    gaps: {DpsGap.condition},
  ),
  'skchr_tmslot_2': _R(
    leaves: {'atk', 'attack_speed'},
    gaps: {DpsGap.condition},
  ),
  // One more drone while the skill is equipped.
  'skchr_whitw2_1': _R(drones: _N(2), gaps: {DpsGap.modes}),
  'skchr_whitw2_2': _R(known: {'attack@prob'}),
  'skchr_whitw2_3': _R(
    leaves: {'attack@magic_atk_scale'},
    known: {
      'attack@times',
      'attack@projectile_move_speed',
      'attack@projectile_turn_speed',
    },
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_mint_2': _burstAllWhileRunning,
  'skchr_beewax_2': _burstAllWhileRunning,
  // "ATK gradually increases up to +280%": half of it on average.
  'skchr_billro_3': _R(
    atk: DpsScaled(_K('atk'), factor: 0.5),
    leaves: {'attack@damage_scale'},
    gaps: {DpsGap.buildUp, DpsGap.condition},
  ),
  // The ATK bonus is the charged effect.
  'skchr_billro_2': _R(
    leaves: {'atk'},
    known: {'attack@root'},
    gaps: {DpsGap.condition},
  ),
  'skchr_lin_1': _R(form: DpsForm.lasting, gaps: {DpsGap.modes}),
  'skchr_sbell2_1': _R(
    bursts: [_H(scale: _scale, reach: _all)],
    known: {'trig_cnt'},
  ),
  'skchr_sbell2_2': _R(
    form: DpsForm.lasting,
    scale: _K('attack@atk_scale_s2'),
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_sbell2_3': _R(
    scale: _K('attack@atk_scale_s3'),
    known: {'attract_time', 'interval'},
  ),
  'skchr_mantra_2': _R(
    attacks: [
      _H(scale: _attackScale),
      _H(
        scale: _K('attack@chain.atk_scale'),
        reach: DpsReach.others(_K('chain_times')),
      ),
    ],
    leaves: {'attack@atk_scale'},
    known: {'attack@times'},
  ),
  'skchr_mantra_3': _R(
    leaves: {'atk_scale'},
    known: {
      'max_target',
      'chain_times',
      'max_trigger_cnt',
      'interval_projectile_trigger',
      'per_active',
    },
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_christ_2': _R(
    stopsAttacking: true,
    pulses: [_P(_H(scale: _scale, reach: _all), every: _K('interval'))],
    known: {'atk'},
    leaves: {'atk_scale_ep'},
    gaps: {DpsGap.elemental},
  ),
  'skchr_blaze2_1': _R(
    bursts: [
      _H(
        scale: _scale,
        hits: DpsOver(_K('max_duration'), _K('interval')),
        reach: _all,
      ),
    ],
    gaps: {DpsGap.elemental},
  ),
  'skchr_blaze2_2': _R(
    leaves: {'atk_scale'},
    gaps: {DpsGap.extraDamage},
  ),
  // The 80% is elemental damage during a burst of burn.
  'skchr_blaze2_3': _R(
    reach: _all,
    scale: _N(1),
    leaves: {'attack@atk_scale'},
    known: {'lose_hp_scale', 'ammo_recover', 'skill_max_trigger_time'},
    gaps: {DpsGap.elemental},
  ),
  'skchr_warmy_2': _R(
    reach: DpsReach.count(_N(2)),
    known: {'enhanced_duration'},
    gaps: {DpsGap.condition},
  ),
  'skchr_kaitou_2': _R(reach: DpsReach.count(_N(2))),
  'skchr_nymph_2': _R(bursts: [_H(scale: _scale, reach: _all)]),
  'skchr_nymph_3': _R(
    known: {'attack@split_atk_scale', 'attack@magic_atk_scale'},
    gaps: {DpsGap.elemental},
  ),
  'skchr_morphs_1': _R(
    bursts: [_H(scale: _K('base_atk_scale'), reach: _all)],
    known: {'extra_atk_scale', 'max_stack_cnt'},
    gaps: {DpsGap.laterUses},
  ),
  'skchr_morphs_2': _R(
    known: {'attack@sleep_prob'},
    leaves: {'attack@wake_atk_scale', 'talent@skill_token_cnt_add'},
    gaps: {DpsGap.condition, DpsGap.summons},
  ),
  'skchr_morphs_3': _R(
    attacks: [
      _H(scale: _attackScale, reach: DpsReach.count(_K('attack@max_target'))),
      _H(scale: _K('attack@splash_atk_scale'), reach: DpsReach.others()),
    ],
    leaves: {
      'attack@atk_scale',
      'attack@max_target',
      'spawn_cnt_start',
      'talent@skill_token_cnt_add',
      'talent@skill_spawn_prob',
      'damage_morphs_resistance',
      'damage_ghost_scale',
    },
    gaps: {DpsGap.summons},
  ),
  'skchr_necras_1': _R(
    bursts: [],
    leaves: {'atk_scale'},
    gaps: {DpsGap.summons},
  ),
  'skchr_necras_2': _R(
    stopsAttacking: true,
    pulses: [
      _P(
        _H(scale: _scale, reach: DpsReach.count(_K('max_target'))),
        every: _K('interval'),
      ),
    ],
    known: {'additional_token_cnt', 'hit_duration'},
  ),
  'skchr_necras_3': _R(
    form: DpsForm.instant,
    bursts: [_H(scale: _attackScale, reach: _all)],
    leaves: {
      'attack@atk',
      'attack@max_stack_cnt',
      'attack@max_valid_stack_cnt',
      'attack@necras_s_3[attack_cnt].max_stack_cnt',
      'attack@max_hp',
    },
    gaps: {DpsGap.summons},
  ),
  'skchr_tecno_1': _R(gaps: {DpsGap.summons}),
  'skchr_tecno_2': _R(
    leaves: {'tecno_s_2[token][mode].attack_speed'},
    gaps: {DpsGap.summons},
  ),

  // ---- Medics that deal damage
  'skchr_renatu_2': _R(
    reach: DpsReach.count(_N(2)),
    known: {'trigger_limit', 'bind_duration'},
  ),
  'skchr_titi_1': _R(known: {'attack@prob'}),
  'skchr_titi_2': _R(stopsAttacking: true, leaves: {'talent_scale'}),
  'skchr_titi_3': _R(
    known: {'max_target'},
    leaves: {'min_atk_scale', 'max_atk_scale'},
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_vendla_2': _R(
    leaves: {'atk_scale'},
    gaps: {DpsGap.whenHit},
  ),
  // "Two allies get three fireballs; every 1.5 s they deal damage to one
  // enemy." One hit for each ally is counted; the text leaves open whether
  // every fireball has its own.
  'skchr_reed2_2': _R(
    pulses: [
      _P(
        _H(scale: _scale, hits: _K('max_target'), reach: _one),
        every: _K('cooldown'),
      ),
    ],
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_reed2_3': _R(
    atk: _K('reed2_skil_3[switch_mode].atk'),
    reach: DpsReach.count(_K('max_target')),
    leaves: {
      'talent@prob',
      'talent@s3_atk_scale',
      'talent@aoe_scale',
      'talent@range_radius',
      'talent@atk',
      'talent@damage_scale',
    },
    gaps: {DpsGap.talent, DpsGap.extraDamage},
  ),
  'skchr_hbisc2_2': _R(
    stopsAttacking: true,
    pulses: [
      _P(_H(scale: _scale, reach: DpsReach.count(_K('max_target')))),
    ],
    known: {'hit_duration'},
  ),

  // ---- Defenders
  'skchr_bubble_2': _whenHitOnly,
  'skchr_nian_1': _artsAttacks,
  'skchr_nian_2': _whenHitOnly,
  'skchr_nian_3': _R(
    atk: _K('nian_s_3[self].atk'),
    known: {
      'nian_s_3[self].block_cnt',
      'nian_s_3[ally].block_cnt',
      'nian_s_3[ally].def',
    },
  ),
  'skchr_hsguma_2': _R(
    form: DpsForm.lasting,
    leaves: {'atk_scale'},
    gaps: {DpsGap.whenHit},
  ),
  'skchr_hsguma_3': _R(reach: _all),
  'skchr_moeshd_2': _burstAll,
  'skchr_bison_2': _R(
    stopsAttacking: true,
    known: {
      'bison_s_2[self].def',
      'bison_s_2[ally].def',
      'bison_s_2[self].taunt_level',
    },
  ),
  'skchr_spot_1': _heals,
  'skchr_nearl_2': _heals,
  'skchr_shu_2': _R(stopsAttacking: true, known: {'extra_extend_scale'}),
  'skchr_shu_3': _R(
    known: {'e_atk', 'e_attack_speed', 'e_max_stack_cnt', 'max_distance'},
    gaps: {DpsGap.condition},
  ),
  'skchr_sunbr_2': _R(stopsAttacking: true, known: {'disarm'}),
  'skchr_hmau_2': _R(stopsAttacking: true, known: {'sp'}),
  'skchr_baslin_2': _R(stopsAttacking: true, known: {'attack@scale'}),
  'skchr_sensi_1': _R(
    stopsAttacking: true,
    leaves: {'atk', 'attack_speed'},
    known: {'up_duration'},
  ),
  'skchr_sensi_2': _R(
    stopsAttacking: true,
    known: {'tick_heal_scale', 'magic_sp'},
  ),
  'skchr_demkni_3': _R(
    known: {
      'demkni_s_3.move_speed',
      'demkni_s_3.damage_scale',
      'fake.b',
    },
    gaps: {DpsGap.weakens},
  ),
  'skchr_blemsh_3': _R(
    attacks: [
      _H(),
      _H(
        scale: _K('attack@blemsh_s_3_extra_dmg[magic].atk_scale'),
        damage: _arts,
      ),
    ],
  ),
  'skchr_branch_2': _blockedReach,
  'skchr_hpsts_2': _blockedReach,
  'skchr_judge_1': _R(
    form: DpsForm.instant,
    bursts: [_H(), _H(scale: _K('atk_scale_2'), damage: _arts)],
    known: {'judge_s_1_enhance_checker.atk_scale'},
    gaps: {DpsGap.condition},
  ),
  'skchr_judge_2': _R(
    stopsAttacking: true,
    damage: _arts,
    pulses: [_P(_H(scale: _scale, reach: _all))],
    known: {'shield_scale'},
  ),
  'skchr_luton_2': _R(
    stopsAttacking: true,
    damage: _arts,
    pulses: [
      _P(
        _H(scale: _K('magic_atk_scale'), reach: _all),
        every: _K('interval'),
      ),
    ],
    known: {'p_force', 'mode'},
  ),
  'skchr_mudrok_2': _R(
    bursts: [_H(scale: _scale, reach: _all)],
    known: {'buff_prob'},
  ),
  'skchr_snakek_2': _stops,
  'skchr_zebra_2': _stops,
  // "Stops attacking for 10 seconds" at the start of its 30.
  'skchr_mudrok_3': _R(
    pause: _N(10),
    reach: _blocked,
    known: {'awake'},
  ),
  'skchr_aprot2_1': _blockedReach,
  'skchr_durnar_2': _blockedReach,
  'skchr_asbest_1': _R(known: {'damage_scale', 'fake'}),
  'skchr_asbest_2': _R(reach: _all),
  'skchr_pianst_2': _R(
    leaves: {'atk', 'max_stack_cnt'},
    bursts: [_H(scale: _scale, reach: _all)],
    known: {
      'pianst_s_2_fxbound_1',
      'pianst_s_2_fxbound_2',
      'interval',
    },
    gaps: {DpsGap.whenHit},
  ),
  'skchr_hsgma2_1': _R(
    form: DpsForm.lasting,
    leaves: {'atk_scale'},
    gaps: {DpsGap.whenHit},
  ),
  'skchr_hsgma2_2': _R(
    form: DpsForm.lasting,
    hits: _N(3),
    reach: _blocked,
    leaves: {'shield_atk_scale'},
    known: {'interval', 'heal_ratio'},
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_hsgma2_3': _R(hits: _N(2), known: {'before_dead_duration'}),
  'skchr_zumama_3': _R(rest: _N(5)),
  // Stunned after the skill.
  'skchr_aurora_1': _R(rest: _K('stun')),
  // Nine rounds, a number only the text has; the 330% needs a frozen enemy.
  'skchr_aurora_2': _R(
    shots: _N(9),
    leaves: {'atk_scale'},
    gaps: {DpsGap.condition},
  ),
  'skchr_cement_1': _burstAll,
  'skchr_cement_2': _R(known: {'cnt', 'finish_effect'}),
  'skchr_horn_1': _R(known: {'cnt'}),
  'skchr_horn_2': _R(
    scale: _K('attack@s2.atk_scale'),
    shots: _K('attack@s2.trigger_time'),
    leaves: {'attack@s2.magic_atk_scale'},
    known: {'attack@s2.hp_ratio'},
    gaps: {DpsGap.condition},
  ),
  'skchr_horn_3': _R(
    leaves: {'horn_s_3[overload_start].atk'},
    known: {
      'horn_s_3[overload_start].interval',
      'horn_s_3[overload_start].hp_ratio',
      'horn_s_3[overload_start].damage_duration',
    },
    gaps: {DpsGap.condition},
  ),
  'skchr_firwhl_1': _R(
    bursts: [
      _H(scale: _scale),
      _H(
        scale: _K('burn.atk_scale'),
        hits: _K('burn_duration'),
        damage: _arts,
      ),
    ],
  ),
  'skchr_firwhl_2': _R(
    pulses: [
      _P(_H(scale: _K('burn.atk_scale'), reach: _all, damage: _arts)),
    ],
    known: {'attack@burn.atk_scale'},
  ),
  // The eight rounds are spent on its barrier, not on attacks.
  'skchr_mcnist_2': _R(
    form: DpsForm.lasting,
    leaves: {'trigger_time', 'atk_scale'},
    gaps: {DpsGap.whenHit},
  ),
  'skchr_mcnist_1': _R(reach: _all, known: {'attack@interval'}),
  'skchr_mcnist_3': _R(
    attacks: [_H(scale: _attackScale, reach: _all, damage: _arts)],
    leaves: {'attack@atk_scale'},
    bursts: [_H(scale: _scale, reach: _all)],
  ),
  'skchr_rmixer_1': _R(hits: _N(3), known: {'charge'}),
  'skchr_rmixer_2': _R(known: {'ammo_cost'}),
  'skchr_rmixer_3': _R(
    form: DpsForm.lasting,
    stopsAttacking: true,
    leaves: {'attack@max_target', 'base_attack_time'},
    known: {'ammo', 'attack@trigger_time'},
    gaps: {DpsGap.whenHit},
  ),
  'skchr_udflow_2': _R(known: {'mode'}),
  'skchr_blitz_2': _R(
    bursts: [_H(scale: _scale, reach: _blocked)],
    gaps: {DpsGap.talent},
    known: {'talent_scale'},
  ),
  'skchr_liskam_2': _R(
    damage: _arts,
    rest: _N(5),
    known: {'attack@buff_prob'},
  ),
  'skchr_jesca2_2': _dodges,
  'skchr_jesca2_3': _R(
    leaves: {'attack@extrabomb.atk_scale'},
    known: {
      'jesca2_s_3_token[def].def',
      'attack@extrabomb.stun',
      'attack@extrabomb.projectile_range',
      'jesca2_s_3[def].def',
    },
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_caledo_1': _R(bursts: [_H(scale: _scale, reach: _blocked)]),
  'skchr_caledo_2': _blockedReach,
  'skchr_thumpy_1': _blockedReach,
  'skchr_thumpy_2': _R(
    pulses: [_P(_H(scale: _scale, reach: _all), every: _K('interval'))],
    known: {'max_cnt'},
  ),
  'skchr_thumpy_3': _R(
    reach: _blocked,
    pulses: [_P(_H(scale: _scale, reach: _all), every: _K('interval'))],
    known: {'max_cnt', 'conveyor_speed'},
    leaves: {'thumpy[ep_break_water].def'},
    gaps: {DpsGap.weakens},
  ),
  'skchr_tanya_1': _R(known: {'ep_heal'}),
  'skchr_tanya_2': _R(
    form: DpsForm.instant,
    bursts: [],
    known: {'max_stack_cnt', 'cnt'},
    gaps: {DpsGap.whenHit, DpsGap.elemental},
  ),
  'skchr_cairn_2': _R(
    damage: _arts,
    bursts: [
      _H(scale: _scale, hits: _K('buff_duration'), reach: _all),
    ],
    known: {'shield_hp_ratio'},
  ),
  'skchr_yu_1': _R(gaps: {DpsGap.whenHit}),
  'skchr_yu_2': _R(
    damage: _arts,
    bursts: [_H(scale: _scale, reach: _all)],
  ),
  'skchr_yu_3': _R(known: {'prob'}),
  'skchr_philae_1': _R(known: {'shield_value'}),
  'skchr_philae_2': _R(
    stopsAttacking: true,
    leaves: {'atk', 'atk_scale'},
    known: {'aoe_cd'},
    gaps: {DpsGap.whenHit, DpsGap.elemental},
  ),
  'skchr_zebra_1': _R(form: DpsForm.instant, bursts: [], known: {'cnt'}),

  // ---- Specialists
  'skchr_phatom_1': _dodges,
  // Ten charges of +20% ATK, one spent with each attack: the mean.
  'skchr_phatom_2': _R(
    form: DpsForm.ammo,
    shots: _K('times'),
    hits: _N(1),
    atk: DpsFormula(['atk', 'times'], _spentCharges),
    once: true,
  ),
  'skchr_phatom_3': _R(
    bursts: [_H(scale: _scale, reach: _all)],
    known: {'root'},
  ),
  'skchr_kafka_1': _artsBurstAll,
  'skchr_kafka_2': _R(
    damage: _arts,
    bursts: [_H(scale: _scale, reach: _all)],
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_red_1': _dodges,
  'skchr_red_2': _burstAll,
  'skchr_waaifu_1': _R(
    atk: _K('waaifu_s_1[self].atk'),
    known: {
      'attack@waaifu_s_1[debuff].atk',
      'attack@waaifu_s_1[debuff].duration',
    },
  ),
  'skchr_waaifu_2': _burstAll,
  'skchr_crosly_1': _dodges,
  'skchr_crosly_2': _R(
    form: DpsForm.instant,
    bursts: [_H(scale: _K('attack@atk_scale_s2'), reach: _all)],
    leaves: {'talent_scale'},
  ),
  'skchr_crosly_3': _R(
    stopsAttacking: true,
    pulses: [
      _P(
        _H(scale: _K('attack@atk_scale_s3'), hits: _K('attack@times')),
        every: _K('attack@s3_cd'),
      ),
    ],
    known: {'attack@hit_interval', 'mark_duration'},
    gaps: {DpsGap.condition},
  ),
  // Two hits, and every third attack a six-hit combo.
  'skchr_yato2_1': _R(hits: _N(10 / 3)),
  'skchr_yato2_2': _R(
    bursts: [_H(scale: _scale, hits: _N(16), reach: _all)],
    known: {'talent_scale_display'},
    leaves: {'talent_scale'},
    gaps: {DpsGap.talent},
  ),
  'skchr_yato2_3': _R(
    bursts: [_H(scale: _scale, reach: _all)],
    known: {'min_dist', 'max_dist', 'dist_interval', 'dist_unit'},
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_texas2_1': _R(
    leaves: {'attack@texas2_s_1[dot].dot_damage'},
    known: {
      'attack@texas2_s_1[dot].duration',
      'attack@texas2_s_1[dot].interval',
    },
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_texas2_2': _R(
    damage: _arts,
    hits: _N(2),
    bursts: [_H(scale: _scale, reach: _all)],
    known: {'debuff_duration'},
    gaps: {DpsGap.weakens},
  ),
  'skchr_texas2_3': _R(
    damage: _arts,
    stopsAttacking: true,
    bursts: [
      _H(scale: _K('appear.atk_scale'), hits: _N(2), reach: _all),
    ],
    pulses: [
      _P(
        _H(scale: _scale, reach: DpsReach.count(_K('max_target'))),
        every: _K('texas2_s_3[sword].interval'),
      ),
    ],
    known: {'appear.stun'},
  ),
  'skchr_snsant_2': _artsBurstAll,
  'skchr_slchan_1': _artsAttacks,
  'skchr_slchan_2': _R(damage: _true),
  'skchr_glady_1': _R(known: {'cnt'}),
  'skchr_glady_3': _R(
    damage: _arts,
    stopsAttacking: true,
    pulses: [_P(_H(scale: _scale, reach: _all), every: _K('interval'))],
    known: {'hit_duration'},
  ),
  'skchr_almond_1': _R(known: {'cnt'}),
  'skchr_almond_2': _R(
    stopsAttacking: true,
    pulses: [
      _P(_H(scale: _scale), every: _K('hit_interval')),
    ],
    known: {'hit_duration'},
  ),
  'skchr_sqrrel_2': _burstAll,
  'skchr_panda_2': _burstAll,
  'skchr_forcer_2': _R(
    form: DpsForm.instant,
    bursts: [],
    known: {
      'forcer_s_2[brush].stun',
      'forcer_s_2[hit_directly].stun',
    },
  ),
  'skchr_weedy_2': _R(
    form: DpsForm.lasting,
    reach: _all,
    known: {'base_force_level'},
  ),
  'skchr_weedy_3': _R(
    damage: _arts,
    bursts: [_H(scale: _scale, reach: _all)],
    leaves: {'value'},
    known: {'dist', 'interval'},
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_ascln_1': _R(hits: _N(2), known: {'cnt'}),
  'skchr_ascln_3': _R(
    known: {
      'attack@damage_hitrate_physical',
      'attack@damage_hitrate_magical',
    },
  ),
  'skchr_dminon_2': _R(
    leaves: {'attack_speed'},
    gaps: {DpsGap.laterUses},
  ),
  'skchr_dminon_3': _R(
    leaves: {'attack@aoe_atk_scale'},
    known: {'attack@cd'},
    gaps: {DpsGap.whenHit},
  ),
  // Five strikes to every ground enemy, and nothing else for its 2.1 s.
  'skchr_tmoris_1': _R(
    damage: _arts,
    stopsAttacking: true,
    bursts: [_H(scale: _scale, hits: _K('times'), reach: _all)],
  ),
  'skchr_tmoris_2': _R(
    damage: _arts,
    stopsAttacking: true,
    pulses: [
      _P(
        _H(scale: _attackScale, reach: _all),
        every: _K('attack@interval'),
      ),
    ],
    leaves: {'attack@atk_scale'},
  ),
  'skchr_kirara_1': _R(
    form: DpsForm.instant,
    bursts: [_H(), _H(scale: _K('kirara_s_1.atk_scale'), damage: _arts)],
  ),
  'skchr_kirara_2': _R(
    damage: _arts,
    stopsAttacking: true,
    pulses: [
      _P(
        _H(scale: _attackScale, reach: _all),
        every: _K('attack@duration'),
      ),
    ],
    leaves: {'attack@atk_scale'},
  ),
  'skchr_ethan_1': _R(
    form: DpsForm.lasting,
    leaves: {'attack@poison_damage'},
    known: {'attack@duration'},
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_mizuki_1': _R(known: {'cnt'}),
  'skchr_mizuki_2': _R(
    leaves: {'attack@max_target'},
    known: {'attack@unmovable'},
    gaps: {DpsGap.talent},
  ),
  'skchr_mizuki_3': _R(
    leaves: {'attack@max_target'},
    gaps: {DpsGap.talent},
  ),
  'skchr_haak_2': _R(
    leaves: {'damage'},
    gaps: {DpsGap.allies},
  ),
  'skchr_haak_3': _R(
    leaves: {'damage'},
    gaps: {DpsGap.allies},
  ),
  'skchr_spuria_2': _R(
    known: {'stun_time', 'prob'},
    gaps: {DpsGap.allies},
  ),
  // The ammunition lasts for `attack@trigger_time` attacks; the attack
  // speed is stolen from one ally.
  'skchr_angel2_2': _R(
    speed: _K('steal'),
    known: {
      'addtional_ammo_each',
      'max_target',
      'recover_each_cnt',
      'shield_max_duration',
      'steal_max',
    },
    gaps: {DpsGap.allies},
  ),
  'skchr_angel2_3': _R(
    hits: _N(5),
    leaves: {'attack@cannon_atk_scale'},
    known: {'max_deploy_character', 'attack@sp'},
    gaps: {DpsGap.condition},
  ),
  'skchr_vrdant_2': _artsAttacks,
  'skchr_bena_2': _R(),
  'skchr_ghost2_3': _R(
    reach: _blocked,
    leaves: {'attack@atk_scale_ex'},
    gaps: {DpsGap.condition},
  ),
  'skchr_kazema_2': _R(gaps: {DpsGap.summons}),
  'skchr_iana_1': _R(
    bursts: [_H(scale: _scale, reach: _all)],
    gaps: {DpsGap.whenHit},
  ),
  'skchr_iana_2': _R(known: {'anti_invisible_duration'}),
  // The hits of the substitute's 20 seconds (the trait's duration).
  'skchr_makoto_1': _R(
    form: DpsForm.timed,
    seconds: _N(20),
    damage: _arts,
    gaps: {DpsGap.modes},
  ),
  'skchr_makoto_2': _R(
    form: DpsForm.timed,
    seconds: _N(20),
    damage: _arts,
    known: {'attack@prob'},
    leaves: {'attack@kill_atk_scale', 'attack@kill_damage'},
    gaps: {DpsGap.modes, DpsGap.condition},
  ),
  'skchr_makoto_3': _R(
    form: DpsForm.timed,
    seconds: _N(20),
    damage: _arts,
    speed: _K('talent@attack_speed'),
    known: {'attack@interval', 'attack@prob', 'attack@max_target_heal'},
    gaps: {DpsGap.modes, DpsGap.damageType, DpsGap.other},
  ),
  // Three strikes at random enemies in range; "Arts damage".
  'skchr_mortis_2': _R(
    damage: _arts,
    hits: _N(3),
    known: {'value'},
  ),
  'skchr_ela_1': _R(
    form: DpsForm.instant,
    bursts: [],
    known: {'damage_hitrate_physical', 'damage_hitrate_magical'},
    gaps: {DpsGap.summons},
  ),
  'skchr_ela_2': _R(reach: _all),
  'skchr_ela_3': _R(
    leaves: {'damage_scale'},
    known: {'weak[limit]', 'fake_damage_scale', 'cnt'},
    gaps: {DpsGap.weakens},
  ),
  'skchr_doroth_1': _trap,
  'skchr_doroth_2': _R(
    form: DpsForm.instant,
    replacesAttack: false,
    bursts: [_H(scale: _scale, reach: _all)],
    known: {'cnt', 'cnt_2', 'duration_2'},
  ),
  'skchr_doroth_3': _R(
    form: DpsForm.instant,
    replacesAttack: false,
    damage: _arts,
    bursts: [_H(scale: _scale, reach: _all)],
    known: {'cnt', 'interval'},
  ),
  'skchr_rfrost_1': _trap,
  'skchr_rfrost_2': _R(
    form: DpsForm.instant,
    replacesAttack: false,
    bursts: [
      _H(scale: _K('trap_atk_scale')),
      _H(scale: _scale, hits: _K('times')),
    ],
    known: {'cnt'},
  ),
  'skchr_robin_1': _trap,
  'skchr_robin_2': _trap,
  'skchr_wulfen_1': _trapAll,
  'skchr_wulfen_2': _R(
    form: DpsForm.instant,
    replacesAttack: false,
    bursts: [_H(scale: _scale, hits: _N(2), reach: _all)],
    known: {'cnt'},
    gaps: {DpsGap.weakens},
  ),
  // Two stones per use; each deals damage every second for 6.5 s.
  'skchr_wang_1': _R(
    form: DpsForm.instant,
    replacesAttack: false,
    damage: _arts,
    bursts: [
      _H(scale: _attackScale, hits: DpsScaled(_K('cnt'), factor: 6)),
    ],
    leaves: {'attack@atk_scale'},
  ),
  'skchr_wang_2': _R(
    form: DpsForm.instant,
    replacesAttack: false,
    damage: _arts,
    bursts: [_H(scale: _attackScale, hits: _K('cnt'), reach: _all)],
    leaves: {'attack@atk_scale'},
    known: {'attack@duration', 'display_move_speed'},
  ),
  'skchr_wang_3': _R(
    form: DpsForm.instant,
    replacesAttack: false,
    damage: _arts,
    bursts: [_H(scale: _scale, hits: _K('cnt'), reach: _all)],
    known: {'trigger_time', 'ammo_discard_limit_count'},
    gaps: {DpsGap.summons},
  ),
  'skchr_lmlee_1': _dodges,
  'skchr_lmlee_2': _R(
    form: DpsForm.instant,
    damage: _arts,
    bursts: [_H(scale: _K('default_atk_scale'), reach: _all)],
    leaves: {'factor_atk_scale', 'attack_speed'},
    known: {'max_stack_cnt', 'paper_duration'},
    gaps: {DpsGap.buildUp},
  ),
  'skchr_lmlee_3': _R(known: {'prob', 'attack@prob_knockback'}),
  'skchr_talr_2': _R(
    stopsAttacking: true,
    pulses: [
      _P(_H(scale: _scale, reach: DpsReach.count(_K('max_target')))),
    ],
    known: {
      'cost_display',
      'talr_s_2[cost].cost',
      'talr_s_2[cost].interval',
    },
  ),
  'skchr_strong_2': _R(known: {'scale'}),
  // One of three effects at random; the attack speed is one of them.
  // "Stops attacking" only when its HP is below 20%.
  'skchr_nothin_1': _R(gaps: {DpsGap.condition}),
  'skchr_nothin_2': _R(
    form: DpsForm.lasting,
    leaves: {
      'attack_speed',
      'prob',
      'nothin_s_2[a][attack_speed_down].attack_speed',
      'nothin_s_2[a][attack_speed_down].duration',
    },
    gaps: {DpsGap.chance},
  ),
  'skchr_swire2_2': _R(
    form: DpsForm.instant,
    bursts: [_H(scale: _scale)],
    known: {'sp', 'attack@sp'},
    gaps: {DpsGap.condition},
  ),
  'skchr_swire2_3': _R(
    form: DpsForm.lasting,
    hits: _N(2),
    leaves: {'atk_scale'},
    known: {'sp'},
    gaps: {DpsGap.extraDamage},
  ),
  // "For 10 seconds, enemies around the landing point take ... per second."
  'skchr_tinman_1': _R(
    form: DpsForm.instant,
    damage: _arts,
    bursts: [_H(scale: _scale, hits: _N(10), reach: _all)],
    known: {'atk'},
  ),
  'skchr_tinman_2': _R(
    damage: _arts,
    bursts: [_H(scale: _scale, hits: _N(15), reach: _all)],
  ),
  'skchr_hbound_1': _R(
    damage: _arts,
    bursts: [
      _H(
        scale: _scale,
        hits: DpsOver(_K('projectile_delay_time'), _K('interval')),
        reach: _all,
      ),
    ],
  ),
  'skchr_hbound_2': _R(
    damage: _arts,
    bursts: [
      _H(
        scale: _scale,
        hits: DpsOver(_K('projectile_delay_time'), _K('interval')),
        reach: _all,
      ),
    ],
    leaves: {'heavy_atk_scale'},
    known: {'value'},
    gaps: {DpsGap.condition},
  ),
  'skchr_thorn2_2': _R(
    form: DpsForm.instant,
    damage: _arts,
    bursts: [
      _H(scale: _scale, hits: _K('remaining_time'), reach: _all),
    ],
    known: {
      'value',
      'projectile_move_speed',
      'hp_recovery_per_sec_ratio_chr',
    },
  ),
  'skchr_thorn2_3': _R(
    form: DpsForm.instant,
    bursts: [],
    leaves: {
      'atk_scale',
      'max_atk_scale',
      'atk_scale_per_interval',
      'atk',
      'max_atk',
      'atk_per_interval',
      'max_def',
      'def_per_interval',
      'max_magic_resistance',
      'magic_resistance_per_interval',
    },
    known: {'max_target_token', 'max_stack_cnt', 'interval'},
    gaps: {DpsGap.extraDamage, DpsGap.weakens},
  ),
  'skchr_yukari_1': _R(
    form: DpsForm.instant,
    damage: _arts,
    bursts: [
      _H(scale: _K('multi_atk_scale'), hits: _N(3)),
      _H(scale: _K('final_atk_scale'), reach: _all),
    ],
  ),
  'skchr_yukari_2': _R(
    form: DpsForm.instant,
    bursts: [],
    known: {'max_target', 'damage_up'},
    gaps: {DpsGap.allies},
  ),
  'skchr_pedro_1': _R(
    leaves: {'debuff_atk_scale'},
    gaps: {DpsGap.whenHit},
  ),
  'skchr_pedro_2': _R(bursts: [], leaves: {'atk_scale', 'max_target'}),
  'skchr_tocka_1': _R(
    form: DpsForm.instant,
    bursts: [],
    known: {'max_target', 'shield_atk_scale', 'shield_time'},
  ),
  'skchr_tocka_2': _R(
    form: DpsForm.instant,
    bursts: [],
    leaves: {'attack_speed'},
    known: {'max_target', 'buff_duration'},
    gaps: {DpsGap.allies},
  ),
  'skchr_tocka_3': _R(
    leaves: {'bonus_init_atk', 'bonus_atk_dec_per_sec'},
    known: {'bonus_duration', 'bonus_sp'},
    gaps: {DpsGap.buildUp, DpsGap.allies},
  ),
  'skchr_aigis_1': _R(rest: _N(10)),
  'skchr_aigis_2': _R(
    bursts: [
      _H(scale: _scale, hits: _K('times'), reach: _one),
      _H(scale: _K('kick_atk_scale'), reach: _all),
    ],
  ),
  'skchr_skybx_1': _burstAll,

  // ---- Supporters
  // "The Arts damage of every attack is only 45% of the ATK", and no
  // attacks while the skill is off.
  'skchr_aglina_2': _R(
    intervalFactor: _K('base_attack_time'),
    scale: _K('damage_scale'),
    idleAttacks: false,
  ),
  'skchr_aglina_3': _R(idleAttacks: false),
  'skchr_glacus_2': _R(
    form: DpsForm.instant,
    bursts: [_H(scale: _K('atk_scale[normal]'), reach: _all)],
    known: {'atk_scale[drone]', 'frozen'},
    gaps: {DpsGap.condition},
  ),
  'skchr_podego_1': _heals,
  // Spores for 6 seconds.
  'skchr_podego_2': _R(
    bursts: [_H(scale: _scale, hits: _N(6), reach: _all)],
  ),
  'skchr_provs_2': _burstAllWhileRunning,
  'skchr_lisa_3': _R(stopsAttacking: true, known: {'scale_delta_to_one'}),
  'skchr_skgoat_2': _R(stopsAttacking: true, known: {'interval'}),
  'skchr_halo2_1': _R(
    reach: DpsReach.count(_K('attack@chain.max_target')),
  ),
  'skchr_halo2_2': _R(
    bursts: [
      _H(scale: _scale, reach: DpsReach.count(_K('max_target_attack'))),
    ],
    leaves: {'max_target', 'atk_scale_link'},
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_halo2_3': _R(
    leaves: {'attack@atk_share'},
    gaps: {DpsGap.extraDamage},
  ),
  // "Stops attacking" for the sleep, attacks faster afterwards.
  'skchr_grabds_2': _R(pause: _K('sleep')),
  'skchr_grabds_1': _R(
    bursts: [_H(scale: _scale, reach: DpsReach.count(_N(2)))],
  ),
  'skchr_vodfox_1': _R(
    form: DpsForm.lasting,
    leaves: {'scale_delta_to_one'},
    gaps: {DpsGap.talent},
  ),
  // The ATK change is the enemies'.
  'skchr_vodfox_2': _R(form: DpsForm.instant, bursts: [], known: {'atk'}),
  'skchr_slbell_1': _R(leaves: {'attack_speed'}),
  'skchr_toledo_1': _R(known: {'attack@atk'}),
  'skchr_toledo_2': _R(
    leaves: {'talent@s2_talent_scale'},
    gaps: {DpsGap.talent, DpsGap.summons},
  ),
  'skchr_gnosis_1': _twice,
  'skchr_gnosis_2': _burstAll,
  // The 600% at the end needs frozen enemies.
  'skchr_gnosis_3': _R(
    reach: DpsReach.count(_K('max_target')),
    leaves: {'atk_scale'},
    gaps: {DpsGap.condition},
  ),
  'skchr_haini_2': _R(
    known: {'attack@talent_up', 'attack@max_talent_up'},
    gaps: {DpsGap.talent},
  ),
  // The bonus is the summons'.
  'skchr_folivo_1': _R(
    form: DpsForm.lasting,
    leaves: {'atk'},
    gaps: {DpsGap.summons},
  ),
  'skchr_folivo_2': _R(
    leaves: {'atk'},
    known: {'cnt'},
    gaps: {DpsGap.summons},
  ),
  'skchr_deepcl_1': _R(leaves: {'atk'}, gaps: {DpsGap.summons}),
  'skchr_deepcl_2': _dodges,
  'skchr_lasher_1': _R(gaps: {DpsGap.summons}),
  'skchr_lasher_2': _R(
    leaves: {'atk'},
    known: {'cnt'},
    gaps: {DpsGap.summons},
  ),
  'skchr_mgllan_2': _R(gaps: {DpsGap.summons}),
  'skchr_mgllan_3': _R(gaps: {DpsGap.summons}),
  'skchr_otter_2': _R(
    form: DpsForm.instant,
    bursts: [_H(scale: _scale, reach: _all)],
    replacesAttack: false,
    gaps: {DpsGap.summons},
  ),
  'skchr_ling_2': _R(
    bursts: [_H(scale: _scale, reach: DpsReach.count(_K('value')))],
    known: {'cnt', 'ling_s2_unmovable.duration'},
    gaps: {DpsGap.summons},
  ),
  'skchr_ling_3': _R(
    leaves: {'atk_scale', 'interval'},
    known: {'cnt'},
    gaps: {DpsGap.summons},
  ),
  'skchr_radian_3': _R(
    leaves: {
      'damage_scale',
      'attack@damage_scale',
      'weak[magic][limit]',
      'attack@weak[magic][limit]',
    },
    known: {'cnt'},
    gaps: {DpsGap.weakens, DpsGap.summons},
  ),
  'skchr_ironmn_1': _R(known: {'fake_scale'}),
  'skchr_ironmn_2': _R(reach: _blocked, known: {'fake_interval'}),
  'skchr_ironmn_3': _R(gaps: {DpsGap.summons}),
  'skchr_nasti_1': _R(reach: _blocked, known: {'talent@def'}),
  'skchr_nasti_2': _R(
    stopsAttacking: true,
    known: {
      'attack@nasti_s2[update_shield].interval',
      'attack@nasti_s2[update_shield].shield_each_hp_rate',
      'attack@nasti_s2[update_shield].shield_max_hp_rate',
      'talent@shield_max_hp_rate',
      'talent@shield_each_hp_rate',
    },
  ),
  'skchr_cathy_1': _R(
    form: DpsForm.lasting,
    atk: _K('s1_atk'),
    known: {'s1_def'},
    gaps: {DpsGap.condition},
  ),
  'skchr_cathy_2': _R(
    stopsAttacking: true,
    known: {'overwrite_ratio', 'interval'},
  ),
  'skchr_robrta_2': _R(
    stopsAttacking: true,
    known: {'robrta_s_2[recharge].cnt'},
  ),
  'skchr_windft_1': _R(
    bursts: [_H(scale: _scale, reach: _all)],
    known: {'attack@sp'},
  ),
  'skchr_windft_2': _R(known: {'windft_s_2_recharge.cnt'}),
  'skchr_alanna_1': _R(
    form: DpsForm.lasting,
    leaves: {'attack_speed'},
    known: {'extend_time'},
    gaps: {DpsGap.allies},
  ),
  'skchr_alanna_2': _R(
    leaves: {'multi'},
    known: {'cnt'},
    gaps: {DpsGap.talent},
  ),
  'skchr_svash2_1': _R(
    form: DpsForm.instant,
    bursts: [],
    known: {'svash2_s_1[deck].cost', 'svash2_s_1[deck].shield'},
  ),
  'skchr_svash2_2': _R(
    known: {'cost_scale_display', 'cnt', 'max_stack_cnt'},
    gaps: {DpsGap.allies},
  ),
  'skchr_svash2_3': _R(
    scale: _K('bird_atk_scale'),
    reach: _all,
    leaves: {'damage_scale', 'weak[limit]'},
    known: {
      'svash2_s_3[start_cost].cost',
      'svash2_s_3[cost].cost',
      'svash2_s_3[cost].interval',
      'change_cnt',
      'cnt',
      'cost_reduce_max',
    },
    gaps: {DpsGap.weakens},
  ),
  'skchr_makiri_1': _R(
    form: DpsForm.instant,
    bursts: [],
    known: {'cnt', 'value'},
  ),
  'skchr_makiri_2': _R(
    atk: _K('makiri_s_2[passive].atk'),
    known: {
      'makiri_s_2[passive].hp_recovery_per_sec_by_max_hp_ratio',
      'max_stack_cnt',
      'cost_decrease',
      'interval',
      'value',
    },
  ),
  'skchr_botany_1': _R(
    leaves: {'botany_s1_extra.atk_scale', 'botany_s1_extra.ep_damage_ratio'},
    gaps: {DpsGap.condition, DpsGap.elemental},
  ),
  'skchr_botany_2': _R(
    attacks: [
      _H(),
      _H(scale: _K('attack@extra_atk_scale'), damage: _phys),
    ],
    reach: DpsReach.count(_K('attack@max_target')),
    known: {'attack@ep_break_recover_speed'},
  ),
  'skchr_bobb_1': _R(known: {'cnt'}),
  'skchr_bobb_2': _R(
    stopsAttacking: true,
    pulses: [_P(_H(scale: _attackScale, reach: _all))],
    leaves: {'attack@atk_scale'},
  ),
  'skchr_threye_1': _R(known: {'cnt'}),
  'skchr_threye_2': _R(reach: DpsReach.count(_N(2))),
  'skchr_cello_1': _R(idleAttacks: false),
  'skchr_cello_2': _R(reach: DpsReach.count(_N(2))),
  'skchr_cello_3': _R(
    stopsAttacking: true,
    leaves: {'scale_delta_to_one'},
    known: {
      'cello_s_3[max_hp].max_hp',
      'cello_s_3[atk].atk',
      'cello_s_3[def].def',
    },
  ),
  'skchr_phatm2_1': _R(known: {'unmove'}),
  'skchr_phatm2_2': _R(
    leaves: {'atk_scale', 'max_target'},
    known: {'cnt', 'buff_time', 'interval_damage', 'talent@range_radius'},
    gaps: {DpsGap.summons, DpsGap.talent},
  ),
  'skchr_phatm2_3': _R(
    known: {
      'interval',
      'phatm2_s_3[token_cooldown].interval',
    },
    gaps: {DpsGap.summons},
  ),

  // ---- Keys that change no damage, and effects no rule can add
  'skchr_roland_2': _R(known: {'attack@buff_duration'}),
  'skchr_alga_2': _R(known: {'attack@debuff_duration'}),
  'skchr_veen_3': _R(
    known: {'attack@delay', 'merge_hit_cnt', 'attack@base_atk_scale'},
    leaves: {'attack@bounce_atk_scale'},
    gaps: {DpsGap.extraDamage},
  ),
  'skchr_closur_1': _R(known: {'shield_cnt'}),
  'skchr_chilc_1': _R(
    stopsAttacking: true,
    known: {
      'mid_cost',
      'step',
      'prob_add',
      'prob_stay',
      'prob_minus',
      'floor',
      'ground',
    },
  ),
  'skchr_mlyss_1': _R(gaps: {DpsGap.summons}),
  'skchr_swire2_1': _R(known: {'sp', 'attack@sp'}),
  'skchr_humus_1': _R(known: {'value'}),
  'skchr_vigil_2': _R(
    form: DpsForm.instant,
    bursts: [],
    leaves: {'vigil_wolf_s_2.atk_scale'},
    known: {'vigil_wolf_s_2.hp_ratio'},
    gaps: {DpsGap.summons},
  ),
  'skchr_blkngt_1': _R(
    leaves: {
      'blkngt_hypnos_s_1[rage].atk',
      'blkngt_hypnos_s_1[rage].attack_speed',
      'blkngt_hypnos_s_1[rage].duration',
    },
    gaps: {DpsGap.summons},
  ),
  'skchr_blkngt_2': _R(
    leaves: {'blkngt_s_2.atk_scale', 'blkngt_s_2.duration'},
    gaps: {DpsGap.summons},
  ),
  'skchr_crow_2': _R(
    leaves: {'crow_s_2[atk].atk'},
    gaps: {DpsGap.condition},
  ),
  // The +50% ATK is the operator's own only when nobody stands ahead.
  'skchr_pallas_3': _R(
    leaves: {'attack@peak_performance.atk'},
    known: {'attack@peak_performance.hp_ratio'},
    gaps: {DpsGap.condition, DpsGap.allies},
  ),
  'skchr_mgllan_1': _R(known: {'attack@interval'}),
  'skchr_brownb_1': _dodges,
  'skchr_mm_2': _R(known: {'attack@prob'}),
  'skchr_otter_1': _dodges,
  'skchr_bstalk_2': _R(known: {'attack@atk'}, gaps: {DpsGap.summons}),
  'skchr_prove_1': _R(
    form: DpsForm.lasting,
    leaves: {'hp_ratio_drop', 'atk_scale_up'},
    gaps: {DpsGap.condition},
  ),
  'skchr_blackd_2': _R(
    known: {
      'blackd_s_2[period].def',
      'blackd_s_2[period].interval',
      'blackd_s_2[period].trig_cnt',
    },
  ),
};

const _burstAllWhileRunning = _R(
  bursts: [_H(scale: _scale, reach: _all)],
);
const _noDamageWithLimit = _R(
  form: DpsForm.instant,
  bursts: [],
  known: {'skill_max_trigger_time'},
);
const _marcilKeys = {
  'chant_duration',
  'skill_cost_min_sp',
  'mana_init',
  'mana_max',
};
