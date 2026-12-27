import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/services/dps/dps_curve.dart';
import 'package:arknight_nexus/services/dps/dps_engine.dart';
import 'package:arknight_nexus/services/dps/dps_loadout.dart';
import 'package:arknight_nexus/services/dps/dps_rules.dart';
import 'package:arknight_nexus/services/dps/summon_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dps_fixtures.dart';

/// The attacks of summons, by hand from `character_table` of the Korean
/// server at the summoner's last promotion and level.
void main() {
  (OperatorDetail, DpsLoadout) build(String operatorId) {
    final detail = dpsSummoners[operatorId]!;
    return (detail, dpsPlainLoadout(detail));
  }

  List<String> attacking(OperatorDetail detail, DpsLoadout loadout) => [
        for (final index in dpsAttackingSummons(detail, loadout))
          detail.tokens[index].id,
      ];

  DpsProfile summon(String operatorId, String tokenId) {
    final (detail, loadout) = build(operatorId);
    return dpsSummonProfile(
      detail.tokens.firstWhere((token) => token.id == tokenId),
      loadout,
    )!;
  }

  Matcher about(double value) => closeTo(value, value.abs() * 1e-9 + 1e-9);

  test("Mon3tr's attack: a medic's summon has numbers of its own", () {
    // ATK 1402, 2.0 s, one target.
    final numbers = summon('char_003_kalts', 'token_10002_kalts_mon3tr')
        .against(const DpsEnemy(defense: 402, hp: 5000, count: 3));
    expect(numbers.normalDps, about(500));
    expect(numbers.normalHitsToKill, 5);
    expect(numbers.skillDps, isNull);
    // Nothing to charge: the average is the attack.
    expect(numbers.average, numbers.normalDps);
  });

  test('area, blocked enemies and True damage, by the descriptions', () {
    const enemy = DpsEnemy(defense: 353, resistance: 50, count: 3);
    // Magallan's third drone: 753, 2.3 s, "area Physical damage".
    expect(
      summon('char_248_mgllan', 'token_10005_mgllan_drone3')
          .against(enemy)
          .normalDps,
      about(400 * 3 / 2.3),
    );
    // Her second: 509, 1.0 s, "attacks deal Arts damage".
    expect(
      summon('char_248_mgllan', 'token_10005_mgllan_drone2')
          .against(enemy)
          .normalDps,
      about(254.5),
    );
    // Ling's third: 823, 1.5 s, all of the two it blocks.
    final third = summon('char_2023_ling', 'token_10020_ling_soul3');
    expect(third.against(enemy).normalDps, about(470 * 2 / 1.5));
    expect(third.gaps, {DpsGap.modes});
    // Vina's oath: 500, 2.5 s, "attacks deal True damage".
    expect(
      summon('char_1019_siege2', 'token_10040_siege2_vlion')
          .against(enemy)
          .normalDps,
      about(200),
    );
  });

  test('a summon has the promotion and level of its operator', () {
    final (detail, loadout) = build('char_110_deepcl');
    double attackAt(int elite, int level) => dpsSummonProfile(
          detail.tokens.single,
          loadout.copyWith(elite: elite, level: level),
        )!
            .attack;
    expect(attackAt(0, 1), 218);
    expect(attackAt(1, 60), 348);
    expect(attackAt(2, 70), 462);
  });

  test('several of a summon multiply the damage, not the hits to kill', () {
    final one = summon('char_003_kalts', 'token_10002_kalts_mon3tr')
        .against(const DpsEnemy(defense: 402, hp: 5000));
    final three = one.times(3);
    expect(three.normalDps, about(1500));
    expect(three.normalHitsToKill, 5);
    expect(three.activation, isNull);
    expect(one.times(1), same(one));
  });

  test('a summon of a skill comes with that skill', () {
    final (magallan, full) = build('char_248_mgllan');
    // The first drone does not attack.
    expect(attacking(magallan, full), [
      'token_10005_mgllan_drone2',
      'token_10005_mgllan_drone3',
    ]);
    // The third skill opens at Elite 2, the second at Elite 1.
    expect(
      attacking(magallan, full.copyWith(elite: 1)),
      ['token_10005_mgllan_drone2'],
    );
    expect(attacking(magallan, full.copyWith(elite: 0)), isEmpty);
  });

  test('the chart draws the damage of all of them', () {
    final profile = summon('char_003_kalts', 'token_10002_kalts_mon3tr');
    List<double> curve(int count) => dpsCurve(
          profile,
          const DpsEnemy(),
          axis: DpsAxis.defense,
          metric: DpsMetric.normal,
          count: count,
        );
    expect(curve(3).first, about(curve(1).first * 3));
    expect(curve(3).last, about(curve(1).last * 3));
  });

  test('the list knows who may have such a summon', () {
    for (final detail in dpsSummoners.values) {
      expect(
        dpsMaySummon(detail.id),
        detail.tokens.any(dpsSummonAttacks),
        reason: detail.id,
      );
    }
    expect(dpsMaySummon('char_103_angel'), isFalse);
  });

  test('a summon without an attack has no line', () {
    final (detail, loadout) = build('char_179_cgbird');
    expect(attacking(detail, loadout), isEmpty);
    expect(dpsSummonProfile(detail.tokens.single, loadout), isNull);
  });

  test('every rule is for a summon and has one of the known reaches', () {
    for (final MapEntry(:key, :value) in dpsSummonRules.entries) {
      expect(key, startsWith('token_'));
      expect(
        value.reach.kind,
        anyOf(DpsReachKind.count, DpsReachKind.all, DpsReachKind.blocked),
      );
    }
  });

  group('the number of a summon', () {
    test('is 1 until the user sets it, and is saved when it is not', () {
      final (detail, loadout) = build('char_003_kalts');
      const id = 'token_10002_kalts_mon3tr';
      expect(loadout.summonCount(id), 1);
      expect(loadout.toJson(), isNot(contains('summons')));

      final three = loadout.copyWith(summons: {id: 3}).fitted(detail);
      expect(three.toJson()['summons'], {id: 3});
      expect(DpsLoadout.fromJson(three.toJson(), id: 7)!.summonCount(id), 3);
      expect(
        three.copyWith(summons: {id: 1}).fitted(detail).toJson(),
        isNot(contains('summons')),
      );
    });

    test('stays within the limit and with the operator', () {
      final (detail, loadout) = build('char_003_kalts');
      const id = 'token_10002_kalts_mon3tr';
      final fitted = loadout.copyWith(
        summons: {id: 99, 'token_other': 4},
      ).fitted(detail);
      expect(fitted.summons, {id: dpsMaxSummons});

      final read = DpsLoadout.fromJson(
        {
          'op': 'char_003_kalts',
          'summons': {id: 500, 'a': 'b', '': 3},
        },
        id: 1,
      )!;
      expect(read.summons, {id: dpsMaxSummons});
      expect(
        DpsLoadout.fromJson({'op': 'x', 'summons': 3}, id: 1)!.summons,
        isEmpty,
      );
    });
  });
}
