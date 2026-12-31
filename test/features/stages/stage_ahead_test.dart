import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/packs/preview.dart';
import 'package:arknight_nexus/features/stages/stage_ahead.dart';
import 'package:arknight_nexus/features/stages/stage_format.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:flutter_test/flutter_test.dart';

import 'stages_ahead_fixture.dart';

const _i18n = NexusI18n(RegionCode.kr);

void main() {
  final fixture = StagesAheadFixture.read();
  final names = StageZoneNames(
    _i18n,
    events: EventsData(events: const [], upcoming: fixture.upcoming),
  );
  final ahead = StagesAhead(fixture.data, names);

  test('groups them by event, soonest first, the modes last', () {
    expect(
      [
        for (final group in ahead.groups)
          (
            group.name,
            group.ahead!.source,
            group.ahead!.event?.id,
            [
              for (final zone in group.zones)
                '${zone.name} ${zone.stages.length}',
            ].join(', '),
          ),
      ],
      [
        // Its zone has no name of its own.
        ('奇象巡展', 'cn', 'act1arkhub', '奇象巡展 1'),
        ('月行水上', 'cn', 'act54side', '通学路 1'),
        ('星星不愿入睡', 'cn', 'act56side', '美梦时间 2, 嬉闹惊梦 2'),
        ('섬멸 작전', 'cn', null, '섬멸 작전 2'),
        ('보안 파견', 'cn', null, '보안 파견 2'),
      ],
    );
    final security = ahead.groups.last;
    expect(
      security.difficulties,
      {StageDifficulty.normal, StageDifficulty.emergency},
    );
    expect(
      {for (final group in ahead.groups) group.key},
      hasLength(ahead.groups.length),
    );
  });

  test('an estimate is a month that says so', () {
    expect(aheadEstimate(_i18n, ahead.groups.first.ahead!), '2027년 1월 예상 (추정)');
    expect(
      aheadEstimate(_i18n, ahead.groups.last.ahead!),
      _i18n.t('events.upcoming.noEstimate'),
    );
  });

  test('without the events every zone is a group, in the pack\'s order', () {
    final without = StagesAhead(fixture.data, const StageZoneNames(_i18n));
    expect(
      [for (final group in without.groups) group.name],
      ['美梦时间', '嬉闹惊梦', '通学路', 'act1arkhub_zone1', '섬멸 작전', '보안 파견'],
    );
  });

  test('two regions ahead keep their stages apart', () {
    final both = StagesAhead(
      PreviewData(
        bySource: {
          'en': PreviewContent(stages: fixture.enStages),
          'cn': PreviewContent(stages: fixture.stages),
        },
      ),
      names,
    );
    final annihilation = [
      for (final group in both.groups)
        if (group.zones.first.category == StageCategory.annihilation) group,
    ];
    expect(
      [
        for (final group in annihilation)
          (group.ahead!.source, group.countOf(StageDifficulty.normal)),
      ],
      [('en', 1), ('cn', 2)],
    );
    expect(both.of('camp_r_32')!.source, 'en');
    expect(both.of('camp_r_33')!.source, 'cn');
  });

  test('the event of a zone is the one with the longest matching id', () {
    UpcomingEvent event(String id) => UpcomingEvent(
          id: id,
          name: id,
          kind: EventKind.other,
          type: '',
          sourceStartTime: 0,
          sourceEndTime: 0,
          unreleasedSource: 'cn',
        );
    final events = EventsData(
      events: const [],
      upcoming: [event('act5'), event('act5_x'), event('act56side')],
    );
    String? of(String zone) => upcomingEventOfZone(events, zone)?.id;
    expect(of('act5_zone1'), 'act5');
    expect(of('act5_x_zone1'), 'act5_x');
    expect(of('act56side_zone1'), 'act56side');
    expect(of('act56side'), 'act56side');
    // Another event, not a zone of `act5`.
    expect(of('act57side_zone1'), isNull);
    expect(upcomingEventOfZone(null, 'act5_zone1'), isNull);
  });

  test('the search finds them by code, name, zone and event', () {
    List<String> find(String query) =>
        [for (final stage in ahead.find(query)) stage.stageId];
    expect(find('ds-1'), ['act56side_01']);
    expect(find('坏巫婆'), ['act56side_ex01', 'act56side_ex01#f#']);
    expect(find('通学路'), ['act54side_01']);
    expect(find('月行水上'), ['act54side_01']);
    expect(find('보안 파견'), ['lt_21_01', 'lt_21_01_ex']);
    expect(find('1-7'), isEmpty);
  });

  test('a stage alone names its event and its zone', () {
    final stage =
        fixture.stages.firstWhere((stage) => stage.stageId == 'act56side_01');
    expect(
      aheadLabel(stage, names, ahead.of(stage.stageId)!.event),
      '星星不愿入睡 · 美梦时间',
    );
    final hub =
        fixture.stages.firstWhere((stage) => stage.stageId == 'act1arkhub_01');
    expect(aheadLabel(hub, names, ahead.of(hub.stageId)!.event), '奇象巡展');
  });

  test('nothing comes of nothing', () {
    final none = StagesAhead(const PreviewData(), names);
    expect(none.isEmpty, isTrue);
    expect(none.groups, isEmpty);
    expect(none.find('1'), isEmpty);
    expect(none.of('main_01-07'), isNull);
  });
}
