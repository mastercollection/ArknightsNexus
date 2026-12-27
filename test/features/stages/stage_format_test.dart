import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/search/search_match.dart';
import 'package:arknight_nexus/features/search/sources/search_source.dart';
import 'package:arknight_nexus/features/search/sources/stages_search_source.dart';
import 'package:arknight_nexus/features/stages/stage_format.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:flutter_test/flutter_test.dart';

import 'stage_lists_fixture.dart';

const _i18n = NexusI18n(RegionCode.kr);

void main() {
  group('the difficulty of a stage', () {
    test('tells the five variants apart and leaves Story Mode out', () {
      expect(StageDifficulty.of(_stage('main_10-06')), StageDifficulty.normal);
      expect(
        StageDifficulty.of(_stage('tough_10-06', diffGroup: 'TOUGH')),
        StageDifficulty.tough,
      );
      expect(
        StageDifficulty.of(
          _stage('main_01-07#f#', difficulty: 'FOUR_STAR'),
        ),
        StageDifficulty.challenge,
      );
      expect(
        StageDifficulty.of(
          _stage('main_15-02#s#', difficulty: 'SIX_STAR'),
        ),
        StageDifficulty.sixStar,
      );
      expect(
        StageDifficulty.of(
          _stage('easy_10-06', diffGroup: 'EASY'),
        ),
        isNull,
      );
    });

    test('an Emergency Supply floor is a security service stage only', () {
      expect(
        StageDifficulty.of(_stage('lt_05_01_ex', stageType: 'CLIMB_TOWER')),
        StageDifficulty.emergency,
      );
      expect(
        StageDifficulty.of(_stage('lt_05_01', stageType: 'CLIMB_TOWER')),
        StageDifficulty.normal,
      );
      // The EX stages of an event end the same way.
      expect(
        StageDifficulty.of(_stage('act1d0_ex', stageType: 'ACTIVITY')),
        StageDifficulty.normal,
      );
    });
  });

  group('the variants of an operation', () {
    final floor = _stage(
      'lt_05_01',
      code: 'LT-1',
      zoneId: 'tower_n_05',
      stageType: 'CLIMB_TOWER',
    );
    final emergency = _stage(
      'lt_05_01_ex',
      code: 'LT-1',
      zoneId: 'tower_n_05',
      stageType: 'CLIMB_TOWER',
    );
    final other = _stage(
      'lt_05_02',
      code: 'LT-2',
      zoneId: 'tower_n_05',
      stageType: 'CLIMB_TOWER',
    );
    final elsewhere = _stage(
      'lt_06_01',
      code: 'LT-1',
      zoneId: 'tower_n_06',
      stageType: 'CLIMB_TOWER',
    );

    test('a floor and its Emergency Supply are one operation', () {
      final all = [floor, emergency, other, elsewhere];

      expect(stageVariants(floor, all), [floor, emergency]);
      expect(stageVariants(emergency, all), [floor, emergency]);
      expect(stageVariants(other, all), [other]);
    });

    test('lists them in the order of the switch, whatever the table order', () {
      final normal = _stage('main_15-02', code: '15-3', zoneId: 'main_15');
      final sixStar = _stage(
        'main_15-02#s#',
        code: '15-3',
        zoneId: 'main_15',
        difficulty: 'SIX_STAR',
      );
      final tough = _stage(
        'tough_15-02',
        code: '15-3',
        zoneId: 'main_15',
        diffGroup: 'TOUGH',
      );
      final story = _stage(
        'easy_15-02',
        code: '15-3',
        zoneId: 'main_15',
        diffGroup: 'EASY',
      );

      expect(
        stageVariants(sixStar, [sixStar, story, tough, normal]),
        [normal, tough, sixStar],
      );
      // Story Mode has no page of its own, so no variants either.
      expect(stageVariants(story, [sixStar, story, tough, normal]), isEmpty);
    });

    test('stages that share a code at one difficulty are not variants', () {
      // The rounds of a boss rush all carry the code of the first.
      final first = _stage('act_rush_01', code: 'BR-1', zoneId: 'rush');
      final second = _stage('act_rush_02', code: 'BR-1', zoneId: 'rush');
      final hard = _stage(
        'act_rush_01#f#',
        code: 'BR-1',
        zoneId: 'rush',
        difficulty: 'FOUR_STAR',
      );

      expect(stageVariants(second, [first, second, hard]), [second, hard]);
      expect(stageVariants(hard, [first, second, hard]), [first, hard]);
    });
  });

  group('the zones of the list', () {
    final fixture = StageListsFixture.read();
    final names = StageZoneNames(
      _i18n,
      events: fixture.events,
      nowSeconds: StageListsFixture.nowSeconds,
    );
    const unnamed = StageZoneNames(_i18n);

    Map<String, String> namesOf(StageZoneNames names) => {
          for (final zone in stageZones(fixture.stages, names))
            zone.zoneId: zone.name,
        };

    test('every zone has a name once the events pack is there', () {
      final byZone = namesOf(names);

      expect(byZone['main_1'], '에피소드 1 암흑 시대·하');
      // From the pack: Annihilation, a tower.
      expect(byZone['camp_zone_3'], '우르수스');
      expect(byZone['tower_n_05'], '도솔레스 건설부지');
      // No table has a name for these.
      expect(byZone['guide_1'], '튜토리얼');
      expect(byZone['tower_n_01'], '종료된 보안 파견 구역 1');
      expect(byZone['act1vecb_zone2'], '구역 2');
      expect(byZone['act1vecb_zone3'], '구역 3');
      for (final MapEntry(key: zoneId, value: name) in byZone.entries) {
        expect(name, isNot(zoneId));
        expect(name.trim(), isNotEmpty);
      }
    });

    test('without the pack a zone the tables leave nameless shows its id', () {
      final byZone = namesOf(unnamed);

      expect(byZone['main_1'], '에피소드 1 암흑 시대·하');
      expect(byZone['act43sre_zone1'], '공연 시작');
      for (final zoneId in [
        'camp_zone_3',
        'tower_n_01',
        'tower_n_05',
        'act1vecb_zone2',
      ]) {
        expect(byZone[zoneId], zoneId);
      }
    });

    test('each zone is in the category of its type', () {
      Set<String> of(StageCategory category) => {
            for (final zone in stageZones(fixture.stages, names))
              if (zone.category == category) zone.zoneId,
          };

      expect(of(StageCategory.annihilation), {'camp_zone_3', 'camp_zone_15'});
      expect(of(StageCategory.supplies), {'weekly_7', 'weekly_9'});
      expect(of(StageCategory.chips), {'weekly_1'});
      expect(of(StageCategory.security), {'tower_n_01', 'tower_n_05'});
      expect(of(StageCategory.other), isEmpty);
      expect(of(StageCategory.event), contains('act43sre_zone1'));
      expect(of(StageCategory.main), contains('act4mainss_zone1'));
    });

    test('a zone type of the future is listed, and a missing one is guessed',
        () {
      StageCategory of(String stageId, {String? zoneType, String? stageType}) =>
          StageCategory.of(
            _stage(stageId, zoneType: zoneType, stageType: stageType ?? 'MAIN'),
          );

      expect(of('x_1', zoneType: 'SOMETHING_NEW'), StageCategory.other);
      expect(of('main_01-07'), StageCategory.main);
      expect(of('pro_a_1', stageType: 'DAILY'), StageCategory.chips);
      expect(of('wk_kc_1', stageType: 'DAILY'), StageCategory.supplies);
      expect(of('camp_01', stageType: 'CAMPAIGN'), StageCategory.annihilation);
      expect(of('x_1', stageType: 'SOMETHING_NEW'), StageCategory.other);
    });

    test('the main story goes by episode, the tutorial last', () {
      expect(
        [
          for (final zone
              in stageZones(fixture.stages.reversed.toList(), names))
            if (zone.category == StageCategory.main) zone.zoneId,
        ],
        [
          'main_0',
          'main_1',
          'main_2',
          'main_5',
          'main_7',
          'main_10',
          'main_14',
          // Episode 17: its zone is named after the event it opened with.
          'act4mainss_zone1',
          'guide_1',
        ],
      );
    });

    test('a floor is listed once per variant, not twice in one list', () {
      final tower = stageZones(fixture.stages, names)
          .firstWhere((zone) => zone.zoneId == 'tower_n_05');

      expect(
        tower.difficulties,
        {StageDifficulty.normal, StageDifficulty.emergency},
      );
      expect(
        [
          for (final stage in tower.stagesOf(StageDifficulty.normal))
            stage.stageId,
        ],
        ['lt_05_01'],
      );
      expect(
        [
          for (final stage in tower.stagesOf(StageDifficulty.emergency))
            stage.stageId,
        ],
        ['lt_05_01_ex'],
      );
    });

    test('six-star stages stay in the zone of their episode', () {
      final zones = stageZones(
        [
          _stage('main_15-02', zoneId: 'main_15', zoneType: 'MAINLINE'),
          _stage(
            'main_15-02#s#',
            zoneId: 'main_15',
            zoneType: 'MAINLINE',
            difficulty: 'SIX_STAR',
          ),
          _stage(
            'easy_15-02',
            zoneId: 'main_15',
            zoneType: 'MAINLINE',
            diffGroup: 'EASY',
          ),
        ],
        names,
      );

      expect(zones.single.difficulties, {
        StageDifficulty.normal,
        StageDifficulty.sixStar,
      });
      expect(zones.single.stages, hasLength(2));
    });

    test('event zones are grouped under their event, the latest first', () {
      final groups = stageGroups(
        stageZones(fixture.stages, names),
        StageCategory.event,
      );

      expect(
        {
          for (final group in groups)
            group.event!.id: [for (final zone in group.zones) zone.zoneId],
        },
        {
          'act43sre': ['act43sre_zone1', 'act43sre_zone2'],
          'act6bossrush': ['act6bossrush_zone1'],
          'act1vecb': ['act1vecb_zone1', 'act1vecb_zone2', 'act1vecb_zone3'],
          'act9sre': ['act9sre_zone1', 'act9sre_zone2'],
          'act1bossrush': ['act1bossrush_zone1'],
        },
      );
      final starts = [for (final group in groups) group.event!.startTime];
      expect(starts, [...starts]..sort((a, b) => b.compareTo(a)));
      // The same name twice: the dates tell them apart.
      final trials = groups.where((group) => group.name == '인도자의 시련').toList();
      expect(trials, hasLength(2));
      expect(
        trials.first.event!.startTime,
        isNot(trials.last.event!.startTime),
      );

      // Without the pack a zone stands alone, in the order of the table.
      final alone = stageGroups(
        stageZones(fixture.stages, unnamed),
        StageCategory.event,
      );
      expect(alone.every((group) => group.zones.length == 1), isTrue);
      expect(alone.every((group) => group.event == null), isTrue);
    });

    test('a group counts the stages of all its zones', () {
      final group = stageGroups(
        stageZones(fixture.stages, names),
        StageCategory.event,
      ).firstWhere((group) => group.event!.id == 'act43sre');

      expect(group.holds('act43sre_zone2'), isTrue);
      expect(group.holds('act9sre_zone1'), isFalse);
      expect(group.difficulties, {
        StageDifficulty.normal,
        StageDifficulty.challenge,
      });
      expect(group.countOf(StageDifficulty.normal), 3);
      expect(group.countOf(StageDifficulty.challenge), 1);
    });

    test('an event is permanent once its record is open', () {
      bool permanent(String stageId, int now) {
        final names = StageZoneNames(
          _i18n,
          events: fixture.events,
          nowSeconds: now,
        );
        final stage = fixture.stage(stageId);
        final event = names.eventOf(stage)!;
        // None of them is a mode without an end.
        expect(names.hasRecord(stage), event.isPermanent);
        return event.isPermanent;
      }

      const now = 1798254000;
      expect(permanent('act16d5_08', now), isTrue);
      // Announced for January 2027, and never recorded.
      expect(permanent('act43side_01', now), isFalse);
      expect(permanent('act43side_01', 1799434800), isTrue);
      expect(permanent('act6bossrush_01', now), isFalse);
    });

    group('the open record of a stage', () {
      final records = StageListsFixture.records();
      StageRecord? of(
        String stageId, {
        StageListsFixture? from,
        int? now,
      }) =>
          StageZoneNames(
            _i18n,
            events: (from ?? records).events,
            nowSeconds: now ?? StageListsFixture.nowSeconds,
          ).recordOf((from ?? records).stage(stageId));

      test('has its own cost and rewards', () {
        final record = of('act25side_06')!;

        expect(record.costKnown && record.rewardsKnown, isTrue);
        expect(record.ownCost && record.ownRewards, isTrue);
        expect(record.stage.apCost, 12);
        // They go with the cost: 120 each in the record's own table.
        expect((record.stage.expGain, record.stage.goldGain), (120, 120));
        expect(record.stage.stageId, 'act25side_06');
        expect(record.stage.levelId, records.stage('act25side_06').levelId);
        expect(
          record.stage.rewards.map((reward) => reward.type),
          isNot(contains('ACTIVITY_ITEM')),
        );
      });

      test('keeps the cost the maps do not list', () {
        final record = of('act9d0_01')!;

        expect(record.costKnown, isTrue);
        expect(record.ownCost, isFalse);
        expect(record.stage.apCost, 9);
        expect(record.stage.expGain, 90);
        final regular = record.stage.rewards
            .where((reward) => reward.dropType == 'NORMAL')
            .single;
        expect((regular.id, regular.occPercent), ('30032', 'ALMOST'));
        expect(
          record.stage.rewards.where(
            (reward) =>
                reward.dropType == 'ADDITIONAL' &&
                reward.occPercent == 'SOMETIMES',
          ),
          hasLength(7),
        );
      });

      test('gives no EXP or LMD where it is free', () {
        final record = of('a003_01')!;

        expect(records.stage('a003_01').expGain, 120);
        expect(record.stage.apCost, 0);
        expect((record.stage.expGain, record.stage.goldGain), (0, 0));
      });

      test('is there for a main story episode that opened as an event', () {
        final stage = records.stage('main_15-02');
        List<String> ids(StageSummary stage) =>
            [for (final reward in stage.rewards) reward.id];

        final record = of('main_15-02')!;
        expect(record.ownCost, isFalse);
        expect(record.ownRewards, isTrue);
        expect(record.stage.apCost, 21);
        // The table lists no LMD for it, only as a drop.
        expect((record.stage.expGain, record.stage.goldGain), (210, 0));
        expect(ids(stage), contains('act2mainss_token'));
        expect(ids(stage), isNot(contains('31103')));
        expect(ids(record.stage), isNot(contains('act2mainss_token')));
        expect(ids(record.stage), contains('31103'));

        // The event ran until 1759172399; its record opened a second later.
        expect(of('main_15-02', now: 1759172399), isNull);
        expect(of('main_15-02', now: 1759172400), isNotNull);

        // It stays a main story stage, without an event.
        final names = StageZoneNames(
          _i18n,
          events: records.events,
          nowSeconds: StageListsFixture.nowSeconds,
        );
        expect(names.hasRecord(stage), isTrue);
        expect(names.eventOf(stage), isNull);
        expect(names.headingOf(stage), stage.zoneName);
      });

      test('is the stage of the table while the pack says nothing', () {
        final record = of('act16d5_08', from: fixture)!;

        expect(record.costKnown || record.rewardsKnown, isFalse);
        expect(record.ownCost || record.ownRewards, isFalse);
        expect(record.stage, same(fixture.stage('act16d5_08')));
      });

      test('is what a list of stages says it costs', () {
        int? costOf(String stageId, {EventsData? events, int? now}) =>
            StageZoneNames(
              _i18n,
              events: events ?? records.events,
              nowSeconds: now ?? StageListsFixture.nowSeconds,
            ).costOf(records.stage(stageId));

        expect(costOf('act25side_06'), 12);
        expect(costOf('act25side_05'), records.stage('act25side_05').apCost);
        // Free in the record, which is a cost of its own.
        expect(costOf('a003_01'), 0);
        // The event's, before the record and without the pack's list.
        expect(costOf('act25side_06', now: 1701716399), 15);
        expect(costOf('act25side_06', events: fixture.events), 15);
        // No sanity at all.
        final floor =
            fixture.stages.firstWhere((stage) => stage.stageId == 'lt_05_01');
        expect(const StageZoneNames(_i18n).costOf(floor), isNull);
      });

      test('is none before it opens and outside events', () {
        expect(of('act9d0_01', now: 1630000000), isNull);
        expect(of('act43side_01', from: fixture), isNull);
        expect(of('main_01-07', from: fixture), isNull);
        expect(
          const StageZoneNames(_i18n).recordOf(records.stage('act9d0_01')),
          isNull,
        );
      });
    });

    test('beside a stage only a zone that says something is named', () {
      String? of(String stageId) => names.headingOf(fixture.stage(stageId));

      expect(of('act43side_01'), '붉게 물든 벨벳 (재개방) · 공연 시작');
      // Its code is the region already.
      expect(fixture.stage('camp_01').code, '우르수스');
      expect(of('camp_01'), isNull);
      // Unnamed, the zone would show its id.
      expect(unnamed.headingOf(fixture.stage('camp_01')), isNull);
    });

    test('the global search finds stages by the same names', () {
      final index = stagesSearchIndex(fixture.stages, names);
      List<String> find(String query) => [
            for (final hit in searchHitsOf(index, searchFold(query))) hit.id,
          ];

      expect(find('종료된 보안 파견'), isNotEmpty);
      expect(find('붉게 물든 벨벳'), contains('act43side_01'));
      expect(find('튜토리얼'), isNotEmpty);
    });

    test('where a zone stands alone it carries its event', () {
      String of(String stageId) => names.labelOf(fixture.stage(stageId));

      expect(of('act43side_01'), '붉게 물든 벨벳 (재개방) · 공연 시작');
      expect(of('act1vecb_06'), '벡터 돌파 · 구역 2');
      // Annihilation belongs to no event.
      expect(of('camp_01'), '우르수스');
      // Episode 17 opened as an event and is main story since.
      expect(names.eventOf(fixture.stage('main_17-01')), isNull);
      expect(of('main_01-07'), '에피소드 1 암흑 시대·하');
      expect(unnamed.labelOf(fixture.stage('act43side_01')), '공연 시작');
    });
  });

  group('the search', () {
    final fixture = StageListsFixture.read();
    final search = StageSearch(
      fixture.stages,
      StageZoneNames(_i18n, events: fixture.events),
    );
    List<String> find(String query) =>
        [for (final stage in search.find(query)) stage.stageId];

    test('finds a code in every variant, Story Mode aside', () {
      expect(find('1-7'), ['main_01-07', 'main_01-07#f#']);
      expect(find('lt-1'), containsAll(['lt_05_01', 'lt_05_01_ex']));
      expect(find('14-'), isNot(contains('easy_14-17')));
    });

    test('puts the code itself before codes that start with it', () {
      final codes = [for (final stage in search.find('ad-1')) stage.code];
      expect(codes.first, 'AD-1');
      expect(find('폭군'), ['main_01-07', 'main_01-07#f#']);
    });

    test('finds the stages of a zone and of an event', () {
      expect(
        find('붉게 물든'),
        ['act43side_01', 'act43side_04', 'act43side_ex01', 'act43side_ex01#f#'],
      );
      expect(find('공연 시작'), ['act43side_01', 'act43side_04']);
      expect(find('도솔레스'), ['lt_05_01', 'lt_05_01_ex']);
      expect(find('우르수스'), ['camp_01']);
      expect(find('벡터 돌파'), hasLength(3));
    });

    test('takes the words in any place: the variant, the event', () {
      expect(
        find('붉게 챌린지'),
        ['act43side_ex01#f#'],
      );
      expect(find('  '), isEmpty);
      expect(find('nothing has this'), isEmpty);
    });
  });

  test('a variant has the map picture of its normal stage', () {
    String of(
      String stageId, {
      String stageType = 'MAIN',
      String difficulty = 'NORMAL',
      String diffGroup = 'NONE',
    }) =>
        mapPreviewId(
          _stage(
            stageId,
            stageType: stageType,
            difficulty: difficulty,
            diffGroup: diffGroup,
          ),
        );

    expect(of('main_01-07'), 'main_01-07');
    expect(of('main_01-07#f#', difficulty: 'FOUR_STAR'), 'main_01-07');
    expect(of('main_15-02#s', difficulty: 'SIX_STAR'), 'main_15-02');
    expect(of('tough_14-19', diffGroup: 'TOUGH'), 'main_14-19');
    expect(of('easy_10-06', diffGroup: 'EASY'), 'main_10-06');
    expect(of('lt_05_01_ex', stageType: 'CLIMB_TOWER'), 'lt_05_01');
    // Not a variant: an event names its EX stages so.
    expect(of('act1d0_ex', stageType: 'ACTIVITY'), 'act1d0_ex');
    expect(of('hard_15-01'), 'hard_15-01');
  });

  group('the markup of a game text', () {
    test('plain text is one run', () {
      expect(stageTextRuns('적의 HP 대폭 증가'), [
        const StageTextRun('적의 HP 대폭 증가'),
      ]);
      expect(stageTextRuns(''), isEmpty);
    });

    test('reads a styled stretch and keeps the game\'s own brackets', () {
      expect(
        stageTextRuns('<@lv.item><충격장치></> 배치 코스트를 소모'),
        [
          const StageTextRun('<충격장치>', style: 'lv.item'),
          const StageTextRun(' 배치 코스트를 소모'),
        ],
      );
    });

    test('drops the italics of the English texts', () {
      expect(stageTextRuns('an <i>aoidos</i> sings'), [
        const StageTextRun('an aoidos sings'),
      ]);
    });

    test('reads a colour with and without alpha', () {
      // As the Stationary Security Service writes its floors.
      expect(
        stageTextRuns(
          '초기 위험 등급 <color=#EDA85A>3</color>, '
          '<color=#00B0FF80>half</color>',
        ),
        [
          const StageTextRun('초기 위험 등급 '),
          const StageTextRun('3', color: 0xFFEDA85A),
          const StageTextRun(', '),
          const StageTextRun('half', color: 0x8000B0FF),
        ],
      );
    });

    test('a colour inside a style keeps both, and each closes its own', () {
      expect(
        stageTextRuns('<@lv.fs>a<color=#FF0000>b</color>c</>d'),
        [
          const StageTextRun('a', style: 'lv.fs'),
          const StageTextRun('b', style: 'lv.fs', color: 0xFFFF0000),
          const StageTextRun('c', style: 'lv.fs'),
          const StageTextRun('d'),
        ],
      );
    });

    test('the written line break of a table becomes a line break', () {
      expect(stageTextRuns(r'first\nsecond'), [
        const StageTextRun('first\nsecond'),
      ]);
    });

    test('drops a term link and survives tags that never close or open', () {
      expect(stageTextRuns(r'<$ba.stun>기절</> 상태'), [
        const StageTextRun('기절 상태'),
      ]);
      expect(stageTextRuns('a</>b</color>c'), [const StageTextRun('abc')]);
      expect(stageTextRuns('a<@lv.item>b'), [
        const StageTextRun('a'),
        const StageTextRun('b', style: 'lv.item'),
      ]);
      // Not a colour the page can read: left as written.
      expect(stageTextRuns('<color=red>a'), [
        const StageTextRun('<color=red>a'),
      ]);
    });

    test('the text of the runs is what the plain text is', () {
      const text = '<@lv.item><충격장치></> 배치 <@lv.fs>코스트</>를 소모';

      expect(
        stageTextRuns(text).map((run) => run.text).join(),
        plainStageText(text),
      );
    });
  });
}

StageSummary _stage(
  String stageId, {
  String code = 'X-1',
  String zoneId = 'zone',
  String? zoneName,
  String? zoneType,
  String stageType = 'MAIN',
  String difficulty = 'NORMAL',
  String diffGroup = 'NONE',
}) =>
    StageSummary(
      stageId: stageId,
      code: code,
      name: stageId,
      zoneId: zoneId,
      zoneName: zoneName,
      zoneType: zoneType,
      stageType: stageType,
      difficulty: difficulty,
      diffGroup: diffGroup,
      levelId: 'Obt/Main/level_$stageId',
      apCost: 6,
    );
