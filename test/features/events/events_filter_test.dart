import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/features/events/events_filter.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures/packs/events/events_fixture.dart';
import 'events_test_support.dart';

void main() {
  late EventsData data;

  setUpAll(() {
    data = eventsFixtureData();
  });

  EventsView apply(
    EventsFilter filter, {
    int now = eventsTestNowSeconds,
    EventsLookup lookup = EventsLookup.empty,
  }) =>
      applyEventsFilter(data, filter, now: now, lookup: lookup);

  List<String> ids(EventsView view) => [for (final e in view.events) e.id];
  List<String> upcomingIds(EventsView view) =>
      [for (final e in view.upcoming) e.id];

  group('applyEventsFilter', () {
    test('shows everything, newest first, with no filter', () {
      final view = apply(const EventsFilter());

      expect(view.events, hasLength(15));
      expect(view.upcoming, hasLength(2));
      expect(view.total, 17);
      expect(view.shown, 17);
      expect(ids(view).first, 'act4signvs');
      expect(ids(view).last, 'act7d5');
      final starts = [for (final event in view.events) event.startTime];
      expect(starts, [...starts]..sort((a, b) => b.compareTo(a)));
    });

    test('searches event names without regard to case or outer spaces', () {
      expect(
        ids(apply(const EventsFilter(query: '  니어 '))),
        ['act13sre', 'act13side'],
      );
      expect(ids(apply(const EventsFilter(query: 'ACT46'))), ['act46side']);
      expect(apply(const EventsFilter(query: '없는 이벤트')).shown, 0);
    });

    test('searches currency names', () {
      // 부싯돌 is the currency of 비정상 스펙트럼.
      expect(ids(apply(const EventsFilter(query: '부싯돌'))), ['act3mainss']);
    });

    test('searches reward operator names', () {
      expect(
        ids(apply(const EventsFilter(query: 'tachanka'))),
        ['act1r6sre', 'act17d0'],
      );
      expect(ids(apply(const EventsFilter(query: '아로마'))), ['act59sign']);
    });

    test('searches upcoming events by their source name and operator', () {
      expect(
        upcomingIds(apply(const EventsFilter(query: '酸橙'))),
        ['act53side'],
      );
      // The operator's name comes from the snapshot, when there is one.
      expect(apply(const EventsFilter(query: '时隙')).shown, 0);
      expect(
        upcomingIds(
          apply(const EventsFilter(query: '时隙'), lookup: eventsTestLookup()),
        ),
        ['act53side'],
      );
    });

    test('filters by kind, any of the chosen', () {
      final view = apply(
        const EventsFilter(kinds: {EventKind.vignette, EventKind.mainStory}),
      );

      expect(ids(view), ['act3mainss', 'act19mini', 'act1mainss', 'act7d5']);
      expect(view.upcoming, isEmpty);
    });

    test('filters by contents, all of the chosen', () {
      expect(
        ids(apply(const EventsFilter(contents: {EventContent.rerun}))),
        ['act1r6sre', 'act13sre'],
      );
      expect(
        ids(
          apply(
            const EventsFilter(
              contents: {EventContent.rerun, EventContent.record},
            ),
          ),
        ),
        ['act13sre'],
      );
      expect(
        ids(apply(const EventsFilter(contents: {EventContent.outfit}))),
        ['act59sign', 'act19mini', 'act7d5'],
      );
      // An outfit alone is not an operator.
      expect(
        ids(apply(const EventsFilter(contents: {EventContent.operator}))),
        isNot(contains('act19mini')),
      );
      expect(
        ids(apply(const EventsFilter(contents: {EventContent.missions}))),
        isNot(contains('act19mini')),
      );
    });

    test('upcoming events match only what their source tells', () {
      final stages = apply(const EventsFilter(contents: {EventContent.stages}));
      expect(upcomingIds(stages), ['act53side']);

      final drops = apply(const EventsFilter(contents: {EventContent.drops}));
      expect(drops.upcoming, isEmpty);
      expect(ids(drops), contains('act46side'));
    });

    test('filters by period against the given time', () {
      final running = apply(const EventsFilter(period: EventPeriod.running));
      expect(ids(running), ['act4signvs']);
      expect(running.upcoming, isEmpty);

      // Upcoming events are scheduled whatever their estimate says.
      final scheduled =
          apply(const EventsFilter(period: EventPeriod.scheduled));
      expect(scheduled.events, isEmpty);
      expect(upcomingIds(scheduled), ['act53side', 'act60sign']);

      // Before the sign-in starts it is scheduled too.
      final before = apply(
        const EventsFilter(period: EventPeriod.scheduled),
        now: 1795000000,
      );
      expect(ids(before), ['act4signvs']);

      expect(
        apply(const EventsFilter(period: EventPeriod.ended)).events,
        hasLength(14),
      );
    });

    test('counts each facet as if its own choice were not made', () {
      final view = apply(
        const EventsFilter(
          kinds: {EventKind.sideStory},
          contents: {EventContent.rerun},
        ),
      );

      expect(ids(view), ['act1r6sre', 'act13sre']);
      // Kinds: among reruns of any kind.
      expect(view.kindCounts[EventKind.sideStory], 2);
      expect(view.kindCounts[EventKind.signIn], 0);
      // Contents: what the shown events have.
      expect(view.contentCounts[EventContent.rerun], 2);
      expect(view.contentCounts[EventContent.record], 1);
      // Periods: among the side story reruns.
      expect(view.periodCounts[EventPeriod.ended], 2);
      expect(view.periodCounts[EventPeriod.running], 0);
    });

    test('counts with no filter cover every event', () {
      final view = apply(const EventsFilter());

      expect(view.kindCounts[EventKind.sideStory], 7);
      expect(view.kindCounts[EventKind.signIn], 4);
      expect(
        view.kindCounts.values.fold<int>(0, (sum, count) => sum + count),
        17,
      );
      expect(view.periodCounts, {
        EventPeriod.running: 1,
        EventPeriod.scheduled: 2,
        EventPeriod.ended: 14,
      });
    });

    test('upcoming events can be left out of everything', () {
      final view = applyEventsFilter(
        data,
        const EventsFilter(),
        now: eventsTestNowSeconds,
        includeUpcoming: false,
      );

      expect(view.upcoming, isEmpty);
      expect(view.total, 15);
      expect(view.shown, 15);
      expect(view.periodCounts[EventPeriod.scheduled], 0);
      expect(
        view.kindCounts.values.reduce((a, b) => a + b),
        15,
      );
    });

    test('the total ignores the search and the filters', () {
      final view = apply(
        const EventsFilter(query: '니어', kinds: {EventKind.sideStory}),
      );

      expect(view.shown, 2);
      expect(view.total, 17);
    });
  });

  group('EventsFilter', () {
    test('counts the choices, not the search', () {
      const filter = EventsFilter(
        query: '니어',
        kinds: {EventKind.sideStory, EventKind.vignette},
        contents: {EventContent.rerun},
        period: EventPeriod.ended,
      );

      expect(filter.activeCount, 4);
      expect(const EventsFilter(query: '니어').activeCount, 0);
    });

    test('clearing keeps the search', () {
      const filter = EventsFilter(
        query: '니어',
        kinds: {EventKind.sideStory},
        period: EventPeriod.ended,
      );

      final cleared = filter.cleared();

      expect(cleared.query, '니어');
      expect(cleared.activeCount, 0);
    });

    test('copyWith can drop the period', () {
      const filter = EventsFilter(period: EventPeriod.ended);

      expect(filter.copyWith(query: 'a').period, EventPeriod.ended);
      expect(filter.copyWith(period: () => null).period, isNull);
    });
  });

  group('eventPeriodOf', () {
    test('the last second of an event still runs', () {
      final event = data.event('act46side')!;

      expect(eventPeriodOf(event, event.startTime - 1), EventPeriod.scheduled);
      expect(eventPeriodOf(event, event.startTime), EventPeriod.running);
      expect(eventPeriodOf(event, event.endTime), EventPeriod.running);
      expect(eventPeriodOf(event, event.endTime + 1), EventPeriod.ended);
    });
  });
}
