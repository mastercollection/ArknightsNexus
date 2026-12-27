import 'package:arknight_nexus/domain/packs/gacha.dart';
import 'package:arknight_nexus/services/gacha_odds.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures/packs/gacha/gacha_fixture.dart';

/// The values are worked out from the game's rules as `gacha_engine.dart`
/// has them, not taken from another calculator.
void main() {
  void expectChances(
    GachaOdds odds,
    Map<int, double> expected, {
    int pity = 0,
  }) {
    final chances = odds.chances(expected.keys.last, pity: pity);
    for (final MapEntry(key: pulls, value: chance) in expected.entries) {
      expect(
        chances[pulls],
        closeTo(chance, 0.0000006),
        reason: '$pulls pulls',
      );
    }
  }

  test('a six-star takes 34.6 pulls on average and 99 at most', () {
    expect(gachaMeanPullsPerSix(), closeTo(34.594555, 0.0000006));
    expect(gachaSixCertainAt, 99);
    expect(gachaMaxPity, 98);
  });

  test('one of two rate-ups at 50%', () {
    expectChances(const GachaOdds(share: 0.25), {
      10: 0.04889,
      50: 0.221687,
      100: 0.496044,
      150: 0.663869,
      200: 0.774131,
      300: 0.897638,
    });
  });

  test('a single rate-up at 50%', () {
    expectChances(const GachaOdds(share: 0.5), {
      1: 0.01,
      10: 0.095618,
      50: 0.394994,
      99: 0.774538,
      100: 0.777815,
      120: 0.852236,
      150: 0.912456,
      200: 0.964737,
      300: 0.994179,
    });
  });

  test('the selection rule makes the next six-star certain after 150', () {
    const odds = GachaOdds(share: 0.5, selectionAfter: gachaSelectionPulls);
    expectChances(odds, {150: 0.912456, 200: 0.995631, 299: 1});
    // Exactly: a number a hair below it would not read as certain.
    expect(odds.chance(300), 1);
  });

  test('a limited operator is certain in the 300th pull', () {
    expectChances(const GachaOdds(share: 0.35, certainAt: 300), {
      10: 0.067836,
      50: 0.296179,
      100: 0.628974,
      150: 0.79551,
      200: 0.885912,
      299: 0.963812,
      300: 1,
    });
  });

  test('a collaboration operator is certain in the 120th pull', () {
    expectChances(
      const GachaOdds(share: 0.5, certainAt: 120),
      {119: 0.848734, 120: 1},
    );
  });

  test('three picks that share every six-star, and a list of 37', () {
    expectChances(
      const GachaOdds(share: 1 / 3),
      {100: 0.608898, 300: 0.957066},
    );
    expectChances(const GachaOdds(share: 1 / 37), {
      10: 0.005392,
      50: 0.026672,
      100: 0.067414,
      150: 0.104006,
      200: 0.138677,
      300: 0.203907,
    });
  });

  test('pulls made before count toward the first six-star', () {
    expectChances(
      const GachaOdds(share: 0.5),
      {1: 0.02, 2: 0.049, 10: 0.393908, 49: 0.669568},
      pity: 50,
    );
    expect(const GachaOdds(share: 1).chance(1, pity: 98), 1);
    // A number that cannot be is the highest one that can.
    expect(const GachaOdds(share: 1).chance(1, pity: 500), 1);
  });

  test('never fall, start at nothing and stay at one', () {
    const odds = GachaOdds(share: 0.35, certainAt: 300);
    final chances = odds.chances(600);
    expect(chances, hasLength(601));
    expect(chances.first, 0);
    for (var pull = 1; pull < chances.length; pull++) {
      expect(chances[pull], greaterThanOrEqualTo(chances[pull - 1]));
    }
    expect(chances.last, 1);
    expect(odds.chance(0), 0);
  });

  group('the odds of a banner', () {
    final data = gachaFixtureData();
    GachaPool pool(String id) => data.pool(id)!;
    GachaPool made(String type, {List<String> featured6 = const []}) =>
        GachaPool(
          id: type,
          name: type,
          ruleType: type,
          openTime: 0,
          endTime: 1,
          featured6: featured6,
        );

    test('come from its type', () {
      double share(String id) => gachaOddsOf(pool(id)).odds!.share;
      expect(share('SINGLE_KR_43_0_1'), 0.5);
      expect(share('DOUBLE_KR_43_0_4'), 0.25);
      expect(share('LIMITED_KR_42_0_1'), 0.35);
      expect(share('LINKAGE_KR_42_0_7'), 0.5);
      expect(share('CLASSIC_DOUBLE_KR_43_0_1'), 0.25);
      expect(share('FESCLASSIC_KR_42_0_1'), 0.25);
      expect(share('SPECIAL_KR_42_0_3'), closeTo(1 / 3, 1e-12));
      expect(share('RETURN_KR_41_0_1'), closeTo(1 / 3, 1e-12));
      // The fixture lists five of its operators.
      expect(share('ATTAIN_KR_40_0_2'), 1 / 5);
      expect(share('CLASSIC_ATTAIN_KR_40_0_1'), 1 / 5);
    });

    test('ask for the rate-ups where the table names none', () {
      final normal = made('NORMAL');
      expect(gachaRateUpCount(normal), isNull);
      expect(gachaOddsOf(normal).gap, GachaOddsGap.rateUpsUnknown);
      expect(gachaOddsOf(normal, rateUps: 1).odds!.share, 0.5);
      expect(gachaOddsOf(normal, rateUps: 2).odds!.share, 0.25);
      expect(
        gachaOddsOf(made('NORMAL', featured6: ['a']), rateUps: 2).odds!.share,
        0.5,
        reason: 'the data goes first',
      );
    });

    test('are none for a type this app does not know', () {
      final result = gachaOddsOf(pool('NORM_79_0_3'), rateUps: 1);
      expect(result.odds, isNull);
      expect(result.gap, GachaOddsGap.unknownType);
    });

    test('have the guarantee for its operator alone', () {
      final limited = pool('LIMITED_KR_42_0_1');
      final id = limited.guarantee!.operatorId!;
      expect(gachaOddsOf(limited, target: id).odds!.certainAt, 300);
      expect(gachaOddsOf(limited, target: 'other').odds!.certainAt, isNull);
      expect(gachaOddsOf(pool('LIMITED_KR_4_3_1')).odds!.certainAt, isNull);
      expect(gachaOddsOf(pool('LINKAGE_KR_42_0_7')).odds!.certainAt, 120);
    });

    test('have the selection rule on a SINGLE banner, until it is off', () {
      final single = pool('SINGLE_KR_43_0_1');
      expect(gachaOddsOf(single).odds!.selectionAfter, 150);
      expect(
        gachaOddsOf(single, selectionRule: false).odds!.selectionAfter,
        isNull,
      );
      final double = pool('DOUBLE_KR_43_0_4');
      expect(gachaOddsOf(double).odds!.selectionAfter, isNull);
      expect(gachaHasUncountedRule(double), isTrue);
      expect(gachaHasUncountedRule(single), isFalse);
      expect(gachaHasUncountedRule(pool('LIMITED_KR_42_0_1')), isFalse);
    });
  });
}
