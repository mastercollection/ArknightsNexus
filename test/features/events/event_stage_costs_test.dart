import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/features/events/event_stage_costs.dart';
import 'package:flutter_test/flutter_test.dart';

/// CW-5 to CW-7 of Lone Trail, in the event and in its record.
const _table = {'act25side_05': 12, 'act25side_06': 15, 'act25side_07': 15};
const _record = {'act25side_06': 12, 'act25side_07': 21, 'a003_01': 0};

EventEntry _event({
  EventStageSource source = EventStageSource.own,
  String? retroId = 'permanent_sub_5_Lone_Trail',
  List<EventStage> stages = const [
    EventStage(stageId: 'act25side_st01', code: 'CW-ST-1', isStory: true),
    EventStage(stageId: 'act25side_05', code: 'CW-5'),
    EventStage(stageId: 'act25side_06', code: 'CW-6'),
    EventStage(stageId: 'act25side_07', code: 'CW-7'),
  ],
}) =>
    EventEntry(
      id: 'act25side',
      name: '론 트레일',
      kind: EventKind.intermezzo,
      type: '',
      startTime: 0,
      endTime: 1,
      stageSource: source,
      retroId: retroId,
      zones: [EventZone(zoneId: 'z', stages: stages)],
    );

EventStageCosts _costs(
  EventEntry event, {
  Map<String, int> record = _record,
  Map<String, int> table = _table,
}) =>
    EventStageCosts(event: event, recordCosts: record, tableCosts: table);

List<int?> _of(EventStageCosts costs, EventEntry event) =>
    [for (final stage in event.zones.single.stages) costs.costOf(stage)];

void main() {
  test('the stages of a record cost what the record asks', () {
    final event = _event(source: EventStageSource.record);
    final costs = _costs(event);
    expect(_of(costs, event), [null, 12, 12, 21]);
    expect(costs.note, EventCostNote.record);
    expect(costs.recordDifferences, isEmpty);
  });

  test('without the record costs they are the event\'s and say so', () {
    final event = _event(source: EventStageSource.record);
    final costs = _costs(event, record: const {});
    expect(_of(costs, event), [null, 12, 15, 15]);
    expect(costs.note, EventCostNote.eventOnly);
  });

  test('a run keeps its own costs and names those the record changes', () {
    final event = _event();
    final costs = _costs(event);
    expect(_of(costs, event), [null, 12, 15, 15]);
    expect(costs.note, isNull);
    expect(
      [
        for (final entry in costs.recordDifferences)
          (entry.stage.code, entry.cost),
      ],
      [('CW-6', 12), ('CW-7', 21)],
    );
  });

  test('a run without a record says nothing of one', () {
    expect(_costs(_event(retroId: null)).recordDifferences, isEmpty);
  });

  test('a record with the same costs needs no note', () {
    final costs = _costs(
      _event(source: EventStageSource.record),
      record: const {'a003_01': 0},
    );
    expect(costs.note, isNull);
  });

  test('a stage paid with tickets has no cost, one free in the record 0', () {
    const stages = [
      EventStage(stageId: 'a003_f01', code: 'OF-F1'),
      EventStage(stageId: 'a003_01', code: 'OF-1'),
    ];
    const table = {'a003_f01': -1, 'a003_01': 12};
    final run = _event(stages: stages);
    expect(_of(_costs(run, table: table), run), [null, 12]);
    final record = _event(source: EventStageSource.record, stages: stages);
    expect(_of(_costs(record, table: table), record), [null, 0]);
  });

  test('without a snapshot no stage has a cost', () {
    final event = _event(source: EventStageSource.record);
    final costs = _costs(event, record: const {}, table: const {});
    expect(_of(costs, event), everyElement(isNull));
    expect(costs.note, isNull);
  });
}
