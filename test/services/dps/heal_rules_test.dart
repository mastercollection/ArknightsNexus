import 'package:arknight_nexus/services/dps/dps_engine.dart';
import 'package:arknight_nexus/services/dps/dps_loadout.dart';
import 'package:arknight_nexus/services/dps/dps_rules.dart';
import 'package:arknight_nexus/services/dps/heal_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dps_fixtures.dart';

/// Healing worked out by hand from the tables of the Korean server, like the
/// damage in `dps_golden_test.dart`: last promotion and level, full trust,
/// no potential, no module.
void main() {
  DpsProfile profile(
    String operatorId, {
    int? skill = 0,
    bool traitBonus = true,
  }) {
    final detail = dpsHealers[operatorId]!;
    return dpsHealProfile(
      detail,
      dpsPlainLoadout(detail).copyWith(traitBonus: traitBonus),
      skillIndex: skill,
    )!;
  }

  DpsNumbers numbers(
    String operatorId, {
    int? skill = 0,
    int allies = 1,
    DpsEnemy enemy = const DpsEnemy(),
    bool traitBonus = true,
  }) =>
      profile(operatorId, skill: skill, traitBonus: traitBonus)
          .against(enemy, allies: allies);

  Matcher about(double value) => closeTo(value, value.abs() * 1e-9 + 1e-9);

  test('Shining, Creed (physician): one ally, with her attack speed', () {
    // ATK 530 + 80 = 610, 2.85 s, talent "attack speed +10".
    // {atk: 0.8, attack_speed: 20}, 40 SP over time, 20 s.
    final result = numbers('char_147_shining', allies: 4);
    expect(result.normalDps, about(610 / (2.85 / 1.1)));
    expect(result.skillDps, about(610 * 1.8 / (2.85 / 1.3)));
    expect(result.activation, about(610 * 1.8 / (2.85 / 1.3) * 20));
    expect(
      result.average,
      about(
        (610 / (2.85 / 1.1) * 40 + 610 * 1.8 / (2.85 / 1.3) * 20) / 60,
      ),
    );
    // Nothing to kill.
    expect(result.normalHitsToKill, isNull);
    expect(result.skillHitsToKill, isNull);
  });

  test('Shining, Auto-Protect: the heal counts, the barrier is named', () {
    final skill = profile('char_147_shining', skill: 1);
    expect(skill.against(const DpsEnemy()).activation, about(610));
    expect(skill.gaps, {DpsGap.barrier});
  });

  test('Ptilopsis, Enkephalin (multi-target): three allies at once', () {
    // ATK 335 + 55 = 390, 2.85 - 2.1 = 0.75 s.
    final five = numbers('char_128_plosis', allies: 5);
    expect(five.normalDps, about(390 * 3 / 2.85));
    expect(five.skillDps, about(390 * 3 / 0.75));
    expect(
      numbers('char_128_plosis', allies: 2).skillDps,
      about(390 * 2 / 0.75),
    );
  });

  test('Breeze, Focused Medicine: one ally, half for those around', () {
    // ATK 343 + 30 = 373; {atk: 2.5, attack@scale: 0.5}.
    expect(
      numbers('char_275_breeze', allies: 4).skillDps,
      about(373 * 3.5 * (1 + 0.5 * 3) / 2.85),
    );
  });

  test('Lumen (therapist): 80% for distant targets', () {
    // ATK 540 + 45 = 585. "55% of the ATK every second for 5 s, for the
    // target and the allies around it."
    final near = numbers('char_4042_lumen', allies: 2);
    expect(near.normalDps, about(585 / 2.85));
    expect(near.activation, about(585 * 0.55 * 5 * 2));
    final far = numbers('char_4042_lumen', allies: 2, traitBonus: false);
    expect(far.normalDps, about(585 * 0.8 / 2.85));
    // Second skill: 260% to three allies.
    expect(
      numbers('char_4042_lumen', skill: 1, allies: 5).activation,
      about(585 * 2.6 * 3),
    );
  });

  test('Papyrus (chain healer): 25% less with each jump', () {
    // ATK 440 + 60 = 500, three allies: 1 + 0.75 + 0.5625 = 2.3125.
    expect(
      numbers('char_4139_papyrs', allies: 6).normalDps,
      about(500 * 2.3125 / 2.85),
    );
    expect(
      numbers('char_4139_papyrs', allies: 6).activation,
      about(500 * 2 * 2.3125),
    );
    // Second skill: one more jump, + 0.421875; ATK +50%, 2.85 - 1.1 s.
    expect(
      numbers('char_4139_papyrs', skill: 1, allies: 6).skillDps,
      about(750 * 2.734375 / 1.75),
    );
    // No ally to jump to.
    expect(
      numbers('char_4139_papyrs', skill: 1).skillDps,
      about(750 / 1.75),
    );
  });

  test('Reed the Flame Shadow (incantation medic): half of the damage', () {
    // ATK 550 + 50 = 600, 1.6 s, Arts damage, so RES counts.
    const enemy = DpsEnemy(resistance: 40, count: 3);
    final skill = profile('char_1020_reed2', skill: 1);
    expect(skill.healsByDamage, isTrue);
    expect(skill.healShare, 0.5);
    final result = skill.against(enemy, allies: 3);
    // 600 x 0.6 x 0.5 = 180 for one ally.
    expect(result.normalDps, about(180 / 1.6));
    // {[switch_mode].atk: 0.6, max_target: 2}: two enemies, each heals.
    expect(result.skillDps, about(180 * 1.6 * 2 / 1.6));
  });

  test("Reed's fireballs heal only those who carry them, two at most", () {
    // Attacks go on, 300 / 1.6 = 187.5; the fireballs deal 240% every 1.5 s
    // and half of it, 480 a second, goes "only to that ally".
    expect(numbers('char_1020_reed2').skillDps, about(187.5 + 480));
    expect(numbers('char_1020_reed2').activation, about((187.5 + 480) * 20));
    expect(
      numbers('char_1020_reed2', allies: 2).skillDps,
      about(187.5 + 480 * 2),
    );
    expect(
      numbers('char_1020_reed2', allies: 5).skillDps,
      about(187.5 + 480 * 2),
    );
  });

  test('Swire the Elegant Wit heals with a coin: an amount, no rate', () {
    // ATK 810 + 55 = 865; "heals a unit with less than 70% HP for 80%". What
    // the coins cost in time is not in the skill.
    final result = numbers('char_1033_swire2', allies: 3);
    expect(result.normalDps, isNull);
    expect(result.activation, about(692));
    expect(result.average, isNull);
    expect(profile('char_1033_swire2').gaps, isEmpty);
  });

  test('Nearl (guardian) heals only with her skills', () {
    // ATK 462 + 40 = 502. First: 180%, 4 SP over time.
    final first = numbers('char_148_nearl', allies: 3);
    expect(first.normalDps, isNull);
    expect(first.activation, about(502 * 1.8));
    expect(first.average, about(502 * 1.8 / 4));
    // Second: ATK +80%, 1.2 + 1.3 = 2.5 s, 40 s of 40 SP.
    final second = numbers('char_148_nearl', skill: 1);
    expect(second.skillDps, about(502 * 1.8 / 2.5));
    expect(second.average, about(502 * 1.8 / 2.5 / 2));
  });

  test('Gummy cooks for 10 of the 30 seconds', () {
    // ATK 435, +80%, 2.5 s.
    final result = numbers('char_196_sunbr');
    expect(result.activation, about(435 * 1.8 / 2.5 * 20));
    expect(result.skillDps, about(435 * 1.8 / 2.5 * 20 / 30));
  });

  test('Perfumer the Distilled (blessing): 75% in attacks, all of a burst', () {
    // ATK 420 + 50 = 470. "Heals for 500% of the ATK", 9 SP.
    final first = numbers('char_1022_flwr2', allies: 2);
    expect(first.normalDps, isNull);
    expect(first.activation, about(470 * 5));
    // Second: passive, attack speed +50.
    final second = numbers('char_1022_flwr2', skill: 1);
    expect(second.skillDps, about(470 * 0.75 / (1.6 / 1.5)));
    expect(second.activation, isNull);
  });

  test('Skadi the Corrupting Heart (bard): everybody, every second', () {
    // ATK 368 + 50 = 418, 10%.
    final first = numbers('char_1012_skadi2', allies: 4);
    expect(first.normalDps, about(41.8 * 4));
    expect(first.skillDps, about(418 * 0.8 * 4));
    // The second gives others 60% of her ATK; hers stays.
    expect(
      numbers('char_1012_skadi2', skill: 1, allies: 4).skillDps,
      about(418 * 0.2 * 4),
    );
    expect(profile('char_1012_skadi2').auraShare, 0.1);
    expect(profile('char_1012_skadi2').skillAuraShare, 0.8);
    // The third takes HP instead.
    expect(profile('char_1012_skadi2', skill: 2).skillAuraShare, 0);
    final third = numbers('char_1012_skadi2', skill: 2, allies: 4);
    expect(third.skillDps, isNull);
    expect(third.average, about(41.8 * 4 * 35 / 55));
  });

  test('Jaye heals for half of the damage he deals', () {
    // ATK 674 + 40 = 714, +60%, 1.0 s: (1142.4 - 400) / 2.
    expect(
      numbers(
        'char_272_strong',
        enemy: const DpsEnemy(defense: 400),
      ).skillDps,
      about(371.2),
    );
  });

  test('a medic without a skill has the attacks', () {
    // Lancet-2: 70 + 40 = 110.
    final result = numbers('char_285_medic2', skill: null);
    expect(result.normalDps, about(110 / 2.85));
    expect(result.average, isNull);
  });

  test('who heals, by the operator and by the list', () {
    final nearl = dpsHealers['char_148_nearl']!;
    final exusiai = dpsOperators['char_103_angel']!;
    expect(dpsHeals(nearl), isTrue);
    expect(dpsHealsWith(nearl, null), isFalse);
    expect(dpsHeals(exusiai), isFalse);
    expect(
      dpsHealProfile(exusiai, dpsPlainLoadout(exusiai), skillIndex: 0),
      isNull,
    );
    for (final detail in dpsHealers.values) {
      expect(dpsMayHeal(detail.id, detail.facets), isTrue, reason: detail.id);
    }
    expect(dpsMayHeal(exusiai.id, exusiai.facets), isFalse);
  });

  test('damage and healing are not mixed', () {
    // Her attacks are damage; healing is a mode of its own.
    final detail = dpsHealers['char_148_nearl']!;
    final damage = dpsProfile(detail, dpsPlainLoadout(detail), skillIndex: 1)!;
    expect(damage.heals, isFalse);
    expect(damage.against(const DpsEnemy()).skillDps, isNull);
    expect(damage.against(const DpsEnemy()).normalDps, about(502 / 1.2));
  });
}
