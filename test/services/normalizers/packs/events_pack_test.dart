import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/raw_models/events_activity_table.dart';
import 'package:arknight_nexus/services/normalizers/packs/events_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/events/events_fixture.dart';

void main() {
  late EventsData data;

  setUpAll(() {
    data = eventsFixtureData();
  });

  EventEntry event(String id) => data.event(id)!;

  List<String> stageIds(EventZone zone) =>
      [for (final stage in zone.stages) stage.stageId];

  group('the events spec', () {
    test('is enabled and reads the ahead regions for upcoming events', () {
      expect(eventsPack.id, 'events');
      expect(eventsPack.enabled, isTrue);
      expect(eventsPack.tables, contains('activity_table.json'));
      expect(eventsPack.sourceRegions(RegionCode.cn), isEmpty);
      expect(eventsPack.sourceRegions(RegionCode.en), [RegionCode.cn]);
      expect(
        eventsPack.sourceRegions(RegionCode.kr),
        [RegionCode.en, RegionCode.cn],
      );
      // Of a source region only the events and what their stages drop.
      expect(
        eventsPack.sourceTables,
        ['activity_table.json', 'stage_table.json'],
      );
    });

    test('gives one unsharded pack that survives its own encoding', () {
      final shards = eventsPack.normalize(eventsFixtureInput());
      expect(shards.keys, ['']);

      final json = jsonEncode(eventsPack.encode(shards['']!));
      final decoded =
          eventsPack.decode(jsonDecode(json) as Map<String, Object?>);
      expect(jsonEncode(eventsPack.encode(decoded)), json);
    });

    test('fails on a table without the event list', () {
      final input = eventsFixtureInput();
      final broken = PackInput(
        region: input.region,
        version: input.version,
        tables: {...input.tables, 'activity_table.json': const {}},
      );

      expect(
        () => eventsPack.normalize(broken),
        throwsA(isA<ParseFailure>()),
      );
      expect(
        () => eventsMissionsPack.normalize(broken),
        throwsA(isA<ParseFailure>()),
      );
    });

    test('builds from the activity table alone', () {
      final input = eventsFixtureInput();
      final only = eventsPack.normalize(
        PackInput(
          region: input.region,
          version: input.version,
          tables: {
            'activity_table.json': input.tables['activity_table.json']!,
          },
        ),
      )['']!;

      expect(only.events, hasLength(data.events.length));
      expect(only.event('act46side')!.zones, isEmpty);
      expect(only.upcoming, isEmpty);
      expect(only.annihilations, isEmpty);
      expect(only.recordCosts, isEmpty);
      expect(only.recordRewards, isEmpty);
    });
  });

  group('events', () {
    test('are listed newest first', () {
      final starts = [for (final entry in data.events) entry.startTime];

      expect(starts, [...starts]..sort((a, b) => b.compareTo(a)));
      expect(data.events.first.id, 'act4signvs');
      expect(data.events.last.id, 'act7d5');
    });

    test('are filed the way the game files them', () {
      expect(
        {for (final entry in data.events) entry.id: entry.kind},
        {
          'act46side': EventKind.sideStory,
          'act13side': EventKind.sideStory,
          'act13sre': EventKind.sideStory,
          'act17d0': EventKind.sideStory,
          'act1r6sre': EventKind.sideStory,
          'act11d0': EventKind.sideStory,
          'act3mainss': EventKind.mainStory,
          'act1mainss': EventKind.mainStory,
          'act19mini': EventKind.vignette,
          'act7d5': EventKind.vignette,
          'act59sign': EventKind.signIn,
          'act27login': EventKind.signIn,
          'act4signvs': EventKind.signIn,
          'act5bossrush': EventKind.special,
          'act7collection': EventKind.other,
        },
      );
    });

    test('carry their dates and the reward deadline', () {
      final side = event('act46side');
      expect(side.name, '설산 강림 1101');
      expect(side.startTime, 1776132000);
      expect(side.endTime, 1777921199);
      expect(side.rewardEndTime, 1778525999);
      expect(side.isOpenAt(1776132000), isTrue);
      expect(side.isOpenAt(1777921200), isFalse);
      expect(side.isClaimableAt(1777921200), isTrue);
      expect(side.isClaimableAt(1778526000), isFalse);

      // Without a later deadline the rewards end with the event.
      expect(event('act7d5').rewardEndTime, event('act7d5').endTime);
    });

    test('have zones with name, unlock text, opening time and stages', () {
      final zones = event('act46side').zones;

      expect(
        [for (final zone in zones) zone.zoneId],
        ['act46side_zone1', 'act46side_zone2', 'act46side_zone3'],
      );
      expect(zones[1].name, '개혁의 길');
      expect(zones[1].unlockText, '[순례의 여정] 완료 후 개방');
      // The first zone only says "Locked" (미개방), which is no condition.
      expect(zones[0].unlockText, isNull);
      expect(zones[0].openAt, 1776132000);
      // The EX zone opens a week into the event.
      expect(zones[1].openAt, 1776754800);
      expect(event('act46side').stageSource, EventStageSource.own);
    });

    test('list each stage once, without its Challenge Mode variant', () {
      final zones = event('act46side').zones;

      expect(
        stageIds(zones[0]),
        ['act46side_st01', 'act46side_tr01', 'act46side_07'],
      );
      expect(stageIds(zones[1]), ['act46side_ex01', 'act46side_ex02']);
      expect(zones[0].stages.first.code, 'OS-ST-1');
      expect(zones[0].stages.first.isStory, isTrue);
      expect(zones[0].stages.last.isStory, isFalse);
      // Story stages are not battles.
      expect(event('act46side').stageCount, 6);
      // The main story's six-star variants are left out too.
      expect(
        stageIds(event('act3mainss').zones.single),
        ['st_16-01', 'main_16-01', 'main_16-02'],
      );
    });

    test('leave out the copies of a stage in the other environments', () {
      // Episode 14 has every battle three times: main_, easy_ and tough_.
      final chapter = event('act1mainss');

      expect(stageIds(chapter.zones.single), ['main_14-01']);
      expect(chapter.zones.single.stages.single.code, '14-2');
      expect(chapter.stageCount, 1);
    });

    test('have the Adverse Environment stages that are no copy', () {
      final tables = eventsFixtureTables('kr');
      final table = tables['stage_table.json']!['stages']! as Map;
      table['hard_14-01'] = {
        ...table['tough_14-01']! as Map<String, Object?>,
        'stageId': 'hard_14-01',
        'code': 'H14-1',
      };
      final data = eventsPack.normalize(
        PackInput(
          region: RegionCode.kr,
          version: eventsFixtureInput().version,
          tables: tables,
        ),
      )['']!;
      final zone = data.event('act1mainss')!.zones.single;
      expect(stageIds(zone), ['main_14-01', 'hard_14-01']);
      expect(zone.stages.last.code, 'H14-1');
    });

    test('strip the rich text of unlock conditions', () {
      expect(
        event('act3mainss').zones.single.unlockText,
        '3-8 클리어 후 진행 가능',
      );
    });

    test('carry the opening schedule of a banner with several dates', () {
      expect(
        [
          for (final node in event('act46side').timeline) (node.at, node.title),
        ],
        [
          (1776132000, '<설산 강림 1101> 이벤트 개방 중'),
          (1776754800, "'개혁의 길' 스테이지 개방 중"),
          (1777359600, "'성산의 마음' 스테이지 개방 중"),
        ],
      );
      // A banner that only dates the start says nothing new.
      expect(event('act19mini').timeline, isEmpty);
    });

    test('name their currencies, with the icon a rerun borrows', () {
      final own = event('act46side').currencies.single;
      expect(own.itemId, 'act46side_token_detector');
      expect(own.name, '설원용 다목적 탐지기');
      expect(own.iconId, isNull);

      final rerun = event('act13sre').currencies.single;
      expect(rerun.itemId, 'act13side_token_model_rep_1');
      expect(rerun.iconId, 'act13side_token_model');
      expect(event('act5bossrush').currencies, hasLength(6));
    });

    test('list the tier 3+ materials their stages drop as their own', () {
      final drops = event('act3mainss').drops;

      expect(
        [
          for (final drop in drops)
            (drop.itemId, drop.stageIds.join(' '), drop.isRare),
        ],
        [
          ('30063', 'main_16-02', false),
          // The tier 4 material is only the rare extra of that stage.
          ('30064', 'main_16-02', true),
        ],
      );
      // 30013 is a side drop of act46side_07: every stage has those.
      expect(
        [for (final drop in event('act46side').drops) drop.itemId],
        ['30023'],
      );
    });

    test('do not take the reward of a first clear for a drop', () {
      // easy_14-01 gives 31063 once, for the first three stars; only the
      // standard stage drops it.
      final drop = event('act1mainss').drops.single;

      expect(drop.itemId, '31063');
      expect(drop.stageIds, ['main_14-01']);
      expect(drop.isRare, isFalse);
    });

    test('name the operator their missions give', () {
      final operator = event('act46side').operators.single;

      expect(operator.id, 'char_1047_halo2');
      expect(operator.name, '아스트젠 더 라이트체이서');
      expect(operator.isOutfit, isFalse);
    });

    test('name the outfit a vignette gives after its operator', () {
      final outfit = event('act19mini').operators.single;

      expect(outfit.id, 'char_325_bison');
      expect(outfit.name, '바이슨');
      expect(outfit.skinId, 'char_325_bison@yun#7');
      expect(outfit.isOutfit, isTrue);
    });

    test('keep the story blurb on the first run only', () {
      expect(event('act13side').description, startsWith('빛의 기사가 귀환함으로'));
      expect(event('act13sre').description, isNull);
      expect(event('act5bossrush').description, isNull);
    });

    test('count the missions the mission pack has for them', () {
      final missions = eventMissionsFixtureData().missions;

      for (final entry in data.events) {
        expect(
          entry.missionCount,
          missions[entry.id]?.length ?? 0,
          reason: entry.id,
        );
      }
      expect(event('act46side').missionCount, 3);
    });
  });

  group('unlock texts', () {
    /// The unlock texts of the KR fixture once [texts] replaced those of
    /// its zones.
    Map<String, String?> unlockTexts(Map<String, String> texts) {
      final tables = eventsFixtureTables('kr');
      final details = tables['activity_table.json']!['activity']! as Map;
      for (final byEvent in details.values.cast<Map<Object?, Object?>>()) {
        for (final detail in byEvent.values.cast<Map<Object?, Object?>>()) {
          for (final MapEntry(:key, :value) in detail.entries) {
            if ('$key'.startsWith('zone') && value is Map) {
              for (final MapEntry(key: zoneId, value: zone) in value.entries) {
                if (texts[zoneId] case final text?) {
                  (zone as Map)['unlockText'] = text;
                }
              }
            }
          }
        }
      }
      final built = eventsPack.normalize(
        PackInput(
          region: RegionCode.kr,
          version: eventsFixtureInput().version,
          tables: tables,
        ),
      )['']!;
      return {
        for (final entry in built.events)
          for (final zone in entry.zones) zone.zoneId: zone.unlockText,
      };
    }

    test('leave out every stock label, not only the most frequent', () {
      final texts = unlockTexts({
        'act46side_zone2': '스테이지 미개방',
        'act19mini_zone1': '스테이지 미개방',
        'act1r6sre_zone2': '스테이지 미개방',
      });

      expect(texts['act46side_zone1'], isNull);
      expect(texts['act46side_zone2'], isNull);
      expect(texts['act19mini_zone1'], isNull);
      expect(texts['act46side_zone3'], '[순례의 여정] 완료 후 개방');
    });

    test('keep a condition however many zones share it', () {
      final texts = unlockTexts({
        'act19mini_zone1': '3-8 클리어 후 진행 가능',
        'act1r6sre_zone2': '3-8 클리어 후 진행 가능',
        'act13sre_zone2': '3-8 클리어 후 진행 가능',
        'act5bossrush_zone1': '첫 예선 경기 완료 후 개방',
      });

      expect(texts['act19mini_zone1'], '3-8 클리어 후 진행 가능');
      // On one zone only: not a stock label either.
      expect(texts['act5bossrush_zone1'], '첫 예선 경기 완료 후 개방');
    });

    test('keep an unquoted condition that names a zone', () {
      const text = '세컨드 윈드 클리어 후 개방';
      final texts = unlockTexts({
        'act46side_zone2': text,
        'act19mini_zone1': text,
        'act1r6sre_zone2': text,
      });

      expect(texts['act46side_zone2'], text);
    });
  });

  group('a mode that stays', () {
    EventsData permanent(String region, String id) {
      final input = eventsFixtureInput();
      final tables =
          region == 'kr' ? input.tables : input.sources[RegionCode.cn]!.tables;
      final info = (tables['activity_table.json']!['basicInfo']! as Map)[id]!;
      (info as Map)
        ..['endTime'] = 4092580799
        ..['rewardEndTime'] = 4092580799;
      final built = eventsPack.normalize(input)['']!;
      return eventsPack.decode(
        jsonDecode(jsonEncode(eventsPack.encode(built)))
            as Map<String, Object?>,
      );
    }

    test('is told from an event by its placeholder end', () {
      final built = permanent('kr', 'act59sign');

      expect(built.event('act59sign')!.isPermanent, isTrue);
      expect(
        [
          for (final e in built.events)
            if (e.isPermanent) e.id,
        ],
        ['act59sign'],
      );
      expect(data.events.any((e) => e.isPermanent), isFalse);
      expect(data.upcoming.any((e) => e.isPermanent), isFalse);
      expect(
        permanent('cn', 'act53side').upcomingEvent('act53side')!.isPermanent,
        isTrue,
      );
    });

    test('is not among the running events unless asked for', () {
      final built = permanent('kr', 'act59sign');

      expect(built.event('act59sign')!.isOpenAt(1795500000), isTrue);
      expect(
        [for (final e in built.openAt(1795500000)) e.id],
        ['act4signvs'],
      );
      expect(
        [
          for (final e in built.openAt(1795500000, includePermanent: true))
            e.id,
        ],
        ['act4signvs', 'act59sign'],
      );
    });
  });

  group('record copies', () {
    test('have their own sanity cost only where it differs', () {
      // CW-6 costs 15 in the event; OF-F1 was paid with tickets (-1).
      expect(data.recordCosts, {'act25side_06': 12, 'a003_f01': 9});
    });

    test('have their own rewards where they differ from the event', () {
      // The record gives no event currency.
      final rewards = data.recordRewards['act13side_08']!;
      expect(
        [for (final reward in rewards) reward.type],
        isNot(contains('ACTIVITY_ITEM')),
      );
      expect(
        [
          for (final reward in rewards)
            if (reward.dropType == 'NORMAL') (reward.id, reward.occPercent),
        ],
        [('30023', 'OFTEN')],
      );
      // The same list in both tables is not repeated.
      expect(data.recordRewards, isNot(contains('act13side_tr01')));
    });

    test('with the rewards in another order are the same', () {
      final input = eventsFixtureInput();
      final before = eventsPack.normalize(input)['']!.recordRewards.keys;
      final copies = input.tables['retro_table.json']!['stageList']! as Map;
      for (final copy in copies.values.cast<Map<String, Object?>>()) {
        final info = copy['stageDropInfo']! as Map<String, Object?>;
        info['displayDetailRewards'] =
            (info['displayDetailRewards']! as List).reversed.toList();
      }

      expect(eventsPack.normalize(input)['']!.recordRewards.keys, before);
    });
  });

  test('the costs and rewards of record copies round trip', () {
    const shared = [
      StageReward(
        type: 'MATERIAL',
        id: '30032',
        dropType: 'NORMAL',
        occPercent: 'ALMOST',
      ),
      StageReward(
        type: 'MATERIAL',
        id: '30011',
        dropType: 'ADDITIONAL',
        occPercent: 'SOMETIMES',
      ),
    ];
    final data = EventsData(
      recordCosts: const {'act4d0_06': 12, 'act6d5_01': 0},
      recordRewards: {
        'act9d0_01': shared,
        'act9d0_02': [shared.last],
        // Equal, not identical.
        'act9d0_03': [...shared],
      },
    );
    final json =
        jsonDecode(jsonEncode(eventsPack.encode(data))) as Map<String, Object?>;

    // Each distinct list once.
    expect(json['recordRewards'], {
      'lists': [
        [
          ['MATERIAL', '30032', 'NORMAL', 'ALMOST'],
          ['MATERIAL', '30011', 'ADDITIONAL', 'SOMETIMES'],
        ],
        [
          ['MATERIAL', '30011', 'ADDITIONAL', 'SOMETIMES'],
        ],
      ],
      'stages': {'act9d0_01': 0, 'act9d0_02': 1, 'act9d0_03': 0},
    });
    final decoded = eventsPack.decode(json);
    expect(decoded.recordCosts, data.recordCosts);
    expect(
      {
        for (final MapEntry(:key, :value) in decoded.recordRewards.entries)
          key: [for (final reward in value) reward.toJson()],
      },
      {
        for (final MapEntry(:key, :value) in data.recordRewards.entries)
          key: [for (final reward in value) reward.toJson()],
      },
    );
    expect(jsonEncode(eventsPack.encode(decoded)), jsonEncode(json));

    // Absent when empty, and empty when absent.
    final empty = eventsPack.encode(EventsData());
    expect(empty.keys, isNot(contains('recordCosts')));
    expect(empty.keys, isNot(contains('recordRewards')));
    expect(eventsPack.decode(empty).recordCosts, isEmpty);
    expect(eventsPack.decode(empty).recordRewards, isEmpty);
  });

  group('the seasons of the permanent modes', () {
    EventModeWindow window(String id) =>
        data.modeWindows.singleWhere((window) => window.id == id);

    /// The pack of the fixture with [themes] as its banners.
    EventsData withThemes(List<Map<String, Object?>> themes) {
      final input = eventsFixtureInput();
      return eventsPack.normalize(
        PackInput(
          region: input.region,
          version: input.version,
          tables: {
            'activity_table.json': {
              ...input.tables['activity_table.json']!,
              'actThemes': themes,
            },
          },
        ),
      )['']!;
    }

    test('are the recent ones, soonest first, and no event banner', () {
      // The two seasons of Integrated Strategies that ended more than 60
      // days before the newest banner are left out.
      expect(
        [for (final window in data.modeWindows) window.id],
        ['dis_perm_sandbox_2', 'dis_crisisc_v2_5', 'dis_rogue_6'],
      );
      expect(
        [for (final window in data.modeWindows) window.kind],
        [
          EventModeKind.reclamationAlgorithm,
          EventModeKind.contingencyContract,
          EventModeKind.integratedStrategies,
        ],
      );
    });

    test('carry their dates, name and theme', () {
      final season = window('dis_rogue_6');
      expect(season.start, 1798029000);
      expect(season.end, 1799521199);
      expect(season.topicId, 'rogue_6');
      expect(season.name, '통합 전략 <침몰자의 블랙 플로우> 테마 개방');
      expect(season.isPermanent, isFalse);
      expect(season.isOpenAt(season.start), isTrue);
      expect(season.isOpenAt(season.end), isTrue);
      expect(season.isOpenAt(season.end + 1), isFalse);
      // Only Integrated Strategies has themes with a guide.
      expect(window('dis_crisisc_v2_5').topicId, isNull);
      expect(window('dis_perm_sandbox_2').topicId, isNull);
    });

    test('a later line of the banner is a notice, not the name', () {
      final contract = window('dis_crisisc_v2_5');
      expect(contract.name, '위기 협약 <적묵 작전> 이벤트 개방 중');
      expect(contract.nodes, hasLength(4));
      expect(contract.noticeAt(contract.start), isNull);
      expect(
        contract.noticeAt(contract.nodes[1].at),
        '신규 로테이션 실험 장소 개방 중',
      );
      expect(
        contract.noticeAt(contract.nodes[2].at + 60),
        '상주 지표 추가 및 신규 로테이션 실험 장소 개방',
      );
    });

    test('a name goes on one line and nodes are put in order', () {
      final built = withThemes([
        {
          'id': 'dis_rogue_5',
          'type': 'ROGUELIKE',
          'funcId': 'rogue_5_entry_display_1',
          'startTs': 1000,
          'endTs': 2000,
          'timeNodes': [
            {'title': '나중', 'ts': 1500},
            {'title': '통합 전략 <쉐이의 기이한 계원>\n개방 중', 'ts': 1000},
          ],
        },
      ]);
      expect(
        built.modeWindows.single.name,
        '통합 전략 <쉐이의 기이한 계원> 개방 중',
      );
      expect(built.modeWindows.single.noticeAt(1600), '나중');
    });

    test('a banner without a text is left out, not given a name', () {
      final built = withThemes([
        {
          'id': 'dis_rogue_7',
          'type': 'ROGUELIKE',
          'funcId': 'rogue_7_entry_display_1',
          'startTs': 1000,
          'endTs': 2000,
        },
        {
          'id': 'dis_rune_6',
          'type': 'CRISIS',
          'funcId': 'rune_season_6_1',
          'startTs': 1000,
          'endTs': 2000,
          'timeNodes': [
            {'title': ' ', 'ts': 1000},
          ],
        },
      ]);
      expect(built.modeWindows, isEmpty);
    });

    test('are optional in the data and tolerate an unknown mode', () {
      final json = eventsPack.encode(data);
      expect(
        eventsPack.decode({...json}..remove('modeWindows')).modeWindows,
        isEmpty,
      );
      final mixed = eventsPack.decode({
        ...json,
        'modeWindows': [
          {
            'id': 'x',
            'kind': 'somethingNew',
            'start': 1,
            'end': 2,
            'nodes': [
              [1, 'X'],
            ],
          },
          ...json['modeWindows']! as List,
        ],
      });
      expect(mixed.modeWindows, hasLength(3));
    });
  });

  group('runs of one event', () {
    test('are linked through the permanent record', () {
      expect(event('act13side').rerunId, 'act13sre');
      expect(event('act13side').originalId, isNull);
      expect(event('act13side').isRerun, isFalse);
      expect(event('act13sre').originalId, 'act13side');
      expect(event('act13sre').isRerun, isTrue);
      expect(event('act13sre').retroId, event('act13side').retroId);
    });

    test('are linked through the stage ids a rerun keeps', () {
      // No record and no story archive entry names this pair.
      expect(event('act1r6sre').originalId, 'act17d0');
      expect(event('act17d0').rerunId, 'act1r6sre');
    });

    test('the first run shows the stages of its permanent record', () {
      final first = event('act13side');

      expect(first.stageSource, EventStageSource.record);
      expect(
        [for (final zone in first.zones) zone.zoneId],
        [
          'permanent_sidestory_10_zone1',
          'permanent_sidestory_10_zone2',
          'permanent_sidestory_10_zone3',
        ],
      );
      expect(first.zones.first.name, '카봐렐리엘키');
      // A record has no opening dates.
      expect(first.zones.every((zone) => zone.openAt == null), isTrue);
      expect(
        stageIds(first.zones.first),
        ['act13side_st01', 'act13side_tr01', 'act13side_08'],
      );
      // The record's own drop list: the rerun's has no rare tier 4.
      expect(
        [for (final drop in first.drops) (drop.itemId, drop.isRare)],
        [('30023', false), ('30024', true)],
      );
      expect(
        [for (final drop in event('act13sre').drops) drop.itemId],
        ['30023'],
      );
    });

    test('the rerun owns the event zones', () {
      final rerun = event('act13sre');

      expect(rerun.stageSource, EventStageSource.own);
      expect(rerun.zones.first.zoneId, 'act13sre_zone1');
      expect(rerun.zones.first.openAt, 1681455600);
    });

    test('a first run without a record shows the zones of its rerun', () {
      final first = event('act17d0');

      expect(first.stageSource, EventStageSource.rerun);
      expect(
        [for (final zone in first.zones) zone.zoneId],
        ['act1r6sre_zone1', 'act1r6sre_zone2'],
      );
      // The dates of those zones are the rerun's.
      expect(first.zones.every((zone) => zone.openAt == null), isTrue);
      expect(first.operators.single.name, 'Tachanka');
    });

    test('stages in zones of no event form one unnamed part', () {
      final vignette = event('act7d5');

      expect(vignette.stageSource, EventStageSource.own);
      expect(vignette.zones.single.zoneId, '');
      expect(vignette.zones.single.name, isNull);
      expect(
        stageIds(vignette.zones.single),
        ['act7d5_01', 'act7d5_02', 'act7d5_05'],
      );
    });
  });

  group('permanent records', () {
    test('carry their opening date and star rewards', () {
      final retro = data.retros[event('act13side').retroId]!;

      expect(retro.name, '니어 라이트');
      expect(retro.startTime, 1682622000);
      expect(retro.trailStartTime, 1712041200);
      expect(
        [
          for (final step in retro.trail)
            (step.stars, step.reward.type, step.reward.name),
        ],
        [
          (15, 'CHAR', '와일드메인'),
          (30, 'VOUCHER_FULL_POTENTIAL', '와일드메인의 개인 우편물'),
          (46, 'UNI_COLLECTION', '니어 라이트 가구 소장 세트'),
          (62, 'FURN', '플레이트 《변화》'),
          // The tables the pack reads do not name profile pictures.
          (82, 'PLAYER_AVATAR', null),
        ],
      );
    });
  });

  group('sign-in events', () {
    test('sum what every day gives', () {
      final signIn = event('act59sign').signIn!;

      expect(signIn.days, 10);
      expect(signIn.orundum, 600);
      final byId = {for (final reward in signIn.totals) reward.id: reward};
      expect(byId['4001']!.count, 30000);
      // Items are named by the app's item list, the rest here.
      expect(byId['4001']!.name, isNull);
      expect(byId['char_4227_gallus']!.name, 'GALLUS²');
      expect(byId['furniM_act73d0_messageboard_01']!.name, '최신형 정보 단말기');
      expect(byId['char_446_aroma@epoque#54']!.name, '아로마');
    });

    test('list the operator and the outfit they hand out', () {
      expect(
        [
          for (final entry in event('act59sign').operators)
            (entry.id, entry.isOutfit),
        ],
        [('char_4227_gallus', false), ('char_446_aroma', true)],
      );
    });

    test('read the other shapes of the reward list', () {
      final versus = event('act4signvs').signIn!;
      expect(versus.days, 7);
      expect(versus.orundum, 200);

      final login = event('act27login').signIn!;
      expect(login.days, 1);
      expect(login.orundum, 0);
      expect(login.totals.single.id, 'LIMITED_TKT_GACHA_10_7001');
    });

    test('only sign-in events have totals', () {
      expect(event('act46side').signIn, isNull);
      expect(event('act7collection').signIn, isNull);
    });
  });

  group('upcoming events', () {
    test(
        'are the ones the region ahead had about when the newest shared or later',
        () {
      expect(
        [for (final entry in data.upcoming) entry.id],
        ['act53side', 'act60sign'],
      );
      // act17login ran in CN in 2023 and never came: it is not announced.
      expect(
        eventsFixtureTables('cn')['activity_table.json']!['basicInfo'],
        containsPair('act17login', anything),
      );
    });

    /// The upcoming events once KR had none of [missing].
    List<UpcomingEvent> without(
      Set<String> missing, {
      List<RegionCode> regions = const [RegionCode.cn],
    }) {
      final input = eventsFixtureInput();
      (input.tables['activity_table.json']!['basicInfo']! as Map)
          .removeWhere((id, _) => missing.contains(id));
      return eventsPack
          .normalize(
            PackInput(
              region: input.region,
              version: input.version,
              tables: input.tables,
              sources: {
                for (final region in regions)
                  region: input.sources[RegionCode.cn]!,
              },
            ),
          )['']!
          .upcoming;
    }

    test('include one that later events of the region ahead overtook', () {
      // KR ran act59sign and act4signvs before act27login.
      final upcoming = without({'act27login'});

      expect(
        [for (final entry in upcoming) entry.id],
        ['act27login', 'act53side', 'act60sign'],
      );
    });

    test('leave out one that too many later events overtook', () {
      // Four shared events started after act3mainss in CN.
      final upcoming = without({'act3mainss', 'act27login'});

      expect(
        [for (final entry in upcoming) entry.id],
        ['act27login', 'act53side', 'act60sign'],
      );
    });

    test('come from the nearest region that had them', () {
      final upcoming =
          without({'act27login'}, regions: [RegionCode.en, RegionCode.cn]);

      expect(
        {for (final entry in upcoming) entry.unreleasedSource},
        {'en'},
      );
    });

    test('keep the source name and say where they come from', () {
      final upcoming = data.upcoming.first;

      expect(upcoming.name, '直到大地变成一颗酸橙');
      expect(upcoming.unreleasedSource, 'cn');
      expect(upcoming.kind, EventKind.sideStory);
      expect(upcoming.hasStages, isTrue);
      expect(upcoming.isRerun, isFalse);
      expect(upcoming.sourceStartTime, 1785538800);
      expect(upcoming.operatorIds, ['char_4236_tmslot']);
      expect(data.upcoming.last.kind, EventKind.signIn);
    });

    test('list the stages their materials are farmed on', () {
      final stages = data.upcoming.first.farmStages;

      expect(
        [for (final stage in stages) (stage.stageId, stage.code, stage.sanity)],
        [
          ('act53side_07', 'TO-7', 21),
          ('act53side_08', 'TO-8', 21),
          ('act53side_09', 'TO-9', 21),
        ],
      );
      expect(
        [
          for (final stage in stages)
            for (final drop in stage.drops)
              (drop.itemId, drop.occPercent, drop.isRare),
        ],
        [
          ('30023', 'ALMOST', false),
          ('31013', 'USUAL', false),
          ('31033', 'ALMOST', false),
        ],
      );
      // A sign-in has no stages.
      expect(data.upcoming.last.farmStages, isEmpty);
    });

    test('mark a rare extra and leave out stages without a sanity cost', () {
      final input = eventsFixtureInput();
      final stages = input.sources[RegionCode.cn]!
          .tables['stage_table.json']!['stages']! as Map<String, Object?>;
      (stages['act53side_07']! as Map)['apCost'] = 0;
      final rewards = ((stages['act53side_08']! as Map)['stageDropInfo']!
          as Map)['displayDetailRewards'] as List;
      rewards.add({
        'type': 'MATERIAL',
        'id': '30034',
        'dropType': 'SPECIAL',
        'occPercent': 'SOMETIMES',
      });

      final farmed = eventsPack.normalize(input)['']!.upcoming.first.farmStages;

      expect([for (final stage in farmed) stage.code], ['TO-8', 'TO-9']);
      final extra = farmed.first.drops.last;
      expect(extra.itemId, '30034');
      expect(extra.isRare, isTrue);
      expect(
        UpcomingFarmDrop.fromJson(extra.toJson()).isRare,
        isTrue,
      );
    });

    test('have no farm stages without the stage table of the region ahead', () {
      final input = eventsFixtureInput();
      input.sources[RegionCode.cn]!.tables.remove('stage_table.json');

      final upcoming = eventsPack.normalize(input)['']!.upcoming;

      expect([for (final entry in upcoming) entry.id], hasLength(2));
      expect(upcoming.first.farmStages, isEmpty);
      expect(upcoming.first.toJson(), isNot(contains('farm')));
    });

    test('are dated by the usual delay of the shared stage events', () {
      final own = eventsFixtureTables('kr')['activity_table.json']!;
      final source = eventsFixtureTables('cn')['activity_table.json']!;
      final ownInfo = RawEventsActivityTable.fromJson(own).basicInfo;
      final sourceInfo = RawEventsActivityTable.fromJson(source).basicInfo;
      final delays = [
        for (final info in sourceInfo.values)
          if (info.hasStage && ownInfo.containsKey(info.id))
            ownInfo[info.id]!.startTime - info.startTime,
      ]..sort();
      expect(delays.length, greaterThanOrEqualTo(3));
      final middle = delays.length ~/ 2;
      final median = delays.length.isOdd
          ? delays[middle]
          : (delays[middle - 1] + delays[middle]) ~/ 2;

      final upcoming = data.upcoming.first;
      expect(upcoming.estimatedStartTime, upcoming.sourceStartTime + median);
      // About half a year, as the regions have been apart.
      expect(median ~/ 86400, inInclusiveRange(120, 220));
    });

    test('are empty without a region ahead', () {
      expect(eventsFixtureData(withSource: false).upcoming, isEmpty);
    });

    test('are not dated with fewer than three shared stage events', () {
      final input = eventsFixtureInput();
      final source = input.sources[RegionCode.cn]!;
      final basicInfo = Map<String, Object?>.from(
        source.tables['activity_table.json']!['basicInfo']! as Map,
      )..removeWhere(
          (id, _) =>
              !const {'act46side', 'act59sign', 'act53side'}.contains(id),
        );
      final upcoming = eventsPack
          .normalize(
            PackInput(
              region: input.region,
              version: input.version,
              tables: input.tables,
              sources: {
                RegionCode.cn: PackSource(
                  version: source.version,
                  tables: {
                    'activity_table.json': {'basicInfo': basicInfo},
                  },
                ),
              },
            ),
          )['']!
          .upcoming;

      expect(upcoming.single.id, 'act53side');
      expect(upcoming.single.estimatedStartTime, isNull);
    });
  });

  group('what other pages read', () {
    test('a zone leads to the run that owns it', () {
      expect(data.eventOfZone('act46side_zone2')!.id, 'act46side');
      expect(data.eventOfZone('permanent_sidestory_10_zone1')!.id, 'act13side');
      expect(data.eventOfZone('act13sre_zone1')!.id, 'act13sre');
      // The first run only borrows these zones for its page.
      expect(data.eventOfZone('act1r6sre_zone1')!.id, 'act1r6sre');
      expect(data.eventOfZone('main_2'), isNull);
      expect(data.eventOfZone(''), isNull);
    });

    test('zones the stage table leaves nameless get a title', () {
      expect(data.zoneTitle('act46side_zone2'), '설산 강림 1101');
      expect(data.zoneTitle('permanent_sidestory_10_zone1'), '니어 라이트');
      expect(data.zoneTitle('act13sre_zone1'), '니어 라이트 (재개방)');
      expect(data.zoneTitle('tower_n_05'), '도솔레스 건설부지');
      expect(data.zoneTitle('camp_zone_1'), '염국 용문');
      expect(data.zoneTitle('main_2'), isNull);
    });

    test('the events open at a moment, the one ending first first', () {
      expect(
        [for (final entry in data.openAt(1795500000)) entry.id],
        ['act4signvs'],
      );
      expect(data.openAt(1500000000), isEmpty);
      // act13sre ran inside no other fixture event.
      expect(
        [for (final entry in data.openAt(1681500000)) entry.id],
        ['act13sre'],
      );
    });

    test('Annihilation has its first-clear ladder and rotation', () {
      final permanent = data.annihilation('camp_02')!;
      expect(permanent.windows, isEmpty);
      expect(
        [for (final step in permanent.ladder) step.kills],
        [100, 200, 250],
      );
      expect(
        [
          for (final reward in permanent.ladder.first.rewards)
            (reward.id, reward.count),
        ],
        [('4005', 5), ('2002', 5), ('4001', 5000)],
      );

      final rotating = data.annihilation('camp_r_30')!;
      expect(rotating.isOpenAt(1777834800), isTrue);
      expect(rotating.isOpenAt(1786906800), isFalse);
      expect(permanent.isOpenAt(1777834800), isFalse);
      expect(data.annihilation('camp_99'), isNull);
    });
  });

  group('the missions spec', () {
    late EventMissionsData missions;

    setUpAll(() {
      missions = eventMissionsFixtureData();
    });

    test('is its own enabled pack', () {
      expect(eventsMissionsPack.id, 'events_missions');
      expect(eventsMissionsPack.enabled, isTrue);
      expect(eventsMissionsPack.sourceRegions(RegionCode.kr), isEmpty);
    });

    test('lists the missions of an event in the game order', () {
      expect(
        [
          for (final mission in missions.missions['act46side']!)
            mission.description,
        ],
        ['OS-1 클리어', 'OS-3 클리어', 'OS-5 클리어'],
      );
    });

    test('keeps rewards as ids and names each once', () {
      final rewards = missions.missions['act46side']!.last.rewards;

      expect(
        [for (final reward in rewards) (reward.type, reward.id, reward.count)],
        [
          ('ACTIVITY_ITEM', 'act46side_token_detector', 60),
          ('CHAR', 'char_1047_halo2', 1),
        ],
      );
      expect(rewards.every((reward) => reward.name == null), isTrue);
      expect(missions.names['act46side_token_detector'], '설원용 다목적 탐지기');
      expect(missions.names['char_1047_halo2'], '아스트젠 더 라이트체이서');
      expect(missions.names['furni_tradeLounge_curtain_01'], '금 문양 커튼');
    });

    test('strips the rich text of a mission and keeps its lines', () {
      final text = missions.missions['act11d0']!.single.description;

      expect(text, isNot(contains('<@')));
      expect(text, isNot(contains('</>')));
      expect(text, contains('아이가 처음으로 전투에'));
      expect(text.split('\n'), hasLength(4));
    });

    test('has nothing for an event without missions', () {
      expect(missions.missions.containsKey('act19mini'), isFalse);
    });
  });

  test('stripEventMarkup removes tags and keeps angle brackets of the text',
      () {
    expect(
      stripEventMarkup('<color=#d51c47>3-8</color> 클리어 후'),
      '3-8 클리어 후',
    );
    expect(stripEventMarkup('<@act.missionTips>처음</> 으로'), '처음 으로');
    expect(stripEventMarkup('<루비 윙> 3회 처치'), '<루비 윙> 3회 처치');
  });

  group('eventKindOf', () {
    RawEventBasicInfo info(
      String id, {
      String type = '',
      String displayType = 'NONE',
      bool hasStage = false,
    }) {
      return RawEventBasicInfo(
        id: id,
        type: type,
        displayType: displayType,
        hasStage: hasStage,
      );
    }

    test('goes by the record first: an intermezzo looks like a side story', () {
      final sideLike =
          info('act25side', type: 'TYPE_ACT25SIDE', hasStage: true);

      expect(eventKindOf(sideLike), EventKind.sideStory);
      expect(
        eventKindOf(sideLike, retroType: 'BRANCHLINE'),
        EventKind.intermezzo,
      );
      expect(
        eventKindOf(info('act9d0', displayType: 'BRANCHLINE')),
        EventKind.intermezzo,
      );
    });

    test('does not take a game mode on trial for a side story', () {
      expect(
        eventKindOf(
          info(
            'act1sandbox',
            type: 'DEFAULT',
            displayType: 'SIDESTORY',
            hasStage: true,
          ),
        ),
        EventKind.special,
      );
    });

    test('knows the sign-in types and leaves the rest as other', () {
      expect(
        eventKindOf(info('act15pray', type: 'PRAY_ONLY')),
        EventKind.signIn,
      );
      expect(
        eventKindOf(info('act3access', type: 'CHECKIN_ACCESS')),
        EventKind.signIn,
      );
      expect(
        eventKindOf(info('act1recruit', type: 'RECRUIT_ONLY')),
        EventKind.other,
      );
      expect(
        eventKindOf(info('act1mainss', type: 'YEAR_5_GENERAL', hasStage: true)),
        EventKind.mainStory,
      );
    });
  });
}
