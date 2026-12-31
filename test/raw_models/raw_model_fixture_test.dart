import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/raw_models/battle_equip.dart';
import 'package:arknight_nexus/raw_models/building_data.dart';
import 'package:arknight_nexus/raw_models/character.dart';
import 'package:arknight_nexus/raw_models/enemy_database.dart';
import 'package:arknight_nexus/raw_models/enemy_handbook.dart';
import 'package:arknight_nexus/raw_models/favor_table.dart';
import 'package:arknight_nexus/raw_models/gamedata_const.dart';
import 'package:arknight_nexus/raw_models/handbook_info.dart';
import 'package:arknight_nexus/raw_models/handbook_team.dart';
import 'package:arknight_nexus/raw_models/item_table.dart';
import 'package:arknight_nexus/raw_models/range_table.dart';
import 'package:arknight_nexus/raw_models/skill.dart';
import 'package:arknight_nexus/raw_models/stage_table.dart';
import 'package:arknight_nexus/raw_models/uniequip.dart';
import 'package:arknight_nexus/raw_models/zone_table.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('raw model fixtures', () {
    test('decodes character table fixture', () async {
      final table =
          RawCharacterTable.fromJson(await _fixture('character_table.json'));
      final amiya = table.characters['char_002_amiya']!;

      expect(amiya.name, 'Amiya');
      expect(amiya.profession, 'CASTER');
      expect(amiya.phases[1].evolveCost!.single.id, '30012');
      expect(amiya.appellation, 'Amiya-RI');
      expect(amiya.traitField!.candidates, hasLength(2));
      expect(amiya.talents, hasLength(3));
      expect(amiya.potentialRanks, hasLength(3));
      expect(amiya.allSkillLvlup.first.lvlUpCost!.single.id, '3301');
      expect(table.characters['char_token']!.profession, 'TOKEN');
    });

    test('decodes skill, range, module, battle equip, and favor fixtures',
        () async {
      final skills = RawSkillTable.fromJson(await _fixture('skill_table.json'));
      final ranges = RawRangeTable.fromJson(await _fixture('range_table.json'));
      final uniequip =
          RawUniequipTable.fromJson(await _fixture('uniequip_table.json'));
      final battleEquip = RawBattleEquipTable.fromJson(
        await _fixture('battle_equip_table.json'),
      );
      final favor = RawFavorTable.fromJson(await _fixture('favor_table.json'));

      expect(skills.skills['skchr_amiya_1']!.levels.first.spData!.spCost, 20.6);
      expect(ranges.ranges['range_1']!.grids.single.col, 1);
      expect(
        uniequip.subProfDict['caster_core']!.subProfessionName,
        ' Core Caster ',
      );
      expect(uniequip.equipDict['uniequip_002']!.charId, 'char_002_amiya');
      expect(
        battleEquip.equips['uniequip_002']!.phases.single.parts.first.target,
        'TRAIT',
      );
      expect(favor.favorFrames.last.data.favorPoint, 4800);
    });

    test('decodes item, stage, building, constants, and handbook fixtures',
        () async {
      final items = RawItemTable.fromJson(await _fixture('item_table.json'));
      final stages = RawStageTable.fromJson(await _fixture('stage_table.json'));
      final building =
          RawBuildingData.fromJson(await _fixture('building_data.json'));
      final constants =
          RawGameDataConst.fromJson(await _fixture('gamedata_const.json'));
      final handbook = RawHandbookTeamTable.fromJson(
        await _fixture('handbook_team_table.json'),
      );

      expect(items.items['30012']!.stageDropList.single.stageId, 'main_01-07');
      expect(stages.stages['main_01-07']!.code, ' 1-7 ');
      expect(
        building.manufactFormulas['manufact_1']!.costs.single.type,
        'GOLD',
      );
      expect(constants.termDescriptionDict['atk']!.description, 'Attack');
      expect(handbook.powerNames(), {'power_ri': 'Rhodes Island'});
    });

    test('decodes what schema 10 reads from the character fixtures', () async {
      final table =
          RawCharacterTable.fromJson(await _fixture('character_table.json'));
      final amiya = table.characters['char_002_amiya']!;
      final alpha = table.characters['char_100_alpha']!;

      expect(amiya.classicPotentialItemId, 'class_p_char_002_amiya');
      expect(alpha.classicPotentialItemId, isNull);
      expect(amiya.favorKeyFrames, isEmpty);
      expect(alpha.favorKeyFrames, hasLength(2));
      expect(alpha.favorKeyFrames.last.data.maxHp, 120.4);
      // The fixture ranks have no buff.
      expect(
        amiya.potentialRanks.map((rank) => rank.attributeModifiers),
        everyElement(isEmpty),
      );

      final rank = RawPotentialRank.fromJson(const {
        'type': 'BUFF',
        'description': 'ATK +27',
        'buff': {
          'attributes': {
            'attributeModifiers': [
              {'attributeType': 'ATK', 'formulaItem': 'ADDITION', 'value': 27},
              'broken',
            ],
          },
        },
      });
      expect(rank.attributeModifiers.single.attributeType, 'ATK');
      expect(rank.attributeModifiers.single.value, 27);
      for (final buff in [
        null,
        3,
        const {'attributes': null},
      ]) {
        expect(
          RawPotentialRank.fromJson({'description': 'x', 'buff': buff})
              .attributeModifiers,
          isEmpty,
        );
      }
    });

    test('decodes what schema 10 reads from the skill and module fixtures',
        () async {
      final skills = RawSkillTable.fromJson(await _fixture('skill_table.json'));
      final first = skills.skills['skchr_amiya_1']!.levels;
      expect(first[0].durationType, 'NONE');
      expect(first[0].spData!.maxChargeTime, 1);
      // Neither key in the table.
      expect(first[1].durationType, isNull);
      expect(first[1].spData!.maxChargeTime, 1);
      final ammo = skills.skills['skchr_amiya_2']!.levels.single;
      expect(ammo.durationType, 'AMMO');
      expect(ammo.spData!.maxChargeTime, 3);

      final uniequip =
          RawUniequipTable.fromJson(await _fixture('uniequip_table.json'));
      expect(uniequip.equipDict['uniequip_002']!.typeName2, 'X');
      expect(uniequip.equipDict['uniequip_001']!.typeName2, isNull);
      final mission = uniequip.missions['mission']!;
      expect(mission.desc, 'Use Tactical Chant 5 times');
      expect(mission.template, 'EquipmentSkillCast');
      expect(mission.paramList, ['char_002_amiya', 'skchr_amiya_1', '5']);
      expect(mission.jumpStageId, ' main_01-07 ');
      expect(RawUniequipTable.fromJson(const {}).missions, isEmpty);
    });

    test('decodes the base skills of the building fixture', () async {
      final building =
          RawBuildingData.fromJson(await _fixture('building_data.json'));

      expect(building.roomNames, {
        'CONTROL': 'Control Center',
        'DORMITORY': 'Dormitory',
      });
      final slots = building.chars['char_002_amiya']!.slots;
      expect(slots.map((slot) => slot.map((buff) => buff.buffId)), [
        ['control_tra_spd[000]', 'control_tra_spd[010]'],
        ['dorm_rec_all[010]', 'buff_missing'],
      ]);
      expect(slots[1].first.cond.phase, 1);
      expect(slots[1].first.cond.level, 30);
      expect(building.chars['char_101_bravo']!.slots, isEmpty);
      final buff = building.buffs['control_tra_spd[000]']!;
      expect(buff.buffName, 'Cooperation');
      expect(buff.roomType, 'CONTROL');
      expect(buff.description, 'Order efficiency <@cc.vup>+7%</>');
      expect(buff.buffColor, '#005752');

      final empty = RawBuildingData.fromJson(const {});
      expect(empty.chars, isEmpty);
      expect(empty.buffs, isEmpty);
      expect(empty.roomNames, isEmpty);
    });

    test('decodes the small tables of the reference block', () async {
      final constants =
          RawGameDataConst.fromJson(await _fixture('gamedata_const.json'));
      expect(constants.subProfessionDamageTypePairs, {
        'caster_core': 'MAGICAL',
        'pioneer_unknown': 'PHYSICAL',
        'notchar1': 'NONE',
      });

      final handbookInfo = RawHandbookInfoTable.fromJson(
        await _fixture('handbook_info_table.json'),
      );
      expect(handbookInfo.limitedIds, {'char_101_bravo'});

      final power = RawHandbookTeamTable.fromJson(
        await _fixture('handbook_team_table.json'),
      ).powers['power_ri']!;
      expect(power.powerLevel, 2);
      expect(power.orderNum, 1);

      final items = RawItemTable.fromJson(await _fixture('item_table.json'));
      expect(items.expItems, {'30012': 200});

      final zones = RawZoneTable.fromJson(await _fixture('zone_table.json'));
      expect(zones.weeklyOpenDays, {
        'weekly_1': [1, 4, 5, 7],
        'weekly_7': [1, 2, 3, 4, 5, 6, 7],
      });

      final stages = RawStageTable.fromJson(await _fixture('stage_table.json'));
      final stage = stages.stages['main_01-07']!;
      expect(stage.expGain, 60);
      expect(stage.goldGain, 70);
      expect(stage.hardStagedId, ' main_01-07#f# ');
      expect(stage.sixStarStageId, isNull);
      expect(stage.advancedRuneIds, isEmpty);
      expect(stages.sixStarRuneDescs, {'main_15-02_1a': 'Enemies move faster'});
      expect(stages.tileInfo['tile_bigforce']!.isFunctional, isTrue);
      expect(stages.tileInfo['tile_road']!.description, '');
      final period = stages.forceOpenTable['1']!;
      expect(period.startTime, 1577818800);
      expect(period.endTime, 1579287599);
      expect(period.forceOpenList, ['weekly_1', 'weekly_2']);

      final sixStar = RawStageEntry.fromJson(const {
        'stageId': 'main_15-02#s',
        'advancedRuneIdList1': ['main_15-02_1a', 'main_15-02_1b'],
        'advancedRuneIdList2': ['main_15-02_2a'],
      });
      expect(sixStar.advancedRuneIds, [
        'main_15-02_1a',
        'main_15-02_1b',
        'main_15-02_2a',
      ]);
    });

    test('decodes the enemy archive and database additions', () async {
      final handbook = RawEnemyHandbookTable.fromJson(
        await _fixture('enemy_handbook_table.json'),
      );
      expect(handbook.raceNames, {
        'infection': 'Infected Creature',
        'drone': 'Drone',
      });
      final grade = handbook.levelInfoList.single;
      expect(grade.brackets.keys, [
        'attack',
        'def',
        'magicRes',
        'maxHP',
        'moveSpeed',
        'attackSpeed',
        'enemyDamageRes',
        'enemyRes',
      ]);
      expect(grade.brackets['attackSpeed']!.max, 0.5);
      final entry = RawEnemyHandbookEntry.fromJson(const {
        'enemyId': 'enemy_x',
        'invisibleDetail': true,
        'linkEnemies': ['enemy_y'],
      });
      expect(entry.invisibleDetail, isTrue);
      expect(entry.linkEnemies, ['enemy_y']);
      final plain = handbook.enemyData['enemy_1027_mob']!;
      expect(plain.invisibleDetail, isFalse);
      // The fixture writes the empty list as `{}`, like the game does.
      expect(plain.linkEnemies, isEmpty);

      final database =
          RawEnemyDatabase.fromJson(await _fixture('enemy_database.json'));
      final slug = database.enemies['enemy_1007_slime_2']!;
      expect(slug[0].enemyData.definedAttributes, [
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
      expect(slug[1].enemyData.definedAttributes, ['maxHp', 'atk']);
      expect(slug[0].enemyData.sp, isNull);

      final sp = RawEnemyData.fromJson(const {
        'spData': {
          'spType': 'INCREASE_WITH_TIME',
          'maxSp': 20,
          'initSp': 5,
          'increment': 1.0,
        },
      }).sp!;
      expect(sp.spType, 'INCREASE_WITH_TIME');
      expect(sp.maxSp, 20);
      expect(sp.initSp, 5);
    });
  });
}

Future<Map<String, Object?>> _fixture(String name) async {
  final content = await File('test/support/fixtures/raw/$name').readAsString();
  return jsonDecode(content) as Map<String, Object?>;
}
