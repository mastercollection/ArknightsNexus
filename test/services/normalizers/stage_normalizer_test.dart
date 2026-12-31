import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/raw_models/enemy_database.dart';
import 'package:arknight_nexus/raw_models/enemy_handbook.dart';
import 'package:arknight_nexus/raw_models/level_data.dart';
import 'package:arknight_nexus/raw_models/stage_table.dart';
import 'package:arknight_nexus/raw_models/zone_table.dart';
import 'package:arknight_nexus/services/normalizers/stage_normalizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const normalizer = StageNormalizer();

  test('summarizes stages with their zone', () async {
    final stages = RawStageTable.fromJson(await _fixture('stage_table.json'));
    final zones = RawZoneTable.fromJson(await _fixture('zone_table.json'));

    final summaries = {
      for (final stage in normalizer.summaries(stages, zones))
        stage.stageId: stage,
    };

    final normal = summaries['main_01-07']!;
    expect(normal.code, '1-7');
    expect(normal.name, 'The Tyrant');
    expect(normal.zoneName, 'Episode 1 Evil Time Part 2');
    expect(normal.levelId, 'Obt/Main/level_main_01-07');
    expect(normal.apCost, 6);
    expect(normal.isChallengeMode, isFalse);

    final challenge = summaries['main_01-07#f#']!;
    expect(challenge.isChallengeMode, isTrue);
    expect(challenge.levelId, normal.levelId);
    expect(
      StageSummary.fromJson(normal.toJson()).toJson(),
      normal.toJson(),
    );

    expect(normal.expGain, 60);
    expect(normal.goldGain, 60);
    expect(normal.hardStageId, 'main_01-07#f#');
    expect(normal.sixStarStageId, isNull);
    expect(normal.sixStarRules, isEmpty);
    expect(challenge.hardStageId, isNull);
  });

  test('lists the conditions of a six-star stage', () async {
    final table = await _fixture('stage_table.json');
    final stages = Map<String, Object?>.from(table['stages']! as Map);
    final normal = Map<String, Object?>.from(stages['main_01-07']! as Map);
    stages['main_01-07'] = {...normal, 'sixStarStageId': ' main_01-07#s '};
    stages['main_01-07#s'] = {
      ...normal,
      'stageId': 'main_01-07#s',
      'difficulty': 'SIX_STAR',
      'hardStagedId': null,
      'advancedRuneIdList1': ['rune_1a', 'rune_missing', 'rune_blank'],
      'advancedRuneIdList2': ['rune_2a'],
    };
    final summaries = {
      for (final stage in normalizer.summaries(
        RawStageTable.fromJson({
          'stages': stages,
          'sixStarRuneData': {
            'rune_2a': {'runeId': 'rune_2a', 'runeDesc': 'Costs rise'},
            'rune_1a': {'runeId': 'rune_1a', 'runeDesc': ' Enemies hasten '},
            'rune_blank': {'runeId': 'rune_blank', 'runeDesc': '  '},
          },
        }),
        RawZoneTable.fromJson(await _fixture('zone_table.json')),
      ))
        stage.stageId: stage,
    };

    expect(summaries['main_01-07']!.sixStarStageId, 'main_01-07#s');
    final sixStar = summaries['main_01-07#s']!;
    // The first list, then the second; ids without a text are left out.
    expect(sixStar.sixStarRules, ['Enemies hasten', 'Costs rise']);
    expect(sixStar.hardStageId, isNull);
    expect(
      StageSummary.fromJson(sixStar.toJson()).toJson(),
      sixStar.toJson(),
    );
  });

  group('stage detail', () {
    late StageDetail detail;

    setUpAll(() async {
      final enemies = normalizer.enemies(
        RawEnemyDatabase.fromJson(await _fixture('enemy_database.json')),
        RawEnemyHandbookTable.fromJson(
          await _fixture('enemy_handbook_table.json'),
        ),
      );
      detail = normalizer.detail(
        'main_01-07',
        RawLevelData.fromJson(await _fixture('level_main_01-07.json')),
        {for (final enemy in enemies) enemy.enemyId: enemy},
      );
    });

    test('reads the options and the map bottom row first', () {
      expect(detail.options.characterLimit, 8);
      expect(detail.options.maxLifePoint, 10);
      expect(detail.options.initialCost, 10);
      expect(detail.map.width, 11);
      expect(detail.map.height, 7);
      expect(detail.map.tiles, hasLength(77));

      expect(detail.devices.single.characterKey, 'trap_002_emp');
      expect(
        detail.devices.single.position,
        const GridPosition(row: 3, col: 3),
      );
    });

    test('lists the enemies with counts and stage stats', () {
      expect(
        detail.enemies.map((enemy) => enemy.enemyId),
        [
          'enemy_1027_mob',
          'enemy_1028_mocock',
          'enemy_1002_nsabr',
          'enemy_1029_shdsbr',
          'enemy_1007_slime_2',
          'enemy_1030_wteeth',
        ],
      );
      expect(detail.hasVariableSpawns, isFalse);

      final rioter = detail.enemies.first;
      expect(rioter.name, 'Rioter');
      expect(rioter.enemyIndex, '17');
      expect(rioter.count, 4);
      expect(rioter.stats.maxHp, 1700);
      expect(rioter.stats.def, 50);
      expect(rioter.stats.blockCnt, 1);
      expect(rioter.stats.applyWay, 'MELEE');

      // The fixture overrides only this slug's HP in the level.
      final slug = detail.enemies[4];
      expect(slug.count, 23);
      expect(slug.stats.maxHp, 999);
      expect(slug.stats.atk, 185);

      // Not in the archive: named from the database instead.
      final missing = detail.enemies.last;
      expect(missing.enemyIndex, isNull);
      expect(missing.name, isNotEmpty);
    });

    test('a stage override keeps what the enemy itself defines', () async {
      final enemies = normalizer.enemies(
        RawEnemyDatabase.fromJson(await _fixture('enemy_database.json')),
        RawEnemyHandbookTable.fromJson(
          await _fixture('enemy_handbook_table.json'),
        ),
      );
      final base = enemies
          .firstWhere((enemy) => enemy.enemyId == 'enemy_1007_slime_2')
          .levels[0]!;
      expect(base.enemyTags, ['infection']);
      expect(base.definedAttributes, contains('maxHp'));

      // The level overrides this slug's HP and nothing else.
      final slug = detail.enemies[4].stats;
      expect(slug.maxHp, 999);
      expect(slug.enemyTags, base.enemyTags);
      expect(slug.sp, isNull);
      expect(slug.definedAttributes, base.definedAttributes);
    });

    test('groups the routes into lanes and paths', () {
      GridPosition at(int row, int col) => GridPosition(row: row, col: col);

      // Three gates on the right, one goal on the left; the middle gate's
      // enemies go round the device above or below it.
      expect(detail.lanes.map((lane) => lane.start), [
        at(5, 10),
        at(1, 10),
        at(3, 10),
      ]);
      expect(detail.lanes.every((lane) => lane.end == at(3, 0)), isTrue);
      expect(detail.lanes.every((lane) => lane.fromGate), isTrue);
      expect(detail.lanes.map((lane) => lane.pathIndexes.length), [1, 1, 2]);
      final enemyCount =
          detail.lanes.fold<int>(0, (sum, lane) => sum + lane.enemyCount);
      expect(enemyCount, 41);
      expect(detail.paths, hasLength(4));

      // Tile by tile through the checkpoints (5,4), (4,4), (4,2), (3,2).
      expect(detail.paths.first.steps.map((step) => step.position), [
        at(5, 10),
        at(5, 9),
        at(5, 8),
        at(5, 7),
        at(5, 6),
        at(5, 5),
        at(5, 4),
        at(4, 4),
        at(4, 3),
        at(4, 2),
        at(3, 2),
        at(3, 1),
        at(3, 0),
      ]);
    });

    test('schedules the spawns as PRTS.Map lists them', () {
      expect(detail.spawns, hasLength(24));
      const times = [6, 12, 18, 19, 32, 35, 50, 50, 53, 56, 65, 65, 71, 71];
      const laterTimes = [75, 76, 86, 87, 94, 94, 99, 107, 108, 116];
      expect(
        detail.spawns.map((spawn) => spawn.time),
        [...times, ...laterTimes],
      );
      expect(detail.lastSpawnTime, 118);
      expect(detail.spawns.first.enemyId, 'enemy_1007_slime_2');
      expect(detail.paths[detail.spawns.first.pathIndex].previewed, isTrue);
    });

    test('round-trips through JSON', () {
      final json = jsonDecode(jsonEncode(detail.toJson()));
      expect(
        StageDetail.fromJson(Map<String, Object?>.from(json as Map)).toJson(),
        detail.toJson(),
      );
    });
  });

  group('an enemy the game does not count', () {
    // The table leaves the slug out of the number; the level can say
    // otherwise, for any enemy.
    Future<(List<EnemyEntry>, StageDetail)> load({
      bool? slugInLevel,
      bool? riotInLevel,
    }) async {
      final database = await _fixture('enemy_database.json');
      for (final (id, defined) in [
        ('enemy_1007_slime_2', true),
        // As the table has it for two enemies: a value nobody defined.
        ('enemy_1028_mocock', false),
      ]) {
        final row = (database[id]! as List).first as Map;
        (row['enemyData'] as Map)['notCountInTotal'] = {
          'm_defined': defined,
          'm_value': true,
        };
      }
      final level = await _fixture('level_main_01-07.json');
      void overwrite(String enemyId, bool? value) {
        if (value == null) {
          return;
        }
        for (final ref in level['enemyDbRefs']! as List) {
          if ((ref as Map)['id'] == enemyId) {
            ref['overwrittenData'] = {
              ...?ref['overwrittenData'] as Map?,
              'notCountInTotal': {'m_defined': true, 'm_value': value},
            };
          }
        }
      }

      overwrite('enemy_1007_slime_2', slugInLevel);
      overwrite('enemy_1027_mob', riotInLevel);
      final enemies = normalizer.enemies(
        RawEnemyDatabase.fromJson(database),
        RawEnemyHandbookTable.fromJson(
          await _fixture('enemy_handbook_table.json'),
        ),
      );
      return (
        enemies,
        normalizer.detail(
          'main_01-07',
          RawLevelData.fromJson(level),
          {for (final enemy in enemies) enemy.enemyId: enemy},
        ),
      );
    }

    List<String> uncounted(StageDetail detail) => [
          for (final enemy in detail.enemies)
            if (enemy.notCounted) enemy.enemyId,
        ];

    test('is marked where the table says so', () async {
      final (enemies, detail) = await load();
      expect(
        [
          for (final enemy in enemies)
            if (enemy.notCounted) enemy.enemyId,
        ],
        ['enemy_1007_slime_2'],
      );
      expect(uncounted(detail), ['enemy_1007_slime_2']);
      final slug = detail.enemies
          .singleWhere((enemy) => enemy.enemyId == 'enemy_1007_slime_2');
      // It spawns all the same, and the flag is no stat of its own.
      expect(slug.count, 23);
      expect(slug.stats.definedAttributes, isNot(contains('notCountInTotal')));
      expect(StageEnemy.fromJson(slug.toJson()).notCounted, isTrue);
    });

    test('follows what the level says, both ways', () async {
      final (_, counted) = await load(slugInLevel: false);
      expect(uncounted(counted), isEmpty);
      final (enemies, detail) = await load(riotInLevel: true);
      expect(uncounted(detail), ['enemy_1027_mob', 'enemy_1007_slime_2']);
      expect(
        enemies.firstWhere((e) => e.enemyId == 'enemy_1027_mob').notCounted,
        isFalse,
      );
    });
  });

  group('the operators a level brings', () {
    Map<String, Object?> character(
      String id, {
      int elite = 2,
      int level = 60,
      int skillIndex = 1,
      int skillLevel = 7,
      Map<String, Object?> more = const {},
    }) =>
        {
          'position': null,
          'hidden': false,
          'inst': {
            'characterKey': id,
            'level': level,
            'phase': 'PHASE_$elite',
            'favorPoint': 100,
            'potentialRank': 0,
          },
          'skillIndex': skillIndex,
          'mainSkillLvl': skillLevel,
          'uniEquipIds': null,
          ...more,
        };

    test('are its squad: the cards, then those on the map', () async {
      final json = await _fixture('level_main_01-07.json');
      json['predefines'] = {
        ...json['predefines']! as Map,
        'characterInsts': [
          character(
            'char_010_chen',
            more: {
              'position': {'row': 2, 'col': 5},
            },
          ),
          character(
            'char_003_kalts',
            more: {
              'position': {'row': 3, 'col': 1},
              'hidden': true,
            },
          ),
        ],
        'characterCards': [
          character(
            'char_002_amiya',
            level: 80,
            skillIndex: 2,
            skillLevel: 10,
            more: {
              'uniEquipIds': [
                {'key': 'uniequip_002_amiya', 'level': 3},
              ],
            },
          ),
          character(
            'char_285_medic2',
            elite: 0,
            level: 30,
            skillIndex: -1,
            // As `level_memory_aroma_1` has it.
            skillLevel: -1,
          ),
          character(
            'char_501_durin',
            elite: 0,
            level: 30,
            skillIndex: -1,
            skillLevel: 0,
          ),
        ],
      };
      final detail = normalizer.detail(
        'mem_amiya_1',
        RawLevelData.fromJson(json),
        const {},
      );
      final [amiya, medic, durin, chen, kaltsit] = detail.squad;

      expect(amiya.operatorId, 'char_002_amiya');
      expect((amiya.elite, amiya.level), (2, 80));
      expect((amiya.skillIndex, amiya.skillLevel), (2, 10));
      expect(amiya.modules, {'uniequip_002_amiya': 3});
      expect(amiya.placedAt, isNull);
      expect(medic.elite, 0);
      expect((medic.skillIndex, medic.skillLevel), (null, 1));
      expect((durin.skillIndex, durin.skillLevel), (null, 1));
      expect(medic.modules, isEmpty);
      expect(chen.placedAt, const GridPosition(row: 2, col: 5));
      expect(chen.hidden, isFalse);
      expect(kaltsit.hidden, isTrue);

      final wire = jsonDecode(jsonEncode(detail.toJson()));
      final copy = StageDetail.fromJson(Map<String, Object?>.from(wire as Map));
      expect(copy.toJson(), detail.toJson());
      expect(copy.squad.first.modules, {'uniequip_002_amiya': 3});
      expect(copy.squad[1].skillIndex, isNull);
      expect(copy.squad.last.placedAt, const GridPosition(row: 3, col: 1));
      expect(copy.squad.last.hidden, isTrue);
    });

    test('of a level without any are left out of the JSON', () async {
      final detail = normalizer.detail(
        'main_01-07',
        RawLevelData.fromJson(await _fixture('level_main_01-07.json')),
        const {},
      );
      expect(detail.squad, isEmpty);
      expect(detail.toJson().containsKey('squad'), isFalse);
    });
  });

  group('the rules of a difficulty', () {
    late Map<String, EnemyEntry> enemies;
    late Map<String, EnemyEntry> ruleEnemies;

    setUpAll(() async {
      enemies = {
        for (final enemy in normalizer.enemies(
          RawEnemyDatabase.fromJson(await _fixture('enemy_database.json')),
          RawEnemyHandbookTable.fromJson(
            await _fixture('enemy_handbook_table.json'),
          ),
        ))
          enemy.enemyId: enemy,
      };
      final text = await File('test/support/fixtures/stage/rule_enemies.json')
          .readAsString();
      ruleEnemies = {
        for (final json in jsonDecode(text) as List)
          (json as Map)['enemyId'] as String:
              EnemyEntry.fromJson(Map<String, Object?>.from(json)),
      };
    });

    Future<StageDetail> detailOf(
      String file,
      String difficulty, {
      Map<String, EnemyEntry>? among,
    }) async {
      return normalizer.detail(
        'stage',
        RawLevelData.fromJson(await _fixture(file)),
        among ?? ruleEnemies,
        difficulty: difficulty,
      );
    }

    /// 1-7 with other runes, devices and enemies.
    Future<StageDetail> altered(
      String difficulty, {
      required List<Object?> runes,
      List<Object?> tokens = const [],
      List<Object?>? waves,
      Map<String, EnemyEntry>? among,
    }) async {
      final json = await _fixture('level_main_01-07.json');
      return normalizer.detail(
        'stage',
        RawLevelData.fromJson({
          ...json,
          'runes': runes,
          'predefines': {'tokenInsts': tokens},
          if (waves != null) 'waves': waves,
        }),
        among ?? enemies,
        difficulty: difficulty,
      );
    }

    test('a device only another difficulty places is not on the stage',
        () async {
      // As EA-EX-4: the Challenge Mode puts up walls and clears trees.
      final runes = [
        {
          'difficultyMask': 'FOUR_STAR',
          'key': 'level_predefines_enable',
          'blackboard': {'wall#1': 1.0, 'wall#2': 1.0, 'tree#1': 0.0},
        },
      ];
      Map<String, Object?> token(String alias, {required bool hidden}) => {
            'position': {'row': 1, 'col': 1},
            'inst': {'characterKey': alias.split('#').first},
            'alias': alias,
            'hidden': hidden,
          };
      final tokens = [
        token('wall#1', hidden: true),
        token('wall#2', hidden: true),
        token('tree#1', hidden: false),
        token('script#1', hidden: true),
      ];
      final waves = [
        {
          'preDelay': 0.0,
          'fragments': [
            {
              'preDelay': 0.0,
              'actions': [
                {'actionType': 'ACTIVATE_PREDEFINED', 'key': 'wall#2'},
              ],
            },
          ],
        },
      ];
      Future<List<(String, bool)>> devices(String difficulty) async => [
            for (final device in (await altered(
              difficulty,
              runes: runes,
              tokens: tokens,
              waves: waves,
            ))
                .devices)
              (device.characterKey, device.hidden),
          ];

      expect(await devices('NORMAL'), [
        // The schedule places the second wall in every battle.
        ('wall', true),
        ('tree', false),
        // Nothing in the file says what becomes of this one.
        ('script', true),
      ]);
      expect(await devices('FOUR_STAR'), [
        ('wall', false),
        ('wall', false),
        ('script', true),
      ]);
    });

    test('a stat counts as changed only when its value is another', () async {
      final detail = await altered(
        'FOUR_STAR',
        runes: [
          {
            'difficultyMask': 'FOUR_STAR',
            'key': 'enemy_attribute_mul',
            'blackboard': {'max_hp': 1.2, 'magic_resistance': 1.2},
          },
          {
            'difficultyMask': 'FOUR_STAR',
            'key': 'enemy_attribute_add',
            'blackboard': {'max_hp': 100.0, 'enemy': 'enemy_1007_slime_2'},
          },
        ],
      );

      final slime = detail.enemies
          .singleWhere((enemy) => enemy.enemyId == 'enemy_1007_slime_2');
      final base = slime.ruleBase['maxHp']!;
      expect(slime.stats.maxHp, ((base + 100) * 1.2).round());
      // An added and a multiplied stat: the order is the app's guess.
      expect(slime.assumedStats, ['maxHp']);
      // 0 × 1.2 is still 0.
      expect(slime.stats.magicResistance, 0);
      expect(slime.ruleBase.keys, ['maxHp']);
      for (final enemy in detail.enemies) {
        if (enemy != slime) {
          expect(enemy.assumedStats, isEmpty);
        }
      }
      expect(
        StageEnemy.fromJson(slime.toJson()).toJson(),
        slime.toJson(),
      );
    });

    test('the normal difficulty of 1-7 is the level as written', () async {
      final detail = await detailOf(
        'level_main_01-07.json',
        'NORMAL',
        among: enemies,
      );

      expect(detail.difficulty, 'NORMAL');
      expect(detail.rules, isEmpty);
      expect(detail.baseOptions, isNull);
      expect(detail.initialDangerLevel, isNull);
      expect(detail.options.maxLifePoint, 10);
      expect(detail.options.costIncreaseTime, 1);
      for (final enemy in detail.enemies) {
        expect(enemy.ruleBase, isEmpty);
        expect(enemy.level, 0);
        expect(enemy.inRegionData, isTrue);
      }
      // Only the slug whose HP the fixture level overrides is marked.
      expect(
        {
          for (final enemy in detail.enemies)
            if (enemy.overridden.isNotEmpty) enemy.enemyId: enemy.overridden,
        },
        {
          'enemy_1007_slime_2': ['maxHp'],
        },
      );
    });

    test('Challenge Mode of 1-7 changes the numbers and keeps the level\'s',
        () async {
      final normal = await detailOf(
        'level_main_01-07.json',
        'NORMAL',
        among: enemies,
      );
      final detail = await detailOf(
        'level_main_01-07.json',
        'FOUR_STAR',
        among: enemies,
      );

      expect(detail.difficulty, 'FOUR_STAR');
      expect(detail.options.maxLifePoint, 1);
      expect(detail.options.costIncreaseTime, 2);
      expect(detail.options.initialCost, 10);
      expect(detail.baseOptions!.maxLifePoint, 10);
      expect(detail.baseOptions!.costIncreaseTime, 1);
      expect(detail.rules.map((rule) => rule.kind), [
        StageRuleKind.lifePoint,
        StageRuleKind.enemyAttributes,
        StageRuleKind.costRecovery,
      ]);

      final rioter = detail.enemies.first;
      expect(rioter.stats.maxHp, 2040); // 1700 × 1.2
      expect(rioter.stats.def, 60); // 50 × 1.2
      expect(rioter.ruleBase, {'atk': 250.0, 'def': 50.0, 'maxHp': 1700.0});
      // On top of the stage's own HP for this slug.
      final slug = detail.enemies[4];
      expect(slug.stats.maxHp, 1199); // 999 × 1.2 = 1198.8
      expect(slug.overridden, ['maxHp']);
      // The same battle otherwise.
      expect(detail.spawns.length, normal.spawns.length);
      expect(
        detail.enemies.map((enemy) => enemy.count),
        normal.enemies.map((enemy) => enemy.count),
      );
      expect(detail.devices.single.hidden, isFalse);

      final json = jsonDecode(jsonEncode(detail.toJson()));
      expect(
        StageDetail.fromJson(Map<String, Object?>.from(json as Map)).toJson(),
        detail.toJson(),
      );
    });

    test('Adverse Environment multiplies the enemies its rules list', () async {
      final detail = await detailOf('level_tough_10-06.json', 'FOUR_STAR');
      final byId = {for (final enemy in detail.enemies) enemy.enemyId: enemy};

      final warrior = byId['enemy_1222_dpvt']!;
      expect(
        (warrior.stats.maxHp, warrior.stats.atk, warrior.stats.def),
        (4320, 408, 144),
      );
      // Its own rule leaves the HP alone.
      final hand = byId['enemy_1220_dzoms']!;
      expect(
        (hand.stats.maxHp, hand.stats.atk, hand.stats.def),
        (1500, 336, 120),
      );
      expect(hand.ruleBase, {'atk': 280.0, 'def': 100.0});
      expect(detail.baseOptions, isNull);
      expect(detail.devices.single.characterKey, 'trap_058_gunctrl');
    });

    test('six-star 15-3 applies its base rules; the rest is the player\'s',
        () async {
      final normal = await detailOf('level_main_15-02.json', 'NORMAL');
      final detail = await detailOf('level_main_15-02.json', 'SIX_STAR');

      expect(normal.options.maxLifePoint, 3);
      expect(normal.rules, isEmpty);
      expect(detail.options.maxLifePoint, 1);
      final helper = detail.enemies.first;
      expect(helper.enemyId, 'enemy_10073_mpcar');
      expect(helper.stats.maxHp, 2400); // 2000 × 1.2
      expect(helper.stats.atk, 330); // 300 × 1.1
      expect(helper.stats.moveSpeed, closeTo(2.47, 1e-9)); // 1.9 × 1.3

      // Both coolers are hidden devices. The schedule places the first in
      // every battle and the second only under a selectable condition.
      for (final battle in [normal, detail]) {
        expect(battle.devices, hasLength(1));
        expect(battle.devices.single.characterKey, 'trap_229_mpcata');
        expect(battle.devices.single.position.row, 3);
        expect(battle.devices.single.hidden, isTrue);
        expect(battle.hasVariableSpawns, isFalse);
      }
    });

    test('PV-S-5 spawns another group and another enemy in Challenge Mode',
        () async {
      Map<String, int> counts(StageDetail detail) => {
            for (final enemy in detail.enemies)
              if (enemy.count > 0) enemy.enemyId: enemy.count,
          };

      final normal = await detailOf('level_act38side_sub-1-5.json', 'NORMAL');
      expect(counts(normal), {
        'enemy_10031_cnvsld_2': 3,
        'enemy_10034_cnvsax_2': 1,
        'enemy_10035_cnvdnc_2': 1,
        'enemy_10041_cnvfire': 1,
        'enemy_1560_cnvlap': 1,
        'enemy_10038_cnvpiz_2': 1,
      });
      // "Every enemy's base stats raised", for every difficulty.
      expect(normal.enemies.first.stats.maxHp, 5400); // 4500 × 1.2
      // The groups are settled by the level's own rules: nothing is a maybe.
      expect(normal.hasVariableSpawns, isFalse);
      expect(normal.spawns.every((spawn) => !spawn.variable), isTrue);

      final challenge =
          await detailOf('level_act38side_sub-1-5.json', 'FOUR_STAR');
      // "More Lead Dancers; every Contestant becomes a Snack Cart."
      expect(counts(challenge), {
        'enemy_10034_cnvsax_2': 1,
        'enemy_10035_cnvdnc_2': 2,
        'enemy_10037_cnvpcar_2': 3,
        'enemy_10041_cnvfire': 1,
        'enemy_1560_cnvlap': 1,
        'enemy_10038_cnvpiz_2': 1,
      });
      expect(
        challenge.spawns.map((spawn) => spawn.enemyId),
        isNot(contains('enemy_10031_cnvsld_2')),
      );
      expect(challenge.enemies.first.stats.maxHp, 5940); // 4500 × 1.2 × 1.1
      expect(challenge.options.maxLifePoint, 1);
      expect(challenge.hasVariableSpawns, isFalse);
      // The boss comes at its second level.
      final boss = challenge.enemies
          .firstWhere((enemy) => enemy.enemyId == 'enemy_1560_cnvlap');
      expect(boss.level, 1);
    });

    test('a spawn that only follows a random draw is a maybe', () async {
      final json = await _fixture('level_act38side_sub-1-5.json');
      final before = normalizer
          .detail('stage', RawLevelData.fromJson(json), ruleEnemies)
          .spawns;
      expect(before.any((spawn) => spawn.variable), isFalse);

      // Actions a pack runs carry the pack's key and no group key.
      final spawn = [
        for (final wave in json['waves']! as List)
          for (final fragment in (wave as Map)['fragments'] as List)
            for (final action in (fragment as Map)['actions'] as List)
              if ((action as Map)['actionType'] == 'SPAWN' &&
                  action['hiddenGroup'] == null)
                action,
      ].first;
      spawn['randomSpawnGroupPackKey'] = 'pack';
      final detail =
          normalizer.detail('stage', RawLevelData.fromJson(json), ruleEnemies);
      expect(detail.hasVariableSpawns, isTrue);
      expect(detail.spawns.where((spawn) => spawn.variable), hasLength(1));
    });

    test('a group no rule of the level names stays a maybe', () async {
      final json = await _fixture('level_act38side_sub-1-5.json');
      final level = RawLevelData.fromJson({...json, 'runes': null});

      final detail = normalizer.detail('stage', level, ruleEnemies);
      // The spawn of the `fstar` group is kept, marked as not certain.
      expect(detail.hasVariableSpawns, isTrue);
      expect(detail.spawns.where((spawn) => spawn.variable), hasLength(1));
      final dancer = detail.enemies
          .firstWhere((enemy) => enemy.enemyId == 'enemy_10035_cnvdnc_2');
      expect(dancer.count, 2);
    });

    test('a security service floor carries its starting danger level',
        () async {
      final detail = await detailOf('level_lt05_01_ex.json', 'NORMAL');

      expect(detail.initialDangerLevel, 2);
      expect(detail.rules.map((rule) => rule.key), [
        'legion_mode_enemy_boost',
        'enemy_damage_scale_when_whether_blocked',
      ]);
      expect(detail.baseOptions, isNull);
    });

    test('marks what a stage changes and an enemy only the level defines',
        () async {
      final json = await _fixture('level_main_01-07.json');
      final refs = [
        for (final ref in json['enemyDbRefs']! as List)
          Map<String, Object?>.from(ref as Map),
      ];
      // The level speeds the first enemy up and defines one of its own.
      refs[0] = {
        ...refs[0],
        'overwrittenData': {
          'attributes': {
            'moveSpeed': {'m_defined': true, 'm_value': 2.5},
            // The enemy's own value: defined, but no change.
            'maxHp': {'m_defined': true, 'm_value': 1700},
          },
          'rangeRadius': {'m_defined': true, 'm_value': 3.0},
        },
      };
      refs.add({
        'useDb': false,
        'id': 'enemy_only_here',
        'level': 0,
        'overwrittenData': {
          'name': {'m_defined': true, 'm_value': 'Only here'},
          'attributes': {
            'maxHp': {'m_defined': true, 'm_value': 10},
          },
        },
      });
      final detail = normalizer.detail(
        'stage',
        RawLevelData.fromJson({...json, 'enemyDbRefs': refs}),
        enemies,
      );

      expect(detail.enemies.first.overridden, ['moveSpeed', 'rangeRadius']);
      expect(detail.enemies.first.stats.moveSpeed, 2.5);
      final own = detail.enemies.last;
      expect(own.name, 'Only here');
      expect(own.inRegionData, isFalse);
      expect(own.overridden, isEmpty);
    });
  });

  test('applies an enemy level on top of level 0', () async {
    final database =
        RawEnemyDatabase.fromJson(await _fixture('enemy_database.json'));

    final base = database.resolve('enemy_1007_slime_2', 0)!;
    final upgraded = database.resolve('enemy_1007_slime_2', 1)!;

    expect(base.attributes.maxHp.value, 1050);
    expect(upgraded.attributes.maxHp.value, 2850);
    expect(upgraded.attributes.atk.value, 400);
    expect(
      upgraded.attributes.moveSpeed.value,
      base.attributes.moveSpeed.value,
    );
    expect(upgraded.name.value, base.name.value);
    expect(database.resolve('enemy_missing', 0), isNull);
  });

  test('reads the archive order, flags, ability lines and linked enemies',
      () async {
    final database =
        RawEnemyDatabase.fromJson(await _fixture('enemy_database.json'));
    final handbookJson = await _fixture('enemy_handbook_table.json');
    final enemyData = Map<String, Object?>.from(
      handbookJson['enemyData']! as Map,
    );
    enemyData['enemy_1007_slime_2'] = {
      ...enemyData['enemy_1007_slime_2']! as Map,
      'hideInHandbook': true,
      'invisibleDetail': true,
      'linkEnemies': ['enemy_1027_mob'],
      'abilityList': [
        {'text': 'First form', 'textFormat': 'TITLE'},
        {'text': 'Explodes on death', 'textFormat': 'NORMAL'},
        {'text': 'Cannot be silenced', 'textFormat': 'SILENCE'},
        {'text': 'Old tables have no format'},
      ],
    };
    final enemies = {
      for (final enemy in normalizer.enemies(
        database,
        RawEnemyHandbookTable.fromJson({
          ...handbookJson,
          'enemyData': enemyData,
        }),
      ))
        enemy.enemyId: enemy,
    };

    final slug = enemies['enemy_1007_slime_2']!;
    expect(slug.sortId, 2);
    expect(slug.hideInHandbook, isTrue);
    expect(slug.invisibleDetail, isTrue);
    expect(slug.linkEnemies, ['enemy_1027_mob']);
    expect(slug.abilityLines.map((line) => (line.text, line.format)), [
      ('First form', 'TITLE'),
      ('Explodes on death', 'NORMAL'),
      ('Cannot be silenced', 'SILENCE'),
      ('Old tables have no format', 'NORMAL'),
    ]);
    // What each level row itself sets, level 0 included.
    expect(slug.levels[0]!.definedAttributes, [
      'maxHp',
      'atk',
      'def',
      'magicResistance',
      'moveSpeed',
      'attackSpeed',
      'baseAttackTime',
      'hpRecoveryPerSec',
      'spRecoveryPerSec',
      'massLevel',
      'stunImmune',
      'lifePointReduce',
      'applyWay',
      'motion',
    ]);
    expect(slug.levels[1]!.definedAttributes, ['maxHp', 'atk']);
    // Level 1 does not define the tags, so level 0's stay.
    expect(slug.levels[1]!.enemyTags, ['infection']);
    expect(
      EnemyEntry.fromJson(
        Map<String, Object?>.from(jsonDecode(jsonEncode(slug.toJson())) as Map),
      ).toJson(),
      slug.toJson(),
    );

    final rioter = enemies['enemy_1027_mob']!;
    expect(rioter.sortId, 53);
    expect(rioter.hideInHandbook, isFalse);
    expect(rioter.invisibleDetail, isFalse);
    expect(rioter.abilityLines, isEmpty);
    expect(rioter.linkEnemies, isEmpty);
    expect(rioter.levels[0]!.enemyTags, isEmpty);
    // Not in the archive.
    expect(enemies['enemy_1030_wteeth']!.sortId, 0);
  });

  test('carries skills and talents through levels and stage overrides',
      () async {
    Map<String, Object?> skill(String key, double cooldown) => {
          'prefabKey': key,
          'priority': 1,
          'cooldown': cooldown,
          'initCooldown': cooldown,
          'spCost': 0,
          'blackboard': [
            {'key': 'atk_scale', 'value': 1.5, 'valueStr': null},
          ],
        };
    Map<String, Object?> defined(Object? value) =>
        {'m_defined': true, 'm_value': value};
    final database = RawEnemyDatabase.fromJson({
      'enemy_test': [
        {
          'level': 0,
          'enemyData': {
            'name': defined('Test'),
            'attributes': {'maxHp': defined(1000)},
            'skills': [skill('ArcticBlast', 8.5)],
            'talentBlackboard': [
              {'key': 'reborn.duration', 'value': 5.0, 'valueStr': null},
            ],
            'enemyTags': defined(['drone']),
            'spData': {
              'spType': 'INCREASE_WITH_TIME',
              'maxSp': 20,
              'initSp': 5,
              'increment': 1.0,
            },
          },
        },
        {
          'level': 1,
          'enemyData': {
            'attributes': {'maxHp': defined(2000)},
            'skills': [skill('IceShield', 30)],
            'talentBlackboard': null,
          },
        },
      ],
    });
    final enemy =
        normalizer.enemies(database, const RawEnemyHandbookTable()).single;

    expect(enemy.levels[0]!.skills.single.key, 'ArcticBlast');
    expect(enemy.levels[0]!.skills.single.values.single.value, 1.5);
    expect(enemy.levels[0]!.talents.single.key, 'reborn.duration');
    // Level 1 replaces the skills and keeps the talents it leaves out.
    expect(enemy.levels[1]!.skills.single.key, 'IceShield');
    expect(enemy.levels[1]!.talents.single.value, 5);
    expect(enemy.levels[0]!.sp!.toJson(), {
      'type': 'INCREASE_WITH_TIME',
      'max': 20,
      'initial': 5,
    });
    // Level 1 has no `spData`, so level 0's stays.
    expect(enemy.levels[1]!.sp!.max, 20);
    expect(enemy.levels[0]!.definedAttributes, ['maxHp']);

    // A stage's own skills replace the level's; its stats patch them.
    final level = await _fixture('level_main_01-07.json');
    final refs = (level['enemyDbRefs']! as List)
        .map((ref) => Map<String, Object?>.from(ref as Map))
        .toList();
    refs.first
      ..['id'] = 'enemy_test'
      ..['overwrittenData'] = {
        'skills': [skill('Override', 4)],
      };
    level['enemyDbRefs'] = refs;
    final detail = normalizer.detail(
      'main_01-07',
      RawLevelData.fromJson(level),
      {enemy.enemyId: enemy},
    );
    final stats = detail.enemies.first.stats;
    expect(stats.skills.single.key, 'Override');
    expect(stats.talents.single.key, 'reborn.duration');
    expect(stats.maxHp, 1000);
    // The override defines neither, so the enemy's own stay.
    expect(stats.enemyTags, ['drone']);
    expect(stats.sp!.initial, 5);
    expect(stats.definedAttributes, ['maxHp']);

    // An override that defines them replaces them; what the enemy's own row
    // defines is still reported as it was.
    refs.first['overwrittenData'] = {
      'attributes': {'atk': defined(77)},
      'enemyTags': defined(['machine']),
      'spData': {'spType': 'INCREASE_WHEN_ATTACK', 'maxSp': 4, 'initSp': 0},
    };
    final overridden = normalizer
        .detail(
          'main_01-07',
          RawLevelData.fromJson(level),
          {enemy.enemyId: enemy},
        )
        .enemies
        .first
        .stats;
    expect(overridden.atk, 77);
    expect(overridden.enemyTags, ['machine']);
    expect(overridden.sp!.toJson(), {'type': 'INCREASE_WHEN_ATTACK', 'max': 4});
    expect(overridden.definedAttributes, ['maxHp']);
    expect(
      EnemyStats.fromJson(
        Map<String, Object?>.from(
          jsonDecode(jsonEncode(stats.toJson())) as Map,
        ),
      ).skills.single.values.single.key,
      'atk_scale',
    );
  });

  test('reads the flattened map grid of newer levels', () {
    final map = RawMapData.fromJson({
      'map': {
        'row_size': 2,
        'column_size': 3,
        'matrix_data': [3, 4, 5, 0, 1, 2],
      },
    });

    expect(map.map, [
      [3, 4, 5],
      [0, 1, 2],
    ]);
  });

  test('maps a level id to its file path', () {
    expect(
      levelFilePath('Obt/Main/level_main_01-07'),
      'obt/main/level_main_01-07.json',
    );
  });
}

Future<Map<String, Object?>> _fixture(String name) async {
  final text = await File('test/support/fixtures/stage/$name').readAsString();
  return Map<String, Object?>.from(jsonDecode(text) as Map);
}
