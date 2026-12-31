import 'dart:convert';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/enemies/enemies_tool.dart';
import 'package:arknight_nexus/features/enemies/enemy_appearances.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/features/stages/stages_screen.dart';
import 'package:arknight_nexus/i18n/extra/enemies.dart';
import 'package:arknight_nexus/repositories/blob_store.dart';
import 'package:arknight_nexus/services/normalizers/packs/events_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/level_index_pack.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/tool_test_support.dart';
import 'enemy_test_support.dart';

void main() {
  final fixture = _Fixture.load();

  /// `<title>: <code> <what> ...` per zone of [kind], [what] being
  /// `<label>=<count>[+]`, `?` for "may appear" and `-` for "not in waves",
  /// with a `*` where a rule swaps the enemy on one of two difficulties.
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
                '${zone.closedTower ?? zone.title}: ${row.stage.code}',
                for (final variant in row.variants)
                  '${variant.difficulty?.name ?? variant.trial?.name ?? variant.map ?? variant.label ?? ''}'
                      '=${spawn(variant)}${variant.maySwap ? '*' : ''}',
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
      final group = index.of('enemy_1058_traink').groups.single;
      expect(rows(index.of('enemy_1058_traink'), AppearanceGroupKind.sss), [
        // The tower table has no name for a closed tower: its number.
        '1: LT-3 =1+',
        '아카후알라 정글: LT-3 normal=2 emergency=2',
      ]);
      expect(group.zones.first.title, isNull);
      expect(group.firstRows(1).single.closedTower, 1);
      expect(group.zones.last.closedTower, isNull);
      // Without the events pack no tower has a name, closed or not.
      expect(
        rows(
          fixture.index(events: false).of('enemy_1058_traink'),
          AppearanceGroupKind.sss,
        ),
        ['tower_n_01: LT-3 =1+', 'tower_n_06: LT-3 normal=2 emergency=2'],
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

    test('only the six-star stage may have the group of its conditions', () {
      expect(
        rows(index.of('enemy_10075_mpwrj'), AppearanceGroupKind.main),
        [
          'Dissociative Recombination 해리성 결합: 15-4 '
              'normal=7 sixStar=7+',
        ],
      );
    });

    test('a group nothing in the file switches on may add to the count', () {
      final other = EnemyAppearanceIndex(
        stages: [fixture.stage('main_00-01')],
        index: LevelIndex([
          const LevelIndexShard(
            levels: {
              'obt/main/level_main_00-01': LevelIndexEntry(
                levelId: 'obt/main/level_main_00-01',
                enemies: [
                  LevelIndexEnemy(
                    enemyId: 'e',
                    fixedCount: 2,
                    hiddenCounts: {'h': 1},
                  ),
                ],
              ),
            },
          ),
        ]),
      );
      expect(
        rows(other.of('e'), AppearanceGroupKind.main),
        ['프롤로그 암흑 시대·상: 0-1 =2+'],
      );
    });

    group('of an enemy a level counts', () {
      LevelIndexEntry level(String id, {required bool notCounted}) =>
          LevelIndexEntry(
            levelId: id,
            enemies: [
              LevelIndexEnemy(
                enemyId: 'e',
                fixedCount: 1,
                notCounted: notCounted,
              ),
            ],
          );

      /// The marks on 0-1, whose level does not count the enemy, and on 7-18,
      /// whose level does.
      List<AppearanceCounting?> marks({
        required bool byTable,
        bool known = true,
      }) {
        final appearances = EnemyAppearanceIndex(
          stages: [fixture.stage('main_00-01'), fixture.stage('main_07-16')],
          index: LevelIndex([
            LevelIndexShard(
              levels: {
                for (final (id, notCounted) in [
                  ('obt/main/level_main_00-01', known),
                  ('obt/main/level_main_07-16', false),
                ])
                  id: level(id, notCounted: notCounted),
              },
            ),
          ]),
          notCounted: {if (byTable) 'e'},
        ).of('e');
        return [for (final variant in appearances.variants) variant.counting];
      }

      test('marks a level that leaves it out', () {
        expect(marks(byTable: false), [AppearanceCounting.notHere, null]);
      });

      test('marks a level that counts one the table leaves out', () {
        expect(marks(byTable: true), [null, AppearanceCounting.onlyHere]);
      });

      test('marks nothing while the index does not know', () {
        expect(marks(byTable: false, known: false), [null, null]);
        expect(marks(byTable: true, known: false), [null, null]);
      });
    });

    test('applies what the rules of a harder stage swap', () {
      // The six-star stage of 15-5 puts the second in the place of the
      // first (`level_enemy_replace`), so the first is in the ordinary
      // stage only.
      const zone = 'Dissociative Recombination 해리성 결합: 15-5';
      expect(
        rows(index.of('enemy_10074_mpcata'), AppearanceGroupKind.main),
        ['$zone =15'],
      );
      expect(
        rows(index.of('enemy_10074_mpcata_2'), AppearanceGroupKind.main),
        ['$zone normal=- sixStar=15'],
      );
    });

    group('with a rule that swaps enemies', () {
      const levelId = 'obt/main/level_main_00-01';
      const coopId = 'activities/act2multi/level_act2multi_01';

      EnemyAppearanceIndex levelOf(
        String id,
        Map<String, Map<String, String>> replacements,
      ) =>
          EnemyAppearanceIndex(
            stages: fixture.stages,
            index: LevelIndex([
              LevelIndexShard(
                levels: {
                  id: LevelIndexEntry(
                    levelId: id,
                    enemies: const [
                      LevelIndexEnemy(
                        enemyId: 'a',
                        fixedCount: 3,
                        hiddenCounts: {'normal': 1, 'raid': 2},
                      ),
                      LevelIndexEnemy(enemyId: 'b', fixedCount: 4),
                      LevelIndexEnemy(enemyId: 'c'),
                      LevelIndexEnemy(enemyId: 'd', randomCount: 5),
                    ],
                    hiddenGroups: const {
                      'normal': ['NORMAL'],
                      'raid': ['FOUR_STAR'],
                    },
                    replacements: replacements,
                  ),
                },
              ),
            ]),
          );
      List<String> main(EnemyAppearanceIndex index, String enemyId) => [
            for (final row in rows(index.of(enemyId), AppearanceGroupKind.main))
              row.split(': ').last,
          ];
      List<String> event(EnemyAppearanceIndex index, String enemyId) => [
            for (final row
                in rows(index.of(enemyId), AppearanceGroupKind.event))
              row.split(': ').last,
          ];

      test('an enemy that comes in takes over the counts', () {
        final index = levelOf(levelId, {
          'FOUR_STAR': {'a': 'b', 'd': 'c'},
        });
        expect(main(index, 'a'), ['0-1 =4']);
        // Its own four, and the three and two of the other.
        expect(main(index, 'b'), ['0-1 normal=4 challenge=9']);
        expect(main(index, 'c'), ['0-1 normal=- challenge=?']);
        expect(main(index, 'd'), ['0-1 =?']);
      });

      test('two enemies may trade places', () {
        final index = levelOf(levelId, {
          'FOUR_STAR': {'a': 'b', 'b': 'a'},
        });
        expect(main(index, 'a'), ['0-1 normal=4 challenge=4']);
        expect(main(index, 'b'), ['0-1 normal=4 challenge=5']);
      });

      test('a rule for every difficulty holds on each', () {
        final index = levelOf(levelId, {
          'ALL': {'b': 'c'},
        });
        expect(main(index, 'b'), isEmpty);
        expect(main(index, 'c'), ['0-1 normal=4 challenge=4']);
      });

      test('a co-op stage may have it or not', () {
        // The table calls both stages of the file NORMAL.
        final index = levelOf(coopId, {
          'FOUR_STAR': {'b': 'c'},
        });
        expect(event(index, 'a'), ['IG-1 IG-1=3+ IG-EX-1=3+']);
        expect(event(index, 'b'), ['IG-1 IG-1=4* IG-EX-1=4*']);
        expect(event(index, 'c'), ['IG-1 IG-1=?* IG-EX-1=?*']);
        expect(event(index, 'd'), ['IG-1 IG-1=? IG-EX-1=?']);
      });

      test('a co-op stage has what holds on both difficulties', () {
        final index = levelOf(coopId, {
          for (final difficulty in ['EASY', 'FOUR_STAR', 'NORMAL'])
            difficulty: {'b': 'c'},
        });
        expect(event(index, 'b'), isEmpty);
        expect(event(index, 'c'), ['IG-1 IG-1=4 IG-EX-1=4']);
      });
    });

    test('an Adverse Environment stage has its own reinforced level', () {
      final marshal = index.of('enemy_1420_lrmm');
      expect(rows(marshal, AppearanceGroupKind.main), [
        '에피소드 14 자비의 등대: 14-2 normal=1 tough=1',
      ]);
      expect(
        [for (final variant in marshal.variants) variant.level],
        [0, 1],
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

    test('the trials of a boss event are one row, its team stage is dropped',
        () {
      final appearances = index.of('enemy_2014_csicer');
      expect(rows(appearances, AppearanceGroupKind.event), [
        '인도자의 시련: TN-1 basic=1 spectacular=1',
      ]);
      expect(
        [for (final variant in appearances.variants) variant.stage.stageId],
        ['act5bossrush_01', 'act5bossrush_ex01'],
      );
      // The trial is named even when the enemy is in one of them only.
      expect(
        rows(index.of('enemy_2090_skzjbc'), AppearanceGroupKind.event),
        ['인도자의 시련: TN-4 last=6'],
      );
    });

    test('maps the stage table names alike are numbered in one row', () {
      expect(
        rows(index.of('enemy_1000_gopro_2'), AppearanceGroupKind.event),
        ['위수 협의: 표준 모드 1=4 2=4 3=4'],
      );
    });

    test('a file of enemy data among the levels is no map', () {
      final balloon = index.of('enemy_10040_cnvbln');
      expect(balloon.modes, isEmpty);
      expect(balloon.count, 0);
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

  test('every group, mode and note has a string in five locales', () {
    for (final MapEntry(key: locale, value: strings)
        in enemiesExtraMessages.entries) {
      for (final key in [
        for (final kind in AppearanceGroupKind.values)
          'enemies.stages.group.${kind.name}',
        for (final mode in AppearanceMode.values)
          'enemies.stages.mode.${mode.name}',
        for (final trial in AppearanceTrial.values)
          'enemies.stages.trial.${trial.name}',
        for (final note in [
          'fixed',
          'more',
          'possible',
          'listed',
          'swap',
          'missing',
          'notHere',
          'onlyHere',
        ])
          'enemies.stages.note.$note',
        for (final counting in AppearanceCounting.values)
          'enemies.stages.counting.${counting.name}',
        'enemies.stages.map',
        'enemies.stages.closedTower',
      ]) {
        expect(strings[key], isNotEmpty, reason: '$locale $key');
      }
    }
  });

  final enemies = EnemyFixture.load();

  Finder section() => find.byKey(const Key('enemy-section-appearances'));
  Finder inSection(Finder matching) =>
      find.descendant(of: section(), matching: matching);
  Finder within(String key, Finder matching) =>
      find.descendant(of: find.byKey(Key(key)), matching: matching);

  Future<void> open(
    WidgetTester tester,
    String enemyId,
    Size size, {
    required FakePackService packs,
    List<StageSummary>? stages,
  }) async {
    await pumpTool(
      tester,
      tool: enemiesTool,
      size: size,
      location: enemyPath(enemyId),
      overrides: [
        ...enemyOverrides(enemies),
        regionSnapshotOfProvider.overrideWith(
          (ref, _) async => RegionSnapshot(
            schemaVersionValue: RegionSnapshot.schemaVersion,
            region: RegionCode.kr,
            sourceRevision: 'test',
            sourceVersion: const DataVersion(versionControl: '1.0.0'),
            fetchedAt: DateTime.utc(2026),
            enemies: [
              ...enemies.enemies,
              // The section needs the page of an enemy, not its data.
              if (enemies.enemies.every((enemy) => enemy.enemyId != enemyId))
                EnemyEntry.fromJson({
                  ...enemies.enemy('enemy_1007_slime').toJson(),
                  'enemyId': enemyId,
                }),
            ],
            reference: enemies.reference,
            stages: stages ?? fixture.stages,
          ),
        ),
        packServiceProvider.overrideWithValue(packs),
        blobStoreProvider.overrideWithValue(MemoryBlobStore()),
      ],
    );
    await tester.ensureVisible(section());
    await tester.pumpAndSettle();
  }

  for (final (name, size) in enemyTestSizes) {
    group(name, () {
      testWidgets('lists the stages by group and opens one', (tester) async {
        await open(
          tester,
          'enemy_1506_patrt',
          size,
          packs: fixture.packs(),
        );

        expect(inSection(find.textContaining('스테이지 4곳')), findsOneWidget);
        expect(
          within('enemy-stages-main', find.text('메인 스토리')),
          findsOneWidget,
        );
        expect(within('enemy-stages-main', find.text('4곳')), findsOneWidget);
        expect(inSection(find.text('에피소드 7 고난의 요람')), findsOneWidget);
        // Both variants of 7-18, each with its count.
        for (final id in ['main_07-16', 'main_07-16#f#']) {
          expect(
            within('enemy-stage-variant-$id', find.text('×1')),
            findsOneWidget,
          );
        }
        // One stage: no variant chips, but its reinforced level.
        expect(
          within('enemy-stage-hard_07-04', find.text('강화 1')),
          findsOneWidget,
        );
        expect(
          within('enemy-stage-hard_14-04', find.text('고난')),
          findsOneWidget,
        );
        // The rest is counted, and the numbers are explained.
        expect(inSection(find.text('통합 전략 2개')), findsOneWidget);
        expect(inSection(find.text('홀로그램 매트릭스 1개')), findsOneWidget);
        expect(inSection(find.textContaining('고정 웨이브')), findsOneWidget);
        expect(inSection(find.textContaining('이 서버 기준 1곳')), findsOneWidget);
        expect(inSection(find.textContaining('웨이브 외')), findsNothing);
        expect(tester.takeException(), isNull);

        final challenge =
            find.byKey(const Key('enemy-stage-variant-main_07-16#f#'));
        await tester.ensureVisible(challenge);
        await tester.pumpAndSettle();
        await tester.tap(challenge);
        await pumpToolFrames(tester);
        expect(
          toolTopLocation(tester),
          StagesScreen.detailPath('main_07-16#f#'),
        );
      });

      testWidgets('a row opens its stage', (tester) async {
        await open(tester, 'enemy_1007_slime', size, packs: fixture.packs());
        final row = find.byKey(const Key('enemy-stage-act36side_01'));
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        await tester.tap(row);
        await pumpToolFrames(tester);
        expect(
          toolTopLocation(tester),
          StagesScreen.detailPath('act36side_01'),
        );
      });

      testWidgets('marks the reinforced level on the variant that has it',
          (tester) async {
        await open(tester, 'enemy_1420_lrmm', size, packs: fixture.packs());
        expect(
          within('enemy-stage-variant-tough_14-01', find.text('강화 1')),
          findsOneWidget,
        );
        expect(inSection(find.text('강화 1')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('counts an enemy a six-star rule brings in', (tester) async {
        await open(
          tester,
          'enemy_10074_mpcata_2',
          size,
          packs: fixture.packs(),
        );
        expect(
          within('enemy-stage-variant-main_15-04', find.text('웨이브 외')),
          findsOneWidget,
        );
        expect(
          within('enemy-stage-variant-main_15-04#s', find.text('×15')),
          findsOneWidget,
        );
        expect(inSection(find.textContaining('바뀌기 전의 수')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('says where a co-op stage may swap enemies', (tester) async {
        await open(tester, 'enemy_1277_sgman', size, packs: fixture.packs());
        for (final id in ['act1multi_03', 'act1multi_ex03']) {
          expect(
            within('enemy-stage-variant-$id', find.text('×14*')),
            findsOneWidget,
          );
        }
        expect(inSection(find.textContaining('바뀌기 전의 수')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('names the trials of a boss event', (tester) async {
        await open(tester, 'enemy_2014_csicer', size, packs: fixture.packs());
        for (final (id, label) in [
          ('act5bossrush_01', '기본 시련'),
          ('act5bossrush_ex01', '상급 시련'),
        ]) {
          expect(
            within('enemy-stage-variant-$id', find.text(label)),
            findsOneWidget,
          );
        }
        expect(inSection(find.textContaining('바뀌기 전의 수')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('numbers maps of one name', (tester) async {
        await open(tester, 'enemy_1000_gopro_2', size, packs: fixture.packs());
        expect(
          within(
            'enemy-stage-variant-act1vautochess_m04',
            find.text('맵 2'),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('numbers a closed tower', (tester) async {
        await open(tester, 'enemy_1058_traink', size, packs: fixture.packs());
        expect(inSection(find.text('종료된 보안 파견 구역 1')), findsOneWidget);
        expect(inSection(find.textContaining('tower_n')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('says where the enemy does not count', (tester) async {
        LevelIndexShard shard({required bool notCounted}) => LevelIndexShard(
              levels: {
                for (final (id, notCounted) in [
                  ('obt/main/level_main_14-01', false),
                  ('obt/main/level_tough_14-01', notCounted),
                  ('obt/main/level_main_00-01', notCounted),
                ])
                  id: LevelIndexEntry(
                    levelId: id,
                    enemies: [
                      LevelIndexEnemy(
                        enemyId: 'enemy_1007_slime',
                        fixedCount: 1,
                        notCounted: notCounted,
                      ),
                    ],
                  ),
              },
            );
        FakePackService packs({required bool notCounted}) => FakePackService()
          ..put(
            RegionCode.kr,
            levelIndexPack,
            shard(notCounted: notCounted),
            shard: 'obt_main',
          );

        await open(
          tester,
          'enemy_1007_slime',
          size,
          packs: packs(notCounted: true),
        );
        expect(
          within('enemy-stage-variant-tough_14-01', find.text('적 수 미포함')),
          findsOneWidget,
        );
        // And both difficulties of 0-1.
        expect(inSection(find.text('적 수 미포함')), findsNWidgets(3));
        expect(inSection(find.textContaining('적 수 미포함: ')), findsOneWidget);
        // The page itself is about the enemy everywhere else.
        expect(find.byKey(const Key('enemy-not-counted')), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox());
        await open(
          tester,
          'enemy_1007_slime',
          size,
          packs: packs(notCounted: false),
        );
        expect(inSection(find.textContaining('적 수 미포함')), findsNothing);
      });

      testWidgets('explains the marks the list has', (tester) async {
        await open(tester, 'enemy_1041_lazerd', size, packs: fixture.packs());
        expect(
          within(
            'enemy-stage-variant-act2multi_ex01',
            find.text('등장 가능'),
          ),
          findsOneWidget,
        );
        expect(inSection(find.textContaining('등장 가능: ')), findsOneWidget);
        expect(inSection(find.textContaining('고정 웨이브에서 나오는 수')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a long group is folded until it is opened', (tester) async {
        final stages = [
          for (var i = 1; i <= 20; i++)
            StageSummary(
              stageId: 'main_01-$i',
              code: '1-$i',
              name: '이름이 아주 길어서 한 줄에 다 들어가지 않는 스테이지 $i',
              zoneId: 'main_1',
              zoneName: '에피소드 1',
              zoneType: 'MAINLINE',
              stageType: 'MAIN',
              difficulty: 'NORMAL',
              diffGroup: 'NONE',
              levelId: 'Obt/Main/level_main_01-$i',
              apCost: 6,
            ),
        ];
        final packs = FakePackService()
          ..put(
            RegionCode.kr,
            levelIndexPack,
            LevelIndexShard(
              levels: {
                for (final stage in stages)
                  levelIndexKey(stage.levelId!): LevelIndexEntry(
                    levelId: levelIndexKey(stage.levelId!),
                    enemies: const [
                      LevelIndexEnemy(
                        enemyId: 'enemy_1007_slime',
                        level: 1,
                        fixedCount: 3,
                        randomCount: 2,
                      ),
                    ],
                  ),
              },
            ),
            shard: 'obt_main',
          );
        await open(
          tester,
          'enemy_1007_slime',
          size,
          packs: packs,
          stages: stages,
        );

        expect(inSection(find.text('×3+')), findsNWidgets(12));
        final toggle = find.byKey(const Key('enemy-stages-toggle-main'));
        await tester.ensureVisible(toggle);
        await tester.pumpAndSettle();
        expect(inSection(find.text('20곳 모두 보기')), findsOneWidget);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(inSection(find.text('×3+')), findsNWidgets(20));
        expect(inSection(find.text('접기')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('without the pack it says so and tries again',
          (tester) async {
        final packs = FakePackService();
        await open(tester, 'enemy_1007_slime', size, packs: packs);
        expect(
          inSection(find.textContaining('아직 제공되지 않습니다')),
          findsOneWidget,
        );
        // The rest of the page does not depend on it.
        expect(find.byKey(const Key('enemy-section-stats')), findsOneWidget);

        fixture.packs(into: packs);
        final retry = inSection(find.text('다시 시도'));
        await tester.ensureVisible(retry);
        await tester.pumpAndSettle();
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(inSection(find.textContaining('제공되지 않습니다')), findsNothing);
        // With the events, which had failed as well.
        expect(inSection(find.text('테라밥')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('without the events pack it still lists the stages',
          (tester) async {
        await open(
          tester,
          'enemy_1007_slime',
          size,
          packs: fixture.packs(events: false),
        );
        expect(inSection(find.text('마물 맛기행')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('says when the data has no place for the enemy',
          (tester) async {
        await open(tester, 'enemy_1289_dubmb', size, packs: fixture.packs());
        expect(
          inSection(find.text('이 적이 나오는 곳이 데이터에 없습니다.')),
          findsOneWidget,
        );
        // Stages without a file may have it all the same.
        expect(inSection(find.textContaining('이 서버 기준 1곳')), findsOneWidget);
      });
    });
  }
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

  FakePackService packs({FakePackService? into, bool events = true}) {
    final packs = into ?? FakePackService();
    packs.put(RegionCode.kr, levelIndexPack, shard, shard: 'obt_main');
    if (events) {
      packs.put(RegionCode.kr, eventsPack, eventsData);
    }
    return packs;
  }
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
  {"stageId":"main_14-01","code":"14-2","name":"작전 대책 회의","zoneId":"main_14","zoneName":"에피소드 14 자비의 등대","zoneType":"MAINLINE","stageType":"MAIN","difficulty":"NORMAL","diffGroup":"NORMAL","levelId":"Obt/Main/level_main_14-01","apCost":21},
  {"stageId":"tough_14-01","code":"14-2","name":"작전 대책 회의","zoneId":"main_14","zoneName":"에피소드 14 자비의 등대","zoneType":"MAINLINE","stageType":"MAIN","difficulty":"NORMAL","diffGroup":"TOUGH","levelId":"Obt/Main/level_tough_14-01","apCost":21},
  {"stageId":"easy_14-18","code":"14-20","name":"역대 왕의 행적","zoneId":"main_14","zoneName":"에피소드 14 자비의 등대","zoneType":"MAINLINE","stageType":"MAIN","difficulty":"NORMAL","diffGroup":"EASY","levelId":"Obt/Main/level_easy_14-18","apCost":0},
  {"stageId":"main_14-18","code":"14-20","name":"역대 왕의 행적","zoneId":"main_14","zoneName":"에피소드 14 자비의 등대","zoneType":"MAINLINE","stageType":"MAIN","difficulty":"NORMAL","diffGroup":"NORMAL","levelId":"Obt/Main/level_main_14-18","apCost":24},
  {"stageId":"tough_14-18","code":"14-20","name":"역대 왕의 행적","zoneId":"main_14","zoneName":"에피소드 14 자비의 등대","zoneType":"MAINLINE","stageType":"MAIN","difficulty":"NORMAL","diffGroup":"TOUGH","levelId":"Obt/Main/level_tough_14-18","apCost":24},
  {"stageId":"hard_14-04","code":"H14-4","name":"등대 작전-4","zoneId":"main_14","zoneName":"에피소드 14 자비의 등대","zoneType":"MAINLINE","stageType":"SUB","difficulty":"NORMAL","diffGroup":"TOUGH","levelId":"Obt/Hard/level_hard_14-04","apCost":10},
  {"stageId":"wk_melee_1","code":"CE-1","name":"개인 가구 호송","zoneId":"weekly_9","zoneName":"화물 운송","zoneType":"WEEKLY","stageType":"DAILY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Obt/Weekly/level_weekly_melee_1","apCost":10},
  {"stageId":"main_17-01","code":"17-2","name":"뒤늦은 구원","zoneId":"act4mainss_zone1","zoneName":"Critical Phase Transition 임계 상전이","zoneType":"MAINLINE_ACTIVITY","stageType":"MAIN","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Obt/Main/level_main_17-01","apCost":21},
  {"stageId":"main_17-01#s","code":"17-2","name":"뒤늦은 구원","zoneId":"act4mainss_zone1","zoneName":"Critical Phase Transition 임계 상전이","zoneType":"MAINLINE_ACTIVITY","stageType":"MAIN","difficulty":"SIX_STAR","diffGroup":"NONE","levelId":"Obt/Main/level_main_17-01","apCost":21},
  {"stageId":"act2multi_01","code":"IG-1","name":"무언의 소통","zoneId":"act2multi_zone1","zoneName":"","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/ACT2MULTI/level_act2multi_01","apCost":0},
  {"stageId":"act2multi_ex01","code":"IG-EX-1","name":"무언의 소통","zoneId":"act2multi_zone1","zoneName":"","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/ACT2MULTI/level_act2multi_01","apCost":0},
  {"stageId":"act6bossrush_04","code":"TN-4","name":"쇠락한 소나타","zoneId":"act6bossrush_zone1","zoneName":"눈앞에 닥친 강적","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/act6bossrush/level_bossrush6_04","apCost":0},
  {"stageId":"act6bossrush_tm04","code":"TN-4","name":"쇠락한 소나타","zoneId":"act6bossrush_zone1","zoneName":"눈앞에 닥친 강적","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/act6bossrush/level_bossrush6_04","apCost":0},
  {"stageId":"act6bossrush_ex04","code":"TN-4","name":"쇠락한 소나타","zoneId":"act6bossrush_zone1","zoneName":"눈앞에 닥친 강적","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/act6bossrush/level_bossrush6_ex04","apCost":0},
  {"stageId":"act6bossrush_fin04","code":"TN-4","name":"쇠락한 소나타","zoneId":"act6bossrush_zone1","zoneName":"눈앞에 닥친 강적","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/act6bossrush/level_bossrush6_fin04","apCost":0},
  {"stageId":"act5bossrush_01","code":"TN-1","name":"피 끓는 혹한","zoneId":"act5bossrush_zone1","zoneName":"눈앞에 닥친 강적","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/ACT5BOSSRUSH/level_bossrush5_01","apCost":0},
  {"stageId":"act5bossrush_tm01","code":"TN-1","name":"피 끓는 혹한","zoneId":"act5bossrush_zone1","zoneName":"눈앞에 닥친 강적","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/ACT5BOSSRUSH/level_bossrush5_01","apCost":0},
  {"stageId":"act5bossrush_ex01","code":"TN-1","name":"피 끓는 혹한","zoneId":"act5bossrush_zone1","zoneName":"눈앞에 닥친 강적","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/ACT5BOSSRUSH/level_bossrush5_ex01","apCost":0},
  {"stageId":"main_15-03","code":"15-4","name":"심연의 곁","zoneId":"act2mainss_zone1","zoneName":"Dissociative Recombination 해리성 결합","zoneType":"MAINLINE_ACTIVITY","stageType":"MAIN","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Obt/Main/level_main_15-03","apCost":21},
  {"stageId":"main_15-03#s","code":"15-4","name":"심연의 곁","zoneId":"act2mainss_zone1","zoneName":"Dissociative Recombination 해리성 결합","zoneType":"MAINLINE_ACTIVITY","stageType":"MAIN","difficulty":"SIX_STAR","diffGroup":"NONE","levelId":"Obt/Main/level_main_15-03","apCost":21},
  {"stageId":"main_15-04","code":"15-5","name":"소란스런 분쟁","zoneId":"act2mainss_zone1","zoneName":"Dissociative Recombination 해리성 결합","zoneType":"MAINLINE_ACTIVITY","stageType":"MAIN","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Obt/Main/level_main_15-04","apCost":21},
  {"stageId":"main_15-04#s","code":"15-5","name":"소란스런 분쟁","zoneId":"act2mainss_zone1","zoneName":"Dissociative Recombination 해리성 결합","zoneType":"MAINLINE_ACTIVITY","stageType":"MAIN","difficulty":"SIX_STAR","diffGroup":"NONE","levelId":"Obt/Main/level_main_15-04","apCost":21},
  {"stageId":"act1multi_04","code":"IG-9","name":"이동표적 사격훈련","zoneId":"act1multi_zone1","zoneName":"","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/ACT1MULTI/level_act1multi_04","apCost":0},
  {"stageId":"act1multi_ex04","code":"IG-EX-9","name":"이동표적 사격훈련","zoneId":"act1multi_zone1","zoneName":"","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/ACT1MULTI/level_act1multi_04","apCost":0},
  {"stageId":"act1multi_03","code":"IG-2","name":"암투","zoneId":"act1multi_zone1","zoneName":"","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/ACT1MULTI/level_act1multi_03","apCost":0},
  {"stageId":"act1multi_ex03","code":"IG-EX-2","name":"암투","zoneId":"act1multi_zone1","zoneName":"","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/ACT1MULTI/level_act1multi_03","apCost":0},
  {"stageId":"act1vautochess_m03","code":"표준 모드","name":"AC-2","zoneId":"act1vautochess_zone1","zoneName":"","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/ACT1VAUTOCHESS/level_act1vautochess_m03","apCost":0},
  {"stageId":"act1vautochess_m04","code":"표준 모드","name":"AC-2","zoneId":"act1vautochess_zone1","zoneName":"","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/ACT1VAUTOCHESS/level_act1vautochess_m04","apCost":0},
  {"stageId":"act1vautochess_m05","code":"표준 모드","name":"AC-2","zoneId":"act1vautochess_zone1","zoneName":"","zoneType":"ACTIVITY","stageType":"ACTIVITY","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Activities/ACT1VAUTOCHESS/level_act1vautochess_m05","apCost":0},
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
  {"stageId":"lt_01_03","code":"LT-3","name":"악의 무리","zoneId":"tower_n_01","zoneName":"","zoneType":"CLIMB_TOWER","stageType":"CLIMB_TOWER","difficulty":"NORMAL","diffGroup":"NONE","levelId":"Obt/Legion/LT01/level_lt01_03","apCost":0},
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
  "obt/main/level_main_14-01":{"enemies":[{"id":"enemy_1420_lrmm","count":1}]},
  "obt/main/level_tough_14-01":{"enemies":[{"id":"enemy_1420_lrmm","level":1,"count":1}]},
  "obt/main/level_main_15-04":{"enemies":[{"id":"enemy_10074_mpcata","count":15},{"id":"enemy_10074_mpcata_2"}],"replace":{"SIX_STAR":{"enemy_10074_mpcata":"enemy_10074_mpcata_2"}}},
  "activities/act6bossrush/level_bossrush6_04":{},
  "activities/act6bossrush/level_bossrush6_ex04":{},
  "activities/act6bossrush/level_bossrush6_fin04":{"enemies":[{"id":"enemy_2090_skzjbc","overridden":true,"count":6}]},
  "activities/act1vautochess/level_act1vautochess_m03":{"enemies":[{"id":"enemy_1000_gopro_2","count":4}]},
  "activities/act1vautochess/level_act1vautochess_m04":{"enemies":[{"id":"enemy_1000_gopro_2","count":4}]},
  "activities/act1vautochess/level_act1vautochess_m05":{"enemies":[{"id":"enemy_1000_gopro_2","count":4}]},
  "activities/act1autochess/level_autochess_enemy_data":{"enemies":[{"id":"enemy_10040_cnvbln","overridden":true}]},
  "obt/legion/lt01/level_lt01_03":{"enemies":[{"id":"enemy_1058_traink","overridden":true,"count":1,"random":5}]},
  "obt/main/level_main_15-03":{"enemies":[{"id":"enemy_10075_mpwrj","count":7,"hidden":{"six":3}}]},
  "activities/act1multi/level_act1multi_04":{"enemies":[{"id":"enemy_1363_spnshd_2","hidden":{"fstar":7}}],"groups":{"fstar":["FOUR_STAR"]}},
  "activities/act1multi/level_act1multi_03":{"enemies":[{"id":"enemy_1277_sgman","count":14},{"id":"enemy_1277_sgman_2"}],"replace":{"FOUR_STAR":{"enemy_1277_sgman":"enemy_1277_sgman_2"}}},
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
  {"id":"act6bossrush","name":"인도자의 시련","kind":"special","type":"BOSS_RUSH","start":1781118000,"end":1782327599,"zones":[{"id":"act6bossrush_zone1"}]},
  {"id":"act1vautochess","name":"위수 협의","kind":"special","type":"AUTOCHESS_VERIFY1","start":1746687600,"end":1747853999,"zones":[{"id":"act1vautochess_zone1"}]},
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
