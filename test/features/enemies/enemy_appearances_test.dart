import 'dart:convert';

import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/enemies/enemy_appearances.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final fixture = _Fixture.load();

  /// `<title>: <code> <what> ...` per zone of [kind], [what] being
  /// `<label>=<count>[+]`, `?` for "may appear" and `-` for "not in waves".
  List<String> rows(EnemyAppearances appearances, AppearanceGroupKind kind) {
    String spawn(AppearanceVariant variant) => switch (variant.spawn) {
          AppearanceSpawn.fixed => '${variant.count}${variant.more ? '+' : ''}',
          AppearanceSpawn.possible => '?',
          AppearanceSpawn.listed => '-',
        };
    return [
      for (final group in appearances.groups)
        if (group.kind == kind)
          for (final zone in group.zones)
            for (final row in zone.rows)
              [
                '${zone.title}: ${row.stage.code}',
                for (final variant in row.variants)
                  '${variant.difficulty?.name ?? variant.label ?? ''}'
                      '=${spawn(variant)}',
              ].join(' '),
    ];
  }

  group('the join', () {
    final index = fixture.index();

    test('puts the variants of an operation in one row, by episode', () {
      final patriot = index.of('enemy_1506_patrt');
      expect(rows(patriot, AppearanceGroupKind.main), [
        // Challenge Mode plays the file of its stage.
        '에피소드 7 고난의 요람: 7-18 normal=1 challenge=1',
        '에피소드 7 고난의 요람: H7-4 =1',
        // Adverse Environment has a file of its own. The story environment
        // stage (easy_14-18) names one that does not exist: left out.
        '에피소드 14 자비의 등대: 14-20 normal=1 tough=1',
        '에피소드 14 자비의 등대: H14-4 tough=1',
      ]);
      expect(patriot.count, 4);
      expect(patriot.groups, hasLength(1));
      final levels = {
        for (final variant in patriot.variants)
          variant.stage.stageId: variant.level,
      };
      expect(levels['hard_07-04'], 1);
      expect(levels['main_07-16'], 0);
      // Outside the stage table: two maps of IS, one of the matrix.
      expect(patriot.modes, {
        AppearanceMode.integratedStrategies: 2,
        AppearanceMode.hologram: 1,
      });
    });

    test('groups by kind, events newest first under their names', () {
      final slime = index.of('enemy_1007_slime');
      expect([
        for (final group in slime.groups) (group.kind, group.count),
      ], [
        (AppearanceGroupKind.main, 1),
        (AppearanceGroupKind.event, 3),
        (AppearanceGroupKind.annihilation, 1),
        (AppearanceGroupKind.supplies, 1),
      ]);
      expect(rows(slime, AppearanceGroupKind.event), [
        '테라밥: DT-1 =45',
        // Two zones of one event under one heading.
        '이상적인 도시: 엔드리스 카니발 (재개방): IC-2 =28',
        '이상적인 도시: 엔드리스 카니발 (재개방): IC-P-1 =10',
      ]);
      expect(slime.groups[1].zones, hasLength(2));
      expect(
        rows(slime, AppearanceGroupKind.annihilation),
        ['null: 우르수스 =62'],
      );
      expect(
        rows(slime, AppearanceGroupKind.supplies),
        ['화물 운송: CE-1 =8'],
      );
      expect(slime.modes, {
        AppearanceMode.paradox: 1,
        AppearanceMode.stronghold: 1,
      });
    });

    test('an SSS floor has its emergency floor, under the tower name', () {
      expect(
        rows(index.of('enemy_1058_traink'), AppearanceGroupKind.sss),
        ['아카후알라 정글: LT-3 normal=2 emergency=2'],
      );
    });

    test('without the events pack the zone names are the headings', () {
      final plain = fixture.index(events: false);
      expect(
        rows(plain.of('enemy_1007_slime'), AppearanceGroupKind.event),
        [
          '마물 맛기행: DT-1 =45',
          '지하 관광: IC-2 =28',
          '엑시비션 트랙: IC-P-1 =10',
        ],
      );
    });

    test('counts the hidden groups the difficulty of the stage turns on', () {
      // 21 fixed ones and two in a group for NORMAL.
      expect(
        rows(index.of('enemy_1027_mob'), AppearanceGroupKind.event),
        ['카즈델리안 레스큐: KR-2 normal=23 challenge=21'],
      );
      expect(
        rows(index.of('enemy_1273_stmgun'), AppearanceGroupKind.event),
        ['카즈델리안 레스큐: KR-5 normal=5 challenge=5'],
      );
      // Only Challenge Mode has it: the ordinary stage is not listed.
      expect(
        rows(index.of('enemy_1182_flasrt_2'), AppearanceGroupKind.event),
        ['니어 라이트 (재개방): NL-S-1 challenge=1'],
      );
    });

    test('a group nothing in the file switches on may add to the count', () {
      expect(
        rows(index.of('enemy_10075_mpwrj'), AppearanceGroupKind.main),
        [
          'Dissociative Recombination 해리성 결합: 15-4 '
              'normal=7+ sixStar=7+',
        ],
      );
    });

    test('says "may appear" where no fixed wave has it', () {
      // Random draws only; the two stages of a co-op map go by their codes.
      expect(
        rows(index.of('enemy_1041_lazerd'), AppearanceGroupKind.event),
        ['협동 경기#2: IG-1 IG-1=? IG-EX-1=?'],
      );
      // A group for FOUR_STAR in a file whose two stages the table both
      // calls NORMAL: one of them has it, the data does not say which.
      expect(
        rows(index.of('enemy_1363_spnshd_2'), AppearanceGroupKind.event),
        ['협동 경기#1: IG-9 IG-9=? IG-EX-9=?'],
      );
      // Spawned by a branch of a level that does not name it.
      expect(
        rows(index.of('enemy_1256_lyacpa_2'), AppearanceGroupKind.event),
        ['도로시의 비전 (재개방): DV-EX-4 =?'],
      );
    });

    test('an enemy a level only names is not in its waves', () {
      final named = EnemyAppearanceIndex(
        stages: [fixture.stage('main_00-01')],
        index: LevelIndex([
          const LevelIndexShard(
            levels: {
              'obt/main/level_main_00-01': LevelIndexEntry(
                levelId: 'obt/main/level_main_00-01',
                enemies: [LevelIndexEnemy(enemyId: 'enemy_1009_lurker')],
              ),
            },
          ),
        ]),
      );
      expect(
        rows(named.of('enemy_1009_lurker'), AppearanceGroupKind.main),
        ['프롤로그 암흑 시대·상: 0-1 =-'],
      );
    });

    test('the rounds of a boss event stay rows, its team stage is dropped', () {
      final appearances = index.of('enemy_2014_csicer');
      expect(rows(appearances, AppearanceGroupKind.event), [
        '인도자의 시련: TN-1 =1',
        '인도자의 시련: TN-1 =1',
      ]);
      expect(
        [for (final variant in appearances.variants) variant.stage.stageId],
        ['act5bossrush_01', 'act5bossrush_ex01'],
      );
    });

    test('chapters that opened as events follow the numbered ones', () {
      LevelIndexEntry level(String id) => LevelIndexEntry(
            levelId: id,
            enemies: const [LevelIndexEnemy(enemyId: 'e', fixedCount: 1)],
          );
      final all = EnemyAppearanceIndex(
        stages: fixture.stages,
        index: LevelIndex([
          LevelIndexShard(
            levels: {
              for (final id in [
                'obt/main/level_main_17-01',
                'obt/main/level_main_15-03',
                'obt/main/level_main_14-18',
                'obt/main/level_main_00-01',
              ])
                id: level(id),
            },
          ),
        ]),
      );
      expect(
        [
          for (final zone in all.of('e').groups.single.zones)
            zone.rows.single.stage.code,
        ],
        ['0-1', '14-20', '15-4', '17-2'],
      );
    });

    test('counts the level files the index lacks, once each', () {
      // act15d5_01 and its Challenge Mode; not easy_14-18.
      expect(index.missingLevels, 1);
    });

    test('an unknown enemy appears nowhere', () {
      final none = index.of('enemy_none');
      expect(none.count, 0);
      expect(none.modes, isEmpty);
    });

    test('firstRows cuts across the zones', () {
      final events = index.of('enemy_1007_slime').groups[1];
      expect([
        for (final zone in events.firstRows(2)) zone.rows.length,
      ], [
        1,
        1,
      ]);
      expect(events.firstRows(1), hasLength(1));
      expect(events.firstRows(99), hasLength(2));
    });
  });

  test('a level file belongs to a mode by its folder', () {
    expect(
        {
          for (final id in [
            'Obt/Roguelike/ro1/level_rogue1_1-1',
            'obt/memory/level_memory_12fce_1',
            'obt/sandbox/sandbox_1/level_sandbox_1',
            'obt/rune/level_rune_01-01',
            'obt/crisis/v2/level_crisis_v2_01-01',
            'obt/recalrune/level_recalrune_01-01',
            'obt/training/level_mechanism_1',
            'activities/act1autochess/level_act1autochess_01',
            'activities/act6fun/level_act6fun_01',
            'obt/new/level_new',
            'level_root',
          ])
            id: AppearanceMode.of(id).name,
        }.values,
        [
          'integratedStrategies',
          'paradox',
          'reclamation',
          'contingency',
          'contingency',
          'hologram',
          'tutorial',
          'stronghold',
          'event',
          'other',
          'other',
        ]);
  });
}

/// Real rows of the KR data (53.2.0): stages of the snapshot, levels of the
/// level index cut down to the enemies the tests ask for, and the events
/// that own the stages' zones.
class _Fixture {
  _Fixture._(this.stages, this.shard, this.eventsData);

  factory _Fixture.load() {
    final json = jsonDecode(_json) as Map<String, Object?>;
    return _Fixture._(
      [
        for (final stage in json['stages']! as List)
          StageSummary.fromJson(Map<String, Object?>.from(stage as Map)),
      ],
      LevelIndexShard.fromJson(json),
      EventsData.fromJson(json),
    );
  }

  final List<StageSummary> stages;
  final LevelIndexShard shard;
  final EventsData eventsData;

  StageSummary stage(String id) =>
      stages.firstWhere((stage) => stage.stageId == id);

  EnemyAppearanceIndex index({bool events = true}) => EnemyAppearanceIndex(
        stages: stages,
        index: LevelIndex([shard]),
        events: events ? eventsData : null,
      );
}

const _json = r'''
{
"stages": [
  {"stageId":"main_00-01","code":"0-1","name":"붕괴","zoneId":"main_0","zoneName":"프롤로그 암흑 시대·상","zoneType":"MAINLINE","stageType":"MAIN","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Obt/Main/level_main_00-01","apCost":6},
  {"stageId":"main_00-01#f#","code":"0-1","name":"붕괴","zoneId":"main_0","zoneName":"프롤로그 암흑 시대·상","zoneType":"MAINLINE","stageType":"MAIN","difficulty":"FOUR_STAR","diffGroup":"NONE","levelId":"Obt/Main/level_main_00-01","apCost":6},
  {"stageId":"guide_01","code":"???","name":"","zoneId":"guide_1","zoneName":"","zoneType":"GUIDE","stageType":"GUIDE","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Obt/Guide/level_guide_01","apCost":0},
  {"stageId":"main_07-16","code":"7-18","name":"애국자의 죽음","zoneId":"main_7","zoneName":"에피소드 7 고난의 요람","zoneType":"MAINLINE","stageType":"MAIN","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Obt/Main/level_main_07-16","apCost":21},
  {"stageId":"main_07-16#f#","code":"7-18","name":"애국자의 죽음","zoneId":"main_7","zoneName":"에피소드 7 고난의 요람","zoneType":"MAINLINE","stageType":"MAIN","difficulty":"FOUR_STAR","diffGroup":"NONE","levelId":"Obt/Main/level_main_07-16","apCost":21},
  {"stageId":"hard_07-04","code":"H7-4","name":"스타파이어 작전-4","zoneId":"main_7","zoneName":"에피소드 7 고난의 요람","zoneType":"MAINLINE","stageType":"SUB","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Obt/Hard/level_hard_07-04","apCost":10},
  {"stageId":"easy_14-18","code":"14-20","name":"역대 왕의 행적","zoneId":"main_14","zoneName":"에피소드 14 자비의 등대","zoneType":"MAINLINE","stageType":"MAIN","difficulty":"NORMAL","diffGroup":"EASY","levelId":"Obt/Main/level_easy_14-18","apCost":0},
  {"stageId":"main_14-18","code":"14-20","name":"역대 왕의 행적","zoneId":"main_14","zoneName":"에피소드 14 자비의 등대","zoneType":"MAINLINE","stageType":"MAIN","difficulty":"NORMAL","diffGroup":"NORMAL","levelId":"Obt/Main/level_main_14-18","apCost":24},
  {"stageId":"tough_14-18","code":"14-20","name":"역대 왕의 행적","zoneId":"main_14","zoneName":"에피소드 14 자비의 등대","zoneType":"MAINLINE","stageType":"MAIN","difficulty":"NORMAL","diffGroup":"TOUGH","levelId":"Obt/Main/level_tough_14-18","apCost":24},
  {"stageId":"hard_14-04","code":"H14-4","name":"등대 작전-4","zoneId":"main_14","zoneName":"에피소드 14 자비의 등대","zoneType":"MAINLINE","stageType":"SUB","difficulty":"NORMAL","diffGroup":"TOUGH","levelId":"Obt/Hard/level_hard_14-04","apCost":10},
  {"stageId":"wk_melee_1","code":"CE-1","name":"개인 가구 호송","zoneId":"weekly_9","zoneName":"화물 운송","zoneType":"WEEKLY","stageType":"DAILY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Obt/Weekly/level_weekly_melee_1","apCost":10},
  {"stageId":"main_17-01","code":"17-2","name":"뒤늦은 구원","zoneId":"act4mainss_zone1","zoneName":"Critical Phase Transition 임계 상전이","zoneType":"MAINLINE_ACTIVITY","stageType":"MAIN","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Obt/Main/level_main_17-01","apCost":21},
  {"stageId":"main_17-01#s","code":"17-2","name":"뒤늦은 구원","zoneId":"act4mainss_zone1","zoneName":"Critical Phase Transition 임계 상전이","zoneType":"MAINLINE_ACTIVITY","stageType":"MAIN","difficulty":"SIX_STAR","diffGroup":"NONE","levelId":"Obt/Main/level_main_17-01","apCost":21},
  {"stageId":"act2multi_01","code":"IG-1","name":"무언의 소통","zoneId":"act2multi_zone1","zoneName":"","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/ACT2MULTI/level_act2multi_01","apCost":0},
  {"stageId":"act2multi_ex01","code":"IG-EX-1","name":"무언의 소통","zoneId":"act2multi_zone1","zoneName":"","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/ACT2MULTI/level_act2multi_01","apCost":0},
  {"stageId":"act5bossrush_01","code":"TN-1","name":"피 끓는 혹한","zoneId":"act5bossrush_zone1","zoneName":"눈앞에 닥친 강적","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/ACT5BOSSRUSH/level_bossrush5_01","apCost":0},
  {"stageId":"act5bossrush_tm01","code":"TN-1","name":"피 끓는 혹한","zoneId":"act5bossrush_zone1","zoneName":"눈앞에 닥친 강적","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/ACT5BOSSRUSH/level_bossrush5_01","apCost":0},
  {"stageId":"act5bossrush_ex01","code":"TN-1","name":"피 끓는 혹한","zoneId":"act5bossrush_zone1","zoneName":"눈앞에 닥친 강적","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/ACT5BOSSRUSH/level_bossrush5_ex01","apCost":0},
  {"stageId":"main_15-03","code":"15-4","name":"심연의 곁","zoneId":"act2mainss_zone1","zoneName":"Dissociative Recombination 해리성 결합","zoneType":"MAINLINE_ACTIVITY","stageType":"MAIN","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Obt/Main/level_main_15-03","apCost":21},
  {"stageId":"main_15-03#s","code":"15-4","name":"심연의 곁","zoneId":"act2mainss_zone1","zoneName":"Dissociative Recombination 해리성 결합","zoneType":"MAINLINE_ACTIVITY","stageType":"MAIN","difficulty":"SIX_STAR","diffGroup":"NONE","levelId":"Obt/Main/level_main_15-03","apCost":21},
  {"stageId":"act1multi_04","code":"IG-9","name":"이동표적 사격훈련","zoneId":"act1multi_zone1","zoneName":"","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/ACT1MULTI/level_act1multi_04","apCost":0},
  {"stageId":"act1multi_ex04","code":"IG-EX-9","name":"이동표적 사격훈련","zoneId":"act1multi_zone1","zoneName":"","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/ACT1MULTI/level_act1multi_04","apCost":0},
  {"stageId":"act36side_01","code":"DT-1","name":"원석충 농장","zoneId":"act36side_zone1","zoneName":"마물 맛기행","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/act36side/level_act36side_01","apCost":9},
  {"stageId":"act17mini_02","code":"KR-2","name":"오르치무가: 지하 탐험","zoneId":"act17mini_zone1","zoneName":"카즈델 입성","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/act17mini/level_act17mini_02","apCost":9},
  {"stageId":"act17mini_02#f#","code":"KR-2","name":"오르치무가: 지하 탐험","zoneId":"act17mini_zone1","zoneName":"카즈델 입성","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"FOUR_STAR","diffGroup":"NONE","levelId":"Activities/act17mini/level_act17mini_02","apCost":9},
  {"stageId":"act17mini_05","code":"KR-5","name":"하이버리: 민병 훈련","zoneId":"act17mini_zone1","zoneName":"카즈델 입성","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/act17mini/level_act17mini_05","apCost":15},
  {"stageId":"act17mini_05#f#","code":"KR-5","name":"하이버리: 민병 훈련","zoneId":"act17mini_zone1","zoneName":"카즈델 입성","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"FOUR_STAR","diffGroup":"NONE","levelId":"Activities/act17mini/level_act17mini_05","apCost":15},
  {"stageId":"act19side_ex04","code":"DV-EX-4","name":"정밀도","zoneId":"act19sre_zone2","zoneName":"라인 랩 본부","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/act19side/level_act19side_ex04","apCost":15},
  {"stageId":"act20side_02","code":"IC-2","name":"낙하","zoneId":"act20sre_zone1","zoneName":"지하 관광","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/ACT20SIDE/level_act20side_02","apCost":9},
  {"stageId":"act20side_sp01","code":"IC-P-1","name":"엑시비션 트랙","zoneId":"act20sre_zone4","zoneName":"엑시비션 트랙","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/ACT20SIDE/level_act20side_sp01","apCost":0},
  {"stageId":"act13side_s01","code":"NL-S-1","name":"연합회 비밀 통로","zoneId":"act13sre_zone3","zoneName":"시티 네온","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/act13side/level_act13side_sub-1-1","apCost":15},
  {"stageId":"act13side_s01#f#","code":"NL-S-1","name":"연합회 비밀 통로","zoneId":"act13sre_zone3","zoneName":"시티 네온","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"FOUR_STAR","diffGroup":"NONE","levelId":"Activities/act13side/level_act13side_sub-1-1","apCost":15},
  {"stageId":"act15d5_01","code":"BH-1","name":"이상한 모임","zoneId":"act15d5_zone1","zoneName":"타지역 파견","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/ACT15d5/level_act15d5_01","apCost":6},
  {"stageId":"act15d5_01#f#","code":"BH-1","name":"이상한 모임","zoneId":"act15d5_zone1","zoneName":"타지역 파견","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"FOUR_STAR","diffGroup":"NONE","levelId":"Activities/ACT15d5/level_act15d5_01","apCost":6},
  {"stageId":"camp_01","code":"우르수스","name":"체르노보그","zoneId":"camp_zone_3","zoneName":"","zoneType":"CAMPAIGN","stageType":"CAMPAIGN","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Obt/Campaign/level_camp_01","apCost":20},
  {"stageId":"lt_06_03","code":"LT-3","name":"적응","zoneId":"tower_n_06","zoneName":"","zoneType":"CLIMB_TOWER","stageType":"CLIMB_TOWER","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Obt/Legion/LT06/level_lt06_03","apCost":0},
  {"stageId":"lt_06_03_ex","code":"LT-3","name":"적응","zoneId":"tower_n_06","zoneName":"","zoneType":"CLIMB_TOWER","stageType":"CLIMB_TOWER","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Obt/Legion/LT06/level_lt06_03_ex","apCost":0}
],
"levels": {
  "obt/main/level_main_00-01":{"enemies":[{"id":"enemy_1007_slime","count":10}]},
  "obt/guide/level_guide_01":{"enemies":[{"id":"enemy_1002_nsabr_s1","overridden":true,"ownData":true,"count":1}]},
  "obt/main/level_main_07-16":{"enemies":[{"id":"enemy_1506_patrt","count":1}]},
  "obt/hard/level_hard_07-04":{"enemies":[{"id":"enemy_1506_patrt","level":1,"overridden":true,"count":1}]},
  "obt/main/level_main_14-18":{"enemies":[{"id":"enemy_1506_patrt","overridden":true,"count":1}]},
  "obt/main/level_tough_14-18":{"enemies":[{"id":"enemy_1506_patrt","overridden":true,"count":1}]},
  "obt/hard/level_hard_14-04":{"enemies":[{"id":"enemy_1506_patrt","count":1}]},
  "obt/weekly/level_weekly_melee_1":{"enemies":[{"id":"enemy_1007_slime","count":8}]},
  "obt/main/level_main_17-01":{"enemies":[{"id":"enemy_10201_muinf","count":21}]},
  "activities/act2multi/level_act2multi_01":{"enemies":[{"id":"enemy_1041_lazerd","random":12}]},
  "activities/act5bossrush/level_bossrush5_01":{"enemies":[{"id":"enemy_2014_csicer","overridden":true,"count":1}]},
  "activities/act5bossrush/level_bossrush5_ex01":{"enemies":[{"id":"enemy_2014_csicer","overridden":true,"count":1}]},
  "obt/main/level_main_15-03":{"enemies":[{"id":"enemy_10075_mpwrj","count":7,"hidden":{"six":3}}]},
  "activities/act1multi/level_act1multi_04":{"enemies":[{"id":"enemy_1363_spnshd_2","hidden":{"fstar":7}}],"groups":{"fstar":["FOUR_STAR"]}},
  "activities/act36side/level_act36side_01":{"enemies":[{"id":"enemy_1007_slime","count":45}]},
  "activities/act17mini/level_act17mini_02":{"enemies":[{"id":"enemy_1027_mob","count":21,"hidden":{"g1":2}}],"groups":{"g1":["NORMAL"],"g2":["FOUR_STAR"]}},
  "activities/act17mini/level_act17mini_05":{"enemies":[{"id":"enemy_1273_stmgun","count":3,"hidden":{"fstar":2,"normal":2}}],"groups":{"fstar":["FOUR_STAR"],"normal":["NORMAL"]}},
  "activities/act19side/level_act19side_ex04":{"enemies":[{"id":"enemy_1251_lysyta_2","count":25}],"unnamed":{"enemy_1256_lyacpa_2":1}},
  "activities/act20side/level_act20side_02":{"enemies":[{"id":"enemy_1007_slime","count":28}]},
  "activities/act20side/level_act20side_sp01":{"enemies":[{"id":"enemy_1007_slime","count":10}]},
  "activities/act13side/level_act13side_sub-1-1":{"enemies":[{"id":"enemy_1182_flasrt_2","hidden":{"raid":1}}],"groups":{"raid":["FOUR_STAR"]}},
  "obt/campaign/level_camp_01":{"enemies":[{"id":"enemy_1007_slime","count":62}]},
  "obt/legion/lt06/level_lt06_03":{"enemies":[{"id":"enemy_1058_traink","overridden":true,"count":2}]},
  "obt/legion/lt06/level_lt06_03_ex":{"enemies":[{"id":"enemy_1058_traink","overridden":true,"count":2}]},
  "obt/recalrune/level_recalrune_01-01":{"enemies":[{"id":"enemy_1506_patrt","count":1,"hidden":{"before":1}}],"groups":{"sotiab1":["ALL"]}},
  "obt/roguelike/ro4/level_rogue4_t-7":{"enemies":[{"id":"enemy_1506_patrt","level":1,"overridden":true,"count":1}]},
  "obt/roguelike/ro4/levelreplacers/level_rogue4_t-7_r1":{"enemies":[{"id":"enemy_1506_patrt","level":1,"overridden":true,"count":1}]},
  "obt/training/level_mechanism_1":{"enemies":[{"id":"enemy_1003_ncbow","count":4}]},
  "activities/act1autochess/level_act1autochess_01":{"enemies":[{"id":"enemy_1007_slime","count":2}]},
  "obt/memory/level_memory_12fce_1":{"enemies":[{"id":"enemy_1007_slime","count":12}]}
},
"events": [
  {"id":"act4mainss","name":"임계 상전이","kind":"mainStory","type":"TYPE_MAINSS","start":1791943200,"end":1793127599,"zones":[{"id":"act4mainss_zone1"}]},
  {"id":"act2multi","name":"협동 경기#2","kind":"special","type":"MULTIPLAY_V3","start":1775026800,"end":1776797999,"zones":[{"id":"act2multi_zone1"}]},
  {"id":"act5bossrush","name":"인도자의 시련","kind":"special","type":"BOSS_RUSH","start":1763622000,"end":1764788399,"zones":[{"id":"act5bossrush_zone1"}]},
  {"id":"act2mainss","name":"해리성 결합","kind":"mainStory","type":"TYPE_MAINSS","start":1758006000,"end":1759172399,"zones":[{"id":"act2mainss_zone1"}]},
  {"id":"act1multi","name":"협동 경기#1","kind":"special","type":"MULTIPLAY_V3","start":1756958400,"end":1758740399,"zones":[{"id":"act1multi_zone1"}]},
  {"id":"act36side","name":"테라밥","kind":"sideStory","type":"TYPE_ACT36SIDE","start":1741590000,"end":1742756399,"zones":[{"id":"act36side_zone1"}]},
  {"id":"act17mini","name":"카즈델리안 레스큐","kind":"vignette","type":"MINISTORY","start":1738893600,"end":1739473199,"zones":[{"id":"act17mini_zone1"}]},
  {"id":"act1mainss","name":"자비의 등대","kind":"mainStory","type":"YEAR_5_GENERAL","start":1730358000,"end":1731524399,"zones":[{"id":"main_14"}]},
  {"id":"act19sre","name":"도로시의 비전 (재개방)","kind":"sideStory","type":"TYPE_ACT9D0","start":1709622000,"end":1710442799,"zones":[{"id":"act19sre_zone2"}]},
  {"id":"act20sre","name":"이상적인 도시: 엔드리스 카니발 (재개방)","kind":"sideStory","type":"TYPE_ACT20SIDE","start":1707202800,"end":1708023599,"zones":[{"id":"act20sre_zone1"},{"id":"act20sre_zone4"}]},
  {"id":"act13sre","name":"니어 라이트 (재개방)","kind":"sideStory","type":"TYPE_ACT13SIDE","start":1681455600,"end":1682276399,"zones":[{"id":"act13sre_zone3"}]},
  {"id":"act15d5","name":"비욘드 히어","kind":"vignette","type":"MINISTORY","start":1625547600,"end":1626116399,"zones":[{"id":"act15d5_zone1"}]}
],
"zoneNames": {"tower_n_06":"아카후알라 정글","camp_zone_3":"우르수스"}
}
''';
