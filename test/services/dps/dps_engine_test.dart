import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/operator_facets.dart';
import 'package:arknight_nexus/services/dps/dps_engine.dart';
import 'package:arknight_nexus/services/dps/dps_loadout.dart';
import 'package:arknight_nexus/services/dps/dps_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dps_fixtures.dart';

/// The forms, cycles and gaps of the general reading, on made-up skills of a
/// plain operator: ATK 1000, one attack a second.
void main() {
  OperatorDetail operator(
    Map<String, double> blackboard, {
    String branch = 'fearless',
    String kind = 'PHYSICAL',
    double duration = 0,
    String durationType = 'NONE',
    String recovery = 'auto_recovery',
    String activation = 'manual_trigger',
    int spCost = 10,
    int charges = 1,
    int block = 2,
    List<OperatorTrait> traits = const [],
  }) {
    final point = OperatorStatPoint(
      hp: 1,
      attack: 1000,
      defense: 0,
      resistance: 0,
      redeployTime: 70,
      dpCost: 10,
      block: block,
      attackInterval: 1,
    );
    return OperatorDetail(
      id: 'char_test',
      name: 'Test',
      codename: 'Test',
      rarity: 6,
      profession: 'Guard',
      branch: '',
      thumbnailHue: 0,
      quote: '',
      archetypeDescription: '',
      eliteCaps: const [1],
      traits: traits,
      facets: OperatorFacets(subProfessionId: branch, damageKind: kind),
      stats: [OperatorStatProgression(level: 1, min: point, max: point)],
      skills: [
        OperatorSkill(
          id: 'skchr_test_1',
          iconId: null,
          name: 'Test',
          recoveryType: recovery,
          activationType: activation,
          description: '',
          unlockElite: 0,
          unlockLevel: 1,
          levels: [
            OperatorSkillLevel(
              level: 1,
              spCost: spCost,
              initialSp: 0,
              duration: duration.round(),
              description: '',
              rawDuration: duration,
              durationType: durationType,
              maxCharges: charges,
              blackboard: [
                for (final MapEntry(:key, :value) in blackboard.entries)
                  OperatorBlackboardEntry(key: key, value: value),
              ],
            ),
          ],
        ),
      ],
    );
  }

  DpsProfile read(OperatorDetail detail, {bool traitBonus = true}) =>
      dpsProfile(
        detail,
        DpsLoadout.full(detail, id: 1).copyWith(traitBonus: traitBonus),
        skillIndex: 0,
      )!;

  group('the form of a skill', () {
    test('is timed with a duration', () {
      final skill = read(operator({'atk': 1}, duration: 20));
      expect(skill.form, DpsForm.timed);
      expect(skill.seconds, 20);
      expect(skill.against(const DpsEnemy()).activation, 2000 * 20);
    });

    test('is one blow without one, whatever way the table says so', () {
      for (final duration in [0.0, -1.0]) {
        final skill = read(operator({'atk_scale': 3}, duration: duration));
        expect(skill.form, DpsForm.instant);
        final numbers = skill.against(const DpsEnemy());
        expect(numbers.skillDps, isNull);
        expect(numbers.activation, 3000);
      }
    });

    test('lasts when it changes the attacks and has no end', () {
      final skill = read(operator({'atk': 1}, duration: -1));
      expect(skill.form, DpsForm.lasting);
      final numbers = skill.against(const DpsEnemy());
      expect(numbers.skillDps, 2000);
      expect(numbers.activation, isNull);
      expect(numbers.average, 2000);
    });

    test('counts ammunition in attacks', () {
      final skill = read(
        operator(
          {'attack@trigger_time': 8, 'attack@atk_scale': 2},
          duration: -1,
          durationType: 'AMMO',
        ),
      );
      expect(skill.form, DpsForm.ammo);
      expect(skill.seconds, 8);
      expect(skill.against(const DpsEnemy()).activation, 16000);
      expect(skill.isComplete, isTrue);
    });

    test('has no total for ammunition the table does not count', () {
      final skill = read(
        operator({'atk': 1}, duration: -1, durationType: 'AMMO'),
      );
      expect(skill.gaps, {DpsGap.other});
      final numbers = skill.against(const DpsEnemy());
      expect(numbers.skillDps, 2000);
      expect(numbers.activation, isNull);
      expect(numbers.average, isNull);
    });
  });

  group('the average over the cycle', () {
    double? average(String recovery, {double duration = 0}) => read(
          operator(
            duration > 0 ? {'atk': 1} : {'atk_scale': 3},
            recovery: recovery,
            duration: duration,
          ),
        ).against(const DpsEnemy()).average;

    test('counts the points of time', () {
      // 9 attacks and the skill in 10 s; 10 s of attacks and 20 s of skill.
      expect(average('auto_recovery'), (9000 + 3000) / 10);
      expect(
        average('auto_recovery', duration: 20),
        (10 * 1000 + 20 * 2000) / 30,
      );
    });

    test('counts the points of attacks', () {
      // 10 attacks, then the skill's own.
      expect(average('attack_recovery'), (10000 + 3000) / 11);
      expect(
        average('attack_recovery', duration: 20),
        (10 * 1000 + 20 * 2000) / 30,
      );
    });

    test('is unknown when the points come from being hit', () {
      expect(average('defense_recovery'), isNull);
      expect(average('defense_recovery', duration: 20), isNull);
    });

    test('is unknown for a skill that runs once after deployment', () {
      final numbers = read(
        operator(
          {'atk': 1},
          duration: 20,
          recovery: 'unknown_recovery',
          activation: 'passive',
          spCost: 0,
        ),
      ).against(const DpsEnemy());
      expect(numbers.activation, 40000);
      expect(numbers.average, isNull);
    });
  });

  group('attack speed', () {
    double interval(double speed) =>
        read(operator({'attack_speed': speed}, duration: 10)).skillInterval;

    test('divides the interval', () {
      expect(interval(100), 0.5);
      expect(interval(-50), 2);
    });

    test('stays between 20 and 600', () {
      expect(interval(900), closeTo(1 / 6, 1e-12));
      expect(interval(-200), 5);
    });
  });

  group('the enemies hit', () {
    double total(
      Map<String, double> blackboard, {
      String branch = 'fearless',
      int count = 5,
    }) =>
        read(operator(blackboard, branch: branch, duration: 1))
            .against(DpsEnemy(count: count))
            .activation!;

    test('are one, or the number the skill gives', () {
      expect(total({'atk': 0}), 1000);
      expect(total({'attack@max_target': 3}), 3000);
      expect(total({'attack@max_target': 3}, count: 2), 2000);
    });

    test('are those the operator blocks, with the skill adding to it', () {
      expect(total({'atk': 0}, branch: 'centurion'), 2000);
      expect(total({'block_cnt': 1}, branch: 'centurion'), 3000);
    });

    test('are all for the branches of area damage', () {
      expect(total({'atk': 0}, branch: 'splashcaster'), 5000);
      expect(total({'attack@max_target': 2}, branch: 'splashcaster'), 5000);
    });
  });

  test('the condition of a trait can be left out', () {
    final detail = operator({'atk': 0}, branch: 'instructor', duration: 10);
    expect(read(detail).against(const DpsEnemy()).normalDps, 1200);
    expect(
      read(detail, traitBonus: false).against(const DpsEnemy()).normalDps,
      1000,
    );
  });

  test('a skill that ignores DEF or RES', () {
    final physical = read(
      operator({'def_penetrate': 0.5, 'atk': 0}, duration: 10),
    );
    expect(physical.against(const DpsEnemy(defense: 600)).skillDps, 700);
    expect(physical.isComplete, isTrue);
  });

  group('what a row leaves out', () {
    Set<DpsGap> gaps(Map<String, double> blackboard, {double duration = 10}) =>
        read(operator(blackboard, duration: duration)).gaps;

    test('is nothing for defence, control and cost', () {
      expect(
        gaps({
          'atk': 1,
          'def': 0.5,
          'max_hp': 0.3,
          'attack@stun': 1,
          'attack@sluggish': 0.8,
          'cost': 12,
          'fake_scale': 2,
        }),
        isEmpty,
      );
    });

    test('is named by its key', () {
      expect(gaps({'talent_scale': 2}), {DpsGap.talent});
      expect(gaps({'attack@prob': 0.2}), {DpsGap.chance});
      expect(gaps({'ep_damage_ratio': 0.2}), {DpsGap.elemental});
      expect(gaps({'attack@max_stack_cnt': 5}), {DpsGap.buildUp});
      expect(gaps({'damage_scale': 1.3}), {DpsGap.weakens});
      expect(gaps({'magic_resistance': -0.3}), {DpsGap.weakens});
      expect(gaps({'def': -0.35}), {DpsGap.weakens});
      expect(gaps({'cnt': 2}), {DpsGap.summons});
    });

    test('is a weaker enemy in a skill without attacks too', () {
      final skill = read(
        operator(
          {'def': -0.35, 'something_new': 1},
          branch: 'bearer',
          duration: 10,
        ),
      );
      expect(skill.skillDealsDamage, isFalse);
      expect(skill.gaps, {DpsGap.weakens});
    });

    test('is a plain atk_scale in a skill that runs on', () {
      expect(gaps({'atk': 1, 'atk_scale': 2}), {DpsGap.extraDamage});
    });

    test('is any key no rule knows, with the key', () {
      final skill = read(operator({'something_new': 1}, duration: 10));
      expect(skill.gaps, {DpsGap.other});
      expect(skill.unknownKeys, {'something_new'});
      expect(skill.isComplete, isFalse);
    });

    test('is not the number of charges', () {
      final skill = read(operator({'atk_scale': 2, 'cnt': 3}, charges: 3));
      expect(skill.gaps, isEmpty);
    });
  });

  test('has no numbers for healers', () {
    final medic = dpsOperators['char_212_ansel']!;
    expect(dpsSupports(medic), isFalse);
    expect(
      dpsProfile(medic, dpsPlainLoadout(medic), skillIndex: 0),
      isNull,
    );
  });

  test('without a skill there are the attacks alone', () {
    final detail = operator({'atk': 1}, duration: 10);
    final numbers = dpsProfile(detail, DpsLoadout.full(detail, id: 1))!
        .against(const DpsEnemy(hp: 3500));
    expect(numbers.normalDps, 1000);
    expect(numbers.normalHitsToKill, 4);
    expect(numbers.skillDps, isNull);
    expect(numbers.average, isNull);
  });

  test('the skill level picks the values', () {
    final exusiai = dpsOperators['char_103_angel']!;
    final plain = dpsPlainLoadout(exusiai);
    DpsProfile at(int level) => dpsProfile(
          exusiai,
          plain.copyWith(skillLevels: [level]),
          skillIndex: 0,
        )!;
    expect(at(1).spCost, greaterThan(at(10).spCost));
    expect(
      at(1).against(const DpsEnemy()).activation,
      lessThan(at(10).against(const DpsEnemy()).activation!),
    );
  });

  test('a module adds its stats and the DEF its trait ignores', () {
    // Stage 3: ATK +85, and "ignores 70 DEF".
    final chen = dpsOperators['char_010_chen']!;
    final profile = dpsProfile(chen, DpsLoadout.full(chen, id: 1))!;
    expect(profile.attack, 745);
    // Two hits of 745 - (300 - 70) = 515 every 1.3 s.
    expect(
      profile.against(const DpsEnemy(defense: 300)).normalDps,
      closeTo(1030 / 1.3, 1e-9),
    );
  });
}
