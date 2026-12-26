import 'package:arknight_nexus/services/dps/dps_engine.dart';
import 'package:arknight_nexus/services/dps/dps_loadout.dart';
import 'package:arknight_nexus/services/dps/dps_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dps_fixtures.dart';

/// Skills worked out by hand from the raw tables of the Korean server:
/// `character_table` (ATK at the last level + ATK from trust, attack
/// interval, block) and `skill_table` (blackboard, SP, duration at the last
/// level) next to the skill's text. The arithmetic stands in each test, so
/// that a changed rule shows which step it changed.
///
/// All are at their last promotion and level with full trust, no potential
/// and no module.
void main() {
  /// The row of [operatorId]'s skill [skill] in the fixture.
  DpsProfile profile(
    String operatorId, {
    int skill = 0,
    bool traitBonus = true,
  }) {
    final detail = dpsOperators[operatorId]!;
    return dpsProfile(
      detail,
      dpsPlainLoadout(detail).copyWith(traitBonus: traitBonus),
      skillIndex: skill,
    )!;
  }

  Matcher about(double value) => closeTo(value, value.abs() * 1e-9 + 1e-9);

  test('Exusiai, Overloading Mode (marksman): five shots per attack', () {
    // ATK 540 + 90 = 630, interval 1.0 s.
    // {attack@atk_scale: 1.1, attack@times: 5, base_attack_time: -0.11},
    // 30 SP over time, 15 s.
    final numbers = profile('char_103_angel').against(
      const DpsEnemy(defense: 500, hp: 10000),
    );
    // 630 - 500 = 130 per attack and second; 10000 / 130 = 76.9.
    expect(numbers.normalDps, about(130));
    expect(numbers.normalHitsToKill, 77);
    // (630 x 1.1 - 500) x 5 = 193 x 5 = 965, every 1.0 - 0.11 = 0.89 s.
    expect(numbers.skillDps, about(965 / 0.89));
    expect(numbers.activation, about(965 / 0.89 * 15));
    // 30 s of attacks, then the skill.
    expect(numbers.average, about((130 * 30 + 965 / 0.89 * 15) / 45));
    // 10000 / 965 = 10.4.
    expect(numbers.skillHitsToKill, 11);
  });

  test('SilverAsh, Truesilver Slash (lord): six targets, no range penalty', () {
    // ATK 713 + 50 = 763, 1.3 s. {def: -0.7, atk: 2.0, attack@max_target: 6},
    // 90 SP over time, 30 s.
    const enemy = DpsEnemy(defense: 800, count: 5);
    final melee = profile('char_172_svrash').against(enemy);
    // 763 - 800 < 0, so 5% of 763 = 38.15.
    expect(melee.normalDps, about(38.15 / 1.3));
    // (763 x 3 - 800) x 5 = 1489 x 5 = 7445 each 1.3 s.
    expect(melee.skillDps, about(7445 / 1.3));
    expect(melee.activation, about(7445 / 1.3 * 30));
    expect(
      melee.average,
      about((38.15 / 1.3 * 90 + 7445 / 1.3 * 30) / 120),
    );

    // In ranged attacks 80% (trait); the skill's text lifts that.
    final ranged = profile('char_172_svrash', traitBonus: false).against(enemy);
    expect(ranged.normalDps, about(763 * 0.8 * 0.05 / 1.3));
    expect(ranged.skillDps, melee.skillDps);
  });

  test('Surtr, Twilight (arts fighter): lasts until she falls', () {
    // ATK 672 + 100 = 772, 1.25 s. {atk: 3.3, attack@max_target: 4}, no end.
    final numbers = profile('char_350_surtr').against(
      const DpsEnemy(resistance: 30, count: 3, hp: 20000),
    );
    // 772 x 4.3 x 0.7 = 2323.72 to each of 3.
    expect(numbers.skillDps, about(2323.72 * 3 / 1.25));
    expect(numbers.activation, isNull);
    expect(numbers.average, numbers.skillDps);
    // 20000 / 2323.72 = 8.6.
    expect(numbers.skillHitsToKill, 9);
  });

  test('Amiya, Chimera (core caster): true damage, once', () {
    // ATK 612 + 70 = 682, 1.6 s. {atk: 2.3}, 30 s; "after the skill ends,
    // Amiya is forced to retreat".
    final numbers = profile('char_002_amiya').against(
      const DpsEnemy(defense: 3000, resistance: 50),
    );
    expect(numbers.normalDps, about(682 * 0.5 / 1.6));
    expect(numbers.skillDps, about(682 * 3.3 / 1.6));
    expect(numbers.activation, about(682 * 3.3 / 1.6 * 30));
    expect(numbers.average, isNull);
  });

  test('Eyjafjalla, Volcano (core caster): 1.1 s off the interval', () {
    // ATK 645 + 90 = 735, 1.6 s. {atk: 1.3, base_attack_time: -1.1,
    // attack@max_target: 6}, 80 SP over time, 15 s.
    final numbers = profile('char_180_amgoat', skill: 1).against(
      const DpsEnemy(resistance: 20, count: 2),
    );
    // 735 x 0.8 = 588; 735 x 2.3 x 0.8 = 1352.4 to each of 2, every 0.5 s.
    expect(numbers.normalDps, about(588 / 1.6));
    expect(numbers.skillDps, about(1352.4 * 2 / 0.5));
    expect(numbers.activation, about(1352.4 * 2 / 0.5 * 15));
    expect(
      numbers.average,
      about((588 / 1.6 * 80 + 1352.4 * 2 / 0.5 * 15) / 95),
    );
  });

  test('Eyjafjalla, Ignition (core caster): the target takes both halves', () {
    // {atk_scale: 1.85, atk_scale_2: 1.85, magic_resistance: -0.25}, 5 SP
    // over time, instant. "370% to the target, half of that around it."
    final skill = profile('char_180_amgoat');
    final numbers = skill.against(
      const DpsEnemy(resistance: 20, count: 3, hp: 5000),
    );
    // 735 x 1.85 x 0.8 = 1087.8: twice to the target, once to 2 others.
    expect(numbers.activation, about(1087.8 * 4));
    expect(numbers.skillDps, isNull);
    // One use every 5 s in place of one attack.
    expect(
      numbers.average,
      about((588 / 1.6 * (5 - 1.6) + 1087.8 * 4) / 5),
    );
    // 5000 / 2175.6 = 2.3 uses.
    expect(numbers.skillHitsToKill, 3);
    expect(skill.gaps, {DpsGap.weakens});
  });

  test("Ch'en, Chi Xiao - Unsheath (swordmaster): two damage types", () {
    // ATK 610 + 50 = 660, 1.3 s, two hits an attack. {atk_scale: 5,
    // max_target: 7}, 20 SP from attacks. "Physical and Arts damage each."
    final numbers = profile('char_010_chen').against(
      const DpsEnemy(defense: 300, resistance: 40, count: 3, hp: 10000),
    );
    // (660 - 300) x 2 = 720.
    expect(numbers.normalDps, about(720 / 1.3));
    // 3300 - 300 = 3000 and 3300 x 0.6 = 1980, to 3.
    expect(numbers.activation, about(4980.0 * 3));
    // 20 attacks and the skill in the time of 21 attacks.
    expect(numbers.average, about((720 * 20 + 4980 * 3) / (21 * 1.3)));
    expect(numbers.skillHitsToKill, 3);
  });

  test('Ifrit, Scorched Earth (blast caster): damage every second', () {
    // ATK 870 + 110 = 980, 2.9 s, all in range. {atk_scale: 1.4,
    // magic_resistance: -20}, 28 SP over time, 20 s, stops attacking.
    final skill = profile('char_134_ifrit');
    final numbers = skill.against(const DpsEnemy(resistance: 50, count: 2));
    // 980 x 1.4 x 0.5 = 686 to each of 2 a second.
    expect(numbers.skillDps, about(1372));
    expect(numbers.activation, about(27440));
    // 980 x 0.5 x 2 = 980 an attack.
    expect(numbers.average, about((980 / 2.9 * 28 + 27440) / 48));
    // That RES falls by 20 is not in the number.
    expect(skill.gaps, {DpsGap.weakens});
  });

  test('Mint, Wind Whispers (phalanx caster): Arts to all, skill only', () {
    // ATK 732 + 75 = 807, 2.0 s. {attack@atk_scale: 1.6}, 20 SP over time,
    // 20 s. The branch table says NONE for the damage type.
    final skill = profile('char_388_mint');
    final numbers = skill.against(const DpsEnemy(resistance: 25, count: 4));
    expect(skill.attacksNormally, isFalse);
    expect(numbers.normalDps, isNull);
    expect(numbers.normalHitsToKill, isNull);
    // 807 x 1.6 x 0.75 = 968.4 to each of 4.
    expect(numbers.skillDps, about(968.4 * 4 / 2));
    expect(numbers.average, about(968.4 * 4 / 2 * 20 / 40));
    expect(skill.isComplete, isTrue);
  });

  test('Mint, Swirling Vortex: the opening blow comes on top', () {
    // {attack@atk_scale: 1.3, atk_scale: 3.0}, 25 SP over time, 20 s.
    final numbers = profile('char_388_mint', skill: 1).against(
      const DpsEnemy(count: 2),
    );
    // Ten attacks of 807 x 1.3 = 1049.1 and one of 807 x 3 = 2421, to 2.
    expect(numbers.activation, about((1049.1 * 10 + 2421) * 2));
    expect(numbers.skillDps, about((1049.1 * 10 + 2421) * 2 / 20));
  });

  test('Angelina, Arcane Staff - Anti-Gravity Mode (decel binder)', () {
    // ATK 542 + 75 = 617, 1.9 s. {atk: 1.5, attack@max_target: 5}, 25 SP
    // over time, 25 s. "Does not attack while the skill is off."
    final numbers = profile('char_291_aglina').against(
      const DpsEnemy(resistance: 10, count: 6),
    );
    expect(numbers.normalDps, isNull);
    // 617 x 2.5 x 0.9 = 1388.25 to 5 of the 6.
    expect(numbers.skillDps, about(1388.25 * 5 / 1.9));
    expect(numbers.average, about(1388.25 * 5 / 1.9 / 2));
  });

  test('Leizi, Thunderclap (chain caster): jumps lose nothing', () {
    // ATK 635 + 75 = 710, 2.3 s, 4 targets at Elite 2 (trait). {atk: 1.5},
    // 80 SP over time, 35 s.
    final numbers = profile('char_306_leizi').against(
      const DpsEnemy(count: 5),
    );
    // 1 + 0.85 + 0.85^2 + 0.85^3 = 3.186625.
    expect(numbers.normalDps, about(710 * 3.186625 / 2.3));
    // 710 x 2.5 = 1775 to each of 4.
    expect(numbers.skillDps, about(7100 / 2.3));
    expect(
      numbers.average,
      about((710 * 3.186625 / 2.3 * 80 + 7100 / 2.3 * 35) / 115),
    );
  });

  test('Texas, Sword Rain (pioneer): Arts, twice, all around', () {
    // ATK 500 + 70 = 570, 1.05 s. {atk_scale: 1.7}, 40 SP over time.
    final numbers = profile('char_102_texas').against(
      const DpsEnemy(defense: 300, resistance: 20, count: 3),
    );
    expect(numbers.normalDps, about(270 / 1.05));
    // 570 x 1.7 x 0.8 = 775.2, twice, to 3.
    expect(numbers.activation, about(775.2 * 6));
    expect(
      numbers.average,
      about((270 / 1.05 * (40 - 1.05) + 775.2 * 6) / 40),
    );
  });

  test('Hoshiguma, Saw of Strength (protector): all in front', () {
    // ATK 430 + 60 = 490, 1.2 s. {atk: 1.4}, 50 SP over time, 25 s.
    final numbers = profile('char_136_hsguma').against(
      const DpsEnemy(defense: 400, count: 3),
    );
    // 490 - 400 = 90 to one; 490 x 2.4 - 400 = 776 to 3.
    expect(numbers.normalDps, about(75));
    expect(numbers.skillDps, about(1940));
    expect(numbers.average, about((75 * 50 + 1940 * 25) / 75));
  });

  test('Rosmontis, Nociceptor Inhibition (flinger): three aftershocks', () {
    // ATK 688 + 60 = 748, 2.1 s; each attack has an aftershock of 50%.
    // {base_attack_time: 0.5, atk: 0.55, add_times: 2}, 30 SP over time,
    // 40 s.
    final numbers = profile('char_391_rosmon').against(
      const DpsEnemy(defense: 200, count: 2),
    );
    // (748 - 200) + (374 - 200) = 722, to 2.
    expect(numbers.normalDps, about(1444 / 2.1));
    // 748 x 1.55 = 1159.4: 959.4 + 3 x (579.7 - 200) = 2098.5, to 2.
    expect(numbers.skillDps, about(4197 / 2.6));
    expect(
      numbers.average,
      about((1444 / 2.1 * 30 + 4197 / 2.6 * 40) / 70),
    );
  });

  test('Mlynar, Unvoiced Anger (liberator): the trait at its full +200%', () {
    // ATK 355 + 30 = 385, 1.2 s, no attacks without a skill.
    // {attack@atk_scale: 2.0}, 30 SP over time, 30 s.
    final numbers = profile('char_4064_mlynar').against(
      const DpsEnemy(defense: 500, count: 2),
    );
    expect(numbers.normalDps, isNull);
    // 385 x 3 x 2 - 500 = 1810 to one.
    expect(numbers.skillDps, about(1810 / 1.2));
    expect(numbers.average, about(1810 / 1.2 / 2));
  });

  test('Goldenglow, Surging Current (mech-accord): one more drone', () {
    // ATK 331 + 60 = 391, 1.3 s; a drone grows to 110% (trait).
    // {atk: 0.6, attack@cnt: 1}, no end.
    final numbers = profile('char_377_gdglow').against(
      const DpsEnemy(resistance: 20),
    );
    // 391 x 0.8 x (1 + 1.1).
    expect(numbers.normalDps, about(391 * 0.8 * 2.1 / 1.3));
    // 391 x 1.6 x 0.8 x (1 + 2 x 1.1).
    expect(numbers.skillDps, about(391 * 1.6 * 0.8 * 3.2 / 1.3));
  });

  test('Kroos, Double Tap (marksman): every fifth attack', () {
    // Elite 1, level 55: ATK 375 + 50 = 425, 1.0 s. {atk_scale: 1.4,
    // times: 2}, 4 SP from attacks.
    final numbers = profile('char_124_kroos').against(
      const DpsEnemy(defense: 200),
    );
    // (595 - 200) x 2 = 790.
    expect(numbers.activation, about(790));
    expect(numbers.average, about((225 * 4 + 790) / 5));
  });

  test("Typhon, 'Eternal Hunt' (besieger): ammunition", () {
    // ATK 1045 + 110 = 1155, 2.4 s. {base_attack_time: 3.1,
    // attack@s3_atk_scale: 1.75, attack@s3_max_hit_num: 5,
    // attack@s3_trigger_time: 10}, 40 SP over time.
    final skill = profile('char_2012_typhon');
    final numbers = skill.against(const DpsEnemy(defense: 700));
    expect(skill.shots, 10);
    expect(skill.seconds, about(55));
    // (1155 x 1.75 - 700) x 5 = 6606.25 every 5.5 s, ten times.
    expect(numbers.skillDps, about(6606.25 / 5.5));
    expect(numbers.activation, about(66062.5));
    expect(numbers.average, about((455 / 2.4 * 40 + 66062.5) / 95));
  });

  test('Savage, Power Strike β (centurion): as many as she blocks', () {
    // ATK 705, no ATK from trust, 1.2 s, blocks 3. {atk_scale: 2.3}, 3 SP
    // from attacks.
    final numbers = profile('char_230_savage').against(
      const DpsEnemy(defense: 400, count: 5),
    );
    expect(numbers.normalDps, about(305 * 3 / 1.2));
    // 705 x 2.3 - 400 = 1221.5 to 3.
    expect(numbers.activation, about(3664.5));
    expect(numbers.average, about((915 * 3 + 3664.5) / 4.8));
  });

  test('Zima the Raging Tide, Never Bow (hammer)', () {
    // ATK 1262 + 50 = 1312, 1.8 s; the others around take half the ATK.
    // {atk: 0.5, attack_speed: 50}, 30 SP over time, 30 s.
    final numbers = profile('char_1051_headb2').against(
      const DpsEnemy(defense: 500, count: 3),
    );
    // (1312 - 500) + 2 x (656 - 500) = 1124.
    expect(numbers.normalDps, about(1124 / 1.8));
    // 1968 - 500 + 2 x (984 - 500) = 2436, every 1.8 / 1.5 = 1.2 s.
    expect(numbers.skillDps, about(2030));
    expect(numbers.average, about((1124 / 1.8 + 2030) / 2));
  });

  test('Ebenholz, Quickening Presto (mystic caster): the interval x 0.17', () {
    // ATK 1400 + 150 = 1550, 3.0 s. {base_attack_time: 0.17,
    // attack@atk_scale: 0.5}, 15 SP over time, 5 s. "The attack interval is
    // greatly reduced" with a positive value: a factor.
    final numbers = profile('char_4046_ebnhlz').against(
      const DpsEnemy(resistance: 50),
    );
    expect(numbers.normalDps, about(775 / 3));
    expect(numbers.skillDps, about(387.5 / 0.51));
    expect(numbers.average, about((775 / 3 * 15 + 387.5 / 0.51 * 5) / 20));
  });

  test('no damage in a skill that stops the attacks', () {
    // Cuora, Shell Defense: ATK 365, no ATK from trust, 1.2 s, 40 SP over
    // time, 30 s. Heavyrain: 378, 1.2 s, 40 SP, 20 s. Utage, Space Out:
    // 693 + 30 = 723, 1.2 s, 15 SP, 8 s. "Stops attacking" is in each text
    // and in no key.
    for (final (id, attack, charge, seconds) in [
      ('char_150_snakek', 365, 40, 30),
      ('char_304_zebra', 378, 40, 20),
      ('char_337_utage', 723, 15, 8),
    ]) {
      final skill = profile(id);
      final numbers = skill.against(const DpsEnemy(defense: 100));
      final normal = (attack - 100) / 1.2;
      expect(numbers.normalDps, about(normal), reason: id);
      expect(skill.skillDealsDamage, isFalse, reason: id);
      expect(numbers.skillDps, isNull, reason: id);
      expect(numbers.activation, isNull, reason: id);
      expect(numbers.skillHitsToKill, isNull, reason: id);
      expect(
        numbers.average,
        about(normal * charge / (charge + seconds)),
        reason: id,
      );
    }
  });

  test('Grain Buds, Hometown Lullaby (decel binder): 5 s without attacks', () {
    // ATK 525 + 65 = 590, 1.9 s. {max_target: 3, sleep: 5,
    // attack_speed: 130}, 25 SP over time, 15 s. "Stops attacking" for the
    // sleep, then faster attacks on three.
    final numbers = profile('char_4122_grabds').against(
      const DpsEnemy(resistance: 10, count: 5),
    );
    // 590 x 0.9 = 531 to each of 3, for 10 s, every 1.9 / 2.3 s.
    const activation = 531 * 3 * 10 / (1.9 / 2.3);
    expect(numbers.activation, about(activation));
    expect(numbers.skillDps, about(activation / 15));
    expect(numbers.average, about((531 / 1.9 * 25 + activation) / 40));
  });

  test('Aurora, Homeland Protector (duelist): stunned for 5 s afterwards', () {
    // ATK 901 + 55 = 956, 1.6 s. {stun: 5}, 20 SP over time, 30 s.
    final numbers = profile('char_422_aurora').against(
      const DpsEnemy(defense: 156),
    );
    // 800 / 1.6 = 500 with and without the skill, but none for 5 of 50 s.
    expect(numbers.skillDps, about(500));
    expect(numbers.average, about(450));
  });

  test('Aphris, The Essence of Chaos (blast caster): 3 s before the ammunition',
      () {
    // ATK 876 + 110 = 986, 2.9 s, all in range. {charge_time: 3, atk: 1.45,
    // attack@atk_scale: 2, base_attack_time: -1.1,
    // attack@trigger_time: 20}, 40 SP over time.
    final skill = profile('char_4229_aphris');
    final numbers = skill.against(const DpsEnemy(count: 2));
    // 3 s and 20 attacks of 1.8 s.
    expect(skill.shots, 20);
    expect(skill.seconds, about(39));
    // 986 x 2.45 x 2 = 4831.4 to each of 2.
    expect(numbers.activation, about(4831.4 * 2 * 20));
    expect(numbers.skillDps, about(4831.4 * 2 * 20 / 39));
    expect(
      numbers.average,
      about((986 * 2 / 2.9 * 40 + 4831.4 * 2 * 20) / 79),
    );
  });

  test('the trait counts for all enemies when the skill says so', () {
    // "Attacks apply the trait to all enemies within range", 150%, whether
    // or not normal attacks are taken to hit the front row.
    const enemy = DpsEnemy(defense: 500, count: 2);
    // Ch'en the Holungday: ATK 773 + 80 = 853, 2.3 s. {atk: 1}: 853 x 2 x
    // 1.5 - 500 = 2059 to each of 2; four attacks, or 32 rounds in 16
    // attacks that hit twice.
    // Executor: ATK 720 + 65 = 785, 2.3 s. {atk: 0.7}, 35 s: 785 x 1.7 x
    // 1.5 - 500 = 1501.75.
    for (final (id, skill, attack, activation) in [
      ('char_1013_chen2', 0, 853, 2059.0 * 2 * 4),
      ('char_1013_chen2', 1, 853, 2059.0 * 2 * 2 * 16),
      ('char_279_excu', 0, 785, 1501.75 * 2 / 2.3 * 35),
    ]) {
      for (final traitBonus in [true, false]) {
        final numbers =
            profile(id, skill: skill, traitBonus: traitBonus).against(enemy);
        expect(
          numbers.normalDps,
          about((attack * (traitBonus ? 1.5 : 1) - 500) * 2 / 2.3),
          reason: '$id $traitBonus',
        );
        expect(numbers.activation, about(activation), reason: '$id $skill');
      }
    }
  });

  test('Meteor, Armor Breaker (marksman): says that DEF -35% is left out', () {
    // ATK 465 + 65 = 530, 1.0 s. {atk_scale: 1.8, def: -0.35}, 4 SP from
    // attacks.
    final skill = profile('char_126_shotst');
    // 530 x 1.8 - 400 = 554, with the DEF as it was.
    expect(
      skill.against(const DpsEnemy(defense: 400)).activation,
      about(554),
    );
    expect(skill.gaps, {DpsGap.weakens});
    // The DEF that SilverAsh gives up is his own.
    expect(profile('char_172_svrash').isComplete, isTrue);
  });
}
