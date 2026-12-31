import '../../domain/operator.dart';

/// How many of one summon an operator has on the map. Our limit: in the
/// game several mines or drones can stand at once, and how many differs by
/// summon, elite phase and skill.
const simSummonsEach = 1;

/// What the simulator calls the unit of an operator's summon: the ids of
/// both, for two operators may have the same one.
String simSummonId(String operatorId, String tokenId) => '$operatorId/$tokenId';

/// The operator and the summon behind a [simSummonId]; the summon is null
/// in the id of an operator.
({String operatorId, String? tokenId}) simUnitIdParts(String id) {
  final slash = id.indexOf('/');
  return slash < 0
      ? (operatorId: id, tokenId: null)
      : (operatorId: id.substring(0, slash), tokenId: id.substring(slash + 1));
}

/// The summons of [operator] that can be placed with the skill of id
/// [skillId]: those of every skill, and those of this one.
List<OperatorToken> simSummonsWith(OperatorDetail operator, String? skillId) =>
    [
      for (final token in operator.tokens)
        if (token.forAllSkills || token.skillIds.contains(skillId)) token,
    ];

/// The tiles a summon stands on, as `position` of `character_table` has it.
///
/// The region snapshot leaves that field out for summons, so it is here, by
/// id and the same in every region; a snapshot that has it goes first. A
/// summon in neither set is new: [simSummonPosition] is null for it.
String? simSummonPosition(OperatorDetail token) {
  final position = token.facets.position;
  if (position.isNotEmpty && position != 'NONE') {
    return position;
  }
  return _either.contains(token.id)
      ? 'ALL'
      : _ranged.contains(token.id)
          ? 'RANGED'
          : _melee.contains(token.id)
              ? 'MELEE'
              : null;
}

const _either = {
  'token_10000_silent_healrb',
  'token_10005_mgllan_drone1',
  'token_10006_vodfox_doll',
  'token_10009_weedy_cannon',
  'token_10017_skadi2_dedant',
  'token_10018_robrta_mach',
  'token_10023_windft_wrench',
  'token_10027_ironmn_pile1',
  'token_10027_ironmn_pile2',
  'token_10029_slent2_protrb',
  'token_10030_mlyss_wtrman',
  'token_10034_ray_sndbst',
  'token_10035_wisdel_wward',
  'token_10041_cathy_catsld',
  'token_10045_alanna_crane',
  'token_10059_nasti_nstdef',
  'token_10060_nasti_nstchr',
  'token_10061_nasti_nstbld',
  'token_10066_closur_ourbase',
  'token_10070_aphris_pc',
  'token_10072_roland_rabbtr',
};

const _ranged = {
  'token_10005_mgllan_drone3',
  'token_10020_ling_soul2',
  'token_10026_bgsnow_subbow',
  'token_10036_lasher_mcbird',
  'token_10053_radian_tower3',
  'token_10068_kalts2_mtship',
};

const _melee = {
  'token_10001_deepcl_tentac',
  'token_10002_kalts_mon3tr',
  'token_10003_cgbird_bird',
  'token_10004_otter_motter',
  'token_10005_mgllan_drone2',
  'token_10007_phatom_twin',
  'token_10010_folivo_car',
  'token_10011_beewax_oblisk',
  'token_10012_rosmon_shield',
  'token_10013_robin_mine',
  'token_10014_bstalk_crab',
  'token_10015_dusk_drgn',
  'token_10016_rfrost_mine',
  'token_10019_nearl2_sword',
  'token_10020_ling_soul1',
  'token_10020_ling_soul3',
  'token_10021_blkngt_hypnos',
  'token_10025_doroth_recttp',
  'token_10027_ironmn_pile3',
  'token_10028_vigil_wolf',
  'token_10032_jesca2_jckshd',
  'token_10033_ela_grzmot',
  'token_10037_mitm_trshrb',
  'token_10040_siege2_vlion',
  'token_10042_tecno_puppet',
  'token_10043_necras_skeltn',
  'token_10044_wulfen_mine',
  'token_10050_monstr_prosts',
  'token_10051_radian_tower1',
  'token_10052_radian_tower2',
  'token_10054_phatm2_encdool',
  'token_10055_phatm2_mndclv',
  'token_10056_angel2_target',
  'token_10057_svash2_eagle1',
  'token_10057_svash2_eagle2',
  'token_10057_svash2_eagle3',
  'token_10058_sbell2_icetgt',
  'token_10063_buddy_bddg',
  'token_10064_wang_stone1',
  'token_10067_toledo_tldptm',
  'token_10069_mcnist_mcgraf',
  'token_10073_morphs_ghost',
};
