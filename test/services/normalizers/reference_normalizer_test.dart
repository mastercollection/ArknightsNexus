import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/domain/region_reference.dart';
import 'package:arknight_nexus/raw_models/building_data.dart';
import 'package:arknight_nexus/raw_models/character.dart';
import 'package:arknight_nexus/raw_models/enemy_handbook.dart';
import 'package:arknight_nexus/raw_models/gamedata_const.dart';
import 'package:arknight_nexus/raw_models/handbook_team.dart';
import 'package:arknight_nexus/raw_models/stage_table.dart';
import 'package:arknight_nexus/raw_models/uniequip.dart';
import 'package:arknight_nexus/raw_models/zone_table.dart';
import 'package:arknight_nexus/services/normalizers/reference_normalizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const normalizer = ReferenceNormalizer();

  group('from the fixture tables', () {
    late RegionReference reference;

    setUpAll(() async {
      reference = normalizer.normalize(
        handbook: RawHandbookTeamTable.fromJson(
          await _fixture('handbook_team_table.json'),
        ),
        uniequip:
            RawUniequipTable.fromJson(await _fixture('uniequip_table.json')),
        constants:
            RawGameDataConst.fromJson(await _fixture('gamedata_const.json')),
        building:
            RawBuildingData.fromJson(await _fixture('building_data.json')),
        enemyHandbook: RawEnemyHandbookTable.fromJson(
          await _fixture('enemy_handbook_table.json'),
        ),
        stages: RawStageTable.fromJson(await _fixture('stage_table.json')),
        characters:
            RawCharacterTable.fromJson(await _fixture('character_table.json')),
        zones: RawZoneTable.fromJson(await _fixture('zone_table.json')),
      );
    });

    test('names the factions with their level and order', () {
      // The faction without a name is left out.
      expect(reference.powers.keys, ['power_ri']);
      expect(reference.powers['power_ri']!.toJson(), {
        'name': 'Rhodes Island',
        'level': 2,
        'order': 1,
      });
    });

    test('names the branches with what they deal', () {
      // Only the named branch; the damage kinds of other ids are the
      // operators' own facet.
      expect(reference.subProfessions.keys, ['caster_core']);
      expect(reference.subProfessions['caster_core']!.toJson(), {
        'name': 'Core Caster',
        'damageKind': 'MAGICAL',
      });
    });

    test('names rooms, races, tiles and devices', () {
      expect(reference.rooms, {
        'CONTROL': 'Control Center',
        'DORMITORY': 'Dormitory',
      });
      expect(reference.races, {
        'infection': 'Infected Creature',
        'drone': 'Drone',
      });
      expect(reference.tiles.keys, ['tile_bigforce', 'tile_road']);
      expect(reference.tiles['tile_bigforce']!.toJson(), {
        'name': 'Specialist Tactical Point',
        'description': 'Increases the force of shifts',
        'isFunctional': true,
      });
      expect(reference.tiles['tile_road']!.toJson(), {'name': 'Road'});
      expect(reference.traps, {'trap_001': 'Trap'});
    });

    test('carries the grade brackets of the enemy archive', () {
      final row = reference.enemyGrades.single;
      expect(row.grade, 'SS');
      expect(row.ranges.keys, [
        'attack',
        'def',
        'magicRes',
        'maxHP',
        'moveSpeed',
        'attackSpeed',
        'enemyDamageRes',
        'enemyRes',
      ]);
      expect(row.ranges['maxHP']!.toJson(), {'min': 500000.0, 'max': -1.0});
      expect(row.ranges['attackSpeed']!.toJson(), {'min': 0.0, 'max': 0.5});
    });

    test('carries the opening days and the forced openings', () {
      expect(reference.zoneOpenDays, {
        'weekly_1': [1, 4, 5, 7],
        'weekly_7': [1, 2, 3, 4, 5, 6, 7],
      });
      expect(reference.forcedOpen.single.toJson(), {
        'id': '1',
        'startTime': 1577818800,
        'endTime': 1579287599,
        'zoneIds': ['weekly_1', 'weekly_2'],
      });
    });

    test('round trips through JSON', () {
      final decoded = RegionReference.fromJson(
        jsonDecode(jsonEncode(reference.toJson())),
      );
      expect(decoded.toJson(), reference.toJson());
    });
  });

  test('describes the devices the game describes', () {
    // As the KR table has them, the last one but its description.
    final reference = normalizer.normalize(
      characters: RawCharacterTable.fromJson(const {
        'trap_008_farm': {
          'name': '감염생물 양식장',
          'profession': 'TRAP',
          'description': ' 파괴될 경우 스테이지 HP 1 차감',
        },
        'trap_001_crate': {
          'name': '장애물',
          'profession': 'TRAP',
          'description': null,
        },
        'trap_002_blank': {
          'name': ' ',
          'profession': 'TRAP',
          'description': 'Nameless',
        },
        'char_002_amiya': {
          'name': '아미야',
          'profession': 'CASTER',
          'description': '적에게 <@ba.kw>마법 대미지</>를 줌',
        },
      }),
    );

    expect(reference.traps, {
      'trap_008_farm': '감염생물 양식장',
      'trap_001_crate': '장애물',
    });
    expect(
      reference.trapDescriptions,
      {'trap_008_farm': '파괴될 경우 스테이지 HP 1 차감'},
    );
  });

  test('a table that is not given leaves only its maps empty', () async {
    expect(normalizer.normalize().toJson(), isEmpty);

    final onlyBuilding = normalizer.normalize(
      building: RawBuildingData.fromJson(await _fixture('building_data.json')),
    );
    expect(onlyBuilding.rooms, hasLength(2));
    expect(onlyBuilding.toJson().keys, ['rooms']);

    // Branch names without the constants: named, damage kind unknown.
    final branches = normalizer.normalize(
      uniequip:
          RawUniequipTable.fromJson(await _fixture('uniequip_table.json')),
    );
    expect(branches.subProfessions['caster_core']!.damageKind, '');
  });

  test('tables without the new parts give empty maps', () {
    final reference = normalizer.normalize(
      handbook: RawHandbookTeamTable.fromJson(const {}),
      uniequip: RawUniequipTable.fromJson(const {}),
      constants: RawGameDataConst.fromJson(const {}),
      building: RawBuildingData.fromJson(const {'rooms': 'none'}),
      enemyHandbook: RawEnemyHandbookTable.fromJson(
        const {'raceData': 3, 'levelInfoList': null},
      ),
      stages: RawStageTable.fromJson(
        const {'tileInfo': <Object?>[], 'forceOpenTable': 'x'},
      ),
      characters: RawCharacterTable.fromJson(const {}),
      zones: RawZoneTable.fromJson(const {'weeklyAdditionInfo': 1}),
    );

    expect(reference.toJson(), isEmpty);
  });
}

Future<Map<String, Object?>> _fixture(String name) async {
  final content = await File('test/support/fixtures/raw/$name').readAsString();
  return jsonDecode(content) as Map<String, Object?>;
}
