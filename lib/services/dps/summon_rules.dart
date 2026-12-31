import 'dps_rules.dart';

/// The normal attack of the summons that attack, by the summon's id, read
/// off their descriptions. A summon that is not here has no line in the
/// tool: it does not attack (a drone that heals, a platform, a mine), or
/// what it deals is a skill of its summoner. Those also have an ATK in the
/// tables, 100 for most, so the number alone does not tell.
///
/// Only the attack is counted. What skills, talents and modules add to a
/// summon stays out, and so do a summon's own skills and talents.
class DpsSummonRule {
  const DpsSummonRule({
    this.damage = DpsDamage.physical,
    this.reach = DpsReach.one,
    this.gaps = const {},
  });

  final DpsDamage damage;
  final DpsReach reach;

  /// What its attack does on top, by its own text.
  final Set<DpsGap> gaps;
}

const _physical = DpsSummonRule();
const _arts = DpsSummonRule(damage: DpsDamage.arts);

const dpsSummonRules = <String, DpsSummonRule>{
  // Deepcolor's Tentacle, Kal'tsit's Mon3tr, Mayer's Robotter, Phantom's
  // Mirror, Weedy's cannon, Scene's Buggy Cam.
  'token_10001_deepcl_tentac': _physical,
  'token_10002_kalts_mon3tr': _physical,
  'token_10004_otter_motter': _physical,
  'token_10007_phatom_twin': _physical,
  'token_10009_weedy_cannon': _physical,
  'token_10010_folivo_car': _physical,
  // Magallan: "attacks deal Arts damage", "area Physical damage".
  'token_10005_mgllan_drone2': _arts,
  'token_10005_mgllan_drone3': DpsSummonRule(reach: DpsReach.all),
  // Beanstalk's Metal Crab, Dusk's 'Freeling'.
  'token_10014_bstalk_crab': _physical,
  'token_10015_dusk_drgn': _arts,
  // Ling: the third attacks all enemies it blocks; its higher form, which
  // is another mode, is not counted.
  'token_10020_ling_soul1': _physical,
  'token_10020_ling_soul2': _arts,
  'token_10020_ling_soul3': DpsSummonRule(
    reach: DpsReach.blocked,
    gaps: {DpsGap.modes},
  ),
  'token_10021_blkngt_hypnos': _physical,
  // Pozemka's 'Typewriter' lowers the DEF of its target.
  'token_10026_bgsnow_subbow': DpsSummonRule(gaps: {DpsGap.weakens}),
  // Vigil's Wolfpack hits once more for each Wolf Shadow and ignores DEF of
  // enemies it blocks.
  'token_10028_vigil_wolf': DpsSummonRule(
    gaps: {DpsGap.buildUp, DpsGap.condition},
  ),
  // Muelsyse's Flowing Shape copies an operator; counted as it is before that.
  'token_10030_mlyss_wtrman': DpsSummonRule(
    damage: DpsDamage.arts,
    gaps: {DpsGap.modes},
  ),
  // "+20% damage to machines."
  'token_10036_lasher_mcbird': DpsSummonRule(
    damage: DpsDamage.arts,
    gaps: {DpsGap.condition},
  ),
  'token_10037_mitm_trshrb': _physical,
  // "Attacks deal True damage."
  'token_10040_siege2_vlion': DpsSummonRule(damage: DpsDamage.trueDamage),
  'token_10042_tecno_puppet': _arts,
  // Necrass can upgrade her servants; counted as they are at first.
  'token_10043_necras_skeltn': DpsSummonRule(
    damage: DpsDamage.arts,
    gaps: {DpsGap.modes},
  ),
  'token_10051_radian_tower1': _physical,
  'token_10052_radian_tower2': _physical,
  'token_10053_radian_tower3': _arts,
  // Strikes around itself when it is deployed.
  'token_10063_buddy_bddg': DpsSummonRule(gaps: {DpsGap.extraDamage}),
  'token_10069_mcnist_mcgraf': _physical,
  'token_10073_morphs_ghost': _arts,
};

/// `kalts` of `token_10002_kalts_mon3tr`: the last part of the operator's
/// id.
final _summonerNames = {
  for (final id in dpsSummonRules.keys) id.split('_')[2],
};

/// Whether an operator may have a summon with an attack of its own, from
/// what the list of operators has of it.
bool dpsMaySummon(String operatorId) =>
    _summonerNames.contains(operatorId.split('_').last);
