import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/raw_models/level_index_level.dart';
import 'package:arknight_nexus/repositories/blob_store.dart';
import 'package:arknight_nexus/services/level_index_service.dart';
import 'package:arknight_nexus/services/normalizers/packs/level_index_pack.dart';
import 'package:arknight_nexus/services/pack_service.dart';
import 'package:arknight_nexus/services/published_manifest_source.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../../support/noop_app_logger.dart';
import '../../../support/pack_fixtures.dart';

const _kr = RegionCode.kr;

/// Real KR level files, cut down to what the index reads, plus the two files
/// of the levels folder that are no levels.
const _fixtures = 'test/support/fixtures/packs/level_index/levels';

const _main0301 = 'obt/main/level_main_03-01';
const _main1504 = 'obt/main/level_main_15-04';
const _main1716 = 'obt/main/level_main_17-16';
const _rogue = 'obt/roguelike/ro1/level_rogue1_1-5';
const _packs = 'obt/roguelike/ro5/level_rogue5_sv-7';
const _act38 = 'activities/act38side/level_act38side_ex06';
const _training = 'activities/act17d0/level_act17d0_tr01';
const _cave = 'obt/sandbox/sandbox_2/level_sandbox2_13_02';
const _caves = 'obt/sandbox/sandbox_2/level_sandbox2_04_04';
const _empty = 'obt/sandbox/sandbox_1/level_sandbox1_24';

/// Every fixture file by level id.
FakeLevelDirectory _levels() {
  final root = Directory(_fixtures);
  return FakeLevelDirectory({
    for (final file in root.listSync(recursive: true).whereType<File>())
      file.uri.path
          .substring(root.uri.path.length)
          .replaceFirst(RegExp(r'\.json$'), ''): jsonDecode(
        file.readAsStringSync(),
      ) as Map<String, Object?>,
  });
}

Map<String, LevelIndexShard> _normalize([LevelDirectory? levels]) {
  return levelIndexPack.normalize(
    PackInput(
      region: _kr,
      version: const DataVersion(versionControl: '53.2.0'),
      tables: const {},
      levels: levels ?? _levels(),
    ),
  );
}

/// The fixtures' index, all shards together.
LevelIndex _index() => LevelIndex(_normalize().values);

LevelIndexEntry _entry(String levelId) => _index().level(levelId)!;

/// A level made up for one case, as upstream writes a level.
RawIndexLevel _level({
  List<Map<String, Object?>> refs = const [],
  List<Map<String, Object?>> actions = const [],
  Map<String, Object?>? branches,
  List<Map<String, Object?>> runes = const [],
}) {
  return RawIndexLevel.tryParse({
    'enemyDbRefs': refs,
    'waves': [
      {
        'fragments': [
          {'actions': actions},
        ],
      },
    ],
    'branches': branches,
    'runes': runes,
  })!;
}

Map<String, Object?> _ref(String id, {Object? overwrittenData}) =>
    {'useDb': true, 'id': id, 'level': 0, 'overwrittenData': overwrittenData};

Map<String, Object?> _spawn(
  String key,
  int count, {
  String? hiddenGroup,
  String? randomGroup,
  String? randomPack,
}) =>
    {
      'actionType': 'SPAWN',
      'key': key,
      'count': count,
      'hiddenGroup': hiddenGroup,
      'randomSpawnGroupKey': randomGroup,
      'randomSpawnGroupPackKey': randomPack,
    };

Map<String, Object?> _groupRune(
  String key,
  Object? difficultyMask,
  String group,
) =>
    {
      'difficultyMask': difficultyMask,
      'key': key,
      'blackboard': [
        {'key': 'key', 'value': 0.0, 'valueStr': group},
      ],
    };

void main() {
  test('an enemy keeps whether it counts and the numbers of the level', () {
    LevelIndexEnemy copy(LevelIndexEnemy enemy) => LevelIndexEnemy.fromJson(
          jsonDecode(jsonEncode(enemy.toJson())) as Map<String, Object?>,
        );

    final enemy = copy(
      const LevelIndexEnemy(
        enemyId: 'enemy_1007_slime',
        changesStats: true,
        notCounted: true,
        stats: LevelEnemyStats(hp: 999, res: 12.5),
      ),
    );
    expect(enemy.changesStats, isTrue);
    expect(enemy.notCounted, isTrue);
    expect(enemy.stats!.toJson(), {'hp': 999, 'res': 12.5});
    expect(enemy.stats!.atk, isNull);

    // Neither is written without a value: today's pack stays as it is.
    const plain = LevelIndexEnemy(enemyId: 'enemy_1007_slime');
    expect(plain.toJson().keys, isNot(contains('uncounted')));
    expect(plain.toJson().keys, isNot(contains('values')));
    expect(copy(plain).notCounted, isFalse);
    expect(copy(plain).stats, isNull);
  });

  group('the spec', () {
    test('is an enabled pack that reads level files and no table', () {
      expect(levelIndexPack.id, 'level_index');
      expect(levelIndexPack.enabled, isTrue);
      expect(levelIndexPack.needsLevels, isTrue);
      expect(levelIndexPack.tables, isEmpty);
      expect(levelIndexPack.sourceRegions(_kr), isEmpty);
      expect(levelIndexPack.formatVersion, 1);
      expect(levelIndexPack.buildRevision, 5);
    });

    test('puts every level in the shard of its folder group', () {
      final shards = _normalize();

      expect(
        {
          for (final MapEntry(:key, :value) in shards.entries)
            key: value.levels.keys.toList(),
        },
        {
          'activities': [_training, _act38],
          'obt_main': [_main0301, _main1504, _main1716],
          'obt_roguelike': [_rogue, _packs],
          'obt_sandbox': [_empty, _caves, _cave],
        },
      );
      for (final name in shards.keys) {
        expect(isValidPackShard(name), isTrue, reason: name);
      }
      for (final shard in shards.values) {
        for (final MapEntry(:key, :value) in shard.levels.entries) {
          expect(value.levelId, key);
        }
      }
    });

    test('leaves out the files of the levels folder that are no levels', () {
      final levels = _levels();
      expect(
        levels.levelIds(),
        containsAll(['enemydata/enemy_database', 'levels_meta']),
      );

      final index = _index();

      expect(index.level('enemydata/enemy_database'), isNull);
      expect(index.level('levels_meta'), isNull);
      expect(index.levels, hasLength(10));
    });

    test('lower-cases the ids a directory gives in another case', () {
      final shards = _normalize(
        FakeLevelDirectory({
          'Obt/Main/level_main_03-01': _levels().read(_main0301)!,
          'enemydata/enemy_database': const {},
        }),
      );

      expect(shards.keys, ['obt_main']);
      expect(shards['obt_main']!.levels.keys, [_main0301]);
    });

    test('fails without level files rather than publish an empty index', () {
      expect(
        () => levelIndexPack.normalize(
          const PackInput(
            region: _kr,
            version: DataVersion(versionControl: '53.2.0'),
            tables: {},
          ),
        ),
        throwsStateError,
      );
      expect(
        () => _normalize(const FakeLevelDirectory({})),
        throwsStateError,
      );
      expect(
        () => _normalize(
          const FakeLevelDirectory({
            'levels_meta': {'type': 'e8919e'},
            'enemydata/enemy_database': {},
          }),
        ),
        throwsStateError,
      );
    });

    test('fails without the enemy table rather than count every enemy', () {
      expect(
        () => _normalize(
          FakeLevelDirectory({_main0301: _levels().read(_main0301)!}),
        ),
        throwsStateError,
      );
    });

    test('keeps the numbers of the levels of Integrated Strategies', () {
      final shards = _normalize();

      final level = shards['obt_roguelike']!.levels[_packs]!;
      expect(
        {
          for (final enemy in level.enemies)
            if (enemy.changesStats) enemy.enemyId: enemy.stats?.toJson(),
        },
        {
          'enemy_1144_merlgd_2': {'hp': 60000, 'atk': 1400, 'def': 500},
          // What it does not define is the enemy table's.
          'enemy_1146_defspd_2': {'hp': 8000, 'def': 80},
        },
      );
      expect(level.enemy('enemy_1145_atkspd_2')!.stats, isNull);

      // The Knuckler is there twice, with 4000 and with 3500 HP.
      final knuckler =
          shards['obt_roguelike']!.levels[_rogue]!.enemy('enemy_1056_ganwar')!;
      expect(knuckler.changesStats, isTrue);
      expect(knuckler.stats, isNull);
      expect(knuckler.toJson().containsKey('values'), isFalse);

      // Elsewhere the flag alone says it.
      final others = [
        for (final MapEntry(key: name, value: shard) in shards.entries)
          if (name != 'obt_roguelike')
            for (final level in shard.levels.values) ...level.enemies,
      ];
      expect(others.any((enemy) => enemy.changesStats), isTrue);
      expect(others.where((enemy) => enemy.stats != null), isEmpty);
    });

    test('marks the enemies that do not count, the level before the table', () {
      Map<String, Object?> row(Object? notCounted) => {
            'level': 0,
            'enemyData': {'notCountInTotal': notCounted},
          };
      const yes = {'m_defined': true, 'm_value': true};
      const no = {'m_defined': true, 'm_value': false};
      Map<String, Object?> says(Object? value) => {'notCountInTotal': value};
      final shards = _normalize(
        FakeLevelDirectory({
          'enemydata/enemy_database': {
            'enemy_plain': [row(null)],
            'enemy_out': [row(yes)],
            // Two enemies of the real table: true, and not defined.
            'enemy_odd': [
              row(const {'m_defined': false, 'm_value': true}),
            ],
          },
          'obt/main/level_x': {
            'waves': const <Object?>[],
            'enemyDbRefs': [
              _ref('enemy_plain'),
              _ref('enemy_out', overwrittenData: says(null)),
              _ref('enemy_odd'),
            ],
          },
          'obt/main/level_y': {
            'waves': const <Object?>[],
            'enemyDbRefs': [
              _ref('enemy_plain', overwrittenData: says(yes)),
              _ref('enemy_out', overwrittenData: says(no)),
              {
                ..._ref('enemy_own', overwrittenData: says(yes)),
                'useDb': false,
              },
            ],
          },
        }),
      );

      Set<String> uncounted(String levelId) => {
            for (final enemy in shards['obt_main']!.levels[levelId]!.enemies)
              if (LevelIndexEnemy.fromJson(enemy.toJson()).notCounted)
                enemy.enemyId,
          };
      expect(uncounted('obt/main/level_x'), {'enemy_out'});
      expect(uncounted('obt/main/level_y'), {'enemy_plain', 'enemy_own'});

      // A real one: the level says it, the enemy table does not.
      expect(_entry(_packs).enemy('enemy_2085_skzjxd')!.notCounted, isTrue);
      expect(_entry(_packs).enemy('enemy_1513_dekght')!.notCounted, isFalse);
    });

    test('writes only what differs from the defaults and reads it back', () {
      final shards = _normalize();

      final plain = shards['obt_main']!.levels[_main0301]!.toJson();
      expect((plain['enemies']! as List).first, {
        'id': 'enemy_1007_slime_3',
        'count': 12,
      });
      expect(plain.containsKey('groups'), isFalse);
      expect(plain.containsKey('unnamed'), isFalse);
      expect(plain.containsKey('replace'), isFalse);
      expect(shards['obt_main']!.levels[_main1504]!.toJson()['replace'], {
        'SIX_STAR': {'enemy_10074_mpcata': 'enemy_10074_mpcata_2'},
      });
      expect(shards['obt_sandbox']!.levels[_empty]!.toJson(), isEmpty);
      expect(
        const LevelIndexEntry(
          levelId: 'obt/main/level_x',
          unnamedSpawns: {'enemy_b': 3},
        ).toJson(),
        {
          'unnamed': {'enemy_b': 3},
        },
      );

      for (final shard in shards.values) {
        final encoded = jsonEncode(levelIndexPack.encode(shard));
        final decoded = levelIndexPack.decode(
          jsonDecode(encoded) as Map<String, Object?>,
        );
        expect(jsonEncode(levelIndexPack.encode(decoded)), encoded);
        expect(decoded.levels.keys, shard.levels.keys);
        for (final MapEntry(:key, :value) in decoded.levels.entries) {
          expect(value.levelId, key);
        }
      }
    });

    test('gives the same bytes for the same level files', () {
      String encode() => jsonEncode({
            for (final MapEntry(:key, :value) in _normalize().entries)
              key: levelIndexPack.encode(value),
          });

      expect(encode(), encode());
    });

    test('decodes a shard with fields it does not know', () {
      final shard = levelIndexPack.decode({
        'levels': {
          'obt/main/level_x': {
            'enemies': [
              {'id': 'enemy_a', 'count': 2, 'later': true},
              'junk',
            ],
            'groups': {
              'g': ['ALL'],
            },
            'unnamed': {'enemy_b': 3, 'enemy_c': 'junk'},
            'replace': {
              'FOUR_STAR': {'enemy_a': 'enemy_b', 'enemy_c': 3},
              'junk': 1,
            },
            'later': 1,
          },
          'junk': 3,
        },
        'later': {},
      });

      final level = shard.levels['obt/main/level_x']!;
      expect(shard.levels, hasLength(1));
      expect(level.enemies.single.enemyId, 'enemy_a');
      expect(level.enemies.single.fixedCount, 2);
      expect(level.hiddenGroups, {
        'g': ['ALL'],
      });
      expect(level.unnamedSpawns, {'enemy_b': 3, 'enemy_c': 0});
      expect(level.replacements, {
        'FOUR_STAR': {'enemy_a': 'enemy_b'},
      });
      expect(levelIndexPack.decode(const {}).levels, isEmpty);
    });
  });

  group('a level', () {
    test('lists its enemies with what the waves always spawn', () {
      final level = _entry(_main0301);

      expect(
        {for (final enemy in level.enemies) enemy.enemyId: enemy.fixedCount},
        {
          'enemy_1007_slime_3': 12,
          'enemy_1000_gopro_2': 9,
          'enemy_1000_gopro_3': 9,
          'enemy_1011_wizard': 9,
          'enemy_1003_ncbow_2': 10,
          'enemy_1033_handax': 2,
          'enemy_1009_lurker': 13,
          'enemy_1007_slime_2': 9,
          'enemy_1003_ncbow': 2,
          'enemy_1005_yokai_2': 8,
        },
      );
      // In the level's order, not sorted.
      expect(level.enemies.first.enemyId, 'enemy_1007_slime_3');
      expect(level.fixedSpawns, 83);
      expect(level.hasOptionalSpawns, isFalse);
      expect(level.hiddenGroups, isEmpty);
      expect(level.spawnsOn('NORMAL'), 83);
      expect(level.spawnsOn('FOUR_STAR'), 83);
      for (final enemy in level.enemies) {
        expect(enemy.level, 0);
        expect(enemy.overridden, isFalse);
        expect(enemy.ownData, isFalse);
        expect(enemy.isOnlyNamed, isFalse);
      }
      expect(level.enemy('enemy_1009_lurker')!.fixedCount, 13);
      expect(level.enemy('enemy_1007_slime'), isNull);
    });

    test('keeps the spawns of a hidden group apart, with where it is on', () {
      final level = _entry(_main1716);

      expect(level.fixedSpawns, 58);
      expect(level.enemy('enemy_10205_mufly_2')!.fixedCount, 12);
      expect(level.enemy('enemy_10205_mufly_2')!.hiddenCounts, {'group1': 4});
      expect(level.enemy('enemy_10209_mubag_2')!.hiddenCounts, {'group2': 2});
      // group1 is enabled on NORMAL and disabled on SIX_STAR; the second
      // blackboard entry of a rule (`rune_alias`) names no group.
      expect(level.hiddenGroups, {
        'group1': ['NORMAL'],
        'group2': ['SIX_STAR'],
      });
      expect(level.hiddenGroupsOn('NORMAL'), {'group1'});
      expect(level.hiddenGroupsOn('SIX_STAR'), {'group2'});
      expect(level.hiddenGroupsOn('FOUR_STAR'), isEmpty);
      expect(level.spawnsOn('NORMAL'), 62);
      expect(level.spawnsOn('SIX_STAR'), 60);
      expect(level.spawnsOn('FOUR_STAR'), 58);
      expect(level.hasOptionalSpawns, isTrue);
    });

    test('says which enemy a rule puts in the place of another', () {
      final level = _entry(_main1504);

      expect(
        level.replacementsOn('SIX_STAR'),
        {'enemy_10074_mpcata': 'enemy_10074_mpcata_2'},
      );
      expect(level.replacementsOn('NORMAL'), isEmpty);
      expect(level.replacementsOn('FOUR_STAR'), isEmpty);
      // The counts stay those of the file.
      expect(level.enemy('enemy_10074_mpcata')!.fixedCount, 15);
      expect(level.enemy('enemy_10074_mpcata_2')!.isOnlyNamed, isTrue);
      expect(level.spawnsOn('SIX_STAR'), level.spawnsOn('NORMAL'));
      expect(_entry(_main1716).replacements, isEmpty);
    });

    test('tells a normal mode group from a challenge mode one', () {
      final level = _entry(_act38);

      expect(level.hiddenGroups, {
        'fstar': ['FOUR_STAR'],
        'normal': ['NORMAL'],
      });
      expect(level.fixedSpawns, 24);
      expect(level.spawnsOn('NORMAL'), 25);
      expect(level.spawnsOn('FOUR_STAR'), 25);
      final normal = level.enemy('enemy_10041_cnvfire')!;
      final challenge = level.enemy('enemy_10041_cnvfire_1')!;
      expect(normal.countWith(level.hiddenGroupsOn('NORMAL')), 1);
      expect(normal.countWith(level.hiddenGroupsOn('FOUR_STAR')), 0);
      expect(challenge.countWith(level.hiddenGroupsOn('FOUR_STAR')), 1);
      // The challenge mode one is defined by the level itself.
      expect(normal.ownData, isFalse);
      expect(challenge.ownData, isTrue);
      expect(challenge.overridden, isTrue);
      expect(challenge.changesStats, isTrue);
      expect(normal.changesStats, isFalse);
      // Each also comes out of a branch.
      expect(normal.branchCount, 1);
      expect(level.enemy('enemy_10040_cnvbln')!.branchCount, 2);
      expect(level.enemy('enemy_10040_cnvbln')!.fixedCount, 0);
      expect(level.enemy('enemy_10040_cnvbln')!.isOnlyNamed, isFalse);
    });

    test('counts random draws apart and an aliased enemy once', () {
      final level = _entry(_rogue);

      // `enemy_1056_ganwar` and `enemy_1056_ganwar#1`, one spawn each.
      expect(
        [for (final enemy in level.enemies) enemy.enemyId],
        [
          'enemy_1056_ganwar',
          'enemy_2010_csdcr',
          'enemy_1095_ccripr',
          'enemy_1118_lidbox',
          'enemy_1056_ganwar_2',
          'enemy_1055_ganman',
          'enemy_2001_duckmi',
          'enemy_2002_bearmi',
          'enemy_1080_sotidp_2',
        ],
      );
      final knuckler = level.enemy('enemy_1056_ganwar')!;
      expect(knuckler.fixedCount, 2);
      // The alias changes the enemy and defines it whole; the plain ref
      // reads the enemy table, so the id is in it.
      expect(knuckler.overridden, isTrue);
      expect(knuckler.ownData, isFalse);

      expect(level.enemy('enemy_2010_csdcr')!.randomCount, 2);
      expect(level.enemy('enemy_2010_csdcr')!.fixedCount, 0);
      expect(level.enemy('enemy_1056_ganwar_2')!.fixedCount, 1);
      expect(level.enemy('enemy_1056_ganwar_2')!.randomCount, 1);
      expect(level.enemy('enemy_1055_ganman')!.fixedCount, 17);
      expect(level.enemy('enemy_1055_ganman')!.overridden, isFalse);
      expect(level.fixedSpawns, 20);

      // No rule of the level turns `extra` on: it stays optional.
      expect(level.enemy('enemy_1080_sotidp_2')!.hiddenCounts, {'extra': 1});
      expect(level.hiddenGroups, isEmpty);
      expect(level.spawnsOn('NORMAL'), 20);
      expect(level.spawnsOn('FOUR_STAR'), 20);
    });

    test('counts a pack a random draw brings along as random', () {
      // One draw (`g1`) picks the pack `a` or the pack `b`: an elite knight
      // with a plain one behind it, or the other way round. Either way one
      // of each comes, never the two of each the file lists.
      final level = _entry(_packs);

      final knight = level.enemy('enemy_1513_dekght')!;
      final elite = level.enemy('enemy_1513_dekght_2')!;
      expect(knight.fixedCount, 0);
      expect(knight.randomCount, 2);
      expect(elite.fixedCount, 0);
      expect(elite.randomCount, 2);
      expect(level.enemy('enemy_1144_merlgd_2')!.fixedCount, 2);
      expect(level.fixedSpawns, 4);
      expect(level.spawnsOn('NORMAL'), 4);
      // The level uses the second reinforcement of one enemy.
      expect(level.enemy('enemy_2085_skzjxd')!.level, 2);
      expect(level.enemy('enemy_2085_skzjxd')!.overridden, isTrue);
      expect(level.enemy('enemy_2119_dyshhj_2')!.hiddenCounts, {'copper_b': 1});
      expect(level.enemy('enemy_2101_dyspll')!.isOnlyNamed, isTrue);
    });

    test('reads a level written without the optional keys', () {
      // This file has no `hiddenGroup` keys, undefined fields without a
      // value, and `isValid: false` on every action, which the game ignores:
      // every level of its event is written so.
      final level = _entry(_training);

      final enemy = level.enemies.single;
      expect(enemy.enemyId, 'enemy_1016_diaman');
      expect(enemy.level, 1);
      expect(enemy.overridden, isTrue);
      expect(enemy.fixedCount, 6);
      expect(enemy.hasOptional, isFalse);
    });

    test('counts the spawns of branches apart', () {
      final cave = _entry(_cave);

      expect(cave.fixedSpawns, 0);
      expect(cave.hasOptionalSpawns, isTrue);
      expect(cave.enemy('enemy_7064_xbostrch')!.branchCount, 1);
      expect(cave.enemy('enemy_7064_xbostrch')!.isOnlyNamed, isFalse);
      // Named by the level, spawned by nothing in it.
      expect(cave.enemy('enemy_7063_xbchpy')!.isOnlyNamed, isTrue);

      final caves = _entry(_caves);
      expect(caves.fixedSpawns, 1);
      expect(caves.enemy('enemy_1304_mhwolf')!.branchCount, 4);
      expect(caves.enemy('enemy_2003_rockman')!.fixedCount, 1);
    });

    test('is overridden only by data that defines something', () {
      final caves = _entry(_caves);

      // An `overwrittenData` whose every field is undefined.
      expect(caves.enemy('enemy_7064_xbostrch')!.overridden, isFalse);
      // One defined field (`viewRadius`).
      expect(caves.enemy('enemy_2003_rockman')!.overridden, isTrue);
      expect(caves.enemy('enemy_2003_rockman')!.changesStats, isFalse);
      expect(caves.enemy('enemy_7063_xbchpy')!.overridden, isFalse);
    });

    test('without enemies is listed, empty', () {
      final level = _entry(_empty);

      expect(level.enemies, isEmpty);
      expect(level.fixedSpawns, 0);
      expect(level.hasOptionalSpawns, isFalse);
    });

    test('keeps the spawns of enemies it does not name out of its counts', () {
      // What `level_main_11-18` and some hundred others do: a branch spawns
      // an enemy that is not among the level's refs.
      final level = indexLevel(
        'obt/main/level_x',
        _level(
          refs: [_ref('enemy_a')],
          actions: [
            _spawn('enemy_a', 2),
            _spawn('enemy_d', 5),
            _spawn('', 1),
            {'actionType': 'STORY', 'key': 'enemy_a', 'count': 9},
          ],
          branches: {
            'route1': {
              'phases': [
                {
                  'actions': [_spawn('enemy_c', 3), _spawn('enemy_b#1', 1)],
                },
                {
                  'actions': [_spawn('enemy_c', 1), _spawn('enemy_a', 4)],
                },
              ],
            },
          },
        ),
      );

      expect([for (final enemy in level.enemies) enemy.enemyId], ['enemy_a']);
      expect(level.fixedSpawns, 2);
      expect(level.enemy('enemy_a')!.branchCount, 4);
      expect(level.enemy('enemy_c'), isNull);
      // By id, sorted; an alias is its enemy; no key spawns nothing.
      expect(level.unnamedSpawns, {'enemy_b': 1, 'enemy_c': 4, 'enemy_d': 5});
      expect(level.unnamedSpawns.keys, ['enemy_b', 'enemy_c', 'enemy_d']);
      expect(level.spawnsOn('NORMAL'), 2);
    });

    test('defines an enemy whole only when every ref of it does', () {
      Map<String, Object?> ref(String id, {required bool useDb}) =>
          {'useDb': useDb, 'id': id, 'level': 0, 'overwrittenData': null};
      final level = indexLevel(
        'obt/main/level_x',
        _level(
          refs: [
            ref('enemy_a', useDb: false),
            ref('enemy_a#1', useDb: false),
            ref('enemy_b', useDb: false),
            ref('enemy_b#1', useDb: true),
            ref('enemy_c', useDb: true),
            ref('enemy_c#1', useDb: false),
            ref('enemy_d', useDb: false),
          ],
        ),
      );

      expect(
        {for (final enemy in level.enemies) enemy.enemyId: enemy.ownData},
        {'enemy_a': true, 'enemy_b': false, 'enemy_c': false, 'enemy_d': true},
      );
    });

    test('counts a random spawn of a hidden group as random', () {
      final level = indexLevel(
        'obt/main/level_x',
        _level(
          refs: [_ref('enemy_a')],
          actions: [
            _spawn('enemy_a', 2, hiddenGroup: 'raid', randomGroup: 'g1'),
            _spawn('enemy_a', 3, hiddenGroup: 'raid'),
            _spawn('enemy_a', 4, hiddenGroup: ''),
            // In a pack, with and without the group that draws it, and in
            // a pack nothing in the level draws.
            _spawn('enemy_a', 5, randomGroup: 'g2', randomPack: 'p1'),
            _spawn('enemy_a', 6, randomPack: 'p1'),
            _spawn('enemy_a', 7, hiddenGroup: 'raid', randomPack: 'p2'),
            _spawn('enemy_a', 8, randomGroup: '', randomPack: ''),
          ],
          runes: [_groupRune('level_hidden_group_enable', 'ALL', 'raid')],
        ),
      );

      final enemy = level.enemies.single;
      expect(enemy.randomCount, 2 + 5 + 6 + 7);
      expect(enemy.hiddenCounts, {'raid': 3});
      // An empty group or pack name is none.
      expect(enemy.fixedCount, 4 + 8);
      expect(level.spawnsOn('NORMAL'), 15);
      expect(level.spawnsOn('FOUR_STAR'), 15);
    });

    group('has a hidden group on', () {
      const enable = 'level_hidden_group_enable';
      const disable = 'level_hidden_group_disable';

      LevelIndexEntry withRules(List<Map<String, Object?>> runes) => indexLevel(
            'obt/main/level_x',
            _level(
              refs: [_ref('enemy_a')],
              actions: [
                _spawn('enemy_a', 1, hiddenGroup: 'g'),
                _spawn('enemy_a', 2, hiddenGroup: 'h'),
              ],
              runes: runes,
            ),
          );

      test('where the last rule for a difficulty enables it', () {
        final level = withRules([
          _groupRune(enable, 'NORMAL', 'g'),
          _groupRune(enable, 'FOUR_STAR', 'g'),
          _groupRune(disable, 'FOUR_STAR', 'g'),
          _groupRune(disable, 'SIX_STAR', 'h'),
          _groupRune(enable, 'SIX_STAR', 'h'),
          // A rule for a group no spawn is in, and a rule of another kind.
          _groupRune(enable, 'ALL', 'other'),
          {'difficultyMask': 'ALL', 'key': 'ebuff_attribute'},
        ]);

        expect(level.hiddenGroups, {
          'g': ['NORMAL'],
          'h': ['SIX_STAR'],
        });
        expect(level.spawnsOn('NORMAL'), 1);
        expect(level.spawnsOn('FOUR_STAR'), 0);
        expect(level.spawnsOn('SIX_STAR'), 2);
      });

      test('everywhere but where a later rule disables it', () {
        final level = withRules([
          _groupRune(enable, 'ALL', 'g'),
          _groupRune(disable, 'FOUR_STAR', 'g'),
          // The other way round, the rule for every difficulty holds.
          _groupRune(disable, 'FOUR_STAR', 'h'),
          _groupRune(enable, 'ALL', 'h'),
        ]);

        expect(level.hiddenGroups, {
          'g': ['EASY', 'NORMAL', 'SIX_STAR'],
          'h': ['ALL'],
        });
        expect(level.hiddenGroupsOn('FOUR_STAR'), {'h'});
        expect(level.hiddenGroupsOn('EASY'), {'g', 'h'});
      });

      test('nowhere when nothing enables it', () {
        expect(
          withRules([
            _groupRune(enable, 'ALL', 'g'),
            _groupRune(disable, 'ALL', 'g'),
            _groupRune(disable, 'NORMAL', 'h'),
          ]).hiddenGroups,
          isEmpty,
        );
        expect(
          withRules([
            _groupRune(enable, 'NONE', 'g'),
            _groupRune(enable, null, 'h'),
          ]).hiddenGroups,
          isEmpty,
        );
      });

      test('on each difficulty of a mask that names several', () {
        final level = withRules([
          _groupRune(enable, 'NORMAL, FOUR_STAR', 'g'),
          _groupRune(enable, 'NORMAL', 'h'),
          _groupRune(enable, 'FOUR_STAR|EASY', 'h'),
          _groupRune(enable, 'SIX_STAR', 'h'),
        ]);

        expect(level.hiddenGroups, {
          'g': ['FOUR_STAR', 'NORMAL'],
          // Each of the four by name is every one of them.
          'h': ['ALL'],
        });
      });

      test('on the difficulties whose flags a number sums', () {
        // `level_act1multi_football_hard-01` has 7.
        final level = withRules([
          _groupRune(enable, 7, 'g'),
          _groupRune(enable, 15, 'h'),
          _groupRune(disable, 8, 'h'),
        ]);

        expect(level.hiddenGroups, {
          'g': ['EASY', 'FOUR_STAR', 'NORMAL'],
          'h': ['EASY', 'FOUR_STAR', 'NORMAL'],
        });
      });

      test('for every group a rule names', () {
        final level = withRules([
          _groupRune(enable, 'FOUR_STAR', 'g|h'),
        ]);

        expect(level.hiddenGroups, {
          'g': ['FOUR_STAR'],
          'h': ['FOUR_STAR'],
        });
      });
    });

    group('replaces an enemy', () {
      Map<String, Object?> rune(Object? mask, Object? from, Object? to) => {
            'difficultyMask': mask,
            'key': 'level_enemy_replace',
            'blackboard': [
              {'key': 'key', 'value': 0.0, 'valueStr': from},
              {'key': 'value', 'value': 0.0, 'valueStr': to},
            ],
          };
      LevelIndexEntry withRules(List<Map<String, Object?>> runes) => indexLevel(
            'obt/main/level_x',
            _level(
              refs: [_ref('enemy_a'), _ref('enemy_a#1'), _ref('enemy_b')],
              actions: [
                _spawn('enemy_a', 1),
                _spawn('enemy_a#1', 1),
                _spawn('enemy_c', 1),
              ],
              runes: runes,
            ),
          );

      test('on the difficulties of the rule', () {
        // `level_act1multi_football_hard-01` has 7.
        final level = withRules([
          rune(7, 'enemy_a', 'enemy_b'),
          rune('SIX_STAR', 'enemy_c', 'enemy_b#1'),
        ]);

        for (final difficulty in ['EASY', 'FOUR_STAR', 'NORMAL']) {
          expect(level.replacementsOn(difficulty), {'enemy_a': 'enemy_b'});
        }
        // The one that comes in goes by its plain id.
        expect(level.replacementsOn('SIX_STAR'), {'enemy_c': 'enemy_b'});
      });

      test('on every one alike under one key', () {
        for (final runes in [
          [rune('ALL', 'enemy_a', 'enemy_b')],
          [
            rune('SIX_STAR', 'enemy_a', 'enemy_b'),
            rune(7, 'enemy_a', 'enemy_b'),
          ],
        ]) {
          final level = withRules(runes);
          expect(level.replacements, {
            'ALL': {'enemy_a': 'enemy_b'},
          });
          expect(level.replacementsOn('EASY'), {'enemy_a': 'enemy_b'});
        }
      });

      test('as the last rule for a difficulty says', () {
        final level = withRules([
          rune('ALL', 'enemy_a', 'enemy_b'),
          rune('FOUR_STAR', 'enemy_a', 'enemy_c'),
        ]);

        expect(level.replacementsOn('NORMAL'), {'enemy_a': 'enemy_b'});
        expect(level.replacementsOn('FOUR_STAR'), {'enemy_a': 'enemy_c'});
      });

      test('under the alias the rule names', () {
        // `level_rogue1_1-5` replaces one of two.
        expect(
          withRules([rune('FOUR_STAR', 'enemy_a#1', 'enemy_b')])
              .replacementsOn('FOUR_STAR'),
          {'enemy_a#1': 'enemy_b'},
        );
      });

      test('only where the level has it and the rule names both', () {
        expect(
          withRules([
            // `level_act2multi_raft_ex_basic` repeats the rules of others.
            rune('FOUR_STAR', 'enemy_x', 'enemy_b'),
            rune('FOUR_STAR', 'enemy_a', null),
            rune('FOUR_STAR', '', 'enemy_b'),
            rune('NONE', 'enemy_a', 'enemy_b'),
            {'difficultyMask': 'ALL', 'key': 'level_enemy_replace'},
          ]).replacements,
          isEmpty,
        );
      });
    });

    test('takes skills, talents or skill points as an override', () {
      bool overridden(Map<String, Object?> data) => indexLevel(
            'obt/main/level_x',
            _level(refs: [_ref('enemy_a', overwrittenData: data)]),
          ).enemies.single.overridden;

      const untouched = {
        'name': {'m_defined': false, 'm_value': null},
        'attributes': {
          'maxHp': {'m_defined': false, 'm_value': 0},
        },
        'talentBlackboard': null,
        'skills': null,
        'spData': null,
      };
      expect(overridden(untouched), isFalse);
      expect(
        overridden({
          ...untouched,
          'attributes': {
            'maxHp': {'m_defined': true, 'm_value': 9000},
          },
        }),
        isTrue,
      );
      expect(
        overridden({
          ...untouched,
          'talentBlackboard': [
            {'key': 'atk', 'value': 1.5, 'valueStr': null},
          ],
        }),
        isTrue,
      );
      expect(
        overridden({
          ...untouched,
          'skills': [
            {'prefabKey': 'Stun'},
          ],
        }),
        isTrue,
      );
      expect(
        overridden({
          ...untouched,
          'spData': {'spType': 'INCREASE_WITH_TIME', 'maxSp': 10, 'initSp': 0},
        }),
        isTrue,
      );
    });

    test('says whether an override changes HP, ATK, DEF or RES', () {
      LevelIndexEnemy enemy(List<Map<String, Object?>> refs) {
        final enemy = indexLevel('obt/main/level_x', _level(refs: refs))
            .enemies
            .singleWhere((enemy) => enemy.enemyId == 'enemy_a');
        // And the pack keeps it.
        return LevelIndexEnemy.fromJson(enemy.toJson());
      }

      Map<String, Object?> attribute(String name, {bool defined = true}) => {
            'attributes': {
              name: {'m_defined': defined, 'm_value': 1},
            },
          };
      for (final stat in ['maxHp', 'atk', 'def', 'magicResistance']) {
        final data = attribute(stat);
        expect(
          enemy([_ref('enemy_a', overwrittenData: data)]).changesStats,
          isTrue,
          reason: stat,
        );
        expect(
          enemy([
            _ref('enemy_a', overwrittenData: attribute(stat, defined: false)),
          ]).changesStats,
          isFalse,
          reason: stat,
        );
      }
      final speed = enemy([
        _ref('enemy_a', overwrittenData: attribute('moveSpeed')),
      ]);
      expect(speed.overridden, isTrue);
      expect(speed.changesStats, isFalse);
      // A second enemy under an alias, and one the level defines whole.
      expect(
        enemy([
          _ref('enemy_a'),
          _ref('enemy_a#1', overwrittenData: attribute('atk')),
        ]).changesStats,
        isTrue,
      );
      expect(
        enemy([
          {..._ref('enemy_a'), 'useDb': false},
        ]).changesStats,
        isTrue,
      );
    });

    test('says which enemies a rule changes outside emergencies', () {
      Map<String, Object?> rune(
        String key,
        Object? mask,
        Map<String, Object> values,
      ) =>
          {
            'difficultyMask': mask,
            'key': key,
            'blackboard': [
              for (final MapEntry(:key, :value) in values.entries)
                {
                  'key': key,
                  'value': value is num ? value : 0.0,
                  'valueStr': value is String ? value : null,
                },
            ],
          };
      List<String> changed(
        List<Map<String, Object?>> runes, {
        bool withStats = true,
      }) {
        final level = indexLevel(
          'obt/roguelike/x',
          _level(refs: [_ref('enemy_a'), _ref('enemy_b')], runes: runes),
          withStats: withStats,
        );
        expect(
          LevelIndexEntry.fromJson('obt/roguelike/x', level.toJson())
              .enemies
              .map((enemy) => enemy.changedByRules),
          level.enemies.map((enemy) => enemy.changedByRules),
        );
        return [
          for (final enemy in level.enemies)
            if (enemy.changedByRules) enemy.enemyId,
        ];
      }

      const mul = 'enemy_attribute_mul';
      // `level_rogue4_b-7` and `level_rogue5_b-10-b`.
      final all = rune(mul, 'ALL', {'atk': 1.3, 'max_hp': 1.3});
      expect(changed([all]), ['enemy_a', 'enemy_b']);
      expect(changed([all], withStats: false), isEmpty);
      expect(
        changed([
          rune(mul, 'ALL', {'max_hp': 1.5, 'enemy': 'enemy_c|enemy_b'}),
        ]),
        ['enemy_b'],
      );
      expect(
        changed([
          rune('enemy_attribute_add', 'NORMAL', {
            'def': 400,
            'enemy_exclude': 'enemy_b',
          }),
        ]),
        ['enemy_a'],
      );
      for (final other in [
        rune(mul, 'FOUR_STAR', {'max_hp': 1.5}),
        rune(mul, 'ALL', {'max_hp': 1.0, 'move_speed': 1.5}),
        rune('char_attribute_mul', 'ALL', {'max_hp': 1.5}),
      ]) {
        expect(changed([other]), isEmpty);
      }
    });

    test('keeps the numbers an enemy has under every name', () {
      Map<String, Object?>? stats(List<Map<String, Object?>> refs) =>
          indexLevel('obt/roguelike/x', _level(refs: refs), withStats: true)
              .enemies
              .single
              .stats
              ?.toJson();
      Map<String, Object?> data(Map<String, num> values,
              {bool defined = true}) =>
          {
            'attributes': {
              for (final MapEntry(:key, :value) in values.entries)
                key: {'m_defined': defined, 'm_value': value},
            },
          };
      final own = data({'maxHp': 100, 'magicResistance': 12.5, 'moveSpeed': 2});

      expect(stats([_ref('enemy_a', overwrittenData: own)]), {
        'hp': 100,
        'res': 12.5,
      });
      expect(
        stats([
          _ref('enemy_a', overwrittenData: data({'maxHp': 0}, defined: false))
        ]),
        isNull,
      );
      // One the level defines whole has no table to fall back to.
      expect(
        stats([
          {
            ..._ref('enemy_a',
                overwrittenData: data({'def': 0}, defined: false)),
            'useDb': false,
          },
        ]),
        {'def': 0},
      );
      expect(
        stats([
          _ref('enemy_a', overwrittenData: own),
          _ref('enemy_a#1', overwrittenData: own),
        ]),
        {'hp': 100, 'res': 12.5},
      );
      expect(
        stats([_ref('enemy_a', overwrittenData: own), _ref('enemy_a#1')]),
        isNull,
      );
    });

    test('is not made of a file without waves or enemy refs', () {
      expect(RawIndexLevel.tryParse(const {'type': 'e8919e'}), isNull);
      expect(RawIndexLevel.tryParse(const {'waves': []}), isNull);
      expect(RawIndexLevel.tryParse(const {'enemyDbRefs': []}), isNull);
      // Upstream writes an empty array as `{}` here and there.
      final empty = RawIndexLevel.tryParse(
        const {'waves': {}, 'enemyDbRefs': {}, 'branches': [], 'runes': {}},
      )!;
      expect(empty.enemyRefs, isEmpty);
      expect(empty.spawns, isEmpty);
      expect(empty.groupRules, isEmpty);
    });
  });

  group('shard names', () {
    test('are one per folder under obt and one per other top folder', () {
      expect(levelIndexShardOf('Obt/Main/level_main_01-07'), 'obt_main');
      expect(levelIndexShardOf('obt/hard/level_hard_05-01'), 'obt_hard');
      expect(
        levelIndexShardOf('obt/roguelike/ro4/levelreplacers/level_x'),
        'obt_roguelike',
      );
      expect(
        levelIndexShardOf('obt/crisis/v2/level_crisis_v2_01-01'),
        'obt_crisis',
      );
      expect(
        levelIndexShardOf('Activities/ACT12side/level_act12side_01'),
        'activities',
      );
      expect(
        levelIndexShardOf('activities/act2multi/raftlevels/hard/level_x'),
        'activities',
      );
      expect(levelIndexShardOf('obt/level_x'), 'obt');
      expect(levelIndexShardOf('level_x'), levelIndexRootShard);
      expect(levelIndexShardOf('obt/new-mode/level_x'), 'obt_new_mode');
      expect(
        levelIndexKey('Obt/Main/level_main_01-07'),
        'obt/main/level_main_01-07',
      );
    });
  });

  group('the whole index', () {
    test('finds a level by its id in any casing', () {
      final index = _index();

      expect(index.level('Obt/Main/level_main_03-01')!.fixedSpawns, 83);
      expect(index.level('obt/main/level_main_99-99'), isNull);
      expect(index.levels.keys.toList(), [
        _training,
        _act38,
        _main0301,
        _main1504,
        _main1716,
        _rogue,
        _packs,
        _empty,
        _caves,
        _cave,
      ]);
    });

    test('lists the levels an enemy appears in', () {
      final index = _index();

      final ostrich = index.appearancesOf('enemy_7064_xbostrch');
      expect([for (final row in ostrich) row.level.levelId], [_caves, _cave]);
      expect([for (final row in ostrich) row.enemy.branchCount], [2, 1]);
      expect(
        index.appearancesOf('enemy_1056_ganwar').single.level.levelId,
        _rogue,
      );
      expect(index.appearancesOf('enemy_0000_nobody'), isEmpty);
      expect(index.enemyIds, contains('enemy_1009_lurker'));
      expect(index.enemyIds, isNot(contains('enemy_1007_slime')));
    });

    test('lists apart the levels that spawn an enemy without naming it', () {
      LevelIndexEntry level(String id, Map<String, int> unnamed) =>
          LevelIndexEntry(
            levelId: id,
            enemies: const [LevelIndexEnemy(enemyId: 'enemy_a', fixedCount: 1)],
            unnamedSpawns: unnamed,
          );
      final index = LevelIndex([
        LevelIndexShard(
          levels: {
            'obt/main/level_z': level('obt/main/level_z', {'enemy_b': 2}),
            'obt/main/level_y': level('obt/main/level_y', const {}),
          },
        ),
        LevelIndexShard(
          levels: {
            'activities/a/level_x': level(
              'activities/a/level_x',
              {'enemy_b': 1, 'enemy_c': 4},
            ),
          },
        ),
      ]);

      expect(
        [for (final level in index.unnamedSpawnsOf('enemy_b')) level.levelId],
        ['activities/a/level_x', 'obt/main/level_z'],
      );
      expect(index.unnamedSpawnsOf('enemy_c').single.unnamedSpawns, {
        'enemy_b': 1,
        'enemy_c': 4,
      });
      expect(index.unnamedSpawnsOf('enemy_a'), isEmpty);
      // Not an appearance, and not an enemy of the index.
      expect(index.appearancesOf('enemy_b'), isEmpty);
      expect(index.appearancesOf('enemy_a'), hasLength(3));
      expect(index.enemyIds, ['enemy_a']);
      expect(_index().unnamedSpawnsOf('enemy_1009_lurker'), isEmpty);
    });
  });

  group('LevelIndexService', () {
    late FakePackService packs;
    late LevelIndexService service;

    setUp(() {
      packs = FakePackService();
      for (final MapEntry(:key, :value) in _normalize().entries) {
        packs.put(_kr, levelIndexPack, value, shard: key);
      }
      service = LevelIndexService(packs);
    });

    test('loads only the shard of the level asked for', () async {
      final level = await service.level(_kr, 'Obt/Main/level_main_03-01');

      expect(level!.fixedSpawns, 83);
      expect(packs.loads, ['kr|level_index|obt_main']);
    });

    test('answers null for a level the index lacks', () async {
      expect(await service.level(_kr, 'obt/main/level_main_99-99'), isNull);
      // A folder group the site publishes no shard for: nothing to load.
      packs.loads.clear();
      expect(await service.level(_kr, 'obt/legion/lt01/level_x'), isNull);
      expect(packs.loads, isEmpty);
    });

    test('loads each shard once for several levels', () async {
      final found = await service.levels(_kr, [
        'Obt/Main/level_main_03-01',
        _main1716,
        _act38,
        'obt/main/level_main_99-99',
      ]);

      expect(found.keys, unorderedEquals([_main0301, _main1716, _act38]));
      expect(
        packs.loads,
        unorderedEquals([
          'kr|level_index|obt_main',
          'kr|level_index|activities',
        ]),
      );
      expect(await service.levels(_kr, const []), isEmpty);
    });

    test('puts every shard together, once per content', () async {
      final index = await service.index(_kr);

      expect(index.levels, hasLength(10));
      expect(index.appearancesOf('enemy_7064_xbostrch'), hasLength(2));
      expect(
        packs.loads,
        unorderedEquals([
          'kr|level_index|activities',
          'kr|level_index|obt_main',
          'kr|level_index|obt_roguelike',
          'kr|level_index|obt_sandbox',
        ]),
      );
      expect(await service.index(_kr), same(index));

      // The site published the main story again.
      packs.put(
        _kr,
        levelIndexPack,
        const LevelIndexShard(),
        shard: 'obt_main',
      );
      final next = await service.index(_kr);
      expect(next, isNot(same(index)));
      expect(next.levels, hasLength(7));
    });

    test('fails the way the pack does where it is not published', () async {
      await expectLater(
        service.index(RegionCode.en),
        throwsA(
          isA<PackUnavailableFailure>()
              .having(
                (e) => e.reason,
                'reason',
                PackUnavailableReason.notPublished,
              )
              .having((e) => e.packId, 'packId', 'level_index'),
        ),
      );
      await expectLater(
        service.level(RegionCode.en, _main0301),
        throwsA(isA<PackUnavailableFailure>()),
      );

      packs.fail(_kr, 'level_index', PackUnavailableReason.formatMismatch);
      await expectLater(
        service.index(_kr),
        throwsA(
          isA<PackUnavailableFailure>().having(
            (e) => e.reason,
            'reason',
            PackUnavailableReason.formatMismatch,
          ),
        ),
      );
    });

    test('reads the pack through the real pack service', () async {
      final site = FakePackSite();
      site.publish(_kr, levelIndexPack, _normalize(), versionControl: '53.2.0');
      final store = MemoryBlobStore();
      CachedPackService open() => CachedPackService(
            httpClient: site.client,
            manifest: PublishedManifestSource(
              httpClient: site.client,
              baseUri: site.base,
            ),
            store: store,
            logger: NoopAppLogger(),
          );
      final online = LevelIndexService(open());

      expect((await online.level(_kr, _rogue))!.fixedSpawns, 20);
      final index = await online.index(_kr);
      expect(index.levels, hasLength(10));
      expect(index.level(_main1716)!.spawnsOn('NORMAL'), 62);

      // Offline, same session: the manifest and the shards it remembers.
      site.client.offline = true;
      expect(await online.index(_kr), same(index));

      // Offline after a restart: one level from the stored copy of its
      // shard, but not the whole index, whose shards nobody lists.
      final restarted = LevelIndexService(open());
      expect((await restarted.level(_kr, _main0301))!.fixedSpawns, 83);
      await expectLater(
        restarted.index(_kr),
        throwsA(
          isA<PackUnavailableFailure>().having(
            (e) => e.reason,
            'reason',
            PackUnavailableReason.network,
          ),
        ),
      );
    });

    group('with a store, offline after a restart', () {
      late FakePackSite site;
      late MemoryBlobStore store;

      LevelIndexService open({bool remembering = true}) => LevelIndexService(
            CachedPackService(
              httpClient: site.client,
              manifest: PublishedManifestSource(
                httpClient: site.client,
                baseUri: site.base,
              ),
              store: store,
              logger: NoopAppLogger(),
            ),
            store: remembering ? store : null,
            logger: NoopAppLogger(),
          );

      Matcher unavailable(PackUnavailableReason reason) => throwsA(
            isA<PackUnavailableFailure>()
                .having((e) => e.reason, 'reason', reason)
                .having((e) => e.packId, 'packId', 'level_index'),
          );

      setUp(() {
        site = FakePackSite();
        site.publish(
          _kr,
          levelIndexPack,
          _normalize(),
          versionControl: '53.2.0',
        );
        store = MemoryBlobStore();
      });

      test('puts the whole index together from the stored shards', () async {
        final online = await open().index(_kr);
        site.client.offline = true;

        final index = await open().index(_kr);

        expect(index.levels.keys, online.levels.keys);
        expect(index.level(_main1716)!.spawnsOn('NORMAL'), 62);
        expect(index.appearancesOf('enemy_7064_xbostrch'), hasLength(2));
      });

      test('fails while a shard the site listed is not stored', () async {
        // One level looked up: its shard is stored, the three others are
        // not, and the manifest said there are four.
        expect((await open().level(_kr, _main0301))!.fixedSpawns, 83);
        site.client.offline = true;

        final restarted = open();
        expect((await restarted.level(_kr, _main0301))!.fixedSpawns, 83);
        await expectLater(
          restarted.index(_kr),
          unavailable(PackUnavailableReason.network),
        );
      });

      test('fails where the index was never loaded', () async {
        site.client.offline = true;

        await expectLater(
          open().index(_kr),
          unavailable(PackUnavailableReason.network),
        );
      });

      test('follows the shards the site lists now', () async {
        await open().index(_kr);
        final shards = _normalize();
        site.publish(
          _kr,
          levelIndexPack,
          {
            for (final name in ['obt_main', 'obt_roguelike'])
              name: shards[name]!,
          },
          versionControl: '53.3.0',
        );
        expect((await open().index(_kr)).levels, hasLength(5));
        site.client.offline = true;

        // Not the four shards of the first session, two of which are still stored.
        expect((await open().index(_kr)).levels, hasLength(5));
      });

      test('ignores a list that is not one of shard names', () async {
        await open().index(_kr);
        site.client.offline = true;
        const key = 'level_index/kr/shards.json';
        expect(
          jsonDecode(utf8.decode((await store.read(key))!)),
          {
            'formatVersion': 1,
            'shards': [
              'activities',
              'obt_main',
              'obt_roguelike',
              'obt_sandbox',
            ],
          },
        );

        for (final text in [
          'not json',
          '[]',
          '{"formatVersion":1,"shards":["obt_main","../x"]}',
          '{"formatVersion":1,"shards":["obt_main",""]}',
          '{"formatVersion":1,"shards":["obt_main",3]}',
          '{"formatVersion":2,"shards":["obt_main"]}',
          '{"formatVersion":1,"shards":[]}',
        ]) {
          await store.write(key, utf8.encode(text));
          await expectLater(
            open().index(_kr),
            unavailable(PackUnavailableReason.network),
            reason: text,
          );
        }
      });

      test('needs the manifest without a store for the names', () async {
        await open(remembering: false).index(_kr);
        site.client.offline = true;

        await expectLater(
          open(remembering: false).index(_kr),
          unavailable(PackUnavailableReason.network),
        );
        expect(await store.read('level_index/kr/shards.json'), isNull);
      });

      test('says not published where the site has no index', () async {
        await open().index(_kr);

        await expectLater(
          open().index(RegionCode.en),
          unavailable(PackUnavailableReason.notPublished),
        );
        expect(await store.read('level_index/en/shards.json'), isNull);
      });
    });

    test('goes on when the shard names cannot be stored', () async {
      final service = LevelIndexService(packs, store: _BrokenBlobStore());

      expect((await service.index(_kr)).levels, hasLength(10));
      expect((await service.level(_kr, _main0301))!.fixedSpawns, 83);
    });
  });
}

/// A store that holds nothing and cannot write.
class _BrokenBlobStore implements BlobStore {
  @override
  Future<Uint8List?> read(String key) async => throw StateError('no disk');

  @override
  Future<void> write(String key, List<int> bytes) async =>
      throw StateError('no disk');

  @override
  Future<void> delete(String key) async {}
}
