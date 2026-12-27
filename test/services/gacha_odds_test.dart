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

  group('the pulls since the last six-star', () {
    final fresh = GachaPity.at(0);

    test('are a number at first and expected after pulls', () {
      expect((GachaPity.at(40).known, GachaPity.at(40).mean), (40, 40));
      expect(GachaPity.at(500).known, gachaMaxPity);
      expect(GachaPity.at(40).after(0).known, 40);
      final later = GachaPity.at(40).after(30);
      expect(later.known, isNull);
      expect(later.chances, hasLength(gachaSixCertainAt));
      expect(
        later.chances.fold<double>(0, (sum, chance) => sum + chance),
        closeTo(1, 1e-9),
      );
      // Worked out in fractions, pull by pull, from the rules alone.
      expect(later.mean, closeTo(12.4567105, 0.0000001));
      expect(later.chances[70], closeTo(0.0034884189, 0.0000000001));
      expect(fresh.after(40).mean, closeTo(27.1606802, 0.0000001));
      expect(fresh.after(200).mean, closeTo(23.0244324, 0.0000001));
    });

    test('10 pulls and 10 on the next banner are 20 pulls in one', () {
      const half = GachaOdds(share: 0.5);
      final first = half.run(10, start: fresh).pity;
      final second = half.run(10, start: first).pity;
      final one = half.run(20, start: fresh).pity;
      // Who has 20 pulls without a six-star had none on either banner.
      expect(1 - second.chances[20], closeTo(0.332392028, 0.000000001));
      expect(
        1 - second.chances[20],
        closeTo(GachaOdds.anySix.chance(20), 1e-12),
      );
      for (final (since, chance) in one.chances.indexed) {
        expect(second.chances[since], closeTo(chance, 1e-12));
      }
    });

    test('raise the odds of the banner after', () {
      const half = GachaOdds(share: 0.5);
      double chance(GachaOdds odds, int before, int pulls) =>
          odds.run(pulls, start: fresh.after(before)).chances.last;
      expect(chance(half, 40, 1), closeTo(0.01, 1e-9));
      expect(chance(half, 40, 40), closeTo(0.5154123648, 1e-9));
      expect(chance(GachaOdds.anySix, 40, 40), closeTo(0.8624077625, 1e-9));
      expect(chance(half, 60, 10), closeTo(0.1601811883, 1e-9));
      expect(half.chance(40), lessThan(chance(half, 40, 40)));
      // As exact as it is from one number.
      expect(
        half.run(10, start: GachaPity.at(40).after(30)).chances.last,
        closeTo(0.0971596226, 1e-9),
      );
    });

    test('do not depend on whose share it is, but on a certain pull', () {
      final any = GachaOdds.anySix.run(70, start: fresh).pity;
      final none = const GachaOdds(share: 0).run(70, start: fresh).pity;
      final chosen = const GachaOdds(share: 0.5, selectionAfter: 20)
          .run(70, start: fresh)
          .pity;
      for (final (since, chance) in any.chances.indexed) {
        expect(none.chances[since], closeTo(chance, 1e-12));
        expect(chosen.chances[since], closeTo(chance, 1e-12));
      }
      // The guaranteed operator is a six-star: with it the count is 0.
      final sure =
          const GachaOdds(share: 0, certainAt: 30).run(30, start: fresh).pity;
      expect(sure.chances.first, closeTo(1, 1e-12));
      expect(sure.known, isNull);
    });
  });

  test('pulls that missed bring a certain pull closer', () {
    const odds = GachaOdds(share: 0.35, certainAt: 300, selectionAfter: 150);
    final left = odds.afterMiss(100);
    expect((left.share, left.certainAt, left.selectionAfter), (0.35, 200, 50));
    expect(left.chance(200), 1);
    expect(odds.afterMiss(200).selectionAfter, 0);
    // From then on every six-star is the one: 98 pulls at the most.
    expect(const GachaOdds(share: 0.5, selectionAfter: 0).chance(99), 1);
    // The rule was wrong about these pulls, so it says no more.
    expect(odds.afterMiss(300).certainAt, isNull);
    expect(const GachaOdds(share: 0.5).afterMiss(9).certainAt, isNull);
  });

  group('the pulls since a six-star that came some time', () {
    test('are none after the one pull that brought it', () {
      expect(GachaPity.at(40).afterSix(1).chances.first, 1);
      final certain = GachaPity.at(gachaMaxPity).afterSix(1);
      expect(certain.chances, GachaPity.at(0).chances);
    });

    test('are those of the ways with one', () {
      // Two pulls at 2% each: either the second brought one, or only the
      // first did.
      final two = GachaPity.at(0).afterSix(2);
      const first = 0.02 * 0.98;
      const second = 0.02;
      expect(two.chances[0], closeTo(second / (first + second), 1e-12));
      expect(two.chances[1], closeTo(first / (first + second), 1e-12));
      expect(two.chances.skip(2), everyElement(0));
    });

    test('are what the rules let expect without those that had none', () {
      const pulls = 30;
      final all = GachaPity.at(0).after(pulls).chances;
      final some = GachaPity.at(0).afterSix(pulls).chances;
      final none = all[pulls];
      for (var since = 0; since < pulls; since++) {
        expect(some[since], closeTo(all[since] / (1 - none), 1e-12));
      }
      expect(some[pulls], 0);
      expect(some.fold(0.0, (sum, chance) => sum + chance), closeTo(1, 1e-12));
    });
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
