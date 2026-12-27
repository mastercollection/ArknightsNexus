import 'dart:convert';

import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/packs/gacha.dart';
import 'package:arknight_nexus/services/gacha_odds.dart';
import 'package:arknight_nexus/services/gacha_planner_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures/packs/gacha/gacha_fixture.dart';
import '../support/fixtures/packs/gacha/planner/planner_fixture.dart';

void main() {
  final data = gachaFixtureData();
  final events = plannerFixtureEvents();

  /// Five KR banners of the fixture are open then, two are announced.
  final now = DateTime.utc(2026, 12, 26, 13);
  final today = gachaDayOf(now.toLocal());

  const nothing = GachaIncomeSettings(
    switches: {
      GachaIncomeSource.daily: false,
      GachaIncomeSource.weekly: false,
      GachaIncomeSource.annihilation: false,
      GachaIncomeSource.monthlyPermits: false,
    },
  );

  GachaLedger ledger(
    GachaPlan plan, {
    GachaHoldings? holdings,
    GachaData? of,
    DateTime? at,
    EventsData? withEvents,
    bool includeUnreleased = true,
  }) =>
      gachaLedger(
        data: of ?? data,
        plan: plan,
        holdings: holdings ?? GachaHoldings(day: today),
        now: at ?? now,
        events: withEvents,
        includeUnreleased: includeUnreleased,
      );

  GachaLedgerRow row(GachaLedger ledger, String id) =>
      ledger.rows.singleWhere((row) => row.id == id);

  Map<GachaIncomeKind, int> times(Iterable<GachaIncomeLine> lines) =>
      {for (final line in lines) line.kind: line.times};

  group('days', () {
    test('are calendar days', () {
      expect(gachaDayOf(DateTime(1970, 1, 2, 23, 59)), 1);
      expect(
        gachaDayOf(DateTime(2026, 12, 31)) - gachaDayOf(DateTime(2026, 1, 1)),
        364,
      );
      expect(gachaDateOf(gachaDayOf(DateTime(2026, 3, 29))).day, 29);
    });

    test('count the first days of months in between', () {
      int starts(DateTime from, DateTime to) =>
          gachaMonthStarts(gachaDayOf(from), gachaDayOf(to));
      expect(starts(DateTime(2026, 12, 26), DateTime(2026, 12, 31)), 0);
      expect(starts(DateTime(2026, 12, 26), DateTime(2027, 1, 1)), 1);
      expect(starts(DateTime(2026, 12, 1), DateTime(2026, 12, 31)), 0);
      expect(starts(DateTime(2026, 11, 30), DateTime(2027, 2, 1)), 3);
      expect(starts(DateTime(2027, 1, 5), DateTime(2026, 12, 1)), 0);
    });
  });

  group('the schedule', () {
    test('has the open banners, the announced and the estimated ones', () {
      final rows = gachaSchedule(data, now: now);
      expect(
        [
          for (final row in rows)
            if (!row.isEstimate) row.id,
        ],
        [
          'CLASSIC_DOUBLE_KR_42_0_5',
          'SINGLE_KR_43_0_1',
          'DOUBLE_KR_43_0_2',
          'SINGLE_KR_43_0_3',
          'RETURN_KR_41_0_1',
          'CLASSIC_DOUBLE_KR_43_0_1',
          'DOUBLE_KR_43_0_4',
        ],
      );
      expect(rows.where((row) => row.isOpen), hasLength(5));
      expect(
        rows.where((row) => row.isOpen).map((row) => row.day),
        everyElement(today),
      );
      final days = [for (final row in rows) row.day];
      expect(days, [...days]..sort());
    });

    test('puts an estimated banner on the first day of its month', () {
      final rows = gachaSchedule(data, now: now);
      final limited = rows.singleWhere((row) => row.id == 'LIMITED_79_0_1');
      expect(limited.isEstimate, isTrue);
      final date = gachaDateOf(limited.day);
      final estimate = DateTime.fromMillisecondsSinceEpoch(
        limited.pool.estimatedOpenTime! * 1000,
      );
      expect(
        (date.year, date.month, date.day),
        (estimate.year, estimate.month, 1),
      );
      // Within that month it is not put into the past.
      final later = gachaSchedule(
        data,
        now: estimate.add(const Duration(days: 1)),
      ).singleWhere((row) => row.id == 'LIMITED_79_0_1');
      expect(
        later.day,
        gachaDayOf(estimate.add(const Duration(days: 1))),
      );
    });

    test('leaves unreleased banners out when they are hidden', () {
      final rows = gachaSchedule(data, now: now, includeUnreleased: false);
      expect(rows, hasLength(7));
      expect(rows.where((row) => row.isEstimate), isEmpty);
    });

    test('puts custom banners between the others', () {
      final day = gachaDayOf(DateTime(2026, 12, 30));
      final rows = gachaSchedule(
        data,
        now: now,
        custom: [
          GachaCustomBanner(
            id: 'custom:1',
            name: 'Mine',
            day: day,
            ruleType: 'LIMITED',
          ),
        ],
      );
      final index = rows.indexWhere((row) => row.isCustom);
      expect(rows[index].day, day);
      expect(rows[index + 1].id, 'DOUBLE_KR_43_0_4');
      // It has the guarantee the newest limited banner has, for no one by
      // name.
      final guarantee = rows[index].pool.guarantee!;
      expect((guarantee.pulls, guarantee.operatorId), (300, null));
    });
  });

  group('regular income', () {
    // From the 26th of December to the 1st of March: 65 days, 9 weeks and
    // three first days of a month.
    final since = GachaHoldings(day: gachaDayOf(DateTime(2026, 12, 26)));
    GachaPlan plan({GachaIncomeSettings income = const GachaIncomeSettings()}) {
      GachaCustomBanner banner(int number, DateTime date) => GachaCustomBanner(
            id: 'custom:$number',
            name: '$number',
            day: gachaDayOf(date),
            ruleType: 'DOUBLE',
          );
      return GachaPlan(
        income: income,
        custom: [
          banner(1, DateTime(2027, 1, 5)),
          banner(2, DateTime(2027, 3, 1)),
        ],
      );
    }

    GachaWallet sum(GachaLedger ledger, String until) {
      var wallet = const GachaWallet();
      for (final row in ledger.rows) {
        for (final line in row.income) {
          wallet += line.gives;
        }
        if (row.id == until) {
          break;
        }
      }
      return wallet;
    }

    test('counts full days, full weeks and first days of a month', () {
      final result = ledger(
        plan(),
        holdings: since,
        includeUnreleased: false,
        at: DateTime(2026, 12, 26, 12),
      );
      final early = sum(result, 'custom:1');
      expect(early.orundum, 10 * 100 + 1 * (500 + 1800));
      expect(early.permits, 1);
      final late = sum(result, 'custom:2');
      expect(late.orundum, 65 * 100 + 9 * (500 + 1800));
      expect(late.permits, 3);
      expect(
        times(row(result, 'custom:2').income),
        {
          GachaIncomeKind.daily: 55,
          GachaIncomeKind.weekly: 8,
          GachaIncomeKind.annihilation: 8,
          GachaIncomeKind.monthlyPermits: 2,
        },
      );
    });

    test('takes the switches and the numbers of the user', () {
      final result = ledger(
        plan(
          income: nothing
              .withSwitch(GachaIncomeSource.monthlyCard, on: true)
              .withSwitch(GachaIncomeSource.annihilation, on: true)
              .withAmount(GachaIncomeSource.annihilation, 1200)
              .withOtherPulls(5),
        ),
        holdings: since,
        includeUnreleased: false,
        at: DateTime(2026, 12, 26, 12),
      );
      final wallet = sum(result, 'custom:2');
      expect(wallet.orundum, 65 * 200 + 9 * 1200);
      expect(wallet.permits, 15);
    });

    test('counts from the day the holdings were entered', () {
      final result = ledger(
        plan(),
        holdings: GachaHoldings(day: gachaDayOf(DateTime(2026, 12, 12))),
        includeUnreleased: false,
        at: DateTime(2026, 12, 26, 12),
      );
      // The first open banner already has 14 days of income.
      expect(
        times(result.rows.first.income),
        {
          GachaIncomeKind.daily: 14,
          GachaIncomeKind.weekly: 2,
          GachaIncomeKind.annihilation: 2,
        },
      );
    });

    test('counts for every currency from its own day', () {
      GachaLedger with_(Map<GachaCurrency, GachaEntry> entered) => ledger(
            GachaPlan(
              custom: plan().custom,
              income: const GachaIncomeSettings(otherPulls: 2),
            ),
            holdings: GachaHoldings(
              day: gachaDayOf(DateTime(2026, 11, 20)),
              orundum: 600,
            ).withEntries(entered),
            includeUnreleased: false,
            at: DateTime(2026, 12, 26, 12),
          );
      final day = gachaDayOf(DateTime(2026, 12, 26));
      expect(
        times(with_({}).rows.first.income),
        {
          GachaIncomeKind.daily: 36,
          GachaIncomeKind.weekly: 5,
          GachaIncomeKind.annihilation: 5,
          GachaIncomeKind.monthlyPermits: 1,
          GachaIncomeKind.other: 1,
        },
      );
      // Entering the permits of today leaves the orundum its 36 days.
      final permits = with_({GachaCurrency.permits: (count: 7, day: day)});
      expect(
        times(permits.rows.first.income),
        {
          GachaIncomeKind.daily: 36,
          GachaIncomeKind.weekly: 5,
          GachaIncomeKind.annihilation: 5,
        },
      );
      expect(
        permits.rows.first.available,
        7 + (600 + 36 * 100 + 5 * 2300) ~/ 600,
      );
      // And the other way round.
      expect(
        times(
          with_({GachaCurrency.orundum: (count: 0, day: day)})
              .rows
              .first
              .income,
        ),
        {GachaIncomeKind.monthlyPermits: 1, GachaIncomeKind.other: 1},
      );
      // The months after it count once.
      final late = sum(permits, 'custom:2');
      expect(late.permits, 3 * (1 + 2));
    });

    test('of a month is 30 days, four weeks and one sign-in', () {
      final wallet = gachaMonthlyIncome(
        const GachaIncomeSettings(otherPulls: 2),
        data.income,
      );
      expect((wallet.orundum, wallet.permits), (30 * 100 + 4 * 2300, 3));
    });

    test('is nothing for a pack without the tables, and pulls still cost', () {
      final old = GachaData(pools: data.pools);
      final result = ledger(
        const GachaPlan(),
        holdings: GachaHoldings(day: today - 30, orundum: 6000),
        of: old,
      );
      expect(result.rows.expand((row) => row.income), isEmpty);
      expect(result.rows.first.available, 10);
    });
  });

  group('sign-in events', () {
    final since = gachaDayOf(DateTime(2026, 11, 1));
    final at = DateTime.utc(2026, 11, 24, 13);

    test('that begin after the holdings count on the next banner', () {
      final result = ledger(
        const GachaPlan(income: nothing),
        holdings: GachaHoldings(day: since),
        at: at,
        withEvents: events,
      );
      final first = result.rows.first;
      expect(
        {for (final line in first.income) line.eventName: line.gives.orundum},
        {'사냥의 나날': 600, "'햇빛이여 비추소서' 출석 이벤트": 200},
      );
      // The tickets of act58sign are this banner's own.
      expect((first.id, first.available), ('LINKAGE_KR_42_0_5', 21));
      expect(result.rows[1].income, isEmpty, reason: 'counted once');
    });

    test('count for a currency only after its own day', () {
      GachaLedgerRow first(Map<GachaCurrency, GachaEntry> entered) => ledger(
            const GachaPlan(income: nothing),
            holdings: GachaHoldings(day: since).withEntries(entered),
            at: at,
            withEvents: events,
          ).rows.first;
      final day = gachaDayOf(at);
      expect(
        first({GachaCurrency.permits: (count: 0, day: day)}).income,
        hasLength(2),
      );
      expect(
        first({GachaCurrency.orundum: (count: 0, day: day)})
            .income
            .where((line) => line.gives.orundum > 0),
        isEmpty,
      );
    });

    test('from before are in the holdings already', () {
      final result = ledger(
        const GachaPlan(income: nothing),
        holdings: GachaHoldings(day: gachaDayOf(at)),
        at: at,
        withEvents: events,
      );
      expect(result.rows.expand((row) => row.income), isEmpty);
    });

    test('can be left out of a banner', () {
      final all = ledger(
        const GachaPlan(income: nothing),
        holdings: GachaHoldings(day: since),
        at: at,
        withEvents: events,
      );
      final id = all.rows.first.id;
      final without = ledger(
        GachaPlan(
          income: nothing,
          rows: {id: const GachaRowPlan(signIn: false)},
        ),
        holdings: GachaHoldings(day: since),
        at: at,
        withEvents: events,
      );
      final lines = without.rows.first.income;
      expect(lines, hasLength(2), reason: 'they stay listed');
      expect(lines.every((line) => !line.counted), isTrue);
      expect(without.rows.first.after.orundum, 0);
      expect(all.rows.first.after.orundum, 800);
    });

    test('give prime, and kernel permits for kernel banners alone', () {
      final result = ledger(
        const GachaPlan(income: nothing),
        holdings: GachaHoldings(day: gachaDayOf(DateTime(2026, 4, 1))),
        withEvents: events,
      );
      final after = result.rows.first.after;
      expect((after.prime, after.kernelPermits), (6, 7));
      expect(row(result, 'SINGLE_KR_43_0_1').kernelPulls, 0);
      expect(row(result, 'CLASSIC_DOUBLE_KR_42_0_5').kernelPulls, 7);
      expect(row(result, 'CLASSIC_DOUBLE_KR_43_0_1').kernelPulls, 7);
    });
  });

  group('estimates for events', () {
    final income = nothing
        .withAllowance(GachaEventGroup.story, 5)
        .withAllowance(GachaEventGroup.mini, 2)
        .withAllowance(GachaEventGroup.collaboration, 10);

    test('are nothing until the user sets one', () {
      final result = ledger(
        const GachaPlan(income: nothing),
        withEvents: events,
      );
      expect(result.rows.expand((row) => row.income), isEmpty);
    });

    test('tell story, mini and collaboration events apart', () {
      final result = ledger(
        GachaPlan(income: income),
        holdings: GachaHoldings(day: gachaDayOf(DateTime(2026, 11, 1))),
        withEvents: events,
      );
      final groups = {
        for (final line in result.rows.expand((row) => row.income))
          if (line.kind == GachaIncomeKind.allowance)
            line.eventName: (line.group, line.gives.permits),
      };
      expect(groups, {
        '붉게 물든 벨벳 (재개방)': (GachaEventGroup.story, 5),
        '밀림의 화근': (GachaEventGroup.mini, 2),
        '불을 쫓는 낙엽 (재개방)': (GachaEventGroup.collaboration, 10),
        '진지 축구 챔피언십': (GachaEventGroup.mini, 2),
        '포영을 뚫는 창뢰': (GachaEventGroup.collaboration, 10),
        '直到大地变成一颗酸橙': (GachaEventGroup.story, 5),
        '奇象巡展': (GachaEventGroup.mini, 2),
        '墟·复刻': (GachaEventGroup.story, 5),
        '月行水上': (GachaEventGroup.collaboration, 10),
      });
    });

    test('count no unreleased event when they are hidden', () {
      final result = ledger(
        GachaPlan(income: income),
        withEvents: events,
        includeUnreleased: false,
      );
      expect(result.rows.expand((row) => row.income), isEmpty);
    });
  });

  group('pulls for one banner', () {
    test('two tickets of ten are 20 pulls', () {
      expect(gachaTicketPullsOf(data, events, 'LINKAGE_KR_42_0_5'), 20);
      expect(gachaTicketPullsOf(data, events, 'LIMITED_KR_42_0_1'), 10);
    });

    test('a ticket no sign-in gives counts for nothing', () {
      // The table links two tickets to this banner.
      expect(
        data.tickets.where((entry) => entry.poolId == 'SINGLE_KR_43_0_1'),
        isNotEmpty,
      );
      expect(gachaTicketPullsOf(data, events, 'SINGLE_KR_43_0_1'), 0);
      expect(gachaTicketPullsOf(data, null, 'LINKAGE_KR_42_0_5'), 0);
    });

    test('free pulls are one for every day of the window', () {
      expect(gachaFreePullsOf(data, 'LIMITED_KR_42_0_1'), 14);
      expect(gachaFreePullsOf(data, 'LIMITED_79_0_1'), 14);
      expect(gachaFreePullsOf(data, 'SINGLE_KR_43_0_1'), 0);
    });

    test('free pulls of days that have passed are gone', () {
      final pool = data.pool('LIMITED_KR_42_0_1')!;
      DateTime at(int seconds) =>
          DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
      int left(DateTime now) => gachaFreePullsOf(data, pool.id, now: now);
      expect(left(at(pool.openTime - 5 * 86400)), 14);
      expect(left(at(pool.openTime)), 14);
      expect(left(at(pool.endTime - 3 * 86400)), 3);
      expect(left(at(pool.endTime - 3600)), 1);
      expect(left(at(pool.endTime + 1)), 0);
      expect(
        row(
          ledger(const GachaPlan(), at: at(pool.endTime - 3600)),
          pool.id,
        ).freeDefault,
        1,
      );
      // The dates of an unreleased banner are those of its source region.
      expect(
        gachaFreePullsOf(
          data,
          'LIMITED_79_0_1',
          now: DateTime.utc(2027, 6),
        ),
        14,
      );
    });

    test('are spent first and do not carry over', () {
      final result = ledger(
        const GachaPlan(
          income: nothing,
          rows: {'LIMITED_79_0_1': GachaRowPlan(pulls: 20, ticketPulls: 10)},
        ),
        holdings: GachaHoldings(day: today, orundum: 6000),
      );
      final limited = row(result, 'LIMITED_79_0_1');
      expect((limited.freePulls, limited.ticketPulls), (14, 10));
      expect((limited.freeDefault, limited.ticketDefault), (14, 0));
      expect(limited.available, 34);
      expect(limited.spending.freePulls, 14);
      expect(limited.spending.ticketPulls, 6);
      expect(limited.spending.orundum, 0);
      expect(limited.remaining, 10);
      final next = result.rows[result.rows.indexOf(limited) + 1];
      expect(next.available, 10);
    });
  });

  group('spending', () {
    test('takes permits, then orundum, and goes down the list', () {
      final result = ledger(
        const GachaPlan(
          income: nothing,
          rows: {
            'SINGLE_KR_43_0_1': GachaRowPlan(pulls: 12),
            'DOUBLE_KR_43_0_4': GachaRowPlan(pulls: 10),
          },
        ),
        holdings: GachaHoldings(day: today, orundum: 7000, permits: 10),
      );
      final first = row(result, 'SINGLE_KR_43_0_1');
      expect(first.available, 21);
      expect((first.spending.permits, first.spending.orundum), (10, 1200));
      expect((first.after.orundum, first.remaining), (5800, 9));
      final second = row(result, 'DOUBLE_KR_43_0_4');
      expect(second.available, 9);
      expect(second.spending.missing, 1);
      expect(second.after.orundum, 400);
      expect(result.plannedPulls, 22);
      expect(result.total.orundum, 6600);
      expect(result.total.missing, 1);
      expect(result.lastPlanned!.id, 'DOUBLE_KR_43_0_4');
    });

    test('uses kernel permits once over all kernel banners', () {
      final result = ledger(
        const GachaPlan(
          income: nothing,
          rows: {
            'CLASSIC_DOUBLE_KR_42_0_5': GachaRowPlan(pulls: 5),
            'CLASSIC_DOUBLE_KR_43_0_1': GachaRowPlan(pulls: 5),
          },
        ),
        holdings: GachaHoldings(day: today, permits: 10, kernelPermits: 7),
      );
      expect(
        row(result, 'CLASSIC_DOUBLE_KR_42_0_5').spending.kernelPermits,
        5,
      );
      final second = row(result, 'CLASSIC_DOUBLE_KR_43_0_1');
      expect(second.kernelPulls, 2);
      expect((second.spending.kernelPermits, second.spending.permits), (2, 3));
      expect(second.remaining, 7);
    });

    test('converts prime last, and only as much as it needs', () {
      const rows = {'SINGLE_KR_43_0_1': GachaRowPlan(pulls: 2)};
      final holdings = GachaHoldings(day: today, orundum: 700, prime: 5);
      final off = ledger(
        const GachaPlan(income: nothing, rows: rows),
        holdings: holdings,
      );
      expect(row(off, 'SINGLE_KR_43_0_1').available, 1);
      expect(row(off, 'SINGLE_KR_43_0_1').spending.missing, 1);

      final on = ledger(
        const GachaPlan(income: nothing, rows: rows, convertPrime: true),
        holdings: holdings,
      );
      final banner = row(on, 'SINGLE_KR_43_0_1');
      // 700 + 900 are two pulls; 1,200 need 500 more, which is 3 prime.
      expect(banner.available, 2);
      expect((banner.spending.orundum, banner.spending.prime), (700, 3));
      expect((banner.after.orundum, banner.after.prime), (40, 2));
      expect(banner.spending.missing, 0);
    });
  });

  group('the pulls since the last six-star', () {
    test('go on after the planned pulls of a group', () {
      final result = ledger(
        GachaPlan(
          income: nothing,
          pity: {
            'standard': GachaPityEntry(count: 40, from: today),
            'kernel': GachaPityEntry(count: 12, from: today),
          },
          rows: const {'SINGLE_KR_43_0_1': GachaRowPlan(pulls: 30)},
        ),
      );
      final first = row(result, 'SINGLE_KR_43_0_1');
      expect((first.pity.known, first.pityCarried), (40, false));
      final next = row(result, 'DOUBLE_KR_43_0_4');
      expect((next.pity.known, next.pityCarried), (null, true));
      expect(next.pity.mean, closeTo(12.4567105, 0.0000001));
      final kernel = row(result, 'CLASSIC_DOUBLE_KR_43_0_1');
      expect((kernel.pity.known, kernel.pityCarried), (12, false));
      // A limited banner has a count of its own.
      final limited = row(result, 'LIMITED_79_0_1');
      expect((limited.pity.known, limited.pityCarried), (0, false));
    });

    test('10 and 10 pulls on two banners are 20 on one', () {
      final split = ledger(
        const GachaPlan(
          income: nothing,
          rows: {
            'SINGLE_KR_43_0_1': GachaRowPlan(pulls: 10),
            'DOUBLE_KR_43_0_4': GachaRowPlan(pulls: 10),
          },
        ),
      );
      final last = split.rows.lastWhere((row) => row.pityGroup == 'standard');
      // 0.98 to the 20th have had none.
      expect(1 - last.pity.chances[20], closeTo(0.332392028, 0.000000001));
    });

    test('follow the recorded pulls since the day of the six-star', () {
      GachaLedgerRow of(GachaPityEntry? entry) => row(
            ledger(
              GachaPlan(
                income: nothing,
                pity: {if (entry != null) 'standard': entry},
                rows: {
                  // Over since the summer, but it had the same count.
                  'SINGLE_KR_38_0_7': GachaRowPlan(
                    records: [GachaRecord(day: today - 9, pulls: 20)],
                  ),
                  'SINGLE_KR_43_0_1': GachaRowPlan(
                    records: [
                      GachaRecord(day: today - 2, pulls: 15),
                      GachaRecord(day: today, pulls: 7),
                    ],
                  ),
                  // Not in the count of the others.
                  'LIMITED_KR_42_0_1': GachaRowPlan(
                    records: [GachaRecord(day: today - 2, pulls: 99)],
                  ),
                },
              ),
            ),
            'SINGLE_KR_43_0_1',
          );
      expect(of(null).pity.known, 42);
      expect(of(GachaPityEntry.sixOn(today - 5)).pity.known, 22);
      // The order on the day itself is not known: they were before.
      expect(of(GachaPityEntry.sixOn(today - 2)).pity.known, 7);
      expect(of(GachaPityEntry.sixOn(today)).pity.known, 0);
      expect(of(GachaPityEntry(count: 3, from: today - 2)).pity.known, 25);
    });

    test('that nobody can have had are expected ones', () {
      final result = ledger(
        GachaPlan(
          income: nothing,
          rows: {
            'SINGLE_KR_43_0_1': GachaRowPlan(
              records: [GachaRecord(day: today, pulls: 120)],
            ),
          },
        ),
      );
      final first = row(result, 'SINGLE_KR_43_0_1');
      expect((first.count.today, first.count.isImpossible), (120, true));
      expect(first.pity.known, isNull);
      expect(first.pity.mean, closeTo(GachaPity.at(0).after(120).mean, 1e-9));
    });

    test('a target that came does not go with all pulls without one', () {
      bool misses(GachaPityEntry? entry) => row(
            ledger(
              GachaPlan(
                income: nothing,
                pity: {if (entry != null) 'standard': entry},
                rows: {
                  'SINGLE_KR_43_0_1': GachaRowPlan(
                    came: const {'a'},
                    records: [GachaRecord(day: today - 1, pulls: 30)],
                  ),
                },
              ),
            ),
            'SINGLE_KR_43_0_1',
          ).count.missesSix;
      expect(misses(null), isTrue);
      expect(misses(GachaPityEntry.sixOn(today - 3)), isTrue);
      expect(misses(GachaPityEntry.sixOn(today - 1)), isFalse);
      // 29 can have come after it, 30 cannot.
      expect(misses(GachaPityEntry(count: 29, from: today)), isFalse);
      expect(misses(GachaPityEntry(count: 30, from: today)), isTrue);
    });

    group('with a target that came and no day', () {
      const over = 'SINGLE_KR_38_0_7';
      const next = 'SINGLE_KR_43_0_1';
      const other = 'DOUBLE_KR_43_0_2';
      GachaPlan plan({
        String on = over,
        int pulls = 70,
        GachaPityEntry? entry,
        Map<String, GachaRowPlan> more = const {},
      }) =>
          GachaPlan(
            income: nothing,
            pity: {if (entry != null) 'standard': entry},
            rows: {
              on: GachaRowPlan(
                came: const {'a'},
                records: [GachaRecord(day: today - 9, pulls: pulls)],
              ),
              ...more,
            },
          );
      double any(GachaLedgerRow row) =>
          GachaOdds.anySix.run(10, start: row.pity).chances.last;

      test('is an estimate for every banner of the group', () {
        for (final on in [over, next]) {
          final result = ledger(plan(on: on));
          final standard =
              result.rows.where((row) => row.pityGroup == 'standard');
          expect(standard.length, greaterThan(2));
          for (final row in standard) {
            expect(row.count.missesSix, isTrue, reason: '$on ${row.id}');
            expect(row.count.isImpossible, isFalse);
            expect(row.pity.known, isNull);
            expect(row.pity.mean, inInclusiveRange(10, 40));
            // 70 in a row without one would make it near certain.
            expect(any(row), inInclusiveRange(0.183, 0.4));
          }
          expect(result.counts['standard']!.today, 70);
          final kernel = row(result, 'CLASSIC_DOUBLE_KR_43_0_1');
          expect((kernel.count.missesSix, kernel.pity.known), (false, 0));
        }
        // One pull that brought it was the last six-star.
        expect(
          row(ledger(plan(pulls: 1)), next).pity.chances.first,
          closeTo(1, 1e-12),
        );
      });

      test('goes on with the pulls after it', () {
        final result = ledger(
          plan(
            pulls: 1,
            more: {
              other: GachaRowPlan(
                records: [GachaRecord(day: today, pulls: 5)],
              ),
            },
          ),
        );
        final pity = row(result, next).pity;
        expect(row(result, next).count.sixWithin, 6);
        // Six pulls with one among them: none is 6 back.
        expect(pity.chances[6], 0);
        expect(pity.mean, inInclusiveRange(2, 3));
      });

      test('says so until the day or the number is entered', () {
        for (final entry in [
          GachaPityEntry.sixOn(today - 9),
          GachaPityEntry(count: 12, from: today),
        ]) {
          final count = row(ledger(plan(entry: entry)), next).count;
          expect(count.isEstimate, isFalse);
          expect(count.pity.known, count.today);
        }
        // A day before the pulls that brought it is not the last one's.
        final before = plan(entry: GachaPityEntry.sixOn(today - 10));
        expect(row(ledger(before), next).count.missesSix, isTrue);
      });

      test('stays so when the banner is cleared', () {
        final whole = plan(
          entry: GachaPityEntry(count: 20, from: today - 30),
          more: {
            next: GachaRowPlan(records: [GachaRecord(day: today, pulls: 4)]),
          },
        );
        final before = row(ledger(whole), next);
        expect((before.count.today, before.count.sixWithin), (94, 74));
        final cleared = gachaForget(data, whole, {over});
        final stored = GachaPlan.fromJson(jsonDecode(jsonEncode(cleared)));
        expect(stored.rows.keys, [next]);
        for (final plan in [cleared, stored]) {
          final after = row(ledger(plan), next);
          expect((after.count.today, after.count.sixWithin), (94, 74));
          expect(after.pity.chances, before.pity.chances);
        }
        // More pulls do not make it known, a number does.
        final more = stored.withRow(
          next,
          stored.row(next).withRecord(GachaRecord(day: today, pulls: 3)),
        );
        expect(row(ledger(more), next).count.sixWithin, 77);
        final entered = stored.withPity(
          'standard',
          8,
          today: today,
          records: stored.row(next).records,
        );
        expect(row(ledger(entered), next).pity.known, 8);
        final dated =
            stored.withPityEntry('standard', GachaPityEntry.sixOn(today - 9));
        expect(row(ledger(dated), next).pity.known, 4);
      });

      test('that is accounted for stays a number when cleared', () {
        final cleared = gachaForget(
          data,
          plan(entry: GachaPityEntry.sixOn(today - 9)),
          {over},
        );
        expect(cleared.pity['standard']!.sixWithin, isNull);
        expect(row(ledger(cleared), next).pity.known, 0);
      });
    });

    test('a number the user changes is one of today', () {
      final records = [
        GachaRecord(day: today - 3, pulls: 20),
        GachaRecord(day: today, pulls: 10),
      ];
      int now(GachaPlan plan, [List<GachaRecord> more = const []]) =>
          gachaPityToday(plan.pity['standard'], [...records, ...more]);
      final plan = const GachaPlan()
          .withPity('standard', 5, today: today, records: records);
      expect(now(plan), 5);
      // More of today counts, more of a day before was in the number.
      expect(now(plan, [GachaRecord(day: today, pulls: 4)]), 9);
      expect(now(plan, [GachaRecord(day: today - 1, pulls: 4)]), 5);

      // The day stays while the number can be true with it.
      final dated = const GachaPlan()
          .withPityEntry('standard', GachaPityEntry.sixOn(today - 1));
      expect(now(dated), 10);
      final more =
          dated.withPity('standard', 13, today: today, records: records);
      expect((now(more), more.pity['standard']!.sixDay), (13, today - 1));
      final less =
          dated.withPity('standard', 9, today: today, records: records);
      expect((now(less), less.pity['standard']!.sixDay), (9, null));

      expect(
        plan.withPity('standard', 0, today: today).pity,
        isEmpty,
        reason: 'nothing recorded: no number is 0',
      );
      expect(
        now(plan.withPity('standard', 0, today: today, records: records)),
        0,
      );
    });

    test('stay when a banner that is over is cleared', () {
      final plan = GachaPlan(
        income: nothing,
        pity: {'standard': GachaPityEntry.sixOn(today - 20)},
        rows: {
          'SINGLE_KR_38_0_7': GachaRowPlan(
            records: [
              GachaRecord(day: today - 30, pulls: 50),
              GachaRecord(day: today - 9, pulls: 20),
            ],
          ),
          'LIMITED_KR_42_0_1': GachaRowPlan(
            records: [GachaRecord(day: today - 9, pulls: 10)],
          ),
        },
      );
      final before = ledger(plan);
      expect(before.gone, {'SINGLE_KR_38_0_7', 'LIMITED_KR_42_0_1'});
      expect(row(before, 'SINGLE_KR_43_0_1').pity.known, 20);
      final cleared = gachaForget(data, plan, before.gone);
      expect(cleared.rows, isEmpty);
      expect(row(ledger(cleared), 'SINGLE_KR_43_0_1').pity.known, 20);
      expect(cleared.pity['standard']!.sixDay, today - 20);
    });

    test('are counted for standard, for kernel and else by banner', () {
      GachaPool pool(String id) => data.pool(id)!;
      expect(gachaPityGroup(pool('SINGLE_KR_43_0_1')), 'standard');
      expect(gachaPityGroup(pool('SPECIAL_KR_42_0_3')), 'standard');
      expect(gachaPityGroup(pool('FESCLASSIC_KR_42_0_1')), 'kernel');
      for (final id in [
        'LIMITED_KR_42_0_1',
        'LINKAGE_KR_42_0_7',
        'ATTAIN_KR_40_0_2',
        'CLASSIC_ATTAIN_KR_40_0_1',
        'RETURN_KR_41_0_1',
      ]) {
        expect(gachaPityGroup(pool(id)), id);
      }
    });
  });

  group('recorded pulls', () {
    const id = 'SINGLE_KR_43_0_1';
    final holdings = GachaHoldings(day: today - 3, orundum: 30000);
    GachaPlan with_(List<GachaRecord> records, {int pulls = 0}) => GachaPlan(
          income: nothing,
          rows: {id: GachaRowPlan(pulls: pulls, records: records)},
        );

    test('take what they cost out of the holdings entered before', () {
      final plan = with_([GachaRecord(day: today - 1, pulls: 20)], pulls: 10);
      final result = ledger(plan, holdings: holdings);
      final first = row(result, id);
      expect(first.recorded.orundum, 12000);
      expect(first.available, 30);
      expect((first.spending.orundum, first.remaining), (6000, 20));
      expect(row(result, 'DOUBLE_KR_43_0_4').available, 20);
      // They are made, so a banner that opened before it lacks them too.
      expect(result.rows.first.id, isNot(id));
      expect(result.rows.first.available, 30);
      // The plan's sum is what is still to be spent.
      expect((result.plannedPulls, result.total.orundum), (10, 6000));
    });

    test('are paid already when the orundum was entered later', () {
      final before = with_([GachaRecord(day: today - 4, pulls: 20)]);
      expect(row(ledger(before, holdings: holdings), id).available, 50);

      // On the same day: whoever enters it after the record counted it.
      final record = with_([GachaRecord(day: today, pulls: 20)]);
      final charges = ledger(record, holdings: holdings).charges;
      final entered = record.withEntered(
        GachaCurrency.orundum,
        18000,
        today,
        charges: charges,
      );
      expect(entered.row(id).records.single.settled, {
        GachaCurrency.orundum: 20,
      });
      expect(
        row(
          ledger(
            entered,
            holdings: GachaHoldings(day: today, orundum: 18000),
          ),
          id,
        ).available,
        30,
      );
      // And what the user says about a record stands.
      final unpaid = with_(
        [GachaRecord(day: today - 9, pulls: 20, paid: false)],
      ).withEntered(GachaCurrency.orundum, 30000, today, charges: const []);
      expect(unpaid.row(id).records.single.paid, isFalse);
      expect(row(ledger(unpaid, holdings: holdings), id).available, 30);
    });

    group('and the number of what paid for them', () {
      /// [plan] with what it has entered as the holdings.
      GachaLedger of(GachaPlan plan, [int? day]) => gachaLedger(
            data: data,
            plan: plan,
            holdings: GachaHoldings(day: today).withEntries(plan.entered),
            now: now.add(Duration(days: (day ?? today) - today)),
          );
      GachaPlan enter(GachaPlan plan, GachaCurrency currency, int count) =>
          plan.withEntered(currency, count, today, charges: of(plan).charges);
      GachaPlan start(
        String id, {
        int orundum = 6000,
        int permits = 0,
        int kernel = 0,
        int prime = 0,
        int pulls = 10,
      }) =>
          GachaPlan(
            income: nothing,
            convertPrime: prime > 0,
            entered: {
              GachaCurrency.orundum: (count: orundum, day: today),
              GachaCurrency.permits: (count: permits, day: today),
              GachaCurrency.kernel: (count: kernel, day: today),
              GachaCurrency.prime: (count: prime, day: today),
            },
            rows: {
              id: GachaRowPlan(
                records: [GachaRecord(day: today, pulls: pulls)],
              ),
            },
          );

      test('permits are not charged again to the orundum', () {
        final plan = start(id, permits: 12);
        final before = of(plan);
        expect(row(before, id).available, 12);
        expect(before.charges.single.paidBy, {GachaCurrency.permits: 10});
        expect(before.unpaidOf({id}), 10);
        expect((before.charged.permits, before.charged.orundum), (10, 0));

        final after = enter(plan, GachaCurrency.permits, 2);
        final result = of(after);
        expect(row(result, id).available, 12);
        expect(row(result, id).after.permits, 2);
        expect(result.charges, isEmpty);
        // Entering it again, or the orundum, changes nothing more.
        expect(
          row(of(enter(after, GachaCurrency.permits, 2)), id).available,
          12,
        );
        expect(
          row(of(enter(after, GachaCurrency.orundum, 6000)), id).available,
          12,
        );
        // As it is stored.
        final stored = GachaPlan.fromJson(jsonDecode(jsonEncode(after)));
        expect(stored.row(id).records.single.toText(), '$today:10:2:1:10');
        expect(row(of(stored), id).available, 12);
      });

      test('permits entered days later settle them as well', () {
        final plan = start(id, permits: 12);
        final later = plan.withEntered(
          GachaCurrency.permits,
          2,
          today + 3,
          charges: of(plan, today + 3).charges,
        );
        expect(row(of(later, today + 3), id).available, 12);
      });

      test('orundum leaves what permits paid to the permits', () {
        final plan = start(id, permits: 6);
        expect(row(of(plan), id).available, 6);
        final orundum = enter(plan, GachaCurrency.orundum, 3600);
        final result = of(orundum);
        // The permits are still those of before the pulls.
        expect(row(result, id).available, 6);
        expect(result.charges.single.paidBy, {GachaCurrency.permits: 6});
        expect(
          row(of(enter(orundum, GachaCurrency.permits, 0)), id).available,
          6,
        );
        // The other way round the rest stays with the orundum.
        final permits = enter(plan, GachaCurrency.permits, 0);
        expect(of(permits).charges.single.paidBy, {GachaCurrency.orundum: 4});
        expect(row(of(permits), id).available, 6);
      });

      test('kernel permits are not charged again', () {
        const kernel = 'CLASSIC_DOUBLE_KR_43_0_1';
        final plan = start(kernel, kernel: 10);
        expect(row(of(plan), kernel).available, 10);
        final after = enter(plan, GachaCurrency.kernel, 0);
        expect(row(of(after), kernel).available, 10);
        expect(row(of(after), id).available, 10);
      });

      test('prime is not charged again, by itself or with the orundum', () {
        // Five pulls of orundum, the others take 17 Originite Prime.
        final plan = start(id, orundum: 3000, prime: 40);
        final before = of(plan);
        expect(before.charges.single.paidBy, {
          GachaCurrency.orundum: 5,
          GachaCurrency.prime: 5,
        });
        expect(before.rows.last.after.prime, 23);
        final prime = enter(plan, GachaCurrency.prime, 23);
        expect(of(prime).rows.last.after.prime, 23);
        expect(of(prime).rows.last.after.orundum, 0);
        final both = enter(prime, GachaCurrency.orundum, 60);
        expect(of(both).charges, isEmpty);
      });

      test('a record of a later day is taken out again', () {
        final settled =
            enter(start(id, permits: 12), GachaCurrency.permits, 12);
        expect(row(of(settled), id).available, 22);
        final more = settled.withRow(
          id,
          settled.row(id).withRecord(GachaRecord(day: today, pulls: 4)),
        );
        // It is not merged with the one that is settled.
        expect(more.row(id).records, hasLength(2));
        expect(row(of(more), id).available, 18);
      });

      test('the account in the place of a number charges them again', () {
        final plan = start(id);
        final entered = enter(plan, GachaCurrency.orundum, 0);
        expect(of(entered).charges, isEmpty);
        final back = entered.withoutEntered({GachaCurrency.orundum});
        expect(back.row(id).records.single.settled, isEmpty);
        final result = ledger(
          back,
          holdings: GachaHoldings(day: today - 1, orundum: 9000),
        );
        expect(row(result, id).available, 5);
      });
    });

    test('are never missing, whatever the holdings say', () {
      final result = ledger(
        with_([GachaRecord(day: today, pulls: 20)]),
        holdings: GachaHoldings(day: today, orundum: 700),
      );
      final first = row(result, id);
      expect((first.recorded.orundum, first.recorded.missing), (600, 0));
      expect((first.available, first.spending.missing), (0, 0));
    });

    test('took the free pulls of the days before and the tickets', () {
      // The free pulls of the fixture's window, on its sixth day.
      final free = data.freePulls.first;
      final at = DateTime.fromMillisecondsSinceEpoch(
        (free.openTime + 5 * Duration.secondsPerDay + 60) * 1000,
      );
      final day = gachaDayOf(at);
      final result = ledger(
        GachaPlan(
          income: nothing,
          rows: {
            free.poolId: GachaRowPlan(
              ticketPulls: 10,
              records: [
                GachaRecord(day: day - 4, pulls: 3),
                GachaRecord(day: day, pulls: 9),
              ],
            ),
          },
        ),
        holdings: GachaHoldings(day: day, permits: 10),
        at: at,
      );
      final banner = row(result, free.poolId);
      final all = gachaFreePullsOf(data, free.poolId);
      final past = gachaFreePullsOf(data, free.poolId, through: day);
      expect(past, inInclusiveRange(5, 7));
      expect(banner.recorded.freePulls, past);
      expect(banner.recorded.ticketPulls, 12 - past);
      expect(banner.recorded.permits, 0);
      // Permits, the other tickets and the free pulls nobody took yet.
      expect(banner.freeDefault, inInclusiveRange(all - past - 1, all - past));
      expect(
        banner.available,
        10 + 10 - (12 - past) + banner.freeDefault,
      );
    });

    test('take the free pulls of their own day and before, no later ones', () {
      final free = data.freePulls.first;
      final opening = gachaDayOfSeconds(free.openTime);
      GachaLedgerRow at(int days, {int? freePulls, int pulls = 30}) => row(
            ledger(
              GachaPlan(
                income: nothing,
                rows: {
                  free.poolId: GachaRowPlan(
                    freePulls: freePulls,
                    ticketPulls: 0,
                    records: [GachaRecord(day: opening, pulls: pulls)],
                  ),
                },
              ),
              holdings: GachaHoldings(day: opening, permits: 40),
              at: DateTime.fromMillisecondsSinceEpoch(
                (free.openTime + days * Duration.secondsPerDay + 60) * 1000,
              ),
            ),
            free.poolId,
          );
      final later = at(10);
      expect(later.recorded.freePulls, 1);
      expect(later.after.permits, 11);
      expect(later.freePulls, 4);
      // Today's is not there a second time.
      final now = at(0);
      expect(now.recorded.freePulls, 1);
      expect(now.freePulls, gachaFreePullsOf(data, free.poolId) - 1);
      // Who says there are none had none.
      final none = at(10, freePulls: 0);
      expect((none.recorded.freePulls, none.after.permits), (0, 10));
    });

    test('of a banner that is over are paid before the first one', () {
      final result = ledger(
        GachaPlan(
          income: nothing,
          rows: {
            'SINGLE_KR_38_0_7': GachaRowPlan(
              pulls: 5,
              records: [GachaRecord(day: today - 1, pulls: 20)],
            ),
          },
        ),
        holdings: holdings,
      );
      expect(result.gone, {'SINGLE_KR_38_0_7'});
      expect(result.unpaidOf(result.gone), 20);
      expect(result.rows.first.available, 30);
      expect(result.plannedPulls, 0);
    });

    test('take the place of planned ones and are one a day', () {
      var row = const GachaRowPlan(pulls: 50)
          .withRecord(GachaRecord(day: today, pulls: 20))
          .withRecord(GachaRecord(day: today - 2, pulls: 10))
          .withRecord(GachaRecord(day: today, pulls: 5));
      expect((row.pulls, row.recorded), (15, 35));
      expect(
        [for (final record in row.records) (record.day, record.pulls)],
        [(today - 2, 10), (today, 25)],
      );
      // A correction is not a new pull.
      row = row.withRecord(
        GachaRecord(day: today - 1, pulls: 12),
        old: row.records.first,
      );
      expect((row.pulls, row.recorded), (15, 37));
      row = row.withRecord(GachaRecord(day: today, pulls: 30));
      expect(row.pulls, 0);
      row = row.withCome(
        'a',
        came: true,
        targets: ['a'],
      ).withoutRecord(row.records.last);
      expect(row.recorded, 12);
      expect(row.came, {'a'});
      expect(row.withoutRecord(row.records.single).came, isEmpty);
    });

    test('end the plan once every target came', () {
      const row = GachaRowPlan(pulls: 50, targets: ['a', 'b']);
      final one = row.withCome('a', came: true, targets: row.targets);
      expect(
        (one.pulls, one.hasCome('a'), one.hasCome('b')),
        (50, true, false),
      );
      final both = one.withCome('b', came: true, targets: row.targets);
      expect(both.pulls, 0);
      expect(both.withCome('b', came: false, targets: row.targets).came, {'a'});
      final unnamed = const GachaRowPlan(pulls: 9)
          .withCome(null, came: true, targets: [null]);
      expect((unnamed.pulls, unnamed.hasCome(null)), (0, true));
    });

    test('keep who came when other targets are chosen', () {
      final pool = data.pool(id)!;
      final row = GachaRowPlan(
        records: [GachaRecord(day: today, pulls: 9)],
        came: const {GachaRowPlan.unnamed},
      );
      // The one chosen for a rate-up without a name is the one that came.
      final one = row.withTargets(['a'], pool);
      expect(one.came, {'a'});
      expect(one.cameChoicesOn(pool), ['a']);
      // Which of two it was nobody knows; the tick can be taken back.
      final two = row.withTargets(['a', 'b'], pool);
      expect(two.came, {GachaRowPlan.unnamed});
      expect(two.cameChoicesOn(pool), ['a', 'b', null]);
      // Another target does not undo that this one came.
      final other = one.withTargets(['b'], pool);
      expect((other.hasCome('a'), other.hasCome('b')), (true, false));
      expect(other.cameChoicesOn(pool), ['b', 'a']);
      final undone = other.withCome('a', came: false, targets: ['b']);
      expect(undone.cameChoicesOn(pool), ['b']);
    });

    test('keep as many who came as are read again', () {
      var row = GachaRowPlan(records: [GachaRecord(day: today, pulls: 9)]);
      for (var number = 0; number < 9; number++) {
        row = row.withCome('$number', came: true, targets: const []);
      }
      expect(row.came, {'4', '5', '6', '7', '8'});
      expect(
        GachaRowPlan.fromJson(jsonDecode(jsonEncode(row))).came,
        row.came,
      );
    });
  });

  test('a banner that ended with planned pulls is named', () {
    final result = ledger(
      const GachaPlan(
        rows: {
          'LIMITED_KR_42_0_1': GachaRowPlan(pulls: 100),
          'GONE_1': GachaRowPlan(pulls: 1),
          'SINGLE_KR_38_0_7': GachaRowPlan(freePulls: 3),
          'LIMITED_79_0_1': GachaRowPlan(pulls: 100),
        },
      ),
      includeUnreleased: false,
    );
    expect(result.gone, {'LIMITED_KR_42_0_1', 'GONE_1'});
    expect(result.plannedPulls, 0);
  });

  group('a plan', () {
    test('survives its own encoding', () {
      final plan = GachaPlan(
        entered: const {
          GachaCurrency.orundum: (count: 12000, day: 20790),
          GachaCurrency.permits: (count: 0, day: 20800),
        },
        convertPrime: true,
        selectionRule: false,
        income: const GachaIncomeSettings(otherPulls: 4)
            .withSwitch(GachaIncomeSource.monthlyCard, on: true)
            .withAmount(GachaIncomeSource.annihilation, 1500)
            .withAllowance(GachaEventGroup.story, 3),
        rows: const {
          'A': GachaRowPlan(
            pulls: 120,
            targets: ['char_1', 'char_2'],
            rateUps: 2,
            freePulls: 0,
            ticketPulls: 10,
            signIn: false,
          ),
          'B': GachaRowPlan(
            records: [
              GachaRecord(day: 20798, pulls: 12),
              GachaRecord(day: 20799, pulls: 3, paid: true),
              GachaRecord(day: 20800, pulls: 40, paid: false),
              GachaRecord(
                day: 20801,
                pulls: 9,
                settled: {GachaCurrency.permits: 4, GachaCurrency.kernel: 0},
              ),
            ],
            came: {'char_3', GachaRowPlan.unnamed},
          ),
        },
        custom: const [
          GachaCustomBanner(
            id: 'custom:1',
            name: 'Mine',
            day: 20900,
            ruleType: 'LINKAGE',
          ),
        ],
        pity: const {
          'standard': GachaPityEntry(count: -3, from: 20800),
          'kernel': GachaPityEntry.sixOn(20790),
          'A': GachaPityEntry(count: 9, from: 3, sixWithin: 5),
          'B': GachaPityEntry(
            count: 9,
            from: 3,
            isSixDay: true,
            sixWithin: 0,
          ),
        },
      );
      final json = jsonEncode(plan.toJson());
      expect(jsonEncode(GachaPlan.fromJson(jsonDecode(json)).toJson()), json);
      expect(plan.nextCustomId(), 'custom:2');
    });

    test('is empty when nothing was set, and so again after a reset', () {
      expect(const GachaPlan().toJson(), isEmpty);
      final settings = const GachaIncomeSettings()
          .withSwitch(GachaIncomeSource.monthlyCard, on: true)
          .withSwitch(GachaIncomeSource.monthlyCard, on: false)
          .withAmount(GachaIncomeSource.daily, 50)
          .withAmount(GachaIncomeSource.daily, null)
          .withAllowance(GachaEventGroup.mini, 2)
          .withAllowance(GachaEventGroup.mini, 0);
      final plan = const GachaPlan()
          .copyWith(income: settings)
          .withRow('A', const GachaRowPlan(pulls: 1))
          .withRow('A', const GachaRowPlan())
          .withRow(
            'A',
            const GachaRowPlan().withRecord(
              const GachaRecord(day: 20800, pulls: 1),
            ),
          )
          .withRow('A', const GachaRowPlan())
          .withPity('kernel', 3, today: 20800)
          .withPity('kernel', 0, today: 20800);
      expect(plan.toJson(), isEmpty);
    });

    test('reads odd documents without failing', () {
      final plan = GachaPlan.fromJson({
        'holdings': {
          'orundum': {'count': 5, 'day': 'x'},
          'permits': 7,
          'prime': {'count': 1e12, 'day': 20000},
          'x': {'count': 1, 'day': 1},
        },
        'income': {
          'on': {'daily': 1, 'weekly': false, 'x': true},
          'amounts': {'weekly': -5, 'daily': 'many'},
          'other': 1e12,
          'events': [],
        },
        'rows': {
          'A': {
            'pulls': 99999,
            'rateUps': 9,
            'targets': ['', 'a', 'a', 5],
            'made': '20005:7:5 20003:99999 20004:0 20004  -5:3 x:4 '
                '20006:8:2:1:4:99:3:-1:3:0:x:2',
            'came': ['a', 5],
          },
          'B': 'nothing',
          'C': {
            'made': [1, 2],
          },
        },
        'custom': [
          {'id': 'custom:1', 'day': 20000, 'type': 'NOTHING'},
          {'id': 'SINGLE_1', 'day': 20000, 'type': 'SINGLE'},
          {'id': 'custom:2', 'day': 20000, 'type': 'SINGLE', 'name': 'x' * 99},
        ],
        'pity': {
          'standard': 500,
          'kernel': -1,
          'A': [1e9, 20000, 1],
          'B': ['x', 1],
        },
      });
      expect(plan.entered, {
        GachaCurrency.prime: (count: gachaPlanMaxAmount, day: 20000),
      });
      expect(plan.income.isOn(GachaIncomeSource.daily), isTrue);
      expect(plan.income.isOn(GachaIncomeSource.weekly), isFalse);
      expect(plan.income.amounts, {GachaIncomeSource.weekly: 0});
      expect(plan.income.otherPulls, gachaPlanMaxPulls);
      expect(plan.rows.keys, ['A']);
      expect(plan.row('A').pulls, gachaPlanMaxPulls);
      expect(plan.row('A').rateUps, isNull);
      expect(plan.row('A').targets, ['a']);
      expect(plan.custom.map((banner) => banner.id), ['custom:2']);
      expect(plan.custom.single.name, hasLength(gachaPlanMaxName));
      expect(
        [for (final record in plan.row('A').records) record.toText()],
        ['20003:$gachaPlanMaxPulls', '20005:7', '20006:8:2:1:4'],
      );
      expect(plan.row('A').came, {'a'});
      expect(plan.toJson()['pity'], {
        'standard': [98, 0],
        'A': [gachaPlanMaxPulls, 20000, 1],
      });
    });

    test('forgets a banner with everything set for it', () {
      final plan = GachaPlan.fromJson({
        'rows': {
          'custom:1': {'pulls': 5},
          'A': {'pulls': 5},
        },
        'custom': [
          {'id': 'custom:1', 'day': 20000, 'type': 'LIMITED', 'name': 'x'},
        ],
        'pity': {'custom:1': 5, 'standard': 6},
      }).without({'custom:1'});
      expect(plan.rows.keys, ['A']);
      expect(plan.custom, isEmpty);
      expect(plan.pity.keys, ['standard']);
      expect(plan.pity['standard']!.count, 6);
    });
  });
}
