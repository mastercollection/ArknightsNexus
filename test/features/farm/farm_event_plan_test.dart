import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/penguin_matrix.dart';
import 'package:arknight_nexus/features/farm/farm_event_plan.dart';
import 'package:arknight_nexus/services/farming_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'farm_test_support.dart';

void main() {
  FarmEventPlan plan({
    EventsData? events,
    FarmingTable? table,
    PenguinMatrix? ahead,
    bool withAhead = true,
    Set<String> stagesAhead = const {},
  }) {
    final data = events ?? farmEvents();
    return FarmEventPlan(
      events: data,
      table: table ?? buildFarmTable(events: data),
      ahead: withAhead ? ahead ?? farmAheadMatrix() : null,
      stagesAhead: stagesAhead,
      now: farmFixtureNow,
    );
  }

  FarmEvent event(FarmEventPlan plan, String id) =>
      plan.events.singleWhere((event) => event.id == id);

  test('running, announced, then upcoming events, nearest first', () {
    final shown = plan();

    expect(
      [for (final event in shown.events) (event.id, event.phase)],
      [
        ('act12d0', FarmEventPhase.running),
        ('act4mainss', FarmEventPhase.announced),
        ('act44sre', FarmEventPhase.upcoming),
        ('act55side', FarmEventPhase.upcoming),
      ],
      reason: 'act44side is over',
    );
    // An upcoming event has a month to estimate and no date.
    final rerun = event(shown, 'act44sre');
    expect(rerun.startTime, isNull);
    expect(rerun.estimatedStartTime, 1801272600);
    expect(rerun.unreleasedSource, 'cn');
  });

  test('the event page links to the plan for the events it lists', () {
    final data = farmEvents();
    final shown = {for (final event in plan().events) event.id};
    for (final event in data.events) {
      expect(
        farmListsEvent(event, farmFixtureNow),
        shown.contains(event.id),
        reason: event.id,
      );
    }
  });

  test('a rerun carries the name the region gave the first run', () {
    final shown = plan();
    expect(event(shown, 'act44sre').name, '墟·复刻');
    expect(event(shown, 'act44sre').originalName, '폐허');
    expect(event(shown, 'act55side').originalName, isNull);
  });

  test('stage, sanity and the game\'s word come with every drop', () {
    final shown = plan();

    final running = event(shown, 'act12d0').drops.single;
    expect(running.material.item.itemId, '30013');
    expect(running.code, 'RI-6');
    expect(running.stageKnown, isTrue);
    expect(running.sanity, 15);
    expect(running.frequency, 'USUAL');

    final upcoming = event(shown, 'act55side').drops.single;
    expect(upcoming.code, 'TL-9');
    expect(upcoming.stageKnown, isFalse);
    expect(upcoming.sanity, 21);
    expect(upcoming.frequency, 'USUAL');
    final paged = plan(stagesAhead: {upcoming.stageId});
    expect(event(paged, 'act55side').drops.single.stageKnown, isTrue);
  });

  test('CN rates stand in while the user\'s server has no count', () {
    final drop = event(plan(), 'act12d0').drops.single;

    expect(drop.measure!.ahead, isTrue);
    expect(drop.measure!.server, PenguinServer.cn);
    expect(drop.measure!.samples, 6586);
    expect(drop.sanityPerItem, closeTo(15 * 6586 / 5103, 0.001));
  });

  test('enough clears on the user\'s server go first', () {
    final own = plan(
      table: buildFarmTable(
        events: farmEvents(),
        matrix: farmMatrixWithEvent(times: 200, quantity: 150),
      ),
    );
    final measure = event(own, 'act12d0').drops.single.measure!;
    expect(measure.ahead, isFalse);
    expect(measure.server, PenguinServer.kr);
    expect(measure.samples, 200);

    // A handful does not, unless there is nothing else.
    final thin = buildFarmTable(
      events: farmEvents(),
      matrix: farmMatrixWithEvent(times: 5, quantity: 5),
    );
    expect(
      event(plan(table: thin), 'act12d0').drops.single.measure!.ahead,
      isTrue,
    );
    final alone = event(plan(table: thin, withAhead: false), 'act12d0');
    expect(alone.drops.single.measure!.samples, 5);
    expect(alone.drops.single.saving, isNull);
  });

  test('a rerun reads its own row, else the first run\'s, never both', () {
    final rerun = event(plan(), 'act44sre').drops.single;
    expect(rerun.measure!.samples, 2068602);
    expect(rerun.measure!.quantity, 2263275);

    final first = event(
      plan(ahead: farmAheadMatrix(without: {'act44side_06_rep'})),
      'act44sre',
    ).drops.single;
    expect(first.measure!.samples, 2953209);
  });

  test('without CN rates only the word is left, not a number', () {
    final shown = plan(withAhead: false);
    final drop = event(shown, 'act55side').drops.single;

    expect(drop.measure, isNull);
    expect(drop.sanityPerItem, isNull);
    expect(drop.saving, isNull);
    expect(drop.frequency, 'USUAL');
  });

  test('saving is against the best permanent stage of the user\'s server', () {
    final drop = event(plan(), 'act44sre').drops.single;

    // RI-6's permanent copy: 15 sanity, 57 in 105 clears.
    expect(drop.permanent!.penguinStageId, 'act12d0_06_perm');
    const here = 21 * 2068602 / 2263275;
    const there = 15 * 105 / 57;
    expect(drop.saving, closeTo(1 - here / there, 1e-9));
    expect(drop.saving, closeTo(0.306, 0.001));

    // Nothing permanent was measured for the circuit.
    expect(event(plan(), 'act55side').drops.single.saving, isNull);
    // Nor anything at all without the user's matrix.
    final none = plan(table: buildFarmTable(withMatrix: false));
    expect(event(none, 'act44sre').drops.single.saving, isNull);
    expect(event(none, 'act44sre').drops.single.sanityPerItem, isNotNull);
  });

  test('a running event is no permanent stage, however good', () {
    const there = 15 * 105 / 57;
    for (final stageId in ['act12d0_06', 'act12d0_06_rep']) {
      for (final events in [farmEvents(), null]) {
        final shown = plan(
          table: buildFarmTable(
            events: events,
            matrix: farmMatrixWithEvent(
              times: 1000,
              quantity: 1500,
              stageId: stageId,
            ),
          ),
          withAhead: false,
        );
        for (final id in ['act12d0', 'act44sre']) {
          expect(
            event(shown, id).drops.single.permanent!.penguinStageId,
            'act12d0_06_perm',
            reason: '$id, $stageId, ${events == null ? 'no pack' : 'pack'}',
          );
        }
        if (events != null) {
          // Compared with the copy that stays, not with itself.
          final own = event(shown, 'act12d0').drops.single;
          expect(own.measure!.samples, 1000);
          expect(own.saving, closeTo(1 - 10 / there, 1e-9));
        }
      }
    }
  });

  test('another server\'s rerun does not lead where the event is over', () {
    // The tw server reads the CN statistics; CN reruns what is long over
    // there, and the rows of that rerun have no end.
    final over = farmEvents(ended: true);
    final shown = plan(
      events: over,
      table: buildFarmTable(
        events: over,
        matrix: farmMatrixWithEvent(
          times: 1000,
          quantity: 1500,
          stageId: 'act12d0_06_rep',
        ),
      ),
    );
    final drop = event(shown, 'act44sre').drops.single;
    expect(drop.permanent!.penguinStageId, 'act12d0_06_perm');
    expect(drop.saving, closeTo(0.306, 0.001));
  });

  test('events without such drops, and modes, are left out', () {
    final data = EventsData(
      events: [
        for (final id in ['act1', 'act2'])
          EventEntry(
            id: id,
            name: id,
            kind: EventKind.other,
            type: 'T',
            startTime: farmFixtureNow.millisecondsSinceEpoch ~/ 1000 - 10,
            endTime: farmFixtureNow.millisecondsSinceEpoch ~/ 1000 + 1000,
            zones: const [
              EventZone(
                zoneId: 'z',
                stages: [EventStage(stageId: 'a003_f03', code: 'OF-F3')],
              ),
            ],
            // OF-F3 takes tickets, so there is no sanity to spend.
            drops: [
              if (id == 'act2')
                const EventDrop(itemId: '30013', stageIds: ['a003_f03']),
            ],
          ),
      ],
    );
    expect(plan(events: data).events, isEmpty);
  });
}
