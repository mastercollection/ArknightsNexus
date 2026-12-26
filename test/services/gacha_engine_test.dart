import 'dart:math';

import 'package:arknight_nexus/domain/packs/gacha.dart';
import 'package:arknight_nexus/services/gacha_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures/packs/gacha/gacha_fixture.dart';

/// A random source that always answers [value]: 0 is the best roll of every
/// draw, 0.999 the worst.
class _FixedRandom implements Random {
  _FixedRandom(this.value);

  double value;

  @override
  double nextDouble() => value;

  @override
  int nextInt(int max) => (value * max).floor();

  @override
  bool nextBool() => value >= 0.5;
}

const _pool = {
  6: ['six-a', 'six-b', 'six-c'],
  5: ['five-a', 'five-b', 'five-c'],
  4: ['four-a'],
  3: ['three-a'],
};

GachaBanner _banner({
  Map<int, List<String>> featured = const {},
  Map<int, double> share = const {},
  int fiveStarWithin = 10,
  int? guaranteePulls,
  String? guaranteeId,
  bool repeats = false,
}) =>
    GachaBanner(
      pool: _pool,
      featured: featured,
      featuredShare: share,
      fiveStarWithin: fiveStarWithin,
      guaranteePulls: guaranteePulls,
      guaranteeId: guaranteeId,
      guaranteeRepeats: repeats,
    );

void main() {
  group('the chance of a six-star', () {
    test('is 2% for fifty pulls and rises by 2 points after them', () {
      expect(gachaSixChance(0), 0.02);
      expect(gachaSixChance(49), closeTo(0.02, 1e-9));
      expect(gachaSixChance(50), closeTo(0.04, 1e-9));
      expect(gachaSixChance(51), closeTo(0.06, 1e-9));
      expect(gachaSixChance(97), closeTo(0.98, 1e-9));
      expect(gachaSixChance(98), 1);
      expect(gachaSixChance(500), 1);
    });

    test('is certain in the 99th pull and starts over after it', () {
      final random = _FixedRandom(0.9999);
      final session = GachaSession(_banner(fiveStarWithin: 0), random: random);

      final pulls = session.pull(98);
      expect(pulls.where((pull) => pull.rarity == 6), isEmpty);
      expect(session.pullsSinceSix, 98);
      expect(session.nextSixChance, 1);

      expect(session.pull(1).single.rarity, 6);
      expect(session.pullsSinceSix, 0);
      expect(session.nextSixChance, 0.02);
    });
  });

  group('the first pulls', () {
    test('bring a five-star by the tenth, once per banner', () {
      final session = GachaSession(_banner(), random: _FixedRandom(0.9999));

      expect(session.pullsToFiveStar, 10);
      final pulls = session.pull(30);
      expect(
        [
          for (final pull in pulls)
            if (pull.rarity >= 5) pull.number,
        ],
        [10],
      );
      expect(session.pullsToFiveStar, isNull);
    });

    test('need no help when a five-star came earlier', () {
      final random = _FixedRandom(0.05);
      final session = GachaSession(_banner(), random: random);
      expect(session.pull(1).single.rarity, 5);

      random.value = 0.9999;
      expect(session.pull(20).every((pull) => pull.rarity == 3), isTrue);
    });

    test('can still end in a six-star', () {
      final random = _FixedRandom(0.9999);
      final session = GachaSession(_banner(), random: random)..pull(9);
      random.value = 0.01;
      expect(session.pull(1).single.rarity, 6);
    });
  });

  group('a guarantee', () {
    test('gives its operator once, in the pull it names', () {
      final session = GachaSession(
        _banner(guaranteePulls: 300, guaranteeId: 'limited'),
        random: _FixedRandom(0.9999),
      );

      final pulls = session.pull(700);
      final given = pulls.where((pull) => pull.guaranteed).toList();
      expect(given.map((pull) => pull.number), [300]);
      expect((given.single.operatorId, given.single.rarity), ('limited', 6));
      expect(session.pullsToGuarantee, isNull);
    });

    test('is over when chance gave the operator first', () {
      final random = _FixedRandom(0);
      final session = GachaSession(
        _banner(
          featured: {
            6: ['limited'],
          },
          guaranteePulls: 300,
          guaranteeId: 'limited',
        ),
        random: random,
      );

      expect(session.pullsToGuarantee, 300);
      final first = session.pull(1).single;
      expect((first.operatorId, first.featured), ('limited', true));
      expect(first.guaranteed, isFalse);

      random.value = 0.9999;
      expect(session.pullsToGuarantee, isNull);
      expect(session.pull(400).any((pull) => pull.guaranteed), isFalse);
    });

    test('that repeats counts from the last time the operator came', () {
      final random = _FixedRandom(0.9999);
      final session = GachaSession(
        _banner(
          featured: {
            6: ['target'],
          },
          guaranteePulls: 120,
          guaranteeId: 'target',
          repeats: true,
        ),
        random: random,
      )..pull(40);

      random.value = 0;
      expect(session.pull(1).single.operatorId, 'target');
      expect(session.pullsToGuarantee, 120);

      // The worst rolls take a six-star that is not the target.
      random.value = 0.9999;
      expect(
        [
          for (final pull in session.pull(300))
            if (pull.guaranteed) pull.number,
        ],
        [161, 281],
      );
    });
  });

  group('over many pulls', () {
    const count = 200000;

    Map<int, int> rarities(List<GachaPull> pulls) {
      final counts = <int, int>{};
      for (final pull in pulls) {
        counts.update(pull.rarity, (value) => value + 1, ifAbsent: () => 1);
      }
      return counts;
    }

    test('the same seed gives the same pulls', () {
      List<String> run(int seed) => [
            for (final pull
                in GachaSession(_banner(), random: Random(seed)).pull(500))
              pull.operatorId,
          ];
      expect(run(7), run(7));
      expect(run(7), isNot(run(8)));
    });

    test('the rarities come at their rates', () {
      final counts = rarities(
        GachaSession(_banner(), random: Random(1)).pull(count),
      );

      // The mean distance of two six-stars, from the chances themselves.
      var reach = 1.0;
      var mean = 0.0;
      for (var pulls = 0; pulls < 99; pulls++) {
        mean += reach;
        reach *= 1 - gachaSixChance(pulls);
      }
      final six = counts[6]! / count;
      expect(six, closeTo(1 / mean, 0.002));
      // What is left keeps the proportion 8 : 50 : 40.
      final rest = (1 - six) / 0.98;
      expect(counts[5]! / count, closeTo(0.08 * rest, 0.005));
      expect(counts[4]! / count, closeTo(0.5 * rest, 0.01));
      expect(counts[3]! / count, closeTo(0.4 * rest, 0.01));
    });

    test('the rate-ups take their part and share it evenly', () {
      final pulls = GachaSession(
        _banner(
          featured: {
            6: ['six-a', 'new'],
            5: ['five-a'],
          },
          share: {6: 0.7, 5: 0.5},
        ),
        random: Random(2),
      ).pull(count);

      double part(int rarity, bool Function(GachaPull pull) where) {
        final of = pulls.where((pull) => pull.rarity == rarity);
        return of.where(where).length / of.length;
      }

      expect(part(6, (pull) => pull.featured), closeTo(0.7, 0.03));
      expect(part(6, (pull) => pull.operatorId == 'new'), closeTo(0.35, 0.03));
      expect(part(6, (p) => p.operatorId == 'six-b'), closeTo(0.15, 0.03));
      expect(part(5, (pull) => pull.featured), closeTo(0.5, 0.03));
      expect(part(5, (p) => p.operatorId == 'five-b'), closeTo(0.25, 0.03));
    });

    test('without rate-ups everyone is as likely', () {
      final sixes = GachaSession(_banner(), random: Random(3))
          .pull(count)
          .where((pull) => pull.rarity == 6)
          .toList();
      for (final id in _pool[6]!) {
        expect(
          sixes.where((pull) => pull.operatorId == id).length / sixes.length,
          closeTo(1 / 3, 0.04),
        );
      }
      expect(sixes.any((pull) => pull.featured), isFalse);
    });
  });

  group('a banner of the data', () {
    late GachaData data;

    setUpAll(() => data = gachaFixtureData());

    GachaBanner of(String id) =>
        GachaBanner.of(data, GachaSetup.ofPool(data.pool(id)!));

    test('draws from the standard or the kernel operators', () {
      final standard = GachaBanner.of(data, const GachaSetup());
      expect(standard.pool[6], data.poolOf(6, kernel: false));
      expect(standard.guaranteePulls, isNull);
      expect(standard.isUsable, isTrue);

      final kernel = of('CLASSIC_DOUBLE_KR_43_0_1');
      expect(kernel.pool[6], data.poolOf(6, kernel: true));
      expect(kernel.featured[6], ['char_188_helage', 'char_311_mudrok']);
      expect(kernel.featuredShare, {6: 0.5, 5: 0.5});
    });

    test('with a limited operator gives it 70% and a guarantee', () {
      final banner = of('LIMITED_KR_42_0_1');
      expect(banner.featuredShare[6], 0.7);
      expect(banner.featuredShare[5], 0.5);
      expect(
        (banner.guaranteePulls, banner.guaranteeId, banner.guaranteeRepeats),
        (300, 'char_1052_kalts2', false),
      );
      // The limited one comes from the rate-up alone.
      expect(banner.pool[6], isNot(contains('char_1052_kalts2')));

      // The first of them had no guarantee.
      expect(of('LIMITED_KR_4_3_1').guaranteePulls, isNull);
      expect(of('LIMITED_KR_4_3_1').guaranteeId, isNull);
    });

    test('with an unknown second rate-up gives the known one its half', () {
      for (final id in ['LIMITED_KR_4_3_1', 'LIMITED_79_0_1']) {
        final pool = data.pool(id)!;
        final setup = GachaSetup.ofPool(pool);
        final known = setup.featured6.single;
        expect(setup.missing6(pool), 1, reason: id);
        final banner = GachaBanner.of(data, setup);
        expect(banner.featuredShare[6], closeTo(0.35, 1e-9), reason: id);

        final sixes = GachaSession(
          GachaBanner(
            pool: banner.pool,
            featured: banner.featured,
            featuredShare: banner.featuredShare,
          ),
          random: Random(6),
        ).pull(200000).where((pull) => pull.rarity == 6).toList();
        expect(
          sixes.where((pull) => pull.operatorId == known).length / sixes.length,
          closeTo(0.35, 0.03),
          reason: id,
        );

        // With the second one set both together have the whole part.
        final full = setup.withFeatured(6, [known, 'char_4133_logos']);
        expect(full.missing6(pool), 0);
        expect(GachaBanner.of(data, full).featuredShare[6], 0.7);
      }
    });

    test('knows how many rate-ups are missing only where the type says', () {
      final both = data.pool('LIMITED_KR_42_0_1')!;
      expect(GachaSetup.ofPool(both).missing6(both), 0);

      final double = data.pool('DOUBLE_KR_43_0_2')!;
      final empty = GachaSetup.ofPool(double);
      // Without any rate-up there is no part to hold back.
      expect((empty.missing6(double), empty.shareOf(6, double)), (0, 0.5));
      final one = empty.withFeatured(6, ['char_4133_logos']);
      expect((one.missing6(double), one.shareOf(6, double)), (1, 0.25));

      final single = data.pool('SINGLE_KR_43_0_1')!;
      expect(GachaSetup.ofPool(single).missing6(single), 0);
      // Set by hand, one rate-up is all there is.
      final manual =
          GachaSetup.ofPool(data.pool('LIMITED_KR_4_3_1')!).withoutPool();
      expect(manual.missing6(null), 0);
      expect(GachaBanner.of(data, manual).featuredShare[6], 0.7);
    });

    test('of a collaboration makes its six-star certain at 120', () {
      final loop = of('LINKAGE_KR_42_0_7');
      expect(
        (loop.guaranteePulls, loop.guaranteeId, loop.guaranteeRepeats),
        (120, 'char_1029_yato2', true),
      );

      // The table does not name this one: the featured six-star stands in,
      // and without one there is nobody to give.
      final pool = data.pool('LINKAGE_KR_9_2_1')!;
      final set = GachaBanner.of(
        data,
        GachaSetup.ofPool(pool).withFeatured(6, ['char_456_ash']),
      );
      expect((set.guaranteePulls, set.guaranteeId), (120, 'char_456_ash'));
      final unset = GachaBanner.of(
        data,
        GachaSetup.ofPool(pool).withFeatured(6, const []),
      );
      expect((unset.guaranteePulls, unset.guaranteeId), (null, null));
    });

    test('where the player picks gives the picks the table\'s part', () {
      final setup = GachaSetup.ofPool(data.pool('SPECIAL_KR_42_0_3')!)
          .withFeatured(6, ['char_4133_logos']);
      expect(setup.type, GachaBannerType.orienteering);
      final banner = GachaBanner.of(data, setup);
      expect(banner.featuredShare, {6: 1.0, 5: 0.6});
      final sixes = GachaSession(banner, random: Random(4))
          .pull(3000)
          .where((pull) => pull.rarity == 6);
      expect(sixes, isNotEmpty);
      expect(
        sixes.every((pull) => pull.operatorId == 'char_4133_logos'),
        isTrue,
      );
    });

    test('of a celebration gives six-stars from its list alone', () {
      final pool = data.pool('ATTAIN_KR_40_0_2')!;
      final sixes = GachaSession(of(pool.id), random: Random(5))
          .pull(3000)
          .where((pull) => pull.rarity == 6);
      expect(sixes, isNotEmpty);
      expect(
        sixes.every((pull) => pool.only6.contains(pull.operatorId)),
        isTrue,
      );
    });

    test('of an unknown type is a standard one without rate-ups', () {
      final setup = GachaSetup.ofPool(data.pool('NORM_79_0_3')!);
      expect(setup.type, GachaBannerType.standard);
      expect(setup.featured6, isEmpty);
    });

    test('without operators cannot be pulled on', () {
      final banner = GachaBanner.of(GachaData(), const GachaSetup());
      expect(banner.isUsable, isFalse);
      expect(() => GachaSession(banner), throwsArgumentError);
    });
  });

  group('a setup', () {
    test('survives its JSON', () {
      const setup = GachaSetup(
        type: GachaBannerType.limited,
        featured6: ['a', 'b'],
        featured5: ['c'],
        poolId: 'P',
      );
      final read = GachaSetup.tryParse(setup.toJson())!;
      expect(read.toJson(), setup.toJson());
      expect(read.withoutPool().poolId, isNull);
      expect(read.featured(6), ['a', 'b']);
      expect(read.featured(5), ['c']);
    });

    test('is null or trimmed when the JSON is odd', () {
      expect(GachaSetup.tryParse(null), isNull);
      expect(GachaSetup.tryParse({'type': 'gone'}), isNull);
      final read = GachaSetup.tryParse({
        'type': 'kernel',
        'six': ['a', 'a', 3, 'b', 'c'],
        'five': 'x',
        'pool': 7,
      })!;
      expect(read.featured6, ['a', 'b']);
      expect(read.featured5, isEmpty);
      expect(read.poolId, isNull);
    });
  });
}
