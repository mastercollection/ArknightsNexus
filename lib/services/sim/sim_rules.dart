/// What the game's texts say about placing units and their ranges and its
/// tables have no field for. Each entry names the text it comes from; the
/// ids are the same in every region.
library;

import 'sim_range.dart';

/// Branches that also stand on ranged tiles, although their position is
/// melee. The trait of every hookmaster and push stroker says so ("Can be
/// deployed on Ranged Grids").
const simEitherTileBranches = {'hookmaster', 'pusher'};

/// Modules that open the other kind of tile: "Can also be deployed on
/// Ranged tiles" (Dobermann, Pallas, Doc) and "... on Melee tiles" (Ela).
const simEitherTileModules = {
  'uniequip_002_doberm',
  'uniequip_003_pallas',
  'uniequip_002_rdoc',
  'uniequip_002_ela',
};

/// The robots do not count towards the deployment limit: the trait of every
/// one-star operator, and of no other, says so.
const simUncountedRarity = 1;

/// Skills that keep the unit out of the deployment limit while they are
/// equipped (Nearl the Radiant Knight, skill 2).
const simUncountedSkills = {'skchr_nearl2_2'};

/// Skills whose text spreads the attack range over the whole battlefield;
/// the tables give them no range (Goldenglow 3, Ambriel 2, Eyjafjalla the
/// Hvít Aska 3).
const simWholeMapSkills = {
  'skchr_gdglow_3',
  'skchr_glaze_2',
  'skchr_agoat2_3',
};

/// A talent that gives its operator another attack range. The snapshot has
/// no range of a talent, so the tiles are here, as `range_table` lists them.
class SimTalentRange {
  const SimTalentRange({
    required this.elite,
    required this.reach,
    this.module,
    this.moduleReach,
    this.duringSkill = false,
  });

  /// The elite phase that brings the range.
  final int elite;
  final SimReach reach;

  /// The module whose talent (from its second stage) changes the range
  /// again, and what it then is.
  final String? module;
  final SimReach? moduleReach;

  /// True when the range holds while a skill is active only.
  final bool duringSkill;
}

/// By operator id. All other ranges of talents and module talents in the
/// tables are the area a talent works in (the eight tiles around the unit,
/// ...), not where the operator attacks.
const simTalentRanges = {
  // Frostleaf: "attack range is enlarged" (3-1).
  'char_193_frostl': SimTalentRange(
    elite: 2,
    reach: SimReach({
      (row: 1, col: 0),
      (row: 1, col: 1),
      (row: 1, col: 2),
      (row: 0, col: 0),
      (row: 0, col: 1),
      (row: 0, col: 2),
      (row: 0, col: 3),
      (row: -1, col: 0),
      (row: -1, col: 1),
      (row: -1, col: 2),
    }),
  ),
  // Tomimi: "attack range is reduced while the skill is active" (1-2, and
  // 1-4 with the module).
  'char_411_tomimi': SimTalentRange(
    elite: 0,
    duringSkill: true,
    reach: SimReach({
      (row: 1, col: 0),
      (row: 0, col: 0),
      (row: 0, col: 1),
      (row: -1, col: 0),
    }),
    module: 'uniequip_002_tomimi',
    moduleReach: SimReach({
      (row: 1, col: 0),
      (row: 1, col: 1),
      (row: 0, col: 0),
      (row: 0, col: 1),
      (row: -1, col: 0),
      (row: -1, col: 1),
    }),
  ),
  // Umiri Yahata: "attack range is enlarged while the skill is active" (y-3).
  'char_4186_tmoris': SimTalentRange(
    elite: 2,
    duringSkill: true,
    reach: SimReach({
      (row: 1, col: -1),
      (row: 1, col: 0),
      (row: 1, col: 1),
      (row: 1, col: 2),
      (row: 0, col: -1),
      (row: 0, col: 0),
      (row: 0, col: 1),
      (row: 0, col: 2),
      (row: 0, col: 3),
      (row: -1, col: -1),
      (row: -1, col: 0),
      (row: -1, col: 1),
      (row: -1, col: 2),
    }),
  ),
};

/// Highest skill level per elite phase: 4 before the first promotion, 7
/// after it, the masteries (8 to 10) after the second. `character_table`
/// says it per level in `allSkillLvlup.unlockCond`, which the snapshot does
/// not carry.
const simSkillLevelCaps = [4, 7, 10];
