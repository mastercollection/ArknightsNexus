import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/features/home/home_events.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures/packs/events/events_fixture.dart';

const _day = 24 * 60 * 60;

EventEntry _event(
  String id,
  int start,
  int end, {
  int? rewardEnd,
  bool stages = false,
}) =>
    EventEntry(
      id: id,
      name: id,
      kind: EventKind.other,
      type: '',
      startTime: start,
      endTime: end,
      rewardEndTime: rewardEnd,
      zones: [
        if (stages)
          EventZone(
            zoneId: '${id}_zone1',
            stages: [EventStage(stageId: '${id}_01', code: '1')],
          ),
      ],
    );

UpcomingEvent _upcoming(String id, int? estimate, {bool stages = true}) =>
    UpcomingEvent(
      id: id,
      name: id,
      kind: EventKind.sideStory,
      type: '',
      sourceStartTime: 0,
      sourceEndTime: _day,
      estimatedStartTime: estimate,
      hasStages: stages,
      unreleasedSource: 'cn',
    );

int _seconds(DateTime time) => time.millisecondsSinceEpoch ~/ 1000;

void main() {
  List<String> list(EventsData data, int now, {bool includeUpcoming = true}) =>
      [
        for (final entry in homeEventEntries(
          data,
          now: now,
          includeUpcoming: includeUpcoming,
        ))
          '${entry.state.name} ${entry.id}',
      ];

  group('homeEventEntries on the KR tables', () {
    final data = eventsFixtureData();
    final contract =
        data.modeWindows.singleWhere((w) => w.id == 'dis_crisisc_v2_5');

    test('a season runs with the notice that applies, the next one follows',
        () {
      final now = contract.nodes[1].at + 60;
      expect(
        list(data, now),
        ['running dis_crisisc_v2_5', 'next dis_rogue_6'],
      );
      final entries = homeEventEntries(data, now: now);
      expect(entries.first.modeKind, EventModeKind.contingencyContract);
      expect(entries.first.notice, '신규 로테이션 실험 장소 개방 중');
      expect(entries.last.topicId, 'rogue_6');
      expect(entries.last.notice, isNull);
    });

    test('an ended event keeps its place while rewards are left', () {
      final event = data.event('act19mini')!;
      final entry = homeEventEntries(data, now: event.endTime + 1).first;
      expect(entry.id, 'act19mini');
      expect(entry.state, HomeEventState.claimable);
      expect((entry.start, entry.end), (event.endTime, event.rewardEndTime));
      expect(
        list(data, event.rewardEndTime + 1),
        isNot(contains('claimable act19mini')),
      );
    });

    test('with nothing scheduled the next one is an estimate', () {
      // The contract, too, is over by then.
      final now = data.modeWindows.last.start + _day;
      final entries = homeEventEntries(data, now: now);
      expect(entries.first.id, 'dis_rogue_6');
      expect(entries.last.id, 'act53side');
      expect(entries.last.unreleasedSource, 'cn');
      expect(entries.last.end, isNull);
      expect(entries.last.progressAt(now), isNull);
      // Hiding unreleased content hides it here too.
      expect(
        list(data, now, includeUpcoming: false),
        ['running dis_rogue_6'],
      );
    });
  });

  group('homeEventEntries', () {
    test('orders what runs and what is claimable by their end', () {
      final data = EventsData(
        events: [
          _event('late', 0, 9 * _day),
          _event('soon', 0, 3 * _day),
          _event('claimLate', 0, _day, rewardEnd: 8 * _day),
          _event('claimSoon', 0, _day, rewardEnd: 5 * _day),
          _event('over', 0, _day),
        ],
        modeWindows: const [
          EventModeWindow(
            id: 'season',
            kind: EventModeKind.integratedStrategies,
            start: 0,
            end: 6 * _day,
            nodes: [EventTimeNode(at: 0, title: 'Season')],
          ),
        ],
      );
      expect(list(data, 2 * _day), [
        'running soon',
        'running season',
        'running late',
        'claimable claimSoon',
        'claimable claimLate',
      ]);
    });

    test('never lists a mode that stays', () {
      final data = EventsData(
        events: [
          _event('stays', 0, 40 * 365 * _day),
          _event('willStay', 5 * _day, 40 * 365 * _day),
        ],
      );
      expect(list(data, _day), isEmpty);
      expect(nextHomeEventChange(data, now: _day), isNull);
    });

    test('names one next entry: the soonest, with stages first', () {
      final data = EventsData(
        events: [
          _event('later', 9 * _day, 10 * _day, stages: true),
          _event('aSignIn', 5 * _day, 10 * _day),
          _event('story', 5 * _day, 10 * _day, stages: true),
        ],
        upcoming: [_upcoming('ahead', 3 * _day)],
      );
      // The region's own table wins over an estimate.
      expect(list(data, _day), ['next story']);
    });

    test('an estimate stands until its month is over', () {
      final now = _seconds(DateTime(2026, 12, 26, 20));
      final data = EventsData(
        upcoming: [
          _upcoming('lastMonth', _seconds(DateTime(2026, 11, 30))),
          _upcoming('signIn', _seconds(DateTime(2026, 12)), stages: false),
          _upcoming('thisMonth', _seconds(DateTime(2026, 12, 2))),
          _upcoming('nextMonth', _seconds(DateTime(2027, 1, 2))),
          _upcoming('noEstimate', null),
        ],
      );
      expect(list(data, now), ['next thisMonth']);
      expect(
        list(EventsData(upcoming: [_upcoming('noEstimate', null)]), now),
        isEmpty,
      );
    });
  });

  test('progress runs from the start to the end of the span', () {
    final data = EventsData(
      events: [_event('e', 0, 4 * _day, rewardEnd: 6 * _day)],
    );
    double? at(int now) =>
        homeEventEntries(data, now: now).single.progressAt(now);
    expect(at(0), 0);
    expect(at(_day), 0.25);
    expect(at(4 * _day), 1);
    // The claiming days count from the end of the event.
    expect(at(5 * _day), 0.5);
  });

  test('nextHomeEventChange is the next start, end, deadline or notice', () {
    final data = EventsData(
      events: [_event('e', 10, 20, rewardEnd: 30)],
      modeWindows: const [
        EventModeWindow(
          id: 'season',
          kind: EventModeKind.contingencyContract,
          start: 12,
          end: 40,
          nodes: [
            EventTimeNode(at: 12, title: 'a'),
            EventTimeNode(at: 25, title: 'b'),
          ],
        ),
      ],
    );
    final changes = <int>[];
    for (int? now = 0;;) {
      now = nextHomeEventChange(data, now: now!);
      if (now == null) {
        break;
      }
      changes.add(now);
    }
    expect(changes, [10, 12, 21, 25, 31, 41]);
  });
}
