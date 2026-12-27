import 'package:arknight_nexus/services/dps/dps_engine.dart';
import 'package:arknight_nexus/services/dps/dps_loadout.dart';
import 'package:arknight_nexus/services/dps/dps_rules.dart';
import 'package:arknight_nexus/services/dps/talent_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dps_fixtures.dart';

/// Talents and module effects worked out by hand from `character_table`,
/// `skill_table` and `battle_equip_table` of the Korean server, like the
/// skills in `dps_golden_test.dart`. Last promotion and level, full trust.
void main() {
  DpsLoadout loadout(String operatorId, {String? module, int potential = 1}) =>
      dpsPlainLoadout(dpsTalentOperators[operatorId]!).copyWith(
        moduleId: module,
        moduleStage: 3,
        potential: potential,
      );

  DpsProfile profile(String operatorId, {String? module, int potential = 1}) =>
      dpsProfile(
        dpsTalentOperators[operatorId]!,
        loadout(operatorId, module: module, potential: potential),
        skillIndex: 0,
      )!;

  List<DpsBonus> bonuses(DpsLoadout loadout) {
    final detail = dpsTalentOperators[loadout.operatorId]!;
    return dpsBonuses(detail, loadout, loadout.moduleIn(detail));
  }

  Matcher about(double value) => closeTo(value, value.abs() * 1e-9 + 1e-9);

  test('Exusiai: attack speed and ATK, in attacks and in the skill', () {
    // ATK 540 + 90 = 630, 1.0 s. "Attack speed +12", "ATK and HP +6%".
    final numbers = profile('char_103_angel').against(
      const DpsEnemy(defense: 100),
    );
    // 630 x 1.06 = 667.8 every 1 / 1.12 s.
    expect(numbers.normalDps, about((667.8 - 100) * 1.12));
    // Five shots of 110% every (1.0 - 0.11) / 1.12 s.
    expect(
      numbers.skillDps,
      about((667.8 * 1.1 - 100) * 5 / (0.89 / 1.12)),
    );
  });

  test("a talent's ATK adds to the skill's, it does not multiply it", () {
    // Rosmontis, 688 + 60 = 748, 2.1 s: ATK +8%, "ignores 160 DEF".
    // Skill: ATK +55%, +0.5 s on the interval, two more aftershocks.
    final numbers = profile('char_391_rosmon').against(
      const DpsEnemy(defense: 300),
    );
    // 748 x 1.08 = 807.84, DEF 300 - 160 = 140; the aftershock has half the
    // ATK.
    expect(
      numbers.normalDps,
      about((807.84 - 140 + 403.92 - 140) / 2.1),
    );
    // 748 x (1 + 0.08 + 0.55) = 1219.24.
    expect(
      numbers.skillDps,
      about((1219.24 - 140 + (609.62 - 140) * 3) / 2.6),
    );
  });

  test('Surtr ignores RES, more of it with potential 5', () {
    const enemy = DpsEnemy(resistance: 50);
    // ATK 672 + 100 = 772, 1.25 s, "ignores 20 RES".
    expect(
      profile('char_350_surtr').against(enemy).normalDps,
      about(772 * 0.7 / 1.25),
    );
    // Potential rank 4 adds 28 ATK, rank 5 raises the talent to 22.
    expect(
      profile('char_350_surtr', potential: 5).against(enemy).normalDps,
      about(800 * 0.72 / 1.25),
    );
    expect(
      profile('char_350_surtr', potential: 4).against(enemy).normalDps,
      about(800 * 0.7 / 1.25),
    );
  });

  test('Nearl the Radiant Knight ignores a share of DEF', () {
    // ATK 1064 + 85 = 1149, 1.5 s, "ignores 20% of DEF".
    expect(
      profile('char_1014_nearl2')
          .against(const DpsEnemy(defense: 1000))
          .normalDps,
      about((1149 - 800) / 1.5),
    );
  });

  test('Shirayuki attacks harder and slower', () {
    // ATK 797 + 70 = 867, 2.8 s: "interval slightly longer, ATK +20%"
    // {base_attack_time: 0.2, atk: 0.2}.
    expect(
      profile('char_118_yuki').against(const DpsEnemy()).normalDps,
      about(867 * 1.2 / 3.0),
    );
  });

  test('a module replaces the value of its talent', () {
    // Blessing: ATK +6%, with the module +8%; the other talent stays.
    expect(
      bonuses(loadout('char_103_angel', module: 'uniequip_002_angel')),
      const [
        DpsBonus(DpsBonusKind.speed, 12, name: '쾌속장전'),
        DpsBonus(DpsBonusKind.atk, 0.08, name: '천사의 축복'),
      ],
    );
    // (540 + 90 + 41 of the module) x 1.08.
    expect(
      profile('char_103_angel', module: 'uniequip_002_angel').attack,
      about(671 * 1.08),
    );
  });

  test('a module that says "another +8%" adds to its talent', () {
    // Siege: vanguards ATK +8%; module: "her own ATK another +8%".
    expect(
      bonuses(loadout('char_112_siege', module: 'uniequip_002_siege')),
      const [DpsBonus(DpsBonusKind.atk, 0.16, name: '백수의 왕')],
    );
  });

  test('a module bonus for others in range is not the own one', () {
    // Angelina: everybody's attack speed +7; module: "+5 more in range".
    expect(
      bonuses(loadout('char_291_aglina', module: 'uniequip_003_aglina')),
      const [DpsBonus(DpsBonusKind.speed, 7, name: '가속 필드')],
    );
  });

  test('a talent with a chance is not counted', () {
    // Irene: "50% chance to ignore 50% of DEF" stays out, "attack speed
    // +18" counts. The module adds ATK to that and ignores 70 DEF.
    expect(bonuses(loadout('char_4009_irene')), const [
      DpsBonus(DpsBonusKind.speed, 18, name: '정화의 검'),
    ]);
    expect(
      bonuses(loadout('char_4009_irene', module: 'uniequip_002_irene')),
      const [
        DpsBonus(DpsBonusKind.atk, 0.05, name: '정화의 검'),
        DpsBonus(DpsBonusKind.speed, 18, name: '정화의 검'),
        DpsBonus(DpsBonusKind.ignoredDefense, 70),
      ],
    );
  });

  test('a module that raises skill damage leaves the attacks alone', () {
    // Texas, 500 + 70 + 42 = 612, 1.05 s; module talent "skill damage
    // +15%". Sword Rain: 170% twice, Arts.
    final numbers = profile(
      'char_102_texas',
      module: 'uniequip_002_texas',
    ).against(const DpsEnemy(defense: 100));
    expect(numbers.normalDps, about((612 - 100) / 1.05));
    expect(numbers.activation, about(612 * 1.7 * 2 * 1.15));
  });

  test('a factor on damage applies after DEF', () {
    // Hoederer, 1576 + 80 + 130 = 1786, 2.5 s; module talent "Physical
    // damage dealt +10%".
    final numbers = profile(
      'char_4088_hodrer',
      module: 'uniequip_002_hodrer',
    ).against(const DpsEnemy(defense: 1000));
    expect(numbers.normalDps, about(786 * 1.1 / 2.5));
    expect(numbers.activation, about((1786 * 2.6 - 1000) * 1.1));
  });

  test('the part of a talent that needs a map is left out', () {
    // Ch'en the Holungday: "attack speed +8, +12 on a map with water".
    expect(bonuses(loadout('char_1013_chen2')), const [
      DpsBonus(DpsBonusKind.speed, 8, name: '휴일의 여운'),
    ]);
    expect(
      bonuses(loadout('char_1013_chen2', module: 'uniequip_003_chen2')),
      const [
        DpsBonus(DpsBonusKind.atk, 0.15, name: '휴일의 여운'),
        DpsBonus(DpsBonusKind.speed, 12, name: '휴일의 여운'),
      ],
    );
  });

  test('a module text counts up to its condition', () {
    // Horn: "attack speed +8, DEF +8%; does not retreat when defeated, but
    // ... attack speed +22". Only the first is there from the start.
    List<DpsBonus> at(int stage) => bonuses(
          loadout('char_4039_horn', module: 'uniequip_003_horn')
              .copyWith(moduleStage: stage),
        );
    const own = DpsBonus(DpsBonusKind.atk, 0.2, name: '군사 요새');
    expect(at(1), const [own]);
    expect(at(2), const [own, DpsBonus(DpsBonusKind.speed, 5, name: '혈전')]);
    expect(at(3), const [own, DpsBonus(DpsBonusKind.speed, 8, name: '혈전')]);
    expect(bonuses(loadout('char_4039_horn')), const [own]);
    // (936 + 70 + 120 of the module) x 1.2 = 1351.2 every 2.8 / 1.08 s.
    final numbers = profile('char_4039_horn', module: 'uniequip_003_horn')
        .against(const DpsEnemy());
    expect(numbers.normalDps, about(1351.2 * 1.08 / 2.8));
    expect(numbers.activation, about(1351.2 * 2.8));
  });

  test("a module's DEF ignore goes for attacks and traps", () {
    // Frost, 529 + 40 + 47 = 616, 0.85 s; "she and her mats ignore 120 DEF".
    final skill = profile('char_458_rfrost', module: 'uniequip_002_rfrost');
    expect(skill.bonuses, const [
      DpsBonus(DpsBonusKind.ignoredDefense, 120, name: '전술 함정'),
    ]);
    final numbers = skill.against(const DpsEnemy(defense: 200));
    expect(numbers.normalDps, about((616 - 80) / 0.85));
    expect(numbers.activation, about(616 * 3.5 - 80));
  });

  test("Ch'en the Dawnstreak: says that the damage type changes", () {
    // 670 + 100 = 770, 1.25 s: "ATK +13%, attack speed +13, and attacks deal
    // Weakness damage". The tables do not say by which DEF and RES.
    final skill = profile('char_1050_chen3');
    expect(skill.gaps, {DpsGap.damageType});
    expect(skill.isComplete, isFalse);
    expect(
      skill.against(const DpsEnemy(resistance: 90)).normalDps,
      about(770 * 1.13 * 0.1 / (1.25 / 1.13)),
    );
    // Without a skill as well, and not before the talent opens.
    final detail = dpsTalentOperators['char_1050_chen3']!;
    DpsProfile at(int elite, int? skill) => dpsProfile(
          detail,
          loadout('char_1050_chen3').copyWith(elite: elite, level: 1),
          skillIndex: skill,
        )!;
    expect(at(1, null).gaps, {DpsGap.damageType});
    expect(at(0, 0).gaps, isEmpty);
  });

  test('promotion and level open the versions of a talent', () {
    final detail = dpsTalentOperators['char_103_angel']!;
    List<DpsBonus> at(int elite) => dpsBonuses(
          detail,
          loadout('char_103_angel').copyWith(elite: elite, level: 1),
          null,
        );
    expect(at(0), isEmpty);
    expect(at(1), const [DpsBonus(DpsBonusKind.speed, 6, name: '쾌속장전')]);
    expect(at(2), hasLength(2));
  });

  test('a factor of 1 and a bonus of 0 are no bonus', () {
    // Irene's talent has {atk: 0} until the module sets it.
    expect(
      bonuses(loadout('char_4009_irene'))
          .where((bonus) => bonus.kind == DpsBonusKind.atk),
      isEmpty,
    );
  });

  test('damage factors go by type and by where the damage comes from', () {
    final total = DpsBonusTotal(const [
      DpsBonus(DpsBonusKind.damage, 1.05),
      DpsBonus(DpsBonusKind.physicalDamage, 1.1),
      DpsBonus(DpsBonusKind.skillDamage, 1.15),
    ]);
    expect(total.damage(DpsDamage.physical, skill: false), about(1.05 * 1.1));
    expect(total.damage(DpsDamage.arts, skill: false), about(1.05));
    expect(total.damage(DpsDamage.trueDamage, skill: true), about(1.05 * 1.15));
  });

  test('every rule names a talent group and at least one key', () {
    for (final MapEntry(:key, :value) in dpsTalentRules.entries) {
      expect(value, isNotEmpty, reason: key);
      for (final rule in value) {
        expect(rule.group, anyOf('1', '2'), reason: key);
        expect(rule.keys, isNotEmpty, reason: key);
      }
      expect(
        {for (final rule in value) rule.group},
        hasLength(value.length),
        reason: key,
      );
    }
  });
}
