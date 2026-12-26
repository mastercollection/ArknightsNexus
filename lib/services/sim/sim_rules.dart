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

/// Ranges of `range_table` that rules below name.
const _range3x1 = SimReach({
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
});
const _range3x18 = SimReach({
  (row: 2, col: 0),
  (row: 2, col: 1),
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
  (row: -2, col: 0),
  (row: -2, col: 1),
});
const _rangeYx3 = SimReach({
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
});

/// Skills whose text says what they reach while the tables give them no
/// range.
const simSkillReaches = {
  // "Attack Range becomes global": Goldenglow 3, Ambriel 2, Eyjafjalla the
  // Hvít Aska 3.
  'skchr_gdglow_3': SimReach.everywhere,
  'skchr_glaze_2': SimReach.everywhere,
  'skchr_agoat2_3': SimReach.everywhere,
  // Lappland the Decadenza 1 and 3: her Drones search "the entire
  // battlefield".
  'skchr_whitw2_1': SimReach.everywhere,
  'skchr_whitw2_3': SimReach.everywhere,
  // Fartooth 3: "changes to an infinitely long straight line ahead".
  'skchr_fartth_3': SimReach.straightAhead,
  // Aphrissa 2, "a laser of infinite length" forward (as long as no
  // operator turns it), and Violet Mizutsune Orchid 3, an arrow "in a
  // straight line forward" with "unlimited range".
  'skchr_aphris_2': SimReach.straightAhead,
  'skchr_orchd2_3': SimReach.straightAhead,
  // Leizi the Thunderbringer 2: "expands to all ground tiles up to 3 tiles
  // away", in the other languages "along ground tiles, up to 3 tiles". The
  // cells are the range it expands (1-2).
  'skchr_leizi2_2': SimReach(
    {
      (row: 1, col: 0),
      (row: 0, col: 0),
      (row: 0, col: 1),
      (row: -1, col: 0),
    },
    groundSteps: 3,
  ),
};

/// Modules whose own text is "Attack Range expands", from their first stage
/// on, by module id. `battle_equip_table` has the new range on a talent
/// entry without a text (marked `displayRangeId`), which the snapshot leaves
/// out.
const simModuleRanges = {
  'uniequip_002_cgbird': _rangeYx3, // Nightingale
  'uniequip_002_breeze': _rangeYx3, // Breeze
  'uniequip_002_plosis': _rangeYx3, // Ptilopsis
  'uniequip_002_rosesa': _rangeYx3, // Rose Salt
  'uniequip_002_dusk': _range3x1, // Dusk
  'uniequip_002_lava2': _range3x1, // Lava the Purgatory
  'uniequip_002_lionhd': _range3x1, // Leonhardt
  'uniequip_002_fmout': _range3x1, // Gitano
  'uniequip_002_accast': _range3x1, // Pith
  'uniequip_003_mostma': _range3x1, // Mostima
  'uniequip_002_tecno': _range3x18, // Tecno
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

/// By operator id. The other ranges of talents in the tables, and those of
/// module talents that have a text, are the area a talent works in (the
/// eight tiles around the unit, ...), not where the operator attacks. For
/// modules that change the attack range see [simModuleRanges].
const simTalentRanges = {
  // Frostleaf: "attack range is enlarged" (3-1).
  'char_193_frostl': SimTalentRange(
    elite: 2,
    reach: _range3x1,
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
    reach: _rangeYx3,
  ),
};

/// Highest skill level per elite phase: 4 before the first promotion, 7
/// after it, the masteries (8 to 10) after the second. `character_table`
/// says it per level in `allSkillLvlup.unlockCond`, which the snapshot does
/// not carry.
const simSkillLevelCaps = [4, 7, 10];
