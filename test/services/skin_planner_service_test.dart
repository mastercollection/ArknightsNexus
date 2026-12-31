import 'package:arknight_nexus/domain/packs/skins.dart';
import 'package:arknight_nexus/services/skin_planner_service.dart';
import 'package:arknight_nexus/services/skin_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/skin_planner/skin_planner_fixture.dart';

const _day = 24 * 60 * 60;

int _at(int year, int month, int day) =>
    skinSecondsOf(DateTime(year, month, day, 12));

/// An outfit sold from each of [starts] for two weeks.
Outfit _outfit(String id, int releasedAt, List<int> starts, {String? src}) =>
    Outfit(
      id: id,
      operatorId: 'op',
      name: id,
      brandId: '',
      series: '',
      releasedAt: releasedAt,
      unreleasedSource: src,
      sales: [
        for (final start in starts)
          OutfitSale(start: start, end: start + 14 * _day),
      ],
    );

void main() {
  final kr = plannerFixture('kr');
  final cn = plannerFixture('cn');
  SkinPlannerCalendar calendar({
    DateTime? now,
    Map<String, SkinsData>? ahead,
  }) =>
      SkinPlannerCalendar(
        data: kr,
        ahead: ahead ?? {'cn': cn},
        now: now ?? plannerNow,
      );

  group('SkinPlannerCalendar', () {
    test('an outfit on sale and the ones announced have exact dates', () {
      final now = calendar();
      final running = now.entry(onSaleId)!;
      expect(running.timing, OutfitTiming.onSale);
      expect(running.isRerun, isFalse);
      expect(running.fundsUntil(plannerNow), plannerNow);

      final announced = now.entry(announcedId)!;
      expect(announced.timing, OutfitTiming.announced);
      expect(announced.isRerun, isFalse);
      expect(announced.month, DateTime(2026, 12));
      expect(
        announced.fundsUntil(plannerNow),
        skinTimeOf(kr.outfit(announcedId)!.sales.single.start),
      );

      final rerun = now.entry(announcedRerunId)!;
      expect(rerun.timing, OutfitTiming.announced);
      expect(rerun.isRerun, isTrue);
      expect(rerun.sale, kr.outfit(announcedRerunId)!.sales.last);
    });

    test('the delay is the median of the last half year', () {
      // The fixture's releases, in days: 0 to 171, one of each length.
      final delay = calendar().delayAfter('cn')! / _day;
      expect(delay, inInclusiveRange(150, 170));
    });

    test('an outfit only CN has is expected a delay later', () {
      final now = calendar();
      final entry = now.entry(aheadId)!;
      expect(entry.timing, OutfitTiming.estimated);
      expect(entry.isRerun, isFalse);
      expect(
        entry.estimatedAt,
        kr.outfit(aheadId)!.sales.first.start + now.delayAfter('cn')!,
      );
      expect(entry.month, DateTime(2027));
      // Counted to the first day of the month, not to a day we do not know.
      expect(entry.fundsUntil(plannerNow), DateTime(2027));
    });

    test('an estimate whose month is over is none', () {
      expect(calendar().entry(neverId)!.timing, OutfitTiming.undated);
      expect(calendar().entry(neverId)!.month, isNull);
      // In the middle of the estimated month it still holds.
      final entry = calendar().entry(aheadId)!;
      final late = DateTime(entry.month!.year, entry.month!.month, 28);
      final then = calendar(now: late).entry(aheadId)!;
      expect(then.timing, OutfitTiming.estimated);
      expect(then.fundsUntil(late), late);
      expect(
        calendar(now: DateTime(2027, 2)).entry(aheadId)!.timing,
        OutfitTiming.undated,
      );
    });

    test('a rerun CN had and this region not yet is estimated too', () {
      final entry = calendar().entry(rerunAheadId)!;
      expect(entry.timing, OutfitTiming.estimated);
      expect(entry.isRerun, isTrue);
      expect(entry.month, DateTime(2027));
    });

    test('an outfit without a sale in sight shows its last one', () {
      final entry = calendar().entry(pastId)!;
      expect(entry.timing, OutfitTiming.past);
      expect(entry.sale, kr.outfit(pastId)!.sales.last);
      expect(entry.fundsUntil(plannerNow), isNull);
    });

    test('without the region ahead there are no estimates', () {
      final now = calendar(ahead: const {});
      expect(now.delayAfter('cn'), isNull);
      expect(now.entry(aheadId)!.timing, OutfitTiming.undated);
      expect(now.entry(rerunAheadId)!.timing, OutfitTiming.past);
      expect(now.entry(announcedId)!.timing, OutfitTiming.announced);
    });

    test('an unknown outfit has no entry', () {
      expect(calendar().entry('char_none@x#1'), isNull);
    });

    test('two shared releases are too few for a delay', () {
      final own = [
        for (var i = 0; i < 3; i++)
          _outfit('o$i', _at(2026, 10, i + 1), const []),
      ];
      final theirs = [
        for (var i = 0; i < 3; i++)
          _outfit('o$i', _at(2026, 5, i + 1), const []),
      ];
      SkinPlannerCalendar of(int count) => SkinPlannerCalendar(
            data: SkinsData(outfits: own.take(count).toList()),
            ahead: {'cn': SkinsData(outfits: theirs)},
            now: plannerNow,
          );
      expect(of(2).delayAfter('cn'), isNull);
      expect(of(3).delayAfter('cn'), 153 * _day);
    });

    group('a rerun of CN', () {
      // Every release came here 153 days later.
      const lag = 153 * _day;
      PlannerOutfit entry(List<int> own, List<int> theirs) {
        final fill = [for (var i = 0; i < 3; i++) _at(2026, 10, i + 1)];
        return SkinPlannerCalendar(
          data: SkinsData(
            outfits: [
              for (final (i, at) in fill.indexed) _outfit('o$i', at, const []),
              _outfit('a', own.first, own),
            ],
          ),
          ahead: {
            'cn': SkinsData(
              outfits: [
                for (final (i, at) in fill.indexed)
                  _outfit('o$i', at - lag, const []),
                _outfit('a', theirs.first, theirs),
              ],
            ),
          },
          now: plannerNow,
        ).entry('a')!;
      }

      final first = _at(2025, 6, 1);
      final again = _at(2026, 10, 25);

      test('is expected a delay later', () {
        final next = entry([first + lag], [first, again]);
        expect(next.timing, OutfitTiming.estimated);
        expect(next.estimatedAt, again + lag);
      });

      test('is not taken for one held here in the same weeks', () {
        // That one answers a sale CN had half a year before.
        final next = entry(
          [first + lag, again + 6 * _day],
          [first, again - lag, again],
        );
        expect(next.timing, OutfitTiming.estimated);
        expect(next.estimatedAt, again + lag);
      });

      test('held by both at once does not come again', () {
        expect(
          entry([first + lag, again], [first, again]).timing,
          OutfitTiming.past,
        );
      });
    });

    group('sections', () {
      List<(OutfitTiming, DateTime?)> heads(List<PlannerSection> sections) =>
          [for (final section in sections) (section.timing, section.month)];
      List<String> idsOf(PlannerSection section) =>
          [for (final entry in section.outfits) entry.id];

      test('run from what is on sale to what has no date', () {
        final sections = calendar().sections();
        expect(heads(sections), [
          (OutfitTiming.onSale, null),
          (OutfitTiming.announced, DateTime(2026, 12)),
          (OutfitTiming.announced, DateTime(2027)),
          (OutfitTiming.announced, DateTime(2027, 2)),
          (OutfitTiming.announced, DateTime(2027, 4)),
          (OutfitTiming.announced, DateTime(2027, 5)),
          (OutfitTiming.undated, null),
          (OutfitTiming.past, null),
        ]);
        expect(idsOf(sections.first).last, 'char_4080_lin@littlePony#1');
        expect(
          idsOf(sections[1]),
          [announcedId, announcedRerunId, announcedLaterId],
        );
        expect(idsOf(sections[2]), containsAll([aheadId, rerunAheadId]));
        expect(idsOf(sections[6]), [neverId]);
        final past = sections.last.outfits;
        expect(
          past.map((e) => e.sale!.start),
          orderedEquals(
            [...past.map((e) => e.sale!.start)]..sort((a, b) => b - a),
          ),
        );
      });

      test('leave out what the store never sold', () {
        final ids = {
          for (final section in calendar().sections()) ...idsOf(section),
        };
        expect(ids, isNot(contains(giftId)));
        expect(ids, isNot(contains(aheadGiftId)));
        expect(calendar().entry(aheadGiftId)!.timing, OutfitTiming.undated);
      });

      test('without reruns show only what was never sold here', () {
        final sections = calendar().sections(reruns: false);
        final entries = [for (final s in sections) ...s.outfits];
        expect(entries.any((entry) => entry.isRerun), isFalse);
        expect(entries.any((e) => e.timing == OutfitTiming.past), isFalse);
        expect(
          entries.map((e) => e.id),
          containsAll([onSaleId, announcedId, aheadId, neverId]),
        );
      });

      test('show what the filter lets through', () {
        final sections =
            calendar().sections(shows: (outfit) => outfit.id == aheadId);
        expect([for (final s in sections) ...idsOf(s)], [aheadId]);
      });
    });
  });

  test('an outfit from another region goes by the delay behind that one', () {
    final calendar = SkinPlannerCalendar(
      data: plannerFixture('tw'),
      ahead: {'cn': cn, 'en': plannerFixture('en')},
      now: plannerNow,
    );
    int days(String source) => (calendar.delayAfter(source)! / _day).round();
    expect((days('cn'), days('en')), (190, 29));
    // Sold in EN from 2026-12-17, and in CN from 2026-07-31.
    expect(calendar.entry(onSaleId)!.outfit.unreleasedSource, 'en');
    expect(calendar.entry(onSaleId)!.month, DateTime(2027));
    expect(calendar.entry(aheadId)!.outfit.unreleasedSource, 'cn');
    expect(calendar.entry(aheadId)!.month, DateTime(2027, 2));
  });

  group('PlannerBudget', () {
    PlannerBudget budget(
      List<String> ids, {
      int owned = 0,
      int income = 0,
      Map<String, int> prices = const {},
    }) =>
        PlannerBudget.of(
          entries: [for (final id in ids) calendar().entry(id)!],
          owned: owned,
          income: income,
          priceOf: (entry) => prices[entry.id],
          now: plannerNow,
        );

    test('buys in the order of the sales and counts full months', () {
      final result = budget(
        // CN had its last one on 2026-12-01: May 2027.
        ['char_188_helage@snow#9', neverId, aheadId, announcedId, onSaleId],
        owned: 30,
        income: 7,
        prices: {
          'char_188_helage@snow#9': 11,
          neverId: 13,
          aheadId: 17,
          announcedId: 5,
          onSaleId: 3,
        },
      );
      expect(
        [
          for (final step in result.steps)
            (step.entry.id, step.income, step.left),
        ],
        [
          (onSaleId, 0, 27),
          (announcedId, 0, 22),
          // To 1 January, not a month yet.
          (aheadId, 0, 5),
          // To 1 May: 20 December to 20 April.
          ('char_188_helage@snow#9', 28, 22),
          // No date, so nothing more comes in for it.
          (neverId, 28, 9),
        ],
      );
      expect(result.needed, 49);
      expect(result.income, 28);
      expect(result.left, 9);
      expect(result.isEstimate, isTrue);
      expect(result.unpriced, 0);
      expect(result.firstShort, isNull);
    });

    test('names the first purchase the prime does not reach', () {
      final result = budget(
        [onSaleId, announcedId, 'char_188_helage@snow#9'],
        owned: 4,
        income: 10,
        prices: {onSaleId: 3, announcedId: 5, 'char_188_helage@snow#9': 1},
      );
      expect(result.firstShort!.entry.id, announcedId);
      expect(result.firstShort!.left, -4);
      // The income of the months after makes up for it.
      expect(result.left, 35);
    });

    test('an estimate less than a month away is one too', () {
      // January: nothing has come in by the 1st, and one more by the 20th.
      final result =
          budget([aheadId], owned: 10, income: 6, prices: {aheadId: 15});
      expect((result.income, result.left), (0, -5));
      expect(result.isEstimate, isTrue);
      expect(result.firstShort!.isEstimate, isTrue);
      expect(result.firstShort!.isDateEstimate, isTrue);

      // Without an income the sum is the same whenever the sale starts.
      final fixed = budget([aheadId], owned: 10, prices: {aheadId: 15});
      expect(fixed.isEstimate, isFalse);
      expect(fixed.firstShort!.isEstimate, isFalse);
      expect(fixed.firstShort!.isDateEstimate, isTrue);
    });

    test('exact dates before an estimated month stay exact', () {
      final result = budget([onSaleId, announcedId, aheadId], income: 6);
      expect(
        [for (final step in result.steps) step.isEstimate],
        [false, false, true],
      );
      expect(
        [for (final step in result.steps) step.isDateEstimate],
        [false, false, true],
      );
    });

    test('a date after the estimated month makes the income exact again', () {
      PlannerOutfit announced(int day) => PlannerOutfit(
            outfit: _outfit('a', 0, [_at(2027, 2, day)]),
            timing: OutfitTiming.announced,
            sale: OutfitSale(start: _at(2027, 2, day), end: _at(2027, 3, 20)),
          );
      PlannerBudget after(int estimatedMonth) => PlannerBudget.of(
            entries: [
              announced(10),
              PlannerOutfit(
                outfit: _outfit('b', 0, const []),
                timing: OutfitTiming.estimated,
                estimatedAt: _at(2027, estimatedMonth, 20),
              ),
            ],
            owned: 0,
            income: 6,
            priceOf: (_) => 1,
            now: plannerNow,
          );
      final exact = after(1);
      expect([for (final step in exact.steps) step.entry.id], ['b', 'a']);
      expect(exact.steps.first.isEstimate, isTrue);
      expect(exact.isEstimate, isFalse);
      // In the same month, the estimated sale may well be the later one.
      final same = after(2);
      expect([for (final step in same.steps) step.entry.id], ['b', 'a']);
      expect(same.isEstimate, isTrue);
      expect(same.steps.last.isDateEstimate, isTrue);
    });

    test('an outfit without a price is counted, not summed', () {
      final result = budget(
        [onSaleId, announcedId],
        owned: 4,
        prices: {announcedId: 1},
      );
      expect(result.unpriced, 1);
      expect(result.needed, 1);
      expect(result.steps.first.price, isNull);
      expect(result.steps.first.left, 4);
      expect(result.left, 3);
    });

    test('without outfits the prime stays', () {
      final result = budget(const [], owned: 12, income: 5);
      expect((result.needed, result.income, result.left), (0, 0, 12));
      expect(result.isEstimate, isFalse);
    });
  });

  test('wholeMonthsBetween counts full months', () {
    final from = DateTime(2026, 1, 31, 10);
    expect(wholeMonthsBetween(from, from), 0);
    expect(wholeMonthsBetween(from, DateTime(2025)), 0);
    expect(wholeMonthsBetween(from, DateTime(2026, 2, 28, 9)), 0);
    expect(wholeMonthsBetween(from, DateTime(2026, 2, 28, 10)), 1);
    expect(wholeMonthsBetween(from, DateTime(2026, 3, 30)), 1);
    expect(wholeMonthsBetween(from, DateTime(2027, 1, 31, 10)), 12);
  });
}
