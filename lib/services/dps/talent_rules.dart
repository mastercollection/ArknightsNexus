import 'dart:math' as math;

import '../../domain/operator.dart';
import 'dps_loadout.dart';
import 'dps_rules.dart';

/// The talents and module effects the damage tool counts: an allow list,
/// read off the operators' descriptions. An entry says that the talent's
/// text gives the bonus without any condition - no chance, no build-up, no
/// place, class or status it depends on. Everything that is not in the list
/// stays out of the numbers, and the page says so.
///
/// The tables cannot tell the two apart: `atk` is the key of "ATK +10%" as
/// well as of "ATK +10% while blocking two enemies". Where a text has an
/// unconditional part and a better one under a condition, only the first
/// counts.

/// What a counted talent or module effect does.
enum DpsBonusKind {
  /// A share of ATK, added to the other ATK bonuses.
  atk,

  /// Points of attack speed.
  speed,

  /// Seconds on the attack interval, before attack speed.
  interval,

  /// A factor on all damage; on physical damage only; on the damage of
  /// skills only.
  damage,
  physicalDamage,
  skillDamage,

  /// A share of DEF, points of DEF, points of RES that do not count.
  ignoredShare,
  ignoredDefense,
  ignoredResistance;

  bool get isFactor =>
      this == damage || this == physicalDamage || this == skillDamage;
}

/// A counted effect with its value at a loadout.
class DpsBonus {
  const DpsBonus(this.kind, this.value, {this.name});

  final DpsBonusKind kind;

  /// In the unit of [kind]: a share (0.1), points, seconds or a factor
  /// (1.1).
  final double value;

  /// The talent's name; null for the trait of a module.
  final String? name;

  @override
  bool operator ==(Object other) =>
      other is DpsBonus &&
      other.kind == kind &&
      other.value == value &&
      other.name == name;

  @override
  int get hashCode => Object.hash(kind, value, name);

  @override
  String toString() => 'DpsBonus(${kind.name}, $value, $name)';
}

/// The counted keys of one talent.
class DpsTalentRule {
  const DpsTalentRule(
    this.group,
    this.keys, {
    this.moduleAdds = false,
    this.moduleCounts = true,
    this.gaps = const {},
  });

  /// `groupKey` of the talent: '1' or '2'.
  final String group;
  final Map<String, DpsBonusKind> keys;

  /// The module's version of the talent holds an addition ("another +4%"),
  /// not the new value.
  final bool moduleAdds;

  /// False when the module's version has the same key for something else.
  final bool moduleCounts;

  /// What else the talent does to all damage without a condition, and the
  /// numbers leave out.
  final Set<DpsGap> gaps;
}

const _atk = {'atk': DpsBonusKind.atk};
const _speed = {'attack_speed': DpsBonusKind.speed};
const _atkAndSpeed = {..._atk, ..._speed};
const _fixedDefense = {'def_penetrate_fixed': DpsBonusKind.ignoredDefense};
const _fixedResistance = {
  'magic_resist_penetrate_fixed': DpsBonusKind.ignoredResistance,
};

/// The counted talents, by operator id.
const dpsTalentRules = <String, List<DpsTalentRule>>{
  'char_010_chen': [DpsTalentRule('2', _atk)],
  'char_1013_chen2': [
    // The keys with [map] are for a map with water.
    DpsTalentRule('2', {
      'chen2_t_2[common].atk': DpsBonusKind.atk,
      'chen2_t_2[common].attack_speed': DpsBonusKind.speed,
    }),
  ],
  'char_1014_nearl2': [
    DpsTalentRule('2', {'def_penetrate': DpsBonusKind.ignoredShare}),
  ],
  'char_1026_gvial2': [DpsTalentRule('1', _atk)],
  'char_103_angel': [DpsTalentRule('1', _speed), DpsTalentRule('2', _atk)],
  'char_1039_thorn2': [DpsTalentRule('1', _atk)],
  // "... and attacks deal Weakness damage."
  'char_1050_chen3': [
    DpsTalentRule('1', _atkAndSpeed, gaps: {DpsGap.damageType}),
  ],
  'char_108_silent': [DpsTalentRule('1', _speed)],
  // The module: "her own ATK another +8%".
  'char_112_siege': [DpsTalentRule('1', _atk, moduleAdds: true)],
  'char_118_yuki': [
    DpsTalentRule('1', {
      'base_attack_time': DpsBonusKind.interval,
      'atk': DpsBonusKind.atk,
    }),
  ],
  'char_120_hibisc': [DpsTalentRule('1', _atk)],
  'char_133_mm': [DpsTalentRule('1', _atkAndSpeed)],
  'char_147_shining': [DpsTalentRule('2', _speed)],
  'char_172_svrash': [DpsTalentRule('1', _atk)],
  'char_180_amgoat': [DpsTalentRule('1', _atk)],
  'char_192_falco': [DpsTalentRule('1', _atk)],
  'char_193_frostl': [
    DpsTalentRule('1', {'base_attack_time': DpsBonusKind.interval}),
  ],
  'char_195_glassb': [DpsTalentRule('1', _speed)],
  'char_197_poca': [DpsTalentRule('2', _atk)],
  'char_208_melan': [DpsTalentRule('1', _atk)],
  'char_210_stward': [DpsTalentRule('1', _atk)],
  'char_211_adnach': [DpsTalentRule('1', _speed)],
  'char_218_cuttle': [DpsTalentRule('1', _speed)],
  'char_235_jesica': [DpsTalentRule('1', _atkAndSpeed)],
  'char_240_wyvern': [DpsTalentRule('1', _atk)],
  'char_258_podego': [DpsTalentRule('1', _atkAndSpeed)],
  'char_260_durnar': [DpsTalentRule('1', _atk)],
  'char_263_skadi': [DpsTalentRule('1', _atk)],
  'char_278_orchid': [DpsTalentRule('1', _speed)],
  'char_279_excu': [DpsTalentRule('1', _fixedDefense)],
  'char_281_popka': [DpsTalentRule('1', _atk)],
  // The module gives a further bonus to allies in range only.
  'char_291_aglina': [DpsTalentRule('1', _speed, moduleCounts: false)],
  'char_294_ayer': [DpsTalentRule('1', _speed)],
  'char_328_cammou': [DpsTalentRule('1', _speed)],
  'char_348_ceylon': [
    // The key with [map] is for a map with water.
    DpsTalentRule('1', {'ceylon_t_1[common].atk': DpsBonusKind.atk}),
  ],
  'char_350_surtr': [DpsTalentRule('1', _fixedResistance)],
  'char_367_swllow': [DpsTalentRule('1', _speed)],
  'char_377_gdglow': [DpsTalentRule('2', _fixedResistance)],
  'char_391_rosmon': [
    DpsTalentRule('1', _fixedDefense),
    DpsTalentRule('2', _atk),
  ],
  'char_4004_pudd': [DpsTalentRule('1', _atk)],
  'char_4009_irene': [DpsTalentRule('2', _atkAndSpeed)],
  'char_4013_kjera': [DpsTalentRule('1', _atk)],
  'char_4032_provs': [DpsTalentRule('1', _atkAndSpeed)],
  'char_4039_horn': [DpsTalentRule('2', _atk)],
  'char_4058_pepe': [DpsTalentRule('2', _atk)],
  'char_4063_quartz': [DpsTalentRule('1', _atk)],
  'char_4102_threye': [DpsTalentRule('1', _atkAndSpeed)],
  'char_4122_grabds': [DpsTalentRule('1', _speed)],
  'char_4125_rdoc': [DpsTalentRule('1', _fixedDefense)],
  'char_4132_ascln': [DpsTalentRule('2', _speed)],
  // The price of a talent that helps others: ATK -5%.
  'char_4163_rosesa': [DpsTalentRule('1', _atk)],
  'char_4185_amoris': [DpsTalentRule('2', _atk)],
  'char_4187_graceb': [DpsTalentRule('1', _atk)],
  'char_4218_aigis': [
    DpsTalentRule('1', {'damage_scale': DpsBonusKind.physicalDamage}),
  ],
  'char_4228_closur': [DpsTalentRule('2', _atk)],
  'char_4236_tmslot': [DpsTalentRule('1', _atk)],
  'char_431_ashlok': [DpsTalentRule('1', _atk)],
};

/// The counted effects a module adds by itself, by module id: a new trait,
/// or a part of a talent the talent did not have before.
const dpsModuleRules = <String, Map<String, DpsBonusKind>>{
  // Trait: "Skill damage +10%."
  'uniequip_002_blkkgt': _traitSkillDamage,
  'uniequip_003_irene': _traitSkillDamage,
  'uniequip_002_tachak': _traitSkillDamage,
  'uniequip_002_bibeak': _traitSkillDamage,
  'uniequip_002_chen': _traitSkillDamage,
  // Talents: "ATK +8%, and when attacking a target with ..."; the ATK is
  // for every target.
  'uniequip_003_blkkgt': _atk,
  'uniequip_002_lisa': _atk,
  // "Physical damage dealt +10%."
  'uniequip_002_hodrer': {'damage_scale': DpsBonusKind.physicalDamage},
  // "All Abyssal Hunters deal +5% damage": she is one.
  'uniequip_002_ghost': {'damage_scale': DpsBonusKind.damage},
  'uniequip_002_texas': {'damage_scale': DpsBonusKind.skillDamage},
};

const _traitSkillDamage = {'damage_scale': DpsBonusKind.skillDamage};

/// The counted effects of modules whose number the game keeps apart from
/// the talent's text, in an entry without one. The snapshots leave those
/// entries out, so the number is the one the text of each module stage says.
const dpsModuleTextRules = <String, (DpsBonusKind, Map<int, double>)>{
  // "Attack speed +5, DEF +5%, and instead of retreating when defeated ...":
  // the keys of the entry with the text are for after the defeat.
  'uniequip_003_horn': (DpsBonusKind.speed, {2: 5, 3: 8}),
  // "Frost and her Welcome Mats ignore 80 DEF."
  'uniequip_002_rfrost': (DpsBonusKind.ignoredDefense, {2: 80, 3: 120}),
};

/// DEF and RES that the trait of a module ignores: no text of a module
/// trait with one of these keys has a condition.
const _traitPenetration = {..._fixedDefense, ..._fixedResistance};

/// Whether [version] of a talent or trait is open at [loadout].
bool _isOpen(OperatorTrait version, DpsLoadout loadout) =>
    version.requiredPotentialRank < loadout.potential &&
    (version.elite < loadout.elite ||
        (version.elite == loadout.elite && version.level <= loadout.level));

/// What the counted talents of [detail] that are open at [loadout] do to
/// the damage without the numbers having it.
Set<DpsGap> dpsTalentGaps(OperatorDetail detail, DpsLoadout loadout) => {
      for (final rule in dpsTalentRules[detail.id] ?? const <DpsTalentRule>[])
        if (detail.talents.any(
          (talent) => talent.groupKey == rule.group && _isOpen(talent, loadout),
        ))
          ...rule.gaps,
    };

/// The counted effects of [detail]'s talents and of [module], at the
/// promotion, level, potential and module stage of [loadout].
List<DpsBonus> dpsBonuses(
  OperatorDetail detail,
  DpsLoadout loadout,
  OperatorModule? module,
) {
  bool open(OperatorTrait version) => _isOpen(version, loadout);

  final parts = module?.battlePhases
          .where((phase) => phase.equipLevel == loadout.moduleStage)
          .firstOrNull
          ?.parts ??
      const <OperatorModuleBattlePart>[];
  final candidates = [
    for (final part in parts) ...part.talentCandidates.where(open),
  ];

  final bonuses = <DpsBonus>[];
  void add(DpsBonusKind kind, double? value, String? name) {
    if (value != null && value != (kind.isFactor ? 1 : 0)) {
      bonuses.add(DpsBonus(kind, value, name: name));
    }
  }

  final rules = dpsTalentRules[detail.id] ?? const <DpsTalentRule>[];
  for (final rule in rules) {
    // The versions stand in the order they open in.
    final talent = detail.talents
        .where((talent) => talent.groupKey == rule.group && open(talent))
        .lastOrNull;
    if (talent == null) {
      continue;
    }
    for (final MapEntry(:key, value: kind) in rule.keys.entries) {
      final own = _valueOf(talent, key);
      // A module's version that does not have the key leaves the value as
      // it is.
      final changed = !rule.moduleCounts
          ? null
          : candidates
              .where((candidate) => candidate.name == talent.name)
              .map((candidate) => _valueOf(candidate, key))
              .nonNulls
              .lastOrNull;
      add(
        kind,
        rule.moduleAdds && changed != null
            ? (own ?? 0) + changed
            : changed ?? own,
        talent.name,
      );
    }
  }

  final own = dpsModuleRules[module?.uniEquipId] ?? const {};
  for (final MapEntry(:key, value: kind) in own.entries) {
    final talent =
        candidates.where((entry) => _valueOf(entry, key) != null).lastOrNull;
    if (talent != null) {
      add(kind, _valueOf(talent, key), talent.name);
    }
  }
  if (dpsModuleTextRules[module?.uniEquipId] case (final kind, final stages)) {
    // Each of these modules changes one talent, whose text has the number.
    if (candidates.lastOrNull case final talent?) {
      add(kind, stages[loadout.moduleStage], talent.name);
    }
  }
  final traits = {
    ..._traitPenetration,
    if (own == _traitSkillDamage) ..._traitSkillDamage,
  };
  for (final MapEntry(:key, value: kind) in traits.entries) {
    double? value;
    for (final part in parts) {
      for (final trait in part.traitCandidates.where(open)) {
        if (_valueOf(trait, key) case final next?) {
          value = math.max(value ?? next, next);
        }
      }
    }
    add(kind, value, null);
  }
  return bonuses;
}

double? _valueOf(OperatorTrait version, String key) => version.blackboard
    .where((entry) => entry.key.toLowerCase() == key)
    .firstOrNull
    ?.value;

/// [bonuses] added up, for the engine.
class DpsBonusTotal {
  DpsBonusTotal(this.bonuses);

  final List<DpsBonus> bonuses;

  double _sum(DpsBonusKind kind) => bonuses
      .where((bonus) => bonus.kind == kind)
      .fold(0, (sum, bonus) => sum + bonus.value);

  double _product(DpsBonusKind kind) => bonuses
      .where((bonus) => bonus.kind == kind)
      .fold(1, (product, bonus) => product * bonus.value);

  late final double atk = _sum(DpsBonusKind.atk);
  late final double speed = _sum(DpsBonusKind.speed);
  late final double interval = _sum(DpsBonusKind.interval);
  late final double ignoredShare = _sum(DpsBonusKind.ignoredShare);
  late final double ignoredDefense = _sum(DpsBonusKind.ignoredDefense);
  late final double ignoredResistance = _sum(DpsBonusKind.ignoredResistance);

  /// The factor on damage of type [damage], dealt by a skill or not.
  /// Healing is no damage.
  double damage(DpsDamage damage, {required bool skill}) {
    if (damage == DpsDamage.heal) {
      return 1;
    }
    return _product(DpsBonusKind.damage) *
        (damage == DpsDamage.physical
            ? _product(DpsBonusKind.physicalDamage)
            : 1) *
        (skill ? _product(DpsBonusKind.skillDamage) : 1);
  }
}
